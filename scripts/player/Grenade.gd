extends Area2D

const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")

const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")

@export var speed := 260.0
@export var max_range := 360.0
@export var blast_radius := 96.0
@export var damage := 3
var direction := 1.0
var owner_player: Node2D
var self_damage := 2
var traveled := 0.0
var exploded := false
var fx: Sprite2D

func _ready() -> void:
	$Visual.visible = false
	fx = PixelFx.make("flask")
	fx.z_index = 0
	add_child(fx)
	body_entered.connect(_on_body_entered)

var sande_age := 0.0 # âge réel, pour le ralenti sandevistan

func _physics_process(world_delta: float) -> void:
	# 0,2 s après le tir : 25 % du ralenti ; ensuite ralenti complet du monde.
	var delta := SandevistanTime.projectile_delta(world_delta, sande_age)
	sande_age += SandevistanTime.real_delta(world_delta)
	if exploded:
		return
	fx.rotation += direction * 9.0 * delta   # la fiole tournoie
	var step := speed * delta
	global_position.x += direction * step
	traveled += step
	if traveled >= max_range:
		_explode()

func _on_body_entered(body: Node) -> void:
	if exploded:
		return
	if body == owner_player:
		return
	# Elle passe à travers les dalles (fixes, fissurées, à bascule) ; un bloc ou une caisse la fait sauter.
	if not body.is_in_group("shot_blocker") and (body.is_in_group("platform") or body is AnimatableBody2D):
		return
	_explode()

func _explode() -> void:
	exploded = true
	fx.visible = false
	PixelFx.spawn(get_parent(), "explosion", global_position)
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
