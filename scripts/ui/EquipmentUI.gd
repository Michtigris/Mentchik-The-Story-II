extends CanvasLayer
signal panel_visibility_changed(is_open: bool)
const POWER_IDS = preload("res://scripts/powers/StainedGlassPower.gd").PowerId
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")
const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")
const GemData = preload("res://scripts/core/GemData.gd")

@onready var panel: Panel = $Panel
@onready var backdrop: ColorRect = $Backdrop
@onready var list_label: Label = $Panel/Margin/VBox/PowerList
@onready var status_label: Label = $Panel/Margin/VBox/Status
@onready var description_list_label: Label = $Panel/Margin/VBox/DescriptionList
@onready var root_vbox: VBoxContainer = $Panel/Margin/VBox
@onready var ui_open_sfx: AudioStreamPlayer = $UIOpenSFX
@onready var ui_close_sfx: AudioStreamPlayer = $UICloseSFX
var last_reward_text := ""
var shard_texture: Texture2D
var cards_container: VBoxContainer
var feedback_label: Label

const PIXEL_FONT = preload("res://fonts/PressStart2P-Regular.ttf")
const GOLD := Color(1.0, 0.88, 0.5)
const DIM := Color(0.55, 0.6, 0.78)

func _ready() -> void:
	layer = 57                                 # au-dessus de l'écran de fin de niveau : on l'ouvre aussi de là
	add_to_group("equipment_ui")
	panel.visible = false
	backdrop.visible = false
	backdrop.modulate.a = 0.0
	panel.scale = Vector2(0.96, 0.96)
	panel.modulate.a = 0.0
	# Dans le thème du menu et de l'écran de fin : cadre de pierre cerclé d'or, texte en pixels.
	panel.add_theme_stylebox_override("panel", _box_style("res://img/ui/fin_cadre.png", 36.0, 0.0, 0.0))
	var margin: MarginContainer = $Panel/Margin
	margin.offset_left = 30.0
	margin.offset_right = -30.0
	margin.offset_top = 28.0
	margin.offset_bottom = -26.0
	root_vbox.add_theme_constant_override("separation", 10)
	for node_name in ["Spacer1", "PowerList", "Spacer2", "Spacer3", "Separator2", "DescriptionTitle", "DescriptionList"]:
		if root_vbox.has_node(node_name):
			root_vbox.get_node(node_name).visible = false
	var title: Label = root_vbox.get_node("Title")
	title.text = "VITRAUX"
	_pixelize(title, 26, GOLD)
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.07))
	var rule: ColorRect = root_vbox.get_node("Separator")
	rule.color = Color(1.0, 0.85, 0.35, 0.45)
	rule.custom_minimum_size = Vector2(0, 3)
	var hint: Label = root_vbox.get_node("Hint")
	hint.text = _hint_text()
	_pixelize(hint, 9, DIM)
	_pixelize(status_label, 11, GOLD)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shard_texture = _load_shard_texture()
	_setup_cards_ui()
	root_vbox.move_child(status_label, -1)     # le compte des vitraux et du coût, tout en bas
	ui_open_sfx.stream = AudioSynth.make_ui_open()
	ui_close_sfx.stream = AudioSynth.make_ui_close()
	GameState.powers_changed.connect(_refresh)
	GameState.progression_changed.connect(_refresh)
	GameState.level_reward_granted.connect(_on_level_reward_granted)
	_refresh()

## Cadre en pixels (image déjà agrandie) : marges de l'image, puis marges du contenu.
func _box_style(path: String, margin: float, pad_h: float, pad_v: float) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load(path)
	style.set_texture_margin_all(margin)
	style.content_margin_left = pad_h
	style.content_margin_right = pad_h
	style.content_margin_top = pad_v
	style.content_margin_bottom = pad_v
	return style

func _pixelize(label: Label, font_size: int, color: Color) -> void:
	label.add_theme_font_override("font", PIXEL_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)

func _pixel_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = UIThemeBuilder.pixel_text(text)
	_pixelize(label, font_size, color)
	return label

