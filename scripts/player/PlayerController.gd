extends CharacterBody2D
signal respawned
signal hurt                       # un coup vient d'être encaissé
signal shot_fired(direction: Vector2)   # tir classique [L] parti (vers le bas : bas + [L])

const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")
const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")
const SandevistanHUD = preload("res://scripts/ui/SandevistanHUD.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const GuardSpell = preload("res://scripts/player/GuardSpell.gd")
const Repel = preload("res://scripts/enemies/Repel.gd")
const RepelWave = preload("res://scripts/fx/RepelWave.gd")
@export var move_speed := 240.0
@export var jump_force := -450.0
@export var gravity := 980.0
@export var dash_speed := 600.0
@export var dash_duration := 0.15
@export var dash_cooldown := 1.5
@export var shadow_blink_cooldown := 0.5
@export var max_jumps := 1
@export var attack_cooldown := 0.6
@export var attack_range := 84.0
@export var max_health := 3
@export var invulnerability_time := 2.5      # après un coup : intouchable, il clignote
@export var hurt_knockback := 300.0   # plus utilisé : un coup ne projette plus Mentchik (seuls les ennemis sont repoussés)
@export var sword_cooldown := 2.5
@export var grenade_cooldown := 21.0         # 30 s, moins 30 %
@export var grenade_self_damage := 2

@onready var power_manager: PowerManager = $PowerManager
@onready var visual_root: Node2D = $VisualRoot
@onready var body: Polygon2D = $VisualRoot/Body
@onready var head: Polygon2D = $VisualRoot/Head
@onready var cape: Polygon2D = $VisualRoot/Cape
@onready var blade: Polygon2D = $VisualRoot/Blade
@onready var character_sprite: Sprite2D = $VisualRoot/CharacterSprite
@onready var interact_area: Area2D = $InteractArea
@onready var sfx_jump: AudioStreamPlayer = $SFXJump
@onready var sfx_dash: AudioStreamPlayer = $SFXDash
@onready var sfx_attack: AudioStreamPlayer = $SFXAttack
@onready var sfx_hurt: AudioStreamPlayer = $SFXHurt
@onready var sfx_land: AudioStreamPlayer = $SFXLand
@onready var sfx_sword_throw: AudioStreamPlayer = $SFXSwordThrow
@onready var sfx_grenade_throw: AudioStreamPlayer = $SFXGrenadeThrow
@onready var sfx_kill: AudioStreamPlayer = $SFXKill
@onready var sfx_lightning: AudioStreamPlayer = $SFXLightning
const POWER_IDS = preload("res://scripts/powers/StainedGlassPower.gd").PowerId
const GREEN_BOLT_SCENE = preload("res://scenes/player/GreenBolt.tscn")
const WAVE_ARC_SCENE = preload("res://scenes/player/WaveArc.tscn")
const GRENADE_SCENE = preload("res://scenes/player/Grenade.tscn")

var jumps_left := 1
var dash_timer := 0.0
var dash_cooldown_timer := 0.0
var dash_trail_timer := 0.0
var shadow_blink_cooldown_timer := 0.0
var stomp_cooldown_timer := 0.0
var white_kill_counter := 0
var is_dashing := false
var facing := 1.0
var attack_timer := 0.0
var current_health := 0
var invulnerability_timer := 0.0
var hurt_stun := 0.0              # temps restant de l'animation de dégât (aucune action possible)
var hurt_blink := 0.0             # clignotement tant que dure l'invincibilité d'après-coup
var spawn_position := Vector2.ZERO
var visual_time := 0.0
var lightning_timer := 0.0
var sword_timer := 0.0
var grenade_timer := 0.0
var sandevistan_timer := 0.0
var sandevistan_trail_timer := 0.0
var sandevistan_active_model: Dictionary = {}
var sandevistan_duration_total := 0.0
var sandevistan_elapsed := 0.0
const HURT_TINT_DURATION := 0.4
const HURT_STUN := 0.4            # un coup encaissé : il accuse le choc, sans pouvoir rien faire
var hurt_tint_timer := 0.0

# --- État des gemmes ---
var used_air_jump := false        # un saut en l'air a été fait depuis le dernier sol
var dash_charges := 1
var dash_hit_targets: Dictionary = {}
var dash_exceptions: Array = []
var stomp_combo := 0
var meteor_diving := false
var shield_timer := 0.0           # Réflexion « Bouclier »
var guard: Node2D                 # sort de protection : [S] au sol, pare 3 coups (GuardSpell)
var heal_power_timer := 0.0       # Accélération : soin (K)
var phoenix_used := false
var frenzy_stacks := 0
var external_slow := 0.0          # ralenti infligé par un boss (gemme Temps)
var external_slow_timer := 0.0
var damage_taken_count := 0       # pour le succès « sans prendre de coup »
# Un cœur perdu repousse les ennemis collés au joueur (on ne reste jamais coincé dans un coin ou entre deux).
const REPEL_NEAR := 2.0 * Repel.PX_PER_M          # à moins de 2 m : repoussés au-delà de 2 m
const REPEL_BURST_REACH := 3.0 * Repel.PX_PER_M   # 2 cœurs en moins de 5 s : tout ce qui est à moins de 3 m...
const REPEL_BURST_TO := 7.0 * Repel.PX_PER_M      # ... part au-delà de 7 m...
const REPEL_BURST_FREEZE := 0.5                   # ... et reste immobile 0,5 s
const REPEL_BURST_WINDOW := 5.0
var heart_loss_times: Array[float] = []           # quand les derniers cœurs ont été perdus (secondes)
# Bonus lâchés par le semi-boss : ils durent jusqu'à la fin du niveau, ou jusqu'à la prochaine mort.
var bonus_hearts := 0             # cœurs max en plus
var bonus_attack := 0             # dégâts en plus sur chaque attaque
var attack_speed_stacks := 0      # chaque palier : recharge de toutes les attaques divisée par 2
var knockback_timer := 0.0        # projeté par un coup : les touches de déplacement sont ignorées
var control_lock := 0.0           # glissade sur une dalle qui bascule : ni saut, ni dash, ni déplacement
var locked_actions: Dictionary = {}   # tutoriel : actions pas encore apprises ("jump", "dash", "power_primary"...)
var min_health := 0               # tutoriel : la vie ne descend pas plus bas (on n'y meurt pas)
var silent_kills := false         # tutoriel : les ennemis tués ne comptent pas dans la partie
var push_x := 0.0                 # poussé par le vent (rafale d'ailes d'un boss)
var push_timer := 0.0
var aura_tick := 0                # compteur des effets d'aura (espace les particules)
var aura_timer := 0.0             # volutes de la Corruption, poussière de l'Accélération, nuages du planeur
const HEAL_POWER_COOLDOWN := 25.0
# Apparition (début de niveau, Recommencer, réapparition après une mort) : 0,2 s sans rien pouvoir faire,
# pour que la dernière action de la partie d'avant ne se fasse pas sur la nouvelle.
const SPAWN_LOCK_TIME := 0.2
var spawn_lock := 0.0
# Mort : 2 s réelles, le monde ralenti à 20 %, « GAME OVER » en gros, puis il réapparaît.
# Vitrail noir équipé : il éclate en sang. Sinon : il disparaît dans la fumée et ne laisse que ses vêtements.
const DEATH_PATHS := [
	"res://animation/mench_death/death_1.png", "res://animation/mench_death/death_2.png",
	"res://animation/mench_death/death_3.png", "res://animation/mench_death/death_4.png",
	"res://animation/mench_death/death_5.png", "res://animation/mench_death/death_6.png",
	"res://animation/mench_death/death_7.png", "res://animation/mench_death/death_8.png",
]
const VANISH_PATHS := [
	"res://animation/mench_vanish/vanish_1.png", "res://animation/mench_vanish/vanish_2.png",
	"res://animation/mench_vanish/vanish_3.png", "res://animation/mench_vanish/vanish_4.png",
	"res://animation/mench_vanish/vanish_5.png", "res://animation/mench_vanish/vanish_6.png",
	"res://animation/mench_vanish/vanish_7.png", "res://animation/mench_vanish/vanish_8.png",
]
const DEATH_DURATION := 2.0       # temps réel
const DEATH_SLOW := 0.8           # le monde tourne à 20 %
const DEATH_ANIM_REAL := 1.3      # l'animation se joue en 1,3 s réelle, la dernière image reste jusqu'au bout
const DEATH_FPS := 8.0 / (DEATH_ANIM_REAL * (1.0 - DEATH_SLOW))   # en temps de jeu (~31 images/s)
const GAME_OVER_POP := 0.3        # apparition du « GAME OVER » (temps réel)
var dying := false
var death_real_time := 0.0
var death_game_time := 0.0
var death_sprite: Sprite2D
var death_frames: Array = []      # DEATH_PATHS (vitrail noir) ou VANISH_PATHS
var game_over_layer: CanvasLayer
var game_over_label: Label
# Mort en l'air : l'animation tombe jusqu'au sol (ou hors de l'écran au-dessus du vide) ; tant qu'elle tombe,
# elle s'arrête avant les images posées au sol (flaque, vêtements), qui flotteraient sinon.
const DEATH_FALL_GRAVITY := 1500.0    # px/s², en temps réel : la chute reste vive malgré le ralenti
const DEATH_FEET := 28.0              # du centre de l'image (64 x 64, x1,8) à la ligne du sol dessinée
const DEATH_AIR_LAST := {"death": 3, "vanish": 4}   # dernière image jouable en l'air (sang qui jaillit, nuage)
var death_falling := false
var death_fall_speed := 0.0
var death_ground_y := INF             # INF : pas de sol dessous (le vide)
const BLINK_DISTANCE := 150.0

# Caméra : suit le joueur avec une vitesse max (elle prend du retard en dash / sandevistan).
const CAMERA_OFFSET := Vector2(160, -120)  # avant : 300 (joueur trop en arrière)
const CAMERA_EDGE_MARGIN := 175.0          # ~7 m (25 px = 1 m) : le joueur ne peut pas s'approcher plus des bords
const CAMERA_SNAP_DISTANCE := 900.0        # au-delà (téléportation, respawn) la caméra se recale direct
@onready var camera: Camera2D = $Camera2D

## Ombre portée au sol : posée là où il atterrirait, de plus en plus pâle quand il s'élève.
const SHADOW_FADE_DISTANCE := 180.0   # « 3 m » : au-delà, plus d'ombre
const SHADOW_ALPHA := 0.42
const FEET_Y := 21.0                  # bas de la forme de collision (rectangle de 42 de haut)
var ground_shadow: Sprite2D
var shake_strength := 0.0
var shake_time := 0.0
var shake_duration := 0.0
var is_attacking := false
var attack_anim_timer := 0.0
var was_in_air := false
var anim_time := 0.0
var current_anim_key := ""
const HURT_PATHS := [
	"res://animation/mench_hurt/hurt_1.png",
	"res://animation/mench_hurt/hurt_2.png",
	"res://animation/mench_hurt/hurt_3.png",
	"res://animation/mench_hurt/hurt_4.png"
]
var animation_frames := {
	"idle": [],
	"walk_right": [],
	"walk_left": [],
	"jump_right": [],
	"jump_left": [],
	"shot_right": [],
	"shot_left": [],
	"hurt": []
}
var animation_fps := {
	"hurt": 10.0,
	"idle": 8.0,
	"walk_right": 10.0,
	"walk_left": 10.0,
	"jump_right": 8.0,
	"jump_left": 8.0,
	"shot_right": 18.0,
	"shot_left": 18.0
}
var animation_offsets := {
	"idle": [],
	"walk_right": [],
	"walk_left": [],
	"jump_right": [],
	"jump_left": [],
	"shot_right": [],
	"shot_left": [],
	"hurt": []
}
const IDLE_PATHS := [
	"res://animation/mench_wait/courir_hero_right_1.png",
	"res://animation/mench_wait/courir_hero_right_2.png"
]
const WALK_RIGHT_PATHS := [
	"res://animation/mench_wald_right/courir_hero_right_1.png",
	"res://animation/mench_wald_right/courir_hero_right_2.png",
	"res://animation/mench_wald_right/courir_hero_right_3.png",
	"res://animation/mench_wald_right/courir_hero_right_4.png",
	"res://animation/mench_wald_right/courir_hero_right_5.png",
	"res://animation/mench_wald_right/courir_hero_right_6.png"
]
const WALK_LEFT_PATHS := [
	"res://animation/mench_walk_left/courir_hero_left_1.png",
	"res://animation/mench_walk_left/courir_hero_left_2.png",
	"res://animation/mench_walk_left/courir_hero_left_3.png",
	"res://animation/mench_walk_left/courir_hero_left_4.png",
	"res://animation/mench_walk_left/courir_hero_left_5.png",
	"res://animation/mench_walk_left/courir_hero_left_6.png"
]
const JUMP_RIGHT_PATHS := [
	"res://animation/mench_jump_right/saut_hero1.webp",
	"res://animation/mench_jump_right/saut_hero2.webp",
	"res://animation/mench_jump_right/saut_hero3.webp",
	"res://animation/mench_jump_right/saut_hero4.webp",
	"res://animation/mench_jump_right/saut_hero5.webp",
	"res://animation/mench_jump_right/saut_hero6.webp",
	"res://animation/mench_jump_right/saut_hero7.webp"
]
const JUMP_LEFT_PATHS := []
const SHOT_RIGHT_PATHS := [
	"res://animation/mench_shot_right/tir_hero_right_1.png",
	"res://animation/mench_shot_right/tir_hero_right_2.png",
	"res://animation/mench_shot_right/tir_hero_right_3.png",
	"res://animation/mench_shot_right/tir_hero_right_4.png",
	"res://animation/mench_shot_right/tir_hero_right_5.png",
	"res://animation/mench_shot_right/tir_hero_right_6.png",
	"res://animation/mench_shot_right/tir_hero_right_7.png",
	"res://animation/mench_shot_right/tir_hero_right_8.png"
]
const SHOT_LEFT_PATHS := [
	"res://animation/mench_shot_left/tir_hero_left_1.png",
	"res://animation/mench_shot_left/tir_hero_left_2.png",
	"res://animation/mench_shot_left/tir_hero_left_3.png",
	"res://animation/mench_shot_left/tir_hero_left_4.png",
	"res://animation/mench_shot_left/tir_hero_left_5.png",
	"res://animation/mench_shot_left/tir_hero_left_6.png",
	"res://animation/mench_shot_left/tir_hero_left_7.png",
	"res://animation/mench_shot_left/tir_hero_left_8.png"
]

func _ready() -> void:
	add_to_group("player")
	jumps_left = max_jumps
	current_health = GameState.get_level_start_health()
	max_health = maxi(max_health, current_health)
	spawn_position = global_position
	body.visible = false
	head.visible = false
	cape.visible = false
	blade.visible = false
	sfx_jump.stream = AudioSynth.make_jump_sfx()
	sfx_dash.stream = AudioSynth.make_dash_sfx()
	sfx_attack.stream = AudioSynth.make_attack_sfx()
	sfx_hurt.stream = AudioSynth.make_hurt_sfx()
	sfx_land.stream = AudioSynth.make_land_sfx()
	sfx_sword_throw.stream = AudioSynth.make_sword_throw_sfx()
	sfx_grenade_throw.stream = AudioSynth.make_grenade_throw_sfx()
	sfx_kill.stream = AudioSynth.make_enemy_death_sfx()
	sfx_lightning.stream = AudioSynth.make_lightning_sfx()
	_load_character_animation_folders()
	add_child(SandevistanHUD.new(self))
	guard = GuardSpell.new()
	guard.name = "GuardSpell"
	add_child(guard)
	_begin_spawn_lock()
	power_manager.powers_refreshed.connect(_on_gems_changed)
	camera.top_level = true
	camera.position_smoothing_enabled = false
	snap_camera()

func _physics_process(raw_delta: float) -> void:
	if dying:
		_update_death(raw_delta)          # plus de commandes ni de dégâts pendant l'animation de mort
		return
	# Sandevistan : le joueur ne subit que 10 % du ralenti, ses recharges d'attaque 50 %.
	_update_sandevistan(SandevistanTime.real_delta(raw_delta))
	var delta := SandevistanTime.user_delta(raw_delta, "player", SandevistanTime.PLAYER_SHARE)
	var cd_delta := SandevistanTime.user_delta(raw_delta, "player", SandevistanTime.COOLDOWN_SHARE)
	# Ralenti infligé par un boss : le joueur bouge moins vite.
	var slow_factor := 1.0
	if external_slow_timer > 0.0:
		external_slow_timer -= SandevistanTime.real_delta(raw_delta)
		slow_factor = 1.0 - external_slow
		delta *= slow_factor
		cd_delta *= slow_factor
	shield_timer = maxf(0.0, shield_timer - cd_delta)
	knockback_timer = maxf(0.0, knockback_timer - delta)
	hurt_stun = maxf(0.0, hurt_stun - delta)
	control_lock = maxf(0.0, control_lock - delta)
	push_timer = maxf(0.0, push_timer - delta)
	heal_power_timer = maxf(0.0, heal_power_timer - cd_delta)
	visual_time += delta
	attack_timer = maxf(0.0, attack_timer - cd_delta)
	attack_anim_timer = maxf(0.0, attack_anim_timer - delta)
	invulnerability_timer = maxf(0.0, invulnerability_timer - delta)
	sword_timer = maxf(0.0, sword_timer - cd_delta)
	grenade_timer = maxf(0.0, grenade_timer - cd_delta)
	dash_cooldown_timer = maxf(0.0, dash_cooldown_timer - delta)
	shadow_blink_cooldown_timer = maxf(0.0, shadow_blink_cooldown_timer - delta)
	stomp_cooldown_timer = maxf(0.0, stomp_cooldown_timer - cd_delta)
	var in_air := not is_on_floor()
	guard.tick(cd_delta, delta)
	_apply_vitrail_passives(delta)
	_handle_gravity(delta)
	if spawn_lock > 0.0:
		# Tout juste apparu : ni déplacement, ni saut, ni dash, ni attaque. Les appuis de ces 0,2 s sont perdus
		# (les actions ne partent qu'à l'appui) ; une touche de déplacement tenue reprend ensuite normalement.
		spawn_lock = maxf(0.0, spawn_lock - SandevistanTime.real_delta(raw_delta))
		velocity.x = 0.0
	else:
		_handle_move()
		_handle_jump()
		_handle_dash(delta)
		if hurt_stun <= 0.0:
			_handle_power_cast()
			_handle_tools()
	_update_camera(SandevistanTime.real_delta(raw_delta))
	var speed_factor := SandevistanTime.user_velocity_factor("player", SandevistanTime.PLAYER_SHARE) * slow_factor
	velocity *= speed_factor
	move_and_slide()
	velocity /= speed_factor
	_clamp_to_camera_edges()
	_try_yellow_stomp()
	if was_in_air and is_on_floor():
		sfx_land.play()
		_on_landed()
	was_in_air = not is_on_floor()
	_update_interactions()
	_update_gem_aura(delta)
	_update_visuals(delta)
	_update_ground_shadow()

## Petite ellipse sombre en pixels (même taille de pixel que le personnage).
func _make_ground_shadow() -> void:
	var w := 20
	var h := 5
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var dx := (x + 0.5 - w * 0.5) / (w * 0.5)
			var dy := (y + 0.5 - h * 0.5) / (h * 0.5)
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, Color(0.02, 0.02, 0.06, 1.0))
	ground_shadow = Sprite2D.new()
	ground_shadow.name = "GroundShadow"
	ground_shadow.texture = ImageTexture.create_from_image(img)
	ground_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ground_shadow.scale = Vector2(1.8, 1.8)
	ground_shadow.top_level = true            # posée au sol, elle ne suit pas le saut
	ground_shadow.z_index = -1
	ground_shadow.visible = false
	add_child(ground_shadow)

