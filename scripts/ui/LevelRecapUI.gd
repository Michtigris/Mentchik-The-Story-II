extends CanvasLayer
## Écran de fin de niveau : étoiles, ennemis, score, temps, case « gain » (gemme, point de coût), puis trois boutons.
##   R       refaire le niveau (on repart de la sauvegarde d'avant le niveau : sans retour)
##   Entrée  niveau suivant
##   Échap   menu

signal next_pressed
signal replay_pressed
signal menu_pressed

const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")
const GemData = preload("res://scripts/core/GemData.gd")
const GOLD := Color(1.0, 0.88, 0.5)
const DIM := Color(0.55, 0.6, 0.78)
const INK := Color(0.02, 0.02, 0.07)
const INPUT_DELAY_MS := 600

## Plaque de pierre cerclée d'or (celle des boutons du menu) avec une icône en pixels :
## "replay" flèche en rond, "next" triangle, "menu" maison.
class IconButton extends Button:
	var kind := "next"
	var glyph: TextureRect
	var tint := Color(1.0, 0.88, 0.5):
		set(value):
			tint = value
			if glyph != null:
				glyph.modulate = tint

	func _ready() -> void:
		glyph = TextureRect.new()
		glyph.texture = load("res://img/ui/fin_%s.png" % kind)
		glyph.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glyph.modulate = tint
		add_child(glyph)
		glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glyph.offset_top = 13.0                # 39 px de haut : l'icône de 13 px, agrandie trois fois
		glyph.offset_bottom = -14.0

## Trois étoiles en pixels : dorées quand elles sont gagnées, en creux sinon. Elles apparaissent une à une.
class StarRow extends Control:
	const STEP := 76.0
	const ZOOM := 4.0
	const FULL: Texture2D = preload("res://img/ui/fin_etoile.png")
	const EMPTY: Texture2D = preload("res://img/ui/fin_etoile_vide.png")
	var shown := 0.0

	func set_shown(value: float) -> void:
		shown = value
		queue_redraw()

	func _draw() -> void:
		var star_size: Vector2 = FULL.get_size() * ZOOM
		for i in 3:
			var center := Vector2(STEP * (i + 0.5), size.y * 0.5 - (8.0 if i == 1 else 0.0))    # celle du milieu, un peu plus haut
			var fill := clampf(shown - i, 0.0, 1.0)
			draw_texture_rect(EMPTY, Rect2((center - star_size * 0.5).floor(), star_size), false)
			if fill > 0.0:
				var zoom := floorf(ZOOM * (1.0 + sin(fill * PI))) if fill < 1.0 else ZOOM      # elle surgit en grand, puis se pose
				var pop: Vector2 = FULL.get_size() * zoom
				draw_texture_rect(FULL, Rect2((center - pop * 0.5).floor(), pop), false, Color(1, 1, 1, minf(1.0, fill * 3.0)))

var data: Dictionary = {}
var buttons: Dictionary = {}
var replay_hint: Label            # ligne de confirmation, au-dessus des boutons
var star_display: StarRow
var pixel_font: Font
var replay_armed := false
var opened_at_ms := 0
var done := false

func setup(recap: Dictionary) -> void:
	data = recap

