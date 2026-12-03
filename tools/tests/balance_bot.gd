extends Node
## Bot d'équilibrage : combat le boss de chaque niveau SANS gemme (le pire cas)
## et mesure la durée du combat et le nombre de coups reçus.
## Lancement : tools/run_balance.ps1

const MAX_FIGHT_SECONDS := 150.0

var main: Node
var log_file: FileAccess

## Affiche et écrit tout de suite dans user://balance.txt (la console n'affiche qu'à la fin).
func report(line: String) -> void:
	print(line)
	if log_file != null:
		log_file.store_line(line)
		log_file.flush()

func _ready() -> void:
	if not OS.has_environment("MENTCHIK_TEST"):
		print("Refus : lance le bot avec tools/run_balance.ps1.")
		get_tree().quit(2)
		return
	main = get_node("Main")
	await get_tree().process_frame
	log_file = FileAccess.open("user://balance.txt", FileAccess.WRITE)
	report("niveau | pv boss | gemmes du boss | resultat | duree | coups recus")
	for level_index in range(1, 8):
		await _fight(level_index)
	GameState.reset_for_new_adventure()
	get_tree().quit(0)

func _fight(level_index: int) -> void:
	GameState.reset_for_new_adventure()
	main._start_level_with_mode("niveau_%d" % level_index, false)
	for _i in 8:
		await get_tree().physics_frame
	var level: Node = main.current_level
	var p: Node = get_tree().get_nodes_in_group("player")[0]
	var boss: Node = level.boss_ref
	report("  debut niveau %d" % level_index)
	var gem_names: Array = []
	for id in boss.gems:
		gem_names.append("%s %d" % [level.GemData.gem_name(id), int(boss.gems[id]["level"])])
	p.global_position.x = level.ARENA_LEFT + 530.0
	p.snap_camera()
	p.current_health = 999 # on compte les coups, le bot ne meurt pas
	var elapsed := 0.0
	var max_hp: int = boss.max_health
	while is_instance_valid(boss) and boss.state != boss.State.DEAD and elapsed < MAX_FIGHT_SECONDS:
		_drive(p, boss, level)
		await get_tree().physics_frame
		elapsed += 1.0 / 60.0
		p.current_health = 999
	_release_all()
	var won: bool = not is_instance_valid(boss) or boss.state == boss.State.DEAD
	report("%d | %d | %s | %s | %ds | %d" % [level_index, max_hp, ", ".join(gem_names), "gagne" if won else "temps depasse (%d pv restants)" % boss.health, int(elapsed), int(p.damage_taken_count)])
	await get_tree().create_timer(1.5).timeout

func _release_all() -> void:
	for action in ["move_left", "move_right", "jump", "power_primary"]:
		Input.action_release(action)

var shoot_toggle := false

## Un joueur « correct » : garde ses distances, fuit les ombres rouges, saute les charges et les tirs.
func _drive(p: Node2D, boss: Node2D, level: Node) -> void:
	var dx := boss.global_position.x - p.global_position.x
	var move := 0.0
	# 1) Danger au sol : ombres rouges (plongeon, pierres).
	var danger := false
	for marker in get_tree().get_nodes_in_group("boss_marker"):
		if marker is Node2D and absf(marker.global_position.x - p.global_position.x) < 150.0:
			move = -1.0 if marker.global_position.x > p.global_position.x else 1.0
			danger = true
			break
	# 2) Sinon, rester à bonne distance de tir.
	if not danger:
		if absf(dx) < 210.0:
			move = -signf(dx)
		elif absf(dx) > 270.0:
			move = signf(dx)
	# 3) Ne pas se coincer contre un mur : passer de l'autre côté.
	if p.global_position.x < level.ARENA_LEFT + 90.0 and move < 0.0:
		move = 1.0
	if p.global_position.x > level.ARENA_RIGHT - 90.0 and move > 0.0:
		move = -1.0
	Input.action_release("move_left")
	Input.action_release("move_right")
	if move < 0.0:
		Input.action_press("move_left")
	elif move > 0.0:
		Input.action_press("move_right")
	# 4) Sauter : charge / griffe proche, ou projectile qui arrive.
	var jump := false
	if boss.state == boss.State.ATTACK and boss.attack in ["charge", "claw"] and absf(dx) < 230.0:
		jump = true
	for proj in get_tree().get_nodes_in_group("enemy_projectile"):
		if proj is Node2D and proj.global_position.distance_to(p.global_position) < 130.0:
			jump = true
	if jump and p.is_on_floor():
		Input.action_press("jump")
	else:
		Input.action_release("jump")
	# 5) Tirer vers le boss dès que possible (appuis répétés).
	if move == 0.0:
		p.facing = signf(dx) if dx != 0.0 else 1.0
	shoot_toggle = not shoot_toggle
	if shoot_toggle and signf(dx) == signf(p.facing):
		Input.action_press("power_primary")
	else:
		Input.action_release("power_primary")