## Cherche le sol sous les pieds (décor seulement, pas les ennemis) et y pose l'ombre.
func _update_ground_shadow() -> void:
	if ground_shadow == null:
		_make_ground_shadow()
	var from := global_position + Vector2(0.0, FEET_Y - 2.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, SHADOW_FADE_DISTANCE + 2.0), collision_mask, [get_rid()])
	query.collide_with_areas = false
	var space := get_world_2d().direct_space_state
	var hit := {}
	for _i in 4:
		hit = space.intersect_ray(query)
		if hit.is_empty() or not (hit.collider is CharacterBody2D or hit.collider is RigidBody2D):
			break
		var skip: Array[RID] = query.exclude
		skip.append(hit.rid)
		query.exclude = skip
		hit = {}
	if hit.is_empty():
		ground_shadow.visible = false
		return
	var height: float = hit.position.y - (global_position.y + FEET_Y)
	var fade := clampf(1.0 - height / SHADOW_FADE_DISTANCE, 0.0, 1.0)
	ground_shadow.visible = fade > 0.0
	ground_shadow.global_position = Vector2(roundf(global_position.x), roundf(hit.position.y) - 2.0)   # posée sur la surface, pas dedans
	ground_shadow.modulate = Color(1, 1, 1, SHADOW_ALPHA * fade * visual_root.modulate.a)

