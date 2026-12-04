extends CharacterBody2D
## Colosse : boss de fin de niveau du monde 1.
##
## - Attaques de base communes : griffe, plongeon, éboulis, frappe au sol, invocation.
## - Chaque gemme lui donne des capacités (voir ABILITIES) : 3 au niveau 1
##   (corps, distance, sbires), une 4e au niveau 2, une 5e au niveau 3.
## - Sa gemme de plus haut niveau choisit son apparence (img/boss/<apparence>).
## - Chaque attaque est annoncée (pose + couleur), puis suivie d'un temps de
##   récupération où il prend double dégâts.
## - Sous 25 % de vie il devient furieux : +20 % de vie, lave, ondes de choc.

signal boss_dying(pos: Vector2)   # il vient d'éclater : onde de choc, gemme
signal minion_requested
signal awakened
signal death_started              # dès que sa vie tombe à 0 (avant l'effondrement)
signal fury_started               # il passe en mode furieux
signal phase_changed(new_phase: int)

const POWER_IDS = preload("res://scripts/powers/StainedGlassPower.gd").PowerId
const GemData = preload("res://scripts/core/GemData.gd")
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")
const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")
const PROJECTILE_SCENE = preload("res://scenes/enemies/EnemyProjectile.tscn")
const Anims = preload("res://scripts/enemies/ColossusAnims.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const GroundWave = preload("res://scripts/enemies/GroundWave.gd")
const FallHit = preload("res://scripts/enemies/FallHit.gd")
const ROCK_HIT_HALF := Vector2(24.0, 22.0)      # demi-taille d'une pierre qui tombe
const METEOR_HIT_HALF := Vector2(52.0, 52.0)    # demi-taille du rocher géant
const LavaPatch = preload("res://scripts/enemies/LavaPatch.gd")
const SlowZone = preload("res://scripts/enemies/SlowZone.gd")
const Boulder = preload("res://scripts/enemies/Boulder.gd")
const CrystalSpikes = preload("res://scripts/enemies/CrystalSpikes.gd")
const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")
const Repel = preload("res://scripts/enemies/Repel.gd")

const BASE_SCALE := Vector2(2.3, 2.3)     # un peu plus petit que la taille de pixel du décor (2,64)
const BODY_SIZE := Vector2(70, 100)
const FURY_THRESHOLD := 0.25              # il devient furieux sous 25 % de vie
const FURY_HEAL := 0.20                   # et récupère 20 % de sa vie max
const GEM_FACTOR := 0.8                   # gemme du Temps : -20 % de durée
const STONE := Color(1, 1, 1)

## Apparence selon la gemme principale.
const SKIN_BY_GEM := {
	POWER_IDS.TIME: "temps",
	POWER_IDS.BLUE_VISION: "impulsion",
	POWER_IDS.RED_MIGHT: "reflexion",
	POWER_IDS.ORANGE_MOBILITY: "tir",
	POWER_IDS.GREEN_NATURE: "acceleration",
	POWER_IDS.YELLOW_TIME: "ecrasement",
	POWER_IDS.VIOLET_SHADOW: "dash",
	POWER_IDS.WHITE_LIGHT: "regeneration",
	POWER_IDS.BLACK_CORRUPTION: "corruption",
}

## Capacités par gemme, dans l'ordre de déblocage :
## 1 corps, 2 distance, 3 sbires (niveau 1) ; 4 (niveau 2) ; 5 (niveau 3).
## "fn" = attaque utilisée (fonction _atk_<fn>), "p" = ses réglages, "passive" = effet permanent.
const ABILITIES := {
	POWER_IDS.TIME: [
		{"id": "temps_sande", "fn": "sande", "p": {"slow": 0.2, "duration": 5.0}},
		{"id": "temps_bulle", "fn": "bubble", "p": {}},
		{"id": "temps_hate", "fn": "minions", "p": {"order": "haste"}},
		{"id": "temps_arret", "fn": "chrono", "p": {}},
		{"id": "temps_echo", "fn": "echo", "p": {}},
	],
	POWER_IDS.BLUE_VISION: [
		{"id": "imp_bonds", "fn": "dive", "p": {"hops": 3}},
		{"id": "imp_rafale", "fn": "gust", "p": {}},
		{"id": "imp_meute", "fn": "minions", "p": {"order": "leap"}},
		{"id": "imp_pique", "fn": "dive", "p": {"fast": true, "radius": 125.0}},
		{"id": "imp_survol", "fn": "strafe", "p": {}},
	],
	POWER_IDS.RED_MIGHT: [
		{"id": "ref_garde", "fn": "guard", "p": {"duration": 1.6}},
		{"id": "ref_ricochet", "fn": "volley", "p": {"count": 1, "bounces": 3, "flat": true, "speed": 1.2}},
		{"id": "ref_egide", "fn": "minions", "p": {"order": "shield"}},
		{"id": "ref_contre", "fn": "guard", "p": {"duration": 1.4, "counter": true}},
		{"id": "ref_eclat", "fn": "guard", "p": {"duration": 0.9, "burst": 7}},
	],
	POWER_IDS.ORANGE_MOBILITY: [
		{"id": "tir_tourbillon", "fn": "nova", "p": {}},
		{"id": "tir_eventail", "fn": "volley", "p": {"count": 3}},
		{"id": "tir_meute", "fn": "minions", "p": {"order": "fire"}},
		{"id": "tir_barrage", "fn": "volley", "p": {"count": 3, "bursts": 3}},
		{"id": "tir_croise", "fn": "crossfire", "p": {}},
	],
	POWER_IDS.GREEN_NATURE: [
		{"id": "acc_charge", "fn": "charge", "p": {"charges": 2, "windup": 0.42}},
		{"id": "acc_ondes", "fn": "quake", "p": {"speed": 640.0, "repeat": 2}},
		{"id": "acc_meute", "fn": "minions", "p": {"order": "rush"}},
		{"id": "acc_vitesse", "passive": "speed"},
		{"id": "acc_enchaine", "passive": "chain"},
	],
	POWER_IDS.YELLOW_TIME: [
		{"id": "ecr_plongeon", "fn": "dive", "p": {"radius": 185.0, "waves": true}},
		{"id": "ecr_rocher", "fn": "boulder", "p": {}},
		{"id": "ecr_meute", "fn": "minions", "p": {"order": "stomp"}},
		{"id": "ecr_onde", "fn": "quake", "p": {"both": true, "repeat": 2}},
		{"id": "ecr_meteore", "fn": "meteor", "p": {}},
	],
	POWER_IDS.VIOLET_SHADOW: [
		{"id": "dash_charge", "fn": "charge", "p": {"charges": 1}},
		{"id": "dash_lame", "fn": "blade", "p": {}},
		{"id": "dash_meute", "fn": "minions", "p": {"order": "teleport"}},
		{"id": "dash_triple", "fn": "charge", "p": {"charges": 3, "windup": 0.45}},
		{"id": "dash_dos", "fn": "claw", "p": {"blink": "behind"}},
	],
	POWER_IDS.WHITE_LIGHT: [
		{"id": "reg_soin", "fn": "mend", "p": {}},
		{"id": "reg_cristaux", "fn": "crystals", "p": {}},
		{"id": "reg_absorbe", "fn": "minions", "p": {"order": "absorb"}},
		{"id": "reg_fureur", "passive": "fury_heal"},
		{"id": "reg_renait", "passive": "revive"},
	],
	POWER_IDS.BLACK_CORRUPTION: [
		{"id": "cor_griffes", "fn": "claw", "p": {"double": true}},
		{"id": "cor_orbe", "fn": "orb", "p": {}},
		{"id": "cor_sacrifice", "fn": "minions", "p": {"order": "explode"}},
		{"id": "cor_flaques", "fn": "pools", "p": {}},
		{"id": "cor_rage", "passive": "rage"},
	],
}

## Vitesse de marche selon l'apparence : le buste de marbre n'a pas de jambes, il se traîne avec ses bras.
const SKIN_WALK_SPEED := {
	"regeneration": 0.22,
	"ecrasement": 0.8,
	"acceleration": 1.4,
	"impulsion": 1.15,
	"dash": 1.2,
}

enum State { SLEEP, IDLE, ATTACK, RECOVER, DEAD }

var boss_name := "COLOSSE"
var skin := "temps"
var main_gem := -1
var max_health := 20
var health := 20
var gems: Dictionary = {}        # id -> {"level": n, "opt": option}
var abilities: Array = []        # capacités actives débloquées (entrées de ABILITIES + "gem")
var passives: Dictionary = {}    # nom du passif -> true
var arena_min_x := 0.0
var arena_max_x := 1000.0
var floor_y := 0.0               # y du centre du boss quand il est au sol
const PLATFORM_TOP := 10.0       # le dessus d'une dalle ou d'un socle est 10 px au-dessus de son origine
var perch: PhysicsBody2D         # la dalle sur laquelle il s'est posé (sinon il les traverse toutes)
var dive_perch: PhysicsBody2D    # la dalle visée par le plongeon en cours

var state := State.SLEEP
var attack := ""                 # fonction d'attaque en cours
var ap: Dictionary = {}          # réglages de l'attaque en cours
var gem_tint := Color(1, 1, 1)   # couleur de la gemme de l'attaque en cours
var last_attack := ""            # identifiant de la dernière attaque / capacité
var prev_entry: Dictionary = {}  # dernière capacité (pour l'écho du Temps)
var step := 0
var t := 0.0
var idle_timer := 1.2
var facing := -1.0
var flying := false
var phase := 0
var cries_left := 1
var hops_left := 0
var charges_left := 0
var bursts_left := 0
var repeats_left := 0
var charge_hit := false
var quick_hop := false
var guarding := false
var guard_shot_timer := 0.0
var mend_hits := 0
var mend_tick := 0.0
var drop_timer := 0.0
var chained := false
var revived := false
var sande_timer := 0.0           # sandevistan du boss (gemme du Temps) : temps réel restant
var hit_flash := 0.0
var repel_freeze := 0.0          # immobilisé par l'onde du joueur (2 cœurs perdus en 5 s)
var anim_time := 0.0
var fly_from := Vector2.ZERO
var fly_to := Vector2.ZERO
var ghosted_player := false
var swat_target: Node2D          # le golem qui va prendre un revers (il ne change pas de cible pour autant)
var swat_t := 0.0
const SWAT_WINDUP := 0.3         # bras levé, puis le revers part
const SWAT_RANGE := 190.0

var sprite: Sprite2D
var sprite_material: ShaderMaterial
var anim_textures: Dictionary = {}   # nom d'animation -> bande d'images
var anim := ""                       # animation en cours
var anim_t := 0.0
var once_anim := ""                  # animation jouée une fois, prioritaire sur l'état
var fury := false                    # mode furieux (une seule fois par combat)
var fury_ember_timer := 0.0
var dust_timer := 0.0
var shield: Sprite2D
var marker: Sprite2D
var tint := STONE
var sfx: AudioStreamPlayer

## En fureur, les fissures (couleur-clé des sprites) se remplissent de lave.
const FURY_SHADER := """
shader_type canvas_item;
uniform float fury = 0.0;
void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (fury > 0.5 && tex.a > 0.5 && distance(tex.rgb, vec3(12.0, 10.0, 14.0) / 255.0) < 0.02) {
		float flow = 0.5 + 0.5 * sin(TIME * 9.0 + UV.y * 60.0);
		COLOR.rgb = mix(vec3(0.9, 0.22, 0.1), vec3(1.0, 0.85, 0.4), flow);
	}
}
"""

func setup(level_index: int, boss_gems: Dictionary) -> void:
	gems = boss_gems
	max_health = int(round((20 + 4 * level_index) * 0.9))
	health = max_health
	_build_abilities()

## Gemme principale (apparence) et liste des capacités débloquées.
func _build_abilities() -> void:
	abilities.clear()
	passives.clear()
	var best_level := 0
	var best: Array = []
	for id in gems:
		var level := gem_level(id)
		if level > best_level:
			best_level = level
			best = [id]
		elif level == best_level:
			best.append(id)
		var entries: Array = ABILITIES.get(id, [])
		for i in range(mini(entries.size(), 2 + level)):   # niveau 1 : 3, niveau 2 : 4, niveau 3 : 5
			var entry: Dictionary = entries[i].duplicate()
			entry["gem"] = id
			if entry.has("passive"):
				passives[entry["passive"]] = true
			else:
				abilities.append(entry)
	main_gem = int(best[randi() % best.size()]) if not best.is_empty() else -1   # au hasard en cas d'égalité
	skin = SKIN_BY_GEM.get(main_gem, "temps")
	boss_name = String(Anims.SKINS.get(skin, "COLOSSE"))

## Tous les identifiants de capacités (pour les tests).
static func all_entries() -> Array:
	var out: Array = []
	for id in ABILITIES:
		for entry in ABILITIES[id]:
			var e: Dictionary = entry.duplicate()
			e["gem"] = id
			out.append(e)
	return out

func _ready() -> void:
	add_to_group("enemy")
	add_to_group("boss")
	z_index = 35   # le boss passe devant les effets d'attaque (lave, marques, ondes, anneaux)
	# Il passe à travers les plateformes de l'arène (elles servent au joueur pour passer au-dessus de lui).
	for platform in get_tree().get_nodes_in_group("platform"):
		if platform is PhysicsBody2D:
			add_collision_exception_with(platform)
	var shape := RectangleShape2D.new()
	shape.size = BODY_SIZE
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)
	if gems.is_empty() and main_gem == -1:
		_build_abilities()
	for anim_name in Anims.ANIMS:
		anim_textures[anim_name] = load("res://img/boss/%s/%s.png" % [skin, anim_name])
	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.offset = -Anims.ORIGIN            # l'origine du sprite = le sol entre ses pieds
	sprite.position = Vector2(0, BODY_SIZE.y * 0.5)
	sprite.scale = BASE_SCALE
	var shader := Shader.new()
	shader.code = FURY_SHADER
	sprite_material = ShaderMaterial.new()
	sprite_material.shader = shader
	sprite.material = sprite_material
	add_child(sprite)
	_play("sleep")
	shield = PixelFx.make("shield", Color(1.0, 0.35, 0.35, 0.85))
	shield.position = Vector2(0, -10)
	shield.z_index = 1
	shield.visible = false
	add_child(shield)
	sfx = AudioStreamPlayer.new()
	sfx.stream = AudioSynth.make_explosion_sfx()
	sfx.volume_db = -6.0
	add_child(sfx)

