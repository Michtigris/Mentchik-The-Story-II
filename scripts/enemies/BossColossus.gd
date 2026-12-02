extends CharacterBody2D
## Colosse Gargouille : boss de fin de niveau du monde 1.
## Chaque attaque est annoncée (pose + couleur), puis suivie d'un temps de
## récupération où il prend double dégâts. Ses gemmes ajoutent des attaques.

signal boss_dying(pos: Vector2)   # il vient d'éclater : onde de choc, gemme
signal minion_requested
signal awakened
signal death_started              # dès que sa vie tombe à 0 (avant l'effondrement)
signal fury_started               # il passe en mode furieux
signal phase_changed(new_phase: int)

const POWER_IDS = preload("res://scripts/powers/StainedGlassPower.gd").PowerId
const GemData = preload("res://scripts/core/GemData.gd")
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")
const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")
const PROJECTILE_SCENE = preload("res://scenes/enemies/EnemyProjectile.tscn")
const Anims = preload("res://scripts/enemies/ColossusAnims.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const StripSprite = preload("res://scripts/fx/StripSprite.gd")
const BASE_SCALE := Vector2(2.3, 2.3)     # un peu plus petit que la taille de pixel du décor (2,64)
const GroundWave = preload("res://scripts/enemies/GroundWave.gd")
const LavaPatch = preload("res://scripts/enemies/LavaPatch.gd")
const FURY_THRESHOLD := 0.25              # il devient furieux sous 25 % de vie
const FURY_HEAL := 0.20                   # et récupère 20 % de sa vie max
const GEM_FACTOR := 0.8          # ses gemmes : -20 % de durée et de recharge
const STONE := Color(1, 1, 1)
const BODY_SIZE := Vector2(70, 100)

enum State { SLEEP, IDLE, ATTACK, RECOVER, DEAD }

var boss_name := "COLOSSE GARGOUILLE"
var max_health := 20
var health := 20
var gems: Dictionary = {}        # id -> {"level": n, "opt": option}
var arena_min_x := 0.0
var arena_max_x := 1000.0
var floor_y := 0.0               # y du centre du boss quand il est au sol

var state := State.SLEEP
var attack := ""
var last_attack := ""
var step := 0
var t := 0.0
var idle_timer := 1.2
var facing := -1.0
var flying := false
var phase := 0
var cries_left := 1
var hops_left := 0
var charges_left := 0
var bursts_left := 0
var charge_hit := false
var quick_hop := false
var guarding := false
var guard_shot_timer := 0.0
var time_timer := 4.0
var hit_flash := 0.0
var anim_time := 0.0
var fly_from := Vector2.ZERO
var fly_to := Vector2.ZERO
var minions_alive := 0
var ghosted_player := false

var sprite: Sprite2D
var anim_textures: Dictionary = {}   # nom d'animation -> bande d'images
var anim := ""                       # animation en cours
var anim_t := 0.0
var once_anim := ""                  # animation jouée une fois, prioritaire sur l'état
var fury := false                    # mode furieux (une seule fois par combat)
var fury_textures: Dictionary = {}
var fury_ember_timer := 0.0
var dust_timer := 0.0
var shield: Sprite2D
var marker: Sprite2D
var tint := STONE
var sfx: AudioStreamPlayer

func setup(level_index: int, boss_gems: Dictionary) -> void:
	gems = boss_gems
	max_health = 20 + 4 * level_index
	health = max_health

func _ready() -> void:
	add_to_group("enemy")
	add_to_group("boss")
	var shape := RectangleShape2D.new()
	shape.size = BODY_SIZE
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)
	for anim_name in Anims.ANIMS:
		anim_textures[anim_name] = load("res://img/colosse/%s.png" % anim_name)
	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.offset = -Anims.ORIGIN            # l'origine du sprite = le sol entre ses pieds
	sprite.position = Vector2(0, BODY_SIZE.y * 0.5)
	sprite.scale = BASE_SCALE
	add_child(sprite)
	_play("sleep")
	shield = PixelFx.make("shield", Color(1.0, 0.35, 0.35, 0.85))
	shield.position = Vector2(0, -10)
	shield.z_index = 1
	shield.visible = false
	add_child(shield)
	sfx = AudioStreamPlayer.new()
	sfx.stream = AudioSynth.make_explosion_sfx()
	sfx.volume_db = -6.0
	add_child(sfx)
	cries_left = 1 + (1 if has_gem(POWER_IDS.WHITE_LIGHT) else 0)
	time_timer = 4.0

