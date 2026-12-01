extends CanvasLayer
## Jauge du sandevistan (en bas à gauche) + vignette bleutée pendant l'effet.
## Jauge : verte = prêt · blanche qui se vide = actif · rouge qui se remplit = recharge.

const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")
const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")

const COLOR_READY := Color(0.3, 1.0, 0.45)
const COLOR_ACTIVE := Color(1.0, 1.0, 1.0)
const COLOR_RECHARGE := Color(1.0, 0.22, 0.25)
const BAR_SIZE := Vector2(220, 14)
const FADE_IN := 0.35   # secondes (temps réel) pour faire apparaître la vignette
const FADE_OUT := 0.4   # secondes (temps réel) pour la faire disparaître

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.15, 0.55, 1.0, 1.0);
void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv * vec2(1.0, 0.8)) * 1.6;
	float edge = smoothstep(0.3, 1.05, d);
	COLOR = vec4(tint.rgb, intensity * (0.06 + 0.85 * edge));
}
"""

var player: Node
var vignette: ColorRect
var vignette_mat: ShaderMaterial
var vignette_level := 0.0
var bar_back: ColorRect
var bar_fill: ColorRect
var label: Label

func _init(p: Node = null) -> void:
	player = p

func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS

	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = VIGNETTE_SHADER
	vignette_mat = ShaderMaterial.new()
	vignette_mat.shader = shader
	vignette.material = vignette_mat
	add_child(vignette)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)

	label = Label.new()
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	var font := UIThemeBuilder.make_menu_title_font()
	if font:
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", 10)
	box.add_child(label)

	bar_back = ColorRect.new()
	bar_back.custom_minimum_size = BAR_SIZE
	bar_back.color = Color(0, 0, 0, 0.6)
	bar_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bar_back)

	bar_fill = ColorRect.new()
	bar_fill.position = Vector2(2, 2)
	bar_fill.size = BAR_SIZE - Vector2(4, 4)
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_back.add_child(bar_fill)

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var real_dt := 0.0 if get_tree().paused else SandevistanTime.real_delta(delta)
	var model := SandevistanTime.get_model(GameState.sandevistan_model)
	var active: bool = player.is_sandevistan_active()
	var fill := 1.0
	var color := COLOR_READY
	var status := "PRET [R]"

	if active:
		fill = clampf(player.sandevistan_timer / maxf(player.sandevistan_duration_total, 0.01), 0.0, 1.0)
		color = COLOR_ACTIVE
		status = "%.1f s" % maxf(player.sandevistan_timer, 0.0)
	elif GameState.sandevistan_cooldown_left > 0.0:
		var total := maxf(GameState.sandevistan_cooldown_total, 0.01)
		fill = clampf(1.0 - GameState.sandevistan_cooldown_left / total, 0.0, 1.0)
		color = COLOR_RECHARGE
		status = "%d s" % ceili(GameState.sandevistan_cooldown_left)

	bar_fill.size.x = (BAR_SIZE.x - 4.0) * fill
	bar_fill.color = color
	label.text = "SANDEVISTAN %s  %s" % [String(model["name"]).to_upper(), status]
	label.add_theme_color_override("font_color", color)

	# Vignette : apparaît vite, puis s'intensifie jusqu'à la fin de l'effet.
	var target := 0.0
	if active:
		var progress := clampf(player.sandevistan_elapsed / maxf(player.sandevistan_duration_total, 0.01), 0.0, 1.0)
		var fade := clampf(player.sandevistan_elapsed / FADE_IN, 0.0, 1.0)
		target = fade * lerpf(0.35, 1.0, progress)
		vignette_level = target
	else:
		vignette_level = maxf(0.0, vignette_level - real_dt / FADE_OUT)
	vignette.visible = vignette_level > 0.001
	vignette_mat.set_shader_parameter("intensity", vignette_level)