func _handle_gravity(delta: float) -> void:
	if not is_on_floor() and not is_dashing:
		velocity.y += gravity * delta
		# Écrasement « Météore » : bas en l'air = plongée.
		if not meteor_diving and spawn_lock <= 0.0 and bool(power_manager.stomp_option().get("meteor", false)) and (Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)):
			meteor_diving = true
		if meteor_diving:
			velocity.y = maxf(velocity.y, 900.0)
		# Impulsion « Nuage » : maintenir saut en tombant = planer.
		elif power_manager.can_glide() and spawn_lock <= 0.0 and velocity.y > 90.0 and Input.is_action_pressed("jump"):
			velocity.y = 90.0
	if is_on_floor():
		jumps_left = _get_allowed_jump_count()
		stomp_combo = 0

## Appelé à l'atterrissage.
func _on_landed() -> void:
	if meteor_diving:
		meteor_diving = false
		_damage_enemies_around(global_position, 110.0, 3)
		var crater := PixelFx.spawn(get_parent(), "impact_large", global_position + Vector2(0, 21), Color(0.92, 0.88, 0.8))
		if crater != null:
			crater.position.y -= PixelFx.size_of("impact_large").y * 0.5
		PixelFx.spawn(get_parent(), "ring_medium", global_position, Color(1.0, 0.9, 0.4))
		shake_camera(8.0, 0.3)
	elif used_air_jump and power_manager.has_landing_shock():
		_damage_enemies_around(global_position, 90.0, 1)
		_spawn_stomp_explosion(global_position + Vector2(0, 14))
	used_air_jump = false

## Blesse tous les ennemis dans un rayon.
func _damage_enemies_around(center: Vector2, radius: float, damage: int) -> void:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not (enemy is Node2D) or not enemy.has_method("apply_hit"):
			continue
		if enemy.global_position.distance_to(center) > radius:
			continue
		var killed := false
		for _i in range(maxi(1, damage)):
			if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
				break
			killed = enemy.apply_hit(-1) or killed
		if killed:
			on_enemy_killed()

func _handle_move() -> void:
	if is_dashing:
		return
	if control_lock > 0.0:
		return             # sur une dalle qui bascule : la dalle impose la vitesse
	if knockback_timer > 0.0:
		velocity.x *= 0.95 # projeté : il glisse, sans contrôle
		return
	if guard.up:
		velocity.x = 0.0   # sort de protection : il reste planté
		return
	var input_direction := _get_horizontal_input()
	if input_direction != 0:
		facing = sign(input_direction)
	velocity.x = input_direction * move_speed * power_manager.green_speed_multiplier()
	if push_timer > 0.0:
		velocity.x += push_x
	if has_meta("wind_force"):
		velocity.x += float(get_meta("wind_force"))

func _get_horizontal_input() -> float:
	var axis := Input.get_axis("move_left", "move_right")
	if axis != 0.0:
		return axis
	var left_pressed := Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var right_pressed := Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	if left_pressed and not right_pressed:
		return -1.0
	if right_pressed and not left_pressed:
		return 1.0
	return 0.0

func _handle_jump() -> void:
	if control_lock > 0.0 or hurt_stun > 0.0 or locked_actions.has("jump"):
		return
	if Input.is_action_just_pressed("jump") and jumps_left > 0:
		var in_air := not is_on_floor()
		velocity.y = jump_force * (power_manager.air_jump_multiplier() if in_air else 1.0)
		if in_air:
			used_air_jump = true
			PixelFx.spawn(get_parent(), "puff", global_position + Vector2(0, 10.0), Color(1.0, 0.75, 0.9))   # Impulsion : nuage sous les pieds
		meteor_diving = false
		jumps_left -= 1
		sfx_jump.play()

func _handle_dash(delta: float) -> void:
	var dash_opt := power_manager.dash_option()
	var max_charges := int(dash_opt.get("charges", 1))
	if dash_cooldown_timer <= 0.0:
		dash_charges = max_charges
	dash_charges = mini(dash_charges, max_charges)
	if Input.is_action_just_pressed("dash") and not is_dashing and dash_charges > 0 and control_lock <= 0.0 and hurt_stun <= 0.0 and not locked_actions.has("dash") and power_manager.can_dash_ability():
		dash_charges -= 1
		dash_cooldown_timer = float(dash_opt.get("dash_cd", dash_cooldown)) * power_manager.green_cooldown_multiplier()
		dash_trail_timer = 0.0
		dash_hit_targets.clear()
		sfx_dash.play()
		var dash_dust := PixelFx.spawn(get_parent(), "impact_small", global_position + Vector2(-facing * 18.0, 10.0), Color(0.86, 0.78, 1.0, 0.85), facing < 0.0)
		if dash_dust != null:
			dash_dust.position.y -= 4.0
		if bool(dash_opt.get("invuln", false)):
			invulnerability_timer = maxf(invulnerability_timer, dash_duration + 0.12)
			_set_enemy_pass_through(true)
		if bool(dash_opt.get("blink", false)):
			# Téléportation courte : s'arrête au premier obstacle.
			_spawn_dash_trail(Color(0.75, 0.5, 1.0, 0.6))
			PixelFx.spawn(get_parent(), "ring_small", global_position, Color(0.75, 0.5, 1.0))
			move_and_collide(Vector2(facing * BLINK_DISTANCE, 0.0))
			PixelFx.spawn(get_parent(), "ring_small", global_position, Color(0.75, 0.5, 1.0))
			velocity = Vector2.ZERO
			invulnerability_timer = maxf(invulnerability_timer, 0.2)
		else:
			is_dashing = true
			dash_timer = dash_duration
			var speed_multiplier := power_manager.orange_dash_speed_multiplier()
			velocity = Vector2(facing * dash_speed * speed_multiplier, 0.0)
	if is_dashing:
		dash_trail_timer -= delta
		if dash_trail_timer <= 0.0:
			dash_trail_timer = 0.045
			_spawn_dash_trail(Color(0.55, 0.8, 1.0, 0.45))
		# Dash « Lame » : blesse les ennemis traversés (une fois par dash).
		if bool(dash_opt.get("blade", false)):
			for enemy in get_tree().get_nodes_in_group("enemy"):
				if enemy is Node2D and enemy.has_method("apply_hit") and not dash_hit_targets.has(enemy) and enemy.global_position.distance_to(global_position) <= 46.0:
					dash_hit_targets[enemy] = true
					if enemy.apply_hit(-1):
						on_enemy_killed()
		dash_timer -= delta
		if dash_timer <= 0:
			is_dashing = false
			_set_enemy_pass_through(false)

## Dash invincible : on traverse les ennemis.
func _set_enemy_pass_through(enabled: bool) -> void:
	for body in dash_exceptions:
		if is_instance_valid(body):
			remove_collision_exception_with(body)
	dash_exceptions.clear()
	if not enabled:
		return
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is PhysicsBody2D:
			add_collision_exception_with(enemy)
			dash_exceptions.append(enemy)

func _spawn_dash_trail(trail_color: Color) -> void:
	if character_sprite.texture == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = character_sprite.texture
	ghost.global_position = character_sprite.global_position
	ghost.global_rotation = character_sprite.global_rotation
	ghost.flip_h = character_sprite.flip_h
	ghost.scale = character_sprite.global_scale
	ghost.offset = character_sprite.offset
	ghost.z_index = character_sprite.z_index - 1
	ghost.modulate = trail_color
	get_tree().current_scene.add_child(ghost)
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.18)
	tween.tween_callback(ghost.queue_free)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_O and not locked_actions.has("sandevistan") and spawn_lock <= 0.0:
		_activate_sandevistan()

func _activate_sandevistan() -> void:
	if not is_physics_processing():
		return # jeu figé (menu, écran de victoire)
	if sandevistan_timer > 0.0:
		_end_sandevistan() # re-appui sur U : annulation
		return
	if GameState.sandevistan_cooldown_left > 0.0:
		return
	var model := power_manager.time_option() # gemme du Temps équipée
	if model.is_empty():
		return
	sandevistan_active_model = model
	sandevistan_timer = model["duration"]
	sandevistan_duration_total = model["duration"]
	sandevistan_elapsed = 0.0
	sandevistan_trail_timer = 0.0
	SandevistanTime.set_slow("player", float(model["slow"]))
	PixelFx.spawn(get_parent(), "ring_medium", global_position, Color(0.25, 0.92, 0.82))
	sfx_dash.play()

