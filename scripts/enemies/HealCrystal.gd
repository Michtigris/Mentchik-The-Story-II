extends StaticBody2D
## Cristal de soin (gemme de Régénération du boss).
## S'il n'est pas détruit à temps (2 coups), il soigne le boss puis disparaît.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")

var boss: Node
var health := 2
var life := 6.0
var age := 0.0
var sprite: Sprite2D

func _ready() -> void:
	add_to_group("enemy")   # touché par les tirs et les attaques de zone, balayé à la mort du boss
	var shape := RectangleShape2D.new()
	shape.size = Vector2(26, 44)
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)
	sprite = Sprite2D.new()
	sprite.texture = load("res://img/fx/crystal.png")
	sprite.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
	sprite.position = Vector2(0, -6)
	add_child(sprite)
	# Il ne bloque pas le joueur.
	var player := get_tree().get_first_node_in_group("player")
	if player is PhysicsBody2D:
		add_collision_exception_with(player)
		player.add_collision_exception_with(self)

func _physics_process(delta: float) -> void:
	age += delta
	# Il pulse de plus en plus vite avant de soigner.
	var pulse := 0.5 + 0.5 * sin(age * (4.0 + age * 2.0))
	sprite.modulate = Color(1, 1, 1).lerp(Color(1.5, 1.5, 1.2), pulse * clampf(age / life, 0.0, 1.0))
	if age >= life:
		if boss != null and is_instance_valid(boss) and boss.has_method("heal"):
			boss.heal(maxi(1, int(round(float(boss.max_health) * 0.08))))
		PixelFx.spawn(get_parent(), "ring_small", global_position, Color(0.8, 1.0, 1.0))
		queue_free()

func apply_hit(_power_id: int, _force_kill: bool = false) -> bool:
	health -= 1
	sprite.modulate = Color(2.0, 2.0, 2.0)
	if health <= 0:
		var burst := PixelFx.spawn(get_parent(), "rock_break", global_position, Color(0.7, 0.95, 1.0))
		if burst != null:
			burst.position.y -= 10.0
		queue_free()
	return false   # ce n'est pas un ennemi tué : pas de score ni de soin
