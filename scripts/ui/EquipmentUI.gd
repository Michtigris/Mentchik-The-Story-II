extends CanvasLayer
## Menu des Vitraux : une liste courte (numéro, vitrail, nom, niveau, état), la jauge du budget de coût,
## et un panneau de détail pour le vitrail choisi (survolé, touché, ou choisi aux flèches / à la manette).
## Clavier : 1-9 équipe / retire directement, flèches + Entrée, I ou Échap ferme.
## Manette : croix haut / bas, A équipe / retire, B ferme, Select ouvre.
## Toucher : toucher une ligne montre son détail, toucher sa plaque équipe / retire.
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
var list_scroll: ScrollContainer
var feedback_label: Label
var gauge: CostGauge
var gauge_text: Label
var slots_row: HBoxContainer
var detail_box: VBoxContainer
var toast: PanelContainer
var toast_label: Label
var toast_tween: Tween
var selected := 0
var rows: Array[PanelContainer] = []
## Vitraux retirés tout seuls (montée de niveau au-delà du budget) : expliqué dans le détail.
var removed_over_budget := {}

const PIXEL_FONT = preload("res://fonts/PressStart2P-Regular.ttf")
const GOLD := Color(1.0, 0.88, 0.5)
const DIM := Color(0.55, 0.6, 0.78)
const RED := Color(1.0, 0.45, 0.38)
const TEXT := Color(0.84, 0.89, 0.98)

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
	margin.offset_top = 26.0
	margin.offset_bottom = -26.0
	root_vbox.add_theme_constant_override("separation", 8)
	for node_name in ["Spacer1", "PowerList", "Spacer2", "Spacer3", "Separator2", "DescriptionTitle", "DescriptionList", "Status"]:
		if root_vbox.has_node(node_name):
			root_vbox.get_node(node_name).visible = false
	var title: Label = root_vbox.get_node("Title")
	title.text = "VITRAUX"
	_pixelize(title, 24, GOLD)
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.07))
	var rule: ColorRect = root_vbox.get_node("Separator")
	rule.color = Color(1.0, 0.85, 0.35, 0.45)
	rule.custom_minimum_size = Vector2(0, 3)
	var hint: Label = root_vbox.get_node("Hint")
	hint.text = _hint_text()
	_pixelize(hint, 8, DIM)
	shard_texture = _load_shard_texture()
	_setup_ui()
	_setup_toast()
	_ensure_gamepad_open()
	ui_open_sfx.stream = AudioSynth.make_ui_open()
	ui_close_sfx.stream = AudioSynth.make_ui_close()
	GameState.powers_changed.connect(_refresh)
	GameState.progression_changed.connect(_refresh)
	GameState.level_reward_granted.connect(_on_level_reward_granted)
	GameState.gem_removed_over_budget.connect(_on_gem_removed_over_budget)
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
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pixelize(label, font_size, color)
	return label

func _text_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

## Aide du haut : les touches au clavier, les gestes sur téléphone.
func _hint_text() -> String:
	if TouchControls.touch_mode:
		return "TOUCHE UN VITRAIL : DETAIL    SA PLAQUE : EQUIPER / RETIRER"
	return "1-9 OU FLECHES + ENTREE : EQUIPER / RETIRER    I : FERMER"