func _update_sandevistan(delta: float) -> void:
	if sandevistan_timer > 0.0 and power_manager.time_option().is_empty():
		_end_sandevistan() # gemme du Temps retirée pendant l'effet
	if sandevistan_timer > 0.0:
		sandevistan_timer -= delta
		sandevistan_elapsed += delta
		sandevistan_trail_timer -= delta
		if sandevistan_trail_timer <= 0.0:
			sandevistan_trail_timer = 0.06
			var hue := fmod(visual_time * 0.8, 1.0)
			_spawn_dash_trail(Color.from_hsv(hue, 0.7, 1.0, 0.5))
		if sandevistan_timer <= 0.0:
			_end_sandevistan()
	else:
		GameState.sandevistan_cooldown_left = maxf(0.0, GameState.sandevistan_cooldown_left - delta)

func _end_sandevistan() -> void:
	sandevistan_timer = 0.0
	GameState.sandevistan_cooldown_total = float(sandevistan_active_model.get("cooldown", 40.0))
	GameState.sandevistan_cooldown_left = GameState.sandevistan_cooldown_total
	SandevistanTime.clear_slow("player")

## Secousse de caméra (impacts de boss, coups reçus).
func shake_camera(strength: float, duration: float) -> void:
	if strength >= shake_strength or shake_time <= 0.0:
		shake_strength = strength
		shake_duration = maxf(0.01, duration)
		shake_time = duration

func snap_camera() -> void:
	camera.global_position.x = global_position.x + CAMERA_OFFSET.x
	camera.global_position.y = global_position.y + CAMERA_OFFSET.y
	camera.force_update_scroll() # sinon le bord d'écran invisible utilise l'ancienne vue

## Vitesse max de la caméra (px/s réels) : 115 % de la vitesse de course
## (bonus des vitraux compris), moins 90 % du ralenti du sandevistan.
func _camera_max_speed() -> float:
	var run_speed := move_speed * power_manager.green_speed_multiplier()
	var ratio := SandevistanTime.CAMERA_SPEED_RATIO - SandevistanTime.CAMERA_SHARE * SandevistanTime.own_slow("player")
	return run_speed * maxf(ratio, 0.05)

func _update_camera(real_dt: float) -> void:
	if shake_time > 0.0:
		shake_time -= real_dt
		var power := shake_strength * clampf(shake_time / shake_duration, 0.0, 1.0)
		camera.offset = Vector2(randf_range(-power, power), randf_range(-power, power))
	else:
		shake_strength = 0.0
		camera.offset = Vector2.ZERO
	if camera.zoom.y > 1.01:
		# Téléphone (caméra rapprochée) : l'écran ne montre plus toute la hauteur du niveau,
		# la caméra suit donc aussi le joueur en hauteur (en douceur, bornée par les limites).
		var target_y := global_position.y + CAMERA_OFFSET.y * 0.5
		camera.global_position.y = lerpf(camera.global_position.y, target_y, clampf(real_dt * 5.0, 0.0, 1.0))
	var target_x := global_position.x + CAMERA_OFFSET.x
	var diff := target_x - camera.global_position.x
	if absf(diff) > CAMERA_SNAP_DISTANCE:
		camera.global_position.x = target_x
		return
	var step := _camera_max_speed() * real_dt
	camera.global_position.x += clampf(diff, -step, step)

## Empêche le joueur d'aller à moins de ~7 m des bords de l'écran
## (sauf si la caméra est en butée au bout du niveau).
func _clamp_to_camera_edges() -> void:
	var half_w := get_viewport_rect().size.x * 0.5 / camera.zoom.x
	var center_x := camera.get_screen_center_position().x - camera.offset.x   # sans la secousse de caméra
	var min_x := center_x - half_w + CAMERA_EDGE_MARGIN
	var max_x := center_x + half_w - CAMERA_EDGE_MARGIN
	var cam_at_left_limit := center_x - half_w <= camera.limit_left + 1.0
	var cam_at_right_limit := center_x + half_w >= camera.limit_right - 1.0
	if global_position.x > max_x and not cam_at_right_limit:
		global_position.x = max_x
		velocity.x = minf(velocity.x, 0.0)
	elif global_position.x < min_x and not cam_at_left_limit:
		global_position.x = min_x
		velocity.x = maxf(velocity.x, 0.0)

func is_sandevistan_active() -> bool:
	return sandevistan_timer > 0.0

## Appelé par le niveau quand il est terminé : -50 % de la recharge totale.
func on_level_completed() -> void:
	if is_sandevistan_active():
		_end_sandevistan()
	GameState.reduce_sandevistan_cooldown(0.5)

func _exit_tree() -> void:
	if is_sandevistan_active():
		_end_sandevistan()
	SandevistanTime.clear_slow("player")
	if dying:
		_finish_death()                   # changement de scène pendant la mort : le ralenti ne reste pas
	SandevistanTime.clear_slow("death")

func _get_allowed_jump_count() -> int:
	return max_jumps + power_manager.blue_extra_jump_count()

func _handle_power_cast() -> void:
	if Input.is_action_just_pressed("power_primary") and attack_timer <= 0.0 and not locked_actions.has("power_primary"):
		attack_timer = attack_cooldown * _attack_cooldown_multiplier()
		var aim := _get_aim_direction()
		_play_attack_animation(_aim_faces_left(aim))
		sfx_attack.play()
		_fire_green_bolt(aim)
		if power_manager.has_riposte():
			_riposte_projectiles()
	if Input.is_action_just_pressed("power_secondary") and not locked_actions.has("power_secondary"):
		_use_secondary_power()

func _attack_nearby_enemies() -> void:
	var attack_power_id := _get_attack_power_id()
	var attack_multiplier := power_manager.black_corruption_attack_bonus()
	attack_multiplier *= GameState.get_dev_damage_multiplier()
	for body in interact_area.get_overlapping_bodies():
		if body.has_method("apply_hit") and global_position.distance_to(body.global_position) <= attack_range:
			if _shot_blocked(body.global_position):
				continue                       # un bloc ou une caisse nous sépare
			var killed := false
			if power_manager.black_forced_one_heart():
				killed = body.apply_hit(attack_power_id, true)
			else:
				var attack_hits := maxi(1, int(round(attack_multiplier)))
				for _i in range(attack_hits):
					killed = body.apply_hit(attack_power_id) or killed
			if killed:
				on_enemy_killed()

func _get_attack_power_id() -> int:
	if power_manager.has_power(POWER_IDS.RED_MIGHT):
		return POWER_IDS.RED_MIGHT
	if GameState.equipped_powers.size() > 0:
		return int(GameState.equipped_powers[0])
	return -1

## Recharge des attaques (tir, onde, grenade) : vitraux, puis bonus de vitesse d'attaque du semi-boss.
func _attack_cooldown_multiplier() -> float:
	return power_manager.green_cooldown_multiplier() * power_manager.orange_attack_cooldown_multiplier() * pow(0.5, float(attack_speed_stacks))

## Dégâts d'une attaque : multiplicateurs des vitraux, puis le bonus d'attaque du semi-boss.
func _attack_damage(base: int, mult: float = 1.0) -> int:
	return maxi(1, int(round(float(base) * mult * _outgoing_damage_multiplier()))) + bonus_attack

## Bonus du semi-boss : "heart" (+1 cœur), "attack" (+1 dégât), "speed" (recharge des attaques / 2).
func add_level_bonus(kind: String) -> void:
	match kind:
		"heart":
			bonus_hearts += 1
			current_health += 1
			max_health = maxi(max_health, current_health)
			_heal_fx(Color(1.0, 0.45, 0.5))
		"attack":
			bonus_attack += 1
		"speed":
			attack_speed_stacks += 1
			attack_timer *= 0.5
			sword_timer *= 0.5
			grenade_timer *= 0.5

func clear_level_bonuses() -> void:
	bonus_hearts = 0
	bonus_attack = 0
	attack_speed_stacks = 0

## Degats vers les ennemis : vitrail Noir (x2) et multiplicateur dev test.
func _outgoing_damage_multiplier() -> float:
	var frenzy := 1.0 + power_manager.frenzy_step() * float(frenzy_stacks)
	return power_manager.black_corruption_attack_bonus() * frenzy * GameState.get_dev_damage_multiplier()

## Gemmes changées en cours de niveau : les cœurs bonus ne restent pas.
func _on_gems_changed() -> void:
	var limit := maxi(_heart_cap() + power_manager.white_overheal(), GameState.get_level_start_health())
	if power_manager.black_heart_cap() > 0:
		limit = _heart_cap()
	current_health = mini(current_health, limit)

## Cœurs max selon les gemmes (3 de base).
func _heart_cap() -> int:
	var cap := maxi(1, 3 + power_manager.max_health_bonus())
	var black := power_manager.black_heart_cap()
	if black > 0:
		cap = mini(cap, black)
	return cap + bonus_hearts

