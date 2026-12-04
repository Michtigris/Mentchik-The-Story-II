extends Node2D
const IntroCinematic = preload("res://scripts/ui/IntroCinematic.gd")
const TutorialLevel = preload("res://scripts/tutorial/TutorialLevel.gd")
const GemTutorialLevel = preload("res://scripts/tutorial/GemTutorialLevel.gd")

const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")
const PauseMenu = preload("res://scripts/ui/PauseMenu.gd")
const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")
const Updater = preload("res://scripts/core/Updater.gd")
const TouchControlsScript = preload("res://scripts/ui/TouchControls.gd")
const MENU_BACKGROUND_TEXTURE = preload("res://img/menu principal.png")

@onready var menu_ui_layer: CanvasLayer = $MenuUILayer
@onready var menu_ui_root: Control = $MenuUILayer/MenuUIRoot
@onready var level_container: Node2D = $LevelContainer
@onready var fade_rect: ColorRect = $FadeRect
@onready var transition_title_label: Label = $FadeRect/TransitionTitle
@onready var sky_glow: ColorRect = $SkyGlow
@onready var menu_music: AudioStreamPlayer = $MenuMusic
@onready var level_music: AudioStreamPlayer = $LevelMusic
@onready var ui_click_sfx: AudioStreamPlayer = $UIClickSFX
@onready var transition_sfx: AudioStreamPlayer = $TransitionSFX

var level_scene := preload("res://scenes/levels/Level_VieilleVille.tscn")
var player_scene := preload("res://scenes/player/Player.tscn")
var current_level: Node2D
var last_level_id := "niveau_1"
var last_enforce_unlock := true
var menu_anim_time := 0.0
var ui_theme: Theme
var music_volume_linear := 0.55
var sfx_volume_linear := 0.65
var menu_background_texture: TextureRect
var options_info_label: Label
var sound_info_label: Label
var credits_info_label: Label
var options_panel: Panel
var sound_panel: Panel
var credits_panel: Panel
var quit_panel: Panel
var menu_panel_ref: Panel
var menu_title_font: Font
var menu_buttons: Array[Button] = []
var continue_button_ref: Button
var continue_stats_label: Label
var dev_level_select: OptionButton
var pause_menu: CanvasLayer

func _ready() -> void:
	GameState.progression_changed.connect(_refresh_hub_text)
	GameState.stats_changed.connect(_refresh_hub_text)
	if $EquipmentUI.has_signal("panel_visibility_changed"):
		$EquipmentUI.panel_visibility_changed.connect(_on_equipment_panel_visibility_changed)
	_ensure_default_ui_input()
	_setup_audio_buses()
	_load_volume_settings()
	_apply_theme()
	_setup_menu_background()
	_build_main_menu_buttons()
	_setup_pause_menu()
	_setup_fade_layer()
	fade_rect.visible = false
	fade_rect.modulate.a = 0.0
	transition_title_label.visible = false
	_configure_audio_streams()
	_play_menu_music()
	_refresh_hub_text()
	call_deferred("_release_menu_focus")
	call_deferred("_offer_tutorial")
	call_deferred("_check_for_update")


## Deux bus : la musique d'un côté, tous les autres sons (où qu'ils soient créés dans le jeu) de l'autre.
func _setup_audio_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
	menu_music.bus = &"Music"
	level_music.bus = &"Music"
	add_to_group("music_director")
	if AudioServer.get_bus_effect_count(0) == 0:      # plusieurs gros sons ensemble : on limite au lieu de saturer
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -0.5
		limiter.threshold_db = -3.0
		AudioServer.add_bus_effect(0, limiter)
	if not get_tree().node_added.is_connected(_route_sound):
		get_tree().node_added.connect(_route_sound)
	for node in get_tree().root.find_children("*", "", true, false):
		_route_sound(node)

func _route_sound(node: Node) -> void:
	if (node is AudioStreamPlayer or node is AudioStreamPlayer2D) and node.bus == &"Master":
		node.bus = &"SFX"

func _set_bus_volume(bus_name: String, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.001, linear)))
	AudioServer.set_bus_mute(index, linear <= 0.005)

func _ensure_default_ui_input() -> void:
	if not InputMap.has_action("ui_accept"):
		InputMap.add_action("ui_accept")
	var accept_events := InputMap.action_get_events("ui_accept")
	var has_enter := false
	var has_space := false
	for ev in accept_events:
		if ev is InputEventKey:
			var k := ev as InputEventKey
			if k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
				has_enter = true
			if k.keycode == KEY_SPACE:
				has_space = true
	if not has_enter:
		var e1 := InputEventKey.new()
		e1.keycode = KEY_ENTER
		InputMap.action_add_event("ui_accept", e1)
		var e2 := InputEventKey.new()
		e2.keycode = KEY_KP_ENTER
		InputMap.action_add_event("ui_accept", e2)
	if not has_space:
		var e3 := InputEventKey.new()
		e3.keycode = KEY_SPACE
		InputMap.action_add_event("ui_accept", e3)
	if not InputMap.has_action("ui_cancel"):
		InputMap.add_action("ui_cancel")
	var cancel_events := InputMap.action_get_events("ui_cancel")
	var has_esc := false
	for ev in cancel_events:
		if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_ESCAPE:
			has_esc = true
			break
	if not has_esc:
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		InputMap.action_add_event("ui_cancel", esc)


func _release_menu_focus() -> void:
	if is_inside_tree():
		get_viewport().gui_release_focus()


