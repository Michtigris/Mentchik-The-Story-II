extends CharacterBody2D
## Le boss du tutoriel : l'automate d'un artisan, remonté trop fort, devenu incontrôlable.
## Deux attaques lentes, toujours annoncées par une zone rouge au sol :
##   - le coup de poing : la zone est devant lui ;
##   - l'écrasement : il saute, la zone montre où il retombe.
## Chaque fois que le joueur se fait toucher, il ralentit encore et perd de la vie (`make_easier`).

signal died

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const SCALE := 2.2
const HALF_HEIGHT := 60.0
const PUNCH_REACH := 150.0
const SLAM_WIDTH := 190.0
enum State { ASLEEP, IDLE, WALK, PUNCH_WINDUP, PUNCH, SLAM_WINDUP, SLAM_AIR, RECOVER, DEAD }

var max_health := 14
var health := 14
var ease_level := 0               # 0 à 4 : plus il monte, plus les attaques sont lentes
var floor_top := 566.0
var arena_left := 0.0
var arena_right := 1000.0
var player: Node2D
var state := State.ASLEEP
var timer := 0.0
var facing := -1.0
var last_cause := ""              # "punch" ou "slam" : ce qui vient de toucher le joueur
var punches_in_a_row := 0
var jump_from := 0.0
var jump_to := 0.0
var jump_time := 0.0
var anim_time := 0.0
var flash := 0.0
var sprite: Sprite2D
var zone: DangerZone

## Annonce au sol de l'endroit où le coup va tomber ; elle se remplit pendant que l'automate arme son coup.
##   - "punch" : bande ORANGE devant lui, chevrons qui filent dans le sens du poing ;
##   - "slam"  : zone ROUGE là où il retombe, grosses flèches qui descendent, ombre qui grossit.
class DangerZone extends Node2D:
	var width := 150.0
	var progress := 0.0
	var age := 0.0
	var kind := "punch"
	var dir := 1.0
	func _process(delta: float) -> void:
		age += delta
		queue_redraw()
	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(age * 14.0)
		var half := width * 0.5
		if kind == "punch":
			var orange := Color(1.0, 0.62, 0.1)
			draw_rect(Rect2(-half, -96.0, width, 96.0), Color(orange, 0.1 + 0.12 * progress))
			draw_rect(Rect2(-half, -96.0, width, 96.0), Color(0.45, 0.2, 0.0, 0.85), false, 2.0)
			draw_rect(Rect2(-half, -6.0, width, 16.0), Color(orange, 0.45 + 0.3 * pulse))
			var fill := width * progress
			draw_rect(Rect2(-half if dir > 0.0 else half - fill, -6.0, fill, 16.0), Color(1.0, 0.92, 0.5, 0.9))
			for i in 3:                                           # chevrons : le poing part dans ce sens
				var along := fmod(age * 150.0 + i * width / 3.0, width)
				var x := (-half + along) if dir > 0.0 else (half - along)
				var tip := Vector2(x + 12.0 * dir, -52.0)
				draw_polyline(PackedVector2Array([Vector2(x - 6.0 * dir, -70.0), tip, Vector2(x - 6.0 * dir, -34.0)]), Color(1.0, 0.9, 0.55, 0.9), 5.0)
		else:
			var red := Color(1.0, 0.16, 0.12)
			draw_rect(Rect2(-half, -200.0, width, 200.0), Color(red, 0.05 + 0.07 * progress))
			for x in [-half, half - 4.0]:
				draw_rect(Rect2(x, -200.0, 4.0, 200.0), Color(red, 0.3 + 0.3 * pulse))
			draw_rect(Rect2(-half, -6.0, width, 16.0), Color(red, 0.4 + 0.3 * pulse))
			var shadow := half * (0.25 + 0.75 * progress)          # son ombre grossit : il arrive
			draw_rect(Rect2(-shadow, -3.0, shadow * 2.0, 10.0), Color(0.12, 0.0, 0.0, 0.75))
			draw_rect(Rect2(-half, -6.0, width, 16.0), Color(0.35, 0.02, 0.02, 0.9), false, 2.0)
			for i in 3:                                           # flèches qui tombent
				var x := (i - 1) * half * 0.6
				var y := -190.0 + fmod(age * 190.0 + i * 50.0, 150.0)
				draw_rect(Rect2(x - 5.0, y - 26.0, 10.0, 20.0), Color(1.0, 0.85, 0.8, 0.9))
				draw_colored_polygon(PackedVector2Array([Vector2(x - 16.0, y - 8.0), Vector2(x + 16.0, y - 8.0), Vector2(x, y + 12.0)]), Color(1.0, 0.85, 0.8, 0.9))

