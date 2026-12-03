extends CharacterBody2D
## Le petit golem de pierre : un compagnon lâché par le Gardien. Il suit Mentchik jusqu'à la fin du niveau
## (ou jusqu'à la prochaine mort).
##   - Il marche moins vite que le joueur, mais presse le pas quand il est distancé ; coincé ou vraiment trop
##     loin, il s'enfonce dans le sol et ressort près du joueur : il finit toujours par le rattraper.
##   - Un obstacle sur son chemin (muret, caisse) : il saute dessus.
##   - Il prend l'aggro d'un seul ennemi à la fois, jamais d'un boss ni d'un Gardien : celui-là s'en prend à lui.
##   - Il a beaucoup de vie et frappe presque aussi fort que le joueur (1 dégât toutes les 0,75 s, contre 0,6 s).
##   - À l'entrée de la salle du boss, il file par le portail juste avant que les vantaux ne claquent
##     (rush_into_hall), puis se bat aussi contre le boss.

signal died

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")
const SPRITE_SCALE := 1.9
const HALF_HEIGHT := 15.0
const GRAVITY := 980.0
const WALK_SPEED := 150.0         # le joueur marche à 240
const RUN_SPEED := 340.0          # distancé, il accélère jusque-là
const FIGHT_RUN_SPEED := 250.0    # pour rejoindre un ennemi (ou le boss) qui est loin
const JUMP_SPEED := -480.0        # de quoi monter sur un muret (72 px au plus) ou une caisse
const FOLLOW_GAP := 64.0
const CATCH_UP_FROM := 230.0
const BURROW_DISTANCE := 1300.0
const STUCK_TIME := 1.6
const TAUNT_RANGE := 260.0
const TAUNT_LEASH := 460.0
const FOE_RANGE := 320.0
const PLAYER_LEASH := 560.0
const PUNCH_REACH := 46.0
const PUNCH_COOLDOWN := 0.75
const MAX_HEALTH := 14
const BOSS_HIT_DELAY := 0.45      # une attaque de boss le touche au bout de ce temps, s'il est à moins de BOSS_HIT_RANGE
const BOSS_HIT_RANGE := 130.0
const BAR_WIDTH := 30.0

var player: Node2D
var health := MAX_HEALTH
var facing := 1.0
var taunted: EnemyBase            # le seul ennemi dont il tient l'aggro
var free_roam := false            # dans la salle du boss : il ne reste plus dans les jambes du joueur
var roam_min_x := -100000.0       # dans la salle du boss : il ne s'occupe plus de ce qui est resté derrière le portail
var ignored_foe: Node2D           # une cible qu'il n'arrive pas à atteindre : il la laisse un moment
var ignore_timer := 0.0
var dashing := false              # il file par le portail
var punch_timer := 0.0
var punch_anim := 0.0
var hurt_timer := 0.0
var stuck_time := 0.0
var scan_timer := 0.0
var visual_time := 0.0
var boss_attacking := false       # le boss est en pleine attaque
var boss_attack_time := 0.0       # depuis combien de temps
var boss_attack_dodged := true    # cette attaque-là l'a déjà touché (ou ne le touchera plus)
var passed: Dictionary = {}       # les corps qu'il traverse déjà (joueur, ennemis, boss)
var sprite: Sprite2D
var shape_node: CollisionShape2D
var bar_root: Node2D
var bar_fill: ColorRect

func setup(player_ref: Node2D) -> void:
	player = player_ref

