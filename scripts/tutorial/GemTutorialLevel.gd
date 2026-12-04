extends Node2D
## Tutoriel des Vitraux, proposé après le premier niveau : une prairie au crépuscule, des villages en feu
## au loin sous des gargouilles géantes. On y ramasse quatre vitraux, un à la fois :
##   Écrasement (on ouvre le menu, on l'équipe, on retombe sur une petite gargouille)
##   -> Dash (le coût et le budget, puis MAJ) -> Impulsion (trois vitraux à la fois, un mur à franchir en deux sauts)
##   -> Écrasement une seconde fois : il monte de niveau, on choisit son style -> une dernière vague.
## La vraie partie est mise de côté pendant ce temps (GameState.begin_gem_sandbox) : rien de ce qui est
## gagné ici n'est gardé. On ne meurt pas ici.

signal finished

const Tuto = preload("res://scripts/tutorial/TutorialLevel.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const GemData = preload("res://scripts/core/GemData.gd")
const GemChoiceUI = preload("res://scripts/ui/GemChoiceUI.gd")
const POWER_IDS = preload("res://scripts/powers/StainedGlassPower.gd").PowerId
const ENEMY_SCENE = preload("res://scenes/enemies/ShadowEnemy.tscn")
const KEY_FONT = preload("res://fonts/PressStart2P-Regular.ttf")
const FLOOR_TOP := 566.0
const LENGTH := 5300.0
const PX := 2.64
const BUDGET := 5                  # de quoi équiper les trois vitraux, même avec le style le plus cher
const SHARDS := [700.0, 1900.0, 3050.0, 3950.0]      # où attendent les quatre vitraux
const SHARD_GEMS := [POWER_IDS.YELLOW_TIME, POWER_IDS.VIOLET_SHADOW, POWER_IDS.BLUE_VISION, POWER_IDS.YELLOW_TIME]
const WALL_X := 3560.0
const WALL_SIZE := Vector2(26.0, 58.0)               # img/tuto2/mur.png : trop haut pour un seul saut
const SIGNS := [300.0, 1560.0, 2760.0, 4150.0]
const SLOW := 0.05
# Le temps ne s'arrête pour une bande qu'une fois la gargouille la plus proche à portée du geste présenté
# (écart horizontal centre à centre, avec une marge sous la portée réelle).
const STOMP_REACH := 170.0         # un saut file ~220 px (0,92 s à 240 px/s) : on retombe dessus
const DASH_REACH := 200.0          # le dash (90 px) : elles foncent sur toi, il passe à travers
const FIGHT_REACH := 220.0         # la dernière bande : à portée de saut

var player: Node2D
var equipment_ui: Node              # le menu des Vitraux (donné par Main)
var phase := 0                      # avance à chaque étape franchie (tests)
var gate_x := INF
var wave: Array = []
var shards: Array = []
var hints: Array = []
var dash_done := false
var explaining := false
var explain_skip := false
var explain_auto := 9.0
var overlay: CanvasLayer
var hud: CanvasLayer
var hearts: Array = []
var slots: Array = []
var cost_label: Label
var banner: Control
var banner_text: Control
var villages: Array = []
var sign_arrows: Array = []         # les panneaux des pancartes, dans l'ordre de SIGNS (ils pivotent autour du clou)
var stomp_kills := 0                # gargouilles tuées en leur retombant dessus
const RETRY_BEFORE_SIGN := 300.0    # « 5 m » à gauche de la pancarte qui se tourne : là où reviennent les gargouilles à écraser
var village_frames: Array = []
var time := 0.0

func _ready() -> void:
	add_to_group("gem_tutorial")
	if OS.has_environment("MENTCHIK_TEST"):
		explain_auto = 0.15
	_build_background()
	_build_ground()
	for data in [[1250.0, ["ESPACE"], "retombe sur elle"], [2450.0, ["MAJ"], "dash"], [WALL_X - 170.0, ["ESPACE", "ESPACE"], "saute encore en l'air"]]:
		var hint := Tuto.KeyHint.new()
		hint.position = Vector2(data[0], FLOOR_TOP - 300.0)
		hint.keys = data[1]
		hint.caption = data[2]
		hint.ink = Color(1.0, 0.93, 0.8)
		hint.z_index = -9
		add_child(hint)
		hints.append(hint)
	for i in SHARDS.size():
		shards.append(_add_shard(SHARDS[i], SHARD_GEMS[i]))
	overlay = Tuto.Overlay.new()
	add_child(overlay)
	_build_hud()
	GameState.powers_changed.connect(_refresh_slots)
	_refresh_slots()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func setup_for_player(target: Node2D) -> void:
	player = target
	player.locked_actions["sandevistan"] = true
	player.min_health = 1
	player.silent_kills = true
	player.hurt.connect(_on_player_hurt)
	var camera: Camera2D = player.get_node("Camera2D")
	camera.enabled = true
	camera.limit_left = -120
	camera.limit_top = 0
	camera.limit_right = int(LENGTH) + 120
	camera.limit_bottom = 720
	player.snap_camera()
	_run()

# ------------------------------------------------------------------ décor
func _build_background() -> void:
	var view := get_viewport_rect().size
	var parallax: ParallaxBackground = preload("res://scripts/fx/ZoomParallax.gd").new()
	parallax.set("floor_top", FLOOR_TOP)
	parallax.layer = -20
	add_child(parallax)
	var sky_layer := ParallaxLayer.new()
	sky_layer.motion_scale = Vector2.ZERO
	parallax.add_child(sky_layer)
	var sky := Sprite2D.new()
	sky.texture = load("res://img/tuto2/ciel.png")
	sky.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sky.centered = false
	var sky_scale := maxf(view.x / 320.0, view.y / 180.0)
	sky.scale = Vector2(sky_scale, sky_scale)
	sky_layer.add_child(sky)
	var embers := CPUParticles2D.new()                  # des braises montent devant le ciel
	embers.amount = 46
	embers.lifetime = 7.0
	embers.preprocess = 7.0
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	embers.emission_rect_extents = Vector2(view.x * 0.5, 30.0)
	embers.position = Vector2(view.x * 0.5, FLOOR_TOP - 20.0)
	embers.direction = Vector2(0.2, -1.0)
	embers.spread = 25.0
	embers.gravity = Vector2(6.0, -6.0)
	embers.initial_velocity_min = 22.0
	embers.initial_velocity_max = 60.0
	embers.scale_amount_min = 3.0
	embers.scale_amount_max = 4.0
	embers.color = Color(1.0, 0.62, 0.22, 0.9)
	sky_layer.add_child(embers)
	for data in [["geantes", 0.08, 150.0, 6.0], ["villages_1", 0.26, 96.0, 32.0]]:
		var layer := ParallaxLayer.new()
		layer.motion_scale = Vector2(data[1], 0.0)
		layer.motion_mirroring = Vector2(480.0 * 3.2, 0.0)
		parallax.add_child(layer)
		for i in 3:
			var strip := Sprite2D.new()
			strip.texture = load("res://img/tuto2/%s.png" % data[0])
			strip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			strip.centered = false
			strip.scale = Vector2(3.2, 3.2)
			strip.position = Vector2((i - 1) * 480.0 * 3.2, FLOOR_TOP + data[3] - data[2] * 3.2)
			layer.add_child(strip)
			if data[0] != "geantes":
				villages.append(strip)
				# La butte se prolonge vers le bas : quelle que soit la hauteur de la caméra, pas de ciel sous les maisons.
				var hill := ColorRect.new()
				hill.color = Color8(34, 18, 32)
				hill.position = Vector2(0.0, data[2] - 1.0)
				hill.size = Vector2(480.0, 160.0)
				hill.mouse_filter = Control.MOUSE_FILTER_IGNORE
				strip.add_child(hill)
	for i in 3:
		village_frames.append(load("res://img/tuto2/villages_%d.png" % (i + 1)))

func _build_ground() -> void:
	_add_block(Vector2(LENGTH * 0.5, FLOOR_TOP + 40.0), Vector2(LENGTH + 1600.0, 80.0))
	var earth := ColorRect.new()
	earth.color = Color8(73, 42, 32)                    # la terre de l'herbe (teintée), sans bande sombre en bas
	earth.position = Vector2(-800.0, FLOOR_TOP + 60.0)
	earth.size = Vector2(LENGTH + 1600.0, 400.0)
	earth.z_index = -11
	add_child(earth)
	var grass := TextureRect.new()
	grass.texture = load("res://img/tuto/herbe.png")
	grass.stretch_mode = TextureRect.STRETCH_TILE
	grass.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	grass.size = Vector2((LENGTH + 1600.0) / PX, 48.0)
	grass.scale = Vector2(PX, PX)
	grass.position = Vector2(-800.0, FLOOR_TOP - 4.0 * PX)
	grass.z_index = -10
	grass.modulate = Color(0.62, 0.5, 0.56)             # l'herbe, à la lueur des incendies
	grass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grass)
	for x in [-30.0, LENGTH + 30.0]:
		_add_block(Vector2(x, FLOOR_TOP - 300.0), Vector2(60.0, 800.0))
	# Le pan de mur : un saut ne suffit pas, il en faut un second en l'air.
	var wall := _add_block(Vector2(WALL_X, FLOOR_TOP - WALL_SIZE.y * PX * 0.5), WALL_SIZE * PX)
	var wall_sprite := Sprite2D.new()
	wall_sprite.texture = load("res://img/tuto2/mur.png")
	wall_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	wall_sprite.scale = Vector2(PX, PX)
	wall_sprite.modulate = Color(0.8, 0.68, 0.72)
	wall.add_child(wall_sprite)
	wall.z_index = -2
	for x in SIGNS:
		for part in [["poteau", Vector2(x - 3.0 * PX, FLOOR_TOP - 44.0 * PX), false], ["fleche", Vector2(x, FLOOR_TOP - 36.0 * PX), true]]:
			var sprite := Sprite2D.new()
			sprite.texture = load("res://img/tuto/%s.png" % part[0])
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sprite.centered = part[2]
			sprite.scale = Vector2(PX, PX)
			sprite.position = part[1]
			sprite.z_index = -8
			sprite.modulate = Color(0.8, 0.68, 0.72)
			if part[0] == "fleche":
				sprite.offset = Vector2(4.0, 0.0)          # le clou n'est pas au milieu du panneau : il pivote autour
				sign_arrows.append(sprite)
			add_child(sprite)

