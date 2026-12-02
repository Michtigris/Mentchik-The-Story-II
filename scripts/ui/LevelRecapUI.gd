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
const DIM := Color(0.55, 0.58, 0.7)
const INPUT_DELAY_MS := 600

## Bouton carré avec une icône dessinée : "replay" flèche en rond, "next" triangle, "menu" maison.
class IconButton extends Button:
	var kind := "next"
	var tint := Color(1.0, 0.88, 0.5)

	func _draw() -> void:
		var c := size * 0.5
		match kind:
			"next":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-13, -18), c + Vector2(19, 0), c + Vector2(-13, 18)]), tint)
			"replay":
				var end_angle := deg_to_rad(210.0)
				draw_arc(c, 16.0, deg_to_rad(-60.0), end_angle, 24, tint, 5.0)
				var radial := Vector2(cos(end_angle), sin(end_angle))
				var tip := c + radial * 16.0
				var tangent := Vector2(-radial.y, radial.x)
				draw_colored_polygon(PackedVector2Array([tip + tangent * 13.0, tip + radial * 10.0, tip - radial * 10.0]), tint)
			"menu":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-21, -2), c + Vector2(0, -21), c + Vector2(21, -2)]), tint)
				draw_rect(Rect2(c + Vector2(-14, -2), Vector2(28, 19)), tint)
				draw_rect(Rect2(c + Vector2(-4, 6), Vector2(8, 11)), Color(0.05, 0.07, 0.15))