func has_gem(id: int) -> bool:
	return gems.has(id)

func gem_opt(id: int) -> Dictionary:
	return gems.get(id, {}).get("opt", {})

func gem_level(id: int) -> int:
	return int(gems.get(id, {}).get("level", 0))

func has_passive(passive_name: String) -> bool:
	return passives.has(passive_name)

func is_awake() -> bool:
	return state != State.SLEEP and state != State.DEAD

func wake() -> void:
	if state != State.SLEEP:
		return
	state = State.RECOVER   # il se redresse : petit temps avant la première attaque
	t = 1.1
	idle_timer = 0.8
	AudioSynth.play(self, AudioSynth.make_roar_sfx(), 0.9, -2.0)
	_play_once("wake")
	_spawn_ring(global_position, 240.0, GemData.gem_color(main_gem) if main_gem >= 0 else Color(1.0, 0.55, 0.2))
	_shake(9.0, 0.5)
	awakened.emit()

func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D

## Sbires présents dans l'arène (invoqués ou ennemis du niveau).
func _minions() -> Array:
	var out: Array = []
	for node in get_tree().get_nodes_in_group("enemy"):
		if node is EnemyBase and not node.is_queued_for_deletion():
			var x: float = node.global_position.x
			if x >= arena_min_x - 110.0 and x <= arena_max_x + 110.0:
				out.append(node)
	return out

func _damage_mult() -> int:
	# Corruption niveau 3 : rage sous 30 % de vie, dégâts x2.
	return 2 if _raging() else 1

func _raging() -> bool:
	return has_passive("rage") and health <= int(max_health * 0.3)

func _speed_mult() -> float:
	return 1.4 if has_passive("speed") else 1.0

func _attack_interval() -> float:
	var by_phase: float = [1.5, 1.3, 1.1][phase]
	return by_phase * (0.8 if has_passive("speed") else 1.0)

func _ground_y() -> float:
	return (floor_y if floor_y != 0.0 else global_position.y) + BODY_SIZE.y * 0.5

func _physics_process(world_delta: float) -> void:
	# Temps vécu par le boss : il suit le monde, sauf pendant son propre sandevistan.
	var delta := SandevistanTime.user_delta(world_delta, "boss", SandevistanTime.PLAYER_SHARE)
	if sande_timer > 0.0:
		sande_timer -= SandevistanTime.real_delta(world_delta)
		if sande_timer <= 0.0:
			_end_sande()
	anim_time += delta
	hit_flash = maxf(0.0, hit_flash - delta)
	guard_shot_timer = maxf(0.0, guard_shot_timer - delta)
	var player := _player()
	# Le boss ne bloque pas physiquement le joueur : seules ses attaques touchent.
	if player != null and not ghosted_player:
		ghosted_player = true
		add_collision_exception_with(player)
		player.add_collision_exception_with(self)
	if repel_freeze > 0.0:
		# Immobilisé par l'onde du joueur : son attaque en cours attend (en l'air, il reste suspendu).
		repel_freeze = maxf(0.0, repel_freeze - delta)
		modulate = Color(0.6, 0.85, 1.0) if repel_freeze > 0.0 else Color(1, 1, 1)
		if not flying:
			velocity.x = 0.0
			velocity.y += 980.0 * delta
			move_and_slide()
		global_position.x = clampf(global_position.x, arena_min_x, arena_max_x)
		_update_visuals(delta)
		return
	# Perché : il redescend dès que le joueur n'est plus à sa hauteur (ou pour toute attaque autre que griffe et plongeon).
	if perch != null:
		var leave := not is_instance_valid(perch) or state == State.DEAD
		if not leave and state == State.ATTACK:
			leave = not (attack in ["claw", "dive"])
		elif not leave and state == State.IDLE:
			leave = player == null or player.global_position.y > perch.global_position.y + 20.0
		if leave:
			_leave_perch()
	if not flying:
		velocity.y += 980.0 * delta
	if swat_target != null:
		_swat(delta)
	match state:
		State.SLEEP:
			velocity.x = 0.0
		State.IDLE:
			_idle(delta, player)
		State.ATTACK:
			if player == null:
				_finish(0.5)
			else:
				call("_atk_" + attack, delta, player)
		State.RECOVER:
			velocity.x = 0.0
			t -= delta
			if t <= 0.0:
				state = State.IDLE
		State.DEAD:
			velocity.x = 0.0
	if not flying:
		var time_factor := SandevistanTime.user_velocity_factor("boss", SandevistanTime.PLAYER_SHARE)
		velocity *= time_factor
		move_and_slide()
		velocity /= time_factor
		if is_on_floor() and floor_y == 0.0:
			floor_y = global_position.y
	global_position.x = clampf(global_position.x, arena_min_x, arena_max_x)
	_update_visuals(delta)

