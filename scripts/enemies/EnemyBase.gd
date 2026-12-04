class_name EnemyBase
extends CharacterBody2D

const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const Repel = preload("res://scripts/enemies/Repel.gd")
const StoneDebris = preload("res://scripts/fx/StoneDebris.gd")
const FEET_Y := 15.0        # les pieds : le bas de la forme de collision (22 x 30, centrée)
# Les gargouilles sont en pierre : touchées, elles lâchent des éclats ; mortes, un tas de cailloux (pas de sang).
const STONE_KINDS := {
	"flyer": Color8(112, 108, 124),
	"jumper": Color8(112, 108, 124),
	"shooter": Color8(112, 108, 124),
	"imp": Color8(128, 118, 152),      # la petite gargouille du tutoriel des Vitraux, plus mauve
}
const GARGOYLE_FRAMES := [
	"res://animation/gargouille/gargouille1.webp",
	"res://animation/gargouille/gargouille2.webp",
	"res://animation/gargouille/gargouille3.webp",
	"res://animation/gargouille/gargouille4.webp"
]
const SPRITE_SCALE := 1.9   # taille des gargouilles à l'écran (assorties au mage)
enum EnemyState { PATROL, ALERT, CHASE, ATTACK, RECOVER }

@export var speed := 90.0
@export var chase_speed := 145.0
@export var health := 3
@export var patrol_distance := 120.0
@export var vision_range := 260.0
@export var vision_height := 90.0
@export var aggro_detection_range := 1400.0
@export var max_simultaneous_aggro := 5
@export var aggro_start_delay := 2.0
@export var attack_range := 34.0
@export var attack_damage := 1
@export var attack_cooldown := 0.9
@export var alert_duration := 0.45
@export var recover_duration := 0.35
@export var hit_stun_duration := 0.18
@export var hit_knockback := 230.0
@export var hit_hop_force := -160.0
@export var min_turn_interval := 0.5

var start_x := 0.0
var direction := 1.0
var attack_timer := 0.0
var state_timer := 0.0
var hit_stun_timer := 0.0
var state := EnemyState.PATROL
var visual_ref: Polygon2D
var eyes_ref: Polygon2D
var aura_ref: Polygon2D
var gargoyle_sprite: Sprite2D
var gargoyle_frames: Array[Texture2D] = []
var visual_time := 0.0
var hit_flash_timer := 0.0
var aggro_lock_timer := 0.0
var turn_timer := 0.0
const CRATE_BREAK_TIME := 2.5    # une caisse sur le chemin : l'ennemi la démolit
var path_walled := false         # un socle le sépare du joueur : il ne peut pas l'atteindre, il ne vient pas
var path_crate: Node2D           # la caisse la plus proche entre lui et le joueur
var crate_timer := 0.0
var burn_damage := 0.0           # brûlures cumulées (les bouches à feu), 1 = un point de vie
var taunt_target: Node2D         # le golem a pris son aggro : il s'en prend à lui, plus au joueur
var repel_freeze := 0.0          # repoussé par l'onde du joueur (2 cœurs perdus en 5 s) : immobile
var repel_saved_tint := Color(1, 1, 1)

func _ready() -> void:
	add_to_group("enemy")
	aggro_lock_timer = aggro_start_delay
	start_x = global_position.x
	if has_node("VisualRoot/Body"):
		visual_ref = $VisualRoot/Body
	if has_node("VisualRoot/Eyes"):
		eyes_ref = $VisualRoot/Eyes
	if has_node("VisualRoot/Aura"):
		aura_ref = $VisualRoot/Aura
	_setup_gargoyle_skin()

