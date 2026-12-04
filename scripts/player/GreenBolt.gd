extends Area2D

const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")

@export var speed := 540.0
@export var max_distance := 280.0
@export var damage := 1

var direction := 1.0
var aim := Vector2.ZERO      # direction libre (si nul : gauche/droite selon `direction`)
var pierce := false          # traverse les ennemis (une touche par ennemi)
var hit_targets: Dictionary = {}
var fx: Sprite2D               # sprite animé du tir
var owner_player: Node2D
var start_position := Vector2.ZERO
var origin_direction := 1.0
var reflection_cooldown := 0.0
var demonic := false           # vitrail noir équipé : texture sombre

func _ready() -> void:
	start_position = global_position
	origin_direction = direction
	if aim == Vector2.ZERO:
		aim = Vector2(direction, 0.0)
	aim = aim.normalized()
	$Visual.visible = false
	demonic = PixelFx.is_demonic(owner_player)
	fx = PixelFx.make(PixelFx.attack_fx("bolt", demonic))
	fx.z_index = 0
	if pierce:                  # Lance : tir plus gros, bleuté
		fx.scale *= 1.5
		fx.modulate = Color(1.2, 0.85, 1.3) if demonic else Color(0.75, 0.9, 1.4)
	fx.rotation = aim.angle()
	add_child(fx)
	add_to_group("player_projectile")
	add_to_group("player_attack")      # supprimé à la mort du joueur
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

var sande_age := 0.0 # âge réel, pour le ralenti sandevistan

func _physics_process(world_delta: float) -> void:
	# 0,2 s après le tir : 25 % du ralenti ; ensuite ralenti complet du monde.
	var delta := SandevistanTime.projectile_delta(world_delta, sande_age)
	sande_age += SandevistanTime.real_delta(world_delta)
	reflection_cooldown = maxf(0.0, reflection_cooldown - delta)
	fx.rotation = aim.angle()  # le tir pointe dans son sens
	global_position += aim * speed * delta
	if global_position.distance_to(start_position) >= max_distance:
		queue_free()

func _on_body_entered(body: Node) -> void:
	if body == owner_player:
		return
	if body.is_in_group("shot_blocker"):       # bloc du pont, caisse : le tir s'écrase (il traverse les dalles)
		PixelFx.spawn(get_parent(), PixelFx.attack_fx("bolt_hit", demonic), global_position)
		queue_free()
		return
	if not body.has_method("apply_hit"):
		return
	if body.has_meta("guard_front") and aim.y < 0.7:   # sanglier bloqueur : de face, le tir rebondit ; d'en haut, il passe
		PixelFx.spawn(get_parent(), "spark", global_position, Color(1.0, 0.9, 0.6))
		queue_free()
		return
	if hit_targets.has(body):
		return
	hit_targets[body] = true
	var killed := false
	for _i in range(damage):
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			break
		killed = body.apply_hit(-1) or killed
	if killed and owner_player != null and owner_player.has_method("on_enemy_killed"):
		owner_player.on_enemy_killed()
	PixelFx.spawn(get_parent(), PixelFx.attack_fx("bolt_hit", demonic), global_position)
	if not pierce:
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	if reflection_cooldown > 0.0:
		return
	if area == null or not area.has_method("reflect_to_origin"):
		return
	var pm := owner_player.get_node("PowerManager") as PowerManager if owner_player != null and owner_player.has_node("PowerManager") else null
	if pm == null or not pm.red_reflection_enabled():
		return
	if area.is_in_group("player_wave_arc"):
		return
	PixelFx.spawn(get_parent(), "spark", global_position, Color(1.0, 0.5, 0.45))
	if not pierce:
		reflect_to_origin() # la Lance (perforante) continue tout droit
	# Miroir : le projectile renvoyé blesse les ennemis.
	if pm.reflect_damage() > 0 and area.has_method("reflect_by_player"):
		area.reflect_by_player(pm.reflect_damage(), pm.reflect_pierces())
	else:
		area.call("reflect_to_origin")
	reflection_cooldown = 0.08

func reflect_to_origin() -> void:
	var traveled := global_position.distance_to(start_position)
	var remaining := maxf(0.0, max_distance - traveled)
	max_distance = maxf(8.0, remaining * 0.5)
	start_position = global_position
	direction = -direction
	aim = -aim
	reflection_cooldown = 0.08