func _menu_start_pressed(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_accept"):
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		return event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE
	return false


func _input(event: InputEvent) -> void:
	if not menu_ui_layer.visible:
		return


func _process(delta: float) -> void:
	menu_anim_time += delta
	if menu_ui_layer.visible and sky_glow.visible:
		sky_glow.modulate.a = 0.24 + 0.28 * absf(sin(menu_anim_time * 0.9))
	if menu_ui_layer.visible and menu_panel_ref != null:
		_animate_menu_buttons()
	if pending_update.size() == 2 and _can_show_update_prompt():
		_show_update_prompt(pending_update[0], pending_update[1])
		pending_update.clear()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		_toggle_fullscreen()
		_play_ui_click(0.95)
		get_viewport().set_input_as_handled()
		return

	# Échap en jeu : pause (le niveau n'est plus quitté, rien n'est perdu).
	if not menu_ui_layer.visible and event.is_action_pressed("ui_cancel") and not event.is_echo():
		if pause_game():
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_MINUS:
			_set_music_volume(music_volume_linear - 0.05)
		elif event.keycode == KEY_EQUAL:
			_set_music_volume(music_volume_linear + 0.05)
		elif event.keycode == KEY_BRACKETLEFT:
			_set_sfx_volume(sfx_volume_linear - 0.05)
		elif event.keycode == KEY_BRACKETRIGHT:
			_set_sfx_volume(sfx_volume_linear + 0.05)

# ------------------------------------------------------------------ pause
func _setup_pause_menu() -> void:
	ui_click_sfx.process_mode = Node.PROCESS_MODE_ALWAYS     # le clic s'entend aussi jeu figé
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.resume_pressed.connect(resume_game)
	pause_menu.menu_pressed.connect(_pause_to_menu)
	pause_menu.reset_pressed.connect(_pause_reset)

## La pause n'a de sens qu'en jeu : ni au menu, ni pendant un fondu, une cinématique, un texte du tutoriel,
## le menu des Vitraux, le choix d'une gemme ou l'écran de fin (ceux-là gèrent Échap eux-mêmes).
func can_pause() -> bool:
	if menu_ui_layer.visible or get_tree().paused:
		return false
	if current_level == null or not is_instance_valid(current_level) or current_level.is_queued_for_deletion():
		return false
	var hero := get_tree().get_first_node_in_group("player")
	if hero != null and hero.get("dying") == true:
		return false                       # animation de mort (1 s, monde ralenti) : on attend la réapparition
	if fade_rect.visible or (iris_layer != null and iris_layer.visible):
		return false
	if tutorial_prompt != null and is_instance_valid(tutorial_prompt):
		return false
	if $EquipmentUI.has_method("is_panel_open") and $EquipmentUI.is_panel_open():
		return false
	if current_level.get("explaining") == true or current_level.get("level_completed") == true:
		return false
	if get_tree().get_first_node_in_group("cinematic") != null:
		return false
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != pause_menu and node is CanvasLayer and (node as CanvasLayer).visible:
			return false
	return true

func is_game_paused() -> bool:
	return pause_menu != null and pause_menu.visible

## Tout se fige : joueur, ennemis, projectiles, recharges, chrono du bandeau, musique.
func pause_game() -> bool:
	if not can_pause():
		return false
	_play_ui_click(0.9)
	get_tree().paused = true
	pause_menu.open()
	return true

func resume_game() -> void:
	if not is_game_paused():
		return
	_play_ui_click(1.05)
	pause_menu.close()
	get_tree().paused = false

func _close_pause() -> void:
	if is_game_paused():
		pause_menu.close()
		get_tree().paused = false
	SandevistanTime.slows.clear()          # un ralenti en cours (sandevistan, tutoriel) ne suit pas au menu
	Engine.time_scale = 1.0

func _pause_to_menu() -> void:
	_play_ui_click(0.9)
	_close_pause()
	_return_to_hub()

## Recommencer : le niveau repart de la sauvegarde d'avant ce niveau ; un tutoriel repart du début.
func _pause_reset() -> void:
	_play_ui_click(1.0)
	_close_pause()
	if current_level != null and is_instance_valid(current_level) and current_level.is_in_group("tutorial"):
		_start_tutorial()
	elif current_level != null and is_instance_valid(current_level) and current_level.is_in_group("gem_tutorial"):
		_start_gem_tutorial()
	else:
		_on_request_replay()

# ------------------------------------------------------------------ tutoriel
var tutorial_prompt: CanvasLayer
var tutorial_offered := false     # une seule proposition par lancement
var iris_layer: CanvasLayer
var iris_material: ShaderMaterial

const IRIS_SHADER := "shader_type canvas_item;
uniform float radius = 2.0;
uniform vec2 center = vec2(0.5);
uniform vec2 screen = vec2(1280.0, 720.0);
void fragment() {
	vec2 px = floor(UV * screen / 4.0) * 4.0;          // gros pixels, comme le reste du jeu
	float dist = length(px - center * screen) / screen.y;
	float outside = step(radius, dist);
	float ring = step(radius - 0.014, dist) * (1.0 - outside);
	COLOR = mix(vec4(0.98, 0.8, 0.32, ring), vec4(0.02, 0.02, 0.05, 1.0), outside);
}"

## Au lancement, tant que la partie en est au niveau 1 : on propose le tutoriel avant le menu.
func _offer_tutorial() -> void:
	if OS.has_environment("MENTCHIK_TEST") or not is_inside_tree():
		return
	GameState.ensure_valid_progression()
	if GameState.get_current_level_index() != 1:
		return
	_show_tutorial_prompt()

## `on_no` : ce qui se passe si le joueur refuse (rien au lancement, la nouvelle aventure depuis le menu).
## `question` et `on_yes` : la même fenêtre sert à proposer le tutoriel des Vitraux après le niveau 1.
func _show_tutorial_prompt(on_no: Callable = Callable(), question: String = "Faire le tutoriel ?", on_yes: Callable = Callable()) -> void:
	tutorial_offered = true
	tutorial_prompt = CanvasLayer.new()
	tutorial_prompt.layer = 70
	add_child(tutorial_prompt)
	var box := _prompt_box(tutorial_prompt)
	box.add_child(_prompt_label(question, 24))
	var buttons := _prompt_buttons(box, "Oui", "Non")
	var yes: Button = buttons[0]
	var no: Button = buttons[1]
	yes.pressed.connect(func() -> void:
		_close_tutorial_prompt()
		if on_yes.is_valid():
			on_yes.call()
		else:
			_start_tutorial())
	no.pressed.connect(func() -> void:
		_close_tutorial_prompt()
		if on_no.is_valid():
			on_no.call())
	yes.grab_focus()

## Fenêtre de question commune (tutoriel, mise à jour) : fond sombre, contenu centré en colonne.
func _prompt_box(layer: CanvasLayer) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.06, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 34)
	dim.add_child(box)
	return box

func _prompt_label(text: String, font_size: int, color: Color = Color(1.0, 0.92, 0.62)) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if menu_title_font != null:
		label.add_theme_font_override("font", menu_title_font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.07))
	return label

## Deux boutons côte à côte, flèches gauche/droite entre eux.
func _prompt_buttons(box: VBoxContainer, left_text: String, right_text: String) -> Array[Button]:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	box.add_child(row)
	var left := Button.new()
	left.text = left_text
	var right := Button.new()
	right.text = right_text
	for btn in [left, right]:
		_style_menu_button(btn)
		btn.custom_minimum_size = Vector2(220, 54)
		row.add_child(btn)
	left.focus_neighbor_right = left.get_path_to(right)
	right.focus_neighbor_left = right.get_path_to(left)
	return [left, right]

func _close_tutorial_prompt() -> void:
	_play_ui_click(1.0)
	if tutorial_prompt != null:
		tutorial_prompt.queue_free()
		tutorial_prompt = null
	call_deferred("_release_menu_focus")

# ------------------------------------------------------------------ mise à jour (app Windows seulement)
var updater: Node
var update_prompt: CanvasLayer
var pending_update: Array = []      # [version actuelle, nouvelle version] en attente d'un moment calme au menu

func _check_for_update() -> void:
	if not Updater.is_supported() or not is_inside_tree():
		return
	updater = Updater.new()
	add_child(updater)
	updater.update_found.connect(func(local: int, remote: int) -> void: pending_update = [local, remote])
	updater.check()

## La fenêtre n'apparaît qu'au menu, sans autre fenêtre ouverte (la question du tutoriel passe d'abord).
func _can_show_update_prompt() -> bool:
	if update_prompt != null or not menu_ui_layer.visible or fade_rect.visible:
		return false
	if tutorial_prompt != null and is_instance_valid(tutorial_prompt):
		return false
	if quit_panel != null and quit_panel.visible:
		return false
	return true