func _add_block(center: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = center
	var shape := RectangleShape2D.new()
	shape.size = size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body

## Un vitrail qui flotte au-dessus de l'herbe, dans la couleur de sa gemme.
func _add_shard(x: float, gem: int) -> Node2D:
	var root := Node2D.new()
	root.position = Vector2(x, FLOOR_TOP - 62.0)
	root.z_index = -1
	add_child(root)
	var color := GemData.gem_color(gem)
	for data in [[3.2, Color(color.r, color.g, color.b, 0.22)], [1.9, color.lightened(0.2)]]:
		var sprite := Sprite2D.new()
		sprite.texture = load("res://img/shard.png")
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2(data[0], data[0]) * 24.0 / float(sprite.texture.get_width())
		sprite.modulate = data[1]
		root.add_child(sprite)
	return root

# ------------------------------------------------------------------ affichage
func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	var column := VBoxContainer.new()
	column.position = Vector2(18, 16)
	preload("res://scripts/ui/SafeMargin.gd").attach(column)       # hors de l'encoche du téléphone
	column.add_theme_constant_override("separation", 10)
	hud.add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	column.add_child(row)
	for i in 3:
		var heart := _icon("res://img/coeur.png", 34.0)
		row.add_child(heart)
		hearts.append(heart)
	var gems := HBoxContainer.new()                     # les trois emplacements de vitraux
	gems.add_theme_constant_override("separation", 6)
	column.add_child(gems)
	for i in GemData.MAX_EQUIPPED:
		var slot := _icon("res://img/shard.png", 30.0)
		gems.add_child(slot)
		slots.append(slot)
	cost_label = _pixel_label("", 11)
	cost_label.custom_minimum_size = Vector2(130, 30)
	cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gems.add_child(cost_label)
	# La consigne, en haut de l'écran : elle reste lisible par-dessus le menu des Vitraux.
	var top := CanvasLayer.new()
	top.layer = 58
	add_child(top)
	banner = ColorRect.new()
	banner.color = Color(0.02, 0.02, 0.07, 0.86)
	banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	banner.offset_bottom = 84.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.visible = false
	top.add_child(banner)
	banner_text = Tuto.KeyText.new()
	banner_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(banner_text)

func _icon(path: String, side: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = load(path)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(side, side)
	return icon

func _pixel_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", KEY_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.5))
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.1))
	return label