func _idle(delta: float, player: Node2D) -> void:
	tint = STONE
	if swat_target != null:
		velocity.x = 0.0           # le temps du revers au golem, il ne bouge pas et n'attaque pas
		return
	if player == null:
		velocity.x = 0.0
		return
	var dx := player.global_position.x - global_position.x
	facing = 1.0 if dx >= 0.0 else -1.0
	velocity.x = facing * 70.0 * _speed_mult() * float(SKIN_WALK_SPEED.get(skin, 1.0)) if absf(dx) > 170.0 else 0.0
	idle_timer -= delta
	if idle_timer <= 0.0 and is_on_floor():
		_choose_attack(player)

## Tirage au hasard parmi les attaques de base et toutes les capacités débloquées.
func _choose_attack(player: Node2D) -> void:
	var dist := absf(player.global_position.x - global_position.x)
	var minion_count := _minions().size()
	var pool: Array = [
		{"id": "claw", "fn": "claw", "p": {}, "w": 2.6 if dist < 190.0 else 0.3},
		{"id": "dive", "fn": "dive", "p": {}, "w": 1.2},
		{"id": "rocks", "fn": "rocks", "p": {}, "w": 1.2},
		{"id": "quake", "fn": "quake", "p": {}, "w": 1.8},
	]
	if cries_left > 0 and minion_count < 3:
		pool.append({"id": "cry", "fn": "cry", "p": {}, "w": 1.4})
	# Joueur perché sur une plateforme : il lui lance une pierre et fait tomber des rochers.
	var perched := player.global_position.y < _ground_y() - 75.0
	if perched:
		pool.append({"id": "hurl", "fn": "hurl", "p": {}, "w": 3.2})
		pool[2]["w"] = 3.0   # éboulis
		pool[3]["w"] = 0.5   # l'onde au sol ne l'atteint pas
	for entry in abilities:
		var e: Dictionary = entry.duplicate()
		var weight := 2.4
		if String(e["fn"]) == "minions":
			# Sans sbire, l'ordre est gaspillé : il le lance rarement, mais ça arrive.
			weight = 2.6 if minion_count > 0 else 0.45
		elif String(e["fn"]) == "claw" and not e["p"].has("blink"):
			weight = 2.6 if dist < 190.0 else 0.3
		elif String(e["fn"]) == "echo" and prev_entry.is_empty():
			weight = 0.0
		elif String(e["fn"]) == "sande" and sande_timer > 0.0:
			weight = 0.0
		e["w"] = weight
		pool.append(e)
	var total := 0.0
	for e in pool:
		if perch != null and not (String(e["fn"]) in ["claw", "dive"]):
			e["w"] = 0.0             # sur une dalle : il griffe ou il replonge, le reste se lance du sol
		elif perch != null and String(e["fn"]) == "dive":
			e["w"] = maxf(float(e["w"]), 1.2)
		if String(e["id"]) == last_attack:
			e["w"] = 0.0
		total += float(e["w"])
	var roll := randf() * total
	var chosen: Dictionary = pool[1]
	for e in pool:
		roll -= float(e["w"])
		if roll <= 0.0 and float(e["w"]) > 0.0:
			chosen = e
			break
	_start_entry(chosen)

## Lance une capacité (entrée de ABILITIES) ou une attaque de base.
func _start_entry(entry: Dictionary) -> void:
	_start(String(entry["fn"]), entry.get("p", {}), String(entry["id"]), int(entry.get("gem", -1)))
	if String(entry["fn"]) != "echo":
		prev_entry = entry

func _start(attack_name: String, params: Dictionary = {}, ability_id: String = "", gem: int = -1) -> void:
	attack = attack_name
	ap = params
	last_attack = ability_id if ability_id != "" else attack_name
	gem_tint = GemData.gem_color(gem) if gem >= 0 else Color(1, 1, 1)
	state = State.ATTACK
	step = 0
	t = 0.0
	velocity.x = 0.0
	quick_hop = false
	mend_hits = 0
	mend_tick = 0.0
	drop_timer = 0.0
	hops_left = int(ap.get("hops", 1))
	charges_left = int(ap.get("charges", 1))
	bursts_left = int(ap.get("bursts", 1))
	repeats_left = int(ap.get("repeat", 1))

func _next() -> void:
	step += 1
	t = 0.0

## Fin d'attaque : temps de récupération (il prend double dégâts).
func _finish(recover: float) -> void:
	flying = false
	guarding = false
	shield.visible = false
	_clear_marker()
	idle_timer = _attack_interval()
	# Accélération niveau 3 : il enchaîne parfois une deuxième attaque sans souffler.
	if has_passive("chain") and not chained and randf() < 0.5:
		chained = true
		state = State.IDLE
		idle_timer = 0.2
		return
	chained = false
	state = State.RECOVER
	t = recover
	tint = Color(1.0, 0.98, 0.9)

func _face(player: Node2D) -> void:
	facing = 1.0 if player.global_position.x >= global_position.x else -1.0

## Le joueur vient de perdre un cœur : le boss est repoussé à `to_px` de lui, sans quitter l'arène ni traverser
## de mur. Pas de poussée quand il vole, qu'il est perché sur une dalle, endormi ou mort (son attaque en cours
## repose sur sa position) ; l'immobilisation, elle, s'applique dès qu'il est éveillé.
func repel_from(player: Node2D, to_px: float, freeze: float = 0.0) -> float:
	if state == State.SLEEP or state == State.DEAD:
		return 0.0
	var moved := 0.0
	if not flying and perch == null:
		moved = Repel.shove(self, player, to_px, arena_min_x, arena_max_x)
	if freeze > 0.0:
		repel_freeze = maxf(repel_freeze, freeze)
	return moved

## Blesse le joueur et le projette sur le côté. Renvoie true si le coup a porté.
func _hurt_player(player: Node2D, amount: int, push_x: float = 420.0, push_y: float = -260.0, push_time: float = 0.25) -> bool:
	if not player.has_method("take_damage"):
		return false
	var hits_before := int(player.get("damage_taken_count"))
	var health_before := int(player.get("current_health"))
	player.take_damage(amount * _damage_mult(), global_position.x)
	if int(player.get("damage_taken_count")) == hits_before:
		return false # invincible ou coup bloqué
	if int(player.get("current_health")) >= health_before + 1:
		return true  # il vient de réapparaître : pas de projection
	var side := signf(player.global_position.x - global_position.x)
	if side == 0.0:
		side = -facing
	if player.has_method("apply_knockback"):
		player.apply_knockback(side, push_x, push_y, push_time)
	# Le temps de se relever : pas de deuxième coup dans la foulée.
	player.set("invulnerability_timer", maxf(float(player.get("invulnerability_timer")), 1.3))
	return true

## Le golem lui a porté 2-3 coups : il lui répond d'un revers, seulement entre deux attaques (debout, au sol).
## Il ne prend pas pour cible le golem : une demi-seconde après, il reprend le joueur. Renvoie true s'il le fait.
func swat_companion(companion: Node2D) -> bool:
	if swat_target != null or flying or perch != null or not (state == State.IDLE or state == State.RECOVER):
		return false
	if companion == null or not companion.has_method("knock_away"):
		return false
	swat_target = companion
	swat_t = 0.0
	facing = 1.0 if companion.global_position.x >= global_position.x else -1.0
	velocity.x = 0.0
	_play_once("claw_ready")
	return true

func _swat(delta: float) -> void:
	var before := swat_t
	swat_t += delta
	if before < SWAT_WINDUP and swat_t >= SWAT_WINDUP and state != State.DEAD:
		_play_once("claw_hit")
		PixelFx.spawn(get_parent(), "slash", global_position + Vector2(facing * 78.0, 4.0), Color.WHITE, facing < 0.0)
		_shake(2.5, 0.1)
		if is_instance_valid(swat_target):
			var d := swat_target.global_position - global_position
			if d.x * facing > -30.0 and absf(d.x) <= SWAT_RANGE and absf(d.y) <= 150.0:
				swat_target.knock_away(facing)
	if swat_t >= SWAT_WINDUP + 0.3 or state == State.DEAD:
		swat_target = null

## Appelle une fonction du boss plus tard (ignorée si le boss a disparu entre-temps).
func _after(delay: float, action: Callable) -> void:
	get_tree().create_timer(delay, false).timeout.connect(action)

# ================================================================ attaques de base

## La dalle (ou le socle) sur laquelle le joueur se tient, ou qu'il survole : la plus haute sous ses pieds.
## null s'il est au sol, ou sous une dalle.
func _platform_under(player: Node2D) -> PhysicsBody2D:
	var ground := _ground_y()
	var best: PhysicsBody2D = null
	for node in get_tree().get_nodes_in_group("platform"):
		if not (node is StaticBody2D) or node.is_queued_for_deletion():
			continue
		var width := _platform_width(node)
		var top: float = node.global_position.y - PLATFORM_TOP
		if width < BODY_SIZE.x * 0.6 or top > ground - 40.0:
			continue
		if absf(player.global_position.x - node.global_position.x) > width * 0.5 + 4.0 or player.global_position.y > top:
			continue
		if best == null or top < best.global_position.y - PLATFORM_TOP:
			best = node
	return best

func _platform_width(platform: Node) -> float:
	for child in platform.get_children():
		if child is CollisionShape2D and child.shape is RectangleShape2D:
			return child.shape.size.x
	return 0.0

## Il se pose sur une dalle : elle le porte (il ne la traverse plus) tant qu'il y reste.
func _take_perch(platform: PhysicsBody2D) -> void:
	_leave_perch()
	perch = platform
	remove_collision_exception_with(platform)

## Il quitte sa dalle : il la traverse de nouveau et retombe au sol.
func _leave_perch() -> void:
	if is_instance_valid(perch):
		add_collision_exception_with(perch)
	perch = null

