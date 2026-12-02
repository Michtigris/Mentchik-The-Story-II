extends AnimatableBody2D
## Dalle fissurée : elle tremble dès qu'on marche dessus, puis s'effondre. Elle revient après 3 s.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const SHAKE_TIME := 0.5
const GONE_TIME := 3.0
enum State { IDLE, SHAKING, FALLING, GONE }

var width := 110.0
var state := State.IDLE
var timer := 0.0
var fall_speed := 0.0
var home := Vector2.ZERO
var visual: Control
var visual_home := Vector2.ZERO
var collision: CollisionShape2D

## `slab` : le dessin de la dalle (fait par le niveau, à la taille de pixel du décor).
func setup(platform_width: float, slab: Control) -> void:
	width = platform_width
	sync_to_physics = false
	add_to_group("platform")
	var shape := RectangleShape2D.new()
	shape.size = Vector2(width, 20.0)
	collision = CollisionShape2D.new()
	collision.shape = shape
	collision.one_way_collision = true      # traversable par-dessous et par les côtés
	collision.one_way_collision_margin = 16.0   # sinon une chute rapide passe au travers
	add_child(collision)
	visual = slab
	visual_home = slab.position
	add_child(slab)

func _ready() -> void:
	home = position

## Vrai si le joueur a les pieds sur la dalle.
func _player_on_top() -> bool:
	for player in get_tree().get_nodes_in_group("player"):
		var offset: Vector2 = player.global_position - global_position
		if absf(offset.x) < width * 0.5 + 6.0 and offset.y < -10.0 and offset.y > -48.0 and player.is_on_floor():
			return true
	return false

func _physics_process(delta: float) -> void:
	match state:
		State.IDLE:
			if _player_on_top():
				state = State.SHAKING
				timer = SHAKE_TIME
		State.SHAKING:
			timer -= delta
			visual.position = visual_home + Vector2(randf_range(-2.0, 2.0), randf_range(-1.0, 1.0))
			if timer <= 0.0:
				state = State.FALLING
				timer = 1.1
				fall_speed = 60.0
				collision.set_deferred("disabled", true)      # le joueur tombe avec elle
				visual.position = visual_home
				for i in 3:
					PixelFx.spawn(get_parent(), "puff", global_position + Vector2((i - 1) * width * 0.3, 4.0), Color(0.8, 0.76, 0.66))
		State.FALLING:
			timer -= delta
			fall_speed += 1500.0 * delta
			position.y += fall_speed * delta
			rotation += delta * 0.5
			modulate.a = clampf(timer / 0.5, 0.0, 1.0)
			if timer <= 0.0:
				state = State.GONE
				timer = GONE_TIME
				visible = false
		State.GONE:
			timer -= delta
			if timer <= 0.0:
				position = home
				rotation = 0.0
				visible = true
				modulate.a = 0.0
				create_tween().tween_property(self, "modulate:a", 1.0, 0.35)
				collision.set_deferred("disabled", false)
				state = State.IDLE