func _refresh_slots() -> void:
	for i in slots.size():
		var filled: bool = i < GameState.equipped_powers.size()
		slots[i].modulate = GemData.gem_color(GameState.equipped_powers[i]).lightened(0.2) if filled else Color(0.1, 0.1, 0.16, 0.7)
	if cost_label != null:
		cost_label.text = " COUT %d/%d" % [GameState.equipped_cost(), GameState.cost_budget()]

func _set_banner(text: String, beside_menu := false) -> void:
	banner.visible = text != ""
	if beside_menu:
		# Colonne à gauche du menu des Vitraux (640 px de large, centré).
		var view := get_viewport().get_visible_rect().size
		banner.set_anchors_preset(Control.PRESET_LEFT_WIDE)
		banner.offset_left = 0.0
		banner.offset_top = 0.0
		banner.offset_bottom = 0.0
		banner.offset_right = maxf(200.0, (view.x - 640.0) * 0.5 - 12.0)
	else:
		banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
		banner.offset_left = 0.0
		banner.offset_right = 0.0
		banner.offset_top = 0.0
		banner.offset_bottom = 84.0
	if banner_text.text != text:
		banner_text.text = text

## La touche qui ouvre le menu des Vitraux, telle qu'elle est réglée.
func _menu_key() -> String:
	for event in InputMap.action_get_events("open_equipment"):
		if event is InputEventKey:
			var code: int = event.keycode if event.keycode != 0 else event.physical_keycode
			return OS.get_keycode_string(code).to_upper()
	return "I"