func _physics_process(delta: float) -> void:
	var time_scale := 1.0
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_node("PowerManager"):
		var pm: PowerManager = player.get_node("PowerManager")
		time_scale = pm.yellow_time_scale()
	var scaled_delta := delta * time_scale
	visual_time += delta
	attack_timer = maxf(0.0, attack_timer - scaled_delta)
	state_timer = maxf(0.0, state_timer - scaled_delta)
	hit_stun_timer = maxf(0.0, hit_stun_timer - scaled_delta)
	hit_flash_timer = maxf(0.0, hit_flash_timer - scaled_delta)
	aggro_lock_timer = maxf(0.0, aggro_lock_timer - scaled_delta)
	turn_timer = maxf(0.0, turn_timer - scaled_delta)
	if not is_on_floor():
		velocity.y += 980.0 * scaled_delta
	if repel_freeze > 0.0:
		# Immobilisé par l'onde du joueur : il ne bouge plus et n'attaque plus (il tombe quand même).
		repel_freeze = maxf(0.0, repel_freeze - delta)
		velocity.x = 0.0
		if repel_freeze <= 0.0:
			modulate = repel_saved_tint   # sa teinte d'avant (un bouclier du boss, par exemple)
		_update_visuals(false)
		move_and_slide()
		return
	# Provoqué par le golem : tant que celui-ci tient debout, c'est lui la cible.
	var target: Node2D = player
	if taunt_target != null:
		if is_instance_valid(taunt_target) and not taunt_target.is_queued_for_deletion():
			target = taunt_target
		else:
			taunt_target = null
	_scan_path(target)
	if aggro_lock_timer > 0.0:
		state = EnemyState.PATROL
	else:
		_update_state_machine(target)
	if hit_stun_timer <= 0.0:
		_apply_state_movement(target)
		_update_crate_break(scaled_delta)
		_avoid_fire()
	_custom_behavior(scaled_delta, target)
	velocity.x *= time_scale
	_update_visuals(state == EnemyState.CHASE or state == EnemyState.ATTACK)
	move_and_slide()

## Le joueur vient de perdre un cœur : l'ennemi est repoussé à `to_px` de lui (bord à bord) et,
## si `freeze` > 0, immobilisé ce temps-là. Rend la distance parcourue.
func repel_from(player: Node2D, to_px: float, freeze: float = 0.0) -> float:
	var moved := Repel.shove(self, player, to_px)
	if freeze > 0.0:
		if repel_freeze <= 0.0:
			repel_saved_tint = modulate
		repel_freeze = maxf(repel_freeze, freeze)
		modulate = repel_saved_tint * Color(0.6, 0.85, 1.0)   # bleuté le temps d'être immobilisé
		velocity.x = 0.0
	return moved

func apply_hit(power_id: int, force_kill: bool = false) -> bool:
	_play_hit_animation()
	# Bouclier donné par le boss (gemme de Réflexion) : il absorbe un coup.
	if int(get_meta("boss_shield", 0)) > 0:
		set_meta("boss_shield", int(get_meta("boss_shield")) - 1)
		modulate = Color(1, 1, 1)
		PixelFx.spawn(get_parent(), "spark", global_position, Color(1.0, 0.5, 0.45))
		return false
	var knock_dir := 1.0
	var hitter := get_tree().get_first_node_in_group("player") as Node2D
	if hitter != null and hitter.global_position.x > global_position.x:
		knock_dir = -1.0
	if is_stone():
		StoneDebris.chips(get_parent(), global_position + Vector2(0, -8), stone_color(), -1, knock_dir)   # pas de sang : des éclats
	else:
		PixelFx.spawn(get_parent(), "blood", global_position + Vector2(0, -8))
	if force_kill:
		health = 0
	elif _is_weak_to(power_id):
		health -= 2
	else:
		health -= 1
	var knock := 1.0
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		knock = sign(global_position.x - player.global_position.x)
	if knock == 0:
		knock = 1.0
	velocity.x = knock * hit_knockback
	velocity.y = hit_hop_force
	hit_stun_timer = hit_stun_duration
	if health <= 0:
		_play_death_sound()
		if is_stone():
			# Gargouille : elle s'effondre en un petit tas de cailloux (et quelques éclats, sans plus).
			StoneDebris.pile(get_parent(), global_position + Vector2(0, FEET_Y), stone_color(), self)
			StoneDebris.chips(get_parent(), global_position + Vector2(0, -6), stone_color(), 4, knock_dir)
			queue_free()
			return true
		# Mort d'une bête : grosse giclée.
		var burst := PixelFx.spawn(get_parent(), "blood", global_position + Vector2(0, -8))
		if burst != null:
			burst.scale *= 1.7
		if not has_meta("skin"):           # les gargouilles sont en pierre, pas les bêtes
			PixelFx.spawn(get_parent(), "rock_break", global_position + Vector2(0, -6))
		else:
			PixelFx.spawn(get_parent(), "puff", global_position + Vector2(0, -6))
		queue_free()
		return true
	return false

## Ce qui barre le chemin jusqu'au joueur, au niveau du sol : un socle (infranchissable) ou une caisse (cassable).
func _scan_path(player: Node2D) -> void:
	path_walled = false
	path_crate = null
	if player == null:
		return
	var lo := minf(global_position.x, player.global_position.x)
	var hi := maxf(global_position.x, player.global_position.x)
	for node in get_tree().get_nodes_in_group("shot_blocker"):
		if not (node is Node2D) or node.is_queued_for_deletion():
			continue
		var at: Vector2 = node.global_position
		if at.x <= lo or at.x >= hi or at.y > global_position.y + 40.0 or at.y < global_position.y - 200.0:
			continue
		if not node.is_in_group("crate"):
			path_walled = true
		elif path_crate == null or absf(at.x - global_position.x) < absf(path_crate.global_position.x - global_position.x):
			path_crate = node

