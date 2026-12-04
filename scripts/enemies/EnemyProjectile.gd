extends Area2D

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const GreenBoltScript = preload("res://scripts/player/GreenBolt.gd")
const VISIBLE_THICKNESS := 0.4   # demi-épaisseur visible d'un tir, en part de la hauteur de son image

@export var speed := 340.0
@export var life_time := 2.2
@export var damage := 1
var direction := Vector2.RIGHT
var origin_direction := Vector2.RIGHT
var reflection_cooldown := 0.0
var reflected_damage := 0     # > 0 : renvoyé par le joueur, blesse les ennemis
var reflected_pierce := false
var hit_targets: Dictionary = {}
var fx_sprite: Node2D          # sprite animé, orienté dans le sens du tir
var fx_name := "enemy_shot"    # éclat de pierre des gargouilles ; le boss met "fireball" ou "orb"
var homing := 0.0              # vitesse de virage vers le joueur (rad/s), 0 = tout droit
var wall_bounces := 0          # rebonds restants entre wall_min_x et wall_max_x
var wall_min_x := -100000.0
var wall_max_x := 100000.0
var returned := false          # déjà renvoyé par le joueur : on ne le retourne plus vers lui

func _ready() -> void:
	add_to_group("enemy_projectile")
	if has_node("Visual"):
		$Visual.visible = false
	fx_sprite = PixelFx.make(fx_name)
	fx_sprite.z_index = 0
	fx_sprite.rotation = direction.angle()
	add_child(fx_sprite)
	origin_direction = direction
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func _physics_process(delta: float) -> void:
	reflection_cooldown = maxf(0.0, reflection_cooldown - delta)
	var target := get_tree().get_first_node_in_group("player") as Node2D
	if homing > 0.0 and reflected_damage == 0 and target != null:
		var wanted := (target.global_position - global_position).normalized()
		direction = direction.rotated(clampf(direction.angle_to(wanted), -homing * delta, homing * delta))
	if wall_bounces > 0 and ((global_position.x <= wall_min_x and direction.x < 0.0) or (global_position.x >= wall_max_x and direction.x > 0.0)):
		direction.x = -direction.x
		wall_bounces -= 1
	if fx_sprite != null:
		fx_sprite.rotation = direction.angle()
	var time_scale := 1.0
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_node("PowerManager"):
		var pm: PowerManager = player.get_node("PowerManager")
		time_scale = pm.yellow_time_scale()
	position += direction * speed * delta * time_scale
	life_time -= delta * time_scale
	if life_time <= 0.0:
		queue_free()
		return
	_reflect_on_visible_contact()

## Réflexion : renvoyé dès que son dessin touche celui d'un tir du joueur. Les zones de collision
## (6 px de rayon) sont bien plus petites que les dessins : sans ça, les deux tirs se traversaient
## sur ~30 px (le tir ennemi caché sous l'autre) et ne se séparaient qu'à 1 m l'un de l'autre.
func _reflect_on_visible_contact() -> void:
	if returned or reflected_damage > 0 or reflection_cooldown > 0.0:
		return
	var player := get_tree().get_first_node_in_group("player")
	if player == null or not player.has_node("PowerManager"):
		return
	var pm: PowerManager = player.get_node("PowerManager")
	if pm == null or not pm.red_reflection_enabled():
		return
	var my_size := PixelFx.size_of(fx_name)
	for bolt in get_tree().get_nodes_in_group("player_projectile"):
		if bolt.get_script() != GreenBoltScript or bolt.is_queued_for_deletion() or bolt.reflection_cooldown > 0.0 or bolt.fx == null:
			continue
		var bolt_size: Vector2 = PixelFx.size_of("bolt") * absf(bolt.fx.scale.x) / PixelFx.PIXEL
		var contact: Variant = _visible_contact(global_position, direction, my_size, bolt.global_position, bolt.aim, bolt_size)
		if contact != null:
			_reflected_by(bolt, pm, contact)
			return

## Point de contact des deux dessins (vus comme des bâtonnets arrondis dans leur sens de vol), ou null.
static func _visible_contact(a: Vector2, a_dir: Vector2, a_size: Vector2, b: Vector2, b_dir: Vector2, b_size: Vector2) -> Variant:
	var ra := a_size.y * VISIBLE_THICKNESS
	var rb := b_size.y * VISIBLE_THICKNESS
	var ha := a_dir.normalized() * maxf(0.0, a_size.x * 0.5 - ra)
	var hb := b_dir.normalized() * maxf(0.0, b_size.x * 0.5 - rb)
	var pts := Geometry2D.get_closest_points_between_segments(a - ha, a + ha, b - hb, b + hb)
	if pts[0].distance_to(pts[1]) > ra + rb:
		return null
	return (pts[0] + pts[1]) * 0.5