func has_gem(id: int) -> bool:
	return gems.has(id)

func gem_opt(id: int) -> Dictionary:
	return gems.get(id, {}).get("opt", {})

func gem_level(id: int) -> int:
	return int(gems.get(id, {}).get("level", 0))

func is_awake() -> bool:
	return state != State.SLEEP and state != State.DEAD

func wake() -> void:
	if state != State.SLEEP:
		return
	state = State.RECOVER   # il se redresse : petit temps avant la première attaque
	t = 1.1
	idle_timer = 0.8
	sfx.play()
	_play_once("wake")
	_spawn_ring(global_position, 240.0, Color(1.0, 0.55, 0.2, 0.8))
	_shake(9.0, 0.5)
	awakened.emit()

func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D

func _damage_mult() -> int:
	# Corruption : rage sous 30 % de vie, dégâts x2.
	return 2 if _raging() else 1

func _raging() -> bool:
	return has_gem(POWER_IDS.BLACK_CORRUPTION) and health <= int(max_health * 0.3)

func _speed_mult() -> float:
	return float(gem_opt(POWER_IDS.GREEN_NATURE).get("speed", 1.0))

func _attack_interval() -> float:
	var by_phase: float = [1.5, 1.25, 1.0][phase]
	return by_phase * float(gem_opt(POWER_IDS.GREEN_NATURE).get("cd", 1.0))

func _physics_process(delta: float) -> void:
	anim_time += delta
	hit_flash = maxf(0.0, hit_flash - delta)
	guard_shot_timer = maxf(0.0, guard_shot_timer - delta)
	if is_awake():
		time_timer = maxf(0.0, time_timer - delta)
	var player := _player()
	# Le boss ne bloque pas physiquement le joueur : seules ses attaques touchent.
	if player != null and not ghosted_player:
		ghosted_player = true
		add_collision_exception_with(player)
		player.add_collision_exception_with(self)
	if not flying:
		velocity.y += 980.0 * delta
	match state:
		State.SLEEP:
			velocity.x = 0.0
		State.IDLE:
			_idle(delta, player)
		State.ATTACK:
			if player == null:
				_finish(0.5)
			else:
				call("_atk_" + attack, delta, player)
		State.RECOVER:
			velocity.x = 0.0
			t -= delta
			if t <= 0.0:
				state = State.IDLE
		State.DEAD:
			velocity.x = 0.0
	if not flying:
		move_and_slide()
		if is_on_floor() and floor_y == 0.0:
			floor_y = global_position.y
	global_position.x = clampf(global_position.x, arena_min_x, arena_max_x)
	_update_visuals(delta)

func _idle(delta: float, player: Node2D) -> void:
	tint = STONE
	if player == null:
		velocity.x = 0.0
		return
	var dx := player.global_position.x - global_position.x
	facing = 1.0 if dx >= 0.0 else -1.0
	velocity.x = facing * 70.0 * _speed_mult() if absf(dx) > 170.0 else 0.0
	idle_timer -= delta
	if idle_timer <= 0.0 and is_on_floor():
		_choose_attack(player)

func _choose_attack(player: Node2D) -> void:
	var dist := absf(player.global_position.x - global_position.x)
	var w := {
		"claw": 3.5 if dist < 190.0 else 0.4,
		"dive": 1.4 + (2.0 if has_gem(POWER_IDS.YELLOW_TIME) else 0.0),
		"rocks": 1.4,
		"quake": 2.6,
	}
	if cries_left > 0 and minions_alive <= 0:
		w["cry"] = 1.5
	if has_gem(POWER_IDS.TIME) and time_timer <= 0.0:
		w["chrono"] = 3.5
	if has_gem(POWER_IDS.BLUE_VISION):
		w["hops"] = 2.0
	if has_gem(POWER_IDS.RED_MIGHT):
		w["guard"] = 1.5
	if has_gem(POWER_IDS.ORANGE_MOBILITY):
		w["volley"] = 2.5
	if has_gem(POWER_IDS.VIOLET_SHADOW):
		w["charge"] = 2.5
	w.erase(last_attack)
	var total := 0.0
	for k in w:
		total += float(w[k])
	var roll := randf() * total
	var chosen := "rocks"
	for k in w:
		roll -= float(w[k])
		if roll <= 0.0:
			chosen = k
			break
	_start(chosen)