## Menu des Vitraux ouvert : le jeu attend (appelé par Main).
func set_combat_pause_from_ui(paused: bool) -> void:
	for node in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("enemy"):
		if node.get_parent() == self:
			node.set_physics_process(not paused)
			node.set_process(not paused)

# ------------------------------------------------------------------ explications (comme le premier tutoriel)
func _real_wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame

func _explain(text: String) -> void:
	explaining = true
	explain_skip = false
	Engine.time_scale = SLOW
	overlay.open(text, false)
	await _real_wait(minf(0.35, explain_auto))
	explain_skip = false
	var end := Time.get_ticks_msec() + int(explain_auto * 1000.0)
	while Time.get_ticks_msec() < end and not explain_skip:
		await get_tree().process_frame
	overlay.close()
	Engine.time_scale = 1.0
	if player != null and is_instance_valid(player):
		player.control_lock = 0.12                    # la touche qui ferme le texte ne fait pas sauter
	explaining = false

## [I] pendant une explication : le menu des Vitraux s'ouvre (il prend la touche avant nous)
## et le ralenti s'arrête tout de suite, sans attendre la fin du texte.
func _input(event: InputEvent) -> void:
	if explaining and event.is_action_pressed("open_equipment"):
		explain_skip = true

func _unhandled_input(event: InputEvent) -> void:
	if explaining and event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.keycode
		if code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE or code == KEY_ESCAPE or (code >= KEY_A and code <= KEY_Z):
			explain_skip = true
			get_viewport().set_input_as_handled()     # la touche ferme le texte, rien d'autre