## Aide du haut : les touches au clavier, les gestes sur téléphone.
func _hint_text() -> String:
	if TouchControls.touch_mode:
		return "TOUCHE UNE GEMME : EQUIPER / RETIRER"
	return "1-9 : EQUIPER / RETIRER      I : FERMER"

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("open_equipment"):
		if get_tree().get_first_node_in_group("tutorial") != null:
			return
		var hero := get_tree().get_first_node_in_group("player")
		if not panel.visible and hero != null and hero.get("dying") == true:
			return                                     # animation de mort (monde ralenti) : pas de menu
		var opening := not panel.visible
		if opening:
			panel.visible = true
			backdrop.visible = true
			_set_feedback("")                          # pas de vieux refus d'une ouverture précédente
			(root_vbox.get_node("Hint") as Label).text = _hint_text()
		_play_panel_transition(opening)
		_refresh()
		panel_visibility_changed.emit(opening)
		get_viewport().set_input_as_handled()

	if not panel.visible:
		return

	if event.is_action_pressed("ui_cancel"):
		_play_panel_transition(false)
		panel_visibility_changed.emit(false)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed:
		var number := -1
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
			number = int(event.physical_keycode - KEY_1)
		elif event.keycode >= KEY_KP_1 and event.keycode <= KEY_KP_9:
			number = int(event.keycode - KEY_KP_1)
		if number >= 0 and number <= 8:
			_toggle_by_index(number)

func _toggle_by_index(index: int) -> void:
	if index >= GameState.unlocked_powers.size():
		return
	var power_id: int = GameState.unlocked_powers[index]
	_toggle_power(power_id)
	_refresh()

func _refresh() -> void:
	list_label.visible = false
	description_list_label.visible = false
	status_label.text = "VITRAUX %d/%d      COUT %d/%d" % [
		GameState.equipped_powers.size(),
		GemData.MAX_EQUIPPED,
		GameState.equipped_cost(),
		GameState.cost_budget()
	]

	_refresh_cards()

func _on_level_reward_granted(reward_data: Dictionary) -> void:
	var power_id: int = reward_data.get("new_power_id", -1)
	if power_id == -1:
		last_reward_text = ""
	else:
		last_reward_text = "Derniere gemme: %s niveau %d" % [GemData.gem_name(power_id), GameState.gem_level(power_id)]
	_refresh()

func _play_panel_transition(opening: bool) -> void:
	var tween := create_tween()
	if opening:
		panel.scale = Vector2(0.94, 0.94)
		panel.modulate.a = 0.0
		backdrop.modulate.a = 0.0
		ui_open_sfx.play()
		tween.parallel().tween_property(panel, "scale", Vector2.ONE, 0.18).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(panel, "modulate:a", 1.0, 0.18)
		tween.parallel().tween_property(backdrop, "modulate:a", 0.9, 0.18)
	else:
		ui_close_sfx.play()
		tween.parallel().tween_property(panel, "scale", Vector2(0.94, 0.94), 0.14)
		tween.parallel().tween_property(panel, "modulate:a", 0.0, 0.14)
		tween.parallel().tween_property(backdrop, "modulate:a", 0.0, 0.14)
		tween.finished.connect(func() -> void:
			panel.visible = false
			backdrop.visible = false
		)

func apply_theme(theme: Theme) -> void:
	panel.theme = theme

func set_sfx_volume_linear(value: float) -> void:
	var vol := clampf(value, 0.0, 1.0)
	var db := linear_to_db(maxf(0.001, vol))
	ui_open_sfx.volume_db = db
	ui_close_sfx.volume_db = db

func is_panel_open() -> bool:
	return panel.visible

func _load_shard_texture() -> Texture2D:
	var candidates := [
		"res://img/shard.png",
		"res://img/white_shard.png"
	]
	for p in candidates:
		if ResourceLoader.exists(p):
			var tex := load(p)
			if tex is Texture2D:
				return tex
	return null

func _setup_cards_ui() -> void:
	feedback_label = Label.new()
	feedback_label.name = "FeedbackLabel"
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pixelize(feedback_label, 9, Color(1.0, 0.55, 0.42))
	feedback_label.text = ""
	root_vbox.add_child(feedback_label)
	root_vbox.move_child(feedback_label, 4)

	cards_container = VBoxContainer.new()
	cards_container.name = "CardsContainer"
	cards_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_container.add_theme_constant_override("separation", 8)
	root_vbox.add_child(cards_container)
	root_vbox.move_child(cards_container, 6)