## Petit texte d'état d'une gemme équipée, affiché dans le HUD (charges, recharge…).
func gem_status(power_id: int) -> String:
	match power_id:
		POWER_IDS.RED_MIGHT:
			if power_manager.shield_interval() > 0.0:
				return "bouclier pret" if shield_timer <= 0.0 else "bouclier %ds" % ceili(shield_timer)
		POWER_IDS.GREEN_NATURE:
			return "soin [P] pret" if heal_power_timer <= 0.0 else "soin %ds" % ceili(heal_power_timer)
		POWER_IDS.VIOLET_SHADOW:
			var max_charges := int(power_manager.dash_option().get("charges", 1))
			if max_charges > 1:
				return "dash %d/%d" % [dash_charges, max_charges]
			return "dash pret" if dash_charges > 0 else "dash %.1fs" % dash_cooldown_timer
		POWER_IDS.WHITE_LIGHT:
			var text := "%d/%d" % [white_kill_counter, power_manager.white_heal_kill_threshold()]
			if power_manager.has_phoenix():
				text += "  phenix " + ("utilise" if phoenix_used else "pret")
			return text
		POWER_IDS.BLACK_CORRUPTION:
			if power_manager.frenzy_step() > 0.0:
				return "frenesie x%d" % frenzy_stacks
		POWER_IDS.YELLOW_TIME:
			if stomp_combo > 1:
				return "combo x%d" % stomp_combo
		POWER_IDS.BLUE_VISION:
			return "sauts %d" % jumps_left
	return ""

## Réflexion « Riposte » : attaquer renvoie les projectiles ennemis proches.
func _riposte_projectiles() -> void:
	for proj in get_tree().get_nodes_in_group("enemy_projectile"):
		if proj is Node2D and proj.has_method("reflect_by_player") and int(proj.get("reflected_damage")) == 0 and proj.global_position.distance_to(global_position) <= 130.0:
			proj.reflect_by_player(3, false)

## Réflexion « Bouclier » : bloque un projectile si le bouclier est prêt.
func try_block_projectile() -> bool:
	var interval := power_manager.shield_interval()
	if interval <= 0.0 or shield_timer > 0.0:
		return false
	shield_timer = interval
	PixelFx.spawn(get_parent(), "ring_small", global_position, Color(1.0, 0.4, 0.4))   # bouclier : il encaisse
	PixelFx.spawn(get_parent(), "spark", global_position + Vector2(facing * 14.0, -6.0), Color(1.0, 0.6, 0.5))
	return true

## Poussée continue (vent) : s'ajoute au déplacement pendant `duration`.
func push(speed_x: float, duration: float) -> void:
	push_x = speed_x
	push_timer = duration

## Projection violente (attaque de boss) : `direction` -1 gauche, +1 droite.
func apply_knockback(direction: float, force_x: float, force_y: float, duration: float) -> void:
	velocity = Vector2(direction * force_x, force_y)
	knockback_timer = duration
	is_dashing = false
	meteor_diving = false

## Ralenti infligé par un boss (gemme Temps du boss).
func apply_external_slow(amount: float, duration: float) -> void:
	external_slow = clampf(amount, 0.0, 0.75)
	external_slow_timer = duration

## Vrai si un bloc du pont ou une caisse coupe la ligne entre le joueur et `target`.
func _shot_blocked(target: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(global_position, target)
	query.exclude = [get_rid()]
	for _i in 4:
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return false
		var collider: Object = hit["collider"]
		if collider is Node and (collider as Node).is_in_group("shot_blocker"):
			return true
		query.exclude = query.exclude + [hit["rid"]]
	return false

func _break_nearby_walls() -> void:
	for body in interact_area.get_overlapping_bodies():
		if body.has_method("break_with_force") and global_position.distance_to(body.global_position) <= attack_range:
			body.break_with_force(power_manager.black_corruption_attack_bonus())

func _update_interactions() -> void:
	for area in interact_area.get_overlapping_areas():
		if area.has_method("interact"):
			area.interact(self)

func take_damage(amount: int, _source_x: float) -> void:
	if GameState.dev_infinite_health or dying:
		return
	if invulnerability_timer > 0.0:
		return
	if guard != null and guard.try_block():
		if has_meta("hurt_by"):
			remove_meta("hurt_by")   # sa grenade : parée, rien à expliquer
		return
	current_health = maxi(min_health, current_health - amount)
	damage_taken_count += 1
	frenzy_stacks = 0
	if current_health > 0 or PixelFx.is_demonic(self):
		PixelFx.spawn(get_parent(), "blood", global_position + Vector2(0, -8))   # coup mortel sans vitrail noir : la fumée, pas de sang
	shake_camera(5.0, 0.2)
	invulnerability_timer = invulnerability_time
	# Mentchik n'est plus projeté par un coup : il accuse le choc sur place, ce sont les ennemis qui sont repoussés
	# (_repel_after_hit). Les attaques qui projettent exprès (onde, rocher, boss) passent par apply_knockback.
	velocity.x = 0.0
	knockback_timer = HURT_STUN
	hurt_stun = HURT_STUN
	hurt_blink = invulnerability_time
	is_dashing = false
	_play_hurt_animation()
	sfx_hurt.play()
	hurt.emit()
	if current_health > 0 or (power_manager.has_phoenix() and not phoenix_used):
		_repel_after_hit(amount)
	if current_health <= 0:
		# Régénération « Phénix » : une résurrection sur place par niveau.
		if power_manager.has_phoenix() and not phoenix_used:
			phoenix_used = true
			current_health = 2
			invulnerability_timer = 2.0
			var flame := PixelFx.spawn(get_parent(), "flame", global_position)   # Phénix : il renaît dans les flammes
			if flame != null:
				flame.position.y -= PixelFx.size_of("flame").y * 0.5 - 20.0
			shake_camera(7.0, 0.4)
			return
		_start_death()

## Plus de vie : ses attaques disparaissent tout de suite, il éclate en sang au ralenti (1 s réelle),
## puis `_respawn()` le fait réapparaître.
func _start_death() -> void:
	if dying:
		return
	dying = true
	death_real_time = 0.0
	death_game_time = 0.0
	if is_sandevistan_active():
		_end_sandevistan()
	clear_attacks()
	is_dashing = false
	meteor_diving = false
	velocity = Vector2.ZERO
	_clear_hurt_tint()
	visual_root.visible = false
	if ground_shadow != null:
		ground_shadow.visible = false
	death_frames = DEATH_PATHS if PixelFx.is_demonic(self) else VANISH_PATHS
	death_sprite = Sprite2D.new()
	death_sprite.name = "DeathBurst"
	death_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	death_sprite.scale = character_sprite.scale
	death_sprite.flip_h = facing < 0.0
	death_sprite.z_index = 5
	var first := load(death_frames[0])
	if first is Texture2D:
		death_sprite.texture = first
	get_parent().add_child(death_sprite)
	death_sprite.global_position = character_sprite.global_position
	death_fall_speed = 0.0
	death_ground_y = _ground_below_y()
	death_falling = not is_on_floor() and death_sprite.global_position.y + DEATH_FEET < death_ground_y - 1.0
	_show_game_over()
	shake_camera(6.0, 0.3)
	SandevistanTime.set_slow("death", DEATH_SLOW)

## Hauteur du sol (décor seulement, pas les ennemis) sous les pieds, ou INF au-dessus du vide.
func _ground_below_y() -> float:
	var from := global_position + Vector2(0.0, FEET_Y - 2.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 3000.0), collision_mask, [get_rid()])
	query.collide_with_areas = false
	var space := get_world_2d().direct_space_state
	for _i in 6:
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return INF
		if not (hit.collider is CharacterBody2D or hit.collider is RigidBody2D):
			return float(hit.position.y)
		var skip: Array[RID] = query.exclude
		skip.append(hit.rid)
		query.exclude = skip
	return INF

## « GAME OVER » en gros en haut de l'écran, police du jeu, qui apparaît en fondu et en zoom.
func _show_game_over() -> void:
	game_over_layer = CanvasLayer.new()
	game_over_layer.name = "GameOver"
	game_over_layer.layer = 40
	add_child(game_over_layer)
	game_over_label = Label.new()
	game_over_label.text = "GAME OVER"
	game_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	game_over_label.add_theme_font_override("font", load("res://fonts/PressStart2P-Regular.ttf"))
	game_over_label.add_theme_font_size_override("font_size", 64)
	game_over_label.add_theme_color_override("font_color", Color(0.95, 0.18, 0.2))
	game_over_label.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.04))
	game_over_label.add_theme_constant_override("outline_size", 14)
	game_over_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	game_over_label.add_theme_constant_override("shadow_offset_x", 5)
	game_over_label.add_theme_constant_override("shadow_offset_y", 5)
	game_over_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	game_over_label.offset_top = 110.0
	game_over_label.offset_bottom = 210.0
	game_over_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_over_label.modulate.a = 0.0
	game_over_layer.add_child(game_over_label)

func _update_death(raw_delta: float) -> void:
	death_real_time += SandevistanTime.real_delta(raw_delta)
	death_game_time += raw_delta
	if death_sprite != null and is_instance_valid(death_sprite):
		var idx := mini(int(death_game_time * DEATH_FPS), death_frames.size() - 1)
		if death_falling:
			var real_dt := SandevistanTime.real_delta(raw_delta)
			death_fall_speed += DEATH_FALL_GRAVITY * real_dt
			death_sprite.global_position.y += death_fall_speed * real_dt
			if death_sprite.global_position.y + DEATH_FEET >= death_ground_y:
				death_sprite.global_position.y = death_ground_y - DEATH_FEET   # posé au sol : la suite peut se jouer
				death_falling = false
			else:
				idx = mini(idx, int(DEATH_AIR_LAST["death" if death_frames == DEATH_PATHS else "vanish"]))
		var tex := load(death_frames[idx])
		if tex is Texture2D:
			death_sprite.texture = tex
	if game_over_label != null and is_instance_valid(game_over_label):
		var k := clampf(death_real_time / GAME_OVER_POP, 0.0, 1.0)
		var ease_k := 1.0 - pow(1.0 - k, 3.0)
		game_over_label.pivot_offset = game_over_label.size * 0.5
		game_over_label.scale = Vector2.ONE * lerpf(1.8, 1.0, ease_k)
		game_over_label.modulate.a = k
	_update_camera(SandevistanTime.real_delta(raw_delta))
	if death_real_time >= DEATH_DURATION:
		_finish_death()
		_respawn()

