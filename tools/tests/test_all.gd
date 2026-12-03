extends Node
const BossArena = preload("res://scripts/levels/BossArena.gd")
## Tests automatiques du jeu (gemmes, progression, sauvegarde, boss).
## Lancement : tools/run_tests.ps1  (utilise une sauvegarde de test, jamais la vraie).

const GemData = preload("res://scripts/core/GemData.gd")
const BossColossus = preload("res://scripts/enemies/BossColossus.gd")
const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")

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
	test_save_round_trip()
	test_review_regressions()
	test_time_rules()
	await test_arena_platforms_and_boss_sande()
	await test_arena_per_element()
	await test_boss_gem_roll()
	await test_all_gem_options()
	await test_boss_fight()
	await test_death_in_arena()
	await test_hall_and_hurt()
	test_boss_abilities_rules()
	await test_boss_with_all_gems()
	await test_level_recap()
	await test_traps()
	await test_random_corridor()
	await test_shot_blockers()
	await test_restart_prompt()
	await test_enemy_obstacles()
	await test_guardian_and_golem()
	await test_tutorial()
	await test_gem_tutorial()
	await test_tutorial_without_gems()
	GameState.reset_for_new_adventure()
	print("")
	print("RESULTAT: %d verifications, %d echec(s)" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)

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
	check(is_instance_valid(golem) and golem.health == Golem.MAX_HEALTH and Golem.MAX_HEALTH >= 4 * 3, "le golem apparait, avec beaucoup de vie (%d)" % Golem.MAX_HEALTH)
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
	vent.time = 3.1
	p.invulnerability_timer = 0.0
	p.global_position = Vector2(vent.global_position.x, floor_top - 21.0)
	await frames(6)
	check(vent.is_burning() and p.current_health == hp - 1, "bouche allumee : elle brule")
	vent.time = 3.1
	p.invulnerability_timer = 0.0
	p.global_position = Vector2(vent.global_position.x, floor_top - 200.0)
	p.velocity = Vector2(0, -300)
	hp = p.current_health
	await frames(3)
	check(p.current_health == hp, "flamme faible : on saute par-dessus")
	check(is_equal_approx(vent.flame_height, vent.BASE_HEIGHT * 0.8), "flamme faible : 80 % de la hauteur de reference")
	vent.set_power(1)
	check(is_equal_approx(vent.flame_height, vent.BASE_HEIGHT * 1.4), "flamme moyenne : +40 %")
	vent.set_power(2)
	check(is_equal_approx(vent.flame_height, vent.BASE_HEIGHT * 2.1), "flamme forte : +110 %")
	vent.time = 3.1
	p.invulnerability_timer = 0.0
	p.global_position = Vector2(vent.global_position.x, floor_top - 200.0)
	p.velocity = Vector2(0, -300)
	await frames(3)
	check(p.current_health == hp - 1, "flamme forte : elle brule encore a la hauteur d'un saut")
	check(vent.holes.size() == 2 and vent.holes[0].global_position.y < floor_top and vent.holes[1].global_position.y > floor_top, "deux grilles, une de chaque cote de la ligne de marche : on ne contourne pas")
	check(vents.all(func(v): return v.power >= 0 and v.power <= 2), "chaque bouche a une puissance tiree a la creation du niveau")
	check(is_equal_approx(vent.IDLE_TIME, 3.0) and is_equal_approx(vent.FIRE_TIME, 2.0), "cycle : 3 s eteinte, 2 s de flammes")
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
		check(not survived, "%s s'ecrase sur le bloc du pont" % path.get_file().get_basename())
	# Caisse a x = 700.
	for path in ["res://scenes/player/GreenBolt.tscn", "res://scenes/enemies/EnemyProjectile.tscn"]:
		var survived: bool = await _shot_survives(level, path, Vector2(610.0, floor_top - 24.0), 790.0)
		check(not survived, "%s s'ecrase sur la caisse" % path.get_file().get_basename())
	# Dalle haute (x = 420, y = 392, large de 320) : tout passe a travers.
	for path in ["res://scenes/player/GreenBolt.tscn", "res://scenes/player/WaveArc.tscn", "res://scenes/player/Grenade.tscn", "res://scenes/enemies/EnemyProjectile.tscn"]:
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