## Collé à une caisse pendant qu'il poursuit le joueur : elle cède au bout de 2,5 s.
func _update_crate_break(delta: float) -> void:
	var chasing := state == EnemyState.CHASE or state == EnemyState.ATTACK
	var crate := path_crate
	if not chasing or crate == null or absf(crate.global_position.x - global_position.x) > 64.0 or absf(crate.global_position.y - global_position.y) > 70.0:
		crate_timer = 0.0
		return
	crate_timer += delta
	var visual := crate.get_node_or_null("Visual") as Sprite2D
	if visual != null:
		visual.offset = Vector2(randf_range(-0.7, 0.7), 0.0)      # elle tremble sous les coups
	if crate_timer >= CRATE_BREAK_TIME:
		crate_timer = 0.0
		PixelFx.spawn(get_parent(), "puff", crate.global_position + Vector2(0, -8))
		PixelFx.spawn(get_parent(), "rock_break", crate.global_position + Vector2(0, -8))
		crate.remove_from_group("shot_blocker")
		crate.queue_free()

## Bouche à feu allumée (ou qui va l'être) : on attend devant ; si on est dedans, on en sort au plus court.
func _avoid_fire() -> void:
	for vent in get_tree().get_nodes_in_group("flame_vent"):
		if not vent.is_dangerous():
			continue
		var dy: float = vent.global_position.y - global_position.y
		if dy < -30.0 or dy > 150.0:
			continue
		var dx: float = vent.global_position.x - global_position.x
		if absf(dx) < 46.0:
			velocity.x = (-1.0 if dx > 0.0 else 1.0) * chase_speed
		elif absf(dx) < 100.0 and velocity.x * dx > 0.0:
			velocity.x = 0.0

## Brûlure : rien ne s'affiche, la vie baisse (les fractions se cumulent).
func take_burn(amount: float) -> void:
	burn_damage += amount
	while burn_damage >= 1.0:
		burn_damage -= 1.0
		health -= 1
	if health <= 0:
		set_meta("boss_shield", 0)
		apply_hit(-1, true)

func _is_weak_to(_power_id: int) -> bool:
	return false

func _patrol() -> void:
	velocity.x = speed * direction
	if abs(global_position.x - start_x) > patrol_distance:
		_try_set_direction(-direction)

func _chase_player(player: Node2D) -> void:
	var target_dir: float = sign(player.global_position.x - global_position.x)
	if target_dir != 0.0:
		_try_set_direction(target_dir)
	velocity.x = direction * chase_speed

func _try_set_direction(target_dir: float) -> void:
	if target_dir == 0.0:
		return
	target_dir = 1.0 if target_dir > 0.0 else -1.0
	var current_dir := 1.0 if direction >= 0.0 else -1.0
	if target_dir == current_dir:
		return
	if turn_timer > 0.0:
		return
	direction = target_dir
	turn_timer = min_turn_interval

func _can_see_player(player: Node2D) -> bool:
	var delta := player.global_position - global_position
	return absf(delta.x) <= vision_range and absf(delta.y) <= vision_height

func _is_player_within_aggro_range(player: Node2D) -> bool:
	return global_position.distance_to(player.global_position) <= aggro_detection_range

## True si cet ennemi est dans le cadre visible de la camera (hors ecran = pas d'aggro).
func _is_enemy_in_camera_frame() -> bool:
	var vp := get_viewport()
	if vp == null:
		return true
	var cam := vp.get_camera_2d()
	if cam == null:
		return true
	var half_size := vp.get_visible_rect().size * 0.5
	var z := cam.zoom
	if z.x <= 0.0001:
		z.x = 1.0
	if z.y <= 0.0001:
		z.y = 1.0
	half_size.x /= z.x
	half_size.y /= z.y
	var center := cam.get_screen_center_position()
	var pad := 40.0
	return absf(global_position.x - center.x) <= half_size.x + pad and absf(global_position.y - center.y) <= half_size.y + pad

## Ennemi déjà dépassé (plus tôt dans le niveau, derrière le joueur) :
## il peut revenir te chercher même hors écran et de loin.
func _is_passed_by(player: Node2D) -> bool:
	return global_position.x < player.global_position.x