## Fin de l'animation de mort (ou sortie de scène pendant) : le temps revient à la normale.
func _finish_death() -> void:
	dying = false
	SandevistanTime.clear_slow("death")
	if death_sprite != null and is_instance_valid(death_sprite):
		death_sprite.queue_free()
	death_sprite = null
	if game_over_layer != null and is_instance_valid(game_over_layer):
		game_over_layer.queue_free()
	game_over_layer = null
	game_over_label = null
	visual_root.visible = true

## Un cœur perdu : les ennemis à moins de 2 m sont repoussés au-delà de 2 m. Le deuxième cœur perdu en moins de 5 s
## déclenche une onde plus forte : tout ce qui est à moins de 3 m part au-delà de 7 m et reste immobile 0,5 s.
## Les distances se comptent bord à bord ; les murs, le vide et les limites de l'arène arrêtent la poussée (Repel).
## Rend le nombre d'ennemis repoussés.
func _repel_after_hit(hearts: int) -> int:
	var now := Time.get_ticks_msec() / 1000.0
	for i in maxi(1, hearts):
		heart_loss_times.append(now)
	while not heart_loss_times.is_empty() and now - heart_loss_times[0] > REPEL_BURST_WINDOW:
		heart_loss_times.pop_front()
	var burst := heart_loss_times.size() >= 2
	if burst:
		heart_loss_times.clear()   # l'onde est partie : on recompte à partir de zéro
	var reach := REPEL_BURST_REACH if burst else REPEL_NEAR
	var push_to := REPEL_BURST_TO if burst else REPEL_NEAR
	var freeze := REPEL_BURST_FREEZE if burst else 0.0
	var pushed := 0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not (enemy is CharacterBody2D) or not enemy.has_method("repel_from") or enemy.is_queued_for_deletion():
			continue
		if Repel.gap(self, enemy) >= reach:
			continue
		var from_pos: Vector2 = enemy.global_position
		enemy.repel_from(self, push_to, freeze)
		pushed += 1
		PixelFx.spawn(get_parent(), "puff", from_pos)
	if pushed > 0 or burst:
		var wave := RepelWave.new()
		wave.strong = burst
		wave.radius = push_to + 24.0
		get_parent().add_child(wave)
		wave.global_position = global_position
	if burst:
		shake_camera(6.0, 0.25)
	return pushed

func _respawn() -> void:
	if dying:
		_finish_death()
	GameState.register_death()
	heart_loss_times.clear()
	if is_sandevistan_active():
		_end_sandevistan() # mort : le sandevistan s'arrête
	_clear_hurt_tint()
	clear_level_bonuses()                       # mort : les bonus du semi-boss sont perdus
	reset_cooldowns()                           # mort : toutes les recharges repartent de zéro
	clear_attacks()                             # mort : plus rien de ce qu'il a lancé ne blesse
	is_dashing = false
	dash_timer = 0.0
	used_air_jump = false                       # pas d'onde d'atterrissage héritée de la vie d'avant
	_begin_spawn_lock()
	current_health = _heart_cap()
	meteor_diving = false
	external_slow_timer = 0.0
	knockback_timer = 0.0
	hurt_stun = 0.0
	hurt_blink = 0.0
	global_position = spawn_position
	velocity = Vector2.ZERO
	snap_camera()
	invulnerability_timer = invulnerability_time
	respawned.emit()

## Toutes les capacités redeviennent prêtes : tir (classique et vers le bas), épée, grenade, dash, blink,
## piétinement, soin, bouclier, sort de protection et sandevistan (recharge gardée dans GameState).
func reset_cooldowns() -> void:
	attack_timer = 0.0
	sword_timer = 0.0
	grenade_timer = 0.0
	dash_cooldown_timer = 0.0
	dash_charges = int(power_manager.dash_option().get("charges", 1))
	shadow_blink_cooldown_timer = 0.0
	stomp_cooldown_timer = 0.0
	heal_power_timer = 0.0
	shield_timer = 0.0
	lightning_timer = 0.0
	if guard != null:
		guard.reset_charges()
	GameState.sandevistan_cooldown_left = 0.0

## Apparition : 0,2 s sans rien pouvoir faire. Le sort de protection attend aussi que S soit relâché,
## pour qu'un S tenu depuis la partie d'avant ne lève pas la bulle au bout des 0,2 s.
func _begin_spawn_lock() -> void:
	spawn_lock = SPAWN_LOCK_TIME
	velocity.x = 0.0
	if guard != null:
		guard.wait_release = true

## Mort : tout ce que le joueur a lancé disparaît tout de suite (tirs, ondes, épées, grenades qui roulent
## ou qui attendent d'exploser, tirs ennemis renvoyés). Chaque attaque est coupée sur-le-champ : sortie de
## ses groupes, signaux bloqués (plus de contact) et plus de traitement (plus de mèche ni de vol), puis libérée.
func clear_attacks() -> void:
	for attack in get_tree().get_nodes_in_group("player_attack"):
		if not is_instance_valid(attack):
			continue
		for group in attack.get_groups():
			attack.remove_from_group(group)
		attack.set_block_signals(true)
		attack.process_mode = Node.PROCESS_MODE_DISABLED
		if attack is CanvasItem:
			attack.visible = false
		attack.queue_free()

func _play_attack_animation(force_left: bool = facing < 0.0) -> void:
	facing = -1.0 if force_left else 1.0
	attack_anim_timer = 0.48
	is_attacking = true
	character_sprite.modulate = Color(1.0, 0.75, 0.75, 1.0)
	var tween := create_tween()
	tween.tween_interval(0.18)
	tween.finished.connect(func() -> void:
		character_sprite.modulate = Color(1, 1, 1, 1)
	)

func _update_visuals(_delta: float) -> void:
	visual_root.scale.x = 1.0
	_update_sprite_animation(_delta)
	# Teinte rouge après un coup : 1 s maximum, puis retour à la normale.
	if hurt_tint_timer > 0.0:
		hurt_tint_timer -= _delta
		character_sprite.modulate = Color(1.0, 0.6, 0.6, 1.0)
		if hurt_tint_timer <= 0.0:
			_clear_hurt_tint()
	# Intouchable après un coup : il clignote.
	if hurt_blink > 0.0:
		hurt_blink = maxf(0.0, hurt_blink - _delta)
		character_sprite.modulate.a = 0.35 if hurt_blink > 0.0 and fmod(hurt_blink, 0.16) < 0.08 else 1.0

func _play_hurt_animation() -> void:
	hurt_tint_timer = HURT_TINT_DURATION
	character_sprite.modulate = Color(1.0, 0.4, 0.4, 1.0)

func _clear_hurt_tint() -> void:
	hurt_tint_timer = 0.0
	character_sprite.modulate = Color(1, 1, 1, 1)

func _use_secondary_power() -> void:
	if power_manager.has_power(POWER_IDS.GREEN_NATURE) and heal_power_timer <= 0.0 and current_health < _heart_cap():
		current_health += 1
		_heal_fx(Color(0.6, 1.0, 0.6))
		heal_power_timer = HEAL_POWER_COOLDOWN * power_manager.green_cooldown_multiplier()

var corruption_tick := 0.0

func _apply_vitrail_passives(delta: float) -> void:
	if power_manager.black_heart_cap() > 0 or power_manager.max_health_bonus() < 0:
		current_health = mini(current_health, _heart_cap())
	if has_meta("in_corruption"):
		corruption_tick += delta
		if corruption_tick >= 1.0:
			corruption_tick = 0.0
			take_damage(1, global_position.x)

func _parry_nearby_projectiles() -> void:
	for area in interact_area.get_overlapping_areas():
		if area.has_method("deflect"):
			area.deflect(facing)

func _handle_tools() -> void:
	if Input.is_action_just_pressed("sword_throw") and sword_timer <= 0.0 and not locked_actions.has("sword_throw"):
		var wave_dir := _get_aim_direction()
		_play_attack_animation(_aim_faces_left(wave_dir))
		_cast_wave_arc(wave_dir)
		sword_timer = sword_cooldown * _attack_cooldown_multiplier()
	if Input.is_action_just_pressed("grenade_throw") and grenade_timer <= 0.0 and not locked_actions.has("grenade_throw"):
		_throw_grenade(_get_aim_direction())
		grenade_timer = grenade_cooldown * _attack_cooldown_multiplier()

## Tir [L] dans la direction visée (8 directions, voir _get_aim_direction). Sans visée : droit devant.
## Le style de tir des vitraux (croix, gerbe, double, étoile, lance) tourne avec la visée.
func _fire_green_bolt(aim_dir: Vector2 = Vector2.ZERO) -> void:
	var forward := aim_dir.normalized() if aim_dir != Vector2.ZERO else Vector2(facing, 0.0)
	var side := signf(forward.x) if forward.x != 0.0 else (facing if facing != 0.0 else 1.0)   # sens des gerbes
	match power_manager.shot_pattern():
		"cross":
			_spawn_bolt(forward)
			_spawn_bolt(-forward)
		"fan3":
			for deg in [-15.0, 0.0, 15.0]:
				_spawn_bolt(forward.rotated(deg_to_rad(deg) * side))
		"double":
			_spawn_bolt(forward, -9.0, 1.0, false, 1.0, -7.0 * side)
			_spawn_bolt(forward, -9.0, 1.0, false, 1.0, 7.0 * side)
		"fan5":
			for deg in [-30.0, -15.0, 0.0, 15.0, 30.0]:
				_spawn_bolt(forward.rotated(deg_to_rad(deg) * side))
		"star":
			_spawn_bolt(forward)
			_spawn_bolt(-forward)
			_spawn_bolt(forward.rotated(-PI * 0.5 * side))   # tir horizontal : le 3e part vers le haut
		"lance":
			_spawn_bolt(forward, -8.0, 2.0, true, 1.3)
		_:
			_spawn_bolt(forward)
	sfx_sword_throw.pitch_scale = 1.2
	sfx_sword_throw.play()
	shot_fired.emit(forward)

