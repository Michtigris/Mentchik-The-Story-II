extends CanvasLayer
## Menu de choix du sandevistan (touche M). Met le jeu en pause tant qu'il est ouvert.

const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")

const MODEL_COLORS := {
	"militech": Color(1.0, 0.85, 0.3),
	"falcon": Color(0.4, 0.85, 1.0),
	"david": Color(1.0, 0.35, 0.75),
}

var backdrop: ColorRect
var buttons: Dictionary = {}

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_set_open(false)

func _build_ui() -> void:
	backdrop = ColorRect.new()
	backdrop.color = Color(0.0, 0.02, 0.06, 0.8)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(460, 0)
	center.add_child(box)

	var title := Label.new()
	title.text = "Sandevistan"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)

	for i in SandevistanTime.MODEL_ORDER.size():
		var id: String = SandevistanTime.MODEL_ORDER[i]
		var m: Dictionary = SandevistanTime.MODELS[id]
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 64)
		b.text = "%d. %s  —  ralenti %d %%  ·  %d s  ·  recharge %d s" % [
			i + 1, m["name"], roundi(float(m["slow"]) * 100.0), int(m["duration"]), int(m["cooldown"])]
		b.add_theme_color_override("font_color", MODEL_COLORS.get(id, Color.WHITE))
		b.pressed.connect(_select.bind(id))
		box.add_child(b)
		buttons[id] = b

	var hint := Label.new()
	hint.text = "1-3 ou clic pour choisir · M / Échap pour fermer"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = Color(1, 1, 1, 0.6)
	box.add_child(hint)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_M:
		_set_open(not backdrop.visible)
		get_viewport().set_input_as_handled()
		return
	if not backdrop.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		_set_open(false)
	else:
		var index: int = int(event.keycode - KEY_1)
		if index >= 0 and index < SandevistanTime.MODEL_ORDER.size():
			_select(SandevistanTime.MODEL_ORDER[index])
	get_viewport().set_input_as_handled()

func _select(id: String) -> void:
	GameState.sandevistan_model = id
	SaveSystem.save_game()
	_refresh()

func _refresh() -> void:
	for id in buttons:
		var b: Button = buttons[id]
		var chosen: bool = id == GameState.sandevistan_model
		b.text = b.text.trim_suffix("  ✔") + ("  ✔" if chosen else "")
		b.modulate = Color(1, 1, 1, 1.0 if chosen else 0.55)

func _set_open(open: bool) -> void:
	backdrop.visible = open
	get_tree().paused = open
	if open:
		_refresh()
		var b: Button = buttons.get(GameState.sandevistan_model)
		if b:
			b.grab_focus()

func _exit_tree() -> void:
	if backdrop and backdrop.visible:
		get_tree().paused = false