func _ready() -> void:
	add_to_group("companion")
	var shape := RectangleShape2D.new()
	shape.size = Vector2(24.0, HALF_HEIGHT * 2.0)
	shape_node = CollisionShape2D.new()
	shape_node.shape = shape
	add_child(shape_node)
	sprite = Sprite2D.new()
	sprite.texture = load("res://img/enemies/golem.png")
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.hframes = maxi(1, sprite.texture.get_width() / 44)
	sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	sprite.position = Vector2(0.0, HALF_HEIGHT - 17.0 * SPRITE_SCALE)     # dans l'image, le sol est à 17 px sous le centre
	add_child(sprite)
	bar_root = Node2D.new()
	bar_root.position = Vector2(-BAR_WIDTH * 0.5, -HALF_HEIGHT - 30.0)
	bar_root.z_index = 25
	bar_root.visible = false
	add_child(bar_root)
	var back := ColorRect.new()
	back.color = Color(0.0, 0.0, 0.0, 0.7)
	back.position = Vector2(-1.0, -1.0)
	back.size = Vector2(BAR_WIDTH + 2.0, 6.0)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_root.add_child(back)
	bar_fill = ColorRect.new()
	bar_fill.color = Color(0.45, 0.9, 1.0)
	bar_fill.size = Vector2(BAR_WIDTH, 4.0)
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_root.add_child(bar_fill)
	_pass_through_bodies()

func _physics_process(delta: float) -> void:
	visual_time += delta
	punch_timer = maxf(0.0, punch_timer - delta)
	punch_anim = maxf(0.0, punch_anim - delta)
	hurt_timer = maxf(0.0, hurt_timer - delta)
	ignore_timer = maxf(0.0, ignore_timer - delta)
	scan_timer -= delta
	if scan_timer <= 0.0:
		scan_timer = 0.25
		_pass_through_bodies()
		_update_taunt()
	if dashing or player == null or not is_instance_valid(player):
		_update_visuals()
		return
	_suffer_boss_attacks(delta)
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	var to_player := player.global_position.x - global_position.x
	var foe := _pick_foe()
	var goal_dx := 0.0
	var top_speed := WALK_SPEED
	if foe != null:
		var dx := foe.global_position.x - global_position.x
		if absf(dx) > _reach(foe) - 10.0:
			goal_dx = dx
			top_speed = lerpf(WALK_SPEED, FIGHT_RUN_SPEED, clampf((absf(dx) - 160.0) / 240.0, 0.0, 1.0))    # un ennemi loin : il presse le pas
		if dx != 0.0 and punch_anim <= 0.0:
			facing = signf(dx)
		_try_punch(foe)
	elif absf(to_player) > FOLLOW_GAP:
		goal_dx = to_player
		top_speed = lerpf(WALK_SPEED, RUN_SPEED, clampf((absf(to_player) - CATCH_UP_FROM) / 380.0, 0.0, 1.0))
	var wanted := signf(goal_dx) * top_speed
	velocity.x = move_toward(velocity.x, wanted, 1400.0 * delta)
	if wanted != 0.0 and foe == null:
		facing = signf(wanted)
	var before_x := global_position.x
	move_and_slide()
	if wanted != 0.0 and is_on_floor() and _blocked_by_obstacle(wanted):
		velocity.y = JUMP_SPEED                   # un muret, une caisse : il monte dessus
	# Coincé alors qu'il veut avancer, ou vraiment trop loin : il passe sous terre.
	if wanted != 0.0 and absf(global_position.x - before_x) < absf(wanted) * delta * 0.2:
		stuck_time += delta
	else:
		stuck_time = maxf(0.0, stuck_time - delta * 2.0)
	if foe != null and stuck_time > STUCK_TIME:
		ignored_foe = foe                         # il n'arrive pas jusqu'à lui : il le laisse
		ignore_timer = 4.0
		stuck_time = 0.0
		if foe == taunted:
			_release_taunt()
	if foe == null and (stuck_time > STUCK_TIME or absf(to_player) > BURROW_DISTANCE or global_position.y > player.global_position.y + 600.0):
		burrow_to(player.global_position + Vector2(0.0, 4.0))      # là où se tient le joueur : la place est libre à coup sûr
	_update_visuals()

## Un obstacle fixe (muret, caisse) lui barre la route dans le sens où il veut aller.
func _blocked_by_obstacle(wanted: float) -> bool:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().x * wanted < -0.5 and (hit.get_collider() is StaticBody2D or hit.get_collider() is AnimatableBody2D):
			return true
	return false

