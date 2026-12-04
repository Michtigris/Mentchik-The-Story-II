extends EnemyBase
## Le Gardien : le semi-boss du milieu du niveau. Une grosse gargouille trapue, bien plus solide qu'une gargouille
## ordinaire, moins qu'un colosse. Il marche vers le joueur et le frappe de près ; de temps en temps il arme son coup
## (il rougeoie) puis lance son attaque spéciale. Il y a cinq Gardiens, un par sorte (`kind`) :
##   roulant    : charge roulé en boule (le sol s'effrite derrière lui) ; à partir du niveau 2, bondit aussi (ondes de choc).
##   lanceur    : arrache un bloc du pont et le lance : il rebondit vers le joueur.
##   cuirasse   : se protège derrière ses plaques (les coups de face ne passent pas : il faut le prendre à revers),
##                puis abat ses poings : une onde de choc de chaque côté.
##   bondisseur : trois bonds d'affilée vers le joueur, chaque réception fend le sol un peu autour de lui.
##   hurleur    : un hurlement qui repousse le joueur et fait tomber des gravats autour de lui.
## À sa mort, le niveau tire son butin (LevelController._on_miniboss_defeated).

signal defeated(at: Vector2)
signal engaged                    # il vient de repérer le joueur

const GroundWave = preload("res://scripts/enemies/GroundWave.gd")
const Boulder = preload("res://scripts/enemies/Boulder.gd")
const KINDS := ["roulant", "lanceur", "cuirasse", "bondisseur", "hurleur"]
const TITLES := {"roulant": "GARDIEN ROULEUR", "lanceur": "GARDIEN LANCEUR", "cuirasse": "GARDIEN CUIRASSÉ",
	"bondisseur": "GARDIEN BONDISSEUR", "hurleur": "GARDIEN HURLEUR"}
const GUARD_TIME := 1.7
const HOPS := 3
const ROAR_TIME := 0.9
const ROAR_REACH := 320.0
const BRUTE_SCALE := 2.64         # la taille de pixel du décor : il est bien plus gros que les gargouilles
const HALF_HEIGHT := 31.0
const WINDUP := 0.6
const CHARGE_SPEED := 430.0
const CHARGE_TIME := 0.55
const REST := 0.55
const BAR_WIDTH := 64.0
enum Move { NONE, WINDUP, CHARGE, LEAP, REST, THROW, GUARD, HOP, ROAR }
const BALL_FRAME := 6             # images 6 à 9 de brute.png : roulé en boule, un quart de tour chacune
const QUARTER_TURN := 50.0        # distance parcourue pour un quart de tour (boule de 12 px de rayon x 2,64)
const CHIP_COLORS := [Color(0.56, 0.5, 0.42), Color(0.74, 0.68, 0.56), Color(0.88, 0.83, 0.7)]   # la pierre claire du pont

## Gravat qui tombe du ciel (hurleur) : une marque rouge clignote au sol, puis la pierre s'écrase.
class FallingStone extends Node2D:
	const Fx = preload("res://scripts/fx/PixelFx.gd")
	const FallHit = preload("res://scripts/enemies/FallHit.gd")
	const DROP := 420.0
	const HIT_HALF := Vector2(20.0, 20.0)   # demi-taille de la pierre qui tombe
	var hit := false
	var delay := 0.65
	var fall_time := 0.28
	var age := 0.0
	var damage := 1
	var stone: Sprite2D
	func _ready() -> void:
		add_to_group("enemy_projectile")
		add_to_group("guardian_stone")
		stone = Fx.make("rock")
		stone.visible = false
		add_child(stone)
	func _process(delta: float) -> void:
		age += delta
		queue_redraw()
		if age < delay:
			return
		var t := clampf((age - delay) / fall_time, 0.0, 1.0)
		var prev_y := global_position.y + (stone.position.y if stone.visible else -DROP - 24.0)
		stone.visible = true
		stone.position = Vector2(0.0, -DROP * (1.0 - t * t) - 24.0)
		# La pierre blesse dès qu'elle touche le joueur pendant sa chute, au sol comme en l'air (une seule fois).
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if not hit and FallHit.sweep(player, global_position.x, HIT_HALF, prev_y, global_position.y + stone.position.y):
			hit = true
			player.take_damage(damage, global_position.x)
		if t < 1.0:
			return
		var burst := Fx.spawn(get_parent(), "rock_break", global_position)
		if burst != null:
			burst.position.y -= Fx.size_of("rock_break").y * 0.5
		if not hit and player != null and player.has_method("take_damage") and absf(player.global_position.x - global_position.x) < 34.0 and absf(player.global_position.y - (global_position.y - 21.0)) < 40.0:
			hit = true
			player.take_damage(damage, global_position.x)
		queue_free()
	func _draw() -> void:
		if age < delay and int(age * 10.0) % 2 == 0:
			for i in 5:
				draw_rect(Rect2(-26.0 + i * 11.0, -4.0, 6.0, 4.0), Color(1.0, 0.25, 0.2, 0.85))

