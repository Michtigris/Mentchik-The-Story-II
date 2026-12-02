extends CanvasLayer
## Écran de fin de niveau : gemme gagnée, ennemis, score, temps, succès, puis trois boutons.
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

var data: Dictionary = {}
var buttons: Dictionary = {}
var replay_hint: Label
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

	# La gemme gagnée.
	var gem_id := int(data.get("gem_id", -1))
	if gem_id >= 0:
		var gem_row := HBoxContainer.new()
		gem_row.alignment = BoxContainer.ALIGNMENT_CENTER
		gem_row.add_theme_constant_override("separation", 12)
		box.add_child(gem_row)
		var icon := TextureRect.new()
		icon.texture = load("res://img/shard.png")
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.custom_minimum_size = Vector2(40, 40)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = GemData.gem_color(gem_id).lightened(0.15)
		gem_row.add_child(icon)
		gem_row.add_child(_label("%s  niv. %d" % [GemData.gem_name(gem_id), int(data.get("gem_level", 1))], 20, GemData.gem_color(gem_id).lightened(0.35)))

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

	# Succès du niveau.
	box.add_child(HSeparator.new())
	var badges := HBoxContainer.new()
	badges.alignment = BoxContainer.ALIGNMENT_CENTER
	badges.add_theme_constant_override("separation", 10)
	box.add_child(badges)
	badges.add_child(_badge("Sans mourir", bool(data.get("no_death", false))))
	badges.add_child(_badge("Intouchable", bool(data.get("untouched", false))))
	badges.add_child(_badge("Rapide", bool(data.get("fast", false))))
	var budget_text := "Budget %d" % int(data.get("budget", 0))
	if bool(data.get("bonus", false)):
		budget_text = "Succes : +1 cout   |   " + budget_text
	box.add_child(_label(budget_text, 14, GOLD if bool(data.get("bonus", false)) else DIM))

	# Les trois boutons.
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 34)
	box.add_child(row)
	replay_hint = _add_button(row, "replay", "R")
	if String(data.get("next", "")) != "":
		_add_button(row, "next", "Entree")
	_add_button(row, "menu", "Echap")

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

## Bouton à icône, avec sa touche écrite dessous. Renvoie le petit texte du dessous.
func _add_button(row: HBoxContainer, kind: String, key_text: String) -> Label:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	row.add_child(column)
	var button := IconButton.new()
	button.kind = kind
	button.custom_minimum_size = Vector2(96, 72)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_press.bind(kind))
	column.add_child(button)
	buttons[kind] = button
	var hint := _label(key_text, 13, DIM)
	column.add_child(hint)
	return hint

func _press(kind: String) -> void:
	if done or Time.get_ticks_msec() - opened_at_ms < INPUT_DELAY_MS:
		return
	if kind == "replay" and not replay_armed:
		# Refaire efface ce qui vient d'être gagné : on demande une seconde pression.
		replay_armed = true
		var button: IconButton = buttons["replay"]
		button.tint = Color(1.0, 0.4, 0.35)
		button.queue_redraw()
		replay_hint.text = "Sur ?"
		replay_hint.add_theme_color_override("font_color", Color(1.0, 0.5, 0.45))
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
