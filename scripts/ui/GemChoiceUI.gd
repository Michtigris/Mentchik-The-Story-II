extends CanvasLayer
## Écran de choix d'option quand une gemme passe niveau 2 ou 3.
## Choix définitif pour la partie. Met le jeu en pause tant qu'il est ouvert.

signal finished

const GemData = preload("res://scripts/core/GemData.gd")
const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")

var backdrop: ColorRect
var box: VBoxContainer
var current_gem := -1
var option_count := 0
var opened_at_ms := 0
const INPUT_DELAY_MS := 700   # évite de valider par accident (touche de saut encore enfoncée)

func _ready() -> void:
	layer = 60
	add_to_group("modal_ui")           # boutons tactiles cachés : ici on touche les cartes
	process_mode = Node.PROCESS_MODE_ALWAYS
	backdrop = ColorRect.new()
	backdrop.color = Color(0.0, 0.02, 0.06, 0.86)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)
	box = VBoxContainer.new()
	box.custom_minimum_size = Vector2(620, 0)
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	_show_next()

func _show_next() -> void:
	if GameState.pending_choices.is_empty():
		get_tree().paused = false
		finished.emit()
		queue_free()
		return
	get_tree().paused = true
	opened_at_ms = Time.get_ticks_msec()
	current_gem = int(GameState.pending_choices[0])
	for child in box.get_children():
		child.queue_free()
	var level := GameState.gem_level(current_gem)
	var color := GemData.gem_color(current_gem)
	var options := GemData.options(current_gem, level)
	option_count = options.size()

	var title := Label.new()
	title.text = "%s  -  NIVEAU %d" % [GemData.gem_name(current_gem).to_upper(), level]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", color)
	var font := UIThemeBuilder.make_menu_title_font()
	if font:
		title.add_theme_font_override("font", font)
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)

	var sub := Label.new()
	sub.text = "Choisis ton style. Ce choix est definitif pour cette partie."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate = Color(1, 1, 1, 0.75)
	box.add_child(sub)

	for i in options.size():
		var o: Dictionary = options[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 84)
		# Texte sur deux lignes : nom + coût, puis description.
		var lines := VBoxContainer.new()
		lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(lines)
		var head := Label.new()
		head.text = "%d.  %s   (cout %d)" % [i + 1, String(o.get("name", "")), int(o.get("cost", 0))]
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_theme_font_size_override("font_size", 18)
		head.add_theme_color_override("font_color", color.lightened(0.25))
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(head)
		var desc := Label.new()
		desc.text = String(o.get("desc", ""))
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 14)
		desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(desc)
		b.pressed.connect(_choose.bind(i))
		b.focus_mode = Control.FOCUS_NONE # pas de validation avec Espace / Entrée
		box.add_child(b)

	var hint := Label.new()
	hint.text = "Touche une carte" if TouchControls.touch_mode else "Touches 1-%d ou clic" % options.size()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = Color(1, 1, 1, 0.55)
	box.add_child(hint)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var index := _digit_index(event)
		if index >= 0 and index < option_count:
			_choose(index)
		get_viewport().set_input_as_handled()

## Chiffre pressé (rangée du haut quel que soit le clavier, ou pavé numérique). -1 sinon.
static func _digit_index(event: InputEventKey) -> int:
	if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
		return int(event.physical_keycode - KEY_1)
	if event.keycode >= KEY_KP_1 and event.keycode <= KEY_KP_9:
		return int(event.keycode - KEY_KP_1)
	return -1

func _choose(index: int) -> void:
	if current_gem < 0 or Time.get_ticks_msec() - opened_at_ms < INPUT_DELAY_MS:
		return
	var gem := current_gem
	current_gem = -1
	GameState.choose_gem_option(gem, index)
	# Équipe la gemme si c'est possible (place et coût).
	if not GameState.is_power_equipped(gem):
		GameState.equip_power(gem)
	_show_next()

func _exit_tree() -> void:
	get_tree().paused = false