## Éclat de pierre arraché au sol : un pixel du décor qui saute, retombe et s'efface.
class Chip extends Node2D:
	var vel := Vector2.ZERO
	var life := 0.5
	var age := 0.0
	var color := Color.WHITE
	var px := 2.64
	func _process(delta: float) -> void:
		age += delta
		if age >= life:
			queue_free()
			return
		vel.y += 900.0 * delta
		position += vel * delta
		modulate.a = 1.0 - maxf(0.0, age / life - 0.6) / 0.4
		queue_redraw()
	func _draw() -> void:
		draw_rect(Rect2(Vector2(-px * 0.5, -px * 0.5).round(), Vector2(px, px)), color)

var max_health := 1
var move := Move.NONE
var move_timer := 0.0
var next_move := "charge"
var special_timer := 2.2
var special_interval := 3.4
var charge_dir := 1.0
var charge_hit := false
var can_leap := false
var engaged_sent := false
var defeated_sent := false
var bar_root: Node2D
var bar_fill: ColorRect
var roll := 0.0                   # quarts de tour faits pendant la charge
var crumble_timer := 0.0
var puff_timer := 0.0
var kind := "roulant"             # sorte de Gardien (KINDS) : à régler avant qu'il entre dans la scène
var hops_left := 0
var airborne := false

func _ready() -> void:
	speed = 55.0
	chase_speed = 92.0
	patrol_distance = 150.0
	vision_range = 460.0
	vision_height = 220.0
	max_simultaneous_aggro = 99      # il a toujours le droit d'attaquer
	aggro_start_delay = 0.8
	attack_range = 58.0
	attack_cooldown = 1.25
	hit_knockback = 36.0
	hit_hop_force = 0.0
	hit_stun_duration = 0.05
	add_to_group("miniboss")
	super._ready()
	max_health = health
	_build_health_bar()

## Sa vie et ses attaques selon le niveau (appelé par le niveau à son apparition).
func setup_guardian(level_index: int) -> void:
	health = 12 + 3 * level_index
	max_health = health
	can_leap = level_index >= 2 and kind == "roulant"
	special_interval = maxf(2.2, 3.6 - 0.18 * float(level_index))

## Les renforts du niveau (LevelController._scale_enemy) : on garde un Gardien lent, qu'on peut esquiver.
func apply_level_scaling(upgrades: Dictionary) -> void:
	chase_speed = minf(chase_speed, 150.0)
	speed = minf(speed, 90.0)
	attack_cooldown = maxf(attack_cooldown, 0.8)
	special_interval = maxf(1.8, special_interval - 0.25 * float(int(upgrades.get("attack_speed_stacks", 0))))
	max_health = health

func _sprite_kind() -> String:
	return "brute" if kind == "roulant" else "brute_" + kind

func title() -> String:
	return TITLES.get(kind, "GARDIEN")

func _sprite_frame() -> int:
	match move:
		Move.WINDUP, Move.GUARD:
			return 4                  # bras armé ; pour le cuirassé, le bouclier de plaques
		Move.CHARGE:
			return BALL_FRAME + int(floor(roll)) % 4      # il roule
		Move.LEAP, Move.THROW, Move.ROAR:
			return 5
		Move.HOP:
			return 4 if velocity.y < 0.0 else 5
	if attack_timer > attack_cooldown - 0.25:
		return 5                      # il vient de frapper de près
	return int(floor(visual_time * 6.0)) % 4 if absf(velocity.x) > 5.0 else 0

func _setup_gargoyle_skin() -> void:
	super._setup_gargoyle_skin()
	if gargoyle_sprite == null:
		return
	gargoyle_sprite.scale = Vector2(BRUTE_SCALE, BRUTE_SCALE)
	gargoyle_sprite.position = Vector2(0.0, HALF_HEIGHT - 17.0 * BRUTE_SCALE)     # dans l'image, le sol est à 17 px sous le centre