# ------------------------------------------------------------------ déroulement
func _run() -> void:
	var key := _menu_key()
	await _gem_lesson(0, "Un vitrail : ÉCRASEMENT.\nÉquipe-le : ouvre le menu des Vitraux avec [%s]." % key)
	hints[0].reveal()
	await _fight(1560.0, [[1280.0, 3, 80.0], [1420.0, 3, 95.0]], "Des gargouilles !\nSaute et retombe dessus pour les écraser.", false, true, STOMP_REACH)
	await _gem_lesson(1, "Un deuxième vitrail : DASH.\nChaque vitrail coûte : ton budget est limité.")
	hints[1].reveal()
	await _fight(2760.0, [[2380.0, 2, 120.0], [2500.0, 2, 100.0], [2640.0, 2, 130.0]], "[MAJ] : le dash.\nTu files droit devant, à terre comme en l'air.", true, false, DASH_REACH)
	await _gem_lesson(2, "Un troisième vitrail : IMPULSION.\nTu peux en porter trois à la fois, pas plus.")
	hints[2].reveal()
	gate_x = INF
	await _reach(SHARDS[3])                             # le mur est entre les deux : il faut le second saut
	phase += 1
	shards[3].visible = false
	PixelFx.spawn(self, "heal", shards[3].position)
	await _explain("Tu l'as déjà : il monte de niveau !\nChoisis son style pour toute la partie.")
	GameState.grant_gem(SHARD_GEMS[3])
	var choice := GemChoiceUI.new()
	add_child(choice)
	await choice.tree_exited
	if not is_inside_tree():
		return
	phase += 1
	await _explain("Un style plus fort coûte plus cher.\nBudget dépassé ? Rouvre [%s] pour choisir." % key)
	await _fight(5100.0, [[4400.0, 3, 90.0], [4500.0, 3, 110.0], [4620.0, 3, 80.0], [4740.0, 3, 120.0], [4860.0, 3, 100.0]],
		"Une dernière bande.\nSers-toi de tes trois vitraux !", false, false, FIGHT_REACH)
	Engine.time_scale = 0.35
	await _real_wait(minf(1.0, explain_auto * 4.0))
	Engine.time_scale = 1.0
	overlay.open("Tu sais te servir des vitraux.\nEn route !", true)
	overlay.marker.visible = false
	await _real_wait(minf(2.0, explain_auto * 4.0))
	finished.emit()

## Attend que le joueur arrive à cet endroit.
func _reach(x: float) -> void:
	while player.global_position.x < x - 34.0:
		await get_tree().physics_frame

## Un vitrail à ramasser, puis à équiper dans le menu : la consigne suit ce que fait le joueur.
func _gem_lesson(index: int, text: String) -> void:
	var gem: int = SHARD_GEMS[index]
	gate_x = SHARDS[index] + 150.0
	await _reach(SHARDS[index])
	phase += 1
	shards[index].visible = false
	PixelFx.spawn(self, "heal", shards[index].position)
	GameState.grant_gem(gem)
	await _explain(text)
	var key := _menu_key()
	var slot := GameState.unlocked_powers.find(gem) + 1
	while true:
		var open: bool = equipment_ui != null and is_instance_valid(equipment_ui) and equipment_ui.is_panel_open()
		var equipped := GameState.is_power_equipped(gem)
		if equipped and not open:
			break
		# Menu ouvert : la consigne passe à gauche du panneau, pour ne pas cacher son titre.
		if equipped:
			_set_banner("Équipé !\n[%s]\npour fermer." % key, true)
		elif open:
			_set_banner("[%d] :\néquipe\n%s" % [slot, GemData.gem_name(gem)], true)
		else:
			_set_banner("[%s] : ouvre le menu des Vitraux" % key)
		await get_tree().process_frame
	_set_banner("")
	phase += 1