## Visée à 8 directions de [L], [M] et [K] : touches tenues (Z/Q/S/D, flèches, croix tactile).
## Haut ou bas combiné à gauche ou droite donne une diagonale ; sans touche, droit devant (côté regardé).
## Bas ne compte pas tant que le tir vers le bas est verrouillé (tutoriel). Au sol, S lève aussi le sort de
## protection : bas + tir tire vers le bas (ou en diagonale basse) sans faire tomber la bulle.
func _get_aim_direction() -> Vector2:
	var left := Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var right := Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var up := Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_UP)
	var down := not locked_actions.has("shot_down") and (Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
	return aim_from_keys(left, right, up, down, facing)

## Direction (normalisée) pour les touches tenues ; gauche + droite (ou haut + bas) s'annulent.
static func aim_from_keys(left: bool, right: bool, up: bool, down: bool, facing_x: float) -> Vector2:
	var x := int(right) - int(left)
	var y := int(down) - int(up)
	if x == 0 and y == 0:
		return Vector2(-1.0 if facing_x < 0.0 else 1.0, 0.0)
	return Vector2(x, y).normalized()

## Le personnage se tourne vers la visée ; tir droit vers le haut ou le bas : il garde son côté.
func _aim_faces_left(aim: Vector2) -> bool:
	if absf(aim.x) > 0.01:
		return aim.x < 0.0
	return facing < 0.0

## `lateral` : décalage perpendiculaire au tir (tir double).
func _spawn_bolt(dir: Vector2, y_offset: float = -8.0, damage_mult: float = 1.0, pierce: bool = false, speed_mult: float = 1.0, lateral: float = 0.0) -> void:
	var bolt := GREEN_BOLT_SCENE.instantiate()
	var n := dir.normalized()
	bolt.global_position = global_position + Vector2(26.0 * n.x, y_offset + 26.0 * n.y) + Vector2(-n.y, n.x) * lateral
	bolt.direction = 1.0 if n.x >= 0.0 else -1.0
	bolt.aim = n
	bolt.pierce = pierce
	bolt.speed *= speed_mult
	bolt.max_distance *= power_manager.shot_range_multiplier()
	bolt.owner_player = self
	bolt.damage = _attack_damage(bolt.damage, damage_mult)
	get_parent().add_child(bolt)

func _cast_wave_arc(aim_dir: Vector2) -> void:
	var use_dir := aim_dir.normalized()
	if use_dir.length() <= 0.01:
		use_dir = Vector2(facing, 0.0)
	var wave := WAVE_ARC_SCENE.instantiate()
	wave.global_position = global_position + Vector2(36.0 * use_dir.x, -6.0 + 18.0 * use_dir.y)
	wave.direction = use_dir
	wave.owner_player = self
	wave.damage = _attack_damage(wave.damage)
	get_parent().add_child(wave)
	if power_manager.fires_backward():
		var wave_back := WAVE_ARC_SCENE.instantiate()
		wave_back.global_position = global_position + Vector2(-36.0 * use_dir.x, -6.0 - 18.0 * use_dir.y)
		wave_back.direction = -use_dir
		wave_back.owner_player = self
		wave_back.damage = wave.damage
		get_parent().add_child(wave_back)
	sfx_sword_throw.pitch_scale = 0.9
	sfx_sword_throw.play()


## Grenade [K] lancée dans la direction visée (8 directions) : elle tombe, roule et explose 2 s après.
func _throw_grenade(aim_dir: Vector2 = Vector2.ZERO) -> void:
	var aim := aim_dir.normalized() if aim_dir != Vector2.ZERO else Vector2(facing, 0.0)
	var grenade := GRENADE_SCENE.instantiate()
	grenade.global_position = global_position + Vector2(20.0 * aim.x, -6.0 + 12.0 * aim.y)
	grenade.direction = -1.0 if aim.x < 0.0 else 1.0
	grenade.aim = aim
	grenade.owner_player = self
	grenade.self_damage = grenade_self_damage
	grenade.damage = _attack_damage(grenade.damage)
	get_parent().add_child(grenade)
	if power_manager.fires_backward():
		var grenade_back := GRENADE_SCENE.instantiate()
		grenade_back.global_position = global_position + Vector2(-20.0 * aim.x, -6.0 - 12.0 * aim.y)
		grenade_back.direction = -grenade.direction
		grenade_back.aim = -aim
		grenade_back.owner_player = self
		grenade_back.self_damage = grenade_self_damage
		grenade_back.damage = grenade.damage
		get_parent().add_child(grenade_back)
	sfx_grenade_throw.play()

func _strike_nearest_enemy() -> void:
	var nearest: Node2D
	var nearest_dist := 999999.0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is Node2D:
			var d := global_position.distance_to(enemy.global_position)
			if d < nearest_dist:
				nearest_dist = d
				nearest = enemy
	if nearest != null and nearest.has_method("apply_hit"):
		sfx_lightning.play()
		var hit_count := maxi(1, int(round(GameState.get_dev_damage_multiplier())))
		var killed := false
		for _i in range(hit_count):
			killed = nearest.apply_hit(POWER_IDS.YELLOW_TIME) or killed
		if killed:
			on_enemy_killed()

func heal(amount: int) -> void:
	current_health = mini(max_health, current_health + amount)

func on_enemy_killed() -> void:
	sfx_kill.play()
	if silent_kills:
		return
	GameState.register_enemy_kill()
	var threshold := power_manager.white_heal_kill_threshold()
	if threshold > 0:
		white_kill_counter += 1
		if white_kill_counter >= threshold:
			white_kill_counter = 0
			if current_health < _heart_cap() + power_manager.white_overheal():
				current_health += 1
				_heal_fx(Color(1, 1, 1))
	else:
		white_kill_counter = 0
	if power_manager.frenzy_step() > 0.0:
		frenzy_stacks = mini(frenzy_stacks + 1, 8)

func _try_yellow_stomp() -> void:
	var stomp_opt := power_manager.stomp_option()
	var bounce_kill := power_manager.has_bounce_kill()
	if stomp_opt.is_empty() and not bounce_kill:
		return
	if stomp_cooldown_timer > 0.0 or velocity.y <= 0.0:
		return
	for body in interact_area.get_overlapping_bodies():
		if not body.has_method("apply_hit"):
			continue
		if not (body is Node2D):
			continue
		var enemy := body as Node2D
		if enemy == null:
			continue
		var vertical_gap := enemy.global_position.y - global_position.y
		if vertical_gap < 18.0 or vertical_gap > 52.0:
			continue
		if absf(global_position.x - enemy.global_position.x) > 36.0:
			continue
		var combo := bool(stomp_opt.get("combo", false))
		var stomp_damage := int(stomp_opt.get("stomp_dmg", 1)) + (stomp_combo if combo else 0)
		var hit_pos := enemy.global_position
		var killed := false
		body.set_meta("stomped", true)                 # le tutoriel des Vitraux vérifie qu'on a bien écrasé
		for _i in range(maxi(1, stomp_damage)):
			if not is_instance_valid(body) or body.is_queued_for_deletion():
				break
			killed = body.apply_hit(POWER_IDS.YELLOW_TIME) or killed
		if killed:
			on_enemy_killed()
		_stomp_fx(body, hit_pos)
		if bool(stomp_opt.get("quake", false)):
			_damage_enemies_around(hit_pos, 120.0, 2)
		velocity.y = jump_force * maxf(0.55, float(stomp_opt.get("bounce", 0.55)))
		meteor_diving = false
		stomp_combo += 1
		if bounce_kill:
			jumps_left = _get_allowed_jump_count()
		stomp_cooldown_timer = 0.15 if (combo or stomp_opt.is_empty()) else 2.0
		break

## Choc au sol (atterrissage lourd) : poussière qui s'écarte, secousse.
func _spawn_stomp_explosion(at_position: Vector2) -> void:
	var dust := PixelFx.spawn(get_parent(), "impact_small", at_position, Color(0.92, 0.88, 0.8))
	if dust != null:
		dust.position.y -= PixelFx.size_of("impact_small").y * 0.5 - 8.0
	shake_camera(4.0, 0.18)

## Écrasement : l'ennemi s'aplatit, la poussière jaillit sous lui et le sang gicle.
func _stomp_fx(enemy: Node, hit_pos: Vector2) -> void:
	var ground := hit_pos + Vector2(0, 22)
	var dust := PixelFx.spawn(get_parent(), "impact_small", ground, Color(0.92, 0.88, 0.8))
	if dust != null:
		dust.position.y -= PixelFx.size_of("impact_small").y * 0.5
	var stone: bool = is_instance_valid(enemy) and enemy.has_method("is_stone") and enemy.is_stone()   # gargouille : pas de sang
	for i in (0 if stone else 2):
		var blood := PixelFx.spawn(get_parent(), "blood", hit_pos + Vector2(-10.0 + 20.0 * i, -6.0), Color.WHITE, i == 1)
		if blood != null:
			blood.scale *= 1.5
	shake_camera(6.0, 0.22)
	if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.has_node("VisualRoot"):
		var visual: Node2D = enemy.get_node("VisualRoot")
		var tw := visual.create_tween()
		tw.tween_property(visual, "scale:y", 0.3, 0.05)
		tw.tween_interval(0.12)
		tw.tween_property(visual, "scale:y", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Soin : petites croix qui montent.
func _heal_fx(color: Color) -> void:
	PixelFx.spawn(get_parent(), "heal", global_position + Vector2(0, -34), color)

## Particules de marche (poussière de course) : jamais avec le vitrail noir équipé.
func walk_particles_allowed() -> bool:
	return not power_manager.has_power(POWER_IDS.BLACK_CORRUPTION)

## Effets permanents des gemmes équipées (volutes, poussière de course, nuages du planeur).
func _update_gem_aura(delta: float) -> void:
	aura_timer -= delta
	if aura_timer > 0.0:
		return
	aura_timer = 0.16
	var feet := global_position + Vector2(0, 16)
	var walking := is_on_floor() and absf(velocity.x) > 8.0
	aura_tick += 1
	# Corruption : volutes sombres (rouges en frénésie), seulement à l'arrêt et une fois sur deux : rien en marchant.
	if power_manager.black_heart_cap() > 0 and not walking and aura_tick % 2 == 0:
		var tint := Color(1.0, 0.3, 0.4) if frenzy_stacks > 0 else Color(0.62, 0.35, 0.85)
		PixelFx.spawn(get_parent(), "wisp", global_position + Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 12.0)), tint)
	# Accélération : petite poussière verte discrète, une fois sur trois ; aucune avec le vitrail noir.
	if walk_particles_allowed() and power_manager.green_speed_multiplier() > 1.0 and walking and absf(velocity.x) > 200.0 and aura_tick % 3 == 0:
		var dust := PixelFx.spawn(get_parent(), "puff", feet + Vector2(-facing * 10.0, -6.0), Color(0.75, 1.0, 0.75, 0.4))
		if dust != null:
			dust.scale *= 0.6
	if power_manager.can_glide() and not is_on_floor() and velocity.y > 60.0 and Input.is_action_pressed("jump"):
		PixelFx.spawn(get_parent(), "puff", feet + Vector2(0, -8.0), Color(1.0, 0.85, 0.95, 0.9))               # Nuage : il plane
	if meteor_diving:
		PixelFx.spawn(get_parent(), "spark", global_position + Vector2(0, -20.0), Color(1.0, 0.9, 0.4))          # Météore : traînée

