extends CharacterBody2D
## Colosse Gargouille : boss de fin de niveau du monde 1.
## Chaque attaque est annoncée (pose + couleur), puis suivie d'un temps de
## récupération où il prend double dégâts. Ses gemmes ajoutent des attaques.

signal boss_dying(pos: Vector2)   # il vient d'éclater : onde de choc, gemme
signal minion_requested

const POWER_IDS = preload("res://scripts/powers/StainedGlassPower.gd").PowerId
const GemData = preload("res://scripts/core/GemData.gd")
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")
const PROJECTILE_SCENE = preload("res://scenes/enemies/EnemyProjectile.tscn")
const FRAMES := [
	"res://animation/gargouille/gargouille1.webp",
	"res://animation/gargouille/gargouille2.webp",
	"res://animation/gargouille/gargouille3.webp",
	"res://animation/gargouille/gargouille4.webp",
]
const GEM_FACTOR := 0.8          # ses gemmes : -20 % de durée et de recharge
const STONE := Color(0.78, 0.74, 0.68)
const BODY_SIZE := Vector2(70, 90)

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
var frames: Array[Texture2D] = []
var shield: Polygon2D
var marker: Polygon2D
var tint := STONE
var sfx: AudioStreamPlayer

func setup(level_index: int, boss_gems: Dictionary) -> void:
	gems = boss_gems
	max_health = 16 + 7 * level_index
	health = max_health

func _ready() -> void:
	add_to_group("enemy")
	add_to_group("boss")
	var shape := RectangleShape2D.new()
	shape.size = BODY_SIZE
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)
	for p in FRAMES:
		if ResourceLoader.exists(p):
			var tex := load(p)
			if tex is Texture2D:
				frames.append(tex)
	sprite = Sprite2D.new()
	if not frames.is_empty():
		sprite.texture = frames[0]
	sprite.scale = Vector2(5.0, 5.0)
	sprite.position = Vector2(0, -10)
	add_child(sprite)
	shield = Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 20:
		pts.append(Vector2(cos(TAU * i / 20.0), sin(TAU * i / 20.0)) * 78.0)
	shield.polygon = pts
	shield.color = Color(1.0, 0.25, 0.25, 0.3)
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
	state = State.IDLE
	idle_timer = 1.4
	hit_flash = 0.5
	sfx.play()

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
	_update_visuals()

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
		"dive": 2.0 + (2.0 if has_gem(POWER_IDS.YELLOW_TIME) else 0.0),
		"rocks": 2.0,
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

func _hurt_player(player: Node2D, amount: int) -> void:
	if player.has_method("take_damage"):
		player.take_damage(amount * _damage_mult(), global_position.x)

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
		_spawn_ring(global_position + Vector2(facing * 90.0, 10.0), 70.0, Color(1.0, 0.6, 0.25, 0.8))
		_finish(0.9)

## Plongeon : il s'envole et retombe là où tu étais (ombre au sol).
func _atk_dive(delta: float, player: Node2D) -> void:
	t += delta
	match step:
		0:
			tint = Color(1.0, 0.9, 0.4)
			sprite.scale = Vector2(5.4, 4.5)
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
					_hurt_player(player, 1 + (1 if has_gem(POWER_IDS.YELLOW_TIME) else 0))
				_spawn_ring(global_position + Vector2(0, BODY_SIZE.y * 0.5), radius, Color(1.0, 0.9, 0.4, 0.8))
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
	if t < 0.6:
		return
	var ground := (floor_y if floor_y != 0.0 else global_position.y) + BODY_SIZE.y * 0.5
	var count := 3 + phase
	for i in count:
		var x := player.global_position.x + (float(i) - float(count - 1) * 0.5) * 110.0 + randf_range(-25.0, 25.0)
		_spawn_rock(Vector2(clampf(x, arena_min_x - 40.0, arena_max_x + 40.0), ground), 0.15 * i, _damage_mult())
	_finish(1.0)

