extends CanvasLayer
## Menu pause (Échap en jeu) : le jeu est figé (get_tree().paused), ce menu seul tourne.
## Trois petits boutons carrés en pixels, comme ceux de l'écran de fin :
##   Play   reprendre (Échap aussi)
##   Menu   retour au menu principal
##   Reset  recommencer le niveau
## Souris, clavier (flèches + Entrée) et tactile (le toucher arrive comme un clic de souris).

signal resume_pressed
signal menu_pressed
signal reset_pressed

const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")
const GOLD := Color(1.0, 0.88, 0.5)
const DIM := Color(0.55, 0.6, 0.78)
const KINDS := ["play", "menu", "reset"]
const CAPTIONS := {"play": "REPRENDRE", "menu": "MENU", "reset": "RECOMMENCER"}
const BUTTON_SIZE := 78.0

var buttons := {}
var caption: Label
var panel: PanelContainer
var veil: ColorRect
var opened_frame := -1

func _ready() -> void:
	layer = 65                          # sous la question du tutoriel (70) et les boutons tactiles (120)
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("modal_ui")            # boutons tactiles cachés : on touche les boutons du menu
	visible = false
	var font := UIThemeBuilder.make_menu_title_font()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(root)
	veil = ColorRect.new()
	veil.color = Color(0.01, 0.02, 0.06, 0.62)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	panel = PanelContainer.new()
	var frame := StyleBoxTexture.new()
	frame.texture = load("res://img/ui/fin_cadre.png")
	frame.set_texture_margin_all(36.0)
	frame.content_margin_left = 34.0
	frame.content_margin_right = 34.0
	frame.content_margin_top = 26.0
	frame.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", frame)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	var title := Label.new()
	title.text = "PAUSE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", font)
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_constant_override("outline_size", 8)
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.07))
	box.add_child(title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	box.add_child(row)
	for kind in KINDS:
		row.add_child(_make_button(kind))
	var list: Array = KINDS.map(func(k: String) -> Button: return buttons[k])
	for i in list.size():                # gauche / droite font le tour ; haut / bas ne sortent pas du menu
		var b: Button = list[i]
		b.focus_neighbor_left = b.get_path_to(list[(i - 1 + list.size()) % list.size()])
		b.focus_neighbor_right = b.get_path_to(list[(i + 1) % list.size()])
		b.focus_neighbor_top = b.get_path_to(b)
		b.focus_neighbor_bottom = b.get_path_to(b)
		b.focus_next = b.focus_neighbor_right
		b.focus_previous = b.focus_neighbor_left
	caption = Label.new()
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_override("font", font)
	caption.add_theme_font_size_override("font_size", 11)
	caption.add_theme_color_override("font_color", DIM)
	box.add_child(caption)

## Petit bouton carré : la plaque de pierre des menus et une icône en pixels (13 px, agrandie trois fois).
func _make_button(kind: String) -> Button:
	var button := Button.new()
	button.name = kind.capitalize()
	button.custom_minimum_size = Vector2(BUTTON_SIZE, BUTTON_SIZE)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxTexture.new()
		style.texture = load("res://img/ui/pause_button_%s.png" % ("hover" if state == "focus" else state))
		style.set_texture_margin_all(18.0)
		button.add_theme_stylebox_override(state, style)
	var glyph := TextureRect.new()
	glyph.texture = load("res://img/ui/pause_%s.png" % kind)
	glyph.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.modulate = GOLD
	button.add_child(glyph)
	glyph.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	glyph.offset_left = -19.5
	glyph.offset_right = 19.5
	glyph.offset_top = -21.5
	glyph.offset_bottom = 17.5
	button.pressed.connect(_press.bind(kind))
	button.mouse_entered.connect(button.grab_focus)          # la souris et le clavier montrent le même bouton
	button.focus_entered.connect(_on_focus.bind(kind))
	buttons[kind] = button
	return button

func _on_focus(kind: String) -> void:
	caption.text = CAPTIONS[kind]
	for k in buttons:
		(buttons[k].get_child(0) as TextureRect).modulate = Color(1.0, 0.97, 0.78) if k == kind else GOLD

func is_open() -> bool:
	return visible

func open() -> void:
	visible = true
	opened_frame = Engine.get_process_frames()
	(buttons["play"] as Button).grab_focus()
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.9, 0.9)
	panel.modulate.a = 0.0
	var tween := create_tween().set_parallel(true)
	tween.tween_property(panel, "modulate:a", 1.0, 0.12)
	tween.tween_property(panel, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func close() -> void:
	if not visible:
		return
	visible = false
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()

func _press(kind: String) -> void:
	if not visible:
		return
	match kind:
		"play":
			resume_pressed.emit()
		"menu":
			menu_pressed.emit()
		"reset":
			reset_pressed.emit()

## Échap reprend la partie (pas la même pression que celle qui a ouvert le menu).
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo() and Engine.get_process_frames() != opened_frame:
		get_viewport().set_input_as_handled()
		_press("play")