func _show_update_prompt(local: int, remote: int) -> void:
	update_prompt = CanvasLayer.new()
	update_prompt.layer = 75
	add_child(update_prompt)
	var box := _prompt_box(update_prompt)
	box.add_child(_prompt_label("Mentchik The Story II", 24))
	var versions := HBoxContainer.new()
	versions.alignment = BoxContainer.ALIGNMENT_CENTER
	versions.add_theme_constant_override("separation", 22)
	versions.add_child(_prompt_label("V %d" % local, 22, Color(0.93, 0.88, 0.72)))
	versions.add_child(_pixel_arrow())
	versions.add_child(_prompt_label("V %d" % remote, 22))
	box.add_child(versions)
	var status := _prompt_label("", 14, Color(0.93, 0.88, 0.72))
	status.visible = false
	box.add_child(status)
	var buttons := _prompt_buttons(box, "Installation", "Plus tard")
	var install: Button = buttons[0]
	var later: Button = buttons[1]
	install.pressed.connect(func() -> void:
		_play_ui_click(1.0)
		install.disabled = true
		status.text = "Téléchargement…  0 %"
		status.visible = true
		later.grab_focus()
		updater.start_download())
	later.pressed.connect(func() -> void:
		updater.cancel_download()
		_close_update_prompt())
	updater.download_progress.connect(func(ratio: float) -> void:
		if is_instance_valid(status):
			status.text = "Téléchargement…  %d %%" % int(ratio * 100.0))
	updater.download_failed.connect(func() -> void:
		if is_instance_valid(status):
			status.text = "Le téléchargement a échoué."
			install.disabled = false
			install.grab_focus())
	updater.installing.connect(func() -> void:
		if is_instance_valid(status):
			status.text = "Installation… le jeu va redémarrer.")
	install.grab_focus()

func _close_update_prompt() -> void:
	_play_ui_click(1.0)
	if update_prompt != null:
		update_prompt.queue_free()
		update_prompt = null
	call_deferred("_release_menu_focus")

## Flèche vers la droite en gros pixels dorés, bordés de sombre comme les textes.
const ARROW_CELLS := [
	"..........#.....",
	"..........##....",
	"..........###...",
	"##############..",
	"###############.",
	"##############..",
	"..........###...",
	"..........##....",
	"..........#.....",
]

func _pixel_arrow() -> Control:
	var cell := 4.0
	var arrow := Control.new()
	arrow.custom_minimum_size = Vector2(ARROW_CELLS[0].length() * cell + 8.0, ARROW_CELLS.size() * cell + 8.0)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.draw.connect(func() -> void:
		for pass_index in 2:
			for y in ARROW_CELLS.size():
				var line: String = ARROW_CELLS[y]
				for x in line.length():
					if line[x] != "#":
						continue
					var r := Rect2(4.0 + x * cell, 4.0 + y * cell, cell, cell)
					if pass_index == 0:
						arrow.draw_rect(r.grow(2.0), Color(0.02, 0.02, 0.07))
					else:
						arrow.draw_rect(r, Color(1.0, 0.95, 0.6) if y < 4 else Color(1.0, 0.84, 0.36)))
	return arrow