func _ready() -> void:
	layer = 55
	add_to_group("modal_ui")           # boutons tactiles cachés : ici on touche les boutons de l'écran
	opened_at_ms = Time.get_ticks_msec()
	pixel_font = UIThemeBuilder.make_menu_title_font()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UIThemeBuilder.build_theme()
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(root)
	var veil := ColorRect.new()
	veil.color = Color(0.01, 0.02, 0.06, 0.0)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box_style("res://img/ui/fin_cadre.png", 36.0, 34.0, 32.0))
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	# Le titre, entre deux filets d'or.
	var title := _label("NIVEAU %d" % int(data.get("level", 1)), 30, GOLD)
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", INK)
	box.add_child(title)
	var banner := HBoxContainer.new()
	banner.add_theme_constant_override("separation", 14)
	box.add_child(banner)
	banner.add_child(_rule())
	banner.add_child(_label("VICTOIRE", 12, Color(0.88, 0.92, 1.0)))
	banner.add_child(_rule())

	# Les étoiles (d'après le score du niveau) ; trois étoiles : un point de coût en plus.
	var stars := clampi(int(data.get("stars", 1)), 1, 3)
	star_display = StarRow.new()
	star_display.custom_minimum_size = Vector2(3 * StarRow.STEP, 84)
	star_display.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(star_display)
	var star_tween := create_tween()
	star_tween.tween_interval(0.45)
	star_tween.tween_method(star_display.set_shown, 0.0, float(stars), 0.35 * stars)
	var bonus := bool(data.get("bonus", false))
	box.add_child(_label("3 ETOILES : +1 POINT DE COUT" if not bonus else "3 ETOILES !", 10, GOLD if bonus else DIM))

	# Les chiffres du niveau, dans une case en creux.
	var stats := PanelContainer.new()
	stats.add_theme_stylebox_override("panel", _box_style("res://img/ui/fin_case.png", 9.0, 20.0, 14.0))
	box.add_child(stats)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	stats.add_child(grid)
	_stat_row(grid, "hud_deaths", "ENNEMIS TUES", int(data.get("kills", 0)), "%d", "TOTAL %d" % int(data.get("total_kills", 0)), 0.2)
	_stat_row(grid, "hud_score", "SCORE", int(data.get("score_gain", 0)), "%+d", "TOTAL %d" % int(data.get("total_score", 0)), 0.45)
	var seconds := int(round(float(data.get("time", 0.0))))
	_stat_row(grid, "hud_time", "TEMPS", -1, "%d:%02d" % [seconds / 60, seconds % 60], "", 0.0)
	_stat_row(grid, "hud_tomb", "MORTS", int(data.get("deaths", 0)), "%d", "", 0.7)

	# La case « gain » : la gemme gagnée dans sa couleur, le point de coût, et la touche du menu des Vitraux.
	var gem_id := int(data.get("gem_id", -1))
	if gem_id >= 0 or bonus:
		var gain_color: Color = GemData.gem_color(gem_id).lightened(0.35) if gem_id >= 0 else GOLD
		var heading := HBoxContainer.new()
		heading.add_theme_constant_override("separation", 14)
		box.add_child(heading)
		heading.add_child(_rule(gain_color))
		heading.add_child(_label("GAIN", 11, gain_color))
		heading.add_child(_rule(gain_color))
		var gain := PanelContainer.new()
		gain.add_theme_stylebox_override("panel", _box_style("res://img/ui/fin_case.png", 9.0, 20.0, 12.0))
		box.add_child(gain)
		var gain_box := VBoxContainer.new()
		gain_box.add_theme_constant_override("separation", 10)
		gain.add_child(gain_box)
		if gem_id >= 0:
			var gem_row := HBoxContainer.new()
			gem_row.alignment = BoxContainer.ALIGNMENT_CENTER
			gem_row.add_theme_constant_override("separation", 14)
			gain_box.add_child(gem_row)
			var icon := TextureRect.new()
			icon.texture = load("res://img/shard.png")
			icon.custom_minimum_size = Vector2(44, 44)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.modulate = GemData.gem_color(gem_id).lightened(0.15)
			gem_row.add_child(icon)
			gem_row.add_child(_label("%s  NIV. %d" % [UIThemeBuilder.pixel_text(GemData.gem_name(gem_id)), int(data.get("gem_level", 1))], 16, gain_color))
		if gem_id >= 0 and bool(data.get("auto_equipped", false)):
			gain_box.add_child(_label(UIThemeBuilder.pixel_text("Équipé automatiquement"), 10, gain_color))
		elif gem_id >= 0 and not GemData.can_auto_equip(gem_id) and not GameState.is_power_equipped(gem_id):
			gain_box.add_child(_label(UIThemeBuilder.pixel_text("À équiper toi-même"), 10, gain_color))
		if bonus:
			gain_box.add_child(_label("+1 POINT DE COUT", 11, GOLD))
		# Les points de coût du niveau sont déjà acquis : on montre ce qui est utilisé sur le budget.
		gain_box.add_child(_label("COUT DES VITRAUX : %d / %d" % [int(data.get("cost_used", 0)), int(data.get("budget", 0))], 10, GOLD))
		var key_row := HBoxContainer.new()
		key_row.alignment = BoxContainer.ALIGNMENT_CENTER
		key_row.add_theme_constant_override("separation", 10)
		gain_box.add_child(key_row)
		key_row.add_child(_key_cap(TouchControls.key_label(_equipment_key())))
		key_row.add_child(_label("MENU DES VITRAUX", 10, DIM))

	# Les trois boutons, tout en bas.
	replay_hint = _label("", 9, Color(1.0, 0.5, 0.45))
	replay_hint.custom_minimum_size = Vector2(0, 22)
	replay_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	box.add_child(replay_hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	box.add_child(row)
	_add_button(row, "replay")
	if String(data.get("next", "")) != "":
		_add_button(row, "next")
	_add_button(row, "menu")

	# Apparition.
	panel.modulate.a = 0.0
	panel.pivot_offset = Vector2(310, 240)
	panel.scale = Vector2(0.9, 0.9)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(veil, "color:a", 0.7, 0.3)
	tween.tween_property(panel, "modulate:a", 1.0, 0.25)
	tween.tween_property(panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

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

## Tout le texte de l'écran est en pixels, comme le menu.
func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", pixel_font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

## Un filet de 3 px qui prend la place libre.
func _rule(color: Color = Color(1.0, 0.85, 0.35)) -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(color.r, color.g, color.b, 0.45)
	line.custom_minimum_size = Vector2(0, 3)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return line

## Ligne de chiffres : icône, nom, valeur qui défile de 0 à sa valeur (value = -1 : texte fixe), total.
func _stat_row(grid: GridContainer, icon_name: String, title: String, value: int, format: String, extra: String, delay: float) -> void:
	var icon := TextureRect.new()
	icon.texture = load("res://img/ui/%s.png" % icon_name)
	icon.custom_minimum_size = Vector2(22, 22)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	grid.add_child(icon)
	var name_label := _label(title, 12, DIM)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_label.custom_minimum_size = Vector2(150, 0)
	grid.add_child(name_label)
	var value_label := _label(format if value == -1 else format % 0, 16, Color.WHITE)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size = Vector2(120, 0)
	grid.add_child(value_label)
	var extra_label := _label(extra, 9, DIM)
	extra_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	extra_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(extra_label)
	if value != -1 and value != 0:
		var tween := create_tween()
		tween.tween_interval(0.3 + delay)
		tween.tween_method(_set_count.bind(value_label, format), 0.0, float(value), 0.6)

func _set_count(current: float, label: Label, format: String) -> void:
	label.text = format % int(round(current))

## Bouton à icône (les touches R, Entrée et Échap marchent toujours, sans être écrites).
func _add_button(row: HBoxContainer, kind: String) -> void:
	var button := IconButton.new()
	button.kind = kind
	button.custom_minimum_size = Vector2(120, 66)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxTexture.new()
		style.texture = load("res://img/ui/menu_button_%s.png" % state)
		style.set_texture_margin_all(18.0)
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(_press.bind(kind))
	row.add_child(button)
	buttons[kind] = button

## La touche qui ouvre le menu des Vitraux, telle qu'elle est réglée.
func _equipment_key() -> String:
	for event in InputMap.action_get_events("open_equipment"):
		if event is InputEventKey:
			var code: int = event.keycode if event.keycode != 0 else event.physical_keycode
			return OS.get_keycode_string(code).to_upper()
	return "I"

## Une touche dessinée, carrée : [I]
func _key_cap(text: String) -> PanelContainer:
	var cap := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.9, 0.92, 0.98)
	style.border_color = Color(0.45, 0.5, 0.62)
	style.set_border_width_all(3)
	style.border_width_bottom = 6
	style.content_margin_left = 9
	style.content_margin_right = 7
	style.content_margin_top = 5
	style.content_margin_bottom = 3
	cap.add_theme_stylebox_override("panel", style)
	cap.add_child(_label(text, 11, Color(0.1, 0.2, 0.36)))
	return cap

func _press(kind: String) -> void:
	if done or Time.get_ticks_msec() - opened_at_ms < INPUT_DELAY_MS:
		return
	if kind == "replay" and not replay_armed:
		# Refaire efface ce qui vient d'être gagné : on demande une seconde pression.
		replay_armed = true
		var button: IconButton = buttons["replay"]
		button.tint = Color(1.0, 0.4, 0.35)
		button.queue_redraw()
		replay_hint.text = "REFAIRE EFFACE CE GAIN. ENCORE UNE FOIS POUR CONFIRMER."
		return
	if kind == "next" and not buttons.has("next"):
		return
	done = true
	match kind:
		"replay":
			replay_pressed.emit()
		"next":
			next_pressed.emit()
		"menu":
			menu_pressed.emit()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var menu := get_tree().get_first_node_in_group("equipment_ui")
	if menu != null and menu.is_panel_open():           # le menu des Vitraux est ouvert par-dessus : ses touches à lui
		return
	if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		get_viewport().set_input_as_handled()
		_press("next")
	elif event.keycode == KEY_R:
		get_viewport().set_input_as_handled()
		_press("replay")
	elif event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_press("menu")