func _build_health_bar() -> void:
	bar_root = Node2D.new()
	bar_root.position = Vector2(-BAR_WIDTH * 0.5, -HALF_HEIGHT - 52.0)
	bar_root.z_index = 25
	bar_root.visible = false
	add_child(bar_root)
	var back := ColorRect.new()
	back.color = Color(0.0, 0.0, 0.0, 0.7)
	back.position = Vector2(-2.0, -2.0)
	back.size = Vector2(BAR_WIDTH + 4.0, 10.0)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_root.add_child(back)
	bar_fill = ColorRect.new()
	bar_fill.color = Color(0.9, 0.55, 0.2)
	bar_fill.size = Vector2(BAR_WIDTH, 6.0)
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_root.add_child(bar_fill)

func _update_visuals(is_chasing: bool) -> void:
	super._update_visuals(is_chasing)
	if has_node("VisualRoot"):
		$VisualRoot.position.y = 0.0                 # il est lourd : il ne flotte pas
	if gargoyle_sprite != null and move == Move.WINDUP and hit_flash_timer <= 0.0:
		var pulse := 0.5 + 0.5 * sin(visual_time * 30.0)
		gargoyle_sprite.modulate = Color(1.0 + 0.5 * pulse, 0.6, 0.5)    # il rougeoie : le coup arrive
	if bar_root != null:
		bar_root.visible = health < max_health and health > 0
		bar_fill.size.x = BAR_WIDTH * clampf(float(health) / maxf(1.0, float(max_health)), 0.0, 1.0)

func _custom_behavior(delta: float, player: Node2D) -> void:
	var chasing := state == EnemyState.CHASE or state == EnemyState.ATTACK
	if chasing and not engaged_sent:
		engaged_sent = true
		engaged.emit()
	if move == Move.NONE:
		if not chasing or player == null or hit_stun_timer > 0.0:
			return
		special_timer -= delta
		var dx := player.global_position.x - global_position.x
		if special_timer <= 0.0 and absf(dx) < 560.0 and is_on_floor():
			special_timer = special_interval
			charge_dir = 1.0 if dx >= 0.0 else -1.0
			direction = charge_dir
			move = Move.WINDUP
			move_timer = WINDUP
			AudioSynth.play(get_parent(), AudioSynth.make_growl_sfx(), 1.2, -3.0)      # il prend son élan en grondant
			next_move = "leap" if can_leap and next_move == "charge" else "charge"
		return
	attack_timer = maxf(attack_timer, 0.3)           # pas de coup de près pendant une attaque spéciale
	move_timer -= delta
	match move:
		Move.WINDUP:
			velocity.x = 0.0
			if move_timer <= 0.0 and kind != "roulant":
				_start_special(player)
			elif move_timer <= 0.0:
				if next_move == "leap":
					move = Move.LEAP
					velocity.y = -430.0
					AudioSynth.play(get_parent(), AudioSynth.make_wing_sfx(), 0.7, -2.0)
					move_timer = 0.2                # le temps de quitter le sol
				else:
					move = Move.CHARGE
					move_timer = CHARGE_TIME
					AudioSynth.play(get_parent(), AudioSynth.make_snarl_sfx(), 0.6, -2.0)
					charge_hit = false
					roll = 0.0
					_burst_ground(1.0)                    # il se met en boule et s'élance : le sol éclate
		Move.CHARGE:
			direction = charge_dir
			velocity.x = charge_dir * CHARGE_SPEED
			roll += CHARGE_SPEED * delta / QUARTER_TURN
			_crumble(delta)
			if not charge_hit and player != null and player.has_method("take_damage") and absf(player.global_position.x - global_position.x) < 50.0 and absf(player.global_position.y - global_position.y) < 62.0:
				charge_hit = true
				player.take_damage(attack_damage, global_position.x)
			if move_timer <= 0.0 or is_on_wall():
				if is_on_wall():
					_burst_ground(-1.0)                   # il s'écrase contre le mur
				_rest()
		Move.LEAP:
			velocity.x = charge_dir * 70.0
			if move_timer <= 0.0 and is_on_floor():
				_land()
		Move.REST:
			velocity.x = 0.0
			if move_timer <= 0.0:
				move = Move.NONE
		Move.THROW:
			velocity.x = 0.0
			if move_timer <= 0.0:
				_rest()
		Move.GUARD:
			velocity.x = 0.0
			direction = charge_dir                        # il ne se retourne pas : on peut le prendre à revers
			if move_timer <= 0.0:
				_slam()
		Move.HOP:
			velocity.x = charge_dir * 190.0
			if move_timer <= 0.0 and is_on_floor():
				_hop_land(player)
		Move.ROAR:
			velocity.x = 0.0
			if move_timer <= 0.0:
				_rest()