## La manette n'a pas de touche pour ouvrir le menu : Select l'ouvre (dans le menu, croix, A et B suffisent).
func _ensure_gamepad_open() -> void:
	if not InputMap.has_action("open_equipment"):
		return
	for ev in InputMap.action_get_events("open_equipment"):
		if ev is InputEventJoypadButton:
			return
	var joy := InputEventJoypadButton.new()
	joy.button_index = JOY_BUTTON_BACK
	InputMap.action_add_event("open_equipment", joy)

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
		return

	if not panel.visible:
		return

	if event.is_action_pressed("ui_cancel"):
		_play_panel_transition(false)
		panel_visibility_changed.emit(false)
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_down", true):
		select_index(selected + 1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_up", true):
		select_index(selected - 1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_accept"):
		_toggle_by_index(selected)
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
	if index < 0 or index >= GameState.unlocked_powers.size():
		return
	selected = index
	var power_id: int = GameState.unlocked_powers[index]
	_toggle_power(power_id)
	_refresh()

## Choisit le vitrail dont on montre le détail (et l'aperçu de son coût dans la jauge).
func select_index(index: int) -> void:
	var count := GameState.unlocked_powers.size()
	if count == 0:
		return
	index = clampi(index, 0, count - 1)
	if index == selected and not rows.is_empty():
		return
	selected = index
	_update_selection()

func _refresh() -> void:
	list_label.visible = false
	description_list_label.visible = false
	selected = clampi(selected, 0, maxi(0, GameState.unlocked_powers.size() - 1))
	_refresh_cards()
	_update_selection()

func _on_level_reward_granted(reward_data: Dictionary) -> void:
	var power_id: int = reward_data.get("new_power_id", -1)
	if power_id == -1:
		last_reward_text = ""
	else:
		last_reward_text = "Derniere gemme: %s niveau %d" % [GemData.gem_name(power_id), GameState.gem_level(power_id)]
		var index := GameState.unlocked_powers.find(power_id)
		if index >= 0:
			selected = index                       # on ouvre le menu sur le vitrail gagné
	_refresh()

## Montée de niveau : le nouveau coût ne rentre plus, le vitrail est retiré. Un message le dit tout de suite.
func _on_gem_removed_over_budget(power_id: int) -> void:
	removed_over_budget[power_id] = true
	show_toast("%s RETIRE : SON COUT (%d) DEPASSE TON BUDGET." % [GemData.gem_name(power_id), GameState.gem_cost(power_id)], GemData.gem_color(power_id))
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

# ------------------------------------------------------------------ construction

func _setup_ui() -> void:
	# Le budget : « COÛT », la jauge, le compte, puis les trois emplacements.
	var budget_row := HBoxContainer.new()
	budget_row.name = "BudgetRow"
	budget_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(budget_row)
	root_vbox.move_child(budget_row, root_vbox.get_node("Separator").get_index() + 1)
	var cost_title := _pixel_label("COUT", 10, GOLD)
	cost_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	budget_row.add_child(cost_title)
	gauge = CostGauge.new()
	gauge.custom_minimum_size = Vector2(0, 24)
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	budget_row.add_child(gauge)
	gauge_text = _pixel_label("", 10, GOLD)
	gauge_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	budget_row.add_child(gauge_text)
	slots_row = HBoxContainer.new()
	slots_row.add_theme_constant_override("separation", 4)
	slots_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	budget_row.add_child(slots_row)

	feedback_label = Label.new()
	feedback_label.name = "FeedbackLabel"
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pixelize(feedback_label, 8, RED)
	root_vbox.add_child(feedback_label)

	list_scroll = ScrollContainer.new()
	list_scroll.name = "ListScroll"
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(list_scroll)
	cards_container = VBoxContainer.new()
	cards_container.name = "CardsContainer"
	cards_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_container.add_theme_constant_override("separation", 4)
	list_scroll.add_child(cards_container)

	var detail := PanelContainer.new()
	detail.name = "Detail"
	detail.custom_minimum_size = Vector2(0, 176)
	detail.add_theme_stylebox_override("panel", _box_style("res://img/ui/fin_case.png", 9.0, 16.0, 12.0))
	root_vbox.add_child(detail)
	detail_box = VBoxContainer.new()
	detail_box.add_theme_constant_override("separation", 6)
	detail.add_child(detail_box)
	root_vbox.move_child(feedback_label, -1)       # un refus s'affiche tout en bas, sous le détail

## Message court en haut de l'écran, même menu fermé (vitrail retiré par une montée de niveau).
func _setup_toast() -> void:
	toast = PanelContainer.new()
	toast.name = "Toast"
	toast.process_mode = Node.PROCESS_MODE_ALWAYS   # s'efface aussi pendant le choix d'un style (jeu en pause)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.add_theme_stylebox_override("panel", _box_style("res://img/ui/fin_case.png", 9.0, 18.0, 12.0))
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.visible = false
	add_child(toast)
	toast_label = _pixel_label("", 10, RED)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_child(toast_label)

func show_toast(text: String, color: Color = RED) -> void:
	if toast == null:
		return
	toast_label.text = UIThemeBuilder.pixel_text(text)
	toast_label.add_theme_color_override("font_color", color.lightened(0.3))
	toast.visible = true
	toast.reset_size()
	var view := toast.get_viewport_rect().size
	toast.position = Vector2(roundf((view.x - toast.size.x) * 0.5), 96.0)
	toast.modulate.a = 1.0
	if toast_tween != null and toast_tween.is_valid():
		toast_tween.kill()
	toast_tween = toast.create_tween()
	toast_tween.tween_interval(4.0)
	toast_tween.tween_property(toast, "modulate:a", 0.0, 0.5)
	toast_tween.tween_callback(func() -> void: toast.visible = false)

func _refresh_cards() -> void:
	if cards_container == null:
		return
	for child in cards_container.get_children():
		child.queue_free()
	rows.clear()
	if GameState.unlocked_powers.is_empty():
		var empty_label := _text_label("Aucun vitrail pour le moment.\nBats le boss d'un niveau pour en gagner un.", 15, TEXT)
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cards_container.add_child(empty_label)
		return
	for i in GameState.unlocked_powers.size():
		var power_id: int = GameState.unlocked_powers[i]
		var row := _build_power_row(power_id, i)
		rows.append(row)
		cards_container.add_child(row)

## État d'un vitrail pour sa plaque : EQUIPE, LIBRE, TROP CHER (ne rentre pas dans le budget) ou PLEIN (3 portés).
func _state_of(power_id: int) -> String:
	if GameState.is_power_equipped(power_id):
		return "equipped"
	if GameState.gem_cost(power_id) > GameState.free_budget():
		return "too_expensive"
	if not GameState.can_equip_more():
		return "full"
	return "free"

## Une ligne courte par vitrail : numéro, éclat, nom, niveau, plaque d'état (qui équipe / retire).
func _build_power_row(power_id: int, index: int) -> PanelContainer:
	var state := _state_of(power_id)
	var equipped := state == "equipped"
	var color := GemData.gem_color(power_id)
	var row := PanelContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_theme_stylebox_override("panel", _box_style("res://img/ui/fin_case.png", 9.0, 12.0, 4.0))
	row.mouse_entered.connect(func() -> void: select_index(index))
	row.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			select_index(index)
	)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var marker := ColorRect.new()                   # barre d'or : le vitrail choisi
	marker.name = "Marker"
	marker.custom_minimum_size = Vector2(5, 26)
	marker.color = GOLD
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(marker)

	var number := _pixel_label(str(index + 1), 12, GOLD if equipped else DIM)
	number.custom_minimum_size = Vector2(16, 0)
	number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(number)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(28, 28)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.texture = shard_texture
	icon.modulate = color.lightened(0.15) if equipped else Color(color.r, color.g, color.b, 0.55)
	line.add_child(icon)
	var name_label := _pixel_label(GemData.gem_name(power_id), 11, color.lightened(0.35))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(name_label)
	var level_label := _pixel_label("NIV.%d" % GameState.gem_level(power_id), 9, DIM)
	level_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(level_label)

	var button := Button.new()
	button.custom_minimum_size = Vector2(124, 36)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_power_button(button, state)
	button.mouse_entered.connect(func() -> void: select_index(index))
	button.pressed.connect(func() -> void: _toggle_by_index(index))
	line.add_child(button)
	return row

## La plaque de pierre des boutons du menu : dorée quand le vitrail est équipé, rouge s'il coûte trop.
func _style_power_button(button: Button, state: String) -> void:
	var equipped := state == "equipped"
	var texts := {"equipped": "EQUIPE", "free": "LIBRE", "too_expensive": "TROP CHER", "full": "3 PORTES"}
	button.text = texts[state]
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed"]:
		var style := StyleBoxTexture.new()
		style.texture = load("res://img/ui/menu_button_%s.png" % ("hover" if equipped and st == "normal" else st))
		style.set_texture_margin_all(18.0)
		button.add_theme_stylebox_override(st, style)
	button.add_theme_font_override("font", PIXEL_FONT)
	button.add_theme_font_size_override("font_size", 8)
	var font_color: Color = GOLD if equipped else (RED if state == "too_expensive" else DIM)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(key, font_color)

# ------------------------------------------------------------------ sélection, jauge et détail

func _update_selection() -> void:
	var has_any := not GameState.unlocked_powers.is_empty()
	var power_id: int = GameState.unlocked_powers[selected] if has_any else -1
	for i in rows.size():
		if not is_instance_valid(rows[i]):
			continue
		var on := i == selected
		var style := _box_style("res://img/ui/fin_case.png", 9.0, 12.0, 4.0)
		style.modulate_color = Color(1.25, 1.12, 0.75) if on else Color(1, 1, 1)
		rows[i].add_theme_stylebox_override("panel", style)
		rows[i].modulate = Color(1, 1, 1) if on else Color(0.8, 0.8, 0.86)
		var marker := rows[i].find_child("Marker", true, false) as ColorRect
		if marker != null:
			marker.self_modulate.a = 1.0 if on else 0.0
	if has_any and selected < rows.size() and is_instance_valid(rows[selected]) and list_scroll != null:
		list_scroll.ensure_control_visible(rows[selected])
	_update_gauge(power_id)
	_update_detail(power_id)

func _update_gauge(power_id: int) -> void:
	var used := GameState.equipped_cost()
	var budget := GameState.cost_budget()
	var preview := 0
	var highlight_from := -1
	var highlight_len := 0
	if power_id >= 0:
		if GameState.is_power_equipped(power_id):
			highlight_from = 0                      # ses points dans la jauge : ce qu'on libère en le retirant
			for id in GameState.equipped_powers:
				if id == power_id:
					break
				highlight_from += GameState.gem_cost(id)
			highlight_len = GameState.gem_cost(power_id)
		else:
			preview = GameState.gem_cost(power_id)
	gauge.set_values(budget, used, preview, highlight_from, highlight_len)
	if preview > 0:
		gauge_text.text = "%d+%d/%d" % [used, preview, budget]
		gauge_text.add_theme_color_override("font_color", RED if used + preview > budget else GOLD)
	else:
		gauge_text.text = "%d/%d" % [used, budget]
		gauge_text.add_theme_color_override("font_color", GOLD)
	for child in slots_row.get_children():
		child.queue_free()
	for i in GemData.MAX_EQUIPPED:                  # les 3 emplacements : couleur du vitrail porté
		var slot := ColorRect.new()
		slot.custom_minimum_size = Vector2(12, 18)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.color = GemData.gem_color(GameState.equipped_powers[i]).lightened(0.15) if i < GameState.equipped_powers.size() else Color(0.12, 0.13, 0.22)
		slots_row.add_child(slot)

## Panneau de détail : nom, niveau et style, effet, coût, ce qui empêche de l'équiper, prochain niveau.
func _update_detail(power_id: int) -> void:
	for child in detail_box.get_children():
		child.queue_free()
	if power_id < 0:
		return
	var color := GemData.gem_color(power_id)
	var level := GameState.gem_level(power_id)
	var opt := GameState.gem_option(power_id)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	detail_box.add_child(head)
	var name_label := _pixel_label(GemData.gem_name(power_id), 13, color.lightened(0.35))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var opt_name := String(opt.get("name", ""))
	var sub := "NIVEAU %d" % level
	if opt_name != "" and opt_name != GemData.gem_name(power_id):
		sub += " - " + opt_name
	head.add_child(_pixel_label(sub, 9, GOLD))
	detail_box.add_child(_text_label(String(opt.get("desc", "")), 15, TEXT))

	var cost_line := HBoxContainer.new()
	cost_line.add_theme_constant_override("separation", 8)
	detail_box.add_child(cost_line)
	var cost := int(opt.get("cost", 0))
	var cost_label := _pixel_label("COUT %d" % cost, 9, GOLD)
	cost_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cost_line.add_child(cost_label)
	var state := _state_of(power_id)
	var note := ""
	var note_color := DIM
	match state:
		"equipped":
			note = "Équipé. Le retirer libère %d de budget." % cost
			note_color = GOLD
		"too_expensive":
			note = "Coût trop élevé : il reste %d de budget. Retire un vitrail, ou gagne du budget (3 étoiles en fin de niveau : +1)." % maxi(0, GameState.free_budget())
			note_color = RED
		"full":
			note = "Tu portes déjà %d vitraux : retires-en un pour l'équiper." % GemData.MAX_EQUIPPED
			note_color = RED
		_:
			note = "Il rentre dans ton budget."
	if state != "equipped" and removed_over_budget.has(power_id):
		note = "Retiré tout seul : en montant de niveau, son coût a dépassé ton budget. " + note
	var note_label := _text_label(note, 13, note_color)
	note_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cost_line.add_child(note_label)

	var next_text := ""
	if level >= GemData.MAX_GEM_LEVEL:
		next_text = "Niveau maximum."
	else:
		var opts := GemData.options(power_id, level + 1)
		var listing := ""
		for i in opts.size():
			if i > 0:
				listing += " ou " if i == opts.size() - 1 else ", "
			listing += "%s (coût %d)" % [String(opts[i].get("name", "")), int(opts[i].get("cost", 0))]
		next_text = "Niveau %d : %s." % [level + 1, listing]
		if opts.size() > 1:
			next_text += " Tu choisiras."
	detail_box.add_child(_text_label("Prochain niveau - " + next_text, 12, DIM))

func _toggle_power(power_id: int) -> void:
	if GameState.is_power_equipped(power_id):
		GameState.unequip_power(power_id)
		_set_feedback("")
		return
	var reason := GameState.equip_block_reason(power_id)
	if reason == "":
		GameState.equip_power(power_id)
		removed_over_budget.erase(power_id)
	_set_feedback(reason)

func _set_feedback(message: String) -> void:
	if feedback_label == null:
		return
	feedback_label.text = UIThemeBuilder.pixel_text(message)

## Jauge du budget de coût : une case par point de budget (elle s'allonge quand le budget grandit).
## Or plein : coût des vitraux portés. Or clair : aperçu du vitrail choisi s'il rentre ; rouge s'il dépasse
## (les cases en trop débordent à droite). Contour blanc : les points du vitrail choisi, s'il est porté.
class CostGauge extends Control:
	const GOLD := Color(1.0, 0.84, 0.32)
	const GOLD_DARK := Color(0.55, 0.38, 0.12)
	const EMPTY := Color(0.07, 0.08, 0.16)
	const RED := Color(0.95, 0.3, 0.25)
	var budget := 0
	var used := 0
	var preview := 0
	var hl_from := -1
	var hl_len := 0

	func set_values(b: int, u: int, p: int, from: int, length: int) -> void:
		budget = b
		used = u
		preview = p
		hl_from = from
		hl_len = length
		queue_redraw()

	func _draw() -> void:
		var total := maxi(budget, used + preview)
		if total <= 0:
			return
		var h := size.y
		var gap := 3.0
		var cell := clampf(floorf((size.x - 6.0 - gap * float(total - 1)) / float(total)), 4.0, 30.0)
		var bar_w := cell * budget + gap * maxi(0, budget - 1)
		# Le cadre : pierre sombre cerclée d'or, de la largeur du budget seulement.
		if budget > 0:
			draw_rect(Rect2(0, 0, bar_w + 6.0, h), Color(0.02, 0.02, 0.06))
			draw_rect(Rect2(0, 0, bar_w + 6.0, h), GOLD_DARK, false, 2.0)
		for i in total:
			var r := Rect2(3.0 + i * (cell + gap), 3.0, cell, h - 6.0)
			var inside := i < budget
			var c := EMPTY
			if i < used:
				c = GOLD if inside else RED
			elif i < used + preview:
				c = Color(1.0, 0.93, 0.62, 0.8) if used + preview <= budget else RED
			draw_rect(r, c)
			if i < used and inside:
				draw_rect(Rect2(r.position, Vector2(r.size.x, 2.0)), Color(1.0, 0.96, 0.75))   # reflet du haut
			if not inside:
				draw_rect(r, Color(1.0, 0.6, 0.5), false, 1.0)
			elif i >= used:
				draw_rect(r, Color(0.35, 0.3, 0.2), false, 1.0)
			if hl_from >= 0 and i >= hl_from and i < hl_from + hl_len:
				draw_rect(r.grow(1.0), Color(1, 1, 1), false, 2.0)