func _refresh_cards() -> void:
	if cards_container == null:
		return
	for child in cards_container.get_children():
		child.queue_free()
	if GameState.unlocked_powers.is_empty():
		var empty_label := Label.new()
		empty_label.text = "Aucune gemme pour le moment.\nBats le boss d'un niveau pour en gagner une."
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_label.add_theme_color_override("font_color", Color(0.86, 0.9, 0.98, 0.95))
		cards_container.add_child(empty_label)
		return
	for i in GameState.unlocked_powers.size():
		var power_id: int = GameState.unlocked_powers[i]
		cards_container.add_child(_build_power_card(power_id, i))

## Une ligne par vitrail, dans une case en creux : numéro, vitrail, nom et effet, coût, plaque « équipé ».
func _build_power_card(power_id: int, index: int) -> PanelContainer:
	var equipped := GameState.is_power_equipped(power_id)
	var color := GemData.gem_color(power_id)
	var gem_opt := GameState.gem_option(power_id)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box_style("res://img/ui/fin_case.png", 9.0, 14.0, 10.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	var number := _pixel_label(str(index + 1), 14, GOLD if equipped else DIM)
	number.custom_minimum_size = Vector2(18, 0)
	number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(number)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.texture = shard_texture
	icon.modulate = color.lightened(0.15) if equipped else Color(color.r, color.g, color.b, 0.4)
	row.add_child(icon)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 5)
	row.add_child(text_col)
	var title := "%s  NIV.%d" % [GemData.gem_name(power_id), GameState.gem_level(power_id)]
	if String(gem_opt.get("name", "")) != GemData.gem_name(power_id):
		title += "  -  " + String(gem_opt.get("name", ""))
	text_col.add_child(_pixel_label(title, 11, color.lightened(0.35)))
	var desc_label := Label.new()
	desc_label.text = String(gem_opt.get("desc", ""))
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 13)
	desc_label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.96, 0.95))
	text_col.add_child(desc_label)

	var cost_col := VBoxContainer.new()                 # le coût : un carré d'or par point
	cost_col.alignment = BoxContainer.ALIGNMENT_CENTER
	cost_col.add_theme_constant_override("separation", 6)
	row.add_child(cost_col)
	var cost_title := _pixel_label("COUT", 8, DIM)
	cost_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_col.add_child(cost_title)
	var pips := HBoxContainer.new()
	pips.alignment = BoxContainer.ALIGNMENT_CENTER
	pips.add_theme_constant_override("separation", 4)
	cost_col.add_child(pips)
	for i in int(gem_opt.get("cost", 0)):
		var pip := ColorRect.new()
		pip.color = GOLD
		pip.custom_minimum_size = Vector2(8, 8)
		pips.add_child(pip)

	var action_button := Button.new()
	action_button.custom_minimum_size = Vector2(118, 44)
	action_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_power_button(action_button, equipped)
	action_button.pressed.connect(func() -> void:
		_toggle_power(power_id)
		_refresh()
	)
	row.add_child(action_button)
	return card

## La plaque de pierre des boutons du menu : dorée quand le vitrail est équipé.
func _style_power_button(button: Button, equipped: bool) -> void:
	button.text = "EQUIPE" if equipped else "LIBRE"
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxTexture.new()
		style.texture = load("res://img/ui/menu_button_%s.png" % ("hover" if equipped and state == "normal" else state))
		style.set_texture_margin_all(18.0)
		button.add_theme_stylebox_override(state, style)
	button.add_theme_font_override("font", PIXEL_FONT)
	button.add_theme_font_size_override("font_size", 9)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(key, GOLD if equipped else DIM)

func _toggle_power(power_id: int) -> void:
	if GameState.is_power_equipped(power_id):
		GameState.unequip_power(power_id)
		_set_feedback("")
		return
	var reason := GameState.equip_block_reason(power_id)
	if reason == "":
		GameState.equip_power(power_id)
	_set_feedback(reason)

func _set_feedback(message: String) -> void:
	if feedback_label == null:
		return
	feedback_label.text = UIThemeBuilder.pixel_text(message)