func _start(attack_name: String) -> void:
	attack = attack_name
	last_attack = attack_name
	state = State.ATTACK
	step = 0
	t = 0.0
	velocity.x = 0.0
	hops_left = 1
	quick_hop = false
	if attack_name == "hops":
		attack = "dive"
		hops_left = 1 + int(gem_opt(POWER_IDS.BLUE_VISION).get("extra_jumps", 1))
	charges_left = int(gem_opt(POWER_IDS.VIOLET_SHADOW).get("charges", 1))
	bursts_left = maxi(1, gem_level(POWER_IDS.ORANGE_MOBILITY))

func _next() -> void:
	step += 1
	t = 0.0

## Fin d'attaque : temps de récupération (il prend double dégâts).
func _finish(recover: float) -> void:
	state = State.RECOVER
	t = recover
	idle_timer = _attack_interval()
	flying = false
	guarding = false
	shield.visible = false
	tint = Color(1.0, 0.98, 0.9)
	_clear_marker()

func _face(player: Node2D) -> void:
	facing = 1.0 if player.global_position.x >= global_position.x else -1.0

## Blesse le joueur et le projette sur le côté. Renvoie true si le coup a porté.
func _hurt_player(player: Node2D, amount: int, push_x: float = 420.0, push_y: float = -260.0, push_time: float = 0.25) -> bool:
	if not player.has_method("take_damage"):
		return false
	var hits_before := int(player.get("damage_taken_count"))
	var health_before := int(player.get("current_health"))
	player.take_damage(amount * _damage_mult(), global_position.x)
	if int(player.get("damage_taken_count")) == hits_before:
		return false # invincible ou coup bloqué
	if int(player.get("current_health")) >= health_before + 1:
		return true  # il vient de réapparaître : pas de projection
	var side := signf(player.global_position.x - global_position.x)
	if side == 0.0:
		side = -facing
	if player.has_method("apply_knockback"):
		player.apply_knockback(side, push_x, push_y, push_time)
	# Le temps de se relever : pas de deuxième coup dans la foulée.
	player.set("invulnerability_timer", maxf(float(player.get("invulnerability_timer")), 1.3))
	return true

# ---------------------------------------------------------------- attaques

## Coup de griffe : bras levé (orange), puis frappe devant lui.
func _atk_claw(delta: float, player: Node2D) -> void:
	t += delta
	if step == 0:
		if t <= delta:
			_face(player)
		tint = Color(1.0, 0.6, 0.25)
		if t >= 0.5:
			_next()
	else:
		var d := player.global_position - global_position
		if d.x * facing > -20.0 and absf(d.x) <= 165.0 and absf(d.y) <= 95.0:
			_hurt_player(player, 1)
		PixelFx.spawn(get_parent(), "slash", global_position + Vector2(facing * 78.0, 4.0), Color.WHITE, facing < 0.0)
		_shake(4.0, 0.15)
		if fury:
			_spawn_lava(global_position.x + facing * 95.0)
		_finish(0.9)
		_play_once("claw_hit")

## Plongeon : il s'envole et retombe là où tu étais (ombre au sol).
func _atk_dive(delta: float, player: Node2D) -> void:
	t += delta
	match step:
		0:
			tint = Color(1.0, 0.9, 0.4)
			if t >= (0.22 if quick_hop else 0.45):
				flying = true
				fly_from = global_position
				var ground := floor_y if floor_y != 0.0 else global_position.y
				fly_to = Vector2(clampf(player.global_position.x, arena_min_x, arena_max_x), ground)
				_show_marker(Vector2(fly_to.x, ground + BODY_SIZE.y * 0.5), _dive_radius())
				_next()
		1:
			var k := clampf(t / 0.5, 0.0, 1.0)
			global_position = Vector2(lerpf(fly_from.x, fly_to.x, k), lerpf(fly_from.y, fly_to.y - 260.0, sin(k * PI * 0.5)))
			if k >= 1.0:
				_next()
		2:
			if t >= 0.25:
				fly_from = global_position
				_next()
		3:
			var k2 := clampf(t / 0.16, 0.0, 1.0)
			global_position = fly_from.lerp(fly_to, k2 * k2)
			if k2 >= 1.0:
				flying = false
				velocity = Vector2.ZERO
				var radius := _dive_radius()
				var d := player.global_position - global_position
				if absf(d.x) <= radius and absf(d.y) <= 100.0:
					# Écrasé : une vie en moins et une forte projection sur le côté.
					_hurt_player(player, 1 + (1 if has_gem(POWER_IDS.YELLOW_TIME) else 0), 820.0, -430.0, 0.42)
				_spawn_impact(global_position + Vector2(0, BODY_SIZE.y * 0.5), radius)
				if fury:
					_spawn_wave(1.0)
					_spawn_wave(-1.0)
					_spawn_lava(global_position.x)
				_play_once("land")
				_shake(8.0, 0.3)
				sfx.play()
				_clear_marker()
				hops_left -= 1
				if hops_left > 0:
					quick_hop = true
					step = 0
					t = 0.0
				else:
					_finish(1.3)