## Fermeture / ouverture en iris (un rond qui se referme sur `center`, en coordonnées d'écran 0..1).
func _iris(open: bool, center: Vector2 = Vector2(0.5, 0.5), duration: float = 0.6) -> void:
	if iris_layer == null:
		iris_layer = CanvasLayer.new()
		iris_layer.layer = 120
		add_child(iris_layer)
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var shader := Shader.new()
		shader.code = IRIS_SHADER
		iris_material = ShaderMaterial.new()
		iris_material.shader = shader
		rect.material = iris_material
		iris_layer.add_child(rect)
	var view := get_viewport().get_visible_rect().size
	iris_layer.visible = true
	iris_material.set_shader_parameter("screen", view)
	iris_material.set_shader_parameter("center", center)
	var full := 1.3 * view.x / view.y
	transition_sfx.pitch_scale = 1.2 if open else 0.8
	transition_sfx.play()
	var tween := create_tween()
	tween.tween_method(func(r: float) -> void: iris_material.set_shader_parameter("radius", r), 0.0 if open else full, full if open else 0.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	if open:
		iris_layer.visible = false

func _start_tutorial() -> void:
	await _iris(false)
	_clear_level()
	$Hub.visible = false
	menu_ui_layer.visible = false
	_hide_all_menu_panels()
	if menu_background_texture != null:
		menu_background_texture.visible = false
	$Background.visible = false
	sky_glow.visible = false
	_stop_menu_music()
	GameState.begin_gem_sandbox(0)              # aucun vitrail ici, quelle que soit la partie en cours
	current_level = TutorialLevel.new()
	level_container.add_child(current_level)
	var player := player_scene.instantiate()
	player.global_position = Vector2(160, TutorialLevel.FLOOR_TOP - 21.0)
	current_level.add_child(player)
	current_level.setup_for_player(player)
	current_level.finished.connect(_on_tutorial_finished)
	_play_level_music(true)
	await _iris(true, Vector2(0.25, 0.7))

var adventure_after_tutorial := false
var gem_tutorial_offered := false   # une seule proposition par lancement

## Le tutoriel des Vitraux : la partie est mise de côté, on y joue avec des vitraux prêtés, puis niveau 2.
func _start_gem_tutorial() -> void:
	await _iris(false)
	_clear_level()
	$Hub.visible = false
	menu_ui_layer.visible = false
	_hide_all_menu_panels()
	if menu_background_texture != null:
		menu_background_texture.visible = false
	$Background.visible = false
	sky_glow.visible = false
	_stop_menu_music()
	GameState.begin_gem_sandbox(GemTutorialLevel.BUDGET)
	current_level = GemTutorialLevel.new()
	current_level.equipment_ui = $EquipmentUI
	level_container.add_child(current_level)
	var player := player_scene.instantiate()
	player.global_position = Vector2(160, GemTutorialLevel.FLOOR_TOP - 21.0)
	current_level.add_child(player)
	current_level.setup_for_player(player)
	current_level.finished.connect(_on_gem_tutorial_finished)
	_play_level_music()
	await _iris(true, Vector2(0.25, 0.7))

func _on_gem_tutorial_finished() -> void:
	await _iris(false, Vector2(0.5, 0.6), 0.9)
	_start_level("niveau_2")                    # _clear_level rend la vraie partie
	await get_tree().create_timer(0.25).timeout
	await _iris(true, Vector2(0.2, 0.6), 0.8)

## Fin du tutoriel : l'iris se referme sur Mentchik, puis s'ouvre sur le menu.
func _on_tutorial_finished() -> void:
	var center := Vector2(0.5, 0.6)
	var hero := get_tree().get_first_node_in_group("player")
	if hero != null:
		var view := get_viewport().get_visible_rect().size
		var on_screen: Vector2 = hero.get_global_transform_with_canvas().origin
		center = Vector2(clampf(on_screen.x / view.x, 0.1, 0.9), clampf(on_screen.y / view.y, 0.1, 0.9))
	await _iris(false, center, 0.9)
	var then_adventure := adventure_after_tutorial
	_return_to_hub()
	if then_adventure:                          # il venait de « Nouvelle aventure » : elle commence maintenant
		iris_layer.visible = false
		_start_new_adventure()
		return
	await get_tree().create_timer(0.25).timeout
	await _iris(true, Vector2(0.5, 0.45), 0.8)

func _load_vieille_ville() -> void:
	GameState.ensure_valid_progression()
	_start_level(GameState.current_level_id)

func _start_level(level_id: String) -> void:
	GameState.clear_dev_combat_modifiers()
	_start_level_with_mode(level_id, true)

func _start_level_with_mode(level_id: String, enforce_unlock: bool) -> void:
	GameState.ensure_valid_progression()
	if enforce_unlock:
		if not GameState.unlocked_levels.has(level_id):
			level_id = GameState.current_level_id
		if not GameState.unlocked_levels.has(level_id):
			return
	else:
		if not level_id.begins_with("niveau_"):
			return
	last_level_id = level_id
	last_enforce_unlock = enforce_unlock
	_clear_level()
	$Hub.visible = false
	menu_ui_layer.visible = false
	_hide_all_menu_panels()
	if menu_background_texture != null:
		menu_background_texture.visible = false
	$Background.visible = false
	sky_glow.visible = false
	_stop_menu_music()
	current_level = level_scene.instantiate()
	level_container.add_child(current_level)
	var player := player_scene.instantiate()
	player.global_position = Vector2(80, 391)
	current_level.add_child(player)
	if current_level.has_method("setup_for_player"):
		var level_index := _level_id_to_index(level_id)
		current_level.setup_for_player(player, level_index)
	if current_level.has_signal("request_next_level"):
		current_level.request_next_level.connect(_on_request_next_level)
	if current_level.has_signal("request_replay"):
		current_level.request_replay.connect(_on_request_replay)
	if current_level.has_signal("request_menu"):
		current_level.request_menu.connect(_return_to_hub)
	_play_level_music(false, _level_id_to_index(level_id))

func _return_to_hub() -> void:
	adventure_after_tutorial = false
	_clear_level()
	$Hub.visible = false
	menu_ui_layer.visible = true
	_hide_all_menu_panels()
	call_deferred("_release_menu_focus")
	if menu_background_texture != null:
		menu_background_texture.visible = true
	$Background.visible = false
	sky_glow.visible = true
	_stop_level_music()
	_play_menu_music()
	_refresh_hub_text()

func _clear_level() -> void:
	if is_game_paused():                         # changer de niveau sort toujours de la pause
		pause_menu.close()
		get_tree().paused = false
	if current_level != null and is_instance_valid(current_level) and (current_level.is_in_group("gem_tutorial") or current_level.is_in_group("tutorial")):
		GameState.end_sandbox()                 # la vraie partie revient telle qu'elle était
	for child in level_container.get_children():
		child.queue_free()
	current_level = null

func _refresh_hub_text() -> void:
	if credits_info_label != null:
		credits_info_label.text = "Niveaux finis : %d / %d          Gemmes : %d" % [
			GameState.completed_levels.size(), GameState.MAX_LEVEL, GameState.unlocked_powers.size()]
	_refresh_continue_button_state()

func _on_request_next_level(next_level_id: String) -> void:
	if next_level_id == "":
		return
	# Après le premier niveau : on propose d'expliquer les vitraux avant de continuer.
	if next_level_id == "niveau_2" and not gem_tutorial_offered and not GameState.dev_session and not OS.has_environment("MENTCHIK_TEST"):
		gem_tutorial_offered = true
		_show_tutorial_prompt(_go_to_level.bind(next_level_id), "Voulez-vous que l'on vous explique\nles pouvoirs des vitraux ?", _start_gem_tutorial)
		return
	_go_to_level(next_level_id)

func _go_to_level(next_level_id: String) -> void:
	transition_title_label.visible = true
	transition_title_label.text = "Transition vers %s..." % next_level_id
	await _play_fade(1.0, 0.4)
	_start_level(next_level_id)
	transition_title_label.text = "Prepare-toi..."
	await _play_fade(0.0, 0.4)
	transition_title_label.visible = false

## Refaire le niveau : la partie revient à la sauvegarde d'avant ce niveau.
func _on_request_replay() -> void:
	await _play_fade(1.0, 0.3)
	GameState.restore_level_snapshot()
	_start_level_with_mode(last_level_id, last_enforce_unlock)
	await _play_fade(0.0, 0.4)

func _on_equipment_panel_visibility_changed(is_open: bool) -> void:
	if current_level == null or not is_instance_valid(current_level):
		return
	if current_level.has_method("set_combat_pause_from_ui"):
		current_level.set_combat_pause_from_ui(is_open)

func _level_id_to_index(level_id: String) -> int:
	var parts := level_id.split("_")
	if parts.size() >= 2:
		return clampi(int(parts[1]), 1, GameState.MAX_LEVEL)
	return 1

## Le voile noir des transitions vit dans son propre calque d'écran : sinon il suivrait la caméra du niveau
## (décalé, une bande restait claire) et passerait sous le HUD. Au-dessus du HUD, de l'écran de fin, des
## Vitraux, du menu pause et de la cinématique (90) ; sous l'iris (120) et les boutons tactiles (120).
const FADE_LAYER := 100
var fade_layer: CanvasLayer

func _setup_fade_layer() -> void:
	fade_layer = CanvasLayer.new()
	fade_layer.name = "FadeLayer"
	fade_layer.layer = FADE_LAYER
	add_child(fade_layer)
	fade_rect.reparent(fade_layer, false)
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # suit la taille de la fenêtre

func _play_fade(target_alpha: float, duration: float) -> void:
	fade_rect.visible = true
	transition_sfx.pitch_scale = 0.8 if target_alpha > 0.5 else 1.2
	transition_sfx.play()
	var tween := create_tween()
	tween.tween_property(fade_rect, "modulate:a", target_alpha, duration)
	await tween.finished
	if target_alpha <= 0.01:
		fade_rect.visible = false

func _toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _apply_theme() -> void:
	ui_theme = UIThemeBuilder.build_theme()
	menu_title_font = UIThemeBuilder.make_menu_title_font()
	var menu_panel: Panel = $MenuUILayer/MenuUIRoot/MenuPanel
	var menu_box := StyleBoxFlat.new()
	menu_box.bg_color = Color(0, 0, 0, 0)                 # pas de pavé sombre : chaque bouton a sa plaque, le fond reste entier
	menu_box.corner_radius_top_left = 18
	menu_box.corner_radius_top_right = 18
	menu_box.corner_radius_bottom_left = 18
	menu_box.corner_radius_bottom_right = 18
	menu_box.border_width_left = 0
	menu_box.border_width_top = 0
	menu_box.border_width_right = 0
	menu_box.border_width_bottom = 0
	menu_box.content_margin_left = 22
	menu_box.content_margin_top = 22
	menu_box.content_margin_right = 22
	menu_box.content_margin_bottom = 22
	menu_box.shadow_size = 0
	menu_panel.add_theme_stylebox_override("panel", menu_box)
	menu_panel.theme = ui_theme
	$EquipmentUI.apply_theme(ui_theme)

func _setup_menu_background() -> void:
	$Hub.visible = false
	$Background.visible = false
	$Background.color = Color(0.03, 0.04, 0.08, 1.0)
	if menu_ui_root.has_node("MenuBackgroundTexture"):
		menu_background_texture = menu_ui_root.get_node("MenuBackgroundTexture") as TextureRect
		_configure_menu_background_texture(menu_background_texture)
		menu_background_texture.visible = true
		return
	var tex_rect := TextureRect.new()
	tex_rect.name = "MenuBackgroundTexture"
	_configure_menu_background_texture(tex_rect)
	menu_ui_root.add_child(tex_rect)
	menu_background_texture = tex_rect
	menu_ui_root.move_child(tex_rect, 0)

func _configure_menu_background_texture(tex_rect: TextureRect) -> void:
	if tex_rect == null:
		return
	tex_rect.texture = MENU_BACKGROUND_TEXTURE
	tex_rect.anchors_preset = Control.PRESET_FULL_RECT
	tex_rect.anchor_left = 0.0
	tex_rect.anchor_top = 0.0
	tex_rect.anchor_right = 1.0
	tex_rect.anchor_bottom = 1.0
	tex_rect.offset_left = 0.0
	tex_rect.offset_top = 0.0
	tex_rect.offset_right = 0.0
	tex_rect.offset_bottom = 0.0
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex_rect.modulate = Color(1, 1, 1, 1)
	tex_rect.z_index = -100

func _build_main_menu_buttons() -> void:
	menu_panel_ref = $MenuUILayer/MenuUIRoot/MenuPanel
	var vbox: VBoxContainer = $MenuUILayer/MenuUIRoot/MenuPanel/Margin/VBox
	for child in vbox.get_children():
		child.queue_free()
	menu_buttons.clear()
	vbox.add_theme_constant_override("separation", 16 if TouchControlsScript.touch_mode else 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	if TouchControlsScript.touch_mode:
		# Téléphone : la colonne reste dans la moitié gauche, loin du logo, quelle que soit la largeur de l'écran.
		menu_panel_ref.anchor_right = 0.5
		menu_panel_ref.offset_right = 0.0
		menu_panel_ref.offset_top = 0.0
	menu_panel_ref.self_modulate.a = 0.8

	var button_new_game := Button.new()
	button_new_game.text = "Nouvelle aventure"
	button_new_game.custom_minimum_size = Vector2(0, 52)
	_style_menu_button(button_new_game)
	button_new_game.pressed.connect(func() -> void:
		# Tutoriel pas encore proposé depuis le lancement : on le propose avant de partir.
		if not tutorial_offered and not OS.has_environment("MENTCHIK_TEST"):
			_show_tutorial_prompt(_start_new_adventure, "Faire le tutoriel ?", func() -> void:
				GameState.reset_for_new_adventure()      # « Nouvelle aventure » a été demandé : on repart de zéro, tutoriel ou pas
				_refresh_continue_button_state()
				adventure_after_tutorial = true
				_start_tutorial())
		else:
			_start_new_adventure()
	)
	vbox.add_child(button_new_game)
	menu_buttons.append(button_new_game)
	button_new_game.grab_focus()

	continue_button_ref = Button.new()
	continue_button_ref.custom_minimum_size = Vector2(0, 52)
	_style_menu_button(continue_button_ref)
	continue_button_ref.pressed.connect(func() -> void:
		_start_continue_adventure()
	)
	vbox.add_child(continue_button_ref)
	menu_buttons.append(continue_button_ref)
	continue_stats_label = Label.new()
	continue_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	continue_stats_label.add_theme_font_size_override("font_size", 17 if TouchControlsScript.touch_mode else 14)
	continue_stats_label.add_theme_color_override("font_color", Color(0.62, 0.7, 0.9, 0.9))
	continue_stats_label.custom_minimum_size = Vector2(0, 22)
	vbox.add_child(continue_stats_label)
	_refresh_continue_button_state()

	var button_options := Button.new()
	button_options.text = "Options"
	button_options.custom_minimum_size = Vector2(0, 52)
	_style_menu_button(button_options)
	button_options.pressed.connect(func() -> void:
		_toggle_menu_panel(options_panel)
	)
	vbox.add_child(button_options)
	menu_buttons.append(button_options)

	var button_tuto := Button.new()
	button_tuto.text = "Tuto"
	button_tuto.custom_minimum_size = Vector2(0, 52)
	_style_menu_button(button_tuto)
	button_tuto.pressed.connect(func() -> void:
		_play_ui_click(1.05)
		tutorial_offered = true
		_hide_all_menu_panels()
		_start_tutorial()
	)
	vbox.add_child(button_tuto)
	menu_buttons.append(button_tuto)

	var button_credits := Button.new()
	button_credits.text = "Credits"
	button_credits.custom_minimum_size = Vector2(0, 52)
	_style_menu_button(button_credits)
	button_credits.pressed.connect(func() -> void:
		_toggle_menu_panel(credits_panel)
	)
	vbox.add_child(button_credits)
	menu_buttons.append(button_credits)

	var button_quit := Button.new()
	button_quit.text = "Quitter"
	button_quit.custom_minimum_size = Vector2(0, 52)
	_style_menu_button(button_quit)
	button_quit.pressed.connect(func() -> void:
		_play_ui_click(0.92)
		_toggle_menu_panel(quit_panel)
	)
	vbox.add_child(button_quit)
	menu_buttons.append(button_quit)

	options_panel = _create_info_panel("Options", Vector2(980, 60))
	options_panel.anchor_left = 1.0
	options_panel.anchor_right = 1.0
	options_panel.offset_left = -620.0
	options_panel.offset_right = -24.0
	options_panel.offset_top = 96.0
	options_panel.offset_bottom = 572.0
	options_panel.clip_contents = true
	_gold_panel(options_panel, "OPTIONS")
	options_info_label = options_panel.find_child("InfoLabel", true, false) as Label
	if options_info_label != null:
		options_info_label.visible = false
	_add_sound_controls(options_panel)
	_add_keys_list(options_panel)
	menu_ui_root.add_child(options_panel)

	credits_panel = _create_info_panel("Credits", Vector2(980, 450))
	credits_panel.anchor_left = 1.0
	credits_panel.anchor_right = 1.0
	credits_panel.offset_left = -620.0
	credits_panel.offset_right = -24.0
	credits_panel.offset_top = 130.0
	credits_panel.offset_bottom = 556.0
	_gold_panel(credits_panel, "CREDITS")
	credits_info_label = credits_panel.find_child("InfoLabel", true, false) as Label
	_add_credits(credits_panel)
	_add_dev_level_launcher(credits_panel)
	menu_ui_root.add_child(credits_panel)

	# Quitter : on demande d'abord confirmation.
	quit_panel = _create_info_panel("Quitter", Vector2(980, 450))
	quit_panel.anchor_left = 1.0
	quit_panel.anchor_right = 1.0
	quit_panel.offset_left = -620.0
	quit_panel.offset_right = -24.0
	quit_panel.offset_top = 250.0
	quit_panel.offset_bottom = 432.0
	_gold_panel(quit_panel, "QUITTER ?")
	var quit_info := quit_panel.find_child("InfoLabel", true, false) as Label
	quit_info.text = "Tu es sûr de vouloir quitter le jeu ?"
	quit_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quit_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var quit_row := HBoxContainer.new()
	quit_row.alignment = BoxContainer.ALIGNMENT_CENTER
	quit_row.add_theme_constant_override("separation", 20)
	_panel_box(quit_panel).add_child(quit_row)
	for data in [["Non", false], ["Oui", true]]:
		var answer := Button.new()
		answer.text = data[0]
		_style_menu_button(answer)
		answer.custom_minimum_size = Vector2(260, 68) if TouchControlsScript.touch_mode else Vector2(230, 50)      # apres le style, qui impose la largeur des boutons du menu
		if data[1]:
			answer.pressed.connect(func() -> void:
				_play_ui_click(0.92)
				get_tree().quit())
		else:
			answer.pressed.connect(func() -> void:
				_play_ui_click(1.0)
				_hide_all_menu_panels())
		quit_row.add_child(answer)
	menu_ui_root.add_child(quit_panel)

	_refresh_hub_text()
	_hide_all_menu_panels()

func _panel_box(panel: Panel) -> VBoxContainer:
	var margin := panel.get_child(0) as MarginContainer
	return margin.get_child(0) as VBoxContainer if margin != null else null

const OPTION_GOLD := Color(1.0, 0.88, 0.5)

## Habille un panneau du menu comme l'écran de fin de niveau : cadre doré, fond opaque (le titre du jeu
## ne passe pas au travers), titre en pixels centré.
func _gold_panel(panel: Panel, title: String) -> void:
	var style := UIThemeBuilder.build_victory_panel_style()
	style.bg_color = Color(0.04, 0.06, 0.14, 0.97)
	panel.add_theme_stylebox_override("panel", style)
	var margin := panel.get_child(0) as MarginContainer
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)      # le contenu prend toute la largeur du cadre
	margin.offset_left = 26
	margin.offset_right = -26
	margin.offset_top = 20
	margin.offset_bottom = -18
	var box := _panel_box(panel)
	box.add_theme_constant_override("separation", 8)
	var title_label := box.get_child(0) as Label
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", 24)
	title_label.add_theme_color_override("font_color", OPTION_GOLD)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

## Crédits : le jeu, son auteur, puis où en est la partie.
func _add_credits(panel: Panel) -> void:
	var box := _panel_box(panel)
	if box == null:
		return
	var lines := [["MENTCHIK THE STORY II", 13, Color(0.88, 0.92, 1.0), true], ["un jeu créé par", 15, OPTION_DIM, false], ["ANGE", 26, OPTION_GOLD, true]]
	for i in lines.size():
		var label := Label.new()
		label.text = lines[i][0]
		if lines[i][3] and menu_title_font != null:
			label.add_theme_font_override("font", menu_title_font)
		label.add_theme_font_size_override("font_size", lines[i][1])
		label.add_theme_color_override("font_color", lines[i][2])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if i == 0:
			label.custom_minimum_size = Vector2(0, 34)
			label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		box.add_child(label)
	_panel_heading(box, "PARTIE")
	if credits_info_label != null:            # rempli par _refresh_hub_text
		credits_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		credits_info_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		box.move_child(credits_info_label, box.get_child_count() - 1)
const OPTION_DIM := Color(0.55, 0.58, 0.7)

## Titre de rubrique : petit texte en pixels, suivi d'un filet doré.
func _panel_heading(box: VBoxContainer, text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	box.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var label := Label.new()
	label.text = text
	if menu_title_font != null:
		label.add_theme_font_override("font", menu_title_font)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", OPTION_GOLD)
	row.add_child(label)
	var line := ColorRect.new()
	line.color = Color(1.0, 0.85, 0.35, 0.35)
	line.custom_minimum_size = Vector2(0, 2)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)

## Un aplat carré, en pixels (rail et remplissage des curseurs).
func _flat_box(color: Color, height: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.content_margin_top = height * 0.5
	style.content_margin_bottom = height * 0.5
	return style

## Poignée des curseurs : un carré doré bordé de sombre.
func _slider_grabber(fill: Color) -> ImageTexture:
	var image := Image.create(16, 22, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.05, 0.04, 0.02))
	image.fill_rect(Rect2i(2, 2, 12, 18), fill)
	image.fill_rect(Rect2i(2, 2, 12, 3), fill.lightened(0.45))
	image.fill_rect(Rect2i(2, 17, 12, 3), fill.darkened(0.3))
	return ImageTexture.create_from_image(image)

## Réglages du son (dans la page Options) : deux curseurs avec leur pourcentage, et le plein écran.
func _add_sound_controls(panel: Panel) -> void:
	var box := _panel_box(panel)
	if box == null:
		return
	_panel_heading(box, "SON")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	for data in [["Musique", music_volume_linear, true], ["Effets", sfx_volume_linear, false]]:
		var label := Label.new()
		label.text = data[0]
		label.custom_minimum_size = Vector2(110, 0)
		grid.add_child(label)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = data[1]
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(300, 24)
		slider.focus_mode = Control.FOCUS_NONE
		slider.add_theme_stylebox_override("slider", _flat_box(Color(0.13, 0.15, 0.25), 8.0))
		slider.add_theme_stylebox_override("grabber_area", _flat_box(Color(0.86, 0.66, 0.2), 8.0))
		slider.add_theme_stylebox_override("grabber_area_highlight", _flat_box(Color(1.0, 0.8, 0.3), 8.0))
		slider.add_theme_icon_override("grabber", _slider_grabber(Color(1.0, 0.82, 0.3)))
		slider.add_theme_icon_override("grabber_highlight", _slider_grabber(Color(1.0, 0.92, 0.55)))
		grid.add_child(slider)
		var percent := Label.new()
		percent.text = "%d %%" % int(round(float(data[1]) * 100.0))
		percent.custom_minimum_size = Vector2(58, 0)
		percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		percent.add_theme_color_override("font_color", OPTION_GOLD)
		grid.add_child(percent)
		slider.value_changed.connect(func(v: float) -> void: percent.text = "%d %%" % int(round(v * 100.0)))
		if data[2]:
			slider.value_changed.connect(func(v: float) -> void: _set_music_volume(v))
		else:
			slider.value_changed.connect(func(v: float) -> void: _set_sfx_volume(v))
			slider.drag_ended.connect(func(_changed: bool) -> void: _play_ui_click(1.0))   # on entend le réglage
	_panel_heading(box, "ECRAN")
	var screen_row := HBoxContainer.new()
	screen_row.add_theme_constant_override("separation", 16)
	box.add_child(screen_row)
	var screen_label := Label.new()
	screen_label.text = "Plein écran"
	screen_label.custom_minimum_size = Vector2(110, 0)
	screen_row.add_child(screen_label)
	var fullscreen := Button.new()            # interrupteur : OUI doré / NON sombre
	fullscreen.toggle_mode = true
	fullscreen.focus_mode = Control.FOCUS_NONE
	fullscreen.custom_minimum_size = Vector2(84, 30)
	if menu_title_font != null:
		fullscreen.add_theme_font_override("font", menu_title_font)
	fullscreen.add_theme_font_size_override("font_size", 11)
	var off_style := StyleBoxFlat.new()
	off_style.bg_color = Color(0.1, 0.11, 0.2)
	off_style.border_color = Color(0.3, 0.33, 0.46)
	off_style.set_border_width_all(2)
	off_style.set_corner_radius_all(6)
	var on_style := off_style.duplicate() as StyleBoxFlat
	on_style.bg_color = Color(0.86, 0.66, 0.2)
	on_style.border_color = Color(1.0, 0.9, 0.55)
	for state in ["normal", "hover", "disabled"]:
		fullscreen.add_theme_stylebox_override(state, off_style)
	for state in ["pressed", "hover_pressed"]:
		fullscreen.add_theme_stylebox_override(state, on_style)
	fullscreen.add_theme_color_override("font_color", OPTION_DIM)
	fullscreen.add_theme_color_override("font_hover_color", Color(0.8, 0.82, 0.92))
	fullscreen.add_theme_color_override("font_pressed_color", Color(0.12, 0.08, 0.02))
	fullscreen.add_theme_color_override("font_hover_pressed_color", Color(0.12, 0.08, 0.02))
	var sync := func() -> void:              # l'état réel de la fenêtre (F11 le change aussi)
		var mode := DisplayServer.window_get_mode()
		var is_full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		fullscreen.set_pressed_no_signal(is_full)
		fullscreen.text = "OUI" if is_full else "NON"
	sync.call()
	panel.visibility_changed.connect(sync)
	fullscreen.toggled.connect(func(on: bool) -> void:
		var now := DisplayServer.window_get_mode()
		var is_full := now == DisplayServer.WINDOW_MODE_FULLSCREEN or now == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if on != is_full:
			_toggle_fullscreen()
		fullscreen.text = "OUI" if on else "NON"
		_play_ui_click(0.95))
	screen_row.add_child(fullscreen)
	var screen_hint := Label.new()
	screen_hint.text = "ou F11"
	screen_hint.add_theme_font_size_override("font_size", 14)
	screen_hint.add_theme_color_override("font_color", OPTION_DIM)
	screen_row.add_child(screen_hint)

## Une touche dessinée, comme dans le tutoriel.
func _key_cap(text: String) -> PanelContainer:
	var cap := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.9, 0.92, 0.98)
	style.border_color = Color(0.45, 0.5, 0.62)
	style.set_border_width_all(2)
	style.border_width_bottom = 4
	style.set_corner_radius_all(5)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 5
	style.content_margin_bottom = 3
	cap.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	if menu_title_font != null:
		label.add_theme_font_override("font", menu_title_font)
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color(0.1, 0.2, 0.36))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(label)
	return cap