## Fin de l'élan : l'attaque propre à chaque sorte de Gardien (sauf le roulant, qui charge ou bondit).
func _start_special(player: Node2D) -> void:
	match kind:
		"lanceur":
			move = Move.THROW
			move_timer = 0.45
			_throw_block()
		"cuirasse":
			move = Move.GUARD
			move_timer = GUARD_TIME
			AudioSynth.play(get_parent(), AudioSynth.make_stomp_sfx(), 1.6, -8.0)
		"bondisseur":
			move = Move.HOP
			hops_left = HOPS
			_hop(player)
		"hurleur":
			move = Move.ROAR
			move_timer = ROAR_TIME
			_roar(player)
		_:
			_rest()

## Lanceur : il arrache un bloc du pont et le jette ; le bloc rebondit vers le joueur.
func _throw_block() -> void:
	_burst_ground(1.0)
	AudioSynth.play(get_parent(), AudioSynth.make_snarl_sfx(), 0.8, -2.0)
	var block := Boulder.new()
	block.direction = charge_dir
	block.speed = 260.0
	block.damage = attack_damage
	block.min_x = global_position.x - 620.0
	block.max_x = global_position.x + 620.0
	get_parent().add_child(block)
	block.global_position = global_position + Vector2(charge_dir * 46.0, HALF_HEIGHT)

## Cuirassé : après sa garde, il abat ses poings devant lui.
func _slam() -> void:
	_land()

## Bondisseur : un bond vers le joueur.
func _hop(player: Node2D) -> void:
	if player != null:
		charge_dir = 1.0 if player.global_position.x >= global_position.x else -1.0
	direction = charge_dir
	velocity.y = -330.0
	move_timer = 0.15                                 # le temps de quitter le sol
	AudioSynth.play(get_parent(), AudioSynth.make_wing_sfx(), 0.9, -6.0)

## Il retombe d'un bond : le sol se fend un peu de chaque côté, puis il repart (trois fois).
func _hop_land(player: Node2D) -> void:
	velocity.x = 0.0
	AudioSynth.play(get_parent(), AudioSynth.make_stomp_sfx(), 1.2, -6.0)
	var ground := global_position + Vector2(0.0, HALF_HEIGHT)
	var dust := PixelFx.spawn(get_parent(), "impact_small", ground, Color(0.9, 0.84, 0.74))
	if dust != null:
		dust.position.y -= PixelFx.size_of("impact_small").y * 0.5
	for i in 6:
		_chip(ground + Vector2(randf_range(-20.0, 20.0), -2.0), Vector2(randf_range(-150.0, 150.0), -randf_range(120.0, 260.0)))
	for dir in [-1.0, 1.0]:
		var wave := GroundWave.new()
		wave.direction = dir
		wave.speed = 260.0
		wave.damage = attack_damage
		wave.min_x = global_position.x - 150.0
		wave.max_x = global_position.x + 150.0
		get_parent().add_child(wave)
		wave.global_position = ground + Vector2(dir * 30.0, 0.0)
	hops_left -= 1
	if hops_left > 0:
		_hop(player)
	else:
		_rest()

## Hurleur : le hurlement repousse le joueur et fait tomber trois gravats autour de lui.
func _roar(player: Node2D) -> void:
	AudioSynth.play(get_parent(), AudioSynth.make_growl_sfx(), 0.7, 0.0)
	var ring := PixelFx.spawn(get_parent(), "ring_large", global_position + Vector2(charge_dir * 30.0, -14.0), Color(1.0, 0.55, 0.9, 0.8))
	if ring != null:
		ring.z_index = 4
	if player == null:
		return
	var dx := player.global_position.x - global_position.x
	if absf(dx) < ROAR_REACH and player.has_method("apply_knockback"):
		player.apply_knockback(1.0 if dx >= 0.0 else -1.0, 520.0, -220.0, 0.3)
	if player.has_method("shake_camera"):
		player.shake_camera(5.0, 0.35)
	var ground_y := global_position.y + HALF_HEIGHT
	for offset in [-110.0, 0.0, 110.0]:
		var stone := FallingStone.new()
		stone.damage = attack_damage
		stone.delay = 0.65 + absf(offset) / 110.0 * 0.15
		get_parent().add_child(stone)
		stone.global_position = Vector2(player.global_position.x + offset, ground_y)     # autour de là où il a été repoussé