func _dive_radius() -> float:
	return 150.0 if has_gem(POWER_IDS.YELLOW_TIME) else 95.0

## Éboulis : des pierres tombent, annoncées par leur ombre.
func _atk_rocks(delta: float, player: Node2D) -> void:
	t += delta
	tint = Color(0.75, 0.6, 0.45)
	var count := 3 + phase
	if step == 0:
		if t >= 0.42:            # ses bras partent vers le haut : les pierres s'envolent
			for i in count:
				_throw_rock_up(i, count)
			_shake(3.0, 0.15)
			step = 1
		return
	if t < 0.95:
		return
	var ground := (floor_y if floor_y != 0.0 else global_position.y) + BODY_SIZE.y * 0.5
	for i in count:
		var x := player.global_position.x + (float(i) - float(count - 1) * 0.5) * 110.0 + randf_range(-25.0, 25.0)
		_spawn_rock(Vector2(clampf(x, arena_min_x - 40.0, arena_max_x + 40.0), ground), 0.15 * i, _damage_mult())
	_finish(1.0)

## Pierre lancée vers le ciel depuis ses mains (elle retombera sur une marque).
func _throw_rock_up(index: int, count: int) -> void:
	var rock := Sprite2D.new()
	rock.texture = load("res://img/fx/rock.png")
	rock.hframes = 3
	rock.frame = index % 3
	rock.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
	rock.z_index = 20
	get_parent().add_child(rock)
	rock.global_position = global_position + Vector2(facing * 20.0 + (index - (count - 1) * 0.5) * 22.0, -BODY_SIZE.y * 0.6)
	var target := rock.global_position + Vector2((index - (count - 1) * 0.5) * 90.0, -720.0)
	var tw := rock.create_tween()
	tw.tween_property(rock, "global_position", target, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(rock, "rotation", randf_range(-5.0, 5.0), 0.45)
	tw.tween_callback(rock.queue_free)

## Frappe au sol : poings levés, puis une onde de choc court sur le pont. Il faut la sauter.
func _atk_quake(delta: float, player: Node2D) -> void:
	t += delta
	if step == 0:
		if t <= delta:
			_face(player)
		tint = Color(1.0, 0.5, 0.3)
		if t >= 0.6:
			_next()
	else:
		var ground := Vector2(global_position.x + facing * 60.0, global_position.y + BODY_SIZE.y * 0.5)
		_spawn_impact(ground, 95.0)
		_shake(7.0, 0.3)
		sfx.play()
		_spawn_wave(facing)
		if fury or phase >= 2:
			_spawn_wave(-facing)
		if fury:
			_spawn_lava(ground.x)
		_finish(1.1)
		_play_once("slam")

## Passage en fureur : il rugit, intouchable, récupère 20 % de sa vie et se couvre de lave.
func _atk_fury(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = Color(1.0, 0.35, 0.25)
	if step == 0 and t >= 0.5:
		step = 1
		fury = true
		health = mini(max_health, health + int(ceil(max_health * FURY_HEAL)))
		for anim_name in Anims.ANIMS:
			fury_textures[anim_name] = load("res://img/colosse_fury/%s.png" % anim_name)
		sprite.texture = fury_textures[anim]
		_spawn_ring(global_position, 260.0, Color(1.0, 0.3, 0.2))
		_spawn_wave(1.0)
		_spawn_wave(-1.0)
		_shake(12.0, 0.6)
		sfx.play()
		fury_started.emit()
	if t >= 1.3:
		state = State.IDLE
		idle_timer = 0.5
		tint = STONE

func _ground_y() -> float:
	return (floor_y if floor_y != 0.0 else global_position.y) + BODY_SIZE.y * 0.5

## Onde de choc qui court au sol dans une direction.
func _spawn_wave(dir: float) -> void:
	var parent := get_parent()
	if parent == null or parent.is_queued_for_deletion():
		return
	var wave := GroundWave.new()
	wave.direction = dir
	wave.damage = _damage_mult()
	wave.min_x = arena_min_x - 70.0
	wave.max_x = arena_max_x + 70.0
	if fury:
		wave.tint = Color(1.0, 0.62, 0.4)
	parent.add_child(wave)
	wave.global_position = Vector2(global_position.x + dir * 55.0, _ground_y())

## Flaque de lave (fureur) : zone à éviter pendant quelques secondes.
func _spawn_lava(x: float) -> void:
	var parent := get_parent()
	if parent == null or parent.is_queued_for_deletion():
		return
	var lava := LavaPatch.new()
	lava.damage = _damage_mult()
	parent.add_child(lava)
	lava.global_position = Vector2(clampf(x, arena_min_x - 20.0, arena_max_x + 20.0), _ground_y())

## Cri : invoque 2 petites gargouilles.
func _atk_cry(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = Color(0.8, 0.5, 1.0)
	if t >= 0.7:
		cries_left -= 1
		_spawn_ring(global_position + Vector2(0, -20), 240.0, Color(0.8, 0.45, 1.0))
		_shake(7.0, 0.4)
		minion_requested.emit()
		sfx.play()
		_finish(0.8)

## Gemme du Temps : il te ralentit quelques secondes.
func _atk_chrono(delta: float, player: Node2D) -> void:
	t += delta
	tint = Color(0.25, 0.92, 0.82)
	if t >= 0.5:
		var o := gem_opt(POWER_IDS.TIME)
		if player.has_method("apply_external_slow"):
			player.apply_external_slow(float(o.get("slow", 0.25)), float(o.get("duration", 5.0)) * GEM_FACTOR)
		time_timer = float(o.get("cooldown", 20.0)) * GEM_FACTOR
		_spawn_ring(global_position, 260.0, Color(0.25, 0.92, 0.82, 0.7))
		_finish(0.5)

## Gemme Réflexion : garde. Tes tirs sont renvoyés tant que le bouclier est là.
func _atk_guard(delta: float, _player_node: Node2D) -> void:
	t += delta
	guarding = true
	shield.visible = true
	tint = Color(1.0, 0.45, 0.45)
	if t >= (1.2 + 0.4 * gem_level(POWER_IDS.RED_MIGHT)) * GEM_FACTOR:
		_finish(0.9)

## Gemme Tir croisé : salve de projectiles en éventail.
func _atk_volley(delta: float, player: Node2D) -> void:
	t += delta
	tint = Color(1.0, 0.6, 0.2)
	if t < (0.5 if step == 0 else 0.35):
		return
	_face(player)
	var counts := {"cross": 2, "fan3": 3, "double": 2, "fan5": 5, "star": 3, "lance": 1}
	var count := int(counts.get(String(gem_opt(POWER_IDS.ORANGE_MOBILITY).get("pattern", "fan3")), 3))
	var dir := (player.global_position - global_position).normalized()
	for i in count:
		_fire(dir.rotated((float(i) - float(count - 1) * 0.5) * 0.22))
	_play_once("spit")
	bursts_left -= 1
	if bursts_left > 0:
		step = 1
		t = 0.0
	else:
		_finish(0.9)

## Gemme Dash : il recule (rouge), puis fonce.
func _atk_charge(delta: float, player: Node2D) -> void:
	t += delta
	match step:
		0:
			if t <= delta:
				_face(player)
				charge_hit = false
			tint = Color(0.72, 0.45, 1.0)
			velocity.x = -facing * 40.0
			if t >= 0.6 * GEM_FACTOR + 0.15:
				_next()
		1:
			velocity.x = facing * 720.0
			dust_timer -= delta
			if dust_timer <= 0.0:
				dust_timer = 0.1
				PixelFx.spawn(get_parent(), "impact_small", global_position + Vector2(-facing * 30.0, BODY_SIZE.y * 0.5 - PixelFx.size_of("impact_small").y * 0.5), Color(0.9, 0.86, 0.78, 0.8))
			var d := player.global_position - global_position
			if not charge_hit and absf(d.x) <= 62.0 and absf(d.y) <= 80.0:
				charge_hit = true
				_hurt_player(player, 1, 680.0, -340.0, 0.36)
			if t >= 0.7 or is_on_wall() or global_position.x <= arena_min_x + 2.0 or global_position.x >= arena_max_x - 2.0:
				velocity.x = 0.0
				charges_left -= 1
				if charges_left > 0:
					step = 0
					t = 0.25
				else:
					_finish(1.2)

# ---------------------------------------------------------------- outils

func _shake(strength: float, duration: float) -> void:
	var player := _player()
	if player != null and player.has_method("shake_camera"):
		player.shake_camera(strength, duration)

## Chiffre de dégâts qui s'envole.
func _spawn_damage_number(amount: int, strong: bool) -> void:
	var label := Label.new()
	label.text = str(amount)
	label.add_theme_font_override("font", UIThemeBuilder.make_menu_title_font())
	label.add_theme_font_size_override("font_size", 16 if strong else 11)
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3) if strong else Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	label.z_index = 60
	label.position = global_position + Vector2(randf_range(-30.0, 20.0), -90.0)
	get_parent().add_child(label)
	var tw := label.create_tween()
	tw.parallel().tween_property(label, "position:y", label.position.y - 46.0, 0.6).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(label, "modulate:a", 0.0, 0.6).set_ease(Tween.EASE_IN)
	tw.tween_callback(label.queue_free)

## Boule de feu (projectile ennemi habillé d'un sprite animé).
func _fire(dir: Vector2) -> void:
	var proj := PROJECTILE_SCENE.instantiate()
	proj.global_position = global_position + Vector2(52.0 * signf(dir.x), -24.0)
	proj.direction = dir.normalized()
	proj.damage = _damage_mult()
	get_parent().add_child(proj)
	if proj.has_node("Visual"):
		proj.get_node("Visual").visible = false
	var ball := PixelFx.make("fireball")
	ball.z_index = 0
	proj.add_child(ball)
	proj.fx_sprite = ball

## Anneau d'énergie (réveil, changement de phase, gemme du Temps, soin).
func _spawn_ring(at: Vector2, radius: float, color: Color) -> void:
	var fx_name := "ring_small" if radius < 75.0 else ("ring_medium" if radius < 170.0 else "ring_large")
	PixelFx.spawn(get_parent(), fx_name, at, color)

## Choc au sol : nuages de poussière qui s'écartent.
func _spawn_impact(ground_at: Vector2, radius: float) -> void:
	var fx_name := "impact_large" if radius > 110.0 else "impact_small"
	PixelFx.spawn(get_parent(), fx_name, ground_at - Vector2(0, PixelFx.size_of(fx_name).y * 0.5), Color(0.92, 0.88, 0.8))

func _show_marker(at: Vector2, radius: float) -> void:
	_clear_marker()
	marker = _make_warning(radius)
	get_parent().add_child(marker)
	marker.global_position = at

func _clear_marker() -> void:
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	marker = null

## Marque rouge au sol qui annonce où une attaque va tomber.
static func _make_warning(radius: float) -> Sprite2D:
	var fx_name := "warning_small" if radius < 60.0 else ("warning_medium" if radius < 125.0 else "warning_large")
	var warning := PixelFx.make(fx_name, Color(0.95, 0.32, 0.26, 0.42))
	warning.z_index = 5
	warning.add_to_group("boss_marker")
	return warning

## Pierre qui tombe après un délai (marque au sol d'abord). Ne dépend plus du boss une fois lancée.
func _spawn_rock(ground_pos: Vector2, delay: float, damage: int) -> void:
	var parent := get_parent()
	var shadow := _make_warning(34.0)
	shadow.modulate.a = 0.0
	parent.add_child(shadow)
	shadow.global_position = ground_pos
	var rock := Sprite2D.new()
	rock.texture = load("res://img/fx/rock.png")
	rock.hframes = 3
	rock.frame = randi() % 3
	rock.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
	rock.z_index = 20
	parent.add_child(rock)
	rock.global_position = ground_pos + Vector2(0, -620.0)
	var tw := rock.create_tween()
	tw.tween_property(shadow, "modulate:a", 0.42, 0.2).set_delay(delay)
	tw.tween_interval(0.55)
	tw.tween_property(rock, "global_position", ground_pos + Vector2(0, -20.0), 0.32).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(rock, "rotation", 2.5, 0.32)
	tw.tween_callback(func() -> void:
		var player := rock.get_tree().get_first_node_in_group("player") as Node2D
		if player != null and absf(player.global_position.x - ground_pos.x) <= 44.0 and player.global_position.y > ground_pos.y - 110.0 and player.has_method("take_damage") and player.is_physics_processing():
			player.take_damage(damage, ground_pos.x)
		shadow.queue_free()
		# La pierre éclate en morceaux.
		var burst := PixelFx.spawn(rock.get_parent(), "rock_break", ground_pos)
		if burst != null:
			burst.position.y -= PixelFx.size_of("rock_break").y * 0.5
		rock.queue_free()
	)

# ---------------------------------------------------------------- dégâts

func apply_hit(_power_id: int, force_kill: bool = false) -> bool:
	if state == State.SLEEP or state == State.DEAD:
		return false
	if state == State.ATTACK and attack == "fury":
		return false # intouchable pendant qu'il entre en fureur
	if guarding:
		# Réflexion : le coup est renvoyé.
		if guard_shot_timer <= 0.0:
			guard_shot_timer = 0.3
			var player := _player()
			if player != null:
				_fire((player.global_position - global_position).normalized())
		return false
	var damage := 3 if force_kill else 1
	if state == State.RECOVER:
		damage *= 2
	health -= damage
	hit_flash = 0.14
	_spawn_damage_number(damage, state == State.RECOVER)
	var new_phase := 0
	if health <= int(max_health * 0.33):
		new_phase = 2
	elif health <= int(max_health * 0.66):
		new_phase = 1
	if new_phase > phase:
		phase = new_phase
		cries_left = 1 + (1 if has_gem(POWER_IDS.WHITE_LIGHT) else 0)
		if health > 0:
			_spawn_ring(global_position, 200.0, Color(1.0, 0.3, 0.2, 0.85))
			_shake(7.0, 0.35)
			phase_changed.emit(phase)
	if health <= 0:
		_die()
		return true
	if not fury and health <= int(max_health * FURY_THRESHOLD):
		_enter_fury()
	return false

func _enter_fury() -> void:
	flying = false
	guarding = false
	shield.visible = false
	_clear_marker()
	once_anim = ""
	attack = "fury"
	last_attack = "fury"
	state = State.ATTACK
	step = 0
	t = 0.0
	velocity.x = 0.0

## Régénération : il récupère de la vie quand une de ses gargouilles meurt.
func on_minion_died() -> void:
	minions_alive = maxi(0, minions_alive - 1)
	if state != State.DEAD and has_gem(POWER_IDS.WHITE_LIGHT):
		health = mini(max_health, health + 2 + gem_level(POWER_IDS.WHITE_LIGHT))
		_spawn_ring(global_position, 90.0, Color(1, 1, 1, 0.8))

func _die() -> void:
	state = State.DEAD
	health = 0
	flying = false
	guarding = false
	shield.visible = false
	_clear_marker()
	remove_from_group("enemy")
	death_started.emit()
	# 1) Il vacille, tombe à genoux et s'effondre (animation « death »).
	once_anim = ""
	_play("death")
	# 2) Il éclate en morceaux.
	var tw := create_tween()
	tw.tween_interval(0.95)
	tw.tween_callback(_shatter)

func _shatter() -> void:
	var parent := get_parent()
	var ground := global_position + Vector2(facing * 40.0, BODY_SIZE.y * 0.5)
	var origin := ground + Vector2(0, -30)
	var shard_texture: Texture2D = load("res://img/fx/shard.png")
	for i in 30:
		var shard := Sprite2D.new()
		shard.texture = shard_texture
		shard.hframes = 4
		shard.frame = i % 4
		shard.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
		shard.z_index = 25
		parent.add_child(shard)
		shard.global_position = origin + Vector2(randf_range(-70, 70), randf_range(-30, 20))
		var angle := randf_range(-PI, 0.0)
		var target := shard.global_position + Vector2(cos(angle), sin(angle)) * randf_range(90.0, 280.0)
		var tw := shard.create_tween()
		tw.tween_property(shard, "global_position", target, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(shard, "rotation", randf_range(-6.0, 6.0), 0.9)
		tw.tween_property(shard, "global_position", Vector2(target.x, ground.y - 8.0), 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(shard, "modulate:a", 0.0, 0.5)
		tw.tween_callback(shard.queue_free)
	_spawn_impact(ground, 150.0)
	sprite.visible = false
	sfx.reparent(parent)
	sfx.finished.connect(sfx.queue_free)
	sfx.play()
	_shake(14.0, 0.7)
	boss_dying.emit(origin)
	queue_free()

func _exit_tree() -> void:
	_clear_marker() # pas de marque de plongeon oubliée au sol

# ---------------------------------------------------------------- visuel

func _play(anim_name: String) -> void:
	if anim == anim_name:
		return
	anim = anim_name
	anim_t = 0.0
	sprite.texture = fury_textures[anim_name] if fury else anim_textures[anim_name]
	sprite.hframes = int(Anims.ANIMS[anim_name]["frames"])
	sprite.frame = 0

## Joue une animation une fois, en priorité sur celle de l'état (coup de griffe, atterrissage…).
func _play_once(anim_name: String) -> void:
	anim = ""
	_play(anim_name)
	once_anim = anim_name

func _spawn_ember() -> void:
	var parent := get_parent()
	if parent == null or parent.is_queued_for_deletion():
		return
	var ember := ColorRect.new()
	ember.size = Vector2(5, 5)
	ember.color = [Color(1.0, 0.55, 0.2), Color(1.0, 0.82, 0.4), Color(0.9, 0.25, 0.15)][randi() % 3]
	ember.z_index = 12
	ember.position = global_position + Vector2(randf_range(-45.0, 45.0), randf_range(-BODY_SIZE.y * 0.6, BODY_SIZE.y * 0.4))
	parent.add_child(ember)
	var tw := ember.create_tween()
	tw.parallel().tween_property(ember, "position", ember.position + Vector2(randf_range(-25.0, 25.0), randf_range(-110.0, -60.0)), 0.8)
	tw.parallel().tween_property(ember, "modulate:a", 0.0, 0.8)
	tw.tween_callback(ember.queue_free)

## Animation qui correspond à ce que fait le boss.
func _state_anim() -> String:
	match state:
		State.SLEEP:
			return "sleep"
		State.IDLE:
			return "walk" if absf(velocity.x) > 5.0 else "idle"
		State.RECOVER:
			return "recover"
		State.ATTACK:
			match attack:
				"claw":
					return "claw_ready"
				"dive":
					return ["jump_ready", "jump_up", "hover", "fall"][clampi(step, 0, 3)]
				"rocks":
					return "throw"
				"quake":
					return "slam_ready"
				"cry", "chrono", "fury":
					return "roar"
				"guard":
					return "guard"
				"volley":
					return "inhale"
				"charge":
					return "charge_ready" if step == 0 else "charge"
	return "idle"

func _update_visuals(delta: float) -> void:
	if state != State.DEAD:
		if once_anim != "":
			var once: Dictionary = Anims.ANIMS[once_anim]
			if anim_t * float(once["fps"]) >= float(once["frames"]):
				once_anim = ""
		if once_anim == "":
			_play(_state_anim())
	var info: Dictionary = Anims.ANIMS[anim]
	anim_t += delta
	var index := int(anim_t * float(info["fps"]))
	var count := int(info["frames"])
	sprite.frame = index % count if bool(info["loop"]) else mini(index, count - 1)
	sprite.scale = Vector2(BASE_SCALE.x * (1.0 if facing >= 0.0 else -1.0), BASE_SCALE.y)
	if state == State.DEAD:
		sprite.modulate = Color(1, 1, 1).lerp(Color(0.6, 0.6, 0.66), clampf(anim_t / 0.7, 0.0, 1.0))
		return
	# La couleur annonce l'attaque (jaune : plongeon, orange : griffe, violet : charge…).
	var color := Color(1, 1, 1).lerp(tint, 0.32)
	if state == State.SLEEP:
		color = Color(0.62, 0.64, 0.72)
	elif state == State.RECOVER and once_anim == "":
		color = Color(1.25, 1.2, 1.05) if int(anim_time * 10.0) % 2 == 0 else Color(1, 1, 1)
	elif _raging():
		color = color.lerp(Color(0.7, 0.3, 0.9), 0.45)
	if fury:
		# Il rougeoie et des braises s'échappent de lui.
		color = color.lerp(Color(1.25, 0.72, 0.6), 0.45 + 0.15 * sin(anim_time * 9.0))
		fury_ember_timer -= delta
		if fury_ember_timer <= 0.0:
			fury_ember_timer = 0.12
			_spawn_ember()
	if hit_flash > 0.0:
		color = Color(1.8, 0.7, 0.7)
	sprite.modulate = color