## Peut prendre l'aggro : visible à l'écran, ou déjà dépassé.
## Les ennemis hors écran PLUS LOIN dans le niveau ne viennent pas.
func _can_engage(player: Node2D) -> bool:
	return _is_enemy_in_camera_frame() or _is_passed_by(player)

func _has_aggro_slot(player: Node2D) -> bool:
	if aggro_lock_timer > 0.0:
		return false
	if player == taunt_target:
		return true
	var ranked: Array[Dictionary] = []
	for enemy_node in get_tree().get_nodes_in_group("enemy"):
		if not (enemy_node is EnemyBase):
			continue
		var enemy := enemy_node as EnemyBase
		if enemy == null:
			continue
		if enemy.path_walled or not enemy._can_engage(player):
			continue
		if not enemy._is_passed_by(player) and player.global_position.distance_to(enemy.global_position) > enemy.aggro_detection_range:
			continue
		ranked.append({
			"enemy": enemy,
			"dist": player.global_position.distance_to(enemy.global_position)
		})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("dist", 999999.0)) < float(b.get("dist", 999999.0))
	)
	var limit := maxi(1, max_simultaneous_aggro)
	for i in range(mini(limit, ranked.size())):
		var e: EnemyBase = ranked[i].get("enemy")
		if e == self:
			return true
	return false

func _try_attack_player(player: Node2D) -> void:
	if attack_timer > 0.0:
		return
	if not _has_aggro_slot(player):
		return
	if player.global_position.distance_to(global_position) > attack_range:
		return
	if player.has_method("take_damage"):
		_play_attack_animation()
		AudioSynth.play(get_parent(), AudioSynth.make_bite_sfx(), randf_range(0.9, 1.15), -4.0)
		player.take_damage(attack_damage, global_position.x)
		attack_timer = attack_cooldown
		state = EnemyState.ATTACK
		state_timer = 0.16

func _play_attack_animation() -> void:
	if visual_ref == null:
		if gargoyle_sprite != null:
			gargoyle_sprite.modulate = Color(0.9, 0.35, 0.35, 1.0)
		return
	var original_scale := visual_ref.scale
	visual_ref.color = Color(0.9, 0.35, 0.35, 1.0)
	if gargoyle_sprite != null:
		gargoyle_sprite.modulate = Color(0.9, 0.35, 0.35, 1.0)
	var tween := create_tween()
	tween.tween_property(visual_ref, "scale", Vector2(1.2, 0.9), 0.07)
	tween.tween_property(visual_ref, "scale", original_scale, 0.07)
	tween.finished.connect(func() -> void:
		visual_ref.color = Color(0.3, 0.2, 0.45, 1.0)
		if gargoyle_sprite != null:
			gargoyle_sprite.modulate = Color(1, 1, 1, 1)
	)

func _play_hit_animation() -> void:
	hit_flash_timer = 0.12
	if visual_ref != null:
		visual_ref.color = Color(1.0, 0.25, 0.25, 1.0)
	if gargoyle_sprite != null:
		gargoyle_sprite.modulate = Color(1.0, 0.25, 0.25, 1.0)

func _update_visuals(is_chasing: bool) -> void:
	if has_node("VisualRoot"):
		$VisualRoot.scale.x = direction
		$VisualRoot.position.y = sin(visual_time * 5.5) * 1.5
	if gargoyle_sprite != null:
		gargoyle_sprite.frame = clampi(_sprite_frame(), 0, gargoyle_sprite.hframes - 1)
		if hit_flash_timer <= 0.0:
			gargoyle_sprite.modulate = Color(1, 1, 1, 1)
	if visual_ref != null:
		visual_ref.rotation = sin(visual_time * 8.0) * 0.05
		if hit_flash_timer > 0.0:
			visual_ref.color = Color(1.0, 0.25, 0.25, 1.0)
		elif is_chasing:
			visual_ref.color = Color(0.55, 0.25, 0.32, 1.0)
		elif attack_timer <= 0.0:
			visual_ref.color = Color(0.3, 0.2, 0.45, 1.0)
	if eyes_ref != null:
		if state == EnemyState.ALERT:
			eyes_ref.color = Color(1.0, 0.75, 0.35, 1.0)
		elif is_chasing:
			eyes_ref.color = Color(1.0, 0.35, 0.35, 1.0)
		else:
			eyes_ref.color = Color(0.6, 0.85, 1.0, 1.0)
	if aura_ref != null:
		aura_ref.scale = Vector2.ONE * (1.0 + 0.1 * sin(visual_time * 3.0))
		if state == EnemyState.ALERT:
			aura_ref.color = Color(1.0, 0.65, 0.25, 0.2)
		elif is_chasing:
			aura_ref.color = Color(0.8, 0.22, 0.3, 0.2)
		else:
			aura_ref.color = Color(0.35, 0.45, 0.9, 0.16)