## Pendant qu'il roule : des éclats sautent derrière lui et un peu de poussière se lève.
func _crumble(delta: float) -> void:
	crumble_timer -= delta
	puff_timer -= delta
	var ground := global_position + Vector2(-charge_dir * 10.0, HALF_HEIGHT - 2.0)
	if crumble_timer <= 0.0:
		crumble_timer = 0.035
		for _i in 2:
			_chip(ground + Vector2(randf_range(-8.0, 8.0), 0.0), Vector2(-charge_dir * randf_range(40.0, 190.0), -randf_range(110.0, 280.0)))
	if puff_timer <= 0.0:
		puff_timer = 0.11
		var dust := PixelFx.spawn(get_parent(), "puff", ground + Vector2(-charge_dir * 14.0, 0.0), Color(0.8, 0.75, 0.68, 0.85), charge_dir > 0.0)
		if dust != null:
			dust.position.y -= PixelFx.size_of("puff").y * 0.5
			dust.z_index = 4

## Une gerbe d'éclats et de poussière à ses pieds (`side` : 1 = derrière lui, -1 = devant).
func _burst_ground(side: float) -> void:
	var ground := global_position + Vector2(0.0, HALF_HEIGHT - 2.0)
	var burst := PixelFx.spawn(get_parent(), "rock_break", ground, Color(0.95, 0.9, 0.78))
	if burst != null:
		burst.position.y -= PixelFx.size_of("rock_break").y * 0.5
	for _i in 10:
		var dir := -charge_dir * side if randf() < 0.7 else charge_dir * side
		_chip(ground + Vector2(randf_range(-14.0, 14.0), 0.0), Vector2(dir * randf_range(30.0, 210.0), -randf_range(150.0, 340.0)))
	if side < 0.0:
		var player := get_tree().get_first_node_in_group("player")
		if player != null and player.has_method("shake_camera"):
			player.shake_camera(4.0, 0.18)

func _chip(at: Vector2, vel: Vector2) -> void:
	var parent := get_parent()
	if parent == null or not parent.is_inside_tree():
		return
	var chip := Chip.new()
	chip.vel = vel
	chip.life = randf_range(0.35, 0.6)
	chip.color = CHIP_COLORS[randi() % CHIP_COLORS.size()]
	chip.px = PixelFx.PIXEL * (2.0 if randf() < 0.25 else 1.0)
	chip.z_index = 5
	parent.add_child(chip)
	chip.global_position = at

func _rest() -> void:
	move = Move.REST
	move_timer = REST
	velocity.x = 0.0

## Il retombe : une onde de choc part de chaque côté, il faut sauter par-dessus.
func _play_alert_sound() -> void:
	pass                                          # son hurlement est lancé par le niveau, quand il engage

func _land() -> void:
	AudioSynth.play(get_parent(), AudioSynth.make_stomp_sfx(), 1.0, -3.0)
	var ground := global_position + Vector2(0.0, HALF_HEIGHT)
	var dust := PixelFx.spawn(get_parent(), "impact_large", ground, Color(0.86, 0.82, 0.74))
	if dust != null:
		dust.position.y -= PixelFx.size_of("impact_large").y * 0.5
	for dir in [-1.0, 1.0]:
		var wave := GroundWave.new()
		wave.direction = dir
		wave.speed = 300.0
		wave.damage = attack_damage
		wave.min_x = global_position.x - 430.0
		wave.max_x = global_position.x + 430.0
		get_parent().add_child(wave)
		wave.global_position = ground + Vector2(dir * 40.0, 0.0)
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("shake_camera"):
		player.shake_camera(6.0, 0.25)
	_rest()

## Comme les boss, il ne meurt pas en un coup (Corruption) : un coup mortel lui retire 3 points de vie.
## Un coup ne l'arrête pas en pleine attaque.
func apply_hit(power_id: int, force_kill: bool = false) -> bool:
	if _blocks_hit():
		PixelFx.spawn(get_parent(), "spark", global_position + Vector2(charge_dir * 34.0, -8.0), Color(1.0, 0.85, 0.5))
		AudioSynth.play(get_parent(), AudioSynth.make_stomp_sfx(), 2.2, -10.0)
		return false
	var at := global_position
	var kept := velocity
	var dead := false
	for _i in (3 if force_kill and health > 0 else 1):
		if is_queued_for_deletion():
			break
		dead = super.apply_hit(power_id, false) or dead
	if dead:
		if not defeated_sent:
			defeated_sent = true
			defeated.emit(at)
	elif move != Move.NONE:
		velocity = kept
	return dead

## Cuirassé en garde : un coup venu de devant rebondit sur ses plaques.
func _blocks_hit() -> bool:
	if kind != "cuirasse" or move != Move.GUARD:
		return false
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return true
	return signf(player.global_position.x - global_position.x) == charge_dir