## Renvoyé par un tir du joueur : même règle que le contact des zones (GreenBolt._on_area_entered).
func _reflected_by(bolt: Area2D, pm: PowerManager, at: Vector2) -> void:
	PixelFx.spawn(get_parent(), "spark", at, Color(1.0, 0.5, 0.45))
	if not bolt.pierce:
		bolt.reflect_to_origin()          # la Lance (perforante) continue tout droit
	if pm.reflect_damage() > 0:
		reflect_by_player(pm.reflect_damage(), pm.reflect_pierces())
	else:
		reflect_to_origin()

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("shot_blocker"):       # bloc du pont, caisse : le tir s'écrase
		PixelFx.spawn(get_parent(), "puff", global_position)
		queue_free()
		return
	if body.is_in_group("platform") or body is AnimatableBody2D:
		return                                  # il traverse les dalles
	if reflected_damage > 0:
		if body.is_in_group("player"):
			return
		if body.has_method("apply_hit"):
			if hit_targets.has(body):
				return
			hit_targets[body] = true
			var killed := false
			for _i in range(reflected_damage):
				if not is_instance_valid(body) or body.is_queued_for_deletion():
					break
				killed = body.apply_hit(-1) or killed
			var player := get_tree().get_first_node_in_group("player")
			if killed and player != null and player.has_method("on_enemy_killed"):
				player.on_enemy_killed()
			if reflected_pierce:
				return
		queue_free()
		return
	# Un tir ennemi traverse les autres ennemis (sbires, boss, cristaux).
	if body.is_in_group("enemy") or body.is_in_group("boss"):
		return
	# Réflexion « Bouclier » : le joueur bloque et renvoie le projectile.
	if body.has_method("try_block_projectile") and body.try_block_projectile():
		reflect_by_player(1, false)
		return
	if body.has_method("take_damage"):
		body.take_damage(damage, global_position.x)
	queue_free()

## Renvoyé par le joueur : repart en arrière et blesse les ennemis.
func reflect_by_player(reflect_damage: int, pierce: bool) -> void:
	if reflected_damage > 0:
		return # déjà renvoyé : on ne le retourne pas vers le joueur
	returned = true
	direction = -direction
	life_time = maxf(life_time, 1.5)
	reflected_damage = maxi(1, reflect_damage)
	reflected_pierce = pierce
	add_to_group("player_attack")      # renvoyé : c'est une attaque du joueur, supprimée à sa mort
	reflection_cooldown = 0.08
	modulate = Color(1.0, 0.45, 0.45)
	PixelFx.spawn(get_parent(), "spark", global_position, Color(1.0, 0.5, 0.45))

func deflect(player_facing: float) -> void:
	direction = Vector2(player_facing, -0.1).normalized()

func _on_area_entered(area: Area2D) -> void:
	if returned or reflection_cooldown > 0.0:
		return
	if area == null or not area.has_method("reflect_to_origin"):
		return
	# Seul un tir du joueur renvoie : deux projectiles ennemis qui se croisent (gerbe d'une gargouille,
	# tirs qui se chevauchent à la sortie de la gueule) ne se retournent pas l'un l'autre.
	if area.is_in_group("enemy_projectile"):
		return
	var player := get_tree().get_first_node_in_group("player")
	if player == null or not player.has_node("PowerManager"):
		return
	var pm: PowerManager = player.get_node("PowerManager")
	if pm == null or not pm.red_reflection_enabled():
		return
	if pm.reflect_damage() > 0:
		reflect_by_player(pm.reflect_damage(), pm.reflect_pierces())
	else:
		reflect_to_origin()
	area.call("reflect_to_origin")
	reflection_cooldown = 0.08

func reflect_to_origin() -> void:
	if returned:
		return # déjà renvoyé (une Lance qui le rattrape ne le retourne pas vers le joueur)
	returned = true
	life_time = maxf(0.06, life_time * 0.5)
	direction = -direction
	reflection_cooldown = 0.08