func _update_sprite_animation(delta: float) -> void:
	var key := _pick_animation_key()
	if key != current_anim_key:
		current_anim_key = key
		anim_time = 0.0
	var frames: Array = animation_frames.get(current_anim_key, [])
	if frames.is_empty():
		return
	var fps := float(animation_fps.get(current_anim_key, 8.0))
	anim_time += delta
	var idx := int(floor(anim_time * fps)) % frames.size()
	if current_anim_key == "hurt":
		idx = mini(int(floor(anim_time * fps)), frames.size() - 1)      # jouée une fois
	var tex: Texture2D = frames[idx]
	character_sprite.flip_h = _should_flip_animation(current_anim_key)
	if tex != null:
		character_sprite.texture = tex
	if current_anim_key == "shot_right":
		character_sprite.offset = Vector2(19.0, -16.0)
	elif current_anim_key == "shot_left":
		character_sprite.offset = Vector2(-19.0, -16.0)
	else:
		character_sprite.offset = Vector2.ZERO

func _pick_animation_key() -> String:
	if hurt_stun > 0.0 and (animation_frames["hurt"] as Array).size() > 0:
		return "hurt"
	if attack_anim_timer > 0.0:
		if facing < 0.0 and (animation_frames["shot_left"] as Array).size() > 0:
			return "shot_left"
		if (animation_frames["shot_right"] as Array).size() > 0:
			return "shot_right"
	if not is_on_floor():
		if facing < 0.0 and (animation_frames["jump_left"] as Array).size() > 0:
			return "jump_left"
		if (animation_frames["jump_right"] as Array).size() > 0:
			return "jump_right"
	if absf(velocity.x) > 8.0:
		if facing < 0.0 and (animation_frames["walk_left"] as Array).size() > 0:
			return "walk_left"
		if (animation_frames["walk_right"] as Array).size() > 0:
			return "walk_right"
	return "idle"

func _load_character_animation_folders() -> void:
	_load_known_animation_sets()
	var anim_dir := DirAccess.open("res://animation")
	if anim_dir == null:
		return
	var dirs := DirAccess.get_directories_at("res://animation")
	for d in dirs:
		var lower := d.to_lower()
		var key := ""
		if lower.contains("wait"):
			key = "idle"
		elif lower.contains("wald_right") or lower.contains("walk_right"):
			key = "walk_right"
		elif lower.contains("walk_left"):
			key = "walk_left"
		elif lower.contains("jump_right"):
			key = "jump_right"
		elif lower.contains("jump_left"):
			key = "jump_left"
		elif lower.contains("shot_left"):
			key = "shot_left"
		elif lower.contains("shot_right") or lower.contains("shot"):
			key = "shot_right"
		if key == "":
			continue
		var files: Array = Array(DirAccess.get_files_at("res://animation/%s" % d))
		files.sort_custom(_frame_name_sort)
		var frames: Array[Texture2D] = []
		for f: String in files:
			var lf: String = f.to_lower()
			if not (lf.ends_with(".png") or lf.ends_with(".webp")):
				continue
			# Un dossier « _left » peut contenir aussi des images « right » (et inversement) :
			# on ne garde que celles du bon côté, sinon l'animation alterne gauche/droite.
			if key.ends_with("_left") and lf.contains("right"):
				continue
			if key.ends_with("_right") and lf.contains("left"):
				continue
			var p := "res://animation/%s/%s" % [d, f]
			if not ResourceLoader.exists(p):
				continue
			var tex := load(p)
			if tex is Texture2D:
				frames.append(tex)
		if not frames.is_empty():
			animation_frames[key] = frames
	# fallback miroir gauche si absent
	if (animation_frames["walk_left"] as Array).is_empty() and (animation_frames["walk_right"] as Array).size() > 0:
		animation_frames["walk_left"] = animation_frames["walk_right"]
	if (animation_frames["jump_left"] as Array).is_empty() and (animation_frames["jump_right"] as Array).size() > 0:
		animation_frames["jump_left"] = animation_frames["jump_right"]
	if (animation_frames["shot_left"] as Array).is_empty() and (animation_frames["shot_right"] as Array).size() > 0:
		animation_frames["shot_left"] = animation_frames["shot_right"]
	if (animation_frames["idle"] as Array).size() > 0:
		character_sprite.texture = (animation_frames["idle"] as Array)[0]
	_finalize_animation_offsets()

func _load_known_animation_sets() -> void:
	_apply_animation_paths("idle", IDLE_PATHS)
	_apply_animation_paths("walk_right", WALK_RIGHT_PATHS)
	_apply_animation_paths("walk_left", WALK_LEFT_PATHS)
	_apply_animation_paths("jump_right", JUMP_RIGHT_PATHS)
	_apply_animation_paths("jump_left", JUMP_LEFT_PATHS)
	_apply_animation_paths("shot_right", SHOT_RIGHT_PATHS)
	_apply_animation_paths("shot_left", SHOT_LEFT_PATHS)
	_apply_animation_paths("hurt", HURT_PATHS)

func _apply_animation_paths(key: String, paths: Array) -> void:
	var frames: Array[Texture2D] = []
	for p: String in paths:
		if not ResourceLoader.exists(p):
			continue
		var tex := load(p)
		if tex is Texture2D:
			frames.append(tex)
	if not frames.is_empty():
		animation_frames[key] = frames

func _finalize_animation_offsets() -> void:
	var reference := Vector2.ZERO
	var idle_frames: Array = animation_frames.get("idle", [])
	if not idle_frames.is_empty():
		reference = _compute_anchor(idle_frames[0])
	else:
		for key in animation_frames.keys():
			var frames: Array = animation_frames[key]
			if not frames.is_empty():
				reference = _compute_anchor(frames[0])
				break
	for key in animation_frames.keys():
		var frames: Array = animation_frames[key]
		var offsets: Array[Vector2] = []
		for tex: Texture2D in frames:
			var anchor := _compute_anchor(tex)
			offsets.append(reference - anchor)
		animation_offsets[key] = offsets

func _compute_anchor(tex: Texture2D) -> Vector2:
	if tex == null:
		return Vector2.ZERO
	var img := tex.get_image()
	if img == null or img.is_empty():
		return Vector2(tex.get_width() * 0.5, tex.get_height())
	var width := img.get_width()
	var height := img.get_height()
	var min_x := width
	var max_x := -1
	var max_y := -1
	var band_start := int(height * 0.65)
	var band_sum_x := 0.0
	var band_count := 0
	for y in range(height):
		for x in range(width):
			if img.get_pixel(x, y).a <= 0.05:
				continue
			min_x = mini(min_x, x)
			max_x = maxi(max_x, x)
			max_y = maxi(max_y, y)
			if y >= band_start:
				band_sum_x += float(x)
				band_count += 1
	if max_x < 0 or max_y < 0:
		return Vector2(tex.get_width() * 0.5, tex.get_height())
	var anchor_x := (band_sum_x / float(band_count)) if band_count > 0 else (float(min_x + max_x) * 0.5)
	return Vector2(anchor_x, float(max_y))

static func _frame_name_sort(a: String, b: String) -> bool:
	return _extract_frame_index(a) < _extract_frame_index(b)

static func _extract_frame_index(name: String) -> int:
	var base := name.get_basename()
	var tokens := base.split("_", false)
	if tokens.is_empty():
		return 0
	var last := tokens[tokens.size() - 1]
	if last.is_valid_int():
		return int(last)
	return 0

func _should_flip_animation(anim_key: String) -> bool:
	if anim_key == "idle" or anim_key == "hurt":
		return facing < 0.0
	if not anim_key.ends_with("_left"):
		return false
	if anim_key == "walk_left":
		return (animation_frames["walk_left"] as Array) == (animation_frames["walk_right"] as Array)
	if anim_key == "jump_left":
		return (animation_frames["jump_left"] as Array) == (animation_frames["jump_right"] as Array)
	if anim_key == "shot_left":
		return (animation_frames["shot_left"] as Array) == (animation_frames["shot_right"] as Array)
	return false
