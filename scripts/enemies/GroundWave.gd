extends Node2D
## Onde de choc qui court au sol (frappe du boss). Il faut sauter par-dessus.
## Sa position est au niveau du sol. Elle court sur la surface où le coup a été frappé (le pont, une dalle)
## et s'éteint en poussière là où cette surface s'arrête : elle ne court jamais dans le vide.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")

## Zone de dégâts : la crête dessinée (wave.png, 30 x 24 px de sprite) fait ±40 px de large et 26 à 50 px de haut.
## On touche si le centre du joueur passe sur la crête et que son corps (Player.tscn : 24 x 42) croise sa hauteur.
const HIT_HALF_WIDTH := 26.0
const HIT_HEIGHT := 37.0
const PLAYER_HALF_HEIGHT := 21.0
const GROUND_PROBE := 6.0        # on cherche le sol juste sous la ligne de l'onde
const FRONT := 22.0              # ... sous le front de la crête : elle s'éteint avant de dépasser du bord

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
	if not has_ground_under(self, global_position + Vector2(direction * FRONT, 0.0)):
		_fizzle()
		return
	if hit_done:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not player.has_method("take_damage"):
		return
	if touches(player.global_position):
		hit_done = true
		var hits_before := int(player.get("damage_taken_count"))
		player.take_damage(damage, global_position.x - direction * 10.0)
		if int(player.get("damage_taken_count")) != hits_before and player.has_method("apply_knockback"):
			player.apply_knockback(direction, 520.0, -320.0, 0.3)
			player.set("invulnerability_timer", maxf(float(player.get("invulnerability_timer")), 1.3))

## Le joueur (centre à `player_pos`) est-il dans la crête ? Un saut suffit à passer au-dessus ; plus bas, rien ne touche.
func touches(player_pos: Vector2) -> bool:
	var feet := player_pos.y + PLAYER_HALF_HEIGHT
	var head := player_pos.y - PLAYER_HALF_HEIGHT
	return absf(player_pos.x - global_position.x) <= HIT_HALF_WIDTH and feet > global_position.y - HIT_HEIGHT and head < global_position.y

## Y a-t-il un sol (le pont, une dalle, un socle) juste sous ce point de la ligne de sol ?
static func has_ground_under(node: Node2D, at: Vector2) -> bool:
	if not node.is_inside_tree():
		return false
	var query := PhysicsPointQueryParameters2D.new()
	query.position = at + Vector2(0.0, GROUND_PROBE)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	for hit in node.get_world_2d().direct_space_state.intersect_point(query, 16):
		if hit.get("collider") is StaticBody2D:
			return true
	return false

## Le sol s'arrête : l'onde retombe en poussière au bord.
func _fizzle() -> void:
	var dust := PixelFx.spawn(get_parent(), "impact_small", global_position + Vector2(direction * 6.0, 0.0), Color(tint, 0.8))
	if dust != null:
		dust.position.y -= PixelFx.size_of("impact_small").y * 0.5
	queue_free()