## Cri : invoque 2 petites gargouilles.
func _atk_cry(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = Color(0.8, 0.5, 1.0)
	sprite.scale = Vector2(5.0 + sin(t * 40.0) * 0.25, 5.0)
	if t >= 0.7:
		cries_left -= 1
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
			var d := player.global_position - global_position
			if not charge_hit and absf(d.x) <= 62.0 and absf(d.y) <= 80.0:
				charge_hit = true
				_hurt_player(player, 1)
			if t >= 0.7 or is_on_wall() or global_position.x <= arena_min_x + 2.0 or global_position.x >= arena_max_x - 2.0:
				velocity.x = 0.0
				charges_left -= 1
				if charges_left > 0:
					step = 0
					t = 0.25
				else:
					_finish(1.2)

# ---------------------------------------------------------------- outils

func _fire(dir: Vector2) -> void:
	var proj := PROJECTILE_SCENE.instantiate()
	proj.global_position = global_position + Vector2(48.0 * signf(dir.x), -10.0)
	proj.direction = dir.normalized()
	proj.damage = _damage_mult()
	get_parent().add_child(proj)

func _spawn_ring(at: Vector2, radius: float, color: Color) -> void:
	var ring := Line2D.new()
	var pts := PackedVector2Array()
	for i in 25:
		pts.append(Vector2(cos(TAU * i / 24.0), sin(TAU * i / 24.0) * 0.45) * radius)
	ring.points = pts
	ring.width = 5.0
	ring.default_color = color
	ring.global_position = at
	ring.scale = Vector2(0.2, 0.2)
	ring.z_index = 30
	get_parent().add_child(ring)
	var tw := ring.create_tween()
	tw.parallel().tween_property(ring, "scale", Vector2.ONE, 0.22)
	tw.parallel().tween_property(ring, "modulate:a", 0.0, 0.3)
	tw.tween_callback(ring.queue_free)

func _show_marker(at: Vector2, radius: float) -> void:
	_clear_marker()
	marker = _make_shadow(radius)
	marker.global_position = at
	get_parent().add_child(marker)

func _clear_marker() -> void:
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	marker = null

static func _make_shadow(radius: float) -> Polygon2D:
	var shadow := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 18:
		pts.append(Vector2(cos(TAU * i / 18.0) * radius, sin(TAU * i / 18.0) * 9.0))
	shadow.polygon = pts
	shadow.color = Color(0.9, 0.1, 0.1, 0.45)
	shadow.z_index = 5
	return shadow

## Pierre qui tombe après un délai (ombre d'abord). Ne dépend plus du boss une fois lancée.
func _spawn_rock(ground_pos: Vector2, delay: float, damage: int) -> void:
	var parent := get_parent()
	var shadow := _make_shadow(34.0)
	shadow.global_position = ground_pos
	shadow.modulate.a = 0.0
	parent.add_child(shadow)
	var rock := Polygon2D.new()
	rock.polygon = PackedVector2Array([Vector2(-18, -12), Vector2(-6, -22), Vector2(14, -16), Vector2(20, 2), Vector2(8, 18), Vector2(-14, 14)])
	rock.color = Color(0.56, 0.52, 0.43)
	rock.global_position = ground_pos + Vector2(0, -620.0)
	rock.z_index = 20
	parent.add_child(rock)
	var tw := rock.create_tween()
	tw.tween_property(shadow, "modulate:a", 1.0, 0.2).set_delay(delay)
	tw.tween_interval(0.55)
	tw.tween_property(rock, "global_position", ground_pos + Vector2(0, -16.0), 0.32).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(rock, "rotation", 2.5, 0.32)
	tw.tween_callback(func() -> void:
		var player := rock.get_tree().get_first_node_in_group("player") as Node2D
		if player != null and absf(player.global_position.x - ground_pos.x) <= 44.0 and player.global_position.y > ground_pos.y - 110.0 and player.has_method("take_damage"):
			player.take_damage(damage, ground_pos.x)
		shadow.queue_free()
	)
	tw.tween_property(rock, "modulate:a", 0.0, 0.25)
	tw.tween_callback(rock.queue_free)

# ---------------------------------------------------------------- dégâts

func apply_hit(_power_id: int, force_kill: bool = false) -> bool:
	if state == State.SLEEP or state == State.DEAD:
		return false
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
	var new_phase := 0
	if health <= int(max_health * 0.33):
		new_phase = 2
	elif health <= int(max_health * 0.66):
		new_phase = 1
	if new_phase > phase:
		phase = new_phase
		cries_left = 1 + (1 if has_gem(POWER_IDS.WHITE_LIGHT) else 0)
	if health <= 0:
		_die()
		return true
	return false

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
	# 1) Il s'effondre.
	var tw := create_tween()
	tw.tween_property(sprite, "rotation", facing * -1.45, 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(sprite, "position", Vector2(0, 24), 0.55).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(sprite, "modulate", Color(0.5, 0.48, 0.45), 0.55)
	tw.tween_interval(0.25)
	# 2) Il éclate en morceaux.
	tw.tween_callback(_shatter)

func _shatter() -> void:
	var parent := get_parent()
	var origin := global_position + Vector2(0, 20)
	for i in 26:
		var shard := Polygon2D.new()
		var s := randf_range(6.0, 16.0)
		shard.polygon = PackedVector2Array([Vector2(-s, -s * 0.6), Vector2(s * 0.7, -s), Vector2(s, s * 0.5), Vector2(-s * 0.4, s)])
		shard.color = [Color(0.67, 0.62, 0.52), Color(0.56, 0.52, 0.43), Color(0.4, 0.37, 0.3)][i % 3]
		shard.global_position = origin + Vector2(randf_range(-40, 40), randf_range(-40, 20))
		shard.z_index = 25
		parent.add_child(shard)
		var angle := randf_range(-PI, 0.0)
		var target := shard.global_position + Vector2(cos(angle), sin(angle)) * randf_range(90.0, 260.0)
		var tw := shard.create_tween()
		tw.tween_property(shard, "global_position", target, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(shard, "rotation", randf_range(-6.0, 6.0), 0.9)
		tw.tween_property(shard, "global_position", Vector2(target.x, origin.y + 26.0), 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(shard, "modulate:a", 0.0, 0.5)
		tw.tween_callback(shard.queue_free)
	sprite.visible = false
	sfx.reparent(parent)
	sfx.finished.connect(sfx.queue_free)
	sfx.play()
	boss_dying.emit(origin)
	queue_free()

# ---------------------------------------------------------------- visuel

func _update_visuals() -> void:
	if state == State.DEAD:
		return
	if not frames.is_empty():
		var speed := 3.0 if state == State.SLEEP else 8.0
		sprite.texture = frames[int(anim_time * speed) % frames.size()]
	sprite.flip_h = facing < 0.0
	if not (state == State.ATTACK and (attack == "dive" or attack == "cry")):
		sprite.scale = sprite.scale.lerp(Vector2(5.0, 5.0), 0.25)
	var color := tint
	if state == State.SLEEP:
		color = Color(0.42, 0.42, 0.44)
	elif state == State.RECOVER:
		color = Color(1.0, 0.98, 0.9) if int(anim_time * 10.0) % 2 == 0 else STONE
	elif _raging():
		color = color.lerp(Color(0.5, 0.2, 0.7), 0.5)
	if hit_flash > 0.0:
		color = Color(1.6, 0.6, 0.6)
	sprite.modulate = color
	shield.scale = Vector2.ONE * (1.0 + 0.05 * sin(anim_time * 12.0))