func _update_state_machine(player: Node2D) -> void:
	var can_see := false
	if player != null:
		var has_slot := _has_aggro_slot(player)
		can_see = has_slot and not path_walled and _can_engage(player) and (_is_passed_by(player) or _can_see_player(player) or _is_player_within_aggro_range(player))
		if player == taunt_target:
			can_see = not path_walled
	match state:
		EnemyState.PATROL:
			if can_see:
				state = EnemyState.ALERT
				state_timer = alert_duration
				_play_alert_sound()
		EnemyState.ALERT:
			if not can_see:
				state = EnemyState.PATROL
			elif state_timer <= 0.0:
				state = EnemyState.CHASE
		EnemyState.CHASE:
			if not can_see:
				state = EnemyState.RECOVER
				state_timer = recover_duration
		EnemyState.ATTACK:
			if state_timer <= 0.0:
				state = EnemyState.CHASE
		EnemyState.RECOVER:
			if can_see:
				state = EnemyState.CHASE
			elif state_timer <= 0.0:
				state = EnemyState.PATROL

func _apply_state_movement(player: Node2D) -> void:
	match state:
		EnemyState.PATROL:
			_patrol()
		EnemyState.ALERT:
			velocity.x = 0.0
		EnemyState.CHASE, EnemyState.ATTACK:
			if player != null:
				if _has_aggro_slot(player):
					_chase_player(player)
					_try_attack_player(player)
				else:
					velocity.x = 0.0
		EnemyState.RECOVER:
			velocity.x = speed * direction * 0.5

## Elle a repéré le joueur : un grognement (le Gardien a le sien, bien pire).
func _play_alert_sound() -> void:
	AudioSynth.play(get_parent(), AudioSynth.make_snarl_sfx(), randf_range(0.9, 1.3), -7.0)

func _play_death_sound() -> void:
	var sfx := AudioStreamPlayer.new()
	sfx.stream = AudioSynth.make_enemy_death_sfx()
	sfx.volume_db = -6.0
	get_tree().root.add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)

func _custom_behavior(_delta: float, _player: Node2D) -> void:
	pass

## Type de gargouille (img/enemies/<type>.png) : "flyer" volante, "jumper" sauteuse, "shooter" tireuse.
func _sprite_kind() -> String:
	return String(get_meta("skin", "flyer"))   # le tutoriel habille ses bêtes : "boar", "bird"

## Vrai pour les gargouilles (en pierre) ; faux pour les bêtes du tutoriel et le Gardien.
func is_stone() -> bool:
	return STONE_KINDS.has(_sprite_kind())

## Couleur de sa pierre (éclats, tas de cailloux).
func stone_color() -> Color:
	return STONE_KINDS.get(_sprite_kind(), Color8(112, 108, 124))

## Image à afficher (0 à 3). Volante : battement d'ailes.
func _sprite_frame() -> int:
	return int(floor(visual_time * 8.0)) % 4

func _setup_gargoyle_skin() -> void:
	if not has_node("VisualRoot"):
		return
	var path := "res://img/enemies/%s.png" % _sprite_kind()
	if not ResourceLoader.exists(path):
		return
	if visual_ref != null:
		visual_ref.visible = false
	if eyes_ref != null:
		eyes_ref.visible = false
	if aura_ref != null:
		aura_ref.visible = false
	gargoyle_sprite = Sprite2D.new()
	gargoyle_sprite.name = "GargoyleSprite"
	gargoyle_sprite.texture = load(path)
	gargoyle_sprite.hframes = maxi(1, gargoyle_sprite.texture.get_width() / 44)   # bandes d'images de 44 px
	gargoyle_sprite.centered = true
	# Dans l'image (44 x 40), le sol est à 17 px sous le centre et le corps un peu à gauche.
	gargoyle_sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	gargoyle_sprite.position = Vector2(6.0, 15.0 - 17.0 * SPRITE_SCALE)
	$VisualRoot.add_child(gargoyle_sprite)
	if _sprite_kind() == "flyer" or _sprite_kind() == "bird":
		# La volante flotte au-dessus du sol, avec son ombre dessous.
		gargoyle_sprite.position.y -= 12.0
		var shadow := Sprite2D.new()
		shadow.name = "GroundShadow"
		shadow.texture = load("res://img/enemies/shadow.png")
		shadow.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
		shadow.position = Vector2(0, 14.0)
		shadow.z_index = -1
		add_child(shadow)
