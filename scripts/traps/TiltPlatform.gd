extends AnimatableBody2D
## Dalle qui bascule : fixée à gauche (ce nœud est la charnière), le bout droit tombe.
## Quand on marche dessus, elle grince puis bascule : on glisse jusqu'en bas sans rien pouvoir faire.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const CREAK_TIME := 0.4
const TILT_ANGLE := 0.87          # ~50 degrés : l'angle sans sol dessous
const REST_MARGIN := 14.0         # épaisseur de la dalle : son bout se pose sur le sol, il ne passe pas au travers
const TILT_TIME := 0.4
const HOLD_TIME := 6.6           # elle reste couchée un bon moment avant de se relever
const RETURN_TIME := 0.9
const SLIDE_SPEED := 400.0
enum State { IDLE, CREAK, TILTING, HOLD, RETURNING }

var width := 240.0
var tilt_angle := TILT_ANGLE
var state := State.IDLE
var timer := 0.0
var visual: Control
var visual_home := Vector2.ZERO

## `drop` : hauteur de la charnière au-dessus du sol. Donné, la dalle s'arrête quand son bout touche le sol.
func setup(platform_width: float, slab: Control, drop: float = 0.0) -> void:
	width = platform_width
	if drop > 0.0:
		tilt_angle = clampf(asin(clampf((drop - REST_MARGIN) / width, 0.0, 1.0)), 0.35, TILT_ANGLE)
	sync_to_physics = false
	add_to_group("platform")
	var shape := RectangleShape2D.new()
	shape.size = Vector2(width, 20.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.one_way_collision = true      # traversable par-dessous et par les côtés
	collision.one_way_collision_margin = 16.0   # sinon une chute rapide passe au travers
	collision.position = Vector2(width * 0.5, 0.0)
	add_child(collision)
	visual = slab
	slab.position = Vector2(0.0, slab.position.y)
	visual_home = slab.position
	add_child(slab)
	# Chaîne cassée qui pend au bout libre.
	var chain := Line2D.new()
	chain.points = PackedVector2Array([Vector2(width - 8.0, -8.0), Vector2(width - 6.0, -22.0), Vector2(width - 9.0, -34.0)])
	chain.width = 3.0
	chain.default_color = Color(0.2, 0.19, 0.2)
	add_child(chain)

## Position du joueur dans le repère de la dalle s'il est dessus (sinon Vector2.INF).
func _rider(player: Node2D) -> Vector2:
	var local := to_local(player.global_position)
	if local.x > -8.0 and local.x < width + 14.0 and local.y < -6.0 and local.y > -56.0:
		return local
	return Vector2.INF

func _physics_process(delta: float) -> void:
	var players := get_tree().get_nodes_in_group("player")
	match state:
		State.IDLE:
			for player in players:
				if _rider(player) != Vector2.INF and player.is_on_floor():
					state = State.CREAK
					timer = CREAK_TIME
		State.CREAK:
			timer -= delta
			visual.position = visual_home + Vector2(0.0, randf_range(-1.5, 1.5))
			if timer <= 0.0:
				visual.position = visual_home
				state = State.TILTING
				timer = 0.0
				PixelFx.spawn(get_parent(), "puff", global_position + Vector2(width, 0.0), Color(0.8, 0.76, 0.66))
		State.TILTING:
			timer += delta
			var t := clampf(timer / TILT_TIME, 0.0, 1.0)
			rotation = tilt_angle * t * t
			if t >= 1.0:
				state = State.HOLD
				timer = HOLD_TIME
		State.HOLD:
			timer -= delta
			if timer <= 0.0:
				state = State.RETURNING
				timer = 0.0
		State.RETURNING:
			timer += delta
			rotation = tilt_angle * (1.0 - clampf(timer / RETURN_TIME, 0.0, 1.0))
			if timer >= RETURN_TIME:
				rotation = 0.0
				state = State.IDLE
	# Dalle penchée : le joueur glisse vers le bas, sans contrôle, et continue sur sa lancée au sol.
	if rotation > 0.3 and state != State.RETURNING:
		for player in players:
			if _rider(player) == Vector2.INF:
				continue
			player.velocity = Vector2.RIGHT.rotated(rotation) * SLIDE_SPEED
			if "control_lock" in player:
				player.control_lock = 0.15
			if "knockback_timer" in player:
				player.knockback_timer = 0.5
