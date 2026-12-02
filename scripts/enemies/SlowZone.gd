extends Node2D
## Bulle de lenteur (gemme du Temps du boss) : dedans, le joueur avance au ralenti.
## Trois types : grosse, petite, ou piège (minuscule, elle grandit quand on s'en approche).

const PixelFx = preload("res://scripts/fx/PixelFx.gd")

const ARM_TIME := 0.5
const MINE_RADIUS := 12.5       # ~1 m de large
const MINE_TRIGGER := 37.5      # ~1,5 m : la bulle piège s'active
const MINE_GROW_TIME := 0.35

var radius := 105.0             # taille finale
var slow := 0.5
var life := 5.5
var mine := false               # bulle piège : cachée tant qu'on ne s'approche pas
var triggered := false
var age := 0.0
var sprite: Sprite2D

func _ready() -> void:
	add_to_group("enemy_projectile")   # mise en pause et nettoyée comme les projectiles
	sprite = PixelFx.make("shield", Color(0.25, 0.92, 0.82, 0.0))
	sprite.z_index = 3
	add_child(sprite)
	_set_size(MINE_RADIUS if mine else radius)

func _set_size(r: float) -> void:
	sprite.scale = Vector2.ONE * (r * 2.0 / 72.0)

func _physics_process(delta: float) -> void:
	age += delta
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if mine and not triggered:
		# Piège : petite bulle discrète, qui attend.
		if age >= 10.0:
			queue_free()
			return
		sprite.modulate.a = minf(0.45, age / ARM_TIME * 0.45)
		if age >= ARM_TIME and player != null and player.global_position.distance_to(global_position) <= MINE_TRIGGER:
			triggered = true
			age = 0.0
		return
	if age >= life:
		queue_free()
		return
	var current := radius
	if mine:
		current = lerpf(MINE_RADIUS, radius, clampf(age / MINE_GROW_TIME, 0.0, 1.0))
		_set_size(current)
		sprite.modulate.a = minf(0.6, (life - age) / 0.5 * 0.6)
	else:
		if age < ARM_TIME:
			sprite.modulate.a = 0.5 * age / ARM_TIME
			return
		sprite.modulate.a = minf(0.55, (life - age) / 0.6 * 0.55)
	if player != null and player.has_method("apply_external_slow") and player.global_position.distance_to(global_position) <= current:
		player.apply_external_slow(slow, 0.15)