## Les touches du jeu, sur deux colonnes (touches dessinées, action).
func _add_keys_list(panel: Panel) -> void:
	var box := _panel_box(panel)
	if box == null:
		return
	_panel_heading(box, "TOUCHES")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 9)
	box.add_child(grid)
	for data in [[["Q", "D"], "avancer"], [["ESPACE"], "sauter"], [["L"], "attaquer"], [["M"], "onde"],
			[["Z", "+", "M"], "onde vers le haut"], [["K"], "grenade"], [["P"], "pouvoir de gemme"], [["MAJ"], "dash (gemme)"],
			[["O"], "ralenti (gemme)"], [["I"], "menu des Vitraux"], [["ECHAP"], "pause"], [["F11"], "plein écran"]]:
		var keys := HBoxContainer.new()
		keys.add_theme_constant_override("separation", 4)
		keys.custom_minimum_size = Vector2(96, 0)
		for key in data[0]:
			if key == "+":
				var plus := Label.new()
				plus.text = "+"
				plus.add_theme_color_override("font_color", OPTION_DIM)
				keys.add_child(plus)
			else:
				keys.add_child(_key_cap(key))
		grid.add_child(keys)
		var action := Label.new()
		action.text = data[1]
		action.add_theme_font_size_override("font_size", 15)
		action.custom_minimum_size = Vector2(158, 0)
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(action)

