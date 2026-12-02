extends Node2D
## Bulle de lenteur (gemme du Temps du boss) : dedans, le joueur avance au ralenti.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")

const RADIUS := 105.0
const ARM_TIME := 0.5
var life := 5.5
var age := 0.0
var sprite: Sprite2D

func _ready() -> void:
	add_to_group("enemy_projectile")   # mise en pause et nettoyée comme les projectiles
	sprite = PixelFx.make("shield", Color(0.25, 0.92, 0.82, 0.0))
	sprite.scale = Vector2.ONE * (RADIUS * 2.0 / 72.0)
	sprite.z_index = 3
	add_child(sprite)

func _physics_process(delta: float) -> void:
	age += delta
	if age >= life:
		queue_free()
		return
	if age < ARM_TIME:
		sprite.modulate.a = 0.5 * age / ARM_TIME
		return
	sprite.modulate.a = minf(0.55, (life - age) / 0.6 * 0.55)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player != null and player.has_method("apply_external_slow") and player.global_position.distance_to(global_position) <= RADIUS:
		player.apply_external_slow(0.5, 0.15)