## Griffe : bras levé, puis frappe devant lui.
## blink "front"/"behind" : il se téléporte d'abord près de toi. double : deux coups.
func _atk_claw(delta: float, player: Node2D) -> void:
	t += delta
	match step:
		0:
			if t <= delta:
				var blink := String(ap.get("blink", ""))
				if blink != "":
					_face(player)
					var side := -facing if blink == "front" else facing   # devant = de son côté ; dos = de l'autre côté
					_spawn_ring(global_position, 60.0, gem_tint)
					global_position.x = clampf(player.global_position.x + side * 118.0, arena_min_x, arena_max_x)
					_spawn_ring(global_position, 60.0, gem_tint)
				_face(player)
			tint = Color(1.0, 0.6, 0.25).lerp(gem_tint, 0.5)
			if t >= 0.5:
				_next()
		1:
			_claw_strike(player)
			if bool(ap.get("double", false)):
				_play_once("claw_hit")
				step = 2
				t = 0.0
			else:
				_finish(0.9)
				_play_once("claw_hit")
		2:
			# Deuxième coup : il avance d'un pas et refrappe.
			velocity.x = facing * 210.0
			if t >= 0.42:
				velocity.x = 0.0
				_face(player)
				_claw_strike(player)
				_finish(1.1)
				_play_once("claw_hit")

func _claw_strike(player: Node2D) -> void:
	var d := player.global_position - global_position
	if d.x * facing > -20.0 and absf(d.x) <= 165.0 and d.y <= 95.0 and d.y >= -170.0:
		_hurt_player(player, 1)
	PixelFx.spawn(get_parent(), "slash", global_position + Vector2(facing * 78.0, 4.0), Color.WHITE, facing < 0.0)
	_shake(4.0, 0.15)
	if fury:
		_spawn_lava(global_position.x + facing * 95.0)

## Plongeon : il s'envole et retombe là où tu étais (marque au sol).
## hops : nombre de bonds ; fast : piqué sans temps mort ; radius ; waves : ondes à l'impact.
func _atk_dive(delta: float, player: Node2D) -> void:
	t += delta
	var fast := bool(ap.get("fast", false))
	var radius := float(ap.get("radius", 95.0))
	match step:
		0:
			tint = Color(1.0, 0.9, 0.4).lerp(gem_tint, 0.4)
			if t >= (0.22 if (quick_hop or fast) else 0.45):
				flying = true
				fly_from = global_position
				_leave_perch()
				var ground := floor_y if floor_y != 0.0 else global_position.y
				fly_to = Vector2(clampf(player.global_position.x, arena_min_x, arena_max_x), ground)
				# Joueur sur une dalle : il s'y écrase au lieu de tomber jusqu'en bas.
				dive_perch = _platform_under(player)
				if dive_perch != null:
					var half := maxf(0.0, _platform_width(dive_perch) * 0.5 - 30.0)
					fly_to.x = clampf(fly_to.x, dive_perch.global_position.x - half, dive_perch.global_position.x + half)
					fly_to.y = dive_perch.global_position.y - PLATFORM_TOP - BODY_SIZE.y * 0.5
				_show_marker(Vector2(fly_to.x, fly_to.y + BODY_SIZE.y * 0.5), radius)
				_next()
		1:
			var k := clampf(t / (0.36 if fast else 0.5), 0.0, 1.0)
			global_position = Vector2(lerpf(fly_from.x, fly_to.x, k), lerpf(fly_from.y, fly_to.y - 260.0, sin(k * PI * 0.5)))
			if k >= 1.0:
				_next()
		2:
			if t >= (0.08 if fast else 0.25):
				fly_from = global_position
				_next()
		3:
			var k2 := clampf(t / 0.16, 0.0, 1.0)
			global_position = fly_from.lerp(fly_to, k2 * k2)
			if k2 >= 1.0:
				flying = false
				velocity = Vector2.ZERO
				var on_slab := is_instance_valid(dive_perch)
				if on_slab:
					_take_perch(dive_perch)
				dive_perch = null
				var d := player.global_position - global_position
				if absf(d.x) <= radius and d.y <= 100.0 and d.y >= -210.0:
					# Écrasé : une vie en moins et une forte projection sur le côté.
					_hurt_player(player, 1, 820.0, -430.0, 0.42)
				_spawn_impact(global_position + Vector2(0, BODY_SIZE.y * 0.5), radius)
				if not on_slab and (fury or bool(ap.get("waves", false))):     # les ondes et la lave courent au sol
					_spawn_wave(1.0)
					_spawn_wave(-1.0)
				if fury and not on_slab:
					_spawn_lava(global_position.x)
				_play_once("land")
				_shake(8.0, 0.3)
				AudioSynth.play(self, AudioSynth.make_quake_sfx(), 1.0, -3.0)
				_clear_marker()
				hops_left -= 1
				if hops_left > 0:
					quick_hop = true
					step = 0
					t = 0.0
				else:
					_finish(1.3)

## Éboulis : il arrache des pierres, les lance, puis elles retombent sur des marques.
func _atk_rocks(delta: float, player: Node2D) -> void:
	t += delta
	tint = Color(0.75, 0.6, 0.45)
	var count := 3 + phase
	if step == 0:
		if t >= 0.42:            # ses bras partent vers le haut : les pierres s'envolent
			for i in count:
				_throw_rock_up(i, count)
			_shake(3.0, 0.15)
			step = 1
		return
	if t < 0.95:
		return
	for i in count:
		var x := player.global_position.x + (float(i) - float(count - 1) * 0.5) * 110.0 + randf_range(-25.0, 25.0)
		_spawn_rock(Vector2(clampf(x, arena_min_x - 40.0, arena_max_x + 40.0), _ground_y()), 0.15 * i, _damage_mult())
	_finish(1.0)

## Frappe au sol : poings levés, puis une onde de choc court sur le pont. Il faut la sauter.
## speed : vitesse de l'onde ; both : dans les deux sens ; repeat : nombre de frappes.
func _atk_quake(delta: float, player: Node2D) -> void:
	t += delta
	if step == 0:
		if t <= delta:
			_face(player)
		tint = Color(1.0, 0.5, 0.3).lerp(gem_tint, 0.4)
		if t >= (0.6 if repeats_left == int(ap.get("repeat", 1)) else 0.45):
			_next()
	else:
		var ground := Vector2(global_position.x + facing * 60.0, _ground_y())
		_spawn_impact(ground, 95.0)
		_shake(7.0, 0.3)
		AudioSynth.play(self, AudioSynth.make_quake_sfx(), 0.9, -3.0)
		var speed := float(ap.get("speed", 380.0))
		_spawn_wave(facing, speed)
		if fury or phase >= 2 or bool(ap.get("both", false)):
			_spawn_wave(-facing, speed)
		if fury:
			_spawn_lava(ground.x)
		_play_once("slam")
		repeats_left -= 1
		if repeats_left > 0:
			step = 0
			t = 0.0
		else:
			_finish(1.1)

