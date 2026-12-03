extends CanvasLayer
## Icône du sandevistan (en bas à gauche) + vignette bleutée pendant l'effet.
## Carré avec « O » ; la jauge fait le tour du carré :
## verte = prêt · blanche qui se vide = actif · rouge qui se remplit = recharge.

const SandevistanTime = preload("res://scripts/core/SandevistanTime.gd")
const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")

const COLOR_READY := Color(0.3, 1.0, 0.45)
const COLOR_ACTIVE := Color(1.0, 1.0, 1.0)
const COLOR_RECHARGE := Color(1.0, 0.22, 0.25)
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

## Carré avec la lettre au centre et la jauge sur le pourtour.
class GaugeSquare extends Control:
	const SIDE := 44.0        # côté du carré intérieur
	const GAP := 3.0          # espace entre le carré et la jauge
	const RING := 4.0         # épaisseur de la jauge
	const KEY_LABEL := "O"   # touche affichée dans le carré
	var fill := 1.0
	var color := Color.WHITE
	var font: Font

	func _init() -> void:
		var total := SIDE + 2.0 * (GAP + RING)
		custom_minimum_size = Vector2(total, total)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var o := GAP + RING
		var inner := Rect2(Vector2(o, o), Vector2(SIDE, SIDE))
		draw_rect(inner, Color(0.35, 0.35, 0.38, 0.55))           # fond gris semi-transparent
		draw_rect(inner, Color(0.85, 0.85, 0.9, 0.9), false, 1.0)  # bordure fine

		# Tracé de la jauge, depuis le milieu du haut, dans le sens horaire.
		var h := RING / 2.0
		var a := h
		var b := size.x - h
		var mid := size.x / 2.0
		var path := PackedVector2Array([Vector2(mid, a), Vector2(b, a), Vector2(b, b), Vector2(a, b), Vector2(a, a), Vector2(mid, a)])
		draw_polyline(path, Color(0, 0, 0, 0.45), RING)          # piste vide
		if fill > 0.0:
			draw_polyline(_partial(path, fill), color, RING)

		if font:
			var key := TouchControls.key_label(KEY_LABEL)   # sur téléphone : le nom du bouton
			var fs := 20 if key.length() <= 1 else 8
			var ts := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var pos := inner.position + Vector2((SIDE - ts.x) / 2.0, (SIDE + font.get_ascent(fs) - font.get_descent(fs)) / 2.0)
			draw_string_outline(font, pos, key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color.BLACK)
			draw_string(font, pos, key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

	func _partial(path: PackedVector2Array, f: float) -> PackedVector2Array:
		var total := 0.0
		for i in range(1, path.size()):
			total += path[i - 1].distance_to(path[i])
		var remaining := total * clampf(f, 0.0, 1.0)
		var out := PackedVector2Array([path[0]])
		for i in range(1, path.size()):
			var seg := path[i - 1].distance_to(path[i])
			if remaining >= seg:
				out.append(path[i])
				remaining -= seg
			else:
				out.append(path[i - 1].lerp(path[i], remaining / seg))
				break
		return out

var player: Node
var vignette: ColorRect
var vignette_mat: ShaderMaterial
var vignette_level := 0.0
var gauge: GaugeSquare
var row: HBoxContainer
var name_label: Label
var status_label: Label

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

	var font := UIThemeBuilder.make_menu_title_font()

	row = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(row)

	gauge = GaugeSquare.new()
	gauge.font = font
	row.add_child(gauge)

	var texts := VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texts)
	name_label = _make_label(font)
	status_label = _make_label(font)
	texts.add_child(name_label)
	texts.add_child(status_label)

	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)

func _make_label(font: Font) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	if font:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", 10)
	return l

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var real_dt := 0.0 if get_tree().paused else SandevistanTime.real_delta(delta)
	var model: Dictionary = player.power_manager.time_option()
	var active: bool = player.is_sandevistan_active()
	# Pas de gemme du Temps équipée : pas d'icône.
	row.visible = not model.is_empty() or active
	if model.is_empty():
		model = player.sandevistan_active_model
	var fill := 1.0
	var color := COLOR_READY
	var status := "PRET"

	if active:
		fill = clampf(player.sandevistan_timer / maxf(player.sandevistan_duration_total, 0.01), 0.0, 1.0)
		color = COLOR_ACTIVE
		status = "%.1f s" % maxf(player.sandevistan_timer, 0.0)
	elif GameState.sandevistan_cooldown_left > 0.0:
		var total := maxf(GameState.sandevistan_cooldown_total, 0.01)
		fill = clampf(1.0 - GameState.sandevistan_cooldown_left / total, 0.0, 1.0)
		color = COLOR_RECHARGE
		status = "%d s" % ceili(GameState.sandevistan_cooldown_left)

	gauge.fill = fill
	gauge.color = color
	gauge.queue_redraw()
	name_label.text = String(model.get("name", "")).to_upper()
	status_label.text = status
	status_label.add_theme_color_override("font_color", color)

	# Vignette : apparaît vite, puis s'intensifie jusqu'à la fin de l'effet.
	if active:
		var progress := clampf(player.sandevistan_elapsed / maxf(player.sandevistan_duration_total, 0.01), 0.0, 1.0)
		var fade := clampf(player.sandevistan_elapsed / FADE_IN, 0.0, 1.0)
		vignette_level = fade * lerpf(0.35, 1.0, progress)
	else:
		vignette_level = maxf(0.0, vignette_level - real_dt / FADE_OUT)
	if not active and SandevistanTime.own_slow("boss") > 0.0:
		vignette_level = maxf(vignette_level, 0.3)   # sandevistan du boss : léger voile
	vignette.visible = vignette_level > 0.001
	vignette_mat.set_shader_parameter("intensity", vignette_level)
