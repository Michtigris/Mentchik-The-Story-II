extends Node
const BossArena = preload("res://scripts/levels/BossArena.gd")
## Tests automatiques du jeu (gemmes, progression, sauvegarde, boss).
## Lancement : tools/run_tests.ps1  (utilise une sauvegarde de test, jamais la vraie).

const GemData = preload("res://scripts/core/GemData.gd")
const BossColossus = preload("res://scripts/enemies/BossColossus.gd")
const CrystalSpikes = preload("res://scripts/enemies/CrystalSpikes.gd")
const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")

var failures := 0
var checks := 0
var main: Node

func check(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("  ECHEC: ", what)

func section(title: String) -> void:
	print("== ", title)

func frames(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame

## Frappe le boss jusqu'à sa mort (en attendant pendant son passage en fureur, où il est intouchable).
func kill_boss(boss: Node) -> int:
	var hits := 0
	while is_instance_valid(boss) and boss.state != boss.State.DEAD and hits < 2000:
		if boss.state == boss.State.ATTACK and (boss.attack == "fury" or boss.attack == "revive"):
			await frames(2)
			continue
		boss.apply_hit(-1)
		hits += 1
	return hits

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _ready() -> void:
	if not OS.has_environment("MENTCHIK_TEST"):
		print("Refus : lance les tests avec tools/run_tests.ps1 (variable MENTCHIK_TEST), sinon la vraie sauvegarde serait modifiee.")
		get_tree().quit(2)
		return
	main = get_node("Main")
	await get_tree().process_frame
	test_gem_data()
	test_progression()
	test_gem_level_up_over_budget()
	test_save_round_trip()
	test_black_gem_manual_equip()
	test_review_regressions()
	test_time_rules()
	await test_arena_platforms_and_boss_sande()
	await test_arena_per_element()
	await test_boss_gem_roll()
	await test_all_gem_options()
	await test_boss_fight()
	await test_death_in_arena()
	await test_victory_is_safe()
	await test_hall_and_hurt()
	test_boss_abilities_rules()
	test_crystal_spikes_plan()
	await test_boss_with_all_gems()
	await test_level_recap()
	await test_traps()
	await test_random_corridor()
	await test_shot_blockers()
	await test_reflection_only_on_real_return()
	await test_restart_prompt()
	await test_enemy_obstacles()
	await test_gargoyle_stone_debris()
	await test_guardian_and_golem()
	await test_ground_wave_stays_on_ground()
	await test_falling_stones_hit_airborne()
	await test_golem_wear_and_swat()
	await test_down_shot()
	await test_eight_way_aim()
	await test_black_gem_dark_attacks()
	await test_grenade_rolls()
	await test_wave_arc_falloff()
	await test_guard_spell()
	await test_cooldowns_reset_on_death()
	await test_attacks_cleared_on_death()
	await test_spawn_lock()
	await test_death_animation()
	await test_repel_on_hurt()
	await test_tutorial()
	await test_gem_tutorial()
	await test_tutorial_without_gems()
	await test_pause_menu()
	await test_fade_covers_screen()
	await test_updater()
	GameState.reset_for_new_adventure()
	print("")
	print("RESULTAT: %d verifications, %d echec(s)" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)

## L'onde de choc court sur la surface où le coup est frappé (le pont, une dalle) et s'éteint au bord ;
## elle ne touche que dans sa crête dessinée, jamais au-dessus ni en dessous.
func test_ground_wave_stays_on_ground() -> void:
	section("Onde de choc : au sol, jamais en l'air, touche seulement dans sa crete")
	var GroundWave = load("res://scripts/enemies/GroundWave.gd")
	var Boulder = load("res://scripts/enemies/Boulder.gd")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	var floor_top: float = level.get_node("Ground").global_position.y - 40.0
	var x0 := 900.0
	var slab_top := floor_top - 120.0
	level._add_platform(Vector2(x0 + 100.0, slab_top + 10.0), 200.0)   # une dalle de x0 à x0 + 200, 120 px au-dessus du sol
	await frames(2)
	p.set_physics_process(false)
	GameState.dev_infinite_health = false
	# La crête : touche un joueur debout dessus, pas un joueur qui saute par-dessus, ni un joueur 3 m plus bas.
	var probe = GroundWave.new()
	level.add_child(probe)
	probe.global_position = Vector2(x0 + 600.0, floor_top)
	check(probe.touches(Vector2(x0 + 600.0, floor_top - 21.0)), "onde : touche un joueur debout dans la crete")
	check(not probe.touches(Vector2(x0 + 600.0, floor_top - 21.0 - 40.0)), "onde : un saut passe au-dessus")
	check(not probe.touches(Vector2(x0 + 640.0, floor_top - 21.0)), "onde : rien a cote de la crete")
	check(not probe.touches(Vector2(x0 + 600.0, floor_top + 120.0)), "onde : rien sous son sol")
	probe.queue_free()
	# Frappée sur la dalle : l'onde court au ras de la dalle, s'éteint au bord, et épargne le joueur au sol dessous.
	p.invulnerability_timer = 0.0
	p.global_position = Vector2(x0 + 260.0, floor_top - 21.0)
	var hits: int = p.damage_taken_count
	var wave = GroundWave.new()
	wave.direction = 1.0
	wave.speed = 300.0
	wave.max_x = x0 + 900.0
	level.add_child(wave)
	wave.global_position = Vector2(x0 + 120.0, slab_top)
	var last_x := 0.0
	var stayed_on_slab := true
	for _i in 120:
		await get_tree().physics_frame
		if not is_instance_valid(wave) or wave.is_queued_for_deletion():
			break
		last_x = wave.global_position.x
		stayed_on_slab = stayed_on_slab and absf(wave.global_position.y - slab_top) < 0.5
	check((not is_instance_valid(wave) or wave.is_queued_for_deletion()) and stayed_on_slab and last_x <= x0 + 186.0,
		"onde nee sur la dalle : elle s'eteint au bord (x=%d, bord=%d)" % [int(last_x - x0), 200])
	check(p.damage_taken_count == hits, "onde nee sur la dalle : le joueur au sol dessous n'est pas touche")
	# Au sol : elle passe sous la dalle sans toucher le joueur perché, puis touche le joueur resté au sol.
	p.global_position = Vector2(x0 + 100.0, slab_top - 21.0)
	wave = GroundWave.new()
	wave.direction = 1.0
	wave.speed = 300.0
	wave.max_x = x0 + 900.0
	level.add_child(wave)
	wave.global_position = Vector2(x0 - 60.0, floor_top)
	var moved := false
	for _i in 200:
		await get_tree().physics_frame
		if not is_instance_valid(wave) or wave.is_queued_for_deletion():
			break
		if not moved and wave.global_position.x > x0 + 260.0:
			check(p.damage_taken_count == hits, "onde au sol : le joueur sur la dalle au-dessus n'est pas touche")
			moved = true
			p.invulnerability_timer = 0.0
			p.global_position = Vector2(x0 + 450.0, floor_top - 21.0)
		if p.damage_taken_count != hits:
			break
	check(moved and p.damage_taken_count == hits + 1, "onde au sol : elle court sous la dalle et touche le joueur au sol")
	if is_instance_valid(wave):
		wave.queue_free()
	# Le bloc du Gardien lanceur : il roule sur la dalle et se brise au bord au lieu de rebondir dans le vide.
	p.global_position = Vector2(x0 + 700.0, floor_top - 21.0)
	var block = Boulder.new()
	block.direction = 1.0
	block.speed = 300.0
	block.max_x = x0 + 900.0
	level.add_child(block)
	block.global_position = Vector2(x0 + 120.0, slab_top)
	var block_x := 0.0
	for _i in 120:
		await get_tree().physics_frame
		if not is_instance_valid(block) or block.is_queued_for_deletion():
			break
		block_x = block.global_position.x
	check((not is_instance_valid(block) or block.is_queued_for_deletion()) and block_x <= x0 + 186.0, "le bloc roulant se brise au bord de la dalle (x=%d)" % int(block_x - x0))
	p.set_physics_process(true)
	GameState.dev_infinite_health = true
	# Butin du Gardien : point de coût, attaque et vitesse ont chacun leur image, plus celle du vitrail.
	for loot in ["cost", "attack", "speed"]:
		level._drop_loot(loot, Vector2(x0 + 300.0, floor_top - 60.0))
		var tex: Texture2D = level.loot_pickup.gem_sprite.texture
		check(tex != null and tex.resource_path == "res://img/loot/%s.png" % loot, "butin « %s » : sa propre icone, pas le vitrail (%s)" % [loot, tex.resource_path if tex != null else "rien"])
	level._clear_loot_pickup()

## Le golem sans barre de vie : sa pierre se fissure puis se creuse ; le compteur du revers du boss ; sa mort en morceaux.
func test_golem_wear_and_swat() -> void:
	section("Golem : usure de la pierre, revers du boss, mort en morceaux")
	var Golem = load("res://scripts/companions/StoneGolem.gd")
	var M: int = Golem.MAX_HEALTH
	check(Golem.texture_state(M) == 0 and Golem.texture_state(int(ceil(M * 0.67))) == 0, "au-dessus de 66 % de vie : pierre intacte")
	check(Golem.texture_state(67, 100) == 0 and Golem.texture_state(65, 100) == 1 and Golem.texture_state(34, 100) == 1, "entre 33 et 66 % : petites fissures")
	check(Golem.texture_state(32, 100) == 2 and Golem.texture_state(1, M) == 2, "sous 33 % : creux et eclats manquants")
	var tex: Texture2D = load("res://img/enemies/golem.png")
	check(tex.get_height() == 40 * 3 and tex.get_width() == 44 * 6, "golem.png : 6 images sur 3 lignes (intact, fissure, creuse)")
	var debris_tex: Texture2D = load("res://img/enemies/golem_debris.png")
	check(debris_tex != null and debris_tex.get_width() == 44 * 5, "golem_debris.png : ses 5 pieces")
	var root := Node2D.new()
	add_child(root)
	var ground := StaticBody2D.new()
	var ground_shape := CollisionShape2D.new()
	ground_shape.shape = RectangleShape2D.new()
	ground_shape.shape.size = Vector2(4000.0, 40.0)
	ground.add_child(ground_shape)
	ground.position = Vector2(0.0, 220.0)
	root.add_child(ground)
	var buddy := Node2D.new()
	buddy.position = Vector2(-60.0, 180.0)
	root.add_child(buddy)
	var golem = Golem.new()
	golem.setup(buddy)
	golem.position = Vector2(0.0, 180.0)
	root.add_child(golem)
	await frames(10)
	var bars := 0
	for child in golem.get_children():
		if child is ColorRect or (child is Node2D and child.get_child_count() > 0 and child.get_child(0) is ColorRect):
			bars += 1
	check(bars == 0, "plus de barre de vie au-dessus du golem")
	var rows := []
	for hp in [M, int(M * 0.5), 1]:
		golem.health = hp
		golem._update_visuals()
		rows.append(golem.sprite.frame / golem.sprite.hframes)
	check(rows == [0, 1, 2], "sa texture suit sa vie : intact, fissure, creuse (lignes %s)" % str(rows))
	golem.health = M
	# Le compteur : au 2e ou 3e coup porte, le boss lui doit un revers ; un boss occupe le donne plus tard.
	var stub_script := GDScript.new()
	stub_script.source_code = "extends Node2D
var free_hands := true
var calls := 0
func swat_companion(_c: Node2D) -> bool:
	if not free_hands:
		return false
	calls += 1
	return true
"
	stub_script.reload()
	var stub: Node2D = stub_script.new()
	root.add_child(stub)
	var needed_seen := {}
	for round_i in 12:
		var needed: int = golem.boss_hits_needed
		needed_seen[needed] = true
		for _h in needed - 1:
			golem.register_boss_hit(stub)
		var early: int = stub.calls
		golem.register_boss_hit(stub)
		if early != round_i or stub.calls != round_i + 1 or golem.boss_hits != 0:
			check(false, "revers au bout de %d coups exactement (appels %d -> %d)" % [needed, early, stub.calls])
			break
	check(needed_seen.keys().all(func(n): return n == 2 or n == 3) and stub.calls == 12, "le boss repond tous les 2 ou 3 coups, puis le compteur repart (vus : %s)" % str(needed_seen.keys()))
	stub.free_hands = false
	var calls_before: int = stub.calls
	for _h in golem.boss_hits_needed:
		golem.register_boss_hit(stub)
	check(stub.calls == calls_before and golem.swat_boss == stub, "boss en pleine attaque : le revers attend")
	stub.free_hands = true
	golem._ask_for_swat()
	check(stub.calls == calls_before + 1 and golem.swat_boss == null and golem.boss_hits == 0, "il le donne des qu'il a les mains libres")
	# Le revers : des degats, un vol plane sur le cote, puis il se releve.
	var x0: float = golem.global_position.x
	golem.knock_away(1.0)
	check(golem.health == M - Golem.BOSS_SWAT_DAMAGE and golem.knocked > 0.0 and golem.velocity.x > 0.0, "revers : %d degats et projete du cote du coup" % Golem.BOSS_SWAT_DAMAGE)
	await wait(0.4)
	check(golem.global_position.x > x0 + 60.0 and absf(golem.sprite.rotation) > 0.5, "il vole sur le cote en basculant (x +%d)" % int(golem.global_position.x - x0))
	await wait(Golem.KNOCK_TIME)
	check(golem.knocked == 0.0 and is_equal_approx(golem.sprite.rotation, 0.0), "il se releve")
	# Sa mort : il se desassemble, les blocs tombent au sol, puis s'effacent.
	golem.health = 1
	golem.hurt_timer = 0.0
	golem.take_damage(1, 0.0)
	await frames(2)
	var debris: Node = null
	for child in root.get_children():
		if child.get_script() == load("res://scripts/companions/GolemDebris.gd"):
			debris = child
	check(not is_instance_valid(golem) and debris != null and debris.pieces.size() == 5, "mort : il se desassemble en 5 blocs")
	if debris != null:
		await wait(2.0)
		var on_floor := 0
		for piece in debris.pieces:
			var bottom: float = debris.position.y + piece["sprite"].position.y + float(piece["half"])
			if absf(bottom - 200.0) < 3.0:
				on_floor += 1
		check(on_floor == 5, "les blocs se sont ecroules au sol (%d/5)" % on_floor)
		await wait(3.5)
		check(not is_instance_valid(debris), "les debris s'effacent apres un moment")
	root.queue_free()
	await frames(2)

func test_guardian_and_golem() -> void:
	section("Niveau allonge, Gardien (semi-boss), butin, bonus, golem de pierre")
	var LC = load("res://scripts/levels/LevelController.gd")
	var Golem = load("res://scripts/companions/StoneGolem.gd")
	check(LC.miniboss_loot(0.0) == "cost" and LC.miniboss_loot(0.399) == "cost" and LC.miniboss_loot(0.4) == "bonus" and LC.miniboss_loot(0.699) == "bonus"
		and LC.miniboss_loot(0.7) == "gem" and LC.miniboss_loot(0.849) == "gem" and LC.miniboss_loot(0.85) == "" and LC.miniboss_loot(0.999) == "",
		"butin : 40 % cout, 30 % bonus, 15 % vitrail, 15 % rien")
	check(LC.LOOT_BONUSES == ["heart", "attack", "speed", "golem"], "bonus : coeur, attaque, vitesse d'attaque ou golem")
	check(LC.ARENA_LEFT - LC.FORECOURT - 330.0 >= 3260.0 * 1.2 and LC.ARENA_LEFT - LC.FORECOURT - 330.0 <= 3260.0 * 1.5, "le couloir est plus long de 20 a 50 %")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	GameState.dev_infinite_health = true
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var floor_top: float = level.get_node("Ground").global_position.y - 40.0
	var feet_y := floor_top - 21.0
	# Couloir tire au sort : le Gardien est au milieu, sur un troncon sans muret.
	level.procedural = true
	var mid: float = (330.0 + level.ARENA_LEFT - level.FORECOURT) * 0.5
	var centered := true
	var clear_room := true
	for seed_value in [3, 11, 12, 99, 2024]:
		level._rebuild_corridor(seed_value)
		await frames(2)
		var guards := 0
		for def in level.enemy_spawn_defs:
			if def["scene"] == level.miniboss_scene:
				guards += 1
		if guards != 1 or absf(level.miniboss_x - mid) > 600.0:
			centered = false
		for node in level.corridor_nodes:
			if node is Node2D and node.is_in_group("shot_blocker") and not node.is_queued_for_deletion() and absf(node.position.x - level.miniboss_x) < level.GUARDIAN_ROOM * 0.5 - 20.0:
				clear_room = false
	check(centered, "un seul Gardien par couloir, vers le milieu")
	check(clear_room, "aucun muret ni caisse dans le troncon du Gardien")
	level.procedural = false
	level._rebuild_corridor(1)
	level._respawn_all_enemies()
	await frames(6)
	var guardian: Node = level.miniboss_ref
	check(is_instance_valid(guardian) and guardian.is_in_group("miniboss") and guardian.is_in_group("enemy"), "le Gardien est dans le niveau")
	check(guardian.health >= 12 and guardian.health < level.boss_ref.max_health, "plus costaud qu'une gargouille (3), moins qu'un boss (%d < %d)" % [guardian.health, level.boss_ref.max_health])
	var hp_before: int = guardian.health
	guardian.apply_hit(-1, true)
	check(is_instance_valid(guardian) and guardian.health == hp_before - 3, "un coup mortel (Corruption) ne lui retire que 3 points de vie")
	# Il repere le joueur, arme son coup puis charge.
	p.global_position = Vector2(guardian.global_position.x - 260.0, feet_y)
	p.snap_camera()
	var charged := false
	var wound_up := false
	for _i in 420:
		await get_tree().physics_frame
		if guardian.move == guardian.Move.WINDUP:
			wound_up = true
		if guardian.move == guardian.Move.CHARGE and absf(guardian.velocity.x) > 300.0:
			charged = true
			break
	check(wound_up and charged, "le Gardien arme son coup puis charge")
	# A partir du niveau 2 : il bondit et lance une onde de choc de chaque cote.
	guardian.can_leap = true
	guardian.next_move = "charge"
	guardian.special_timer = 0.0
	var leaped := false
	var waves := 0
	for _i in 420:
		await get_tree().physics_frame
		if guardian.move == guardian.Move.LEAP:
			leaped = true
		waves = maxi(waves, get_tree().get_nodes_in_group("boss_wave").size())
		if leaped and guardian.move == guardian.Move.NONE:
			break
	check(leaped and waves == 2, "le Gardien bondit et lance deux ondes de choc (%d)" % waves)
	guardian.can_leap = false
	await test_guardian_kinds(level, p, feet_y, guardian)
	# Sa mort : le butin tombe, on le ramasse en passant dessus.
	level.loot_forced = "cost"
	var budget_before: int = GameState.cost_budget()
	var at: Vector2 = guardian.global_position
	p.global_position = Vector2(at.x - 500.0, feet_y)
	var hits := 0
	while is_instance_valid(guardian) and not guardian.is_queued_for_deletion() and hits < 200:
		guardian.apply_hit(-1)
		hits += 1
	await frames(3)
	check(hits >= 9 and not is_instance_valid(level.miniboss_ref), "le Gardien meurt apres %d coups" % hits)
	check(is_instance_valid(level.loot_pickup) and level.loot_pickup.loot == "cost", "son butin tombe a sa place")
	check(GameState.cost_budget() == budget_before, "tant qu'il n'est pas ramasse, rien n'est gagne")
	await wait(1.2)
	p.global_position = Vector2(level.loot_pickup.position.x, feet_y)
	await frames(6)
	check(not is_instance_valid(level.loot_pickup) and GameState.cost_budget() == budget_before + 1 and GameState.bonus_budget == 0, "butin ramasse : +1 point de cout, provisoire")
	check(not level.level_completed, "ramasser le butin ne termine pas le niveau")
	# Bonus de stat.
	var hp: int = p.current_health
	var cap: int = p._heart_cap()
	level.on_loot_collected("heart")
	check(p.current_health == hp + 1 and p._heart_cap() == cap + 1, "+1 coeur : un coeur de plus, tout de suite")
	level.on_loot_collected("attack")
	p._spawn_bolt(Vector2.RIGHT)
	var bolt: Node = level.get_child(level.get_child_count() - 1)
	check(bolt.is_in_group("player_projectile") and bolt.damage == 2, "+1 attaque : le tir fait 2 degats")
	bolt.queue_free()
	var cd: float = p._attack_cooldown_multiplier()
	level.on_loot_collected("speed")
	check(is_equal_approx(p._attack_cooldown_multiplier(), cd * 0.5), "+50 % de vitesse d'attaque : recharge des attaques divisee par 2")
	p.attack_timer = 0.0
	Input.action_press("power_primary")
	await frames(2)
	Input.action_release("power_primary")
	check(is_equal_approx(p.attack_timer, p.attack_cooldown * 0.5) or (p.attack_timer > p.attack_cooldown * 0.4 and p.attack_timer < p.attack_cooldown * 0.5), "le tir se recharge en %.2f s au lieu de %.2f" % [p.attack_cooldown * 0.5, p.attack_cooldown])
	# Vitrail : equipe tout de suite, provisoire.
	var gem: int = GemData.ORDER[0]
	level.loot_gem_id = gem
	level.on_loot_collected("gem")
	check(GameState.gem_level(gem) == 1 and GameState.is_power_equipped(gem), "vitrail du Gardien : gagne et equipe sur-le-champ")
	# Golem : il suit, franchit un muret, rattrape, prend une seule aggro.
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not enemy.is_in_group("boss"):
			enemy.free()
	p.global_position = Vector2(150.0, feet_y)
	p.snap_camera()
	level.on_loot_collected("golem")
	await frames(4)
	var golem: Node = level.golem_ref
	check(is_instance_valid(golem) and golem.health == Golem.MAX_HEALTH and Golem.MAX_HEALTH >= 10 and Golem.MAX_HEALTH < 14, "le golem apparait, avec pas mal de vie, moins qu'avant (%d)" % Golem.MAX_HEALTH)
	check(Golem.WALK_SPEED < p.move_speed and Golem.RUN_SPEED > p.move_speed, "il marche moins vite que le joueur, mais le rattrape quand il est distance")
	check(1.0 / Golem.PUNCH_COOLDOWN >= 0.75 / p.attack_cooldown and Golem.PUNCH_COOLDOWN > p.attack_cooldown, "il frappe presque aussi fort que le joueur")
	p.global_position = Vector2(470.0, feet_y)          # de l'autre cote du muret (x = 250, 64 px de haut)
	var top_y: float = golem.global_position.y
	for _i in 240:
		await get_tree().physics_frame
		top_y = minf(top_y, golem.global_position.y)
	check(golem.global_position.x > 340.0 and top_y < floor_top - 64.0, "un muret sur son chemin : il saute dessus et passe (x = %d)" % int(golem.global_position.x))
	check(absf(golem.global_position.x - p.global_position.x) < 110.0, "il s'arrete pres du joueur")
	for _i in 200:                                       # le joueur court 800 px a 240 px/s
		p.global_position = Vector2(p.global_position.x + 4.0, feet_y)
		await get_tree().physics_frame
	var gap_running: float = absf(golem.global_position.x - p.global_position.x)
	await wait(2.5)
	check(gap_running < 700.0 and absf(golem.global_position.x - p.global_position.x) < 110.0, "le joueur court : le golem suit, puis le rejoint (ecart %d px en course)" % int(gap_running))
	p.global_position = Vector2(3400.0, feet_y)           # tout contre un muret (x = 3330)
	p.snap_camera()
	await wait(0.6)
	check(absf(golem.global_position.x - p.global_position.x) < 160.0, "vraiment trop loin : il passe sous terre et ressort pres du joueur")
	var before_x: float = golem.global_position.x
	p.global_position = Vector2(3460.0, feet_y)
	await wait(0.8)
	check(absf(golem.global_position.x - before_x) > 1.0 or absf(golem.global_position.x - p.global_position.x) < 70.0, "il n'est pas ressorti dans un muret")
	p.global_position = Vector2(4000.0, feet_y)           # la rallonge du couloir : rien au sol
	p.snap_camera()
	await wait(3.5)
	check(absf(golem.global_position.x - p.global_position.x) < 110.0, "il a rejoint le joueur (ecart %d px)" % int(absf(golem.global_position.x - p.global_position.x)))
	var mobs := []
	for dx in [-90.0, 110.0]:
		var mob = load("res://scenes/enemies/ShadowEnemy.tscn").instantiate()
		mob.position = Vector2(golem.global_position.x + dx, floor_top - 15.0)
		mob.aggro_start_delay = 0.0
		mob.health = 30
		level.add_child(mob)
		mobs.append(mob)
	await wait(0.8)
	var taunted := 0
	for mob in mobs:
		if mob.taunt_target == golem:
			taunted += 1
	check(taunted == 1 and is_instance_valid(golem.taunted), "le golem prend l'aggro d'un seul ennemi a la fois")
	var victim: Node = golem.taunted
	await wait(3.0)
	check(victim.health < 30, "il frappe l'ennemi qu'il retient (%d/30)" % victim.health)
	check(golem.health < Golem.MAX_HEALTH, "cet ennemi s'en prend au golem, pas au joueur (%d/%d)" % [golem.health, Golem.MAX_HEALTH])
	for mob in mobs:
		mob.free()
	# Salle du boss : meme loin derriere, il passe le portail avant la fermeture.
	golem.health = Golem.MAX_HEALTH
	golem.global_position = Vector2(900.0, floor_top - 15.0)
	level.boss_hall.open_doors()
	await _enter_arena(p)
	check(level.arena_active and golem.global_position.x > level.boss_hall.inner_left() and golem.global_position.x < level.ARENA_RIGHT, "le golem est dans la salle du boss, portes fermees (x = %d)" % int(golem.global_position.x))
	var boss: Node = level.boss_ref
	check(not (boss is EnemyBase), "un boss ne peut pas etre provoque par le golem")
	var boss_hp: int = boss.health
	p.global_position.x = level.boss_hall.inner_left() + 60.0
	for _i in 12:
		await wait(0.5)
		if not is_instance_valid(boss) or boss.health < boss_hp - 3:
			break
	check(is_instance_valid(boss) and boss.health < boss_hp, "le golem se bat contre le boss (%d -> %d)" % [boss_hp, boss.health if is_instance_valid(boss) else -1])
	for _i in 16:
		await wait(0.5)
		if not is_instance_valid(golem) or golem.health < Golem.MAX_HEALTH or not is_instance_valid(boss):
			break
	check(is_instance_valid(golem) and golem.health < Golem.MAX_HEALTH, "dans les jambes du boss, le golem prend des coups")
	# Au bout de 2-3 coups du golem, le boss lui colle un revers qui le projette ; il vise toujours le joueur.
	var swatted := false
	var swat_hp := 0
	for _i in 60:
		if not is_instance_valid(golem) or not is_instance_valid(boss):
			break
		if golem.knocked > 0.0:
			await wait(0.25)              # un revers d'avant : on attend qu'il soit relevé
			continue
		golem.health = Golem.MAX_HEALTH
		await wait(0.25)
		if is_instance_valid(golem) and golem.knocked > 0.0:
			swatted = true
			swat_hp = golem.health
			break
	check(swatted and swat_hp <= Golem.MAX_HEALTH - Golem.BOSS_SWAT_DAMAGE, "le boss repond au golem d'un revers qui le projette et le blesse (%d/%d)" % [swat_hp, Golem.MAX_HEALTH])
	check(not (boss is EnemyBase) and boss.has_method("swat_companion"), "le revers n'est pas une aggro : le boss n'a pas de cible provoquable")
	if swatted:
		await wait(Golem.KNOCK_TIME + 0.4)
		check(is_instance_valid(golem) and golem.knocked == 0.0 and is_equal_approx(golem.sprite.rotation, 0.0), "le golem se releve")
	# Les gargouilles restees derriere le portail ferme ne le detournent pas du boss.
	var outsider = load("res://scenes/enemies/ShadowEnemy.tscn").instantiate()
	outsider.position = Vector2(level.ARENA_LEFT - 60.0, floor_top - 15.0)
	level.add_child(outsider)
	await frames(3)
	golem.global_position.x = level.boss_hall.inner_left() + 40.0
	check(golem._pick_foe() != outsider, "le golem ignore les ennemis restes dehors")
	outsider.free()
	# Mort : tout ce que le Gardien a donne est repris, et il revient.
	p._respawn()
	await frames(6)
	check(not is_instance_valid(golem) or golem.is_queued_for_deletion(), "mort : le golem disparait")
	check(p.bonus_attack == 0 and p.bonus_hearts == 0 and p.attack_speed_stacks == 0 and p._attack_damage(1) == 1, "mort : les bonus de stat sont perdus")
	check(GameState.cost_budget() == budget_before and GameState.gem_level(gem) == 0 and not GameState.is_power_equipped(gem) and not GameState.is_power_unlocked(gem), "mort : le point de cout et le vitrail provisoires sont repris")
	check(is_instance_valid(level.miniboss_ref), "mort : le Gardien est revenu")
	# Niveau fini : le point de cout et le vitrail sont acquis.
	GameState.grant_level_loot_budget()
	GameState.grant_level_loot_gem(gem)
	var saved: Dictionary = GameState.export_save_data().duplicate(true)
	GameState.grant_level_completion_rewards("niveau_1", -1, false)
	check(GameState.bonus_budget == 1 and GameState.level_loot_budget == 0 and GameState.gem_level(gem) == 1, "niveau fini : le butin du Gardien est garde")
	GameState.import_save_data(saved)                   # partie quittee en plein niveau, puis rechargee
	check(GameState.bonus_budget == 0 and GameState.level_loot_budget == 0 and GameState.gem_level(gem) == 0, "partie quittee avant la fin du niveau : le butin n'est pas garde")
	GameState.dev_infinite_health = false
	GameState.reset_for_new_adventure()

func test_traps() -> void:
	section("Pieges : bouches a feu, dalles qui tombent, dalles qui basculent")
	GameState.reset_for_new_adventure()
	GameState.dev_infinite_health = false
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var floor_top: float = level.get_node("Ground").global_position.y - 40.0
	var vents := []
	var falling := []
	var tilts := []
	for child in level.get_children():
		var script: Script = child.get_script()
		if script == null:
			continue
		if script.resource_path.ends_with("FlameVent.gd"):
			vents.append(child)
		elif script.resource_path.ends_with("FallingPlatform.gd"):
			falling.append(child)
		elif script.resource_path.ends_with("TiltPlatform.gd"):
			tilts.append(child)
	check(vents.size() >= 3 and falling.size() >= 3 and tilts.size() >= 2, "le niveau contient les trois sortes de pieges")
	# Socle : un bloc plein (ni le joueur ni les ennemis ne passent a travers), on tient dessus.
	var query := PhysicsPointQueryParameters2D.new()
	query.position = Vector2(250.0, floor_top - 20.0)
	check(not level.get_world_2d().direct_space_state.intersect_point(query).is_empty(), "socle : plein jusqu'au sol")
	p.global_position = Vector2(150.0, floor_top - 21.0)
	p.snap_camera()
	var mob = load("res://scenes/enemies/ShadowEnemy.tscn").instantiate()
	mob.position = Vector2(340.0, floor_top - 15.0)
	mob.aggro_start_delay = 0.0
	level.add_child(mob)
	GameState.dev_infinite_health = true
	await wait(1.5)
	check(mob.global_position.x > 300.0, "socle : l'ennemi a pied est arrete par le bloc")
	mob.queue_free()
	p.global_position = Vector2(250.0, floor_top - 64.0 - 34.0)
	p.velocity = Vector2.ZERO
	await wait(0.3)
	check(p.is_on_floor() and p.global_position.y < floor_top - 64.0, "socle : on tient debout dessus")
	GameState.dev_infinite_health = false
	# Bouche a feu : inoffensive eteinte, brule allumee.
	var vent: Node = vents[0]
	vent.set_power(0)
	vent.time = 0.2
	p.invulnerability_timer = 0.0
	p.global_position = Vector2(vent.global_position.x, floor_top - 21.0)
	p.velocity = Vector2.ZERO
	var hp: int = p.current_health
	await frames(6)
	check(not vent.is_burning() and p.current_health == hp, "bouche eteinte : on passe sans degat")
	vent.time = vent.IDLE_TIME + 0.1
	p.invulnerability_timer = 0.0
	p.global_position = Vector2(vent.global_position.x, floor_top - 21.0)
	await frames(6)
	check(vent.is_burning() and p.current_health == hp - 1, "bouche allumee : elle brule")
	# Hauteurs calées sur les dalles (hauteur du centre de la dalle au-dessus de la ligne de marche) :
	# basses 64-84, normales 112-126, moyennes 150-180. Les pieds d'un personnage posé : 10 px au-dessus du centre.
	var V = vent.get_script()
	check(is_equal_approx(V.POWERS[0]["top"], 70.0) and is_equal_approx(V.POWERS[1]["top"], 88.0) and is_equal_approx(V.POWERS[2]["top"], 208.0), "hauteurs des flammes : 70, 88 et 208 px")
	check(V.POWERS[0]["top"] < 64.0 + 10.0, "flamme faible : sous les pieds d'un ennemi pose sur la dalle basse la plus basse (64)")
	check(V.POWERS[0]["top"] > 42.0, "flamme faible : elle brule encore un personnage debout au sol")
	check(V.POWERS[1]["top"] < 112.0 - V.SLAB_FACE_BELOW and V.POWERS[1]["top"] > 112.0 - V.SLAB_FACE_BELOW - 6.0, "flamme moyenne : tout juste sous la face de la dalle normale la plus basse (112)")
	check(V.POWERS[2]["top"] > 180.0 + 17.2 + 8.0, "flamme forte : nettement par-dessus le dessus dessine de la plus haute des dalles moyennes (180)")
	check(V.POWERS[2]["top"] < 200.0 + 10.0, "flamme forte : sous les pieds d'un ennemi pose sur une dalle haute (200)")
	# Le bas de la face d'une dalle, tel que dessiné (à sa place de repos) : il doit correspondre à SLAB_FACE_BELOW.
	var face_ok := falling.size() > 0
	var face_seen := 0.0
	for slab in falling:
		face_seen = slab.visual_home.y + slab.visual.size.y * 2.64     # la taille de pixel du décor dans une vue de 720 de haut (sans fenêtre, la vue est carrée)
		face_ok = face_ok and absf(face_seen - V.SLAB_FACE_BELOW) < 1.0
	check(face_ok, "le bas de la face d'une dalle est bien %.1f px sous son centre (%.1f)" % [V.SLAB_FACE_BELOW, face_seen])
	# Faible : un personnage dont les pieds sont à 74 (posé sur une dalle à 64) n'est pas touché ; à 60, il l'est.
	vent.time = vent.IDLE_TIME + 1.0
	p.velocity = Vector2.ZERO
	p.global_position = Vector2(vent.global_position.x, floor_top - 74.0 - 21.0)
	check(not vent._in_flames(p), "flamme faible : pieds a 74 px, sur une dalle basse : pas touche")
	p.global_position = Vector2(vent.global_position.x, floor_top - 60.0 - 21.0)
	check(vent._in_flames(p), "flamme faible : pieds a 60 px : touche")
	vent.set_power(1)
	p.global_position = Vector2(vent.global_position.x, floor_top - 86.0 - 21.0)
	check(vent._in_flames(p), "flamme moyenne : pieds a 86 px : touche")
	p.global_position = Vector2(vent.global_position.x, floor_top - 92.0 - 21.0)
	check(not vent._in_flames(p), "flamme moyenne : pieds a 92 px : pas touche")
	vent.set_power(2)
	p.global_position = Vector2(vent.global_position.x, floor_top - 190.0 - 21.0)
	check(vent._in_flames(p), "flamme forte : pieds sur une dalle moyenne (180) : touche")
	p.global_position = Vector2(vent.global_position.x, floor_top - 210.0 - 21.0)
	check(not vent._in_flames(p), "flamme forte : pieds a 210 px, sur une dalle haute : pas touche")
	# Le dessin s'arrête à la même ligne que la zone qui brûle, pour les deux jets et les trois puissances.
	var drawn_ok := true
	for power in 3:
		vent.set_power(power)
		vent.time = vent.IDLE_TIME + 1.0
		await frames(2)
		var line: float = vent.global_position.y + vent.flame_top_y()
		check(is_equal_approx(line, floor_top - float(V.POWERS[power]["top"])), "puissance %d : le haut de la flamme est a %d px au-dessus de la ligne de marche" % [power, int(V.POWERS[power]["top"])])
		for flame in vent.flames:
			var top: float = flame.global_position.y - flame.texture.get_height() * flame.global_scale.y * 0.5
			drawn_ok = drawn_ok and flame.visible and absf(top - line) < 0.5
	check(drawn_ok, "le dessin des deux jets s'arrete au haut de la zone qui brule")
	# La zone qui brûle suit la flamme qui sort : elle grandit et rapetisse avec le dessin, image par image.
	vent.set_power(2)
	var mid_feet := floor_top - 104.0          # à mi-hauteur de la flamme forte
	p.global_position = Vector2(vent.global_position.x, mid_feet - 21.0)
	vent.time = V.IDLE_TIME + 0.01
	check(not vent._in_flames(p), "debut du jet : un joueur a mi-hauteur n'est pas encore touche")
	vent.time = V.IDLE_TIME + 0.15
	check(vent._in_flames(p), "la flamme sortie l'atteint : il est touche")
	vent.time = V.IDLE_TIME + V.FIRE_TIME - 0.03
	check(not vent._in_flames(p), "fin du jet, la flamme redescend : il n'est plus touche")
	var follow_ok := true
	var steps := []
	for k in 24:
		vent.time = V.IDLE_TIME + (k * 0.01 if k < 12 else V.FIRE_TIME - (23 - k) * 0.01 - 0.001)
		vent._process(0.0)
		var line: float = vent.global_position.y + vent.visible_top_y()
		var drawn := INF
		for flame in vent.flames:
			drawn = minf(drawn, flame.global_position.y - flame.texture.get_height() * flame.global_scale.y * 0.5)
		steps.append(int(floor_top - line))
		follow_ok = follow_ok and absf(drawn - line) < 0.5
	check(follow_ok, "image par image, le haut de la zone qui brule est le haut du dessin (%s)" % str(steps))
	vent.time = V.IDLE_TIME + 4.5 - 0.05      # éteinte : rien ne brûle
	check(not vent._in_flames(p) and vent.visible_top_y() == INF, "bouche eteinte : aucune zone qui brule")
	# En vrai : allumage avec le joueur immobile à mi-hauteur. Pas de coeur perdu au premier instant, un quand la flamme arrive.
	p.set_physics_process(false)
	p.invulnerability_timer = 0.0
	p.global_position = Vector2(vent.global_position.x, mid_feet - 21.0)
	hp = p.current_health
	vent.time = V.IDLE_TIME - 0.001
	await frames(2)
	check(vent.is_burning() and p.current_health == hp, "allumage : la flamme n'est pas encore a mi-hauteur, pas de degat (t = %.2f)" % (fmod(vent.time, V.IDLE_TIME + V.FIRE_TIME) - V.IDLE_TIME))
	await wait(0.3)
	check(p.current_health == hp - 1, "la flamme arrive a mi-hauteur : un coeur en moins")
	p.current_health = hp                      # le coeur est rendu : la suite ne doit pas le tuer
	p.set_physics_process(true)
	vent.time = V.IDLE_TIME + 1.0
	p.invulnerability_timer = 0.0
	p.global_position = Vector2(vent.global_position.x, floor_top - 150.0)
	p.velocity = Vector2(0, -300)
	hp = p.current_health
	await frames(3)
	check(p.current_health == hp - 1, "flamme forte : elle brule encore a la hauteur d'un saut")
	check(vent.holes.size() == 2 and vent.holes[0].global_position.y < floor_top and vent.holes[1].global_position.y > floor_top, "deux grilles, une de chaque cote de la ligne de marche : on ne contourne pas")
	check(vents.all(func(v): return v.power >= 0 and v.power <= 2), "chaque bouche a une puissance tiree a la creation du niveau")
	check(is_equal_approx(vent.IDLE_TIME, 4.5) and is_equal_approx(vent.FIRE_TIME, 2.0), "cycle : 4,5 s eteinte, 2 s de flammes (6,5 s au lieu de 5 : +30 %)")
	await _until_respawned(p)                  # si la flamme l'a tué : 2 s d'animation de mort avant de continuer
	GameState.dev_infinite_health = true
	# Dalle fissuree : elle tient un instant, tombe, puis revient.
	var slab: Node = falling[0]
	var slab_home: Vector2 = slab.position
	p.global_position = slab.global_position + Vector2(0, -34.0)
	p.snap_camera()
	p.velocity = Vector2.ZERO
	await wait(0.3)
	check(p.is_on_floor() and slab.state == slab.State.SHAKING, "dalle fissuree : elle tremble sous les pieds")
	await wait(0.6)
	check(slab.state == slab.State.FALLING or slab.state == slab.State.GONE, "dalle fissuree : elle s'effondre")
	await wait(0.5)
	check(p.global_position.y > slab_home.y, "le joueur tombe avec elle")
	await wait(4.2)
	check(slab.state == slab.State.IDLE and slab.position.distance_to(slab_home) < 1.0, "la dalle revient a sa place")
	# Dalle qui bascule : glissade vers la droite, sans controle.
	var tilt: Node = tilts[0]
	p.global_position = tilt.global_position + Vector2(70.0, -34.0)
	p.snap_camera()
	p.velocity = Vector2.ZERO
	var start_x: float = p.global_position.x
	await wait(0.95)
	check(tilt.rotation > 0.3, "dalle qui bascule : le bout droit tombe")
	check(p.control_lock > 0.0 and p.velocity.x > 100.0, "le joueur glisse sans controle")
	await wait(0.8)
	check(p.global_position.x > tilt.global_position.x + tilt.width * 0.6 and p.global_position.x > start_x + 100.0, "la glissade l'emmene au bout de la dalle")
	check(p.global_position.y > tilt.global_position.y + 60.0, "et le jette au sol")
	check(tilt.global_position.y + tilt.width * sin(tilt.tilt_angle) < floor_top, "couchee, son bout se pose sur le sol sans le traverser")
	await wait(3.2)
	check(tilt.state == tilt.State.HOLD, "elle reste couchee longtemps")
	await wait(4.6)
	check(tilt.state == tilt.State.IDLE and is_zero_approx(tilt.rotation), "puis la dalle se remet en place")
	# Dalle en hauteur : on la traverse en sautant par-dessous, puis on se pose dessus.
	var sky := Vector2(p.global_position.x, floor_top - 420.0)      # la ou il est : le niveau ne le laisse pas revenir en arriere
	level._add_platform(sky, 140.0)
	await frames(2)
	p.global_position = sky + Vector2(0.0, 45.0)
	p.velocity = Vector2(0.0, -700.0)
	var top_y: float = p.global_position.y
	for i in 30:
		await frames(1)
		top_y = minf(top_y, p.global_position.y)
	check(top_y < sky.y - 30.0, "dalle en hauteur : on la traverse de bas en haut (sommet du saut %d px au-dessus)" % int(sky.y - top_y))
	await wait(1.6)
	check(p.is_on_floor() and p.global_position.y < sky.y and absf(p.global_position.x - sky.x) < 70.0, "et on retombe dessus sans passer au travers (y = %d, dalle a %d)" % [int(p.global_position.y), int(sky.y)])
	GameState.dev_infinite_health = false

func _corridor_signature(level: Node) -> String:
	var parts := []
	for node in level.corridor_nodes:
		if is_instance_valid(node) and not node.is_queued_for_deletion() and node is Node2D:
			parts.append("%d:%d" % [int(node.position.x), int(node.position.y)])
	return ",".join(parts)

func test_random_corridor() -> void:
	section("Couloir tire au sort a chaque mort")
	GameState.reset_for_new_adventure()
	GameState.dev_infinite_health = false
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	check(not level.procedural, "pendant les tests, le couloir d'origine reste fixe")
	level.procedural = true
	level._rebuild_corridor(11)
	await frames(3)
	var first: String = _corridor_signature(level)
	var count_a: int = level.corridor_nodes.size()
	check(count_a >= 8, "le couloir tire au sort pose des elements (%d)" % count_a)
	var inside := true
	for node in level.corridor_nodes:
		if node is Node2D and (node.position.x < 300.0 or node.position.x > level.ARENA_LEFT):
			inside = false
	check(inside, "tout le couloir tient entre le depart et l'arene")
	var ground_ok := true
	var corridor_enemies := 0
	for def in level.enemy_spawn_defs:
		if def["pos"].x < level.ARENA_LEFT:
			corridor_enemies += 1
			if def["pos"].x < 520.0:
				ground_ok = false
	check(corridor_enemies >= 5, "au moins cinq ennemis dans le couloir (%d)" % corridor_enemies)
	check(ground_ok, "aucun ennemi colle au point de depart")
	level._rebuild_corridor(11)
	await frames(3)
	check(_corridor_signature(level) == first, "meme graine, meme couloir")
	level._rebuild_corridor(12)
	await frames(3)
	check(_corridor_signature(level) != first, "autre graine, autre couloir")
	var before: String = _corridor_signature(level)
	var children_before: int = level.get_child_count()
	p.take_damage(99, p.global_position.x - 10.0)
	await wait(2.5)
	await frames(4)
	check(_corridor_signature(level) != before, "apres une mort, le couloir a change")
	check(absi(level.get_child_count() - children_before) < 40, "l'ancien couloir est bien libere (%d -> %d)" % [children_before, level.get_child_count()])
	var alive := 0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.get_parent() == level:
			alive += 1
	check(alive >= 6, "les ennemis sont revenus dans le nouveau couloir (%d)" % alive)
	main._return_to_hub()
	await frames(4)

## Lance un tir (scene) de `from` vers la droite et dit s'il existe encore une fois arrive a `x_after`.
func _shot_survives(level: Node, scene_path: String, from: Vector2, x_after: float) -> bool:
	var shot: Node = load(scene_path).instantiate()
	shot.position = from
	if scene_path.ends_with("EnemyProjectile.tscn") or scene_path.ends_with("WaveArc.tscn"):
		shot.direction = Vector2.RIGHT
	else:
		shot.direction = 1.0
	if "max_distance" in shot:
		shot.max_distance = 900.0
	if "max_range" in shot:
		shot.max_range = 900.0
	level.add_child(shot)
	for _i in 240:
		await frames(1)
		if not is_instance_valid(shot) or shot.is_queued_for_deletion():
			return false
		if "exploded" in shot and shot.exploded:
			return false
		if shot.global_position.x >= x_after:
			shot.queue_free()
			return true
	return false

func test_shot_blockers() -> void:
	section("Tirs : arretes par les blocs et les caisses, pas par les dalles")
	GameState.reset_for_new_adventure()
	GameState.dev_infinite_health = true
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var floor_top: float = level.get_node("Ground").global_position.y - 40.0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.get_parent() == level:
			enemy.queue_free()
	await frames(2)
	p.global_position = Vector2(60.0, floor_top - 21.0)
	p.snap_camera()
	# Bloc du pont (socle a x = 250, tests : trace fixe) : tirs a mi-hauteur du bloc.
	var low := Vector2(140.0, floor_top - 30.0)
	for path in ["res://scenes/player/GreenBolt.tscn", "res://scenes/player/WaveArc.tscn", "res://scenes/player/Grenade.tscn", "res://scenes/enemies/EnemyProjectile.tscn"]:
		var survived: bool = await _shot_survives(level, path, low, 340.0)
		check(not survived, "%s ne passe pas le bloc du pont" % path.get_file().get_basename())
	# Caisse a x = 700.
	for path in ["res://scenes/player/GreenBolt.tscn", "res://scenes/enemies/EnemyProjectile.tscn"]:
		var survived: bool = await _shot_survives(level, path, Vector2(610.0, floor_top - 24.0), 790.0)
		check(not survived, "%s s'ecrase sur la caisse" % path.get_file().get_basename())
	# Dalle haute (x = 420, y = 392, large de 320) : les tirs passent a travers (la grenade, elle, tombe et roule).
	for path in ["res://scenes/player/GreenBolt.tscn", "res://scenes/player/WaveArc.tscn", "res://scenes/enemies/EnemyProjectile.tscn"]:
		var survived: bool = await _shot_survives(level, path, Vector2(230.0, 392.0), 620.0)
		check(survived, "%s traverse la dalle" % path.get_file().get_basename())
	# Melee : pas a travers un bloc.
	check(p._shot_blocked(Vector2(150.0, floor_top - 21.0)) == false, "rien entre le joueur et un point devant lui")
	p.global_position = Vector2(196.0, floor_top - 21.0)
	p.snap_camera()
	await frames(3)
	check(p._shot_blocked(Vector2(310.0, floor_top - 21.0)), "un bloc entre le joueur et sa cible : le coup ne passe pas")
	main._return_to_hub()
	await frames(4)

## Vitrail de Réflexion équipé : les tirs d'une gargouille partent vers le joueur (même en gerbe, où ils se
## touchent à la sortie de la gueule) et ne repartent dans l'autre sens qu'après un vrai renvoi du joueur.
func test_reflection_only_on_real_return() -> void:
	section("Reflexion : les tirs des gargouilles partent vers le joueur, renvoyes seulement par un vrai tir")
	var red: int = GameState.POWER_IDS.RED_MIGHT
	GameState.reset_for_new_adventure()
	GameState.dev_infinite_health = true
	GameState.bonus_budget = 3
	GameState.grant_gem(red)
	check(GameState.equip_power(red), "vitrail de Reflexion equipe")
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	check(p.get_node("PowerManager").red_reflection_enabled(), "la Reflexion est active sur le joueur")
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.get_parent() == level:
			enemy.queue_free()
	await frames(2)
	var floor_top: float = level.get_node("Ground").global_position.y - 40.0
	p.global_position = Vector2(320.0, floor_top - 21.0)
	p.snap_camera()
	var gargoyle: Node2D = load("res://scenes/enemies/RangedEnemy.tscn").instantiate()
	gargoyle.position = Vector2(600.0, floor_top - 30.0)
	level.add_child(gargoyle)
	await frames(2)
	var before: Array = get_tree().get_nodes_in_group("enemy_projectile")
	gargoyle.extra_projectiles = 2          # gerbe de 3 tirs, qui se chevauchent au départ
	gargoyle._fire_projectile(p)
	gargoyle.queue_free()                   # plus d'autres tirs pendant le test
	var shots: Array = []
	for proj in get_tree().get_nodes_in_group("enemy_projectile"):
		if not before.has(proj):
			shots.append(proj)
	check(shots.size() == 3, "la gargouille tire 3 projectiles (%d)" % shots.size())
	await frames(8)
	for proj in shots:
		check(is_instance_valid(proj) and proj.direction.x < 0.0, "sans renvoi, le tir file toujours vers le joueur")
		check(is_instance_valid(proj) and proj.reflected_damage == 0 and not proj.returned, "sans renvoi, le tir n'est pas marque renvoye")
	# Vrai renvoi : un tir du joueur vers le projectile du milieu (seul, pour qu'il ne touche pas un voisin).
	var target: Node2D = shots[1]
	shots[0].queue_free()
	shots[2].queue_free()
	var bolt: Node2D = load("res://scenes/player/GreenBolt.tscn").instantiate()
	bolt.owner_player = p
	bolt.position = p.global_position + Vector2(20.0, -6.0)
	bolt.direction = 1.0
	bolt.aim = (target.global_position - bolt.position).normalized()
	level.add_child(bolt)
	var returned := false
	var gap := 0.0
	for _i in 90:
		await frames(1)
		if not is_instance_valid(target):
			break
		if target.direction.x > 0.0:
			returned = true
			gap = target.global_position.distance_to(bolt.global_position) if is_instance_valid(bolt) else -1.0
			break
	check(returned, "apres un vrai renvoi, le tir repart vers la gargouille")
	# Dessins : tir du joueur ~53 px, tir de gargouille ~37 px -> ils se touchent a ~45 px entre centres.
	check(gap > 28.0 and gap < 60.0, "renvoi au contact des dessins, pas apres s'etre traverses (%.0f px entre centres)" % gap)
	for _i in 30:
		await frames(1)
	check(not is_instance_valid(target) or target.direction.x > 0.0, "un tir renvoye n'est pas retourne une 2e fois vers le joueur")
	for proj in shots:
		if is_instance_valid(proj):
			proj.queue_free()
	GameState.equipped_powers.clear()
	main._return_to_hub()
	await frames(4)

func _blocker_at(x: float) -> Node2D:
	for node in get_tree().get_nodes_in_group("shot_blocker"):
		if absf(node.global_position.x - x) < 1.0 and not node.is_queued_for_deletion():
			return node
	return null

## Effets de sang (img/fx/blood.png) présents sous `parent`.
func _blood_count(parent: Node) -> int:
	var n := 0
	for c in parent.get_children():
		if c is Sprite2D and c.texture != null and c.texture.resource_path.ends_with("/blood.png") and not c.is_queued_for_deletion():
			n += 1
	return n

## Les gargouilles sont en pierre : touchées, 3 à 5 éclats gris et pas de sang ; mortes, un petit tas de cailloux
## posé au sol (une volante tuée en l'air le voit tomber), qui s'efface après quelques secondes. Les bêtes saignent toujours.
func test_gargoyle_stone_debris() -> void:
	section("Gargouilles : eclats de pierre au coup, tas de cailloux a la mort, pas de sang")
	var StoneDebris = load("res://scripts/fx/StoneDebris.gd")
	GameState.reset_for_new_adventure()
	GameState.dev_infinite_health = true
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var floor_top: float = level.get_node("Ground").global_position.y - 40.0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		enemy.queue_free()
	p.global_position = Vector2(400.0, floor_top - 21.0)
	await frames(2)
	var scene: PackedScene = load("res://scenes/enemies/ShadowEnemy.tscn")
	var g: Node = level._spawn_enemy(scene, Vector2(900.0, floor_top - 15.0))
	await frames(4)
	check(g.is_stone(), "la gargouille volante est en pierre")
	g.health = 3
	var blood0 := _blood_count(level)
	g.apply_hit(-1)
	var chips: Array = level.get_children().filter(func(c): return c.name.begins_with("StoneChips"))
	check(_blood_count(level) == blood0, "gargouille touchee : pas de sang")
	check(chips.size() == 1 and chips[0].chips_left.size() >= 3 and chips[0].chips_left.size() <= 5, "gargouille touchee : 3 a 5 eclats de pierre")
	await wait(0.8)
	check(not is_instance_valid(chips[0]) if chips.size() > 0 else false, "les eclats retombent et disparaissent vite")
	g.apply_hit(-1, true)
	var piles := get_tree().get_nodes_in_group("rubble_pile")
	check(_blood_count(level) == blood0, "gargouille tuee : pas de sang")
	check(piles.size() == 1, "gargouille tuee : un tas de cailloux")
	await wait(0.5)
	if piles.size() == 1:
		var heap: Sprite2D = piles[0]
		check(absf(heap.global_position.y - floor_top) < 6.0, "le tas est pose au sol (%.0f / %.0f)" % [heap.global_position.y, floor_top])
		check(heap.texture.get_width() <= 20 and heap.texture.get_height() <= 10, "un PETIT tas")
		await wait(0.9)                                   # 1,4 s apres la mort : il pâlit deja, il est encore la
		check(is_instance_valid(heap) and heap.modulate.a > 0.05 and heap.modulate.a < 1.0, "1,4 s apres la mort : le tas s'efface en fondu (a=%.2f)" % (heap.modulate.a if is_instance_valid(heap) else -1.0))
		await wait(0.75)                                  # 2,15 s apres la mort
		check(not is_instance_valid(heap), "2 s apres la mort : le tas a disparu")
	# Une volante tuée en l'air : son tas tombe jusqu'au sol.
	var high: Node = level._spawn_enemy(scene, Vector2(1100.0, floor_top - 180.0))
	await frames(2)
	high.apply_hit(-1, true)
	var falling := get_tree().get_nodes_in_group("rubble_pile")
	await wait(1.0)
	check(falling.size() == 1 and is_instance_valid(falling[0]) and absf(falling[0].global_position.y - floor_top) < 6.0, "tuee en l'air : le tas tombe au sol")
	# Les autres gargouilles aussi (sauteuse, tireuse, petite gargouille du tutoriel), les bêtes non.
	for kind in ["jumper", "shooter", "imp"]:
		var other: Node = scene.instantiate()
		other.set_meta("skin", kind)
		other.position = Vector2(1300.0, floor_top - 15.0)
		level.add_child(other)
		await frames(1)
		check(other.is_stone(), "%s : en pierre" % kind)
		other.apply_hit(-1)
		check(_blood_count(level) == blood0, "%s touchee : pas de sang" % kind)
		other.queue_free()
	var boar: Node = scene.instantiate()
	boar.set_meta("skin", "boar")
	boar.position = Vector2(1300.0, floor_top - 15.0)
	level.add_child(boar)
	await frames(1)
	boar.apply_hit(-1)
	check(not boar.is_stone() and _blood_count(level) > blood0, "un sanglier saigne toujours")
	boar.queue_free()
	var img: Image = StoneDebris.pile_image(Color8(112, 108, 124))
	check(img.get_pixel(0, 0).a == 0.0 and img.get_pixel(8, 6).a == 1.0, "tas : des cailloux opaques, un fond transparent")
	GameState.dev_infinite_health = false
	await frames(2)

func test_enemy_obstacles() -> void:
	section("Ennemis : socle infranchissable, caisse demolie en 2,5 s, feu evite et qui brule ; volume des effets")
	GameState.reset_for_new_adventure()
	GameState.dev_infinite_health = true
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var floor_top: float = level.get_node("Ground").global_position.y - 40.0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.get_parent() == level:
			enemy.queue_free()
	for node in get_tree().get_nodes_in_group("shot_blocker"):      # le trace fixe a ses propres blocs par ici
		if node.global_position.x > 850.0 and node.global_position.x < 1420.0:
			node.free()
	await frames(2)
	p.global_position = Vector2(1380.0, floor_top - 21.0)
	p.snap_camera()
	var e: Node = level._spawn_enemy(load("res://scenes/enemies/ShadowEnemy.tscn"), Vector2(1100.0, floor_top - 21.0))
	level._add_pedestal(1240.0, 72.0, 70.0, floor_top)
	await frames(4)
	e.aggro_lock_timer = 0.0
	await wait(1.2)
	check(e.path_walled and e.state == 0 and e.global_position.x < 1240.0, "un socle entre lui et le joueur : l'ennemi ne vient pas")
	_blocker_at(1240.0).free()
	level._add_breakable_wall(Vector2(1240.0, floor_top - 16.0))
	var crate := _blocker_at(1240.0)
	await wait(1.4)
	check(is_instance_valid(crate) and not e.path_walled and e.path_crate == crate and e.state >= 2, "une caisse entre eux : il vient quand meme, la caisse tient encore")
	await wait(3.2)
	check(not is_instance_valid(crate), "la caisse est demolie apres 2,5 s de coups")
	# Feu : 0,25 toutes les 0,5 s, sans rien afficher.
	for v in get_tree().get_nodes_in_group("flame_vent"):
		v.free()
	level._add_flame_vent(1000.0, floor_top, 0.0, 1)
	var vent: Node = null
	for v in get_tree().get_nodes_in_group("flame_vent"):
		if absf(v.global_position.x - 1000.0) < 1.0:
			vent = v
	if is_instance_valid(e):
		e.free()
	p.global_position = Vector2(800.0, floor_top - 21.0)
	p.snap_camera()
	e = level._spawn_enemy(load("res://scenes/enemies/ShadowEnemy.tscn"), Vector2(1000.0, floor_top - 21.0))
	await frames(3)
	e.aggro_lock_timer = 0.0
	vent.time = vent.IDLE_TIME + 1.0          # flamme sortie en entier
	var before: int = e.health
	for i in 3:
		vent._burn_enemies()
	check(e.health == before, "trois brulures : pas encore un point de vie")
	vent._burn_enemies()
	check(e.health == before - 1, "quatre brulures de 0,25 : un point de vie en moins")
	# Il attend devant la bouche allumee, puis traverse quand elle s'eteint.
	p.global_position = Vector2(800.0, floor_top - 21.0)
	p.snap_camera()
	e.global_position.x = 1100.0
	for i in 70:
		vent.time = vent.IDLE_TIME + 0.2
		await frames(1)
	check(e.global_position.x > 1040.0, "bouche a feu allumee : l'ennemi attend devant (x = %d)" % int(e.global_position.x))
	vent.time = 0.1
	await wait(1.7)
	check(e.global_position.x < 990.0, "bouche eteinte : il traverse (x = %d)" % int(e.global_position.x))
	# Volume : tous les bruitages passent par le bus des effets.
	var probe := AudioStreamPlayer.new()
	level.add_child(probe)
	check(probe.bus == &"SFX", "un son cree n'importe ou part sur le bus des effets")
	var old_volume: float = main.sfx_volume_linear
	main._set_sfx_volume(0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "effets a zero : le bus est muet")
	main._set_sfx_volume(0.5)
	check(not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")) and main.menu_music.bus == &"Music", "effets remis : le son revient ; la musique a son bus")
	main._set_sfx_volume(old_volume)
	main._return_to_hub()
	await frames(4)

func test_restart_prompt() -> void:
	section("Deux morts en moins de 5 s : maintenir R pour recommencer")
	GameState.reset_for_new_adventure()
	GameState.dev_infinite_health = false
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	level._on_player_respawned()
	await frames(2)
	check(level.restart_prompt == null or not level.restart_prompt.visible, "une seule mort : pas d'invite")
	level.last_death_ms = Time.get_ticks_msec() - 6000
	level._on_player_respawned()
	await frames(2)
	check(level.restart_prompt == null or not level.restart_prompt.visible, "deux morts espacees de plus de 5 s : pas d'invite")
	level._on_player_respawned()
	await frames(2)
	check(level.restart_prompt != null and level.restart_prompt.visible, "deux morts en moins de 5 s : l'invite R apparait")
	level.restart_key_forced = true
	await wait(0.6)
	check(main.current_level == level and level.restart_prompt.fill > 0.3 and level.restart_prompt.fill < 0.8, "R maintenu 0,6 s : la jauge est a moitie, rien ne repart")
	await wait(1.0)
	await wait(1.2)
	check(main.current_level != level and main.current_level != null, "R maintenu 1,2 s : le niveau recommence")
	main._return_to_hub()
	await frames(4)

## Les quatre autres Gardiens : chacun lance son attaque spéciale (le roulant est testé à part).
func test_guardian_kinds(level: Node, p: Node, feet_y: float, guardian: Node) -> void:
	check(level.guardian_kind == "roulant" and guardian.title() == "GARDIEN ROULEUR", "tests : le Gardien du niveau est le roulant")
	guardian.special_timer = 999.0
	var home: Vector2 = guardian.global_position
	guardian.global_position = home + Vector2(2000.0, 0.0)      # hors de la scène des essais
	for k in ["lanceur", "cuirasse", "bondisseur", "hurleur"]:
		var g2: Node = level.miniboss_scene.instantiate()
		g2.kind = k
		g2.setup_guardian(1)
		g2.position = Vector2(home.x, feet_y - 10.0)
		level.add_child(g2)
		p.global_position = Vector2(home.x - 200.0, feet_y)
		p.velocity = Vector2.ZERO
		p.snap_camera()
		check(g2.gargoyle_sprite != null and g2.gargoyle_sprite.texture.resource_path.ends_with("brute_%s.png" % k) and g2.gargoyle_sprite.hframes == 10, "Gardien %s : sa propre image" % k)
		await frames(4)
		g2.special_timer = 0.0
		var seen := {}
		var waves := 0
		var stones := 0
		var blocked := false
		var pushed := false
		var start_x: float = p.global_position.x
		for _i in 480:
			await get_tree().physics_frame
			if not seen.has(g2.move) and g2.move == g2.Move.GUARD:
				var hp: int = g2.health
				g2.apply_hit(-1)
				blocked = g2.health == hp
			seen[g2.move] = true
			waves = maxi(waves, get_tree().get_nodes_in_group("boss_wave").size())
			stones = maxi(stones, get_tree().get_nodes_in_group("guardian_stone").size())
			pushed = pushed or p.global_position.x < start_x - 40.0
			if seen.has(g2.Move.REST) and g2.move == g2.Move.NONE:
				break
		match k:
			"lanceur":
				check(seen.has(g2.Move.THROW) and waves >= 1, "lanceur : il arrache un bloc et le lance")
			"cuirasse":
				check(seen.has(g2.Move.GUARD) and blocked, "cuirasse : en garde, un coup de face ne passe pas")
				check(waves == 2, "cuirasse : puis il abat ses poings, deux ondes de choc (%d)" % waves)
			"bondisseur":
				check(seen.has(g2.Move.HOP) and g2.hops_left == 0 and seen.has(g2.Move.REST), "bondisseur : trois bonds d'affilee")
				check(waves >= 2, "bondisseur : chaque reception fend le sol")
			"hurleur":
				check(seen.has(g2.Move.ROAR) and pushed, "hurleur : son hurlement repousse le joueur")
				check(stones == 3, "hurleur : trois gravats tombent (%d)" % stones)
		g2.free()
		for node in get_tree().get_nodes_in_group("boss_wave") + get_tree().get_nodes_in_group("guardian_stone"):
			node.free()
		await frames(2)
	guardian.global_position = home
	guardian.special_timer = 999.0

func test_tutorial() -> void:
	section("Tutoriel : touches bloquees, etapes, automate, retour au menu")
	GameState.reset_for_new_adventure()
	var kills_before: int = GameState.total_kills
	main._start_tutorial()
	await wait(1.6)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	check(level.is_in_group("tutorial") and not main.menu_ui_layer.visible, "le tutoriel demarre a la place du menu")
	check(p.locked_actions.has("jump") and p.locked_actions.has("power_primary") and p.locked_actions.has("dash"), "au debut : saut, attaque et dash bloques")
	var hint_texts := []
	for hint in level.hints:
		hint_texts.append(" ".join(hint.keys))
	check(not hint_texts.has("MAJ"), "le tutoriel ne parle pas du dash (pouvoir de gemme)")
	p.global_position.x = 600.0
	p.snap_camera()
	await frames(4)
	check(not p.locked_actions.has("jump") and p.locked_actions.has("power_primary"), "apres quelques pas : le saut se debloque, pas l'attaque")
	p.global_position.x = 1500.0
	p.facing = 1.0
	p.snap_camera()
	await frames(3)
	check(level.phase == 2 and level.wave.size() == 1 and not level.explaining and p.locked_actions.has("power_primary"), "un sanglier au loin : pas encore d'arret, [L] attend")
	# On avance : le temps ne s'arrete qu'une fois le sanglier a portee du tir, et [L] appuye la le touche.
	check(await _walk_until_explained(level, p, 1500.0), "en avancant vers le sanglier : le temps s'arrete")
	check(level._nearest_gap() <= level.BOLT_REACH and Engine.time_scale < 0.1, "L : arret seulement a portee du tir (%d px)" % int(level._nearest_gap()))
	check(not p.locked_actions.has("power_primary"), "L : la touche marche des l'arret")
	var boar_hp: int = level.wave[0].health
	await _tap(KEY_L)
	await wait(0.9)
	check(not is_instance_valid(level.wave[0]) or level.wave[0].health < boar_hp, "L appuye pendant l'arret : le tir touche le sanglier")
	check(not level.explaining and is_equal_approx(Engine.time_scale, 1.0), "puis le jeu reprend")
	p.global_position.x = 2600.0
	await frames(3)
	check(level.phase == 3 or p.global_position.x <= level.gate_x + 1.0, "on ne passe pas tant que le sanglier est la")
	_kill_wave(level)
	await frames(4)
	check(level.phase == 3 and level.gate_x == INF, "sanglier battu : la route est libre")
	p.global_position.x = 2320.0
	p.facing = 1.0
	p.snap_camera()
	await frames(3)
	check(level.phase == 4 and level.wave.size() == 3 and p.locked_actions.has("sword_throw"), "rapaces au loin : [M] attend")
	check(await _walk_until_explained(level, p, 2320.0), "rapaces : le temps s'arrete en approchant")
	check(level._nearest_gap() <= level.WAVE_REACH and not p.locked_actions.has("sword_throw"), "M : arret seulement a portee de l'onde (%d px), M debloque" % int(level._nearest_gap()))
	await _tap(KEY_M)
	await wait(1.3)
	check(level.wave.any(func(b) -> bool: return not is_instance_valid(b) or b.is_queued_for_deletion()), "M appuye pendant l'arret : l'onde touche un rapace")
	_kill_wave(level)
	await frames(4)
	# Lecon de visee : retenu sous la dalle du milieu, trois betes perchees, l'onde part ou on vise.
	p.global_position.x = level.AIM_X - 10.0
	p.facing = 1.0
	p.snap_camera()
	await frames(3)
	check(level.phase == 6 and level.explaining, "visee : le temps s'arrete sous les dalles")
	# Pendant l'arret : Z + D (viser) ne ferment pas le texte, M tire en diagonale et touche la bete de droite.
	press_key(KEY_Z, true)
	press_key(KEY_D, true)
	await frames(2)
	check(level.explaining, "visee : Z et D tenus ne ferment pas le texte")
	var right_beast: Node = level.wave[2]
	p.sword_timer = 0.0                                      # l'onde vient de servir contre les rapaces
	await _tap(KEY_M)
	press_key(KEY_D, false)
	press_key(KEY_Z, false)
	await wait(1.3)
	check(not is_instance_valid(right_beast) or right_beast.is_queued_for_deletion(), "visee : Z + D + M pendant l'arret touchent la bete de droite")
	check(level.phase == 6 and level.wave.size() == 3, "visee : trois betes se posent sur les trois dalles")
	check(is_equal_approx(level.aim_sign.rotation, PI * 0.5) and is_equal_approx(level.aim_sign.position.x, level.AIM_X), "visee : la pancarte sous la dalle du milieu montre le sol")
	var perched := true
	for beast in level.wave:
		if is_instance_valid(beast) and beast.global_position.y > level.AIM_TOP + 4.0:
			perched = false
	check(perched, "elles restent perchees sur leur dalle")
	p.global_position.x = level.AIM_X + 300.0
	await frames(3)
	check(absf(p.global_position.x - level.AIM_X) <= 30.0, "le joueur est retenu sous la dalle du milieu")
	p.global_position.x = level.AIM_X
	p.velocity = Vector2.ZERO
	await frames(3)
	p._cast_wave_arc(Vector2.UP)
	await wait(1.3)
	p.global_position.x = level.AIM_X + 26.0                 # au bord du passage : la diagonale porte encore
	await frames(2)
	p._cast_wave_arc(Vector2(-1.0, -1.0))
	await wait(1.3)
	check(level._wave_cleared(), "haut, diagonale gauche (depuis le bord droit), diagonale droite : les trois ondes font mouche")
	await frames(4)
	check(level.phase == 7 and level.gate_left == -INF, "visee reussie : on repart")
	await wait(1.0)
	check(absf(level.aim_sign.rotation) < 0.01, "visee reussie : la pancarte a pivote vers la droite")
	await _tutorial_down_shot_lesson(level, p)
	await _tutorial_guard_lesson(level, p)
	p.global_position = Vector2(5220.0, level.FLOOR_TOP - 21.0)
	p.facing = 1.0
	p.current_health = 3
	p.snap_camera()
	check(await _hold_until_explained(level, p, 5220.0), "deux sangliers foncent : le temps s'arrete")
	check(level.phase == 12 and not p.locked_actions.has("grenade_throw") and p.locked_actions.has("dash"), "deux sangliers : la grenade (K) est debloquee, aucun pouvoir de gemme")
	check(level._nearest_gap() <= level.GRENADE_REACH, "K : arret seulement quand une grenade lancee la les attrape (%d px)" % int(level._nearest_gap()))
	check(level.wave.size() == 2 and level.wave[0].global_position.distance_to(level.wave[1].global_position) < 96.0, "les deux sangliers restent groupes : une grenade entre eux les touche tous les deux")
	var boars: Array = level.wave.duplicate()
	p.grenade_timer = 0.0
	await _tap(KEY_K)
	for _i in 160:                                           # 2 s de meche, joueur immobile
		p.global_position.x = 5220.0
		p.velocity.x = 0.0
		await frames(1)
	check(boars.all(func(b) -> bool: return not is_instance_valid(b) or b.health < 3), "K appuye pendant l'arret : la grenade touche les deux sangliers")
	check(p.current_health == 3, "lancee a cet instant, la grenade ne souffle pas le joueur")
	_kill_wave(level)
	await frames(4)
	check(level.phase == 13, "les deux sangliers battus, on continue")
	check(GameState.total_kills == kills_before, "les betes du tutoriel ne comptent pas dans la partie")
	p.global_position.x = level.ARENA_LEFT + 480.0
	p.snap_camera()
	await wait(0.8)
	var boss: Node = level.boss
	check(boss.is_awake() and level.boss_bar.visible, "l'automate se reveille")
	# Le joueur se fait ecraser : intervention, et l'automate devient plus facile.
	var hp_before: int = boss.health
	p.current_health = 2
	p.invulnerability_timer = 0.0
	boss._strike("slam")
	await frames(2)
	check(level.explaining and is_equal_approx(Engine.time_scale, 0.5), "touche : le temps ralentit de moitie pour expliquer l'erreur")
	check(level.overlay.label.text.find("atterrit") >= 0, "l'explication parle de la zone ou il atterrit")
	check(boss.ease_level == 1 and boss.health < hp_before and boss.slow() > 1.0, "l'automate ralentit et s'abime : le combat devient plus simple")
	await wait(0.6)
	check(p.current_health == 3 and is_equal_approx(Engine.time_scale, 1.0), "on ne meurt pas : la vie est rendue")
	check(GameState.total_deaths == 0, "aucune mort comptee")
	var ended := [false]
	level.finished.connect(func() -> void: ended[0] = true)
	for _i in 40:
		if boss.state != boss.State.DEAD:
			boss.apply_hit(-1)
	check(boss.state == boss.State.DEAD, "l'automate tombe en morceaux")
	await wait(3.5)
	check(ended[0], "le tutoriel se termine")
	await wait(2.5)
	check(main.menu_ui_layer.visible and main.current_level == null, "puis le menu s'ouvre")
	check(is_equal_approx(Engine.time_scale, 1.0), "le temps est revenu a la normale")

## Appuie (ou relâche) une touche comme le clavier ou les boutons tactiles (TouchControls envoie les mêmes).
func press_key(key: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

## Appui bref sur une touche (deux images).
func _tap(key: Key) -> void:
	press_key(key, true)
	await frames(2)
	press_key(key, false)

## Tuto : bat les bêtes encore debout de la vague.
func _kill_wave(level: Node) -> void:
	for beast in level.wave:
		if is_instance_valid(beast) and not beast.is_queued_for_deletion():
			beast.apply_hit(-1, true)

## Tuto : le joueur avance vers la droite (6 px par image) jusqu'à ce que le temps s'arrête pour une explication.
func _walk_until_explained(level: Node, p: Node, from_x: float) -> bool:
	var x := from_x
	for _i in 300:
		if level.explaining:
			return true
		x = minf(x + 6.0, level.gate_x)
		p.global_position.x = x
		p.velocity.x = 0.0
		await frames(1)
	return level.explaining

## Tuto : le joueur reste planté en `x` jusqu'à ce que le temps s'arrête (les bêtes viennent à lui).
func _hold_until_explained(level: Node, p: Node, x: float) -> bool:
	for _i in 600:
		if level.explaining:
			return true
		p.global_position.x = x
		p.velocity.x = 0.0
		await frames(1)
	return level.explaining

func _bolts() -> Array:
	return get_tree().get_nodes_in_group("player_projectile").filter(func(n: Node) -> bool: return n.get("aim") is Vector2)

## Le joueur posé sur une bûche, puis un saut vers l'autre (comme si on appuyait sur ESPACE et D).
func _jump_from_log(level: Node, p: Node, side: float) -> void:
	p.global_position = Vector2(level.LOG_X + side * level.LOG_SPREAD, level.FLOOR_TOP - level.LOG_SIZE.y - 24.0)
	p.velocity = Vector2.ZERO
	await frames(2)
	for _i in 60:                         # attendre d'être posé
		await frames(1)
		if p.is_on_floor():
			break
	await frames(2)
	p.velocity = Vector2(0.0, p.jump_force)

func _real_sleep(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().physics_frame

## Leçon du tir vers le bas : deux bûches, un sanglier bloqueur, le ralenti du premier saut.
func _tutorial_down_shot_lesson(level: Node, p: Node) -> void:
	check(p.locked_actions.has("shot_down"), "avant la lecon : pas de tir vers le bas")
	p.global_position = Vector2(level.LOG_X - 200.0, level.FLOOR_TOP - 30.0)
	p.snap_camera()
	await frames(3)
	var boar: Node = level.log_boar
	check(level.phase == 8 and not level.explaining and p.locked_actions.has("shot_down"), "un sanglier bloqueur : au sol, loin de lui, pas encore d'arret")
	check(boar != null and boar.health == level.LOG_BOAR_HP and absf(boar.global_position.x - level.LOG_X) < 2.0, "le sanglier est plante entre les buches")
	# Sur la premiere buche : « saute par-dessus » (le saut marche d'ici).
	p.global_position = Vector2(level.LOG_X - level.LOG_SPREAD, level.FLOOR_TOP - level.LOG_SIZE.y - 24.0)
	p.velocity = Vector2.ZERO
	for _i in 60:
		await frames(1)
		if level.explaining:
			break
	check(level.explaining and level.overlay.label.text.find("Saute") >= 0 and p.locked_actions.has("shot_down"), "sur une buche : le temps s'arrete, « saute par-dessus »")
	await _real_sleep(0.4)
	check(not level.explaining, "puis le jeu reprend")
	# En l'air au-dessus de lui : arret, [S] + [L]. S tenu ne ferme pas le texte ; L tire vers le bas et le touche.
	await _jump_from_log(level, p, -1.0)
	await frames(3)
	p.global_position.x = level.LOG_X
	for _i in 10:
		await frames(1)
		if level.explaining:
			break
	check(level.explaining and level.overlay.label.text.find("[S] + [L]") >= 0 and level._above_log_boar(), "en l'air au-dessus du sanglier : le temps s'arrete, le texte montre [S] + [L]")
	check(not p.locked_actions.has("shot_down") and level.hints[8].target == 1.0, "le tir vers le bas est debloque des l'arret, sa pancarte s'affiche")
	check(p.locked_actions.has("sword_throw"), "l'onde attend la fin de la lecon")
	press_key(KEY_S, true)
	await frames(2)
	check(level.explaining, "S tenu : le texte attend L")
	p.attack_timer = 0.0
	await _tap(KEY_L)
	press_key(KEY_S, false)
	await wait(0.4)
	p.global_position.x = level.LOG_X + level.LOG_SPREAD
	check(boar.health == level.LOG_BOAR_HP - 1, "S + L pendant l'arret : le tir vers le bas touche le sanglier")
	check(not level.explaining and level.jump_slow_state == "armed", "puis le jeu reprend ; le ralenti du premier saut attend le prochain saut")
	for _i in 60:
		await frames(1)
		if p.is_on_floor():
			break
	p.global_position.x = level.LOG_X + 400.0
	await frames(3)
	check(p.global_position.x <= level.gate_x + 1.0, "il bloque le passage tant qu'il est debout")
	# De face, il pare : un tir droit rebondit.
	p.global_position = Vector2(level.LOG_X - 160.0, level.FLOOR_TOP - 24.0)
	p.velocity = Vector2.ZERO
	p.facing = 1.0
	await frames(4)
	p.attack_timer = 0.0
	p._fire_green_bolt()
	await wait(0.5)
	check(boar.health == level.LOG_BOAR_HP - 1, "de face, le tir rebondit sur le sanglier bloqueur")
	# Premier saut : rien au debut du saut, ralenti a 70 % a 40 % du saut.
	await _jump_from_log(level, p, -1.0)
	await frames(2)
	check(level.jump_slow_state == "jump" and is_equal_approx(Engine.time_scale, 1.0), "premier saut : le temps est normal au depart")
	await wait(0.4 * level._jump_airtime() + 0.05)
	check(level.jump_slow_state == "slow" and is_equal_approx(Engine.time_scale, level.FIRST_JUMP_SLOW), "a 40 % du saut : le temps passe a 70 %")
	# Bas + tir, envoyes comme par la croix tactile (fleche bas) et le bouton TIR (L).
	p.global_position.x = level.LOG_X
	p.attack_timer = 0.0
	var before := _bolts().size()
	press_key(KEY_DOWN, true)
	press_key(KEY_L, true)
	await frames(2)
	press_key(KEY_L, false)
	press_key(KEY_DOWN, false)
	p.global_position.x = level.LOG_X + level.LOG_SPREAD     # il retombe sur l'autre bûche, pas sur le sanglier
	var down := _bolts().filter(func(b: Node) -> bool: return b.aim.is_equal_approx(Vector2.DOWN))
	check(_bolts().size() == before + 1 and down.size() == 1, "bas + L (croix tactile + bouton TIR) : un tir classique part vers le bas")
	check(is_equal_approx(Engine.time_scale, level.FIRST_JUMP_SLOW), "juste apres le tir : encore au ralenti")
	await _real_sleep(0.16)
	check(is_equal_approx(Engine.time_scale, 1.0) and level.jump_slow_state == "done", "0,1 s apres le tir : le temps revient a la normale")
	await wait(0.4)
	check(boar.health == level.LOG_BOAR_HP - 2, "tire d'en haut : le sanglier est touche")
	# Une seule fois : le saut suivant ne ralentit plus.
	await _jump_from_log(level, p, 1.0)
	await wait(0.6)
	check(is_equal_approx(Engine.time_scale, 1.0) and level.jump_slow_state == "done", "le saut suivant : plus de ralenti")
	# Sans tir : le ralenti s'arrete seul au bout d'une seconde (reglage force pour le verifier).
	level.jump_slow_state = "armed"
	await _jump_from_log(level, p, -1.0)
	await wait(0.4 * level._jump_airtime() + 0.05)
	check(level.jump_slow_state == "slow", "ralenti relance pour le test")
	await _real_sleep(0.85)
	check(is_equal_approx(Engine.time_scale, level.FIRST_JUMP_SLOW), "sans tir : encore ralenti apres 0,85 s")
	await _real_sleep(0.25)
	check(is_equal_approx(Engine.time_scale, 1.0) and level.jump_slow_state == "done", "sans tir : le temps revient au bout d'une seconde")
	# Clavier : S + L, en l'air au-dessus de lui, jusqu'a le battre.
	for _i in 2:
		await _jump_from_log(level, p, -1.0)
		await frames(3)
		p.global_position.x = level.LOG_X
		p.attack_timer = 0.0
		press_key(KEY_S, true)
		press_key(KEY_L, true)
		await frames(2)
		press_key(KEY_L, false)
		press_key(KEY_S, false)
		p.global_position.x = level.LOG_X + level.LOG_SPREAD
		await wait(0.5)
	check(not is_instance_valid(boar) or boar.is_queued_for_deletion() or boar.health <= 0, "S + L en l'air : le sanglier bloqueur tombe")
	await frames(4)
	check(level.phase == 9 and level.gate_x == INF and not p.locked_actions.has("sword_throw"), "lecon finie : la route est libre, l'onde revient")
	check(is_equal_approx(Engine.time_scale, 1.0), "lecon finie : temps normal")

## Garde le joueur immobile en l'air pendant `seconds` (invulnérabilité remise à zéro à chaque image),
## et rend le nombre de coups encaissés.
func _hold_in_air(p: Node, at: Vector2, seconds: float) -> int:
	var before: int = p.damage_taken_count
	var t := 0.0
	while t < seconds:
		p.global_position = at
		p.velocity = Vector2.ZERO
		p.invulnerability_timer = 0.0
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	return p.damage_taken_count - before

## Pierres qui tombent (semi-boss hurleur, Colosse) : elles touchent le joueur pendant la chute, même en l'air.
func test_falling_stones_hit_airborne() -> void:
	section("Pierres qui tombent : touche en l'air, une seule fois")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	GameState.dev_infinite_health = false
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	var ground_y: float = level.get_node("Ground").global_position.y - 40.0
	var x := 900.0
	var MiniBoss = load("res://scripts/enemies/MiniBoss.gd")
	# Gravat du semi-boss : joueur en plein saut, 150 px au-dessus de la marque.
	var stone = MiniBoss.FallingStone.new()
	level.add_child(stone)
	stone.global_position = Vector2(x, ground_y)
	var hits: int = await _hold_in_air(p, Vector2(x, ground_y - 21.0 - 150.0), stone.delay + stone.fall_time + 0.2)
	check(hits == 1, "semi-boss : le gravat touche le joueur en l'air, une seule fois (%d)" % hits)
	# À côté de la trajectoire : rien.
	stone = MiniBoss.FallingStone.new()
	level.add_child(stone)
	stone.global_position = Vector2(x + 140.0, ground_y)
	hits = await _hold_in_air(p, Vector2(x, ground_y - 21.0 - 150.0), stone.delay + stone.fall_time + 0.2)
	check(hits == 0, "semi-boss : un gravat a cote ne touche pas (%d)" % hits)
	# Pierre et rocher géant du Colosse (ils ne dépendent plus du boss une fois lancés).
	var boss = BossColossus.new()
	level.add_child(boss)
	boss.set_physics_process(false)
	boss.set_process(false)
	boss.global_position = Vector2(x + 3000.0, ground_y - 200.0)
	boss._spawn_rock(Vector2(x, ground_y), 0.0, 1)
	hits = await _hold_in_air(p, Vector2(x, ground_y - 21.0 - 400.0), 1.3)
	check(hits == 1, "Colosse : sa pierre touche le joueur en l'air pendant la chute, une seule fois (%d)" % hits)
	boss._spawn_meteor(Vector2(x + 600.0, ground_y))
	boss.queue_free()
	hits = await _hold_in_air(p, Vector2(x + 600.0, ground_y - 21.0 - 300.0), 1.7)
	check(hits == 1, "Colosse : le rocher geant touche le joueur en plein saut, une seule fois (%d)" % hits)
	GameState.dev_infinite_health = true
	p.current_health = p.max_health

## Leçon du sort de protection : un sanglier fonce, S au sol pare 3 coups, puis on l'achève avec L.
func _tutorial_guard_lesson(level: Node, p: Node) -> void:
	p.current_health = 3
	p.global_position = Vector2(level.GUARD_X - 100.0, level.FLOOR_TOP - 24.0)
	p.velocity = Vector2.ZERO
	p.facing = 1.0
	p.snap_camera()
	await frames(3)
	check(level.phase == 10 and not level.explaining and p.locked_actions.has("guard"), "un sanglier fonce de loin : pas encore d'arret, la bulle attend")
	check(await _hold_until_explained(level, p, level.GUARD_X - 100.0), "il approche : le temps s'arrete")
	check(level.overlay.label.text.find("[S]") >= 0 and level._nearest_gap() <= level.GUARD_REACH, "le texte presente la bulle [S] quand il est tout pres (%d px)" % int(level._nearest_gap()))
	check(not p.locked_actions.has("guard") and p.locked_actions.has("power_primary") and level.hints[9].target == 1.0, "la bulle est debloquee des l'arret, l'attaque attend, la pancarte s'affiche")
	press_key(KEY_S, true)
	await frames(2)
	check(p.guard.up, "S appuye pendant l'arret : la bulle se leve avant sa morsure")
	for _i in 1500:
		if level.guard_blocks >= level.GUARD_BLOCKS and level.explaining:
			break
		await frames(1)
	check(level.guard_blocks == level.GUARD_BLOCKS and p.current_health == 3 and p.guard.charges == 0, "S tenu au sol : ses trois coups sont pares, aucun degat")
	press_key(KEY_S, false)
	await frames(1)
	check(level.guard_stage == 2 and level.explaining and level.overlay.label.text.find("vide") >= 0, "bulle vide : le texte l'explique (retour en 15 s)")
	check(not p.locked_actions.has("power_primary") and level._nearest_gap() <= level.BOLT_REACH, "L debloque, le sanglier a portee du tir")
	p.attack_timer = 0.0
	await _tap(KEY_L)
	await wait(0.6)
	check(level._wave_cleared(), "L appuye pendant l'arret : le tir acheve le sanglier")
	_kill_wave(level)
	await frames(4)
	check(level.phase == 11 and level.gate_x == INF, "sanglier acheve : la route est libre")
	p.guard.charges = p.guard.MAX_CHARGES

## Un cœur perdu : les ennemis à moins de 2 m sont repoussés au-delà de 2 m. Deux cœurs en moins de 5 s : tout ce
## qui est à moins de 3 m part au-delà de 7 m et reste immobile 0,5 s. Murs et limites de l'arène tiennent.
func test_repel_on_hurt() -> void:
	section("Coeur perdu : ennemis colles repousses a 2 m ; 2 coeurs en 5 s : 7 m et 0,5 s immobiles ; murs et arene")
	var Repel = load("res://scripts/enemies/Repel.gd")
	var M: float = Repel.PX_PER_M
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	GameState.dev_infinite_health = false
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var floor_top: float = level.get_node("Ground").global_position.y - 40.0
	var feet_y := floor_top - 21.0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy != level.boss_ref:
			enemy.queue_free()
	for node in get_tree().get_nodes_in_group("shot_blocker"):
		if node.global_position.x > 800.0 and node.global_position.x < 2000.0:
			node.free()
	await frames(2)
	var px := 1400.0
	p.global_position = Vector2(px, feet_y)
	p.velocity = Vector2.ZERO
	p.snap_camera()
	var shadow := load("res://scenes/enemies/ShadowEnemy.tscn")
	# Coincé entre deux ennemis collés à lui.
	var left: Node = level._spawn_enemy(shadow, Vector2(px - 24.0, feet_y))
	var right: Node = level._spawn_enemy(shadow, Vector2(px + 24.0, feet_y))
	await frames(4)
	p.global_position = Vector2(px, feet_y)
	p.current_health = 30
	p.heart_loss_times.clear()
	p.invulnerability_timer = 0.0
	check(Repel.gap(p, left) < 2.0 * M and Repel.gap(p, right) < 2.0 * M, "deux ennemis colles au joueur, un de chaque cote")
	p.take_damage(1, px + 24.0)
	check(Repel.gap(p, left) > 2.0 * M and Repel.gap(p, right) > 2.0 * M, "un coeur perdu : les deux sont repousses a plus de 2 m (%d et %d px)" % [int(Repel.gap(p, left)), int(Repel.gap(p, right))])
	check(left.global_position.x < px and right.global_position.x > px, "chacun repousse de son cote")
	check(Repel.gap(p, left) < 3.0 * M and left.repel_freeze == 0.0, "un seul coeur : poussee courte, pas d'immobilisation")
	# Deuxième cœur en moins de 5 s : l'onde forte.
	left.global_position.x = px - 12.0 - 11.0 - 2.5 * M      # à 2,5 m du joueur (bord à bord)
	right.global_position.x = px + 12.0 + 11.0 + 1.0 * M     # à 1 m
	var far: Node = level._spawn_enemy(shadow, Vector2(px + 12.0 + 11.0 + 5.0 * M, feet_y))   # à 5 m : hors de portée
	await frames(3)
	p.global_position = Vector2(px, feet_y)
	var far_x: float = far.global_position.x
	p.invulnerability_timer = 0.0
	p.take_damage(1, px + 20.0)
	check(Repel.gap(p, left) > 7.0 * M and Repel.gap(p, right) > 7.0 * M, "2 coeurs en moins de 5 s : tout ce qui est a moins de 3 m part a plus de 7 m (%d et %d px)" % [int(Repel.gap(p, left)), int(Repel.gap(p, right))])
	check(absf(far.global_position.x - far_x) < 0.5 and far.repel_freeze == 0.0, "un ennemi a 5 m n'est pas touche par l'onde")
	check(is_equal_approx(left.repel_freeze, 0.5) and is_equal_approx(right.repel_freeze, 0.5), "les ennemis repousses sont immobilises 0,5 s")
	# Immobilisés 0,5 s, puis ils repartent vers le joueur.
	p.global_position = Vector2(px, feet_y)
	for e in [left, right]:
		e.aggro_lock_timer = 0.0
	var lx: float = left.global_position.x
	var rx: float = right.global_position.x
	await wait(0.4)
	check(absf(left.global_position.x - lx) < 0.5 and absf(right.global_position.x - rx) < 0.5 and left.repel_freeze > 0.0, "0,4 s apres : toujours immobiles")
	await wait(0.6)
	check(left.repel_freeze == 0.0 and right.repel_freeze == 0.0 and left.modulate == Color(1, 1, 1), "0,5 s passees : l'immobilisation est finie, la teinte revient")
	check(absf(left.global_position.x - lx) > 2.0 or absf(right.global_position.x - rx) > 2.0, "ensuite ils bougent de nouveau")
	# Deux cœurs à plus de 5 s d'écart : pas d'onde forte.
	far.free()
	p.global_position = Vector2(px, feet_y)
	p.heart_loss_times.clear()
	right.global_position.x = px + 12.0 + 11.0 + 1.0 * M
	left.global_position.x = px - 400.0
	await frames(2)
	p.global_position = Vector2(px, feet_y)
	p.invulnerability_timer = 0.0
	p.take_damage(1, px + 20.0)
	p.heart_loss_times[0] -= 6.0
	right.global_position.x = px + 12.0 + 11.0 + 1.0 * M
	await frames(2)
	p.global_position = Vector2(px, feet_y)
	p.invulnerability_timer = 0.0
	p.take_damage(1, px + 20.0)
	check(Repel.gap(p, right) > 2.0 * M and Repel.gap(p, right) < 3.0 * M and right.repel_freeze == 0.0, "deux coeurs a 6 s d'ecart : seulement la poussee de 2 m")
	# Un mur derrière l'ennemi : la poussée s'arrête contre lui, sans le traverser.
	left.free()
	p.heart_loss_times.clear()
	var wall_x := px + 140.0
	level._add_pedestal(wall_x, 72.0, 70.0, floor_top)
	right.global_position.x = px + 30.0
	await frames(3)
	p.global_position = Vector2(px, feet_y)
	p.invulnerability_timer = 0.0
	p.take_damage(1, px + 20.0)
	p.invulnerability_timer = 0.0
	p.take_damage(1, px + 20.0)
	check(right.global_position.x < wall_x - 32.0 and right.global_position.x > px, "un socle derriere : l'ennemi s'arrete contre lui (x = %d, socle a %d)" % [int(right.global_position.x), int(wall_x)])
	right.free()
	_blocker_at(wall_x).free()
	# Le boss : repoussé et immobilisé, mais jamais hors de l'arène.
	var boss: Node = level.boss_ref
	await _enter_arena(p)
	for i in 30:
		if not boss.flying and boss.perch == null and boss.is_on_floor():
			break
		await frames(5)
	boss.state = boss.State.IDLE
	boss.idle_timer = 5.0
	boss.velocity = Vector2.ZERO
	boss.global_position.x = boss.arena_max_x - 40.0
	await frames(2)
	p.global_position = Vector2(boss.global_position.x - 50.0, feet_y)
	p.heart_loss_times.clear()
	p.invulnerability_timer = 0.0
	p.take_damage(1, boss.global_position.x)
	p.invulnerability_timer = 0.0
	p.take_damage(1, boss.global_position.x)
	check(boss.global_position.x <= boss.arena_max_x + 0.5, "boss pousse vers le bord : il reste dans l'arene (x = %d, limite %d)" % [int(boss.global_position.x), int(boss.arena_max_x)])
	check(is_equal_approx(boss.repel_freeze, 0.5), "le boss est immobilise 0,5 s")
	boss.repel_freeze = 0.0
	boss.state = boss.State.IDLE
	boss.idle_timer = 5.0
	p.global_position = Vector2(boss.global_position.x + 60.0, feet_y)
	p.heart_loss_times.clear()
	p.invulnerability_timer = 0.0
	p.take_damage(1, boss.global_position.x)
	p.invulnerability_timer = 0.0
	p.take_damage(1, boss.global_position.x)
	check(Repel.gap(p, boss) > 7.0 * M and boss.global_position.x >= boss.arena_min_x - 0.5, "boss pousse vers le milieu : a plus de 7 m du joueur (%d px), dans l'arene" % int(Repel.gap(p, boss)))
	GameState.dev_infinite_health = true
	GameState.reset_for_new_adventure()

func test_down_shot() -> void:
	section("Tir vers le bas : bas + L")
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	p.locked_actions.clear()
	p.attack_timer = 0.0
	var before := _bolts().size()
	press_key(KEY_S, true)
	press_key(KEY_L, true)
	await frames(2)
	press_key(KEY_L, false)
	press_key(KEY_S, false)
	var shots: Array = _bolts()
	check(shots.size() == before + 1 and shots[-1].aim.is_equal_approx(Vector2.DOWN), "S + L : un tir classique vers le bas")
	await wait(p.attack_cooldown + 0.1)
	p.attack_timer = 0.0
	before = _bolts().size()
	press_key(KEY_L, true)
	await frames(2)
	press_key(KEY_L, false)
	shots = _bolts()
	check(shots.size() == before + 1 and absf(shots[-1].aim.y) < 0.01, "L seul : le tir part toujours droit devant")

func _fx_texture_path(shot: Node) -> String:
	var sprite: Sprite2D = shot.fx
	return sprite.texture.resource_path if sprite != null and sprite.texture != null else ""

func _attack_textures(p: Node) -> Array:
	var bolts_before := _bolts().size()
	p._spawn_bolt(Vector2.DOWN)                   # le tir vers le bas et les 8 directions passent par _spawn_bolt
	var bolt: Node = _bolts()[bolts_before]
	p._cast_wave_arc(Vector2.RIGHT)
	var wave: Node = get_tree().get_nodes_in_group("player_wave_arc")[-1]
	p._throw_grenade(Vector2.RIGHT)
	var grenade: Node = get_tree().get_nodes_in_group("player_grenade")[-1]
	var paths := [_fx_texture_path(bolt), _fx_texture_path(wave), _fx_texture_path(grenade)]
	for n in [bolt, wave, grenade]:
		n.queue_free()
	return paths

## Particules d'aura lancées par le joueur en marchant (6 passages de l'aura).
func _walk_particles(p: Node) -> int:
	var parent: Node = p.get_parent()
	var before := parent.get_child_count()
	for _i in 6:
		p.velocity.x = 320.0
		p.aura_timer = 0.0
		p._update_gem_aura(0.2)
	var spawned := 0
	for i in range(before, parent.get_child_count()):
		var c := parent.get_child(i)
		if c is Sprite2D and c.texture != null and (c.texture.resource_path.ends_with("wisp.png") or c.texture.resource_path.ends_with("puff.png")):
			spawned += 1
	p.velocity.x = 0.0
	return spawned

## Vitrail noir équipé : les attaques prennent leur deuxième texture (démoniaque) et Mentchik ne laisse
## aucune particule en marchant. Sans lui, rien ne change.
func test_black_gem_dark_attacks() -> void:
	section("Vitrail noir : attaques demoniaques, pas de particules de marche")
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var ids = GameState.POWER_IDS
	var saved_equipped: Array = GameState.equipped_powers.duplicate()
	var saved_levels: Dictionary = GameState.gem_levels.duplicate()
	GameState.equipped_powers.clear()
	p.power_manager._refresh_active_powers()
	var plain := _attack_textures(p)
	check(plain == ["res://img/fx/bolt.png", "res://img/fx/crescent.png", "res://img/fx/flask.png"], "sans vitrail noir : tir, onde et grenade gardent leur texture (%s)" % [plain])
	GameState.equipped_powers.append(ids.BLACK_CORRUPTION)
	GameState.equipped_powers.append(ids.GREEN_NATURE)
	GameState.gem_levels[ids.BLACK_CORRUPTION] = maxi(1, GameState.gem_level(ids.BLACK_CORRUPTION))
	GameState.gem_levels[ids.GREEN_NATURE] = maxi(1, GameState.gem_level(ids.GREEN_NATURE))
	p.power_manager._refresh_active_powers()
	var dark := _attack_textures(p)
	check(dark == ["res://img/fx/bolt_dark.png", "res://img/fx/crescent_dark.png", "res://img/fx/flask_dark.png"], "vitrail noir : tir, onde et grenade en texture sombre (%s)" % [dark])
	check(PixelFx.attack_fx("explosion", true) == "explosion_dark" and PixelFx.attack_fx("bolt_hit", true) == "bolt_hit_dark", "vitrail noir : explosion et impact du tir en version sombre")
	check(PixelFx.attack_fx("spark", true) == "spark", "effet sans deuxieme texture : texture normale gardee")
	check(not p.walk_particles_allowed(), "vitrail noir : particules de marche coupees")
	await frames(2)
	if p.is_on_floor():
		check(_walk_particles(p) == 0, "vitrail noir : aucune particule (volute ni poussiere) en marchant")
	GameState.equipped_powers = saved_equipped
	GameState.gem_levels = saved_levels
	p.power_manager._refresh_active_powers()
	check(p.walk_particles_allowed(), "sans vitrail noir : poussiere de course permise")
	await frames(2)

## Tirs visés de [L] (tir), [M] (onde) ou [K] (grenade) présents dans la scène.
func _aimed_shots(kind: String) -> Array:
	match kind:
		"M":
			return get_tree().get_nodes_in_group("player_wave_arc")
		"K":
			return get_tree().get_nodes_in_group("player_grenade")
	return _bolts()

func _shot_dir(kind: String, shot: Node) -> Vector2:
	return shot.direction if kind == "M" else shot.aim

## [L], [M] et [K] visent dans les 8 directions selon les touches tenues ; sans touche, droit devant.
func test_eight_way_aim() -> void:
	section("Visee a 8 directions : L (tir), M (onde), K (grenade)")
	var PC = load("res://scripts/player/PlayerController.gd")
	var d := 1.0 / sqrt(2.0)
	var combos := [
		[[KEY_Q], Vector2.LEFT, "gauche"],
		[[KEY_Z, KEY_Q], Vector2(-d, -d), "haut-gauche"],
		[[KEY_Z], Vector2.UP, "haut"],
		[[KEY_Z, KEY_D], Vector2(d, -d), "haut-droit"],
		[[KEY_D], Vector2.RIGHT, "droit"],
		[[KEY_S, KEY_D], Vector2(d, d), "bas-droit"],
		[[KEY_S], Vector2.DOWN, "bas"],
		[[KEY_S, KEY_Q], Vector2(-d, d), "bas-gauche"],
		[[KEY_UP, KEY_LEFT], Vector2(-d, -d), "fleches haut-gauche"],
		[[KEY_DOWN, KEY_RIGHT], Vector2(d, d), "fleches bas-droit"],
	]
	check(PC.aim_from_keys(false, false, false, false, 1.0) == Vector2.RIGHT and PC.aim_from_keys(false, false, false, false, -1.0) == Vector2.LEFT, "sans touche : droit devant, du cote regarde")
	check(PC.aim_from_keys(true, true, false, false, -1.0) == Vector2.LEFT and PC.aim_from_keys(true, true, true, false, 1.0) == Vector2.UP, "gauche + droite s'annulent")
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var infinite: bool = GameState.dev_infinite_health
	GameState.dev_infinite_health = true
	p.locked_actions.clear()
	for action in [["L", KEY_L], ["M", KEY_M], ["K", KEY_K]]:
		var kind: String = action[0]
		for combo in combos + [[[], Vector2.ZERO, "sans touche"]]:
			p.attack_timer = 0.0
			p.sword_timer = 0.0
			p.grenade_timer = 0.0
			var before: Array = _aimed_shots(kind)
			for key in combo[0]:
				press_key(key, true)
			await frames(1)
			var want: Vector2 = combo[1] if combo[1] != Vector2.ZERO else Vector2(-1.0 if p.facing < 0.0 else 1.0, 0.0)
			press_key(action[1], true)
			await frames(2)
			press_key(action[1], false)
			for key in combo[0]:
				press_key(key, false)
			var fresh: Array = _aimed_shots(kind).filter(func(s: Node) -> bool: return not before.has(s))
			var hit := false
			for s in fresh:
				if _shot_dir(kind, s).is_equal_approx(want):
					hit = true
			check(hit, "%s + %s : part vers %s" % [kind, combo[2], str(want)])
			for s in fresh:
				s.queue_free()
			await frames(2)
	# Sort de protection : S au sol lève la bulle ; S + L tire vers le bas sans la faire tomber.
	for _i in 60:
		if p.is_on_floor():
			break
		await frames(1)
	p.attack_timer = 0.0
	var before_down := _bolts()
	press_key(KEY_S, true)
	await frames(3)
	var guard_up: bool = p.guard.up
	press_key(KEY_L, true)
	await frames(2)
	press_key(KEY_L, false)
	var down_ok := _bolts().filter(func(b: Node) -> bool: return not before_down.has(b) and b.aim.is_equal_approx(Vector2.DOWN)).size() > 0
	check(guard_up and p.guard.up and down_ok, "S au sol puis L : la bulle reste levee, le tir part vers le bas")
	press_key(KEY_S, false)
	await frames(3)
	# Tutoriel : tant que le tir vers le bas est verrouillé, bas ne compte pas (tir droit devant).
	p.locked_actions["shot_down"] = true
	press_key(KEY_S, true)
	await frames(1)
	var locked_aim: Vector2 = p._get_aim_direction()
	press_key(KEY_S, false)
	p.locked_actions.erase("shot_down")
	check(absf(locked_aim.y) < 0.01, "tir vers le bas verrouille : bas ne change pas la visee")
	GameState.dev_infinite_health = infinite
	await frames(3)

## Boîte de collision fixe pour les tests (sol, mur, faux ennemi).
func _static_box(parent: Node, center: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	var col := CollisionShape2D.new()
	col.shape = shape
	body.add_child(col)
	body.position = center
	parent.add_child(body)
	return body

## Faux ennemi fixe (compte les coups reçus) ; taille nulle : sans collision.
func _stub_foe(parent: Node, center: Vector2, size: Vector2) -> StaticBody2D:
	var stub := GDScript.new()
	stub.source_code = "extends StaticBody2D\nvar hits := 0\nvar health := 99\nfunc apply_hit(_power_id: int = -1, _forced: bool = false) -> bool:\n\thits += 1\n\treturn false\n"
	stub.reload()
	var foe := StaticBody2D.new()
	foe.set_script(stub)
	if size != Vector2.ZERO:
		var shape := RectangleShape2D.new()
		shape.size = size
		var col := CollisionShape2D.new()
		col.shape = shape
		foe.add_child(col)
	foe.position = center
	parent.add_child(foe)
	foe.add_to_group("enemy")
	return foe

## Suit une grenade lancée vers la droite : x le plus loin, vitesse juste avant et juste après le rebond au mur.
func _watch_wall_bounce(g: Node, st: Dictionary) -> void:
	if not is_instance_valid(g) or g.exploded:
		return
	st.max_x = maxf(st.max_x, g.position.x)
	if not st.has("after") and st.prev > 0.0 and g.velocity.x < 0.0:
		st["before"] = st.prev
		st["after"] = g.velocity.x
	st.prev = g.velocity.x

## Note l'âge et la mèche de chaque grenade à son explosion (elle est supprimée 0,5 s après).
func _note_booms(grenades: Dictionary, booms: Dictionary) -> void:
	for key in grenades:
		var g = grenades[key]
		if not booms.has(key) and is_instance_valid(g) and g.exploded:
			booms[key] = [g.fuse, g.fuse_time]

func _test_grenade(parent: Node, pos: Vector2, aim: Vector2) -> Node:
	var g: Node = load("res://scenes/player/Grenade.tscn").instantiate()
	g.position = pos
	g.aim = aim
	parent.add_child(g)
	return g

## Grenade [K] : elle tombe, rebondit, roule en ralentissant, s'arrête contre un mur ou un ennemi sans exploser,
## puis explose 2 s après le lancer.
func test_grenade_rolls() -> void:
	section("Grenade : gravite, roule, pas d'explosion au contact, explose a 2 s (moitie du reste par ennemi touche)")
	var arena := Node2D.new()
	arena.position = Vector2(40000.0, -20000.0)   # loin de tout : le sol de l'arène a son dessus en y = 0
	add_child(arena)
	_static_box(arena, Vector2(3000.0, 20.0), Vector2(12000.0, 40.0))
	var wall := _static_box(arena, Vector2(3160.0, -100.0), Vector2(20.0, 200.0))   # face gauche en x = 3150
	wall.add_to_group("shot_blocker")
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	check(is_equal_approx(p.grenade_cooldown, 30.0 * 0.7), "recharge de la grenade : 30 % plus courte (21 s)")
	var foe := _stub_foe(arena, Vector2(5840.0, -20.0), Vector2(30.0, 40.0))     # face droite en x = 5855
	# Pile pour la mèche cumulée : un ennemi en l'air (dessus en y = -130), un autre au sol en dessous.
	var foe_top := _stub_foe(arena, Vector2(8000.0, -120.0), Vector2(30.0, 20.0))
	var foe_bottom := _stub_foe(arena, Vector2(8000.0, -20.0), Vector2(30.0, 40.0))
	await frames(2)
	var a: Node = _test_grenade(arena, Vector2(0.0, -30.0), Vector2.RIGHT)        # sol libre
	var b: Node = _test_grenade(arena, Vector2(3000.0, -30.0), Vector2.RIGHT)     # vers le mur
	var c: Node = _test_grenade(arena, Vector2(6000.0, -30.0), Vector2.LEFT)      # vers l'ennemi
	var d: Node = _test_grenade(arena, Vector2(8000.0, -200.0), Vector2.DOWN)     # sur la pile d'ennemis
	check(a.damage == 4 and is_equal_approx(a.blast_radius, 96.0 + 12.5), "grenade : 4 degats, rayon de 0,5 m de plus")
	var start_y: float = a.position.y
	var min_y := start_y
	var x06 := 0.0
	var vx06 := 0.0
	var landed06 := false
	var c_touch := -1.0
	var c_fuse_ok := false
	var c_last_x := 0.0
	var c_last_vx := 99.0
	var c_hits_before := -1
	var d_t1 := -1.0
	var d_ft1_ok := false
	var d_ft1 := 0.0
	var d_ft1_after_bounces := 0.0
	var d_free_in := -1
	var d_t2 := -1.0
	var d_ft2_ok := false
	var booms := {}                    # grenade -> [âge à l'explosion, mèche] (elle disparaît 0,5 s après)
	var b_bounce := {"prev": 0.0, "max_x": -INF}   # b contre le mur : x le plus loin, vitesse avant / après
	while a.fuse < 1.15:
		await frames(1)
		_note_booms({"c": c, "d": d}, booms)
		_watch_wall_bounce(b, b_bounce)
		min_y = minf(min_y, a.position.y)
		if a.fuse >= 0.85 and x06 == 0.0:
			x06 = a.position.x
			vx06 = a.velocity.x
			landed06 = a.on_ground and absf(a.position.y + 8.0) < 3.0
		if is_instance_valid(c) and not c.exploded:
			c_last_x = c.position.x
			c_last_vx = c.velocity.x
			c_hits_before = foe.hits
			if c_touch < 0.0 and c.touched.size() == 1:
				c_touch = c.fuse
				c_fuse_ok = absf(c.fuse_time - (c_touch + (2.0 - c_touch) * 0.5)) < 0.001
		if is_instance_valid(d) and not d.exploded:
			if d_t1 < 0.0 and d.touched.size() == 1:
				d_t1 = d.fuse
				d_ft1 = d.fuse_time
				d_ft1_ok = absf(d_ft1 - (d_t1 + (2.0 - d_t1) * 0.5)) < 0.001
				d_free_in = 8                          # elle rebondit sur lui quelques images, puis il disparaît
			elif d_free_in > 0:
				d_free_in -= 1
				if d_free_in == 0:
					d_ft1_after_bounces = d.fuse_time
					foe_top.queue_free()
			elif d_t2 < 0.0 and d.touched.size() == 2:
				d_t2 = d.fuse
				d_ft2_ok = absf(d.fuse_time - (d_t2 + (d_ft1 - d_t2) * 0.5)) < 0.001
	check(min_y < start_y - 5.0 and landed06, "lancee droit devant : elle monte un peu, puis la gravite la pose au sol (min_y %.1f, y %.1f, sol %s)" % [min_y, a.position.y, str(a.on_ground)])
	check(vx06 > 10.0 and a.position.x > x06 + 5.0 and a.velocity.x < vx06, "au sol : elle roule en ralentissant")
	check(c_touch > 0.0 and c_fuse_ok, "un ennemi touche en roulant : le temps restant avant l'explosion est divise par 2")
	check(c_last_x > 5855.0 and c_last_x < 5855.0 + 12.0 and absf(c_last_vx) < 1.0 and c_hits_before == 0, "elle s'arrete contre l'ennemi sans exploser ni le toucher")
	check(d_t1 > 0.0 and d_ft1_ok and is_equal_approx(d_ft1_after_bounces, d_ft1), "tombee sur un ennemi : meche divisee par 2, une seule fois malgre les rebonds")
	check(d_t2 > 0.0 and d_ft2_ok, "un 2e ennemi : le temps restant est encore divise par 2 (cumule)")
	check(booms.has("d") and foe_bottom.hits == 4, "elle explose sur le 2e ennemi")
	while a.fuse < 1.85:
		await frames(1)
		_note_booms({"c": c, "d": d}, booms)
		_watch_wall_bounce(b, b_bounce)
	check(not a.exploded and not b.exploded, "1,85 s apres le lancer, sans ennemi touche : pas d'explosion")
	var c_boom: Array = booms.get("c", [9.0, 0.0])
	check(c_boom[0] < 1.5 and absf(c_boom[0] - c_boom[1]) < 0.05 and foe.hits == 4, "l'ennemi touche : elle explose plus tot (%.2f s) et lui fait 4 degats" % c_boom[0])
	check(absf(a.velocity.x) < 1.0, "elle finit par s'arreter")
	var b_before: float = b_bounce.get("before", 0.0)
	var b_after: float = b_bounce.get("after", 0.0)
	check(b_bounce.max_x > 3150.0 - 8.0 - 4.0 and b_bounce.max_x < 3150.0, "elle atteint le mur (x max %.1f)" % b_bounce.max_x)
	check(b_before > 100.0 and b_after < 0.0 and absf(absf(b_after) - b_before * b.wall_bounce) < 2.0, "contre le mur : elle repart dans l'autre sens, plus lentement (%.0f -> %.0f px/s)" % [b_before, b_after])
	check(not b.exploded and b.position.x < 3150.0 - 30.0 and absf(b.velocity.x) < 1.0, "puis elle roule en arriere et s'arrete, sans exploser (x %.1f)" % b.position.x)
	# Rayon : un ennemi à 105 px (dans les 108,5 px) est touché, un autre à 112 px non.
	var near := _stub_foe(arena, a.position + Vector2(0.0, -105.0), Vector2.ZERO)
	var far := _stub_foe(arena, a.position + Vector2(0.0, -112.0), Vector2.ZERO)
	for _i in 30:
		if a.exploded:
			break
		await frames(1)
	check(a.exploded and a.fuse >= 2.0 and a.fuse < 2.05, "elle explose 2 s apres le lancer")
	check(near.hits == 4 and far.hits == 0, "rayon de 0,5 m de plus : touche a 105 px, pas a 112 px")
	arena.queue_free()
	await frames(2)

## Croissant [M] lancé sur 3 ennemis alignés dans `dir` ; renvoie [coups reçus par chacun, croissant fini].
func _wave_through_three(arena: Node, origin: Vector2, dir: Vector2, damage: int) -> Array:
	var foes: Array = []
	for i in 3:
		foes.append(_stub_foe(arena, origin + dir.normalized() * (60.0 + 50.0 * i), Vector2(20.0, 40.0)))
	await frames(2)
	var wave: Node = load("res://scenes/player/WaveArc.tscn").instantiate()
	wave.position = origin
	wave.direction = dir
	wave.damage = damage
	arena.add_child(wave)
	var gone_early := false
	for _i in 90:
		await frames(1)
		if not is_instance_valid(wave):
			break
		if wave.fading:
			gone_early = true
	var hits: Array = foes.map(func(f: Node) -> int: return f.hits)
	return [hits, gone_early]

## [M] : chaque ennemi traversé retire 30 % des dégâts restants (×0,7, arrondi) ; sous 1, le croissant s'efface.
func test_wave_arc_falloff() -> void:
	section("Croissant M : 30 % de degats en moins par ennemi traverse")
	var arena := Node2D.new()
	arena.position = Vector2(40000.0, -30000.0)
	add_child(arena)
	var r: Array = await _wave_through_three(arena, Vector2.ZERO, Vector2.RIGHT, 10)
	check(r[0] == [10, 7, 5] and not r[1], "10 de degats : 10, puis 7, puis 5 (4,9 arrondi) ; il continue (%s)" % str(r[0]))
	r = await _wave_through_three(arena, Vector2(0.0, 2000.0), Vector2(1.0, -1.0), 10)
	check(r[0] == [10, 7, 5], "en diagonale aussi : 10, 7, 5 (%s)" % str(r[0]))
	r = await _wave_through_three(arena, Vector2(0.0, 4000.0), Vector2.RIGHT, 2)
	check(r[0] == [2, 1, 0] and r[1], "2 de degats : 2, puis 1 (1,4) ; reste 0,98 < 1 : il s'efface avant le 3e (%s)" % str(r[0]))
	arena.queue_free()
	await frames(2)

## Un coup sur le joueur, sans l'invulnérabilité laissée par le coup d'avant.
## Attend la fin de l'animation de mort (1 s réelle) et la réapparition.
func _until_respawned(p: Node) -> void:
	for _i in 600:
		if not p.dying:
			return
		await frames(1)

## Animation de mort : monde à 20 % pendant 2 s réelles, « GAME OVER » en gros, puis réapparition et temps normal.
## Vitrail noir : il éclate en sang ; sinon il disparaît dans la fumée et ne laisse que ses vêtements.
func test_death_animation() -> void:
	section("Mort : ralenti a 20 % pendant 2 s, GAME OVER, sang (vitrail noir) ou fumee et vetements")
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var ids = GameState.POWER_IDS
	var infinite: bool = GameState.dev_infinite_health
	var saved_equipped: Array = GameState.equipped_powers.duplicate()
	var saved_levels: Dictionary = GameState.gem_levels.duplicate()
	GameState.dev_infinite_health = false
	p.locked_actions.clear()
	p.min_health = 0
	p.phoenix_used = true
	for paths in [p.DEATH_PATHS, p.VANISH_PATHS]:
		check(paths.size() == 8 and paths.all(func(path: String) -> bool: return load(path) is Texture2D), "8 images (%s)" % paths[0].get_base_dir().get_file())
	# Sans vitrail noir : fumée et vêtements, avec toutes les vérifications du déroulé.
	GameState.equipped_powers.clear()
	p.power_manager._refresh_active_powers()
	await _check_death_run(p, p.VANISH_PATHS, "sans vitrail noir : fumee et vetements", true)
	# Vitrail noir : éclatement en sang.
	GameState.equipped_powers.append(ids.BLACK_CORRUPTION)
	GameState.gem_levels[ids.BLACK_CORRUPTION] = maxi(1, GameState.gem_level(ids.BLACK_CORRUPTION))
	p.power_manager._refresh_active_powers()
	await _check_death_run(p, p.DEATH_PATHS, "vitrail noir : eclate en sang", false)
	# Mort en l'air : le temps se fige, le corps et l'animation restent où il était.
	for black in [false, true]:
		await _check_air_death(p, black)
	GameState.equipped_powers = saved_equipped
	GameState.gem_levels = saved_levels
	p.power_manager._refresh_active_powers()
	# Sortie de scène en pleine animation : le ralenti ne reste pas.
	var fresh: Node = main.player_scene.instantiate()
	get_tree().root.add_child(fresh)
	fresh.remove_from_group("player")
	fresh._start_death()
	check(is_equal_approx(Engine.time_scale, 0.2), "autre joueur qui meurt : ralenti")
	get_tree().root.remove_child(fresh)
	fresh.free()
	check(is_equal_approx(Engine.time_scale, 1.0), "sorti de la scene pendant l'animation : le temps revient a 1")
	await frames(2)
	p.current_health = 3
	GameState.dev_infinite_health = infinite

## Mort à 150 px au-dessus du sol : le temps se fige pour lui, le corps et l'animation restent sur place
## (ni gravité ni vitesse), et toute l'animation se joue en l'air jusqu'à la dernière image.
func _check_air_death(p: Node, black: bool) -> void:
	var ids = GameState.POWER_IDS
	GameState.equipped_powers.clear()
	if black:
		GameState.equipped_powers.append(ids.BLACK_CORRUPTION)
	p.power_manager._refresh_active_powers()
	var what := "en l'air, %s" % ("vitrail noir" if black else "sans vitrail noir")
	for _i in 60:
		if p.is_on_floor():
			break
		await frames(1)
	p.global_position.y -= 150.0
	p.velocity = Vector2(120.0, 300.0)          # il bougeait (chute, course) au moment du coup
	await frames(1)
	p.current_health = 3
	p.invulnerability_timer = 0.0
	p.take_damage(p.current_health, p.global_position.x + 30.0)
	check(p.dying and not p.is_on_floor(), "%s : il meurt en l'air" % what)
	var body_at: Vector2 = p.global_position
	var sprite_at: Vector2 = p.death_sprite.global_position
	var last_frame = load(p.death_frames[-1])
	var body_moved := 0.0
	var sprite_moved := 0.0
	var last_seen := false
	while p.dying:
		body_moved = maxf(body_moved, p.global_position.distance_to(body_at))
		var s: Sprite2D = p.death_sprite
		if s != null and is_instance_valid(s):
			sprite_moved = maxf(sprite_moved, s.global_position.distance_to(sprite_at))
			if s.texture == last_frame:
				last_seen = true
		await frames(1)
	check(body_moved < 0.5, "%s : le corps ne bouge pas pendant l'animation (%.1f px)" % [what, body_moved])
	check(sprite_moved < 0.5, "%s : l'animation reste sur place (%.1f px)" % [what, sprite_moved])
	check(last_seen, "%s : toute l'animation se joue en l'air" % what)
	check(is_equal_approx(Engine.time_scale, 1.0), "%s : le temps revient a 1" % what)
	await wait(0.3)

## Une mort complète : bonne animation, 2 s réelles à 20 %, GAME OVER, puis réapparition et temps normal.
func _check_death_run(p: Node, expected: Array, what: String, full: bool) -> void:
	p.current_health = 3
	var deaths: int = GameState.total_deaths
	p.invulnerability_timer = 0.0
	var t0 := Time.get_ticks_msec()
	p.take_damage(p.current_health, p.global_position.x + 30.0)
	check(p.dying and is_equal_approx(Engine.time_scale, 0.2), "%s : le temps passe a 20 %%" % what)
	check(p.death_frames == expected, "%s : la bonne animation" % what)
	check(not p.visual_root.visible and p.death_sprite != null and is_instance_valid(p.death_sprite), "%s : Mentchik est remplace par l'animation" % what)
	check(p.game_over_label != null and p.game_over_label.text == "GAME OVER", "%s : GAME OVER affiche" % what)
	var frames_seen := {}
	if full:
		check(GameState.total_deaths == deaths, "pas encore de reapparition")
		for _i in 24:                              # 0,4 s réelle au ralenti (les images défilent)
			if p.death_sprite != null and is_instance_valid(p.death_sprite):
				frames_seen[p.death_sprite.texture] = true
			await frames(1)
		check(p.game_over_label.modulate.a > 0.9 and p.game_over_label.is_visible_in_tree(), "GAME OVER apparu (fondu et zoom)")
		var hp_during: int = p.current_health
		p.invulnerability_timer = 0.0
		p.take_damage(1, p.global_position.x + 30.0)
		check(p.current_health == hp_during and p.dying, "pendant l'animation : aucun degat")
		var main_ref: Node = main
		check(not main_ref.can_pause(), "pendant l'animation : Echap ne met pas en pause")
	var all_by := -1.0
	while p.dying and Time.get_ticks_msec() - t0 < 4000:
		if p.death_sprite != null and is_instance_valid(p.death_sprite):
			frames_seen[p.death_sprite.texture] = true
			if all_by < 0.0 and p.death_sprite.texture == load(expected[-1]):
				all_by = (Time.get_ticks_msec() - t0) / 1000.0
		await frames(1)
	var elapsed := (Time.get_ticks_msec() - t0) / 1000.0
	check(absf(elapsed - 2.0) < 0.25, "%s : dure environ 2 s reelles (%.2f s)" % [what, elapsed])
	check(frames_seen.size() >= 7, "%s : les images defilent malgre le ralenti (%d vues)" % [what, frames_seen.size()])
	check(all_by > 0.8 and all_by < 1.7, "%s : animation rapide, finie avant la fin des 2 s (%.2f s)" % [what, all_by])
	check(is_equal_approx(Engine.time_scale, 1.0), "%s : apres, le temps revient a 1" % what)
	check(GameState.total_deaths == deaths + 1 and p.current_health > 0 and p.spawn_lock > 0.0, "%s : puis reapparition (avec les 0,2 s sans action)" % what)
	check(p.visual_root.visible and p.death_sprite == null and p.game_over_layer == null, "%s : Mentchik visible, plus de GAME OVER" % what)
	await wait(0.3)

func _hit_player(p: Node) -> void:
	p.invulnerability_timer = 0.0
	p.take_damage(1, p.global_position.x + 30.0)

func test_guard_spell() -> void:
	section("Sort de protection : S au sol, 3 coups pares, charges gardees, recharge en 15 s")
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var g: Node = p.guard
	var infinite: bool = GameState.dev_infinite_health
	GameState.dev_infinite_health = false
	p.locked_actions.clear()
	p.min_health = 0
	p.current_health = 3
	for _i in 60:
		if p.is_on_floor():
			break
		await frames(1)
	check(g.charges == 3 and not g.up, "au depart : 3 charges, pas de bulle")
	press_key(KEY_S, true)
	press_key(KEY_D, true)
	await frames(3)
	check(g.up and absf(p.velocity.x) < 0.01, "S au sol : la bulle se leve, il reste plante")
	_hit_player(p)
	check(p.current_health == 3 and g.charges == 2 and is_equal_approx(g.regen_timer, g.REGEN_TIME), "un coup pare : pas de degat, 2 charges, recharge de 15 s lancee")
	p.take_damage(1, p.global_position.x + 30.0)
	check(p.current_health == 3 and g.charges == 2, "le meme coup, dans la meme image : une seule charge")
	await frames(2)
	check(g.up and g.cooldown > 0.0, "juste apres : la bulle reste levee mais se reforme (delai de 0,4 s)")
	_hit_player(p)
	check(p.current_health == 2 and g.charges == 2, "un coup pendant le delai de 0,4 s : il passe et blesse, aucune charge depensee")
	p.current_health = 3
	p.invulnerability_timer = 0.0
	press_key(KEY_D, false)
	press_key(KEY_S, false)
	await frames(3)
	check(not g.up and g.charges == 2, "S relache : la bulle tombe, les charges sont gardees")
	await wait(0.5)
	press_key(KEY_S, true)
	await frames(3)
	for _i in 2:
		await wait(g.BLOCK_COOLDOWN + 0.05)
		_hit_player(p)
	check(p.current_health == 3 and g.charges == 0 and not g.up, "deux coups de plus : 3 coups pares en tout, le sort est epuise")
	await wait(g.BLOCK_COOLDOWN + 0.05)
	p.invulnerability_timer = 0.0
	_hit_player(p)
	check(p.current_health == 2, "sort epuise : le coup suivant touche")
	press_key(KEY_S, false)
	g.regen_timer = 0.1
	await wait(0.3)
	check(g.charges == 3, "au bout des 15 s : les 3 charges reviennent d'un coup")
	p.global_position.y -= 160.0
	p.velocity = Vector2(0.0, -200.0)
	await frames(3)
	press_key(KEY_S, true)
	await frames(2)
	check(not g.up, "en l'air : S ne leve pas la bulle")
	press_key(KEY_S, false)
	p.locked_actions["guard"] = true
	for _i in 60:
		if p.is_on_floor():
			break
		await frames(1)
	press_key(KEY_S, true)
	await frames(2)
	check(not g.up, "verrouille (tutoriel) : pas de sort")
	press_key(KEY_S, false)
	p.locked_actions.clear()
	p.current_health = 3
	GameState.dev_infinite_health = infinite

## Mort : toutes les recharges repartent de zéro (tir, tir vers le bas, épée, grenade, dash, sort de protection,
## soin, bouclier, piétinement, sandevistan), sans indicateur de recharge resté à l'écran.
func test_cooldowns_reset_on_death() -> void:
	section("Mort : toutes les recharges sont remises a zero")
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var g: Node = p.guard
	var infinite: bool = GameState.dev_infinite_health
	GameState.dev_infinite_health = false
	p.locked_actions.clear()
	p.min_health = 0
	p.current_health = 3
	p.invulnerability_timer = 0.0
	for _i in 60:
		if p.is_on_floor():
			break
		await frames(1)
	# Tir vers le bas (S + L), puis sort de protection qui pare un coup.
	p.attack_timer = 0.0
	press_key(KEY_S, true)
	press_key(KEY_L, true)
	await frames(2)
	press_key(KEY_L, false)
	await frames(2)
	check(p.attack_timer > 0.0, "le tir lance sa recharge")
	_hit_player(p)
	press_key(KEY_S, false)
	await frames(2)
	check(g.charges == 2 and g.regen_timer > 0.0, "le sort de protection a perdu une charge et recharge")
	# Les autres capacités, comme juste après usage.
	p.sword_timer = p.sword_cooldown
	p.grenade_timer = p.grenade_cooldown
	p.dash_cooldown_timer = p.dash_cooldown
	p.dash_charges = 0
	p.shadow_blink_cooldown_timer = p.shadow_blink_cooldown
	p.stomp_cooldown_timer = 2.0
	p.heal_power_timer = p.HEAL_POWER_COOLDOWN
	p.shield_timer = 5.0
	GameState.sandevistan_cooldown_total = 20.0
	GameState.sandevistan_cooldown_left = 20.0
	# Mort pour de vrai : les cœurs tombent à zéro.
	var deaths: int = GameState.total_deaths
	p.phoenix_used = true                 # pas de résurrection sur place
	p.invulnerability_timer = 0.0
	p.take_damage(p.current_health, p.global_position.x + 30.0)
	await _until_respawned(p)
	check(GameState.total_deaths == deaths + 1, "le joueur est mort et reapparait")
	check(p.attack_timer == 0.0, "mort : tir classique et tir vers le bas prets")
	check(p.sword_timer == 0.0 and p.grenade_timer == 0.0, "mort : epee et grenade pretes")
	check(p.dash_cooldown_timer == 0.0 and p.dash_charges >= 1, "mort : dash pret, charges pleines")
	check(p.shadow_blink_cooldown_timer == 0.0 and p.stomp_cooldown_timer == 0.0, "mort : blink et pietinement prets")
	check(p.heal_power_timer == 0.0 and p.shield_timer == 0.0, "mort : soin et bouclier prets")
	check(g.charges == g.MAX_CHARGES and g.regen_timer == 0.0 and not g.up, "mort : le sort de protection a ses 3 charges")
	check(GameState.sandevistan_cooldown_left == 0.0, "mort : sandevistan pret (plus de jauge de recharge)")
	await wait(p.SPAWN_LOCK_TIME + 0.05)       # les 0,2 s d'apparition sans action
	var before := _bolts().size()
	press_key(KEY_L, true)
	await frames(2)
	press_key(KEY_L, false)
	check(_bolts().size() == before + 1, "apres la reapparition : on tire tout de suite")
	p.current_health = 3
	GameState.dev_infinite_health = infinite

## Mort : tout ce que le joueur a lancé disparaît sur-le-champ. Une grenade, des tirs, une onde et un tir ennemi
## renvoyé visent un ennemi ; le joueur meurt aussitôt : plus rien ne reste et l'ennemi ne perd aucun point de vie.
func test_attacks_cleared_on_death() -> void:
	section("Mort : les attaques en cours sont supprimees")
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var infinite: bool = GameState.dev_infinite_health
	GameState.dev_infinite_health = false
	p.locked_actions.clear()
	p.min_health = 0
	p.current_health = 3
	p.phoenix_used = true
	var enemy: Node2D = load("res://scenes/enemies/ShadowEnemy.tscn").instantiate()
	get_tree().root.add_child(enemy)          # hors du niveau : il n'est pas remplacé à la mort du joueur
	enemy.global_position = p.global_position + Vector2(110.0, -10.0)
	enemy.health = 50
	enemy.set_physics_process(false)          # il reste planté là, sans attaquer
	await frames(1)
	p.facing = 1.0
	p._spawn_bolt(Vector2.RIGHT)
	p._spawn_bolt(Vector2(1.0, -1.0))
	p._cast_wave_arc(Vector2.RIGHT)
	p._throw_grenade(Vector2.RIGHT)
	var shot: Node2D = load("res://scenes/enemies/EnemyProjectile.tscn").instantiate()
	shot.global_position = p.global_position + Vector2(30.0, -8.0)
	shot.direction = Vector2.LEFT
	p.get_parent().add_child(shot)
	shot.reflect_by_player(3, true)
	var launched: int = get_tree().get_nodes_in_group("player_attack").size()
	check(launched >= 5 and get_tree().get_nodes_in_group("player_grenade").size() >= 1, "attaques lancees : tirs, onde, grenade, tir renvoye (%d)" % launched)
	p.invulnerability_timer = 0.0
	p.take_damage(p.current_health, p.global_position.x + 30.0)
	check(get_tree().get_nodes_in_group("player_attack").is_empty(), "mort : plus aucune attaque du joueur dans le monde")
	check(get_tree().get_nodes_in_group("player_grenade").is_empty() and _bolts().is_empty(), "mort : ni grenade ni tir")
	await frames(2)
	check(not is_instance_valid(shot), "mort : le tir ennemi renvoye a disparu")
	await _until_respawned(p)
	await wait(2.5)                            # au-delà de la mèche de la grenade
	check(is_instance_valid(enemy) and enemy.health == 50, "aucune attaque d'avant la mort ne blesse l'ennemi (%d/50)" % (enemy.health if is_instance_valid(enemy) else -1))
	if is_instance_valid(enemy):
		enemy.queue_free()
	p.current_health = 3
	GameState.dev_infinite_health = infinite

## Apparition (mort, nouveau niveau, Recommencer) : 0,2 s sans rien pouvoir faire. Les appuis de ces 0,2 s
## et les touches tenues d'avant ne déclenchent rien ensuite ; un déplacement tenu reprend normalement.
func test_spawn_lock() -> void:
	section("Apparition : 0,2 s sans action, rien ne part ensuite")
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var infinite: bool = GameState.dev_infinite_health
	GameState.dev_infinite_health = false
	p.locked_actions.clear()
	p.min_health = 0
	p.current_health = 3
	p.phoenix_used = true
	# Nouveau joueur (début de niveau, Recommencer) : bloqué dès son apparition.
	var fresh: Node = main.player_scene.instantiate()
	get_tree().root.add_child(fresh)
	check(is_equal_approx(fresh.spawn_lock, fresh.SPAWN_LOCK_TIME), "nouveau niveau / Recommencer : 0,2 s bloque des l'apparition")
	get_tree().root.remove_child(fresh)
	fresh.free()
	# S et D tenus depuis la vie d'avant (sort bloqué le temps du coup mortel, sinon la bulle le pare).
	p.locked_actions["guard"] = true
	press_key(KEY_D, true)
	press_key(KEY_S, true)
	await frames(2)
	p.invulnerability_timer = 0.0
	p.take_damage(p.current_health, p.global_position.x + 30.0)
	await _until_respawned(p)
	p.locked_actions.erase("guard")
	check(p.spawn_lock > 0.0, "mort : 0,2 s bloque a la reapparition")
	var bolts_before := _bolts().size()
	var grenades_before := get_tree().get_nodes_in_group("player_grenade").size()
	var y0: float = p.global_position.y
	await frames(2)
	press_key(KEY_L, true)
	press_key(KEY_K, true)
	press_key(KEY_SPACE, true)
	await frames(2)
	check(absf(p.velocity.x) < 0.01 and p.velocity.y >= 0.0, "pendant les 0,2 s : ni deplacement ni saut")
	check(_bolts().size() == bolts_before and get_tree().get_nodes_in_group("player_grenade").size() == grenades_before, "pendant les 0,2 s : ni tir ni grenade")
	await wait(0.3)                            # le blocage est fini, les touches sont toujours tenues
	check(p.spawn_lock == 0.0, "le blocage dure 0,2 s")
	check(_bolts().size() == bolts_before and get_tree().get_nodes_in_group("player_grenade").size() == grenades_before, "apres les 0,2 s : l'appui fait pendant le blocage ne tire pas")
	check(p.global_position.y >= y0 - 2.0, "apres les 0,2 s : le saut appuye pendant le blocage ne part pas")
	check(not p.guard.up, "S tenu depuis la vie d'avant : la bulle ne se leve pas")
	check(p.velocity.x > 1.0, "D tenu : le deplacement reprend normalement")
	press_key(KEY_L, false)
	press_key(KEY_K, false)
	press_key(KEY_SPACE, false)
	press_key(KEY_S, false)
	press_key(KEY_D, false)
	await frames(2)
	p.attack_timer = 0.0
	press_key(KEY_L, true)
	await frames(2)
	press_key(KEY_L, false)
	check(_bolts().size() == bolts_before + 1, "un nouvel appui sur L tire normalement")
	p.current_health = 3
	GameState.dev_infinite_health = infinite

# ------------------------------------------------------------------ données

func test_gem_data() -> void:
	section("Donnees des gemmes")
	check(GemData.ORDER.size() == 9, "9 gemmes")
	for id in GameState.ALL_POWERS:
		check(GemData.ORDER.has(id), "gemme %d presente dans GemData" % id)
	for id in GemData.ORDER:
		for level in [1, 2, 3]:
			var opts := GemData.options(id, level)
			check(opts.size() == level, "%s niveau %d : %d option(s)" % [GemData.gem_name(id), level, level])
			for o in opts:
				check(String(o.get("name", "")) != "" and String(o.get("desc", "")) != "", "%s : nom et description" % GemData.gem_name(id))
				var cost := int(o.get("cost", 0))
				check(cost >= 1 and cost <= 4, "%s / %s : cout entre 1 et 4" % [GemData.gem_name(id), o.get("name")])

# ------------------------------------------------------------------ progression

func test_progression() -> void:
	section("Progression et budget")
	GameState.reset_for_new_adventure()
	check(GameState.cost_budget() == 0, "budget 0 au depart")
	GameState.grant_gem(GemData.ORDER[0])
	check(GameState.gem_level(GemData.ORDER[0]) == 1, "gemme niveau 1 apres le premier gain")
	check(not GameState.equip_power(GemData.ORDER[0]), "impossible d'equiper avec un budget de 0")
	GameState.complete_level("niveau_1")
	check(GameState.cost_budget() == 1, "budget 1 apres un niveau")
	check(GameState.equip_power(GemData.ORDER[0]), "equipement possible avec budget 1")
	GameState.grant_gem(GemData.ORDER[0])
	check(GameState.gem_level(GemData.ORDER[0]) == 2, "niveau 2 au deuxieme gain")
	check(GameState.pending_choices.has(GemData.ORDER[0]), "choix d'option en attente au niveau 2")
	GameState.choose_gem_option(GemData.ORDER[0], 1)
	check(GameState.pending_choices.is_empty(), "plus de choix en attente apres le choix")
	check(int(GameState.gem_choices[GemData.ORDER[0]]) == 1, "option 2 enregistree")
	check(GameState.equipped_cost() <= GameState.cost_budget(), "le cout equipe ne depasse jamais le budget")
	# 3 gemmes max
	GameState.bonus_budget = 50
	for i in range(1, 5):
		GameState.grant_gem(GemData.ORDER[i])
		GameState.equip_power(GemData.ORDER[i])
	check(GameState.equipped_powers.size() <= GemData.MAX_EQUIPPED, "3 gemmes equipees au maximum")
	# le tirage ne redonne jamais une gemme niveau 3
	for id in GemData.ORDER:
		GameState.gem_levels[id] = 3
	GameState.gem_levels[GemData.ORDER[4]] = 2
	var only_candidate := true
	for _i in 60:
		only_candidate = only_candidate and GameState.roll_gem() == GemData.ORDER[4]
	check(only_candidate, "le tirage ignore les gemmes niveau 3")
	GameState.gem_levels[GemData.ORDER[4]] = 3
	check(GameState.roll_gem() == -1, "tout au niveau 3 : aucun tirage")
	GameState.grant_gem(GemData.ORDER[4])
	check(GameState.gem_level(GemData.ORDER[4]) == 3, "une gemme ne depasse pas le niveau 3")
	GameState.reset_for_new_adventure()
	check(GameState.gem_levels.is_empty() and GameState.bonus_budget == 0 and GameState.pending_choices.is_empty(), "nouvelle aventure : tout est remis a zero")

## Montée de niveau qui fait dépasser le budget : le vitrail se retire tout seul (avec un message),
## et ne se rééquipe pas tant qu'on n'a pas libéré de la place ou gagné du budget.
func test_gem_level_up_over_budget() -> void:
	section("Vitrail trop cher apres une montee de niveau")
	var P = GemData.POWER_IDS
	GameState.reset_for_new_adventure()
	GameState.completed_levels = ["niveau_1", "niveau_2", "niveau_3"]
	GameState.bonus_budget = 1                     # budget 4
	for id in [P.YELLOW_TIME, P.VIOLET_SHADOW, P.BLUE_VISION]:
		GameState.grant_gem(id)
		GameState.equip_power(id)
	check(GameState.equipped_cost() == 3 and GameState.cost_budget() == 4, "3 vitraux niveau 1 : cout 3 sur 4")
	var removed: Array[int] = []
	var on_removed := func(id: int) -> void: removed.append(id)
	GameState.gem_removed_over_budget.connect(on_removed)
	GameState.grant_gem(P.YELLOW_TIME)
	check(GameState.is_power_equipped(P.YELLOW_TIME) and removed.is_empty(), "choix du style en attente : rien n'est retire")
	GameState.choose_gem_option(P.YELLOW_TIME, 0)  # Enclume, cout 3 : 3 + 1 + 1 > 4
	check(not GameState.is_power_equipped(P.YELLOW_TIME), "Enclume (cout 3) depasse le budget : retire")
	check(GameState.is_power_equipped(P.VIOLET_SHADOW) and GameState.is_power_equipped(P.BLUE_VISION), "les autres vitraux restent equipes")
	check(removed.size() == 1 and removed[0] == P.YELLOW_TIME, "un message est envoye pour le vitrail retire")
	check(not GameState.auto_equip_power(P.YELLOW_TIME), "pas de reequipement automatique au-dela du budget")
	check(not GameState.equip_power(P.YELLOW_TIME) and GameState.equip_block_reason(P.YELLOW_TIME).begins_with("Cout trop eleve"), "refus d'equiper au-dela du budget, avec la raison")
	GameState.unequip_power(P.BLUE_VISION)
	check(GameState.equip_power(P.YELLOW_TIME), "place liberee : il se reequipe")
	GameState.unequip_power(P.YELLOW_TIME)
	GameState.equip_power(P.BLUE_VISION)
	GameState.bonus_budget += 1
	check(GameState.equip_power(P.YELLOW_TIME), "budget gagne : il se reequipe")
	# Niveau unique (une seule option) : le retrait se fait tout de suite au gain.
	removed.clear()
	GameState.bonus_budget = 0                     # budget 3, deja 3 + 2 + 1 equipes : on repart propre
	GameState.equipped_powers.assign([P.VIOLET_SHADOW, P.BLUE_VISION])
	GameState.gem_levels[P.TIME] = 0
	GameState.grant_gem(P.TIME)
	GameState.equip_power(P.TIME)
	check(GameState.equipped_cost() == 3, "Temps, Dash, Impulsion : cout 3 sur 3")
	GameState.gem_levels[P.VIOLET_SHADOW] = 1
	GameState.grant_gem(P.VIOLET_SHADOW)
	GameState.choose_gem_option(P.VIOLET_SHADOW, 1) # Double, cout 2
	check(not GameState.is_power_equipped(P.VIOLET_SHADOW) and removed.size() == 1 and removed[0] == P.VIOLET_SHADOW, "Dash Double (cout 2) ne rentre plus : retire")
	GameState.gem_removed_over_budget.disconnect(on_removed)
	# Le menu : etat lisible, message affiche.
	var eq := get_tree().get_first_node_in_group("equipment_ui")
	check(eq._state_of(P.VIOLET_SHADOW) == "too_expensive", "menu : etat TROP CHER")
	check(eq.removed_over_budget.has(P.VIOLET_SHADOW) and eq.toast.visible, "menu : message du retrait affiche")
	eq.select_index(GameState.unlocked_powers.find(P.VIOLET_SHADOW))
	check(eq.gauge.preview == 2 and eq.gauge.used == 2 and eq.gauge.budget == 3, "jauge : apercu du cout du vitrail choisi")
	eq._toggle_by_index(GameState.unlocked_powers.find(P.VIOLET_SHADOW))
	check(not GameState.is_power_equipped(P.VIOLET_SHADOW) and eq.feedback_label.text.begins_with("COUT TROP ELEVE"), "menu : refus explique")
	for id in GemData.ORDER:                       # descriptions : plus de pouvoir qui n'existe pas
		for level in [1, 2, 3]:
			for o in GemData.options(id, level):
				check(not String(o.get("desc", "")).to_lower().contains("invisible"), "%s : pas de plateformes invisibles promises" % o.get("name"))
	eq.toast.visible = false
	GameState.reset_for_new_adventure()

func test_save_round_trip() -> void:
	section("Sauvegarde")
	GameState.reset_for_new_adventure()
	GameState.complete_level("niveau_1")
	GameState.bonus_budget = 2
	GameState.grant_gem(GemData.ORDER[2])
	GameState.grant_gem(GemData.ORDER[2])
	GameState.choose_gem_option(GemData.ORDER[2], 1)
	GameState.equip_power(GemData.ORDER[2])
	GameState.grant_gem(GemData.ORDER[5])
	GameState.grant_gem(GemData.ORDER[5]) # choix laisse en attente
	var before_levels := GameState.gem_levels.duplicate()
	var before_choices := GameState.gem_choices.duplicate()
	var before_equipped := GameState.equipped_powers.duplicate()
	var before_pending := GameState.pending_choices.duplicate()
	var text := JSON.stringify(GameState.export_save_data())
	GameState.reset_for_new_adventure()
	GameState.import_save_data(JSON.parse_string(text))
	check(GameState.gem_levels == before_levels, "niveaux de gemmes relus a l'identique")
	check(GameState.gem_choices == before_choices, "choix d'options relus a l'identique")
	check(GameState.equipped_powers == before_equipped, "gemmes equipees relues a l'identique")
	check(GameState.pending_choices == before_pending, "choix en attente relus")
	check(GameState.bonus_budget == 2 and GameState.cost_budget() == 3, "budget relu")
	for key in GameState.gem_levels:
		check(typeof(key) == TYPE_INT, "cles de gemmes en entier apres relecture")
	GameState.reset_for_new_adventure()

## Vitrail noir (Corruption) : jamais équipé tout seul, 2 points de coût dès le stade 1.
func test_black_gem_manual_equip() -> void:
	section("Vitrail noir")
	var ids = GameState.POWER_IDS
	var black: int = ids.BLACK_CORRUPTION
	# Coûts : 2 au stade 1, aucune option suivante en dessous.
	check(int(GemData.options(black, 1)[0].get("cost", 0)) == 2, "vitrail noir : stade 1 a 2 points de cout")
	for level in [2, 3]:
		for o in GemData.options(black, level):
			check(int(o.get("cost", 0)) >= 2, "vitrail noir / %s : jamais moins cher que le stade 1" % o.get("name"))
	check(not GemData.can_auto_equip(black), "vitrail noir : pas d'equipement automatique")
	for id in GemData.ORDER:
		if id != black:
			check(GemData.can_auto_equip(id), "%s : equipement automatique garde" % GemData.gem_name(id))
	# Gain de fin de niveau : budget largement suffisant, mais il n'est pas équipé.
	GameState.reset_for_new_adventure()
	GameState.bonus_budget = 10
	var reward := GameState.grant_level_completion_rewards("niveau_1", black)
	check(GameState.gem_level(black) == 1, "vitrail noir gagne au stade 1")
	check(not GameState.is_power_equipped(black) and not bool(reward.get("auto_equipped", true)), "vitrail noir gagne : pas equipe, meme avec assez de points")
	check(GameState.gem_cost(black) == 2, "vitrail noir : cout lu 2")
	# Un autre vitrail, lui, s'équipe toujours tout seul.
	reward = GameState.grant_level_completion_rewards("niveau_2", ids.TIME)
	check(GameState.is_power_equipped(ids.TIME) and bool(reward.get("auto_equipped", false)), "un autre vitrail gagne s'equipe tout seul")
	# Le joueur peut l'équiper lui-même.
	check(GameState.equip_block_reason(black) == "" and GameState.equip_power(black), "vitrail noir : equipable a la main")
	check(GameState.is_power_equipped(black), "vitrail noir equipe par le joueur")
	# Butin du semi-boss et choix d'option : pas d'équipement automatique non plus.
	GameState.reset_for_new_adventure()
	GameState.bonus_budget = 10
	check(GameState.grant_level_loot_gem(black) == black, "butin : vitrail noir donne")
	check(not GameState.is_power_equipped(black), "butin : vitrail noir pas equipe")
	GameState.keep_level_loot()
	GameState.grant_gem(black)
	check(GameState.pending_choices.has(black), "vitrail noir stade 2 : choix en attente")
	GameState.choose_gem_option(black, 1)
	check(not GameState.auto_equip_power(black) and not GameState.is_power_equipped(black), "choix d'option : vitrail noir pas equipe")
	check(GameState.auto_equip_power(ids.TIME) == false, "auto-equipement refuse pour un vitrail pas encore gagne")
	# Ancienne sauvegarde : vitrail noir équipé à 1 point, budget juste. Il passe à 2 : on le retire, pas les autres.
	GameState.reset_for_new_adventure()
	var old_save := {
		"unlocked_powers": [ids.TIME, black],
		"equipped_powers": [black, ids.TIME],
		"gem_levels": {ids.TIME: 1, black: 1},
		"gem_choices": {ids.TIME: 0, black: 0},
		"completed_levels": ["niveau_1"],
		"unlocked_levels": ["niveau_1", "niveau_2"],
		"current_level_id": "niveau_2",
		"bonus_budget": 1,
	}
	GameState.import_save_data(JSON.parse_string(JSON.stringify(old_save)))
	check(GameState.cost_budget() == 2, "ancienne sauvegarde : budget 2")
	check(not GameState.is_power_equipped(black), "ancienne sauvegarde : vitrail noir trop cher, desequipe")
	check(GameState.is_power_equipped(ids.TIME), "ancienne sauvegarde : l'autre vitrail reste equipe")
	check(GameState.equipped_cost() <= GameState.cost_budget(), "ancienne sauvegarde : cout dans le budget")
	# Ancienne sauvegarde avec assez de points : il reste équipé.
	GameState.reset_for_new_adventure()
	old_save["bonus_budget"] = 2
	GameState.import_save_data(JSON.parse_string(JSON.stringify(old_save)))
	check(GameState.is_power_equipped(black) and GameState.is_power_equipped(ids.TIME), "ancienne sauvegarde : budget suffisant, vitrail noir garde")
	check(GameState.equipped_cost() == 3 and GameState.cost_budget() == 3, "ancienne sauvegarde : cout recalcule (3/3)")
	GameState.reset_for_new_adventure()

## Sandevistans simultanés : le monde suit le plus fort, chacun garde l'avantage du sien.
func test_time_rules() -> void:
	section("Sandevistans simultanes")
	SandevistanTime.slows.clear()
	SandevistanTime._apply()
	check(is_equal_approx(Engine.time_scale, 1.0), "aucun sandevistan : temps normal")
	SandevistanTime.set_slow("boss", 0.3)
	check(is_equal_approx(Engine.time_scale, 0.7), "boss seul a 30 % : monde a 70 %")
	check(is_equal_approx(SandevistanTime.user_factor("boss", 0.1), 0.97), "le boss n'est ralenti que de 3 %")
	check(is_equal_approx(SandevistanTime.user_factor("player", 0.1), 0.7), "le joueur sans sandevistan subit les 30 %")
	SandevistanTime.set_slow("player", 0.5)
	check(is_equal_approx(Engine.time_scale, 0.5), "joueur 50 % + boss 30 % : le plus fort gagne, monde a 50 %")
	check(is_equal_approx(SandevistanTime.user_factor("player", 0.1), 0.95), "le joueur est ralenti de 5 %")
	check(is_equal_approx(SandevistanTime.user_factor("boss", 0.1), 0.77), "le boss est ralenti de 23 % (20 % d'ecart + 3 %)")
	check(is_equal_approx(SandevistanTime.user_factor("autre", 0.1), 0.5), "les autres subissent les 50 %")
	SandevistanTime.clear_slow("player")
	check(is_equal_approx(Engine.time_scale, 0.7), "fin du sandevistan du joueur : retour a celui du boss")
	SandevistanTime.clear_slow("boss")
	check(is_equal_approx(Engine.time_scale, 1.0), "tout fini : temps normal")

## Chaque boss a son arène : dalles, pièges et sbires selon sa gemme principale, refaits à chaque nouveau boss.
func test_arena_per_element() -> void:
	section("Arene : une salle par element")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var floor_top: float = float(level.get_node("Ground").global_position.y) - 40.0
	var ids := GameState.POWER_IDS
	var counts := {}
	for gem in GameState.ALL_POWERS:
		for e in get_tree().get_nodes_in_group("enemy"):
			e.free()
		level.boss_gems = {gem: {"level": 1, "opt": GemData.options(gem, 1)[0]}}
		level._spawn_colossus()
		await frames(3)
		var slabs: Array = get_tree().get_nodes_in_group("platform").filter(func(n: Node) -> bool: return level.arena_nodes.has(n))
		counts[gem] = slabs.size()
		check(level.arena_gem == gem and slabs.size() == BossArena.platforms(gem).size(), "%s : %d dalles posees" % [GemData.gem_name(gem), slabs.size()])
		var lowest := 999.0
		for slab in BossArena.platforms(gem):
			lowest = minf(lowest, float(slab[1]))
		check(lowest <= 90.0, "%s : la dalle la plus basse s'atteint d'un saut (%d)" % [GemData.gem_name(gem), int(lowest)])
		var vents: Array = get_tree().get_nodes_in_group("flame_vent").filter(func(n: Node) -> bool: return level.arena_nodes.has(n))
		check(vents.size() == BossArena.vents(gem).size(), "%s : %d bouches a feu dans la salle" % [GemData.gem_name(gem), vents.size()])
	check(BossArena.vents(ids.BLACK_CORRUPTION).size() >= 2, "Corruption : le sol brule")
	check(counts[ids.YELLOW_TIME] > counts[ids.TIME] + 3, "Ecrasement : bien plus de dalles, sur plusieurs etages")
	var top := 0.0
	for slab in BossArena.platforms(ids.YELLOW_TIME):
		top = maxf(top, float(slab[1]))
	check(top > 300.0, "Ecrasement : la salle monte haut (%d)" % int(top))
	# Les sbires de l'Écrasement : deux de plus, au sol.
	for e in get_tree().get_nodes_in_group("enemy"):
		e.free()
	level.boss_gems = {ids.YELLOW_TIME: {"level": 1, "opt": GemData.options(ids.YELLOW_TIME, 1)[0]}}
	level._spawn_colossus()
	await frames(2)
	level._spawn_boss_minions(level.boss_ref)
	await frames(2)
	var minions: Array = level.boss_ref._minions()
	check(minions.size() == 4, "Ecrasement : 4 sbires par invocation (%d)" % minions.size())
	check(minions.all(func(m: Node) -> bool: return m.global_position.y > floor_top - 40.0), "ils sortent du sol")
	# Même boss retiré : la salle n'est pas refaite. Autre boss : l'ancienne disparaît.
	var kept: Array = level.arena_nodes.duplicate()
	level.boss_ref.free()
	level._spawn_colossus()
	check(level.arena_nodes == kept, "meme element : la salle reste")
	level.boss_ref.free()
	level.boss_gems = {ids.TIME: {"level": 1, "opt": GemData.options(ids.TIME, 1)[0]}}
	level._spawn_colossus()
	await frames(3)
	check(kept.all(func(n: Variant) -> bool: return not is_instance_valid(n)), "autre element : l'ancienne salle est retiree")
	for e in get_tree().get_nodes_in_group("enemy"):
		e.free()

## Plateformes basses de l'arène (un saut suffit) et sandevistan du boss du Temps.
func test_arena_platforms_and_boss_sande() -> void:
	section("Arene : plateformes et sandevistan du boss")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	level.boss_ref.queue_free()
	await frames(2)
	level.boss_gems = {GameState.POWER_IDS.TIME: {"level": 1, "opt": GemData.options(GameState.POWER_IDS.TIME, 1)[0]}}
	level._spawn_colossus()
	var boss: Node = level.boss_ref
	check(boss.skin == "temps" and boss.abilities.size() == 3, "boss du Temps niveau 1 : 3 capacites")
	GameState.dev_infinite_health = true
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != boss:
			e.queue_free()
	await _enter_arena(p)
	# Un saut simple permet de monter sur une plateforme basse.
	var floor_top: float = float(level.get_node("Ground").global_position.y) - 40.0
	p.global_position = Vector2(level.boss_hall.inner_left() + 60.0, floor_top - 21.0)
	await frames(6)
	Input.action_press("move_right")
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	var guard := 0
	while guard < 90 and not (p.is_on_floor() and guard > 12):
		await frames(1)
		guard += 1
	Input.action_release("move_right")
	check(p.global_position.y < floor_top - 70.0, "un saut simple suffit pour monter sur la plateforme basse (hauteur %d)" % int(floor_top - p.global_position.y))
	check(get_tree().get_nodes_in_group("platform").size() >= 7, "plateformes basses ajoutees dans l'arene")
	# Plongeon : joueur sur une dalle, le boss s'y pose ; joueur redescendu, le boss retombe au sol.
	await _wait_idle(boss)
	var slab: Node = boss._platform_under(p)
	check(slab != null, "le boss repere la dalle sur laquelle le joueur se tient")
	boss._start_entry({"id": "dive", "fn": "dive", "p": {}})
	await _wait_attack_end(boss, "dive")
	check(boss.perch == slab and boss.global_position.y < boss.floor_y - 60.0, "plongeon sur un joueur perche : le boss se pose sur la dalle (%d px au-dessus du sol)" % int(boss.floor_y - boss.global_position.y))
	await frames(10)
	check(boss.perch == slab and boss.is_on_floor(), "la dalle le porte")
	boss.idle_timer = 9.0
	p.global_position = Vector2(boss.global_position.x - 300.0, floor_top - 21.0)
	p.velocity = Vector2.ZERO
	await wait(1.8)
	check(boss.perch == null and absf(boss.global_position.y - boss.floor_y) < 4.0, "joueur au sol : le boss retombe jusqu'en bas")
	boss._start_entry({"id": "dive", "fn": "dive", "p": {}})
	await _wait_attack_end(boss, "dive")
	check(boss.perch == null and absf(boss.global_position.y - boss.floor_y) < 4.0, "plongeon sur un joueur au sol : il s'ecrase en bas")
	# Sandevistan du boss : monde a 80 %, le boss presque pas ralenti, il continue d'attaquer.
	await _wait_idle(boss)
	boss._start_entry(boss.abilities[0])
	await _wait_attack_end(boss, "temps_sande")
	check(is_equal_approx(Engine.time_scale, 0.8), "sandevistan du boss : monde ralenti de 20 %")
	check(boss.state == boss.State.IDLE, "le boss enchaine sans temps mort")
	check(is_equal_approx(SandevistanTime.user_factor("boss", 0.1), 0.98), "le boss n'est ralenti que de 2 %")
	# Le joueur active le sien, plus fort : le monde passe a 75 % de ralenti... selon sa gemme.
	GameState.grant_gem(GameState.POWER_IDS.TIME)
	GameState.bonus_budget = 5
	GameState.equip_power(GameState.POWER_IDS.TIME)
	GameState.sandevistan_cooldown_left = 0.0
	p._activate_sandevistan()
	check(is_equal_approx(Engine.time_scale, 0.75), "le joueur active le sien (25 %) : le plus fort gagne")
	check(is_equal_approx(SandevistanTime.user_factor("boss", 0.1), 1.0 - (0.05 + 0.02)), "le boss est ralenti de 7 % (5 % d'ecart + 2 %)")
	p._activate_sandevistan()
	check(is_equal_approx(Engine.time_scale, 0.8), "le joueur coupe le sien : retour a celui du boss")
	await wait(4.6)
	check(is_equal_approx(Engine.time_scale, 1.0), "le sandevistan du boss dure 5 s")
	# Bulles : les trois types se posent sans erreur ; un piege s'active quand on s'approche.
	for _i in 8:
		await _wait_idle(boss)
		boss._start_entry(boss.abilities[1])
		await _wait_attack_end(boss, "temps_bulle")
	var zone = load("res://scripts/enemies/SlowZone.gd").new()
	zone.mine = true
	zone.radius = 80.0
	zone.slow = 0.7
	zone.life = 3.0
	level.add_child(zone)
	zone.global_position = p.global_position + Vector2(200.0, 0.0)
	await wait(0.8)
	check(not zone.triggered, "piege : inactif tant qu'on est loin")
	p.external_slow_timer = 0.0
	zone.global_position = p.global_position + Vector2(30.0, 0.0)
	await frames(30)
	check(zone.triggered and is_equal_approx(p.external_slow, 0.7), "piege : il s'active a moins de 1,5 m et ralentit de 70 %")
	GameState.dev_infinite_health = false

## Défauts trouvés à la relecture : ils ne doivent pas revenir.
func test_review_regressions() -> void:
	section("Regressions (relecture)")
	var red: int = GameState.POWER_IDS.RED_MIGHT
	var dash: int = GameState.POWER_IDS.VIOLET_SHADOW
	var white: int = GameState.POWER_IDS.WHITE_LIGHT
	# Monter une gemme équipée ne déséquipe pas les autres avant le choix d'option.
	GameState.reset_for_new_adventure()
	GameState.bonus_budget = 3
	for id in [red, dash, white]:
		GameState.grant_gem(id)
		GameState.equip_power(id)
	check(GameState.equipped_powers.size() == 3 and GameState.equipped_cost() == 3, "3 gemmes niveau 1 pour un budget de 3")
	GameState.grant_gem(red) # niveau 2 : choix en attente (option 1 = cout 3)
	check(GameState.equipped_powers.size() == 3, "rien n'est desequipe tant que le choix n'est pas fait")
	GameState.choose_gem_option(red, 1) # Bouclier, cout 1
	check(GameState.equipped_powers.size() == 3, "option a cout 1 : les 3 gemmes restent equipees")
	GameState.grant_gem(dash)
	GameState.choose_gem_option(dash, 0) # Fantome, cout 3 : depasse
	check(not GameState.is_power_equipped(dash) and GameState.equipped_powers.size() == 2, "trop cher : c'est la gemme montee qui est retiree, pas les autres")
	check(GameState.equipped_cost() <= GameState.cost_budget(), "budget respecte")
	# Sauvegarde abîmée : un choix en attente impossible est ignoré.
	var data := GameState.export_save_data()
	data["pending_choices"] = [white, 99]
	GameState.import_save_data(JSON.parse_string(JSON.stringify(data)))
	check(GameState.pending_choices.is_empty(), "choix en attente invalides ignores au chargement")
	# Mode test du menu : la vraie partie est restaurée et jamais sauvegardée.
	var levels_before := GameState.gem_levels.duplicate()
	GameState.prepare_dev_vitraux_selection()
	check(GameState.dev_session and GameState.gem_level(white) == 3, "mode test : gemmes au niveau 3")
	GameState.clear_dev_combat_modifiers()
	check(not GameState.dev_session and GameState.gem_levels == levels_before, "sortie du mode test : vraie partie restauree")
	GameState.reset_for_new_adventure()

# ------------------------------------------------------------------ boss : règle des gemmes

func test_boss_gem_roll() -> void:
	section("Gemmes du boss")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(5)
	var level: Node = main.current_level
	for x in range(1, 9):
		for _i in 150:
			var gems: Dictionary = level._roll_boss_gems(x)
			var total := 0
			for id in gems:
				var lvl := int(gems[id]["level"])
				total += lvl
				if lvl < 1 or lvl > 3:
					check(false, "niveau %d : gemme de boss hors limites" % x)
				if not GemData.options(id, lvl).has(gems[id]["opt"]):
					check(false, "niveau %d : option de boss inconnue" % x)
			if gems.size() > mini(x + 1, 5):
				check(false, "niveau %d : trop de types de gemmes (%d)" % [x, gems.size()])
			if total != x:
				check(false, "niveau %d : %d niveaux de gemmes au lieu de %d" % [x, total, x])
		check(true, "regle respectee au niveau %d" % x)

# ------------------------------------------------------------------ joueur : toutes les options

func test_all_gem_options() -> void:
	section("Toutes les options de gemmes sur le joueur")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	GameState.bonus_budget = 99
	var tested := 0
	for id in GemData.ORDER:
		for lvl in [1, 2, 3]:
			for c in GemData.options(id, lvl).size():
				GameState.equipped_powers.clear()
				GameState.gem_levels[id] = lvl
				GameState.gem_choices[id] = c
				if not GameState.unlocked_powers.has(id):
					GameState.unlocked_powers.append(id)
				GameState.pending_choices.clear()
				check(GameState.equip_power(id), "%s niv.%d option %d equipable" % [GemData.gem_name(id), lvl, c + 1])
				p.global_position = Vector2(1000, 500)
				p.snap_camera()
				p.current_health = 3
				p.invulnerability_timer = 0.0
				GameState.sandevistan_cooldown_left = 0.0
				for action in ["jump", "power_primary", "dash", "power_secondary", "sword_throw"]:
					Input.action_press(action)
					await frames(2)
					Input.action_release(action)
				p._activate_sandevistan()
				await frames(10)
				p._activate_sandevistan()
				p.take_damage(1, p.global_position.x + 5)
				p.on_enemy_killed()
				p.on_enemy_killed()
				p._try_yellow_stomp()
				p._damage_enemies_around(p.global_position, 300.0, 1)
				p.gem_status(id)
				await frames(14)
				await _until_respawned(p)          # une option qui le tue : 1 s d'animation de mort
				check(p.current_health >= 0 and p.current_health <= 8, "points de vie coherents")
				check(is_equal_approx(Engine.time_scale, 1.0), "le temps revient a la normale")
				tested += 1
	check(tested == 54, "54 options testees (%d)" % tested)
	GameState.equipped_powers.clear()

# ------------------------------------------------------------------ combat de boss complet

func _enter_arena(p: Node) -> void:
	p.global_position.x = main.current_level.ARENA_LEFT + 530.0
	p.snap_camera()
	await frames(20)

func test_boss_fight() -> void:
	section("Combat de boss complet (niveau 1)")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var boss: Node = level.boss_ref
	check(boss != null and not boss.is_awake(), "le boss dort au debut")
	check(boss.gems.size() == 1, "boss du niveau 1 : une gemme")
	check(not boss.apply_hit(-1) and boss.health == boss.max_health, "endormi : aucun degat")
	GameState.dev_infinite_health = true
	await _enter_arena(p)
	check(level.arena_active, "l'arene se ferme")
	check(boss.is_awake(), "le boss se reveille")
	check(p.spawn_position.x < 300.0, "le point de reapparition reste au debut du niveau")
	check(absf(p.camera.get_screen_center_position().x - (level.ARENA_LEFT + 640.0)) < 12.0, "camera fixe sur l'arene (a la secousse pres)")
	var seen := {}
	for _i in 16:
		await wait(1.0)
		seen[boss.last_attack] = true
	seen.erase("")
	check(seen.size() >= 2, "le boss varie ses attaques (%s)" % str(seen.keys()))
	check(boss.global_position.x >= boss.arena_min_x - 1.0 and boss.global_position.x <= boss.arena_max_x + 1.0, "le boss reste dans l'arene")
	var max_hits: int = int(ceil(boss.max_health * 1.2)) + 1 # sa vie + les 20 % rendus par la fureur
	var hits: int = await kill_boss(boss)
	check(hits <= max_hits, "le boss meurt en %d coups au plus (%d)" % [max_hits, hits])
	await wait(1.1)
	check(not is_instance_valid(boss), "le boss disparait")
	check(not level.arena_active and level.arena_wall == null, "l'arene se rouvre")
	var pickups := level.get_children().filter(func(c: Node) -> bool: return c.has_method("interact"))
	check(pickups.size() == 1, "une gemme apparait")
	check(not level.level_completed, "la gemme ne peut pas etre ramassee tout de suite")
	await wait(1.4)
	check(get_tree().get_nodes_in_group("enemy").is_empty(), "tous les ennemis sont balayes")
	GameState.dev_infinite_health = false
	if not level.level_completed and pickups.size() == 1 and is_instance_valid(pickups[0]):
		p.global_position = pickups[0].global_position
	await frames(20)
	check(level.level_completed, "ramasser la gemme termine le niveau")
	check(GameState.gem_levels.size() == 1, "une gemme gagnee")
	check(GameState.cost_budget() == 2, "budget : 1 niveau + 1 succes")
	var won_black := GameState.gem_levels.has(GameState.POWER_IDS.BLACK_CORRUPTION)
	check(GameState.equipped_powers.size() == (0 if won_black else 1), "la gemme niveau 1 est equipee d'office (sauf le vitrail noir)")
	check(GameState.unlocked_levels.has("niveau_2"), "niveau 2 debloque")
	await wait(2.4)
	var recaps := level.get_children().filter(func(c: Node) -> bool: return c.has_signal("replay_pressed"))
	check(recaps.size() == 1, "apres l'animation de la gemme, l'ecran de recap s'affiche")
	if recaps.size() == 1:
		check(int(recaps[0].data.get("level", 0)) == 1 and String(recaps[0].data.get("next", "")) == "niveau_2", "recap : niveau 1, suivant niveau 2")
		recaps[0].opened_at_ms -= 1000
		recaps[0]._press("replay")
		recaps[0]._press("replay")
		await wait(1.2)
		check(main.current_level != level and main.last_level_id == "niveau_1", "refaire : le niveau 1 redemarre")
		check(GameState.gem_levels.is_empty() and not GameState.completed_levels.has("niveau_1"), "refaire : la partie revient a l'etat d'avant le niveau")

func test_hall_and_hurt() -> void:
	section("Salle du boss : sceau, vantaux, facade ; coup encaisse : 0,4 s sans agir, 2,5 s intouchable")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var hall: Node = level.boss_hall
	var floor_top: float = float(level.get_node("Ground").global_position.y) - 40.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != level.boss_ref:
			e.queue_free()
	p.global_position = Vector2(hall.left - 60.0, floor_top - 21.0)
	p.snap_camera()
	await frames(6)
	Input.action_press("move_right")
	await wait(0.6)
	Input.action_release("move_right")
	check(not hall.doors_open and p.global_position.x < hall.left + 4.0 and not level.arena_active, "vantaux fermes : on ne passe pas le portail")
	check(is_equal_approx(hall.front.modulate.a, 1.0), "de dehors, la facade cache la salle")
	p.global_position.x = hall.plate_x()
	p.velocity = Vector2.ZERO
	await wait(0.5)
	check(not hall.doors_open and hall.hold > 0.2, "sur le sceau : il se charge, les vantaux tiennent encore")
	await wait(1.1)
	check(hall.doors_open and hall.blocker == null, "reste sur le sceau : les vantaux s'ouvrent")
	p.global_position.x = hall.inner_left() + 20.0
	await wait(0.6)
	check(hall.inside and hall.front.modulate.a < 0.05, "portail passe : la facade s'efface, on voit la salle")
	p.global_position.x = level.ARENA_TRIGGER_X + 20.0
	await wait(0.6)
	check(level.arena_active and not hall.doors_open and is_equal_approx(hall.leaf_width, 1.0), "plus loin : les vantaux se referment derriere le joueur")
	check(level.arena_wall.position.x < p.global_position.x and level.boss_ref.arena_min_x > hall.inner_left(), "le joueur et le boss sont enfermes dans la salle")
	var blocks := 0
	for node in get_tree().get_nodes_in_group("shot_blocker"):
		if node is Node2D and node.global_position.x > hall.inner_left():
			blocks += 1
	check(blocks == 0, "aucun bloc au sol dans la salle : boss et gargouilles circulent")
	# Coup encaisse.
	p.invulnerability_timer = 0.0
	p.take_damage(1, p.global_position.x + 10.0)
	await frames(3)
	check(p.hurt_stun > 0.3 and p.current_anim_key == "hurt" and p.invulnerability_timer > 2.3, "coup encaisse : animation de degat, 2,5 s intouchable")
	var y_before: float = p.global_position.y
	await wait(0.2)
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	check(p.velocity.y > -200.0, "pendant 0,4 s : pas de saut")
	await wait(0.4)
	check(p.hurt_stun <= 0.0 and p.current_anim_key != "hurt", "apres 0,4 s : il reprend la main")
	var hp: int = p.current_health
	p.take_damage(1, p.global_position.x + 10.0)
	check(p.current_health == hp, "toujours intouchable une seconde apres le coup")
	level.boss_ref.queue_free()

func test_death_in_arena() -> void:
	section("Mort du joueur pendant le boss")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var boss: Node = level.boss_ref
	var gems_before: Dictionary = boss.gems
	var first_skin: String = boss.skin
	GameState.dev_infinite_health = true
	await _enter_arena(p)
	for _i in 5:
		boss.apply_hit(-1)
	GameState.dev_infinite_health = false
	p.invulnerability_timer = 0.0
	p.take_damage(99, p.global_position.x + 5)
	await _until_respawned(p)
	await frames(30)
	var boss2: Node = level.boss_ref
	check(p.global_position.x < 300.0, "reapparition au debut du niveau (x=%d)" % int(p.global_position.x))
	check(p.current_health == 3, "3 coeurs a la reapparition")
	check(boss2 != boss and is_instance_valid(boss2), "le boss est remplace")
	check(boss2.health == boss2.max_health, "le boss repart avec toute sa vie")
	check(boss2.gems.size() == 1 and gems_before.size() == 1, "un nouveau boss du meme niveau est tire")
	var skins := {first_skin: true, boss2.skin: true}
	for _i in 10:
		p.invulnerability_timer = 0.0
		p.take_damage(99, p.global_position.x + 5)
		await _until_respawned(p)
		await frames(4)
		skins[level.boss_ref.skin] = true
	check(skins.size() >= 3, "le boss change d'une mort a l'autre (%d apparences vues)" % skins.size())
	boss2 = level.boss_ref
	check(not boss2.is_awake() and not level.arena_active and level.arena_wall == null, "l'arene se rouvre et le boss se rendort")
	check(p.camera.limit_left < 0, "la camera n'est plus bloquee sur l'arene")
	await _enter_arena(p)
	check(boss2.is_awake() and level.arena_active, "le combat reprend en revenant dans l'arene")
	check(GameState.total_deaths == 11, "les morts sont comptees")
	# Mort du joueur pendant l'effondrement du boss : pas de deuxième boss.
	GameState.dev_infinite_health = true
	await kill_boss(boss2)
	check(level.final_boss_defeated, "boss compte comme vaincu des que sa vie tombe a 0")
	level._respawn_all_enemies()
	check(get_tree().get_nodes_in_group("boss").size() == 1, "pas de deuxieme boss pendant son effondrement")
	await wait(1.2)
	# Sandevistan interdit quand le jeu est figé (écran de victoire, menu).
	GameState.grant_gem(GameState.POWER_IDS.TIME)
	GameState.bonus_budget = 5
	GameState.equip_power(GameState.POWER_IDS.TIME)
	GameState.sandevistan_cooldown_left = 0.0
	p.set_physics_process(false)
	p._activate_sandevistan()
	check(is_equal_approx(Engine.time_scale, 1.0), "sandevistan refuse quand le jeu est fige")
	p.set_physics_process(true)
	GameState.dev_infinite_health = false

## Bug signalé : boss tué pendant sa chute de pierres, une pierre tue le joueur après la victoire,
## il réapparaît au début du niveau sans ennemis et doit tout retraverser.
func test_victory_is_safe() -> void:
	section("Victoire : plus aucune attaque du boss, plus de degats, la victoire est gardee")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var boss: Node = level.boss_ref
	GameState.dev_infinite_health = true
	await _enter_arena(p)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != boss:
			e.queue_free()
	GameState.total_kills += 7         # des ennemis tués pendant le niveau
	var kills_before: int = GameState.total_kills
	await frames(2)
	p.velocity = Vector2.ZERO
	# Éboulis : les pierres sont lancées puis retombent autour du joueur.
	boss.fury = true                   # pas de passage en fureur : il meurt au prochain coup
	boss.health = 1
	boss._start("rocks")
	await wait(1.05)
	var falling := 0
	for node in level.get_children():
		if node is Sprite2D and node.z_index == 20:
			falling += 1
	check(falling >= 3, "eboulis : des pierres sont en l'air (%d)" % falling)
	check(boss.apply_hit(-1), "le boss meurt pendant sa chute de pierres")
	GameState.dev_infinite_health = false
	p.invulnerability_timer = 0.0
	var hp: int = p.current_health
	var deaths: int = GameState.total_deaths
	await frames(2)
	var left := 0
	for node in level.get_children():
		if node.is_queued_for_deletion():
			continue
		if (node is Sprite2D and node.z_index == 20) or node.is_in_group("boss_marker") or node.is_in_group("enemy_projectile"):
			left += 1
	check(left == 0, "a sa mort, pierres, marques et ondes disparaissent (%d restent)" % left)
	# Attaques lancées après coup (pierre, onde, lave) : plus rien n'apparaît.
	boss._spawn_rock(Vector2(p.global_position.x, boss._ground_y()), 0.0, 1)
	boss._spawn_wave(1.0)
	boss._spawn_lava(p.global_position.x)
	boss._spawn_meteor(Vector2(p.global_position.x, boss._ground_y()))
	await frames(2)
	check(get_tree().get_nodes_in_group("enemy_projectile").is_empty() and get_tree().get_nodes_in_group("boss_marker").is_empty(), "boss mort : il ne lance plus rien")
	await wait(1.6)
	check(p.current_health == hp and GameState.total_deaths == deaths, "aucune pierre ne touche le joueur apres la victoire")
	p.invulnerability_timer = 0.0
	p.take_damage(5, p.global_position.x + 5.0)
	check(p.current_health == hp, "apres la victoire, plus aucun degat")
	# Mort quand même (par exemple un piège futur) : la victoire est gardée.
	var pickups := level.get_children().filter(func(c: Node) -> bool: return c.has_method("interact"))
	check(pickups.size() == 1, "la gemme est la")
	p._respawn()
	await frames(10)
	check(p.global_position.x > level.boss_hall.inner_left(), "mort apres la victoire : reapparition dans l'arene (x=%d)" % int(p.global_position.x))
	check(level.final_boss_defeated and level.boss_ref == null, "le boss reste vaincu")
	check(get_tree().get_nodes_in_group("boss").is_empty(), "pas de nouveau boss")
	check(level.boss_bar_root == null and not level.arena_active, "pas de barre de vie du boss")
	check(GameState.total_kills == kills_before and GameState.total_kills - level.level_start_kills >= 7, "les ennemis tues restent comptes")
	check(pickups.size() == 1 and is_instance_valid(pickups[0]), "la gemme est toujours la")
	if pickups.size() == 1 and is_instance_valid(pickups[0]):
		p.global_position = pickups[0].global_position
	await wait(1.6)
	check(level.level_completed, "on peut finir le niveau")

## Règles des capacités : 3 au niveau 1, 4 au niveau 2, 5 au niveau 3 ; apparence = gemme la plus forte.
func test_boss_abilities_rules() -> void:
	section("Capacites et apparences du boss")
	check(BossColossus.ABILITIES.size() == 9, "9 gemmes ont des capacites")
	for id in BossColossus.ABILITIES:
		var entries: Array = BossColossus.ABILITIES[id]
		check(entries.size() == 5, "%s : 5 capacites" % GemData.gem_name(id))
		check(not entries[0].has("passive") and not entries[1].has("passive"), "%s : capacites corps et distance actives" % GemData.gem_name(id))
		check(String(entries[2].get("fn", "")) == "minions", "%s : la 3e capacite agit sur les sbires" % GemData.gem_name(id))
		check(BossColossus.SKIN_BY_GEM.has(id), "%s : une apparence" % GemData.gem_name(id))
		var skin: String = BossColossus.SKIN_BY_GEM[id]
		for anim_name in BossColossus.Anims.ANIMS:
			if not ResourceLoader.exists("res://img/boss/%s/%s.png" % [skin, anim_name]):
				check(false, "image manquante : %s/%s" % [skin, anim_name])
		for level in [1, 2, 3]:
			var boss := BossColossus.new()
			boss.setup(1, {id: {"level": level, "opt": GemData.options(id, level)[0]}})
			check(boss.abilities.size() + boss.passives.size() == 2 + level, "%s niveau %d : %d capacites" % [GemData.gem_name(id), level, 2 + level])
			check(boss.skin == skin and boss.main_gem == id, "%s seule : c'est son apparence" % GemData.gem_name(id))
			boss.free()
	# La gemme de plus haut niveau décide de l'apparence.
	var a_id: int = GemData.ORDER[0]
	var b_id: int = GemData.ORDER[5]
	for _i in 12:
		var boss := BossColossus.new()
		boss.setup(3, {a_id: {"level": 1, "opt": {}}, b_id: {"level": 2, "opt": {}}})
		check(boss.main_gem == b_id, "la gemme de niveau 2 l'emporte sur celle de niveau 1")
		check(boss.abilities.size() + boss.passives.size() == 3 + 4, "3 + 4 capacites avec une gemme niveau 1 et une niveau 2")
		boss.free()
	var seen := {}
	for _i in 40:
		var boss := BossColossus.new()
		boss.setup(2, {a_id: {"level": 1, "opt": {}}, b_id: {"level": 1, "opt": {}}})
		seen[boss.main_gem] = true
		boss.free()
	check(seen.size() == 2, "a egalite de niveau, l'apparence est tiree au hasard")

func _wait_attack_end(boss: Node, label: String) -> void:
	var guard := 0
	while is_instance_valid(boss) and boss.state == boss.State.ATTACK and guard < 1500:
		await frames(1)
		guard += 1
	check(guard < 1500, "« %s » se termine" % label)

func _wait_idle(boss: Node) -> void:
	var guard := 0
	while is_instance_valid(boss) and boss.state != boss.State.IDLE and guard < 1500:
		await frames(1)
		guard += 1
	boss.idle_timer = 99.0

func test_crystal_spikes_plan() -> void:
	section("Piques de cristal : deux zones, 4 a 7 piques, trois hauteurs")
	var h0 := CrystalSpikes.spike_height(0)
	check(absf(CrystalSpikes.spike_height(1) / h0 - 1.8) < 0.05, "pique moyenne : x1,8 de la faible (%.2f)" % (CrystalSpikes.spike_height(1) / h0))
	check(absf(CrystalSpikes.spike_height(2) / h0 - 2.5) < 0.05, "pique haute : x2,5 de la faible (%.2f)" % (CrystalSpikes.spike_height(2) / h0))
	check(absf(h0 - 24.0 * 2.64) < 1.0, "pique faible : la taille de l'ancien cristal")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var sizes := {}
	var counts := {}
	var ok_zones := true
	var ok_count := true
	var ok_bounds := true
	var ok_gap := true
	var ok_safe := true
	for _i in 300:
		var min_x := 4000.0
		var max_x := min_x + rng.randf_range(900.0, 1200.0)
		var zones := CrystalSpikes.plan(rng, min_x, max_x)
		ok_zones = ok_zones and zones.size() == 2
		if zones.size() != 2:
			continue
		var edges := [min_x]
		for zone in zones:
			var n: int = zone["spikes"].size()
			counts[n] = true
			ok_count = ok_count and n >= 4 and n <= 7
			ok_bounds = ok_bounds and float(zone["left"]) >= min_x - 0.01 and float(zone["right"]) <= max_x + 0.01
			for s in zone["spikes"]:
				sizes[int(s["size"])] = true
				ok_bounds = ok_bounds and float(s["x"]) > float(zone["left"]) and float(s["x"]) < float(zone["right"])
			edges.append(float(zone["left"]))
			edges.append(float(zone["right"]))
		edges.append(max_x)
		var between := float(zones[1]["left"]) - float(zones[0]["right"])
		ok_gap = ok_gap and between >= CrystalSpikes.ZONE_GAP - 0.01
		var widest := 0.0
		for k in range(0, edges.size(), 2):
			widest = maxf(widest, edges[k + 1] - edges[k])
		ok_safe = ok_safe and widest >= CrystalSpikes.SAFE_GAP - 0.01
	check(ok_zones, "toujours deux zones")
	check(ok_count and counts.size() == 4, "4 a 7 piques par zone, et chaque nombre sort (%s)" % str(counts.keys()))
	check(sizes.size() == 3, "les trois hauteurs sortent")
	check(ok_bounds, "les zones et les piques restent dans l'arene")
	check(ok_gap, "les deux zones ne se chevauchent pas")
	check(ok_safe, "il reste toujours un endroit sur assez large")

## Le boss lance ses piques : alerte d'abord, piques ensuite ; touché dans une zone, pas dans l'espace libre.
func _check_crystal_spikes(level: Node, p: Node, boss: Node) -> void:
	var infinite: bool = GameState.dev_infinite_health
	GameState.dev_infinite_health = false
	var chain: bool = boss.passives.erase("chain")   # pas d'autre attaque enchaînée pendant qu'on regarde les piques
	for m in boss._minions():                          # ni sbire ni tir qui toucherait le joueur à leur place
		m.queue_free()
	for node in get_tree().get_nodes_in_group("enemy_projectile"):
		node.queue_free()
	for inside in [false, true]:
		await _wait_idle(boss)
		p.invulnerability_timer = 0.0
		boss.idle_timer = 99.0
		boss._start("crystals")
		var found: Array = []
		for _f in 120:   # elles sortent au bout de 0,6 s (il peut ensuite enchaîner une autre attaque)
			await frames(1)
			found = level.get_children().filter(func(c: Node) -> bool: return c is CrystalSpikes)
			if not found.is_empty():
				break
		check(found.size() == 1, "les piques sont lancees")
		if found.is_empty():
			break
		var spikes: Node = found[0]
		check(spikes.zones.size() == 2 and not spikes.risen, "deux zones, d'abord l'alerte au sol")
		# Le joueur se place au milieu d'une zone, ou dans l'espace libre le plus large.
		var x: float
		if inside:
			var zone: Dictionary = spikes.zones[0]
			x = float(zone["spikes"][0]["x"])
		else:
			var edges := [boss.arena_min_x - 20.0, float(spikes.zones[0]["left"]), float(spikes.zones[0]["right"]),
				float(spikes.zones[1]["left"]), float(spikes.zones[1]["right"]), boss.arena_max_x + 20.0]
			var best := 0
			for k in range(0, 6, 2):
				if edges[k + 1] - edges[k] > edges[best + 1] - edges[best]:
					best = k
			x = (edges[best] + edges[best + 1]) * 0.5
		var hits_before: int = p.damage_taken_count
		var saw_spike := false
		for _f in 150:
			if not is_instance_valid(spikes):
				break
			if inside and p.damage_taken_count > hits_before:
				break
			p.global_position = Vector2(x, spikes.global_position.y - 21.0)
			p.velocity = Vector2.ZERO
			saw_spike = saw_spike or spikes.spikes.size() > 0
			await frames(1)
		if inside:
			check(p.damage_taken_count > hits_before, "dans une zone, les piques touchent")
		else:
			check(saw_spike and p.damage_taken_count == hits_before, "dans l'espace libre, elles ne touchent pas")
		await wait(1.5)
		check(not is_instance_valid(spikes), "les piques eclatent et disparaissent")
		boss.idle_timer = 99.0
	GameState.dev_infinite_health = infinite
	if chain:
		boss.passives["chain"] = true

func test_boss_with_all_gems() -> void:
	section("Boss avec les 9 gemmes au niveau 3 : toutes les capacites")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await frames(8)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var boss: Node = level.boss_ref
	var all := {}
	for id in GemData.ORDER:
		var opts := GemData.options(id, 3)
		all[id] = {"level": 3, "opt": opts[randi() % opts.size()]}
	boss.gems = all
	boss._build_abilities()
	check(boss.abilities.size() + boss.passives.size() == 45, "45 capacites debloquees (%d actives, %d passives)" % [boss.abilities.size(), boss.passives.size()])
	GameState.dev_infinite_health = true
	await _enter_arena(p)
	boss.max_health = 400
	boss.health = 400
	# Attaques de base.
	for attack_name in ["claw", "dive", "rocks", "quake", "cry"]:
		await _wait_idle(boss)
		boss._start(attack_name)
		await _wait_attack_end(boss, attack_name)
	# Chaque capacité, d'abord sans sbire (les ordres sont gaspillés), puis avec.
	for with_minions in [false, true]:
		for entry in boss.abilities:
			await _wait_idle(boss)
			for m in boss._minions():
				m.free()
			if with_minions:
				level._spawn_boss_minions(boss)
				await frames(3)
				if String(entry["fn"]) != "minions":
					continue # déjà testée sans sbire
			check(boss._minions().size() == ((2 + BossArena.extra_minions(boss.main_gem)) if with_minions else 0), "sbires en place pour le test")
			p.global_position.x = level.ARENA_LEFT + 560.0
			boss.global_position.x = level.ARENA_LEFT + 930.0
			boss._start_entry(entry)
			await _wait_attack_end(boss, String(entry["id"]))
			check(boss.health > 0, "le boss ne se blesse pas avec « %s »" % String(entry["id"]))
	await _wait_idle(boss)
	check(p.external_slow > 0.0, "la gemme du Temps du boss ralentit le joueur")
	# Garde : le coup est bloqué. Contre : un coup déclenche une charge.
	boss._start("guard", {"duration": 1.5})
	await frames(10)
	var hp: int = boss.health
	boss.apply_hit(-1)
	check(boss.health == hp, "en garde : le coup est bloque")
	await _wait_idle(boss)
	boss._start("guard", {"duration": 1.5, "counter": true})
	await frames(10)
	boss.apply_hit(-1)
	check(boss.attack == "charge" and boss.health == hp, "contre : touche, il charge aussitot sans degat")
	await _wait_idle(boss)
	# Soin : trois coups l'interrompent.
	boss._start("mend")
	await frames(20)
	for _i in 3:
		boss.apply_hit(-1)
	await frames(3)
	check(not (boss.state == boss.State.ATTACK and boss.attack == "mend"), "trois coups interrompent son soin")
	await _wait_idle(boss)
	# Cristaux : deux zones de piques au hasard ; on est touché dedans, pas à côté.
	await _check_crystal_spikes(level, p, boss)
	# Fureur : sous 25 % de vie, il récupère de la vie (30 % avec Régénération niveau 2), une seule fois.
	await _wait_idle(boss)
	check(not boss.fury, "pas de fureur au-dessus de 25 % de vie")
	boss.health = int(boss.max_health * 0.25) + 1
	boss.apply_hit(-1)
	check(boss.state == boss.State.ATTACK and boss.attack == "fury", "fureur declenchee sous 25 % de vie")
	var low: int = boss.health
	boss.apply_hit(-1)
	check(boss.health == low, "intouchable pendant qu'il entre en fureur")
	await wait(1.6)
	check(boss.fury, "le boss est furieux")
	check(boss.health == low + int(ceil(boss.max_health * 0.3)), "fureur : +30 %% de vie avec Regeneration niveau 2 (%d -> %d)" % [low, boss.health])
	for attack_name in ["quake", "dive", "claw"]:
		await _wait_idle(boss)
		boss._start(attack_name)
		await _wait_attack_end(boss, attack_name)
	check(get_tree().get_nodes_in_group("boss_marker").size() > 0, "la fureur laisse des flaques de lave")
	# Renaissance (Régénération niveau 3) : il se relève une fois, puis meurt pour de bon.
	await _wait_idle(boss)
	boss.health = 1
	check(not boss.apply_hit(-1) and boss.attack == "revive", "il renait au lieu de mourir")
	await wait(1.6)
	check(boss.health == int(ceil(boss.max_health * 0.15)), "il renait avec 15 % de sa vie")
	await kill_boss(boss)
	check(boss.state == boss.State.DEAD, "la deuxieme mort est definitive")
	GameState.dev_infinite_health = false

func test_level_recap() -> void:
	section("Fin de niveau : sauvegarde d'avant-niveau et ecran de recap")
	GameState.reset_for_new_adventure()
	GameState.begin_level_snapshot()
	var score_before: int = GameState.total_score
	GameState.register_enemy_kill()
	GameState.register_enemy_kill()
	check(GameState.total_kills == 2, "les ennemis tues sont comptes")
	GameState.grant_level_completion_rewards("niveau_1", GemData.ORDER[0], true)
	check(GameState.completed_levels.has("niveau_1") and GameState.bonus_budget == 1, "niveau termine avec succes")
	check(GameState.restore_level_snapshot(), "refaire : la sauvegarde d'avant-niveau est restauree")
	check(not GameState.completed_levels.has("niveau_1"), "refaire : le niveau n'est plus termine")
	check(GameState.gem_levels.is_empty() and GameState.bonus_budget == 0, "refaire : gemme et bonus rendus")
	check(GameState.total_score == score_before and GameState.total_kills == 0, "refaire : score et compteur d'ennemis reviennent")
	var ui = load("res://scripts/ui/LevelRecapUI.gd").new()
	ui.setup({"level": 2, "gem_id": GemData.ORDER[0], "gem_level": 1, "kills": 7, "total_kills": 20, "score_gain": 350,
		"total_score": 900, "time": 95.0, "deaths": 1, "no_death": false, "untouched": true, "fast": true, "stars": 3, "bonus": true, "budget": 3, "next": "niveau_3"})
	add_child(ui)
	await frames(3)
	check(ui.buttons.size() == 3, "trois boutons : refaire, suivant, menu")
	check(ui._equipment_key() == "I", "la touche du menu des Vitraux est lue dans les reglages (I)")
	var LC = load("res://scripts/levels/LevelController.gd")
	check(LC.stars_for(0, 10) == 1 and LC.stars_for(600, 10) == 2 and LC.stars_for(1019, 10) == 2 and LC.stars_for(1020, 10) == 3, "etoiles : 1 niveau fini, 2 a la moitie du score de reference, 3 a 85 %")
	var bridge = LC.new()
	bridge.level_index = 4
	check(bridge.bridge_style() == 0 and bridge._stone("slab") == LC.PLATFORM_TEXTURE, "niveaux 1 a 4 : le pont de calcaire")
	bridge.level_index = 5
	check(bridge.bridge_style() == 1 and bridge._stone("slab") != LC.PLATFORM_TEXTURE and bridge._stone_tint() == Color(1, 1, 1, 1), "niveaux 5 a 8 : le pont d'ardoise, dalles assorties, sans la teinte rouge")
	check(bridge._ground_texture().get_size() == LC.GROUND_TEXTURE.get_size(), "le pont d'ardoise a le meme gabarit que le premier")
	bridge.free()
	var got := {"replay": 0, "next": 0}
	ui.replay_pressed.connect(func() -> void: got["replay"] += 1)
	ui.next_pressed.connect(func() -> void: got["next"] += 1)
	ui._press("replay")
	check(got["replay"] == 0, "aucun bouton ne repond pendant la premiere demi-seconde")
	await wait(0.7)
	ui.opened_at_ms -= 1000                      # le delai est en temps reel : on ne depend pas de la vitesse de la machine
	ui._press("replay")
	check(got["replay"] == 0 and ui.replay_armed, "refaire demande une confirmation")
	ui._press("replay")
	check(got["replay"] == 1, "refaire : la deuxieme pression confirme")
	ui._press("next")
	check(got["next"] == 0, "un seul choix est pris en compte")
	await wait(1.8)
	check(is_equal_approx(ui.star_display.shown, 3.0), "les trois etoiles s'affichent")
	ui.queue_free()
	var last = load("res://scripts/ui/LevelRecapUI.gd").new()
	last.setup({"level": 8, "gem_id": -1, "next": ""})
	add_child(last)
	await frames(2)
	check(last.buttons.size() == 2, "dernier niveau : pas de bouton suivant")
	last.queue_free()
	GameState.reset_for_new_adventure()

func test_gem_tutorial() -> void:
	section("Tutoriel des Vitraux : vitraux pretes, equiper, monter de niveau, la vraie partie revient")
	var ids = GemData.POWER_IDS
	GameState.reset_for_new_adventure()
	GameState.grant_level_completion_rewards("niveau_1", GemData.ORDER[0], false)
	var gems_before: Array = GameState.unlocked_powers.duplicate()
	var kills_before: int = GameState.total_kills
	main._start_gem_tutorial()
	await wait(1.6)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	check(level.is_in_group("gem_tutorial") and GameState.unlocked_powers.is_empty() and GameState.cost_budget() == level.BUDGET, "on repart sans vitrail, avec un budget fixe")
	check(get_tree().get_first_node_in_group("tutorial") == null, "le menu des Vitraux n'est pas bloque ici")
	var was_explaining: bool = level.explaining
	level.explaining = true
	level.explain_skip = false
	var open_menu := InputEventAction.new()
	open_menu.action = "open_equipment"
	open_menu.pressed = true
	level._input(open_menu)
	check(level.explain_skip, "pendant une explication, [I] ouvre le menu et arrete le ralenti")
	level.explaining = was_explaining
	level.explain_skip = false
	p.global_position.x = level.SHARDS[0]
	p.snap_camera()
	await wait(0.7)
	check(level.phase == 1 and GameState.is_power_unlocked(ids.YELLOW_TIME) and not GameState.is_power_equipped(ids.YELLOW_TIME), "premier vitrail ramasse : Ecrasement, pas encore equipe")
	check(level.banner.visible, "la consigne dit d'ouvrir le menu")
	p.global_position.x = level.SHARDS[0] + 400.0
	await frames(3)
	check(p.global_position.x <= level.gate_x + 1.0, "on n'avance pas tant qu'il n'est pas equipe")
	GameState.equip_power(ids.YELLOW_TIME)
	await frames(4)
	check(level.phase == 2 and level.wave.size() == 2 and String(level.wave[0].get_meta("skin")) == "imp", "equipe : deux petites gargouilles arrivent")
	check(not level.explaining, "elles sont loin : pas encore d'arret")
	# Le temps s'arrete quand la plus proche est a portee de saut : saute (ESPACE pendant l'arret), retombe dessus.
	var gem_x: float = p.global_position.x
	p.facing = 1.0
	check(await _walk_until_explained(level, p, gem_x), "elles approchent : le temps s'arrete")
	check(level._nearest_gap() <= level.STOMP_REACH and level.overlay.label.text.find("Saute") >= 0, "ecrasement : arret seulement a portee de saut (%d px)" % int(level._nearest_gap()))
	var target: Node = level.wave[0]
	var stomped := false
	press_key(KEY_D, true)
	await _tap(KEY_SPACE)
	for _i in 150:
		if is_instance_valid(target) and absf(target.global_position.x - p.global_position.x) < 10.0:
			press_key(KEY_D, false)                              # au-dessus d'elle : on lache la direction
		if not is_instance_valid(target) or target.has_meta("stomped") or target.health < 3:
			stomped = true
			break
		await frames(1)
	press_key(KEY_D, false)
	check(stomped, "ESPACE pendant l'arret : on retombe sur la gargouille, l'Ecrasement la touche")
	if is_instance_valid(target):
		target.apply_hit(-1, true)
	for _i in 30:                                            # la suite verifie le cas « pas ecrasees » : on l'oublie
		await frames(1)
		if not is_instance_valid(target):
			break
	level.stomp_kills = 0
	p.global_position.x = gem_x
	await frames(2)
	# Battues sans les ecraser : la pancarte se retourne, deux autres reviennent 5 m a gauche d'elle, le mur tient.
	p.global_position.x = level.SIGNS[1] - 60.0
	_kill_wave(level)
	await wait(1.0)
	var retry_x: float = level.SIGNS[1] - level.RETRY_BEFORE_SIGN
	check(is_equal_approx(level.RETRY_BEFORE_SIGN, 300.0), "5 m = 300 px (60 px par metre)")
	check(level.phase == 2 and level.wave.size() == 2 and absf(level.wave[0].global_position.x - retry_x) < 60.0 and level.wave[1].global_position.x < level.wave[0].global_position.x, "pas ecrasees : deux gargouilles reviennent 5 m a gauche de la pancarte, pas pres du joueur")
	check(level.wave[0].global_position.y > level.FLOOR_TOP - 40.0 and level.wave[1].global_position.x > 0.0, "elles reviennent au sol, dans le niveau")
	check(is_equal_approx(level.sign_arrows[1].rotation, PI) and level.gate_x == level.SIGNS[1], "la pancarte montre l'arriere, le mur tient apres elle")
	for imp in level.wave:
		imp.set_meta("stomped", true)
		imp.apply_hit(-1, true)
	await wait(1.0)
	check(absf(level.sign_arrows[1].rotation) < 0.01, "ecrasees : la pancarte montre de nouveau la suite")
	check(level.phase == 3 and level.gate_x > level.SHARDS[1], "battues : la route est libre jusqu'au vitrail suivant")
	p.global_position.x = level.SHARDS[1]
	p.snap_camera()
	await wait(0.7)
	GameState.equip_power(ids.VIOLET_SHADOW)
	await frames(4)
	check(level.phase == 5 and level.wave.size() == 3 and p.power_manager.can_dash_ability(), "deuxieme vitrail : Dash, trois gargouilles")
	check(not level.explaining, "elles sont loin : pas encore d'arret")
	check(await _walk_until_explained(level, p, level.SHARDS[1]), "elles approchent : le temps s'arrete pour le dash")
	check(level._nearest_gap() <= level.DASH_REACH, "dash : arret seulement quand elles sont tout pres (%d px)" % int(level._nearest_gap()))
	await _real_sleep(0.4)
	for imp in level.wave:
		imp.apply_hit(-1, true)
	await frames(5)
	check(level.phase == 5, "il faut aussi avoir essaye le dash")
	level.dash_done = true
	await frames(5)
	check(level.phase == 6, "dash essaye : on continue")
	p.global_position.x = level.SHARDS[2]
	p.snap_camera()
	await wait(0.7)
	GameState.equip_power(ids.BLUE_VISION)
	await frames(6)
	check(level.phase == 8 and GameState.equipped_powers.size() == 3, "troisieme vitrail : Impulsion, trois vitraux equipes")
	p.global_position = Vector2(level.SHARDS[3], level.FLOOR_TOP - 21.0)
	p.snap_camera()
	await wait(0.8)
	var choices := level.get_children().filter(func(c: Node) -> bool: return c.has_method("_choose"))
	check(level.phase == 9 and choices.size() == 1 and GameState.gem_level(ids.YELLOW_TIME) == 2, "le meme vitrail une seconde fois : niveau 2, choix du style")
	if choices.size() == 1:
		choices[0].opened_at_ms -= 1000
		choices[0]._choose(0)
	await wait(0.9)
	check(not get_tree().paused and String(GameState.gem_option(ids.YELLOW_TIME).get("name", "")) == "Enclume" and GameState.equipped_powers.size() == 3, "style choisi (cout 3) : les trois tiennent dans le budget")
	check(level.wave.size() == 5, "la derniere bande arrive")
	check(await _walk_until_explained(level, p, p.global_position.x), "derniere bande : le temps s'arrete quand elle approche")
	check(level._nearest_gap() <= level.FIGHT_REACH, "derniere bande : arret a portee de saut (%d px)" % int(level._nearest_gap()))
	var done := [false]
	level.finished.connect(func() -> void: done[0] = true)
	for imp in level.wave:
		imp.apply_hit(-1, true)
	await wait(1.6)
	check(done[0], "derniere bande battue : le tutoriel est fini")
	await wait(2.6)
	check(main.current_level != null and main.current_level.has_signal("request_next_level"), "puis le niveau 2 commence")
	check(not GameState.dev_session and GameState.unlocked_powers == gems_before and GameState.gem_level(ids.YELLOW_TIME) == 0, "la vraie partie revient telle quelle : rien du tutoriel n'est garde")
	check(GameState.total_kills == kills_before, "les gargouilles du tutoriel ne comptent pas")
	main._return_to_hub()
	GameState.reset_for_new_adventure()

func test_tutorial_without_gems() -> void:
	section("Tutoriel : aucun vitrail de la partie en cours n'y est actif")
	var orange: int = GameState.POWER_IDS.ORANGE_MOBILITY
	GameState.reset_for_new_adventure()
	GameState.grant_level_completion_rewards("niveau_1", orange, false)
	check(GameState.is_power_equipped(orange), "la partie en cours a un vitrail equipe")
	main._start_tutorial()
	await wait(1.6)
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	check(GameState.equipped_powers.is_empty() and p.power_manager.shot_pattern() == "", "dans le tutoriel : pas de vitrail, pas de tir croise")
	main._return_to_hub()
	await frames(3)
	check(GameState.is_power_equipped(orange) and not GameState.dev_session, "de retour au menu : la partie retrouve son vitrail")
	GameState.reset_for_new_adventure()

## Échap met le jeu en pause (rien n'est perdu) ; Play / Échap reprend, Reset recommence, Menu ramène au menu.
## Sans fenêtre, Input.parse_input_event ne livre rien aux nœuds : on pousse la touche dans la fenêtre du jeu
## (même chemin qu'une vraie touche : _input, boutons qui ont le focus, _unhandled_input).
func tap_key(key: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = key
		ev.physical_keycode = key
		ev.pressed = pressed
		get_viewport().push_input(ev)
		await frames(2)

func test_pause_menu() -> void:
	section("Echap : pause (Play, Menu, Reset) au lieu de quitter le niveau")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await wait(0.6)
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var menu: CanvasLayer = main.pause_menu
	var foe: Node2D = null
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node2D and e.get_parent() == level:
			foe = e
			break
	await tap_key(KEY_ESCAPE)
	check(get_tree().paused and menu.visible, "Echap en jeu : le jeu est en pause et le menu pause s'affiche")
	check(main.current_level == level and not main.menu_ui_layer.visible, "Echap ne quitte plus le niveau")
	var chrono: float = level.time_accum
	var p_pos: Vector2 = p.global_position
	var foe_pos: Vector2 = foe.global_position if foe != null else Vector2.ZERO
	p.attack_timer = 0.5
	await wait(0.5)
	check(level.time_accum == chrono, "en pause : le chrono du bandeau est arrete")
	check(p.global_position == p_pos and is_equal_approx(p.attack_timer, 0.5), "en pause : le joueur et ses recharges sont figes")
	check(foe == null or foe.global_position == foe_pos, "en pause : les ennemis sont figes")
	# Clavier : flèches pour choisir, Entrée pour valider.
	check(get_viewport().gui_get_focus_owner() == menu.buttons["play"], "Play est choisi a l'ouverture")
	await tap_key(KEY_RIGHT)
	check(get_viewport().gui_get_focus_owner() == menu.buttons["menu"], "fleche droite : Menu est choisi")
	await tap_key(KEY_LEFT)
	check(get_viewport().gui_get_focus_owner() == menu.buttons["play"], "fleche gauche : retour sur Play")
	await tap_key(KEY_ENTER)
	check(not get_tree().paused and not menu.visible and main.current_level == level, "Entree sur Play : la partie reprend la ou elle etait")
	await frames(10)
	check(level.time_accum > chrono, "apres la pause : le chrono repart")
	# Échap à nouveau reprend aussi.
	await tap_key(KEY_ESCAPE)
	check(get_tree().paused, "Echap : de nouveau en pause")
	await tap_key(KEY_ESCAPE)
	check(not get_tree().paused and not menu.visible and main.current_level == level, "Echap dans le menu pause : la partie reprend")
	# Play à la souris (ou au doigt : le toucher arrive comme un clic).
	await tap_key(KEY_ESCAPE)
	menu.buttons["play"].pressed.emit()
	await frames(2)
	check(not get_tree().paused and not menu.visible, "bouton Play : la partie reprend")
	# Reset : le niveau recommence.
	await tap_key(KEY_ESCAPE)
	menu.buttons["reset"].pressed.emit()
	await wait(1.2)
	check(not get_tree().paused and not menu.visible, "Reset : la pause est levee")
	check(main.current_level != level and main.current_level != null and is_instance_valid(main.current_level) and main.current_level.time_accum < 1.0, "Reset : le niveau recommence depuis le debut")
	check(not main.menu_ui_layer.visible, "Reset : on reste en jeu")
	# Menu : retour au menu principal.
	await tap_key(KEY_ESCAPE)
	menu.buttons["menu"].pressed.emit()
	await frames(4)
	check(not get_tree().paused and not menu.visible, "Menu : la pause est levee")
	check(main.menu_ui_layer.visible and main.current_level == null, "Menu : retour au menu principal")
	check(Engine.time_scale == 1.0, "Menu : le temps du jeu est normal")
	await tap_key(KEY_ESCAPE)
	check(not get_tree().paused and not menu.visible, "au menu principal, Echap ne met pas en pause")
	# Tutoriel : pas de pause par-dessus un texte (Échap ferme le texte), Reset le relance.
	main._start_tutorial()
	await wait(1.6)
	var tuto: Node = main.current_level
	var was: bool = tuto.explaining
	tuto.explaining = true
	check(not main.can_pause(), "tutoriel : pas de pause pendant un texte")
	tuto.explaining = was
	if not was:
		await tap_key(KEY_ESCAPE)
		check(get_tree().paused and menu.visible, "tutoriel : Echap met en pause")
		menu.buttons["reset"].pressed.emit()
		await wait(1.6)
		check(not get_tree().paused and main.current_level != tuto and main.current_level != null and main.current_level.is_in_group("tutorial"), "tutoriel : Reset relance le tutoriel")
	main._return_to_hub()
	await frames(3)
	check(not GameState.dev_session, "apres le tutoriel : la vraie partie revient")
	# Écran de fin : Échap y garde son rôle (menu), pas de pause par-dessus.
	main._start_level("niveau_1")
	await wait(0.4)
	main.current_level.level_completed = true
	check(not main.can_pause(), "ecran de fin : pas de pause")
	main._return_to_hub()
	await frames(3)


func test_fade_covers_screen() -> void:
	section("Fondu noir : couvre tout l'ecran, au-dessus du HUD")
	GameState.reset_for_new_adventure()
	main._start_level("niveau_1")
	await wait(0.6)
	var fade: ColorRect = main.fade_rect
	var layer := fade.get_parent() as CanvasLayer
	check(layer != null, "le voile est dans un calque d'ecran (il ne suit pas la camera)")
	var hud := main.current_level.get_node_or_null("UILayer") as CanvasLayer
	check(layer != null and hud != null and layer.layer > hud.layer, "le voile passe au-dessus du HUD du niveau")
	check(layer != null and layer.layer > main.pause_menu.layer, "le voile passe au-dessus du menu pause")
	# La caméra a bougé : le voile reste calé sur l'écran.
	var p: Node2D = get_tree().get_nodes_in_group("player")[0]
	p.global_position.x += 600.0
	await frames(6)
	main._pause_reset()                   # Echap puis Reset : le chemin signale
	await wait(0.2)
	var view := get_viewport().get_visible_rect()
	var r := fade.get_global_rect()
	check(fade.visible and r.position.is_equal_approx(Vector2.ZERO) and r.size.is_equal_approx(view.size), "pendant le fondu : le voile couvre toute la fenetre (%s pour %s)" % [r, view.size])
	var t: Label = main.transition_title_label
	check(is_equal_approx(t.get_global_rect().get_center().x, view.size.x * 0.5), "le texte du fondu est centre")
	# Une autre taille de fenêtre : le voile suit.
	var old_size := get_window().size
	get_window().size = Vector2i(2000, 1200)
	await frames(3)
	view = get_viewport().get_visible_rect()
	r = fade.get_global_rect()
	check(r.position.is_equal_approx(Vector2.ZERO) and r.size.is_equal_approx(view.size), "fenetre agrandie : le voile suit (%s pour %s)" % [r, view.size])
	get_window().size = old_size
	await wait(1.0)
	check(not fade.visible, "apres le fondu : le voile disparait")
	main._pause_to_menu()
	await frames(4)

## Mise à jour de l'app Windows : comparaison des versions, réponse de GitHub, silence hors ligne, fenêtre.
func test_updater() -> void:
	section("Mise a jour : versions, silence hors ligne, fenetre")
	var Updater = load("res://scripts/core/Updater.gd")
	check(Updater.parse_version("v102") == 102, "version : v102 -> 102")
	check(Updater.parse_version(" V 60 ") == 60, "version : V 60 -> 60")
	check(Updater.parse_version("103") == 103, "version : 103 -> 103")
	check(Updater.parse_version("latest") == 0 and Updater.parse_version("") == 0 and Updater.parse_version("v1.2") == 0, "version : texte bizarre -> 0")
	check(not Updater.should_offer(102, 102), "meme version : rien")
	check(Updater.should_offer(60, 102), "60 -> 102 : propose")
	check(not Updater.should_offer(102, 60), "jamais vers une version plus vieille")
	check(not Updater.should_offer(0, 102) and not Updater.should_offer(102, 0), "version inconnue : rien")
	var good := '{"tag_name":"v103","assets":[{"name":"notes.txt","browser_download_url":"https://x/notes.txt"},{"name":"Mentchik-The-Story-II.exe","browser_download_url":"https://github.com/a/b.exe"}]}'
	var info: Dictionary = Updater.parse_release(good)
	check(info.get("version", 0) == 103 and info.get("url", "") == "https://github.com/a/b.exe", "release : version et lien de l'exe lus")
	check(Updater.parse_release('{"tag_name":"v103","assets":[]}').is_empty(), "release sans exe : ignoree")
	check(Updater.parse_release("<html>erreur</html>").is_empty(), "reponse illisible : ignoree")
	check(Updater.parse_release('{"message":"Not Found"}').is_empty(), "pas de release : ignoree")
	check(not Updater.is_supported(), "desactive pendant les tests (et sur le web, dans l'editeur)")
	check(main.updater == null, "le jeu en test ne demande rien a internet")
	# Hors ligne, délai dépassé, erreur du serveur, même version : aucun signal, aucune fenêtre.
	var found := [0]
	for case in [[HTTPRequest.RESULT_CANT_CONNECT, 0, ""], [HTTPRequest.RESULT_TIMEOUT, 0, ""], [HTTPRequest.RESULT_CANT_RESOLVE, 0, ""],
			[HTTPRequest.RESULT_SUCCESS, 404, '{"message":"Not Found"}'], [HTTPRequest.RESULT_SUCCESS, 200, '{"tag_name":"v%d","assets":[{"name":"a.exe","browser_download_url":"https://x/a.exe"}]}' % 102]]:
		var u = Updater.new()
		u.local_version = 102
		add_child(u)
		u.update_found.connect(func(_l: int, _r: int) -> void: found[0] += 1)
		u.state = Updater.State.CHECKING
		u._on_check_completed(case[0], case[1], PackedStringArray(), str(case[2]).to_utf8_buffer())
		check(u.state == Updater.State.SILENT, "silence : resultat %d code %d" % [case[0], case[1]])
		u.queue_free()
	check(found[0] == 0, "silence : aucune proposition")
	var u2 = Updater.new()
	u2.local_version = 60
	add_child(u2)
	var seen := []
	u2.update_found.connect(func(l: int, r: int) -> void: seen.append([l, r]))
	u2.state = Updater.State.CHECKING
	u2._on_check_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), good.to_utf8_buffer())
	check(seen.size() == 1 and seen[0] == [60, 103], "nouvelle version : proposee (60 -> 103)")
	check(u2.download_url == "https://github.com/a/b.exe", "nouvelle version : lien gardé pour l'installation")
	check(not Updater.is_valid_exe("user://fichier_absent.exe"), "fichier absent : pas installe")
	# La fenêtre : titre, « V 60 ──► V 103 », Installation / Plus tard ; Plus tard la ferme.
	main._return_to_hub()
	await frames(4)
	main.updater = u2
	main._show_update_prompt(60, 103)
	await frames(2)
	var texts := []
	for l in main.update_prompt.find_children("*", "Label", true, false):
		texts.append((l as Label).text)
	var buttons := {}
	for b in main.update_prompt.find_children("*", "Button", true, false):
		buttons[(b as Button).text] = b
	check("Mentchik The Story II" in texts and "V 60" in texts and "V 103" in texts, "fenetre : titre et versions")
	check(buttons.has("Installation") and buttons.has("Plus tard"), "fenetre : boutons Installation et Plus tard")
	if buttons.has("Plus tard"):
		buttons["Plus tard"].pressed.emit()
	await frames(2)
	check(main.update_prompt == null, "Plus tard : la fenetre se ferme")
	check(not main.can_pause(), "au menu : pas de pause")
	main.updater = null
	u2.queue_free()