## Cri : invoque des petites gargouilles.
func _atk_cry(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = Color(0.8, 0.5, 1.0)
	if t >= 0.7:
		cries_left -= 1
		_spawn_ring(global_position + Vector2(0, -20), 240.0, Color(0.8, 0.45, 1.0))
		_shake(7.0, 0.4)
		minion_requested.emit()
		AudioSynth.play(self, AudioSynth.make_roar_sfx(), 1.15, -3.0)
		_finish(0.8)

## Passage en fureur : il rugit, intouchable, récupère de la vie et se couvre de lave.
func _atk_fury(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = Color(1.0, 0.35, 0.25)
	if step == 0 and t >= 0.5:
		step = 1
		fury = true
		var heal_part := 0.30 if has_passive("fury_heal") else FURY_HEAL   # Régénération niveau 2 : +30 %
		health = mini(max_health, health + int(ceil(max_health * heal_part)))
		sprite_material.set_shader_parameter("fury", 1.0)
		_spawn_ring(global_position, 260.0, Color(1.0, 0.3, 0.2))
		_spawn_wave(1.0)
		_spawn_wave(-1.0)
		_shake(12.0, 0.6)
		sfx.play()
		AudioSynth.play(self, AudioSynth.make_roar_sfx(), 0.75, 0.0)
		fury_started.emit()
	if t >= 1.3:
		state = State.IDLE
		idle_timer = 0.5
		tint = STONE

## Renaissance (Régénération niveau 3) : il se relève une fois avec 15 % de sa vie.
func _atk_revive(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = Color(1.3, 1.3, 1.2)
	if step == 0 and t >= 0.6:
		step = 1
		health = maxi(1, int(ceil(max_health * 0.15)))
		_spawn_ring(global_position, 260.0, Color(1, 1, 0.85))
		_shake(8.0, 0.4)
		AudioSynth.play(self, AudioSynth.make_growl_sfx(), 0.85, -1.0)
	if t >= 1.3:
		state = State.IDLE
		idle_timer = 0.6
		tint = STONE

# ================================================================ capacités des gemmes

## Garde (Réflexion) : tes tirs sont renvoyés tant que le bouclier est là.
## counter : s'il est touché, il charge aussitôt. burst : le bouclier éclate en tirs.
func _atk_guard(delta: float, player: Node2D) -> void:
	t += delta
	guarding = true
	shield.visible = true
	var counter := bool(ap.get("counter", false))
	shield.modulate = Color(1.0, 0.9, 0.3, 0.85) if counter else Color(1.0, 0.35, 0.35, 0.85)
	tint = Color(1.0, 0.85, 0.4) if counter else Color(1.0, 0.45, 0.45)
	if t >= float(ap.get("duration", 1.5)):
		var burst := int(ap.get("burst", 0))
		if burst > 0:
			for i in burst:
				_fire(Vector2.RIGHT.rotated(-PI * float(i) / float(burst - 1)))
			_shake(5.0, 0.2)
			_face(player)
		_finish(0.9)

## Salve (Tir croisé / Réflexion) : boules de feu.
## count : par salve ; bursts : nombre de salves ; bounces : rebonds sur les murs ; flat : tir à l'horizontale.
func _atk_volley(delta: float, player: Node2D) -> void:
	t += delta
	tint = Color(1.0, 0.6, 0.2).lerp(gem_tint, 0.4)
	if t < (0.5 if step == 0 else 0.35):
		return
	_face(player)
	var count := int(ap.get("count", 3))
	var dir := (player.global_position - global_position).normalized()
	if bool(ap.get("flat", false)):
		dir = Vector2(facing, 0.0)
	for i in count:
		_fire(dir.rotated((float(i) - float(count - 1) * 0.5) * 0.22), ap)
	_play_once("spit")
	bursts_left -= 1
	if bursts_left > 0:
		step = 1
		t = 0.0
	else:
		_finish(0.9)

## Charge (Dash / Accélération) : il recule, puis fonce. charges : nombre ; windup : temps d'élan.
func _atk_charge(delta: float, player: Node2D) -> void:
	t += delta
	match step:
		0:
			if t <= delta:
				_face(player)
				charge_hit = false
			tint = Color(0.72, 0.45, 1.0).lerp(gem_tint, 0.5)
			velocity.x = -facing * 40.0
			if t >= float(ap.get("windup", 0.63)):
				_next()
		1:
			velocity.x = facing * 720.0
			dust_timer -= delta
			if dust_timer <= 0.0:
				dust_timer = 0.1
				PixelFx.spawn(get_parent(), "impact_small", global_position + Vector2(-facing * 30.0, BODY_SIZE.y * 0.5 - PixelFx.size_of("impact_small").y * 0.5), Color(0.9, 0.86, 0.78, 0.8))
			var d := player.global_position - global_position
			if not charge_hit and absf(d.x) <= 62.0 and absf(d.y) <= 80.0:
				charge_hit = true
				_hurt_player(player, 1, 680.0, -340.0, 0.36)
			if t >= 0.7 or is_on_wall() or global_position.x <= arena_min_x + 2.0 or global_position.x >= arena_max_x - 2.0:
				velocity.x = 0.0
				charges_left -= 1
				if charges_left > 0:
					step = 0
					t = 0.15
					_face(player)
					charge_hit = false
				else:
					_finish(1.2)

## Arrêt du temps (Temps) : il te ralentit quelques secondes.
func _atk_chrono(delta: float, player: Node2D) -> void:
	t += delta
	tint = Color(0.25, 0.92, 0.82)
	if t >= 0.5:
		var o := gem_opt(POWER_IDS.TIME)
		if player.has_method("apply_external_slow"):
			player.apply_external_slow(maxf(0.35, float(o.get("slow", 0.4))), maxf(3.0, float(o.get("duration", 5.0)) * GEM_FACTOR))
		_spawn_ring(global_position, 260.0, Color(0.25, 0.92, 0.82, 0.7))
		_finish(0.5)

## Bulle de lenteur (Temps) : une zone où tu avances au ralenti.
func _atk_bubble(delta: float, player: Node2D) -> void:
	t += delta
	tint = gem_tint
	if t >= 0.5:
		var px := player.global_position.x
		match randi() % 3:
			0:   # une grosse bulle
				_spawn_bubble(px, 105.0, 0.5, 5.5, false)
			1:   # deux petites bulles
				_spawn_bubble(px - 95.0, 60.0, 0.5, 5.5, false)
				_spawn_bubble(px + 95.0, 60.0, 0.5, 5.5, false)
			2:   # trois pièges : minuscules, ils grandissent si tu t'approches (70 % de ralenti, 3 s)
				for offset in [-170.0, 20.0, 190.0]:
					_spawn_bubble(px + offset + randf_range(-30.0, 30.0), 80.0, 0.7, 3.0, true)
		_play_once("spit")
		_finish(0.7)

func _spawn_bubble(x: float, radius: float, slow: float, life: float, mine: bool) -> void:
	var zone := SlowZone.new()
	zone.radius = radius
	zone.slow = slow
	zone.life = life
	zone.mine = mine
	get_parent().add_child(zone)
	zone.global_position = Vector2(clampf(x, arena_min_x - 20.0, arena_max_x + 20.0), _ground_y() - (22.0 if mine else minf(50.0, radius * 0.6)))

## Sandevistan du boss (Temps) : le temps ralentit pour tout le monde sauf lui, et il continue d'attaquer.
func _atk_sande(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = gem_tint
	if t >= 0.5:
		sande_timer = float(ap.get("duration", 5.0))
		SandevistanTime.set_slow("boss", float(ap.get("slow", 0.2)))
		_spawn_ring(global_position, 260.0, gem_tint)
		_shake(5.0, 0.3)
		sfx.play()
		state = State.IDLE      # pas de temps mort : il enchaîne
		idle_timer = 0.35
		tint = STONE

func _end_sande() -> void:
	sande_timer = 0.0
	SandevistanTime.clear_slow("boss")

## Pierre lancée sur un joueur perché (attaque de base, seulement quand il est en hauteur).
func _atk_hurl(delta: float, player: Node2D) -> void:
	t += delta
	tint = Color(0.75, 0.6, 0.45)
	if step == 0:
		if t <= delta:
			_face(player)
		if t >= 0.45:
			_fire((player.global_position - global_position).normalized(), {"speed": 1.15})
			_next()
	elif t >= 0.3:
		_finish(0.8)

## Écho (Temps) : il rejoue aussitôt sa dernière attaque.
func _atk_echo(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = gem_tint
	if t >= 0.35:
		_spawn_ring(global_position, 120.0, gem_tint)
		if prev_entry.is_empty():
			_finish(0.6)
		else:
			_start(String(prev_entry["fn"]), prev_entry.get("p", {}), "temps_echo", int(prev_entry.get("gem", -1)))

## Rafale d'ailes (Impulsion) : il te repousse vers le mur, puis envoie une onde.
func _atk_gust(delta: float, player: Node2D) -> void:
	t += delta
	tint = gem_tint
	if step == 0:
		if t <= delta:
			_face(player)
		if t >= 0.5:
			_next()
	else:
		if player.has_method("push"):
			player.push(facing * 330.0, 0.12)
		dust_timer -= delta
		if dust_timer <= 0.0:
			dust_timer = 0.14
			PixelFx.spawn(get_parent(), "impact_small", Vector2(global_position.x + facing * randf_range(60.0, 260.0), _ground_y() - PixelFx.size_of("impact_small").y * 0.5), Color(1, 1, 1, 0.7), facing < 0.0)
		if t >= 1.0:
			_spawn_wave(facing)
			_finish(0.9)

## Survol (Impulsion) : il traverse l'arène en volant et lâche des pierres.
func _atk_strafe(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = gem_tint
	var ground := floor_y if floor_y != 0.0 else global_position.y
	var middle := (arena_min_x + arena_max_x) * 0.5
	match step:
		0:
			if t >= 0.4:
				flying = true
				fly_from = global_position
				var start_left := global_position.x < middle
				fly_to = Vector2(arena_max_x if start_left else arena_min_x, ground - 235.0)
				facing = 1.0 if start_left else -1.0
				_next()
		1:
			var k := clampf(t / 0.45, 0.0, 1.0)
			global_position.y = lerpf(fly_from.y, ground - 235.0, sin(k * PI * 0.5))
			if k >= 1.0:
				fly_from = global_position
				_next()
		2:
			var k2 := clampf(t / 1.7, 0.0, 1.0)
			global_position.x = lerpf(fly_from.x, fly_to.x, k2)
			drop_timer -= delta
			if drop_timer <= 0.0:
				drop_timer = 0.3
				_spawn_rock(Vector2(global_position.x, _ground_y()), 0.0, _damage_mult())
			if k2 >= 1.0:
				fly_from = global_position
				_next()
		3:
			var k3 := clampf(t / 0.3, 0.0, 1.0)
			global_position.y = lerpf(fly_from.y, ground, k3 * k3)
			if k3 >= 1.0:
				flying = false
				velocity = Vector2.ZERO
				_spawn_impact(Vector2(global_position.x, _ground_y()), 95.0)
				_shake(6.0, 0.25)
				_play_once("land")
				_finish(1.3)

## Tourbillon (Tir croisé) : boules de feu tout autour de lui.
func _atk_nova(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = gem_tint
	if t >= 0.6:
		for i in 9:
			_fire(Vector2.RIGHT.rotated(-PI * float(i) / 8.0))
		_shake(5.0, 0.2)
		_finish(1.0)

## Tirs croisés (Tir croisé) : des boules de feu rasent le sol depuis les deux murs. Il faut les sauter.
func _atk_crossfire(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = gem_tint
	if step == 0:
		if t >= 0.5:
			for i in 4:
				var from_left := i % 2 == 0
				var x := arena_min_x - 30.0 if from_left else arena_max_x + 30.0
				var at := Vector2(x, _ground_y() - 22.0)
				_after(0.55 * i, _warn_at.bind(Vector2(x + (40.0 if from_left else -40.0), _ground_y()), 28.0, 0.5))
				_after(0.5 + 0.55 * i, _fire_from.bind(at, Vector2(1.0 if from_left else -1.0, 0.0), 1.15))
			_next()
	elif t >= 2.6:
		_finish(0.8)

## Rocher (Écrasement) : il lance un gros rocher qui rebondit sur le pont.
func _atk_boulder(delta: float, player: Node2D) -> void:
	t += delta
	tint = gem_tint
	if step == 0:
		if t <= delta:
			_face(player)
		if t >= 0.5:
			var rock := Boulder.new()
			rock.direction = facing
			rock.damage = _damage_mult()
			rock.min_x = arena_min_x - 70.0
			rock.max_x = arena_max_x + 70.0
			get_parent().add_child(rock)
			rock.global_position = Vector2(global_position.x + facing * 50.0, _ground_y())
			_shake(4.0, 0.2)
			_next()
	elif t >= 0.5:
		_finish(0.9)

## Météore (Écrasement) : un rocher géant tombe là où tu étais, avec des ondes de choc.
func _atk_meteor(delta: float, player: Node2D) -> void:
	t += delta
	tint = gem_tint
	if step == 0:
		if t >= 0.42:
			for i in 3:
				_throw_rock_up(i, 3)
			_spawn_meteor(Vector2(clampf(player.global_position.x, arena_min_x, arena_max_x), _ground_y()))
			_next()
	elif t >= 1.9:
		_finish(0.9)

## Lame (Dash) : une lame file au ras du sol, très vite.
func _atk_blade(delta: float, player: Node2D) -> void:
	t += delta
	tint = gem_tint
	if step == 0:
		if t <= delta:
			_face(player)
		if t >= 0.45:
			PixelFx.spawn(get_parent(), "slash", global_position + Vector2(facing * 78.0, 20.0), gem_tint.lightened(0.4), facing < 0.0)
			_spawn_wave(facing, 780.0, gem_tint.lightened(0.3))
			_play_once("claw_hit")
			_finish(0.8)

## Soin (Régénération) : il se met à genoux et se soigne. Trois coups l'interrompent.
func _atk_mend(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = Color(1.25, 1.25, 1.1)
	mend_tick -= delta
	if mend_tick <= 0.0:
		mend_tick = 0.4
		health = mini(max_health, health + maxi(1, int(round(max_health * 0.03))))
		_spawn_ring(global_position + Vector2(0, 10), 60.0, Color(1, 1, 0.8, 0.8))
	if mend_hits >= 3:
		_shake(4.0, 0.2)
		_finish(1.6)   # interrompu : longue récupération
	elif t >= 2.6:
		_finish(0.6)

## Cristaux (Régénération) : il frappe le sol, et des piques de cristal jaillissent dans deux zones au hasard
## (4 à 7 piques par zone, trois hauteurs). Le sol se fend et s'éclaire d'abord : il y a le temps de s'écarter.
func _atk_crystals(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = gem_tint
	if t >= 0.6:
		_play_once("slam")
		_shake(4.0, 0.2)
		var spikes := CrystalSpikes.new()
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		spikes.zones = CrystalSpikes.plan(rng, arena_min_x - 20.0, arena_max_x + 20.0)
		spikes.damage = _damage_mult()
		get_parent().add_child(spikes)
		spikes.global_position = Vector2(0.0, _ground_y())
		_finish(0.8)

## Orbe maudit (Corruption) : un orbe lent qui te suit.
func _atk_orb(delta: float, player: Node2D) -> void:
	t += delta
	tint = gem_tint
	if t >= 0.5:
		_face(player)
		_fire((player.global_position - global_position).normalized(), {"speed": 0.42, "homing": 1.7, "life": 5.0, "fx": "orb"})
		_play_once("spit")
		_finish(0.9)

## Flaques maudites (Corruption) : trois flaques apparaissent sous tes pieds, l'une après l'autre.
func _atk_pools(delta: float, _player_node: Node2D) -> void:
	t += delta
	tint = gem_tint
	if step == 0:
		if t >= 0.6:
			_spawn_impact(Vector2(global_position.x + facing * 60.0, _ground_y()), 95.0)
			_shake(5.0, 0.2)
			_play_once("slam")
			for i in 3:
				_after(0.45 * i, _pool_under_player)
			_next()
	elif t >= 1.2:
		_finish(0.9)

func _pool_under_player() -> void:
	var player := _player()
	if player != null and state != State.DEAD:
		_spawn_lava(player.global_position.x, Color(0.8, 0.35, 1.0))

## Ordre aux sbires. Sans sbire dans l'arène, l'ordre est gaspillé.
func _atk_minions(delta: float, player: Node2D) -> void:
	t += delta
	tint = gem_tint
	if t < 0.6:
		return
	var targets := _minions()
	_spawn_ring(global_position + Vector2(0, -20), 150.0, gem_tint)
	if targets.is_empty():
		_finish(1.5)   # gaspillé : il reste à découvert plus longtemps
		return
	var order := String(ap.get("order", ""))
	for i in targets.size():
		var m: Node2D = targets[i]
		PixelFx.spawn(get_parent(), "ring_small", m.global_position, gem_tint)
		match order:
			"haste":      # Temps : 70 % de chance chacun d'un sandevistan qui l'accélère de 30 % pendant 5 s
				if not m.has_meta("boss_haste") and randf() < 0.7:
					m.set_meta("boss_haste", true)
					var old_speed := float(m.get("speed"))
					var old_chase := float(m.get("chase_speed"))
					m.set("speed", old_speed * 1.3)
					m.set("chase_speed", old_chase * 1.3)
					m.modulate = Color(0.6, 1.2, 1.15)
					_after(5.0, _minion_haste_end.bind(m, old_speed, old_chase))
			"leap":       # Impulsion : ils bondissent sur toi
				m.set("velocity", Vector2(signf(player.global_position.x - m.global_position.x) * 240.0, -540.0))
			"shield":     # Réflexion : un bouclier qui bloque un coup
				m.set_meta("boss_shield", 1)
				m.modulate = Color(1.35, 0.75, 0.75)
			"fire":       # Tir croisé : chacun tire
				_fire_from(m.global_position + Vector2(0, -8), (player.global_position - m.global_position).normalized(), 0.9)
			"rush":       # Accélération : ils foncent au contact
				var side := signf(m.global_position.x - player.global_position.x)
				var tw := m.create_tween()
				tw.tween_property(m, "global_position:x", player.global_position.x + (side if side != 0.0 else 1.0) * 40.0, 0.32).set_delay(0.25)
			"stomp":      # Écrasement : ils sautent et retombent lourdement
				m.set("velocity", Vector2(signf(player.global_position.x - m.global_position.x) * 200.0, -660.0))
				_after(1.15, _minion_slam.bind(m))
			"teleport":   # Dash : ils apparaissent autour de toi
				var offset := 75.0 if i % 2 == 0 else -75.0
				m.global_position.x = clampf(player.global_position.x + offset, arena_min_x - 60.0, arena_max_x + 60.0)
				PixelFx.spawn(get_parent(), "ring_small", m.global_position, gem_tint)
			"absorb":     # Régénération : il les absorbe pour se soigner
				health = mini(max_health, health + maxi(1, int(round(max_health * 0.08))))
				m.queue_free()
			"explode":    # Corruption : ils explosent
				_warn_at(Vector2(m.global_position.x, _ground_y()), 95.0, 0.9)
				m.modulate = Color(1.4, 0.4, 0.8)
				_after(0.9, _minion_explode.bind(m))
	_shake(4.0, 0.2)
	_finish(0.9)

func _minion_haste_end(m: Variant, old_speed: float, old_chase: float) -> void:
	if not is_instance_valid(m):
		return
	(m as Node).set("speed", old_speed)
	(m as Node).set("chase_speed", old_chase)
	(m as Node).remove_meta("boss_haste")
	(m as CanvasItem).modulate = Color(1, 1, 1)

func _minion_slam(m: Variant) -> void:
	if not is_instance_valid(m) or state == State.DEAD:
		return
	var at := Vector2((m as Node2D).global_position.x, _ground_y())
	_spawn_impact(at, 60.0)
	var player := _player()
	if player != null and absf(player.global_position.x - at.x) <= 62.0 and player.global_position.y > at.y - 70.0:
		_hurt_player(player, 1)

func _minion_explode(m: Variant) -> void:
	if not is_instance_valid(m) or state == State.DEAD:
		return
	var at: Vector2 = (m as Node2D).global_position
	_spawn_impact(Vector2(at.x, _ground_y()), 95.0)
	_spawn_ring(at, 100.0, Color(1.0, 0.3, 0.6))
	var player := _player()
	if player != null and player.global_position.distance_to(at) <= 100.0:
		_hurt_player(player, 1)
	(m as Node).queue_free()

# ================================================================ outils

func _shake(strength: float, duration: float) -> void:
	var player := _player()
	if player != null and player.has_method("shake_camera"):
		player.shake_camera(strength, duration)

## Chiffre de dégâts qui s'envole.
func _spawn_damage_number(amount: int, strong: bool) -> void:
	var label := Label.new()
	label.text = str(amount)
	label.add_theme_font_override("font", UIThemeBuilder.make_menu_title_font())
	label.add_theme_font_size_override("font_size", 16 if strong else 11)
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3) if strong else Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	label.z_index = 60
	label.position = global_position + Vector2(randf_range(-30.0, 20.0), -90.0)
	get_parent().add_child(label)
	var tw := label.create_tween()
	tw.parallel().tween_property(label, "position:y", label.position.y - 46.0, 0.6).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(label, "modulate:a", 0.0, 0.6).set_ease(Tween.EASE_IN)
	tw.tween_callback(label.queue_free)

## Boule de feu depuis sa gueule. Réglages : speed, bounces, homing, life, fx.
func _fire(dir: Vector2, params: Dictionary = {}) -> void:
	_fire_from(global_position + Vector2(52.0 * signf(dir.x), -24.0), dir, float(params.get("speed", 1.0)), params)

## Projectile ennemi habillé d'un sprite animé, tiré depuis un point.
func _fire_from(at: Vector2, dir: Vector2, speed_mult: float = 1.0, params: Dictionary = {}) -> void:
	var parent := get_parent()
	if parent == null or parent.is_queued_for_deletion() or state == State.DEAD:
		return
	var proj := PROJECTILE_SCENE.instantiate()
	proj.direction = dir.normalized()
	proj.damage = _damage_mult()
	proj.speed *= speed_mult
	proj.life_time = float(params.get("life", 3.2))
	proj.homing = float(params.get("homing", 0.0))
	proj.wall_bounces = int(params.get("bounces", 0))
	proj.wall_min_x = arena_min_x - 24.0
	proj.wall_max_x = arena_max_x + 24.0
	proj.fx_name = String(params.get("fx", "fireball"))
	parent.add_child(proj)
	proj.global_position = at

## Anneau d'énergie (réveil, changement de phase, ordres, soins).
func _spawn_ring(at: Vector2, radius: float, color: Color) -> void:
	var fx_name := "ring_small" if radius < 75.0 else ("ring_medium" if radius < 170.0 else "ring_large")
	PixelFx.spawn(get_parent(), fx_name, at, color)

## Choc au sol : nuages de poussière qui s'écartent.
func _spawn_impact(ground_at: Vector2, radius: float) -> void:
	var fx_name := "impact_large" if radius > 110.0 else "impact_small"
	PixelFx.spawn(get_parent(), fx_name, ground_at - Vector2(0, PixelFx.size_of(fx_name).y * 0.5), Color(0.92, 0.88, 0.8))

func _show_marker(at: Vector2, radius: float) -> void:
	_clear_marker()
	marker = _make_warning(radius)
	get_parent().add_child(marker)
	marker.global_position = at

func _clear_marker() -> void:
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	marker = null

## Marque rouge au sol qui annonce où une attaque va tomber.
static func _make_warning(radius: float) -> Sprite2D:
	var fx_name := "warning_small" if radius < 60.0 else ("warning_medium" if radius < 125.0 else "warning_large")
	var warning := PixelFx.make(fx_name, Color(0.95, 0.32, 0.26, 0.42))
	warning.z_index = 5
	warning.add_to_group("boss_marker")
	return warning

## Marque au sol temporaire (tirs croisés, explosion de sbire).
func _warn_at(ground_at: Vector2, radius: float, duration: float) -> void:
	var parent := get_parent()
	if parent == null or parent.is_queued_for_deletion() or state == State.DEAD:
		return
	var warning := _make_warning(radius)
	parent.add_child(warning)
	warning.global_position = ground_at
	var tw := warning.create_tween()
	tw.tween_interval(duration)
	tw.tween_callback(warning.queue_free)

## Onde de choc qui court au sol dans une direction.
func _spawn_wave(dir: float, speed: float = 380.0, color: Color = Color(0.86, 0.82, 0.74)) -> void:
	var parent := get_parent()
	if parent == null or parent.is_queued_for_deletion():
		return
	var wave := GroundWave.new()
	wave.direction = dir
	wave.speed = speed
	wave.damage = _damage_mult()
	wave.min_x = arena_min_x - 70.0
	wave.max_x = arena_max_x + 70.0
	wave.tint = Color(1.0, 0.62, 0.4) if fury else color
	parent.add_child(wave)
	wave.global_position = Vector2(global_position.x + dir * 55.0, _ground_y())

## Flaque de lave : zone à éviter pendant quelques secondes.
func _spawn_lava(x: float, color: Color = Color(1, 1, 1)) -> void:
	var parent := get_parent()
	if parent == null or parent.is_queued_for_deletion():
		return
	var lava := LavaPatch.new()
	lava.damage = _damage_mult()
	lava.tint = color
	parent.add_child(lava)
	lava.global_position = Vector2(clampf(x, arena_min_x - 20.0, arena_max_x + 20.0), _ground_y())

## Pierre lancée vers le ciel depuis ses mains (elle retombera sur une marque).
func _throw_rock_up(index: int, count: int) -> void:
	var rock := Sprite2D.new()
	rock.texture = load("res://img/fx/rock.png")
	rock.hframes = 3
	rock.frame = index % 3
	rock.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
	rock.z_index = 20
	get_parent().add_child(rock)
	rock.global_position = global_position + Vector2(facing * 20.0 + (index - (count - 1) * 0.5) * 22.0, -BODY_SIZE.y * 0.6)
	var target := rock.global_position + Vector2((index - (count - 1) * 0.5) * 90.0, -720.0)
	var tw := rock.create_tween()
	tw.tween_property(rock, "global_position", target, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(rock, "rotation", randf_range(-5.0, 5.0), 0.45)
	tw.tween_callback(rock.queue_free)

## Pierre qui tombe après un délai (marque au sol d'abord). Ne dépend plus du boss une fois lancée.
func _spawn_rock(ground_pos: Vector2, delay: float, damage: int) -> void:
	var parent := get_parent()
	var shadow := _make_warning(34.0)
	shadow.modulate.a = 0.0
	parent.add_child(shadow)
	shadow.global_position = ground_pos
	var rock := Sprite2D.new()
	rock.texture = load("res://img/fx/rock.png")
	rock.hframes = 3
	rock.frame = randi() % 3
	rock.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
	rock.z_index = 20
	parent.add_child(rock)
	var start := ground_pos + Vector2(0, -620.0)
	var end := ground_pos + Vector2(0, -20.0)
	rock.global_position = start
	var hit := [false]        # une seule touche par pierre
	var last_y := [start.y]
	var tw := rock.create_tween()
	tw.tween_property(shadow, "modulate:a", 0.42, 0.2).set_delay(delay)
	tw.tween_interval(0.55)
	# La pierre blesse dès qu'elle touche le joueur pendant sa chute : au sol, en l'air ou perché sur une plateforme.
	tw.tween_method(func(k: float) -> void:
		rock.global_position = start.lerp(end, k * k)
		var player := rock.get_tree().get_first_node_in_group("player") as Node2D
		if not hit[0] and FallHit.sweep(player, ground_pos.x, ROCK_HIT_HALF, last_y[0], rock.global_position.y):
			hit[0] = true
			player.take_damage(damage, ground_pos.x)
		last_y[0] = rock.global_position.y
	, 0.0, 1.0, 0.32)
	tw.parallel().tween_property(rock, "rotation", 2.5, 0.32)
	tw.tween_callback(func() -> void:
		var player := rock.get_tree().get_first_node_in_group("player") as Node2D
		# À l'impact, toute la marque au sol compte.
		if not hit[0] and player != null and absf(player.global_position.x - ground_pos.x) <= 44.0 and player.global_position.y > ground_pos.y - 60.0 and player.has_method("take_damage") and player.is_physics_processing():
			hit[0] = true
			player.take_damage(damage, ground_pos.x)
		shadow.queue_free()
		# La pierre éclate en morceaux.
		var burst := PixelFx.spawn(rock.get_parent(), "rock_break", ground_pos)
		if burst != null:
			burst.position.y -= PixelFx.size_of("rock_break").y * 0.5
		rock.queue_free()
	)

## Rocher géant : grande marque, chute, puis ondes de choc des deux côtés.
func _spawn_meteor(ground_pos: Vector2) -> void:
	var parent := get_parent()
	var shadow := _make_warning(150.0)
	parent.add_child(shadow)
	shadow.global_position = ground_pos
	var rock := Sprite2D.new()
	rock.texture = load("res://img/fx/boulder.png")
	rock.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL) * 1.6
	rock.z_index = 20
	parent.add_child(rock)
	rock.global_position = ground_pos + Vector2(0, -700.0)
	var damage := _damage_mult()
	var min_x := arena_min_x - 70.0
	var max_x := arena_max_x + 70.0
	var start := rock.global_position
	var end := ground_pos + Vector2(0, -40.0)
	var hit := [false]        # une seule touche
	var last_y := [start.y]
	var crush := func(player: Node2D) -> void:
		hit[0] = true
		player.take_damage(damage, ground_pos.x)
		if player.has_method("apply_knockback"):
			var side := signf(player.global_position.x - ground_pos.x)
			player.apply_knockback(side if side != 0.0 else 1.0, 760.0, -420.0, 0.4)
	var tw := rock.create_tween()
	tw.tween_interval(1.1)
	# Le rocher écrase le joueur dès qu'il le touche pendant sa chute, même en plein saut.
	tw.tween_method(func(k: float) -> void:
		rock.global_position = start.lerp(end, k * k)
		var player := rock.get_tree().get_first_node_in_group("player") as Node2D
		if not hit[0] and FallHit.sweep(player, ground_pos.x, METEOR_HIT_HALF, last_y[0], rock.global_position.y):
			crush.call(player)
		last_y[0] = rock.global_position.y
	, 0.0, 1.0, 0.3)
	tw.parallel().tween_property(rock, "rotation", 3.0, 0.3)
	tw.tween_callback(func() -> void:
		var level := rock.get_parent()
		var player := rock.get_tree().get_first_node_in_group("player") as Node2D
		if not hit[0] and player != null and absf(player.global_position.x - ground_pos.x) <= 120.0 and player.global_position.y > ground_pos.y - 130.0 and player.has_method("take_damage") and player.is_physics_processing():
			crush.call(player)
		if player != null and player.has_method("shake_camera"):
			player.shake_camera(11.0, 0.45)
		shadow.queue_free()
		var burst := PixelFx.spawn(level, "impact_large", ground_pos, Color(0.92, 0.88, 0.8))
		if burst != null:
			burst.position.y -= PixelFx.size_of("impact_large").y * 0.5
		for dir in [-1.0, 1.0]:
			var wave := GroundWave.new()
			wave.direction = dir
			wave.damage = damage
			wave.min_x = min_x
			wave.max_x = max_x
			level.add_child(wave)
			wave.global_position = ground_pos + Vector2(dir * 60.0, 0)
		rock.queue_free()
	)

# ================================================================ dégâts

func apply_hit(_power_id: int, force_kill: bool = false) -> bool:
	if state == State.SLEEP or state == State.DEAD:
		return false
	if state == State.ATTACK and (attack == "fury" or attack == "revive"):
		return false # intouchable pendant qu'il entre en fureur / renaît
	if guarding:
		if bool(ap.get("counter", false)):
			# Contre : il encaisse sans dégât et charge aussitôt.
			guarding = false
			shield.visible = false
			_start("charge", {"charges": 1, "windup": 0.28}, "ref_contre", POWER_IDS.RED_MIGHT)
			return false
		# Réflexion : le coup est renvoyé.
		if guard_shot_timer <= 0.0:
			guard_shot_timer = 0.3
			var player := _player()
			if player != null:
				_fire((player.global_position - global_position).normalized())
		return false
	var damage := 3 if force_kill else 1
	if state == State.RECOVER:
		damage *= 2
	if state == State.ATTACK and attack == "mend":
		mend_hits += 1
	health -= damage
	hit_flash = 0.14
	PixelFx.spawn(get_parent(), "spark", global_position + Vector2(randf_range(-24.0, 24.0), randf_range(-40.0, 10.0)), Color(1.0, 0.9, 0.7))   # éclats de pierre
	_spawn_damage_number(damage, state == State.RECOVER)
	var new_phase := 0
	if health <= int(max_health * 0.33):
		new_phase = 2
	elif health <= int(max_health * 0.66):
		new_phase = 1
	if new_phase > phase:
		phase = new_phase
		cries_left = 1
		if health > 0:
			_spawn_ring(global_position, 200.0, Color(1.0, 0.3, 0.2, 0.85))
			_shake(7.0, 0.35)
			phase_changed.emit(phase)
	if health <= 0:
		# Régénération niveau 3 : il renaît une fois.
		if has_passive("revive") and not revived:
			revived = true
			health = 1
			_interrupt("revive")
			return false
		_die()
		return true
	if not fury and health <= int(max_health * FURY_THRESHOLD):
		_interrupt("fury")
	return false

## Soin reçu d'un cristal.
func heal(amount: int) -> void:
	if state != State.DEAD:
		health = mini(max_health, health + amount)
		_spawn_ring(global_position, 120.0, Color(0.8, 1.0, 1.0))

## Coupe l'attaque en cours pour une transition (fureur, renaissance).
func _interrupt(transition: String) -> void:
	flying = false
	guarding = false
	shield.visible = false
	_clear_marker()
	once_anim = ""
	attack = transition
	ap = {}
	last_attack = transition
	state = State.ATTACK
	step = 0
	t = 0.0
	velocity.x = 0.0

func _die() -> void:
	state = State.DEAD
	health = 0
	flying = false
	guarding = false
	shield.visible = false
	_clear_marker()
	remove_from_group("enemy")
	_end_sande()
	death_started.emit()
	# 1) Il vacille, tombe à genoux et s'effondre (animation « death »).
	once_anim = ""
	_play("death")
	# 2) Il éclate en morceaux.
	var tw := create_tween()
	tw.tween_interval(0.95)
	tw.tween_callback(_shatter)

func _shatter() -> void:
	var parent := get_parent()
	var ground := global_position + Vector2(facing * 40.0, BODY_SIZE.y * 0.5)
	var origin := ground + Vector2(0, -30)
	var shard_texture: Texture2D = load("res://img/fx/shard.png")
	for i in 30:
		var shard := Sprite2D.new()
		shard.texture = shard_texture
		shard.hframes = 4
		shard.frame = i % 4
		shard.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
		shard.z_index = 25
		parent.add_child(shard)
		shard.global_position = origin + Vector2(randf_range(-70, 70), randf_range(-30, 20))
		var angle := randf_range(-PI, 0.0)
		var target := shard.global_position + Vector2(cos(angle), sin(angle)) * randf_range(90.0, 280.0)
		var tw := shard.create_tween()
		tw.tween_property(shard, "global_position", target, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(shard, "rotation", randf_range(-6.0, 6.0), 0.9)
		tw.tween_property(shard, "global_position", Vector2(target.x, ground.y - 8.0), 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(shard, "modulate:a", 0.0, 0.5)
		tw.tween_callback(shard.queue_free)
	_spawn_impact(ground, 150.0)
	sprite.visible = false
	sfx.reparent(parent)
	sfx.finished.connect(sfx.queue_free)
	sfx.play()
	AudioSynth.play(parent, AudioSynth.make_growl_sfx(), 0.7, -1.0)
	AudioSynth.play(parent, AudioSynth.make_quake_sfx(), 0.8, 0.0)
	_shake(14.0, 0.7)
	boss_dying.emit(origin)
	queue_free()

func _exit_tree() -> void:
	_clear_marker() # pas de marque de plongeon oubliée au sol
	_end_sande()

# ================================================================ visuel

func _play(anim_name: String) -> void:
	if anim == anim_name:
		return
	anim = anim_name
	anim_t = 0.0
	sprite.texture = anim_textures[anim_name]
	sprite.hframes = int(Anims.ANIMS[anim_name]["frames"])
	sprite.frame = 0

## Joue une animation une fois, en priorité sur celle de l'état (coup de griffe, atterrissage…).
func _play_once(anim_name: String) -> void:
	anim = ""
	_play(anim_name)
	once_anim = anim_name

func _spawn_ember() -> void:
	var parent := get_parent()
	if parent == null or parent.is_queued_for_deletion():
		return
	var ember := ColorRect.new()
	ember.size = Vector2(5, 5)
	ember.color = [Color(1.0, 0.55, 0.2), Color(1.0, 0.82, 0.4), Color(0.9, 0.25, 0.15)][randi() % 3]
	ember.z_index = 12
	ember.position = global_position + Vector2(randf_range(-45.0, 45.0), randf_range(-BODY_SIZE.y * 0.6, BODY_SIZE.y * 0.4))
	parent.add_child(ember)
	var tw := ember.create_tween()
	tw.parallel().tween_property(ember, "position", ember.position + Vector2(randf_range(-25.0, 25.0), randf_range(-110.0, -60.0)), 0.8)
	tw.parallel().tween_property(ember, "modulate:a", 0.0, 0.8)
	tw.tween_callback(ember.queue_free)

## Animation qui correspond à ce que fait le boss.
func _state_anim() -> String:
	match state:
		State.SLEEP:
			return "sleep"
		State.IDLE:
			return "walk" if absf(velocity.x) > 5.0 else "idle"
		State.RECOVER:
			return "recover"
		State.ATTACK:
			match attack:
				"claw":
					return "claw_ready"
				"dive":
					return ["jump_ready", "jump_up", "hover", "fall"][clampi(step, 0, 3)]
				"strafe":
					return ["jump_ready", "jump_up", "hover", "fall"][clampi(step, 0, 3)]
				"rocks", "boulder", "meteor", "hurl":
					return "throw"
				"quake", "pools":
					return "slam_ready"
				"cry", "chrono", "fury", "revive", "minions", "nova", "crossfire", "gust", "crystals", "echo", "sande":
					return "roar"
				"guard":
					return "guard"
				"volley", "orb", "bubble":
					return "inhale"
				"charge":
					return "charge_ready" if step == 0 else "charge"
				"blade":
					return "claw_ready"
				"mend":
					return "recover"
	return "idle"

func _update_visuals(delta: float) -> void:
	if state != State.DEAD:
		if once_anim != "":
			var once: Dictionary = Anims.ANIMS[once_anim]
			if anim_t * float(once["fps"]) >= float(once["frames"]):
				once_anim = ""
		if once_anim == "":
			_play(_state_anim())
	var info: Dictionary = Anims.ANIMS[anim]
	anim_t += delta
	var index := int(anim_t * float(info["fps"]))
	var count := int(info["frames"])
	sprite.frame = index % count if bool(info["loop"]) else mini(index, count - 1)
	sprite.scale = Vector2(BASE_SCALE.x * (1.0 if facing >= 0.0 else -1.0), BASE_SCALE.y)
	if state == State.DEAD:
		sprite.modulate = Color(1, 1, 1).lerp(Color(0.6, 0.6, 0.66), clampf(anim_t / 0.7, 0.0, 1.0))
		return
	# La couleur annonce l'attaque (jaune : plongeon, orange : griffe, couleur de la gemme pour ses capacités).
	var color := Color(1, 1, 1).lerp(tint, 0.32)
	if state == State.SLEEP:
		color = Color(0.62, 0.64, 0.72)
	elif state == State.RECOVER and once_anim == "":
		color = Color(1.25, 1.2, 1.05) if int(anim_time * 10.0) % 2 == 0 else Color(1, 1, 1)
	elif _raging():
		color = color.lerp(Color(0.7, 0.3, 0.9), 0.45)
	if sande_timer > 0.0:
		color = color.lerp(Color(0.55, 1.25, 1.2), 0.35 + 0.15 * sin(anim_time * 12.0))   # sandevistan : halo turquoise
	if fury:
		# Il rougeoie et des braises s'échappent de lui.
		color = color.lerp(Color(1.25, 0.72, 0.6), 0.4 + 0.15 * sin(anim_time * 9.0))
		fury_ember_timer -= delta
		if fury_ember_timer <= 0.0:
			fury_ember_timer = 0.12
			_spawn_ember()
	if hit_flash > 0.0:
		color = Color(1.8, 0.7, 0.7)
	sprite.modulate = color