func _add_dev_level_launcher(panel: Panel) -> void:
	var box := _panel_box(panel)
	if box == null:
		return
	_panel_heading(box, "TEST : LANCER UN NIVEAU")
	dev_level_select = OptionButton.new()
	dev_level_select.custom_minimum_size = Vector2(0, 36)
	for i in range(1, GameState.MAX_LEVEL + 1):
		dev_level_select.add_item("Niveau %d" % i, i)
	box.add_child(dev_level_select)
	var launch_button := Button.new()
	launch_button.text = "Lancer"
	launch_button.custom_minimum_size = Vector2(0, 44)
	_style_menu_button(launch_button)
	launch_button.pressed.connect(func() -> void:
		if dev_level_select == null:
			return
		var selected_idx := dev_level_select.get_selected_id()
		if selected_idx <= 0:
			selected_idx = 1
		GameState.prepare_dev_vitraux_selection()
		GameState.activate_dev_combat_modifiers()
		_play_ui_click(1.04)
		_start_level_with_mode("niveau_%d" % selected_idx, false)
	)
	box.add_child(launch_button)

const MENU_GEM_COLORS := [Color(1.0, 0.82, 0.3), Color(0.25, 0.92, 0.82), Color(1.0, 0.43, 0.75), Color(0.45, 0.94, 0.45), Color(0.75, 0.5, 1.0), Color(1.0, 0.3, 0.26)]

