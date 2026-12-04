extends Area2D

const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")

@export var speed := 220.0
@export var max_distance := 220.0
@export var damage := 2
@export var start_scale := 0.75
@export var end_scale := 1.7

var direction := Vector2.RIGHT
var owner_player: Node2D
var start_position := Vector2.ZERO
var hit_targets: Dictionary = {}
var origin_direction := Vector2.RIGHT
var reflection_cooldown := 0.0
var fx: Sprite2D
var demonic := false           # vitrail noir équipé : texture sombre
const FX_FRAMES := 6
## Chaque ennemi traversé (une fois chacun) retire 30 % des dégâts restants ; sous 1, le croissant s'efface.
const HIT_FALLOFF := 0.7
const FADE_TIME := 0.12
var power := -1.0              # dégâts restants (décimaux) ; chaque coup applique la valeur arrondie
var fading := false

func _ready() -> void:
	start_position = global_position
	origin_direction = direction.normalized()
	direction = origin_direction
	power = float(damage)
	add_to_group("player_projectile")
	add_to_group("player_wave_arc")
	add_to_group("player_attack")      # supprimé à la mort du joueur
	rotation = direction.angle()
	$Visual.visible = false
	fx = Sprite2D.new()
	demonic = PixelFx.is_demonic(owner_player)
	fx.texture = load("res://img/fx/%s.png" % PixelFx.attack_fx("crescent", demonic))
	fx.hframes = FX_FRAMES
	add_child(fx)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

var sande_age := 0.0 # âge réel, pour le ralenti sandevistan

func _physics_process(world_delta: float) -> void:
	# 0,2 s après le tir : 25 % du ralenti ; ensuite ralenti complet du monde.
	var delta := SandevistanTime.projectile_delta(world_delta, sande_age)
	sande_age += SandevistanTime.real_delta(world_delta)
	reflection_cooldown = maxf(0.0, reflection_cooldown - delta)
	global_position += direction * speed * delta
	var traveled := global_position.distance_to(start_position)
	var t := clampf(traveled / maxf(1.0, max_distance), 0.0, 1.0)
	var growth := lerpf(start_scale, end_scale, t)
	scale = Vector2(growth, growth)
	# Le croissant ne s'étire pas : on passe à une image plus grande, à taille de pixel constante.
	fx.frame = clampi(int(t * FX_FRAMES), 0, FX_FRAMES - 1)
	fx.scale = Vector2.ONE * (PixelFx.PIXEL / growth)
	rotation = direction.angle()
	if traveled >= max_distance:
		queue_free()

func _on_body_entered(body: Node) -> void:
	if body == owner_player:
		return
	if body.is_in_group("shot_blocker"):       # bloc du pont, caisse : l'onde s'y brise
		PixelFx.spawn(get_parent(), "spark", global_position, Color(0.9, 0.2, 0.3) if demonic else Color(0.7, 1.0, 0.8))
		queue_free()
		return
	if not body.has_method("apply_hit"):
		return
	if fading or hit_targets.has(body):
		return
	hit_targets[body] = true
	var killed := false
	for _i in range(maxi(1, int(round(power)))):
		killed = body.apply_hit(-1) or killed
	if demonic:                                # vitrail noir : l'onde laisse un éclat rouge sang sur l'ennemi
		PixelFx.spawn(get_parent(), "bolt_hit_dark", global_position)
	if killed and owner_player != null and owner_player.has_method("on_enemy_killed"):
		owner_player.on_enemy_killed()
	power *= HIT_FALLOFF                       # l'ennemi suivant prend 30 % de moins
	damage = int(round(power))
	if power < 1.0:
		_fade_out()

## Plus assez de force : le croissant s'efface tout de suite (petit fondu) et ne touche plus personne.
func _fade_out() -> void:
	fading = true
	set_deferred("monitoring", false)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, FADE_TIME)
	tween.tween_callback(queue_free)

func _on_area_entered(area: Area2D) -> void:
	if reflection_cooldown > 0.0:
		return
	if area == null or not area.has_method("reflect_to_origin"):
		return
	var pm := owner_player.get_node("PowerManager") as PowerManager if owner_player != null and owner_player.has_node("PowerManager") else null
	if pm == null or not pm.red_reflection_enabled():
		return
	# Pas de reflexion rouge contre le tir classique (ni autre projectile joueur).
	if not area.is_in_group("enemy_projectile"):
		return
	# Renvoyer uniquement les projectiles ennemis, pas l'onde.
	area.call("reflect_to_origin")
	reflection_cooldown = 0.08

func reflect_to_origin() -> void:
	# L'attaque de groupe ne doit pas etre deviee ; appelee par EnemyProjectile / GreenBolt
	# qui font reflect sur les deux cotes — ici no-op.
	pass
