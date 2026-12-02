extends Node2D
## Onde de choc qui court au sol (frappe du boss). Il faut sauter par-dessus.
## Sa position est au niveau du sol.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")

var direction := 1.0
var speed := 380.0
var damage := 1
var min_x := -100000.0
var max_x := 100000.0
var tint := Color(0.86, 0.82, 0.74)
var hit_done := false

func _ready() -> void:
	add_to_group("enemy_projectile")   # mis en pause et nettoyé comme les projectiles
	add_to_group("boss_wave")
	var sprite := PixelFx.make("wave", tint)
	sprite.position.y = -PixelFx.size_of("wave").y * 0.5
	if direction < 0.0:
		sprite.scale.x = -sprite.scale.x
	sprite.z_index = 6
	add_child(sprite)

func _physics_process(delta: float) -> void:
	position.x += direction * speed * delta
	if global_position.x < min_x or global_position.x > max_x:
		queue_free()
		return
	if hit_done:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not player.has_method("take_damage"):
		return
	# Touche seulement un joueur au sol (ou trop bas) : un saut suffit à l'éviter.
	if absf(player.global_position.x - global_position.x) <= 26.0 and player.global_position.y > global_position.y - 58.0:
		hit_done = true
		var hits_before := int(player.get("damage_taken_count"))
		player.take_damage(damage, global_position.x - direction * 10.0)
		if int(player.get("damage_taken_count")) != hits_before and player.has_method("apply_knockback"):
			player.apply_knockback(direction, 520.0, -320.0, 0.3)
			player.set("invulnerability_timer", maxf(float(player.get("invulnerability_timer")), 1.3))