## Trois étoiles : pleines (dorées) quand elles sont gagnées, creuses sinon. Elles apparaissent une à une.
class StarRow extends Control:
	const STEP := 62.0
	var shown := 0.0

	func set_shown(value: float) -> void:
		shown = value
		queue_redraw()

	func _star(center: Vector2, radius: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in 10:
			var angle := -PI * 0.5 + i * PI / 5.0
			points.append(center + Vector2(cos(angle), sin(angle)) * (radius if i % 2 == 0 else radius * 0.45))
		return points

	func _draw() -> void:
		for i in 3:
			var center := Vector2(STEP * (i + 0.5), size.y * 0.5 + 2.0)
			var fill := clampf(shown - i, 0.0, 1.0)
			draw_colored_polygon(_star(center, 27.0), Color(0.03, 0.04, 0.09))
			draw_colored_polygon(_star(center, 22.0), Color(0.16, 0.18, 0.28))
			if fill > 0.0:
				var pop := 22.0 * (0.5 + 0.5 * fill) * (1.0 + 0.25 * sin(fill * PI))
				draw_colored_polygon(_star(center, pop), Color(1.0, 0.82, 0.25))
				draw_colored_polygon(_star(center + Vector2(-2, -3), pop * 0.5), Color(1.0, 0.95, 0.65))

var data: Dictionary = {}
var buttons: Dictionary = {}
var replay_hint: Label            # ligne de confirmation, au-dessus des boutons
var star_display: StarRow
var replay_armed := false
var opened_at_ms := 0
var done := false

func setup(recap: Dictionary) -> void:
	data = recap

func _ready() -> void:
	layer = 55
	opened_at_ms = Time.get_ticks_msec()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UIThemeBuilder.build_theme()
	add_child(root)
	var veil := ColorRect.new()
	veil.color = Color(0.01, 0.02, 0.06, 0.0)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIThemeBuilder.build_victory_panel_style())
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var title := _label("NIVEAU %d" % int(data.get("level", 1)), 30, GOLD)
	title.add_theme_font_override("font", UIThemeBuilder.make_menu_title_font())
	box.add_child(title)

	# Mentchik et ses étoiles (d'après le score du niveau) ; trois étoiles : un point de coût en plus.
	var stars := clampi(int(data.get("stars", 1)), 1, 3)
	var star_row := HBoxContainer.new()
	star_row.alignment = BoxContainer.ALIGNMENT_CENTER
	star_row.add_theme_constant_override("separation", 16)
	box.add_child(star_row)
	var hero := TextureRect.new()
	hero.texture = load("res://img/fx/icon_player.png")
	hero.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hero.custom_minimum_size = Vector2(60, 60)
	hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	star_row.add_child(hero)
	star_display = StarRow.new()
	star_display.custom_minimum_size = Vector2(3 * StarRow.STEP, 60)
	star_row.add_child(star_display)
	var star_tween := create_tween()
	star_tween.tween_interval(0.45)
	star_tween.tween_method(star_display.set_shown, 0.0, float(stars), 0.35 * stars)
	var bonus := bool(data.get("bonus", false))
	box.add_child(_label("3 étoiles : +1 point de coût" if not bonus else "3 étoiles !", 14, GOLD if bonus else DIM))

	box.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	_stat_row(grid, "Ennemis tués", int(data.get("kills", 0)), "%d", "total %d" % int(data.get("total_kills", 0)), 0.2)
	_stat_row(grid, "Score", int(data.get("score_gain", 0)), "%+d", "total %d" % int(data.get("total_score", 0)), 0.45)
	var seconds := int(round(float(data.get("time", 0.0))))
	_stat_row(grid, "Temps", -1, "%d:%02d" % [seconds / 60, seconds % 60], "", 0.0)
	_stat_row(grid, "Morts", int(data.get("deaths", 0)), "%d", "", 0.7)

	# La case « gain » : la gemme gagnée dans sa couleur, le point de coût, et la touche du menu des Vitraux.
	var gem_id := int(data.get("gem_id", -1))
	if gem_id >= 0 or bonus:
		var gain := PanelContainer.new()
		var gain_style := StyleBoxFlat.new()
		gain_style.bg_color = Color(0.06, 0.08, 0.16, 0.92)
		gain_style.border_color = GemData.gem_color(gem_id).lightened(0.1) if gem_id >= 0 else GOLD
		gain_style.set_border_width_all(2)
		gain_style.set_corner_radius_all(10)
		gain_style.content_margin_left = 16
		gain_style.content_margin_right = 16
		gain_style.content_margin_top = 10
		gain_style.content_margin_bottom = 12
		gain.add_theme_stylebox_override("panel", gain_style)
		box.add_child(gain)
		var gain_box := VBoxContainer.new()
		gain_box.add_theme_constant_override("separation", 8)
		gain.add_child(gain_box)
		gain_box.add_child(_label("GAIN", 13, DIM))
		if gem_id >= 0:
			var gem_row := HBoxContainer.new()
			gem_row.alignment = BoxContainer.ALIGNMENT_CENTER
			gem_row.add_theme_constant_override("separation", 12)
			gain_box.add_child(gem_row)
			var icon := TextureRect.new()
			icon.texture = load("res://img/shard.png")
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon.custom_minimum_size = Vector2(44, 44)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.modulate = GemData.gem_color(gem_id).lightened(0.15)
			gem_row.add_child(icon)
			gem_row.add_child(_label("%s  niv. %d" % [GemData.gem_name(gem_id), int(data.get("gem_level", 1))], 22, GemData.gem_color(gem_id).lightened(0.35)))
		if bonus:
			gain_box.add_child(_label("+1 point de coût   (budget %d)" % int(data.get("budget", 0)), 16, GOLD))
		var key_row := HBoxContainer.new()
		key_row.alignment = BoxContainer.ALIGNMENT_CENTER
		key_row.add_theme_constant_override("separation", 8)
		gain_box.add_child(key_row)
		key_row.add_child(_key_cap(_equipment_key()))
		key_row.add_child(_label("menu des Vitraux", 14, DIM))

	# Les trois boutons, tout en bas.
	replay_hint = _label("", 14, Color(1.0, 0.5, 0.45))
	replay_hint.custom_minimum_size = Vector2(0, 26)
	replay_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	box.add_child(replay_hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 34)
	box.add_child(row)
	_add_button(row, "replay")
	if String(data.get("next", "")) != "":
		_add_button(row, "next")
	_add_button(row, "menu")

	# Apparition.
	panel.modulate.a = 0.0
	panel.pivot_offset = Vector2(280, 200)
	panel.scale = Vector2(0.9, 0.9)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(veil, "color:a", 0.62, 0.3)
	tween.tween_property(panel, "modulate:a", 1.0, 0.25)
	tween.tween_property(panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

## Ligne de chiffres ; la valeur défile de 0 à sa valeur (value = -1 : texte fixe).
func _stat_row(grid: GridContainer, title: String, value: int, format: String, extra: String, delay: float) -> void:
	var name_label := _label(title, 18, DIM)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_label.custom_minimum_size = Vector2(150, 0)
	grid.add_child(name_label)
	var value_label := _label(format if value == -1 else format % 0, 22, Color.WHITE)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size = Vector2(110, 0)
	grid.add_child(value_label)
	var extra_label := _label(extra, 14, DIM)
	extra_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	extra_label.custom_minimum_size = Vector2(150, 0)
	grid.add_child(extra_label)
	if value != -1 and value != 0:
		var tween := create_tween()
		tween.tween_interval(0.3 + delay)
		tween.tween_method(_set_count.bind(value_label, format), 0.0, float(value), 0.6)

func _set_count(current: float, label: Label, format: String) -> void:
	label.text = format % int(round(current))

func _badge(text: String, earned: bool) -> PanelContainer:
	var chip := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.32, 0.25, 0.05, 0.95) if earned else Color(0.1, 0.11, 0.18, 0.9)
	style.border_color = GOLD if earned else Color(0.25, 0.27, 0.36)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	chip.add_theme_stylebox_override("panel", style)
	chip.add_child(_label(text, 14, GOLD if earned else Color(0.4, 0.42, 0.52)))
	return chip

## Bouton à icône (les touches R, Entrée et Échap marchent toujours, sans être écrites).
func _add_button(row: HBoxContainer, kind: String) -> void:
	var button := IconButton.new()
	button.kind = kind
	button.custom_minimum_size = Vector2(96, 72)
	button.focus_mode = Control.FOCUS_NONE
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

## Une touche dessinée : [I]
func _key_cap(text: String) -> PanelContainer:
	var cap := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.9, 0.92, 0.98)
	style.border_color = Color(0.45, 0.5, 0.62)
	style.set_border_width_all(2)
	style.border_width_bottom = 4
	style.set_corner_radius_all(5)
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	cap.add_theme_stylebox_override("panel", style)
	cap.add_child(_label(text, 15, Color(0.1, 0.2, 0.36)))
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
		replay_hint.text = "Refaire efface ce gain. Encore une fois pour confirmer."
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
	if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		get_viewport().set_input_as_handled()
		_press("next")
	elif event.keycode == KEY_R:
		get_viewport().set_input_as_handled()
		_press("replay")
	elif event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_press("menu")