func _blocker_at(x: float) -> Node2D:
	for node in get_tree().get_nodes_in_group("shot_blocker"):
		if absf(node.global_position.x - x) < 1.0 and not node.is_queued_for_deletion():
			return node
	return null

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
		vent.time = 3.2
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
	p.snap_camera()
	await frames(3)
	check(level.explaining and Engine.time_scale < 0.1 and level.wave.size() == 1, "un sanglier arrive : le temps ralentit pour l'expliquer")
	await wait(0.6)
	check(not level.explaining and is_equal_approx(Engine.time_scale, 1.0) and not p.locked_actions.has("power_primary"), "puis J est debloque et le jeu reprend")
	p.global_position.x = 2600.0
	await frames(3)
	check(p.global_position.x <= level.gate_x + 1.0, "on ne passe pas tant que le sanglier est la")
	level.wave[0].apply_hit(-1, true)
	await frames(4)
	check(level.phase == 3 and level.gate_x == INF, "sanglier battu : la route est libre")
	p.global_position.x = 2320.0
	p.snap_camera()
	await wait(0.7)
	check(level.wave.size() == 3 and not p.locked_actions.has("sword_throw"), "rapaces : K est debloque")
	for beast in level.wave:
		beast.apply_hit(-1, true)
	await frames(4)
	# Lecon de visee : retenu sous la dalle du milieu, trois betes perchees, l'onde part ou on vise.
	p.global_position.x = level.AIM_X - 10.0
	p.snap_camera()
	await wait(0.9)
	check(level.phase == 6 and level.wave.size() == 3, "visee : trois betes se posent sur les trois dalles")
	check(is_equal_approx(level.aim_sign.rotation, PI * 0.5) and is_equal_approx(level.aim_sign.position.x, level.AIM_X), "visee : la pancarte sous la dalle du milieu montre le sol")
	var perched := true
	for beast in level.wave:
		if beast.global_position.y > level.AIM_TOP + 4.0:
			perched = false
	check(perched, "elles restent perchees sur leur dalle")
	p.global_position.x = level.AIM_X + 300.0
	await frames(3)
	check(absf(p.global_position.x - level.AIM_X) <= 30.0, "le joueur est retenu sous la dalle du milieu")
	p.global_position.x = level.AIM_X
	p.velocity = Vector2.ZERO
	await frames(3)
	for dir in [Vector2.UP, Vector2(-1.0, -1.0), Vector2(1.0, -1.0)]:
		p._cast_wave_arc(dir)
		await wait(1.3)
	check(level._wave_cleared(), "haut, diagonale gauche, diagonale droite : les trois ondes font mouche")
	await frames(4)
	check(level.phase == 7 and level.gate_left == -INF, "visee reussie : on repart")
	await wait(1.0)
	check(absf(level.aim_sign.rotation) < 0.01, "visee reussie : la pancarte a pivote vers la droite")
	p.global_position.x = 3720.0
	p.snap_camera()
	await wait(0.7)
	check(level.phase == 8 and not p.locked_actions.has("grenade_throw") and p.locked_actions.has("dash"), "deux sangliers : la grenade (H) est debloquee, aucun pouvoir de gemme")
	for beast in level.wave:
		beast.apply_hit(-1, true)
	await frames(4)
	check(level.phase == 9, "les deux sangliers battus, on continue")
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
	check(GameState.equipped_powers.size() == 1, "la gemme niveau 1 est equipee d'office")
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
	# Cristaux : ils le soignent s'ils ne sont pas détruits ; détruits, ils ne soignent pas.
	boss.health = 100
	boss._start("crystals")
	await _wait_attack_end(boss, "crystals")
	var crystals := level.get_children().filter(func(c: Node) -> bool: return c.has_method("apply_hit") and c is StaticBody2D)
	check(crystals.size() == 2, "deux cristaux apparaissent")
	if crystals.size() == 2:
		crystals[0].apply_hit(-1)
		crystals[0].apply_hit(-1)
	await _wait_idle(boss)
	boss.health = 100
	await wait(6.4)
	check(boss.health == 100 + maxi(1, int(round(boss.max_health * 0.08))), "un seul cristal soigne : l'autre a ete detruit (%d)" % boss.health)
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
	p.global_position.x = level.SHARDS[0]
	p.snap_camera()
	await wait(0.7)
	check(level.phase == 1 and GameState.is_power_unlocked(ids.YELLOW_TIME) and not GameState.is_power_equipped(ids.YELLOW_TIME), "premier vitrail ramasse : Ecrasement, pas encore equipe")
	check(level.banner.visible, "la consigne dit d'ouvrir le menu")
	p.global_position.x = level.SHARDS[0] + 400.0
	await frames(3)
	check(p.global_position.x <= level.gate_x + 1.0, "on n'avance pas tant qu'il n'est pas equipe")
	GameState.equip_power(ids.YELLOW_TIME)
	await wait(0.7)
	check(level.phase == 2 and level.wave.size() == 2 and String(level.wave[0].get_meta("skin")) == "imp", "equipe : deux petites gargouilles arrivent")
	for imp in level.wave:
		imp.apply_hit(-1, true)
	await wait(0.6)
	check(level.phase == 3 and level.gate_x > level.SHARDS[1], "battues : la route est libre jusqu'au vitrail suivant")
	p.global_position.x = level.SHARDS[1]
	p.snap_camera()
	await wait(0.7)
	GameState.equip_power(ids.VIOLET_SHADOW)
	await wait(0.7)
	check(level.phase == 5 and level.wave.size() == 3 and p.power_manager.can_dash_ability(), "deuxieme vitrail : Dash, trois gargouilles")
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
