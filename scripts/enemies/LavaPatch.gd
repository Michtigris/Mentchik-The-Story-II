extends Node2D
## Flaque de lave laissée par le boss furieux : il ne faut pas marcher dedans.
## Sa position est au niveau du sol.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")

const ARM_TIME := 0.6      # elle apparaît, encore inoffensive
var life := 5.0
var age := 0.0
var damage := 1
var tint := Color(1, 1, 1)
var sprite: Sprite2D

func _ready() -> void:
	add_to_group("enemy_projectile")   # mise en pause et nettoyée comme les projectiles
	add_to_group("boss_marker")
	sprite = PixelFx.make("lava")
	sprite.position.y = -PixelFx.size_of("lava").y * 0.5 + 6.0
	sprite.z_index = 4
	sprite.modulate = Color(tint.r, tint.g, tint.b, 0.0)
	add_child(sprite)

func _physics_process(delta: float) -> void:
	age += delta
	if age >= life:
		queue_free()
		return
	if age < ARM_TIME:
		sprite.modulate.a = 0.25 + 0.5 * (age / ARM_TIME)
		return
	sprite.modulate.a = minf(1.0, (life - age) / 0.6)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not player.has_method("take_damage"):
		return
	var half_width := PixelFx.size_of("lava").x * 0.5 - 8.0
	if absf(player.global_position.x - global_position.x) <= half_width and player.global_position.y > global_position.y - 40.0:
		var hits_before := int(player.get("damage_taken_count"))
		player.take_damage(damage, global_position.x)
		if int(player.get("damage_taken_count")) != hits_before and player.has_method("apply_knockback"):
			var side := signf(player.global_position.x - global_position.x)
			player.apply_knockback(side if side != 0.0 else 1.0, 300.0, -380.0, 0.22)
			player.set("invulnerability_timer", maxf(float(player.get("invulnerability_timer")), 1.3))