func _menu_button_box(state: String) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = load("res://img/ui/menu_button_%s.png" % state)
	box.set_texture_margin_all(18.0)
	box.content_margin_left = 54.0
	box.content_margin_right = 54.0
	box.content_margin_top = 14.0
	box.content_margin_bottom = 12.0
	return box

## Bouton du menu : plaque de pierre cerclée d'or, une gemme de chaque côté qui s'allume au survol.
func _style_menu_button(btn: Button) -> void:
	btn.flat = false
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var touch := TouchControlsScript.touch_mode                 # téléphone : boutons plus grands, pour le doigt
	btn.custom_minimum_size = Vector2(500, 74) if touch else Vector2(400, 54)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.add_theme_stylebox_override("normal", _menu_button_box("normal"))
	btn.add_theme_stylebox_override("hover", _menu_button_box("hover"))
	btn.add_theme_stylebox_override("pressed", _menu_button_box("pressed"))
	btn.add_theme_stylebox_override("disabled", _menu_button_box("disabled"))
	btn.add_theme_stylebox_override("focus", _menu_button_box("hover"))   # sélection au clavier = même plaque dorée
	if menu_title_font != null:
		btn.add_theme_font_override("font", menu_title_font)
	btn.add_theme_font_size_override("font_size", 20 if touch else 15)
	btn.add_theme_constant_override("outline_size", 6)
	btn.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.07, 1.0))
	btn.add_theme_color_override("font_color", Color(0.93, 0.88, 0.72, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.6, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.84, 0.36, 1.0))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.95, 0.6, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.46, 0.56, 1.0))
	var color: Color = MENU_GEM_COLORS[menu_buttons.size() % MENU_GEM_COLORS.size()]
	var gems: Array = []
	for side in [0.0, 1.0]:
		var gem := TextureRect.new()
		gem.texture = load("res://img/shard.png")
		gem.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		gem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gem.anchor_left = side
		gem.anchor_right = side
		gem.anchor_top = 0.5
		gem.anchor_bottom = 0.5
		var gem_size := 32.0 if touch else 24.0
		gem.offset_left = 22.0 if side == 0.0 else -22.0 - gem_size
		gem.offset_right = gem.offset_left + gem_size
		gem.offset_top = -gem_size * 0.54
		gem.offset_bottom = gem_size * 0.46
		gem.pivot_offset = Vector2(gem_size, gem_size) * 0.5
		btn.add_child(gem)
		gems.append(gem)
	btn.set_meta("gems", gems)
	btn.set_meta("gem_color", color)

## Les gemmes des boutons : ternes au repos, vives et battantes sur le bouton survolé ou sélectionné.
func _animate_menu_buttons() -> void:
	for btn in menu_buttons:
		if not btn.has_meta("gems"):
			continue
		var color: Color = btn.get_meta("gem_color")
		var active := not btn.disabled and (btn.has_focus() or btn.is_hovered())
		var beat := 1.0 + 0.16 * absf(sin(menu_anim_time * 5.0)) if active else 1.0
		for gem in btn.get_meta("gems"):
			if btn.disabled:
				gem.modulate = Color(0.3, 0.3, 0.36, 0.7)
			else:
				gem.modulate = color.lightened(0.2) if active else color.darkened(0.45)
			gem.scale = Vector2(beat, beat)

