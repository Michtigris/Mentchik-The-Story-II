extends CharacterBody2D

## Grenade [K] : lancée dans une des 8 directions, elle tombe avec la gravité, rebondit un peu, roule au sol
## en ralentissant. Contre un mur, une caisse ou un bord de dalle, elle rebondit dans l'autre sens (45 % de sa
## vitesse, plusieurs fois s'il lui reste de l'élan) ; contre un ennemi, elle s'arrête. Jamais d'explosion au contact.
## Elle explose `fuse_time` (2 s) après le lancer, où qu'elle soit ; chaque ennemi touché (une fois chacun)
## divise par 2 le temps qui reste avant l'explosion.

const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")

const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")

@export var speed := 300.0          # vitesse du lancer
@export var lob := 170.0            # lancer horizontal : petit élan vers le haut, en cloche
@export var gravity := 900.0
@export var bounce := 0.35          # part de la vitesse gardée au rebond sur le sol
@export var roll_friction := 320.0  # freinage au sol (px/s²)
@export var wall_bounce := 0.45     # contre un mur : repart dans l'autre sens avec 45 % de sa vitesse
const WALL_MIN_SPEED := 40.0        # en dessous (px/s vers le mur), elle s'arrête contre sans rebondir
@export var fuse_time := 2.0        # explosion 2 s après le lancer
@export var blast_radius := 96.0 + 12.5   # 0,5 m de plus (25 px = 1 m)
@export var damage := 4
const RADIUS := 8.0
var touched: Dictionary = {}        # ennemis déjà touchés : chacun ne divise la mèche qu'une fois
var direction := 1.0                # côté du lancer (si `aim` est nul)
var aim := Vector2.ZERO             # direction du lancer (8 directions)
var owner_player: Node2D
var self_damage := 2
var fuse := 0.0                     # temps écoulé depuis le lancer
var on_ground := false
var exploded := false
var fx: Sprite2D
var demonic := false           # vitrail noir équipé : texture sombre

func _ready() -> void:
	$Visual.visible = false
	demonic = PixelFx.is_demonic(owner_player)
	fx = PixelFx.make(PixelFx.attack_fx("flask", demonic))
	fx.z_index = 0
	add_child(fx)
	add_to_group("player_grenade")
	add_to_group("player_attack")      # supprimée à la mort du joueur
	collision_layer = 0            # rien ne bute contre elle : ni le joueur, ni les ennemis
	collision_mask = 1
	if owner_player is PhysicsBody2D:
		add_collision_exception_with(owner_player)
	if aim == Vector2.ZERO:
		aim = Vector2(direction, 0.0)
	aim = aim.normalized()
	velocity = aim * speed
	if absf(aim.y) < 0.01:
		velocity.y = -lob

var sande_age := 0.0 # âge réel, pour le ralenti sandevistan

func _physics_process(world_delta: float) -> void:
	# 0,2 s après le tir : 25 % du ralenti ; ensuite ralenti complet du monde.
	var delta := SandevistanTime.projectile_delta(world_delta, sande_age)
	sande_age += SandevistanTime.real_delta(world_delta)
	if exploded:
		return
	fuse += delta
	if fuse >= fuse_time:
		_explode()
		return
	velocity.y += gravity * delta
	on_ground = false
	var motion := velocity * delta
	for _i in 3:                    # quelques glissements par image : rebond puis reste du trajet
		var hit := move_and_collide(motion)
		if hit == null:
			break
		_on_impact(hit)
		motion = hit.get_remainder().slide(hit.get_normal())
		if motion.length() < 0.01:
			break
	if on_ground:
		velocity.x = move_toward(velocity.x, 0.0, roll_friction * delta)
		fx.rotation += velocity.x / RADIUS * delta   # elle roule
	else:
		fx.rotation += direction * 9.0 * delta        # en l'air, la fiole tournoie

## Contact : rebond sur le sol et contre les murs, arrêt net contre un ennemi. Jamais d'explosion ici.
func _on_impact(hit: KinematicCollision2D) -> void:
	var n := hit.get_normal()
	var collider := hit.get_collider()
	var is_enemy := collider is Node and ((collider as Node).is_in_group("enemy") or (collider as Node).has_method("apply_hit"))
	if is_enemy and not touched.has(collider):
		touched[collider] = true
		fuse_time = fuse + (fuse_time - fuse) * 0.5   # le temps restant est divisé par 2
	if n.y < -0.6:                                  # sol, dalle, dessus d'une caisse ou d'un ennemi
		on_ground = true
		var vy := velocity.y
		velocity.y = -vy * bounce if vy > 120.0 else 0.0
		if is_enemy:
			velocity.x = 0.0
	elif n.y > 0.6:                                  # plafond
		velocity.y = maxf(0.0, velocity.y)
	elif is_enemy:                                   # contre un ennemi : elle s'arrête
		velocity.x = 0.0
	else:                                            # mur, caisse, bord de dalle : elle rebondit, moins fort
		var vn := velocity.dot(n)                    # vitesse vers le mur (négative)
		if vn < -WALL_MIN_SPEED:
			velocity -= (1.0 + wall_bounce) * vn * n
			if absf(velocity.x) > 0.01:
				direction = signf(velocity.x)
		else:
			velocity -= vn * n                       # presque plus d'élan : elle s'arrête contre

func _explode() -> void:
	exploded = true
	velocity = Vector2.ZERO
	fx.visible = false
	PixelFx.spawn(get_parent(), PixelFx.attack_fx("explosion", demonic), global_position)
	if owner_player != null and owner_player.has_method("shake_camera"):
		owner_player.shake_camera(8.0, 0.35)
	_play_explosion_sound()
	for node in get_tree().get_nodes_in_group("enemy"):
		if node is Node2D and node.has_method("apply_hit"):
			if node.global_position.distance_to(global_position) <= blast_radius:
				var killed := false
				for _i in range(maxi(1, damage)):
					killed = node.apply_hit(-1) or killed
				if killed and owner_player != null and owner_player.has_method("on_enemy_killed"):
					owner_player.on_enemy_killed()
	for node in get_tree().get_nodes_in_group("player"):
		if node is Node2D and node.has_method("take_damage"):
			if node.global_position.distance_to(global_position) <= blast_radius:
				node.set_meta("hurt_by", "grenade")      # le tutoriel explique ce qui vient de blesser
				node.take_damage(self_damage, global_position.x)
				if node.has_meta("hurt_by"):
					node.remove_meta("hurt_by")
	var timer := get_tree().create_timer(0.5)
	timer.timeout.connect(queue_free)

func _play_explosion_sound() -> void:
	var sfx := AudioStreamPlayer.new()
	sfx.stream = AudioSynth.make_explosion_sfx()
	sfx.volume_db = -4.0
	get_tree().root.add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)