func setup(target: Node2D, ground_top: float, left: float, right: float) -> void:
	player = target
	floor_top = ground_top
	arena_left = left
	arena_right = right
	position.y = floor_top - HALF_HEIGHT

func _ready() -> void:
	add_to_group("enemy")
	var shape := RectangleShape2D.new()
	shape.size = Vector2(70.0, HALF_HEIGHT * 2.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	sprite = Sprite2D.new()
	sprite.texture = load("res://img/tuto/automate.png")
	sprite.hframes = 9
	sprite.scale = Vector2(SCALE, SCALE)
	sprite.position = Vector2(0.0, HALF_HEIGHT - 34.0 * SCALE)   # pieds de l'image posés au sol
	sprite.frame = 6                                              # endormi : accroupi
	add_child(sprite)
	zone = DangerZone.new()
	zone.visible = false
	zone.z_index = 6
	zone.top_level = true
	add_child(zone)

func is_awake() -> bool:
	return state != State.ASLEEP and state != State.DEAD

func wake() -> void:
	if state != State.ASLEEP:
		return
	state = State.IDLE
	timer = 1.2
	PixelFx.spawn(get_parent(), "puff", global_position + Vector2(0.0, -70.0))

## Les attaques durent plus longtemps quand le joueur a du mal.
func slow() -> float:
	return 1.0 + 0.35 * float(ease_level)

## Le joueur vient de se faire toucher : l'automate ralentit et s'abîme tout seul.
func make_easier() -> void:
	ease_level = mini(ease_level + 1, 4)
	if health > 3:
		health = maxi(3, health - 2)

func apply_hit(_power_id: int, force_kill: bool = false) -> bool:
	if state == State.ASLEEP or state == State.DEAD:
		return false
	health -= 99 if force_kill else 1
	flash = 0.12
	PixelFx.spawn(get_parent(), "spark", global_position + Vector2(randf_range(-20, 20), randf_range(-50, 10)), Color(1.0, 0.8, 0.4))
	if health <= 0:
		_die()
		return true
	return false

func _die() -> void:
	state = State.DEAD
	health = 0
	zone.visible = false
	sprite.frame = 8
	position.y = floor_top - HALF_HEIGHT
	for i in 3:
		PixelFx.spawn(get_parent(), "explosion", global_position + Vector2((i - 1) * 46.0, -20.0 - i * 18.0))
	for i in 12:                                   # les rouages giclent
		var gear := Sprite2D.new()
		gear.texture = load("res://img/tuto/rouage.png")
		gear.scale = Vector2(SCALE, SCALE)
		gear.position = position + Vector2(randf_range(-20, 20), -30.0)
		get_parent().add_child(gear)
		var land := Vector2(gear.position.x + randf_range(-220, 220), floor_top - 8.0)
		var tween := gear.create_tween()
		tween.set_parallel(true)
		tween.tween_property(gear, "position:x", land.x, 0.8)
		tween.tween_property(gear, "position:y", gear.position.y - randf_range(80, 200), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(gear, "position:y", land.y, 0.45).set_delay(0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(gear, "rotation", randf_range(-9, 9), 0.8)
	if player != null and player.has_method("shake_camera"):
		player.shake_camera(9.0, 0.5)
	died.emit()

func _player_low() -> bool:
	return player.global_position.y > floor_top - 95.0

func _strike(cause: String) -> void:
	last_cause = cause
	if player.has_method("take_damage"):
		player.take_damage(1, global_position.x)

func _physics_process(delta: float) -> void:
	anim_time += delta
	flash = maxf(0.0, flash - delta)
	sprite.modulate = Color(1.6, 0.7, 0.6) if flash > 0.0 else Color(1, 1, 1)
	sprite.offset = Vector2.ZERO
	if flash <= 0.0 and state == State.PUNCH_WINDUP:
		sprite.modulate = Color(1.25, 1.0, 0.6)
		sprite.offset.x = -4.0 * zone.progress * (-1.0 if sprite.flip_h else 1.0)      # il recule le poing
	elif flash <= 0.0 and state == State.SLAM_WINDUP:
		sprite.modulate = Color(1.3, 0.62, 0.55)
		sprite.offset.y = sin(anim_time * 50.0) * 1.2 * zone.progress                   # il tremble avant de bondir
	if player == null or not is_instance_valid(player) or state == State.ASLEEP or state == State.DEAD:
		return
	player.add_collision_exception_with(self)      # on passe à travers lui : seuls ses coups blessent
	var dx: float = player.global_position.x - global_position.x
	if state == State.IDLE or state == State.WALK:
		facing = 1.0 if dx > 0.0 else -1.0
	sprite.flip_h = facing < 0.0
	timer -= delta
	match state:
		State.IDLE:
			sprite.frame = int(anim_time * 2.0) % 2
			if timer <= 0.0:
				if absf(dx) > 330.0:
					state = State.WALK
					timer = 1.6
				elif absf(dx) < 175.0 and punches_in_a_row < 2:
					_start_punch()
				else:
					_start_slam()
		State.WALK:
			sprite.frame = 2 + int(anim_time * 4.0) % 2
			position.x = clampf(position.x + facing * 80.0 * delta, arena_left + 60.0, arena_right - 60.0)
			if absf(dx) < 170.0 or timer <= 0.0:
				state = State.IDLE
				timer = 0.25
		State.PUNCH_WINDUP:
			sprite.frame = 4
			zone.progress = 1.0 - clampf(timer / (1.25 * slow()), 0.0, 1.0)
			if timer <= 0.0:
				state = State.PUNCH
				timer = 0.4
				zone.visible = false
				sprite.frame = 5
				PixelFx.spawn(get_parent(), "impact_small", Vector2(zone.global_position.x, floor_top - 4.0), Color(1, 1, 1), facing < 0.0)
				if absf(player.global_position.x - zone.global_position.x) < PUNCH_REACH * 0.5 + 8.0 and _player_low():
					_strike("punch")
		State.PUNCH:
			if timer <= 0.0:
				_recover(1.1)
		State.SLAM_WINDUP:
			sprite.frame = 6
			zone.progress = 1.0 - clampf(timer / (1.5 * slow()), 0.0, 1.0)
			if timer <= 0.0:
				state = State.SLAM_AIR
				jump_time = 0.0
				jump_from = position.x
		State.SLAM_AIR:
			sprite.frame = 7
			jump_time += delta / 0.75
			var t := clampf(jump_time, 0.0, 1.0)
			position.x = lerpf(jump_from, jump_to, t)
			position.y = floor_top - HALF_HEIGHT - sin(t * PI) * 200.0
			if t >= 1.0:
				position.y = floor_top - HALF_HEIGHT
				zone.visible = false
				PixelFx.spawn(get_parent(), "impact_large", Vector2(position.x, floor_top - 6.0))
				if player.has_method("shake_camera"):
					player.shake_camera(8.0, 0.3)
				if absf(player.global_position.x - jump_to) < SLAM_WIDTH * 0.5 + 6.0 and _player_low():
					_strike("slam")
				_recover(1.5)
		State.RECOVER:
			sprite.frame = int(anim_time * 3.0) % 2
			if timer <= 0.0:
				state = State.IDLE
				timer = 0.5 * slow()

func _recover(time: float) -> void:
	state = State.RECOVER
	timer = time * (1.0 + 0.2 * float(ease_level))     # joueur en difficulté : il reste sonné plus longtemps

func _start_punch() -> void:
	punches_in_a_row += 1
	state = State.PUNCH_WINDUP
	timer = 1.25 * slow()
	zone.width = PUNCH_REACH
	zone.kind = "punch"
	zone.dir = facing
	zone.progress = 0.0
	zone.global_position = Vector2(global_position.x + facing * (30.0 + PUNCH_REACH * 0.5), floor_top)
	zone.visible = true

func _start_slam() -> void:
	punches_in_a_row = 0
	state = State.SLAM_WINDUP
	timer = 1.5 * slow()
	jump_to = clampf(player.global_position.x, arena_left + 70.0, arena_right - 70.0)
	zone.width = SLAM_WIDTH
	zone.kind = "slam"
	zone.progress = 0.0
	zone.global_position = Vector2(jump_to, floor_top)
	zone.visible = true