func _create_info_panel(title: String, pos: Vector2) -> Panel:
	var panel := Panel.new()
	panel.position = pos
	panel.size = Vector2(450, 160)
	panel.visible = false
	panel.theme = ui_theme
	panel.add_theme_stylebox_override("panel", UIThemeBuilder.build_hub_panel_style())

	var margin := MarginContainer.new()
	margin.anchors_preset = Control.PRESET_FULL_RECT
	margin.offset_left = 10
	margin.offset_top = 10
	margin.offset_right = -10
	margin.offset_bottom = -10
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.anchors_preset = Control.PRESET_FULL_RECT
	box.anchor_left = 0.0
	box.anchor_top = 0.0
	box.anchor_right = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 0.0
	box.offset_top = 0.0
	box.offset_right = 0.0
	box.offset_bottom = 0.0
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(box)

	var title_label := Label.new()
	title_label.text = title
	if menu_title_font != null:
		title_label.add_theme_font_override("font", menu_title_font)
	title_label.add_theme_font_size_override("font_size", 20)
	title_label.add_theme_constant_override("outline_size", 3)
	title_label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.0, 1.0))
	title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.2, 1.0))
	box.add_child(title_label)

	var info := Label.new()
	info.name = "InfoLabel"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(info)

	return panel

func _hide_all_menu_panels() -> void:
	if options_panel != null:
		options_panel.visible = false
	if credits_panel != null:
		credits_panel.visible = false
	if quit_panel != null:
		quit_panel.visible = false

func _can_continue_adventure() -> bool:
	GameState.ensure_valid_progression()
	return GameState.get_current_level_index() > 1

func _refresh_continue_button_state() -> void:
	if continue_button_ref == null:
		return
	var level_index := GameState.get_current_level_index()
	continue_button_ref.text = "Continuer (Niveau %d)" % level_index
	if continue_stats_label != null:
		continue_stats_label.text = "niveau %d   |   %d morts   |   %d pts" % [
			level_index,
			GameState.total_deaths,
			GameState.total_score
		]
	var can_continue := _can_continue_adventure()
	continue_button_ref.disabled = not can_continue
	continue_button_ref.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_continue else Control.CURSOR_ARROW
	# Grisé : il ne prend pas le focus (sinon un clic ou les flèches l'allument en doré).
	continue_button_ref.focus_mode = Control.FOCUS_ALL if can_continue else Control.FOCUS_NONE
	if not can_continue and continue_button_ref.has_focus():
		continue_button_ref.release_focus()
	if not can_continue:
		continue_button_ref.text = "Continuer"
	if continue_stats_label != null:
		continue_stats_label.visible = can_continue      # rien à reprendre : pas de stats

func _start_new_adventure() -> void:
	_play_ui_click(1.05)
	GameState.reset_for_new_adventure()
	_refresh_continue_button_state()
	# Prologue : cinématique d'introduction, puis le jeu commence en fondu.
	_stop_menu_music()
	var intro := IntroCinematic.new()
	add_child(intro)
	await intro.finished
	fade_rect.visible = true
	fade_rect.modulate.a = 1.0
	_start_level("niveau_1")
	intro.queue_free()
	await _play_fade(0.0, 0.6)

func _start_continue_adventure() -> void:
	if not _can_continue_adventure():
		return
	_play_ui_click(1.02)
	GameState.ensure_valid_progression()
	_start_level(GameState.current_level_id)

func _toggle_menu_panel(target_panel: Panel) -> void:
	if target_panel == null:
		return
	var should_open := not target_panel.visible
	_hide_all_menu_panels()
	target_panel.visible = should_open

var level_stream: AudioStream
var meadow_stream: AudioStream

## Une musique déposée dans le dossier audio/ du projet (menu.ogg, menu.mp3 ou menu.wav) remplace celle du menu.
func _custom_music(base_name: String) -> AudioStream:
	for ext in ["ogg", "mp3", "wav"]:
		var path := "res://audio/%s.%s" % [base_name, ext]
		if ResourceLoader.exists(path):
			var stream: AudioStream = load(path)
			if stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
				stream.loop = true
			elif stream is AudioStreamWAV:
				stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			return stream
	return null

func _configure_audio_streams() -> void:
	var custom_menu := _custom_music("menu")
	menu_music.stream = custom_menu if custom_menu != null else AudioSynth.make_menu_music()
	level_stream = AudioSynth.make_level_music()
	meadow_stream = AudioSynth.make_meadow_music()
	level_music.stream = level_stream
	menu_music.pitch_scale = 1.0
	level_music.pitch_scale = 1.0
	ui_click_sfx.stream = AudioSynth.make_ui_open()
	transition_sfx.stream = AudioSynth.make_ui_close()
	_set_music_volume(music_volume_linear)
	_set_sfx_volume(sfx_volume_linear)

func _play_menu_music() -> void:
	if menu_music.playing:
		return
	menu_music.play()

func _stop_menu_music() -> void:
	if menu_music.playing:
		menu_music.stop()

func _play_level_music(meadow: bool = false, level_index: int = 1) -> void:
	level_stream = AudioSynth.make_level_music_for(level_index)      # un thème par niveau, à tour de rôle
	_play_track(meadow_stream if meadow else level_stream)

func _play_track(wanted: AudioStream) -> void:
	level_music.pitch_scale = 1.0
	if level_music.playing and level_music.stream == wanted:
		return
	level_music.stream = wanted
	level_music.play()

## Appelé par le niveau (groupe « music_director ») : le thème du colosse pendant le combat, puis retour au niveau.
func boss_music(on: bool) -> void:
	var boss_stream := AudioSynth.make_boss_music()
	if current_level == null or (not on and level_music.stream != boss_stream):
		return
	_play_track(boss_stream if on else level_stream)

## Le colosse entre en fureur : la musique s'emballe.
func boss_music_fury() -> void:
	if level_music.playing and level_music.stream == AudioSynth.make_boss_music():
		create_tween().tween_property(level_music, "pitch_scale", 1.07, 1.2)

func _stop_level_music() -> void:
	if level_music.playing:
		level_music.stop()

func _play_ui_click(pitch: float) -> void:
	ui_click_sfx.pitch_scale = pitch
	ui_click_sfx.play()

func _set_music_volume(value: float) -> void:
	music_volume_linear = clampf(value, 0.0, 1.0)
	_set_bus_volume("Music", music_volume_linear)
	menu_music.volume_db = 0.0
	level_music.volume_db = -3.0             # sous les bruitages : coups et sauts restent lisibles
	_save_volume_settings()
	if menu_ui_layer.visible:
		_refresh_hub_text()

func _set_sfx_volume(value: float) -> void:
	sfx_volume_linear = clampf(value, 0.0, 1.0)
	_set_bus_volume("SFX", sfx_volume_linear)
	ui_click_sfx.volume_db = 0.0
	transition_sfx.volume_db = 0.0
	$EquipmentUI.set_sfx_volume_linear(1.0)
	_save_volume_settings()
	if menu_ui_layer.visible:
		_refresh_hub_text()

func _load_volume_settings() -> void:
	if not FileAccess.file_exists("user://audio_settings.json"):
		return
	var file := FileAccess.open("user://audio_settings.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		music_volume_linear = float(parsed.get("music", music_volume_linear))
		sfx_volume_linear = float(parsed.get("sfx", sfx_volume_linear))

func _save_volume_settings() -> void:
	var file := FileAccess.open("user://audio_settings.json", FileAccess.WRITE)
	if file == null:
		return
	var data := {
		"music": music_volume_linear,
		"sfx": sfx_volume_linear
	}
	file.store_string(JSON.stringify(data))