## Une bande de petites gargouilles : [x, vie, vitesse]. On ne passe pas tant qu'il en reste.
## need_stomp : il faut en avoir écrasé au moins une. Sinon la pancarte se retourne vers l'arrière,
## deux gargouilles reviennent 5 m à gauche de la pancarte, et le mur après la pancarte tient jusqu'à ce qu'il en écrase une.
func _fight(gate: float, beasts: Array, text: String, need_dash: bool, need_stomp: bool = false, reach: float = INF) -> void:
	gate_x = gate
	wave.clear()
	dash_done = false
	stomp_kills = 0
	var sign_index := SIGNS.find(gate)
	var turned := false
	for beast in beasts:
		_spawn_imp(beast[0], beast[1], beast[2])
	while is_inside_tree() and _nearest_gap() > reach and _nearest_gap() < INF:   # rien d'expliqué de trop loin
		await get_tree().physics_frame
	if not is_inside_tree():
		return
	await _explain(text)
	while true:
		for imp in wave:                                   # écrasée mais pas encore retirée de la scène : ça compte
			if is_instance_valid(imp) and imp.has_meta("stomped"):
				stomp_kills = maxi(stomp_kills, 1)
		if _wave_cleared() and not (need_dash and not dash_done) and not (need_stomp and stomp_kills == 0):
			break
		if need_dash and _wave_cleared():
			_set_banner("Essaie le dash : [MAJ]")
		if need_stomp and _wave_cleared() and stomp_kills == 0:
			if not turned:
				turned = true
				_turn_arrow(sign_index, PI)                 # demi-tour : c'est par là, derrière toi
			_set_banner("Retombe sur elles : saute, et écrase-les !")
			wave.clear()
			var sign_x: float = SIGNS[sign_index] if sign_index >= 0 else gate
			var back := clampf(sign_x - RETRY_BEFORE_SIGN, 110.0, LENGTH - 40.0)   # fixe, au sol, dans le niveau
			_spawn_imp(back, 3, 80.0)
			_spawn_imp(maxf(40.0, back - 70.0), 3, 95.0)
		await get_tree().physics_frame
	if turned:
		_turn_arrow(sign_index, 0.0)                       # c'est fait : la pancarte montre de nouveau la suite
	_set_banner("")
	gate_x = INF
	phase += 1

func _spawn_imp(x: float, hp: int, chase: float) -> void:
	var imp := ENEMY_SCENE.instantiate()
	imp.set_meta("skin", "imp")
	imp.health = hp
	imp.chase_speed = chase
	imp.speed = 36.0
	imp.patrol_distance = 30.0
	imp.aggro_start_delay = 0.6
	imp.direction = -1.0
	imp.position = Vector2(x, FLOOR_TOP - 15.0)
	add_child(imp)
	imp.tree_exiting.connect(func() -> void:
		if imp.has_meta("stomped"):
			stomp_kills += 1)
	wave.append(imp)

## Le panneau de la pancarte `index` pivote sur son clou (0 = vers la suite, PI = vers l'arrière).
func _turn_arrow(index: int, angle: float) -> void:
	if index < 0 or index >= sign_arrows.size():
		return
	var tween := create_tween()
	tween.tween_property(sign_arrows[index], "rotation", angle, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Écart horizontal entre le joueur et la gargouille vivante la plus proche (INF s'il n'y en a plus).
func _nearest_gap() -> float:
	var best := INF
	if player == null or not is_instance_valid(player):
		return best
	for imp in wave:
		if is_instance_valid(imp) and not imp.is_queued_for_deletion():
			best = minf(best, absf(imp.global_position.x - player.global_position.x))
	return best

func _wave_cleared() -> bool:
	for imp in wave:
		if is_instance_valid(imp) and not imp.is_queued_for_deletion():
			return false
	return true

func _on_player_hurt() -> void:
	if player != null and is_instance_valid(player) and player.current_health <= 1:
		player.current_health = 3                        # on ne meurt pas ici
		PixelFx.spawn(self, "heal", player.global_position + Vector2(0, -10))

func _physics_process(delta: float) -> void:
	time += delta
	for i in shards.size():
		shards[i].position.y = FLOOR_TOP - 62.0 + sin(time * 2.4 + i) * 7.0
	var frame: Texture2D = village_frames[int(time * 7.0) % village_frames.size()]
	for strip in villages:
		strip.texture = frame
	if player == null or not is_instance_valid(player):
		return
	if player.global_position.x > gate_x:
		player.global_position.x = gate_x
		player.velocity.x = minf(player.velocity.x, 0.0)
	if player.is_dashing:
		dash_done = true
	for i in hearts.size():
		hearts[i].modulate = Color(1, 1, 1, 1) if i < player.current_health else Color(0.2, 0.2, 0.25, 0.5)