## Il ne bouscule personne : ni le joueur, ni les ennemis, ni les boss. Seul le décor l'arrête.
func _pass_through_bodies() -> void:
	for group in ["player", "enemy", "boss"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is PhysicsBody2D and not passed.has(node.get_instance_id()):
				passed[node.get_instance_id()] = true
				add_collision_exception_with(node)
				node.add_collision_exception_with(self)

## L'aggro : un seul ennemi à la fois, le plus proche, jamais un boss ni un Gardien.
func _update_taunt() -> void:
	if taunted != null:
		if not is_instance_valid(taunted) or taunted.is_queued_for_deletion() or taunted.health <= 0 or taunted.global_position.distance_to(global_position) > TAUNT_LEASH:
			_release_taunt()
	if taunted != null or dashing:
		return
	var best: EnemyBase
	var best_dist := TAUNT_RANGE
	for node in get_tree().get_nodes_in_group("enemy"):
		if not (node is EnemyBase) or node.is_in_group("boss") or node.is_in_group("miniboss") or node.is_queued_for_deletion():
			continue
		var enemy := node as EnemyBase
		if enemy.aggro_lock_timer > 0.0 or absf(enemy.global_position.y - global_position.y) > 130.0 or not _reachable(enemy):
			continue
		var dist := enemy.global_position.distance_to(global_position)
		if dist < best_dist:
			best_dist = dist
			best = enemy
	if best != null:
		taunted = best
		best.taunt_target = self

func _release_taunt() -> void:
	if taunted != null and is_instance_valid(taunted) and taunted.taunt_target == self:
		taunted.taunt_target = null
	taunted = null

## Celui qu'il va frapper : l'ennemi dont il tient l'aggro, sinon le plus proche à sa portée (boss réveillé compris).
func _pick_foe() -> Node2D:
	var leash := 100000.0 if free_roam else PLAYER_LEASH
	if taunted != null and is_instance_valid(taunted) and not taunted.is_queued_for_deletion() and _reachable(taunted) and taunted.global_position.distance_to(player.global_position) <= leash:
		return taunted
	var best: Node2D
	var best_dist := 100000.0 if free_roam else FOE_RANGE
	for node in get_tree().get_nodes_in_group("enemy"):
		if not (node is Node2D) or not node.has_method("apply_hit") or node.is_queued_for_deletion() or not node.is_physics_processing():
			continue
		if node.has_method("is_awake") and not node.is_awake():
			continue                              # le boss dort encore
		if not _reachable(node):
			continue
		if absf(node.global_position.y - global_position.y) > (150.0 if node.is_in_group("boss") else 110.0):
			continue
		if node.global_position.distance_to(player.global_position) > leash:
			continue
		var dist: float = absf(node.global_position.x - global_position.x)
		if dist < best_dist:
			best_dist = dist
			best = node
	return best

## Faux pour ce qui est resté de l'autre côté du portail, et pour la cible qu'il vient d'abandonner.
func _reachable(foe: Node2D) -> bool:
	if foe.global_position.x < roam_min_x:
		return false
	return ignore_timer <= 0.0 or foe != ignored_foe

func _reach(foe: Node2D) -> float:
	return PUNCH_REACH + (44.0 if foe.is_in_group("boss") else 0.0)

func _try_punch(foe: Node2D) -> void:
	if punch_timer > 0.0 or absf(foe.global_position.x - global_position.x) > _reach(foe):
		return
	if absf(foe.global_position.y - global_position.y) > (150.0 if foe.is_in_group("boss") else 70.0):
		return
	if foe.get("guarding") == true:
		return                                    # boss en garde : le coup serait renvoyé sur le joueur
	punch_timer = PUNCH_COOLDOWN
	punch_anim = 0.3
	PixelFx.spawn(get_parent(), "spark", global_position + Vector2(facing * 26.0, -4.0), Color(0.95, 0.9, 0.75))
	AudioSynth.play(get_parent(), AudioSynth.make_stomp_sfx(), 1.6, -10.0)   # poing de pierre
	var killed: bool = foe.apply_hit(-1)
	if killed and player != null and is_instance_valid(player) and player.has_method("on_enemy_killed"):
		player.on_enemy_killed()

## Le boss ne le vise jamais, mais à rester dans ses jambes le golem prend un coup à chacune de ses attaques.
func _suffer_boss_attacks(delta: float) -> void:
	for boss in get_tree().get_nodes_in_group("boss"):
		if not (boss is Node2D) or not boss.has_method("is_awake") or not boss.is_awake():
			continue
		var attacking: bool = boss.state == boss.State.ATTACK
		if attacking and not boss_attacking:
			boss_attack_time = 0.0
			boss_attack_dodged = false
		boss_attacking = attacking
		if not attacking or boss_attack_dodged:
			return
		boss_attack_time += delta
		if boss_attack_time >= BOSS_HIT_DELAY and absf(boss.global_position.x - global_position.x) < BOSS_HIT_RANGE and absf(boss.global_position.y - global_position.y) < 140.0:
			boss_attack_dodged = true
			take_damage(1, boss.global_position.x)
		return

## Les ennemis (et leurs tirs) le blessent comme ils blessent le joueur.
func take_damage(amount: int, _source_x: float) -> void:
	if hurt_timer > 0.0 or dashing or health <= 0:
		return
	health -= amount
	hurt_timer = 0.35
	PixelFx.spawn(get_parent(), "spark", global_position + Vector2(0.0, -8.0), Color(0.9, 0.85, 0.7))
	if health <= 0:
		_release_taunt()
		PixelFx.spawn(get_parent(), "rock_break", global_position + Vector2(0.0, -6.0))
		PixelFx.spawn(get_parent(), "puff", global_position + Vector2(0.0, -6.0))
		died.emit()
		queue_free()

## Il s'enfonce dans le sol et ressort à `at`.
func burrow_to(at: Vector2) -> void:
	PixelFx.spawn(get_parent(), "puff", global_position + Vector2(0.0, 6.0))
	global_position = at
	velocity = Vector2.ZERO
	stuck_time = 0.0
	PixelFx.spawn(get_parent(), "rock_break", global_position + Vector2(0.0, 6.0))
	PixelFx.spawn(get_parent(), "puff", global_position + Vector2(0.0, 6.0))

## Le combat de boss commence : il traverse le portail d'une traite, juste avant que les vantaux ne claquent.
## Trop loin, il surgit d'abord au pied du portail. `gate_x` : le bord gauche du portail ; `dest` : où il s'arrête.
func rush_into_hall(dest: Vector2, gate_x: float, time: float = 0.3) -> void:
	_release_taunt()
	dashing = true
	free_roam = true
	facing = 1.0
	velocity = Vector2.ZERO
	shape_node.set_deferred("disabled", true)
	if global_position.x < gate_x - 240.0:
		PixelFx.spawn(get_parent(), "puff", global_position + Vector2(0.0, 6.0))
		global_position = Vector2(gate_x - 240.0, dest.y)
		PixelFx.spawn(get_parent(), "rock_break", global_position + Vector2(0.0, 6.0))
	var tween := create_tween()
	tween.tween_property(self, "global_position", dest, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		dashing = false
		shape_node.disabled = false
		var dust := PixelFx.spawn(get_parent(), "impact_small", global_position + Vector2(0.0, HALF_HEIGHT))
		if dust != null:
			dust.position.y -= PixelFx.size_of("impact_small").y * 0.5
	)

func _update_visuals() -> void:
	var frame := 0
	if punch_anim > 0.2:
		frame = 4
	elif punch_anim > 0.0:
		frame = 5
	elif dashing or absf(velocity.x) > 8.0:
		frame = int(floor(visual_time * (14.0 if dashing or absf(velocity.x) > WALK_SPEED + 20.0 else 8.0))) % 4
	sprite.frame = clampi(frame, 0, sprite.hframes - 1)
	sprite.scale.x = SPRITE_SCALE * facing
	sprite.modulate = Color(1.0, 0.45, 0.4) if hurt_timer > 0.22 else Color(1, 1, 1)
	bar_root.visible = health < MAX_HEALTH
	bar_fill.size.x = BAR_WIDTH * clampf(float(health) / float(MAX_HEALTH), 0.0, 1.0)

func _exit_tree() -> void:
	_release_taunt()
