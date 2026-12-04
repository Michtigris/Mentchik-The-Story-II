extends Node2D
## Tutoriel : une prairie, avant toute l'histoire. On y apprend une touche à la fois.
##   avancer (Q D) -> sauter (ESPACE) -> un sanglier (L) -> des rapaces (M) -> trois bêtes perchées (Z + M)
##   -> un sanglier bloqueur entre deux bûches (S + L, en l'air) -> un sanglier qui fonce (S au sol : la bulle)
##   -> deux sangliers (K) -> l'automate.
## Tant qu'une touche n'a pas été présentée, elle est bloquée. Les touches s'affichent sur le ciel.
## Quand le joueur se fait toucher, le temps ralentit de 95 % et un halo blanc explique l'erreur.
## On ne meurt pas ici ; si le joueur peine contre l'automate, celui-ci devient plus lent.

signal finished

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const TutoAutomaton = preload("res://scripts/tutorial/TutoAutomaton.gd")
const ENEMY_SCENE = preload("res://scenes/enemies/ShadowEnemy.tscn")
const KEY_FONT = preload("res://fonts/PressStart2P-Regular.ttf")
const TEXT_FONT = preload("res://fonts/NotoSans-Regular.ttf")
const FLOOR_TOP := 566.0
const LENGTH := 7600.0
const PX := 2.64
const ARENA_LEFT := 6300.0
const ARENA_RIGHT := 7580.0
const AIM_X := 3200.0               # la leçon de visée : le joueur est retenu ici, sous la dalle du milieu
const AIM_SPREAD := 190.0           # écart entre les trois dalles
const AIM_TOP := FLOOR_TOP - 190.0  # dessus des dalles : trop haut pour y sauter
const LOG_X := 3950.0               # leçon du tir vers le bas : le sanglier bloqueur, entre deux bûches
const LOG_SPREAD := 105.0           # bûche -> sanglier : un saut normal va d'une bûche à l'autre (220 px)
const LOG_SIZE := Vector2(98.0, 42.0)
const LOG_BOAR_HP := 3              # trois tirs d'en haut
const LOG_BOAR_SIZE := Vector2(50.0, 36.0)
const LOG_BOAR_SCALE := 1.15        # plus massif que les autres sangliers
const FIRST_JUMP_SLOW := 0.7        # premier saut de la leçon : le temps passe à 70 %...
const FIRST_JUMP_AT := 0.4          # ... quand 40 % du saut est fait...
const FIRST_JUMP_MAX := 1.0         # ... pendant 1 s (réelle) au plus...
const FIRST_JUMP_AFTER_SHOT := 0.1  # ... et s'arrête 0,1 s après le tir.
const GUARD_X := 4550.0             # leçon du sort de protection : on attend ici le sanglier qui fonce
const GUARD_BLOCKS := 3             # coups à parer (toutes les charges de la bulle)
const SIGNS := [220.0, 1300.0, 2180.0, 6020.0]     # pancartes « par là » le long du chemin (après la visée, c'est sa pancarte qui pivote)
const SIGN_HEIGHT := 46.0          # hauteur du poteau, en pixels du décor
const SLOW := 0.05                  # explication d'une rencontre : le temps tourne à 5 %
const HIT_SLOW := 0.5               # touché : simple ralenti de moitié, bord rouge, le jeu continue
const HIT_TIME := 2.6               # durée (réelle) de ce ralenti
# Arrêt du temps d'une leçon : seulement quand l'attaque demandée, lancée à cet instant, touche sa cible.
# Écart horizontal joueur -> bête la plus proche (centre à centre), avec une marge sous la portée réelle.
const BOLT_REACH := 230.0           # tir [L] : part 26 px devant, file 280 px (GreenBolt) -> touche jusqu'à ~320
const WAVE_REACH := 200.0           # onde [M] : part 36 px devant, file 220 px (WaveArc), 68 px de large -> ~300
const GRENADE_REACH := 430.0        # grenade [K] : roule ~350 px et explose à 2 s ; les sangliers foncent (140 px/s) -> 350..500
const GUARD_REACH := 170.0          # bulle [S] : le sanglier (150 px/s) mord dans ~1 s ; le temps de la lever
const LOG_ABOVE := 46.0             # tir vers le bas : en l'air, à moins de 46 px du sanglier bloqueur (au-dessus de lui)
const AIM_KEYS := [KEY_Z, KEY_Q, KEY_D, KEY_S, KEY_W, KEY_A, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
const ALL_LOCKS := ["jump", "dash", "power_primary", "power_secondary", "sword_throw", "grenade_throw", "sandevistan", "shot_down", "guard"]
const WHY := {
	"enemy": "Touché !\nFrappe-le avant qu'il arrive, ou esquive.",
	"punch": "Son poing t'a eu.\nLa zone orange montre où il frappe : recule.",
	"slam": "Il t'a écrasé.\nLa zone rouge montre où il atterrit : sors-en.",
	"grenade": "Ta grenade t'a soufflé.\nLance-la de plus loin.",
	"guard": "Il t'a mordu.\nTiens [S] avant qu'il arrive.",
}

var player: Node2D
var phase := 0
var gate_left := -INF
var gate_x := INF                   # mur invisible : on n'avance pas tant que l'étape n'est pas finie
var wave: Array = []
var encounter_ready := false
var dash_done := false
var explaining := false
var explain_skip := false
var explain_hold: Array = []        # touches qui ne ferment pas le texte en cours (viser, tenir S) : on finit le geste
var explain_auto := 8.0             # secondes réelles avant de reprendre tout seul
var hits := {"enemy": 0, "punch": 0, "slam": 0, "grenade": 0, "guard": 0}
var boss: CharacterBody2D
var hints: Array = []
var overlay: Overlay
var hud: CanvasLayer
var hearts: Array = []
var arrow: Polygon2D
var aim_sign: Node2D                # le panneau de la leçon de visée : il montre le sol, puis la suite
var boss_bar: Control
var boss_fill: ColorRect
var time := 0.0
var log_boar: CharacterBody2D       # le sanglier bloqueur de la leçon du tir vers le bas
# Ralenti du premier saut (leçon du tir vers le bas) : "off" -> "armed" -> "jump" -> "slow" -> "done". Une seule fois.
var jump_slow_state := "off"
var jump_slow_air := 0.0            # temps de jeu passé en l'air depuis l'appel
var jump_slow_end := 0              # fin du ralenti, en ms réelles
var jump_slow_grounded := true
var guard_stage := 0                # leçon du sort : 1 = parer les coups, 2 = bulle vide, l'achever
var guard_blocks := 0

# ------------------------------------------------------------------ touches dessinées sur le ciel
class KeyHint extends Node2D:
	var keys: Array = []
	var caption := ""
	var shown := 0.0
	var target := 0.0
	var age := 0.0
	var ink := Color(1.0, 0.95, 0.84)     # couleur du texte de la légende, sur son cartouche sombre
	const KEY_PX := 24                    # police pixel : tailles multiples de 8, sinon les lettres bavent
	const CAP_PX := 16
	const P := 3.0                        # un « pixel » du dessin des touches et du cartouche
	func reveal() -> void:
		target = 1.0
	func _process(delta: float) -> void:
		age += delta
		shown = move_toward(shown, target, delta * 2.5)
		queue_redraw()
	## Rectangle aux coins coupés d'un pixel, comme dessiné à la main.
	func _block(r: Rect2, c: Color) -> void:
		draw_rect(Rect2(r.position.x + P, r.position.y, r.size.x - 2.0 * P, r.size.y), c)
		draw_rect(Rect2(r.position.x, r.position.y + P, r.size.x, r.size.y - 2.0 * P), c)
	func _draw() -> void:
		if shown <= 0.0:
			return
		var a := shown
		var line := Color(0.08, 0.13, 0.24, a)
		var widths: Array = []
		var total := 0.0
		var labels: Array = keys.map(func(k): return TouchControls.key_label(k))   # sur téléphone : les boutons
		for key in labels:
			var w := maxf(60.0, KEY_FONT.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_PX).x + 36.0)
			widths.append(roundf(w / P) * P)
			total += widths[-1] + 15.0
		var x := roundf(-(total - 15.0) * 0.5)
		for i in keys.size():
			var bob := roundf(sin(age * 2.6 + i * 0.9) * 1.5) * P       # monte et descend par pas de pixel
			var w: float = widths[i]
			var top := -30.0 + bob
			_block(Rect2(x, top, w, 60.0), line)                                         # contour
			_block(Rect2(x + P, top + P, w - 2.0 * P, 54.0), Color(0.55, 0.64, 0.78, a))   # tranche
			_block(Rect2(x + P, top + P, w - 2.0 * P, 45.0), Color(0.95, 0.96, 1.0, a))    # dessus
			draw_rect(Rect2(x + 2.0 * P, top + 2.0 * P, w - 4.0 * P, P), Color(1, 1, 1, a))  # reflet
			var size := KEY_FONT.get_string_size(labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_PX)
			draw_string(KEY_FONT, Vector2(x + roundf((w - size.x) * 0.5), top + 36.0), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_PX, Color(0.1, 0.17, 0.3, a))
			x += w + 15.0
		if caption == "":
			return
		var cap := KEY_FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, CAP_PX)
		var box := Rect2(roundf(-cap.x * 0.5) - 15.0, 48.0, roundf(cap.x) + 30.0, 36.0)
		_block(box, Color(0.08, 0.13, 0.24, 0.82 * a))                                   # cartouche sombre
		_block(Rect2(box.position + Vector2(P, P), box.size - Vector2(2.0 * P, 2.0 * P)), Color(0.15, 0.22, 0.36, 0.82 * a))
		draw_string(KEY_FONT, Vector2(box.position.x + 15.0, box.position.y + 26.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, CAP_PX, Color(ink.r, ink.g, ink.b, a))

# ------------------------------------------------------------------ halo et texte des explications
## Texte d'explication, en gros. Ce qui est entre crochets — « Appuie sur [K] » — est dessiné comme une touche.
class KeyText extends Control:
	const SIZE := 40
	const KEY_SIZE := 22
	const LINE := 70.0
	var text := "":
		set(value):
			text = value
			queue_redraw()
	var ink := Color(1, 1, 1)
	var edge := Color(0.03, 0.04, 0.1)
	## Découpe une ligne en morceaux : [texte, est_une_touche].
	static func parts(line: String) -> Array:
		var out: Array = []
		var rest := line
		while true:
			var a := rest.find("[")
			var b := rest.find("]", a + 1) if a >= 0 else -1
			if a < 0 or b < 0:
				break
			if a > 0:
				out.append([rest.substr(0, a), false])
			out.append([TouchControls.key_label(rest.substr(a + 1, b - a - 1)), true])   # sur téléphone : le bouton
			rest = rest.substr(b + 1)
		if rest != "":
			out.append([rest, false])
		return out
	func _key_width(key: String) -> float:
		return maxf(54.0, KEY_FONT.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_SIZE).x + 30.0)
	func _draw() -> void:
		var lines := text.split("\n")
		var y := (size.y - lines.size() * LINE) * 0.5 + LINE * 0.5
		for line in lines:
			var pieces := parts(line)
			var total := 0.0
			for piece in pieces:
				total += (_key_width(piece[0]) + 12.0) if piece[1] else TEXT_FONT.get_string_size(piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
			var x := (size.x - total) * 0.5
			for piece in pieces:
				if piece[1]:
					var w := _key_width(piece[0])
					var rect := Rect2(x + 6.0, y - 30.0, w, 52.0)
					draw_rect(Rect2(rect.position + Vector2(0, 7), rect.size), Color(0.1, 0.2, 0.34))          # tranche de la touche
					draw_rect(rect, Color(0.96, 0.97, 1.0))
					draw_rect(Rect2(rect.position, Vector2(rect.size.x, 6.0)), Color(1, 1, 1))
					draw_rect(rect, Color(0.1, 0.2, 0.34), false, 3.0)
					var ks := KEY_FONT.get_string_size(piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_SIZE)
					draw_string(KEY_FONT, rect.position + Vector2((w - ks.x) * 0.5, 37.0), piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_SIZE, Color(0.1, 0.2, 0.36))
					x += w + 12.0
				else:
					var pos := Vector2(x, y + 14.0)
					draw_string_outline(TEXT_FONT, pos, piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 8, edge)
					draw_string(TEXT_FONT, pos, piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, ink)
					x += TEXT_FONT.get_string_size(piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
			y += LINE

class Overlay extends CanvasLayer:
	const SHADER := "shader_type canvas_item;
uniform float strength = 0.0;
uniform float divine = 0.0;
uniform float t = 0.0;
void fragment() {
	vec2 p = UV - vec2(0.5);
	float d = length(p * vec2(1.25, 1.0)) * 1.6;
	float edge = smoothstep(0.42, 1.05, d);
	// divine = 1 : le joueur vient d'être touché, simple bord rouge léger qui bat doucement.
	vec3 col = mix(vec3(0.02, 0.02, 0.06), vec3(0.78, 0.06, 0.05), divine);
	float pulse = 0.85 + 0.15 * sin(t * 6.0);
	float a = edge * mix(0.62, 0.4 * pulse, divine);
	COLOR = vec4(col, clamp(a, 0.0, 1.0) * strength);
}"
	var veil: ColorRect
	var label: KeyText
	var marker: Label
	var material_ref: ShaderMaterial
	var strength := 0.0
	var target := 0.0
	var last_tick := 0
	var clock := 0.0
	func _ready() -> void:
		layer = 60
		veil = ColorRect.new()
		veil.set_anchors_preset(Control.PRESET_FULL_RECT)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var shader := Shader.new()
		shader.code = SHADER
		material_ref = ShaderMaterial.new()
		material_ref.shader = shader
		veil.material = material_ref
		add_child(veil)
		label = KeyText.new()
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.anchor_top = 0.14
		label.anchor_bottom = 0.5
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		marker = Label.new()
		marker.set_anchors_preset(Control.PRESET_FULL_RECT)
		marker.anchor_top = 0.5
		marker.anchor_bottom = 0.56
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		marker.text = "v"
		marker.add_theme_font_override("font", KEY_FONT)
		marker.add_theme_font_size_override("font_size", 16)
		marker.add_theme_constant_override("outline_size", 6)
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(marker)
		last_tick = Time.get_ticks_msec()
		_apply()
	func open(text: String, divine: bool) -> void:
		label.text = text
		material_ref.set_shader_parameter("divine", 1.0 if divine else 0.0)
		label.ink = Color(1.0, 0.94, 0.9) if divine else Color(1, 1, 1)
		label.edge = Color(0.3, 0.03, 0.03) if divine else Color(0.03, 0.04, 0.1)
		label.queue_redraw()
		marker.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.1))
		target = 1.0
	func close() -> void:
		target = 0.0
	func _process(_delta: float) -> void:
		var now := Time.get_ticks_msec()                    # temps réel : le jeu, lui, est au ralenti
		var dt := float(now - last_tick) / 1000.0
		last_tick = now
		clock += dt
		strength = move_toward(strength, target, dt * 5.0)
		_apply()
	func _apply() -> void:
		material_ref.set_shader_parameter("strength", strength)
		material_ref.set_shader_parameter("t", clock)
		label.modulate.a = strength
		marker.modulate.a = strength * (0.35 + 0.65 * absf(sin(clock * 4.0)))

# ------------------------------------------------------------------ construction
func _ready() -> void:
	add_to_group("tutorial")
	if OS.has_environment("MENTCHIK_TEST"):
		explain_auto = 0.15
	_build_background()
	_build_ground()
	_build_hints()
	for x in SIGNS:
		_add_sign(x, 0.0)
	aim_sign = _add_sign(AIM_X, PI * 0.5)      # sous la dalle du milieu : « mets-toi ici »
	overlay = Overlay.new()
	add_child(overlay)
	_build_hud()
	boss = TutoAutomaton.new()                       # l'automate attend au fond de la prairie, éteint
	boss.position = Vector2(ARENA_LEFT + 1020.0, FLOOR_TOP - TutoAutomaton.HALF_HEIGHT)
	boss.died.connect(_on_boss_died)
	add_child(boss)

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func setup_for_player(target: Node2D) -> void:
	player = target
	for action in ALL_LOCKS:
		player.locked_actions[action] = true
	player.min_health = 1
	player.shot_fired.connect(_on_player_shot)
	player.guard.blocked.connect(_on_guard_blocked)
	player.silent_kills = true
	player.hurt.connect(_on_player_hurt)
	var camera: Camera2D = player.get_node("Camera2D")
	camera.enabled = true
	camera.limit_left = -120
	camera.limit_top = 0
	camera.limit_right = int(LENGTH) + 120
	camera.limit_bottom = 720
	player.snap_camera()
	hints[0].reveal()
	boss.setup(player, FLOOR_TOP, ARENA_LEFT, ARENA_RIGHT)

func _build_background() -> void:
	var view := get_viewport_rect().size
	var parallax: ParallaxBackground = preload("res://scripts/fx/ZoomParallax.gd").new()
	parallax.set("floor_top", FLOOR_TOP)
	parallax.layer = -20
	add_child(parallax)
	var sky_layer := ParallaxLayer.new()
	sky_layer.motion_scale = Vector2.ZERO
	parallax.add_child(sky_layer)
	var sky := Sprite2D.new()
	sky.texture = load("res://img/tuto/ciel.png")
	sky.centered = false
	var sky_scale := maxf(view.x / 320.0, view.y / 180.0)
	sky.scale = Vector2(sky_scale, sky_scale)
	sky_layer.add_child(sky)
	var hills_layer := ParallaxLayer.new()
	hills_layer.motion_scale = Vector2(0.3, 0.0)
	hills_layer.motion_mirroring = Vector2(480.0 * 3.2, 0.0)
	parallax.add_child(hills_layer)
	for i in 3:
		var hills := Sprite2D.new()
		hills.texture = load("res://img/tuto/collines.png")
		hills.centered = false
		hills.scale = Vector2(3.2, 3.2)
		hills.position = Vector2(i * 480.0 * 3.2 - 480.0 * 3.2, FLOOR_TOP + 24.0 - 70.0 * 3.2)
		hills_layer.add_child(hills)

func _build_ground() -> void:
	var ground := StaticBody2D.new()
	ground.name = "Ground"
	ground.position = Vector2(LENGTH * 0.5, FLOOR_TOP + 40.0)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(LENGTH + 1600.0, 80.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	ground.add_child(collision)
	add_child(ground)
	var earth := ColorRect.new()
	earth.color = Color8(118, 84, 58)                   # la terre de l'herbe, sans bande sombre en bas
	earth.position = Vector2(-800.0, FLOOR_TOP + 60.0)
	earth.size = Vector2(LENGTH + 1600.0, 400.0)
	earth.z_index = -11
	add_child(earth)
	var grass := TextureRect.new()
	grass.texture = load("res://img/tuto/herbe.png")
	grass.stretch_mode = TextureRect.STRETCH_TILE
	grass.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	grass.size = Vector2((LENGTH + 1600.0) / PX, 48.0)
	grass.scale = Vector2(PX, PX)
	grass.position = Vector2(-800.0, FLOOR_TOP - 4.0 * PX)
	grass.z_index = -10
	grass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grass)
	for x in [-30.0, LENGTH + 30.0]:
		_add_block(Vector2(x, FLOOR_TOP - 300.0), Vector2(60.0, 800.0))
	# Le tronc couché : il faut sauter.
	var log := _add_block(Vector2(1080.0, FLOOR_TOP - 21.0), Vector2(98.0, 42.0))
	var log_sprite := Sprite2D.new()
	log_sprite.texture = load("res://img/tuto/souche.png")
	log_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	log_sprite.scale = Vector2(PX, PX)
	log_sprite.position = Vector2(0.0, -2.0)
	log.add_child(log_sprite)

	for i in 3:
		_add_plank(Vector2(AIM_X + (i - 1) * AIM_SPREAD, AIM_TOP + 9.0), 112.0)
	for side in [-1.0, 1.0]:                                    # les deux bûches du tir vers le bas
		_add_log(LOG_X + side * LOG_SPREAD)

## Bûche couchée (même dessin que le tronc du début) : on s'y tient, on saute de l'une à l'autre.
func _add_log(x: float) -> StaticBody2D:
	var body := _add_block(Vector2(x, FLOOR_TOP - LOG_SIZE.y * 0.5), LOG_SIZE)
	var sprite := Sprite2D.new()
	sprite.texture = load("res://img/tuto/souche.png")
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2(PX, PX)
	sprite.position = Vector2(0.0, -2.0)
	sprite.flip_h = x > LOG_X                                   # les deux bûches se font face
	body.add_child(sprite)
	return body

## Planche de bois suspendue (leçon de visée).
func _add_plank(center: Vector2, width: float) -> void:
	var body := _add_block(center, Vector2(width, 18.0))
	for data in [[Vector2(-width * 0.5, -9.0), Vector2(width, 18.0), Color(0.24, 0.15, 0.1)],
			[Vector2(-width * 0.5 + 3.0, -9.0), Vector2(width - 6.0, 13.0), Color(0.56, 0.38, 0.22)],
			[Vector2(-width * 0.5 + 3.0, -9.0), Vector2(width - 6.0, 4.0), Color(0.72, 0.52, 0.31)]]:
		var rect := ColorRect.new()
		rect.position = data[0]
		rect.size = data[1]
		rect.color = data[2]
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(rect)
	for x in [-width * 0.5 + 8.0, width * 0.5 - 11.0]:          # les cordes qui la tiennent
		var rope := ColorRect.new()
		rope.position = Vector2(x, -700.0)
		rope.size = Vector2(3.0, 692.0)
		rope.color = Color(0.36, 0.26, 0.17, 0.8)
		rope.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rope.z_index = -1
		body.add_child(rope)

## Pancarte : un poteau planté dans l'herbe, et un panneau en flèche rouge cloué en haut.
## `angle` : 0 = la flèche montre la droite, PI/2 = le sol. Renvoie le panneau, qui pivote autour de son clou.
func _add_sign(x: float, angle: float) -> Node2D:
	var post := Sprite2D.new()
	post.texture = load("res://img/tuto/poteau.png")
	post.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	post.centered = false
	post.scale = Vector2(PX, PX)
	post.position = Vector2(x - 3.0 * PX, FLOOR_TOP - (SIGN_HEIGHT - 2.0) * PX)
	post.z_index = -8                                  # derrière les personnages
	add_child(post)
	var board := Node2D.new()
	board.position = Vector2(x, FLOOR_TOP - (SIGN_HEIGHT - 10.0) * PX)
	board.rotation = angle
	board.z_index = -8
	add_child(board)
	var sprite := Sprite2D.new()
	sprite.texture = load("res://img/tuto/fleche.png")
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2(PX, PX)
	sprite.offset = Vector2(4.0, 0.0)                  # le clou n'est pas au milieu du panneau : la pointe dépasse du poteau
	board.add_child(sprite)
	return board

## Le panneau pivote sur son poteau pour montrer la droite : la leçon est finie, on continue.
func _turn_sign(board: Node2D) -> void:
	var tween := create_tween()
	tween.tween_property(board, "rotation", 0.0, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _add_block(center: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = center
	var shape := RectangleShape2D.new()
	shape.size = size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body

func _build_hints() -> void:
	for data in [[380.0, ["Q", "D"], "avancer"], [900.0, ["ESPACE"], "sauter"], [1720.0, ["L"], "attaquer"],
			[2520.0, ["M"], "onde : frappe large"],
			[AIM_X, ["Z", "M"], "", 60.0], [AIM_X - 330.0, ["Z", "Q", "M"], "", 60.0], [AIM_X + 330.0, ["Z", "D", "M"], "", 60.0],
			[5450.0, ["K"], "grenade"],
			[LOG_X, ["S", "L"], "en l'air : tir vers le bas", 60.0],
			[GUARD_X + 120.0, ["S"], "au sol : bulle (3 coups)", 60.0]]:
		var hint := KeyHint.new()
		hint.position = Vector2(data[0], FLOOR_TOP - 300.0 - (data[3] if data.size() > 3 else 0.0))
		hint.keys = data[1]
		hint.caption = data[2]
		hint.z_index = -9
		add_child(hint)
		hints.append(hint)

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	var row := HBoxContainer.new()
	row.position = Vector2(18, 16)
	preload("res://scripts/ui/SafeMargin.gd").attach(row)       # hors de l'encoche du téléphone
	row.add_theme_constant_override("separation", 6)
	hud.add_child(row)
	for i in 3:
		var heart := TextureRect.new()
		heart.texture = load("res://img/coeur.png")
		heart.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		heart.custom_minimum_size = Vector2(34, 34)
		row.add_child(heart)
		hearts.append(heart)
	var holder := Control.new()                      # flèche « avance » au bord droit
	holder.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(holder)
	arrow = Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(-34, -22), Vector2(0, 0), Vector2(-34, 22), Vector2(-34, 9), Vector2(-70, 9), Vector2(-70, -9), Vector2(-34, -9)])
	arrow.color = Color(1, 1, 1, 0.9)
	arrow.position = Vector2(-40, 0)
	holder.add_child(arrow)
	boss_bar = Control.new()
	boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar.visible = false
	hud.add_child(boss_bar)
	var back := ColorRect.new()
	back.color = Color(0.05, 0.05, 0.08, 0.85)
	back.position = Vector2(-204, 40)
	back.size = Vector2(408, 18)
	boss_bar.add_child(back)
	boss_fill = ColorRect.new()
	boss_fill.color = Color(0.9, 0.5, 0.2)
	boss_fill.position = Vector2(-200, 44)
	boss_fill.size = Vector2(400, 10)
	boss_bar.add_child(boss_fill)
	var title := Label.new()
	title.text = "AUTOMATE"
	title.add_theme_font_override("font", KEY_FONT)
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.1))
	title.position = Vector2(-48, 18)
	boss_bar.add_child(title)

# ------------------------------------------------------------------ déroulement
func _unlock(action: String) -> void:
	if player != null:
		player.locked_actions.erase(action)

func _spawn_beast(skin: String, x: float, hp: int, chase: float, ground_y: float = FLOOR_TOP) -> void:
	var beast := ENEMY_SCENE.instantiate()
	beast.set_meta("skin", skin)
	beast.health = hp
	beast.chase_speed = chase
	beast.speed = 40.0 if chase > 0.0 else 0.0           # chase nul : la bête reste plantée sur sa dalle
	beast.patrol_distance = 30.0 if chase > 0.0 else 0.0
	beast.aggro_start_delay = 0.6
	beast.direction = -1.0
	beast.position = Vector2(x, ground_y - 15.0)
	add_child(beast)
	if ground_y != FLOOR_TOP:
		PixelFx.spawn(self, "puff", beast.position)
	wave.append(beast)

func _wave_cleared() -> bool:
	for beast in wave:
		if is_instance_valid(beast) and not beast.is_queued_for_deletion():
			return false
	return true

func _real_wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame

## Le temps ralentit, le texte s'affiche. La première touche (lettre, Échap, Entrée, Espace) remet le temps
## normal ; sinon ça reprend tout seul au bout d'un moment. Touché : le texte reste un instant, sans ralenti.
func _explain(text: String, divine: bool, hold_keys: Array = []) -> void:
	if explaining:
		return
	explaining = true
	explain_skip = false
	explain_hold = hold_keys
	Engine.time_scale = HIT_SLOW if divine else SLOW
	overlay.open(text, divine)
	if divine and player != null and is_instance_valid(player):      # à l'abri le temps de lire
		player.invulnerability_timer = maxf(player.invulnerability_timer, HIT_TIME * HIT_SLOW + 0.3)
	await _real_wait(minf(0.35, explain_auto))
	explain_skip = false
	var end := Time.get_ticks_msec() + int((minf(explain_auto, HIT_TIME) if divine else explain_auto) * 1000.0)
	while Time.get_ticks_msec() < end:
		if explain_skip:
			Engine.time_scale = 1.0
			if not divine:
				break
		await get_tree().process_frame
	overlay.close()
	Engine.time_scale = 1.0
	if not divine and player != null and is_instance_valid(player):
		player.control_lock = 0.12                    # la touche qui ferme le texte ne fait pas sauter
	explaining = false

func _unhandled_input(event: InputEvent) -> void:
	if explaining and event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.keycode
		if explain_hold.has(code):
			return                                       # on vise (ou on tient S) : le texte attend la touche d'attaque
		if code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE or code == KEY_ESCAPE or (code >= KEY_A and code <= KEY_Z):
			explain_skip = true
			if code == KEY_ESCAPE or code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE:
				get_viewport().set_input_as_handled()

## Une rencontre : les bêtes arrivent, et le temps ne s'arrête que quand elles sont à portée de l'attaque
## présentée (`reach`). La touche est débloquée dès l'arrêt : l'appuyer pendant le texte attaque déjà.
func _encounter(gate: float, beasts: Array, text: String, unlock: String, hint_index: int, reach: float) -> void:
	encounter_ready = false
	gate_x = gate
	wave.clear()
	for beast in beasts:
		_spawn_beast(beast[0], beast[1], beast[2], beast[3])
	await _until_in_reach(reach)
	if not is_inside_tree():
		return
	if unlock != "":
		_unlock(unlock)
	if hint_index >= 0:
		hints[hint_index].reveal()
	await _explain(text, false)
	encounter_ready = true

## Écart horizontal entre le joueur et la bête vivante la plus proche (INF s'il n'y en a plus).
func _nearest_gap() -> float:
	var best := INF
	if player == null or not is_instance_valid(player):
		return best
	for beast in wave:
		if is_instance_valid(beast) and not beast.is_queued_for_deletion():
			best = minf(best, absf(beast.global_position.x - player.global_position.x))
	return best

## Attend qu'une bête soit à `reach` px ou moins (et qu'aucun autre texte ne soit affiché).
func _until_in_reach(reach: float) -> void:
	while is_inside_tree() and (explaining or (_nearest_gap() > reach and _nearest_gap() < INF)):
		await get_tree().physics_frame

func _start_boss() -> void:
	encounter_ready = false
	gate_left = ARENA_LEFT + 40.0
	gate_x = ARENA_RIGHT - 40.0
	var camera: Camera2D = player.get_node("Camera2D")
	camera.limit_left = int(ARENA_LEFT)
	camera.limit_right = int(ARENA_RIGHT)
	for action in ["jump", "power_primary", "sword_throw", "grenade_throw"]:
		_unlock(action)
	await _explain("L'automate s'est emballé !\nRegarde le sol avant chaque coup.", false)
	boss.wake()
	boss_bar.visible = true
	encounter_ready = true

## Leçon de visée : on est retenu sous la dalle du milieu, une bête se pose sur chacune des trois dalles.
func _aim_lesson() -> void:
	encounter_ready = false
	gate_left = AIM_X - 26.0
	gate_x = AIM_X + 26.0
	wave.clear()
	for i in 3:
		_spawn_beast("bird" if i == 1 else "boar", AIM_X + (i - 1) * AIM_SPREAD, 1, 0.0, AIM_TOP)
	for i in [4, 5, 6]:
		hints[i].reveal()
	await _explain("Trois bêtes perchées.\nVise avec [Z] [Q] [D] et tire avec [M].", false, AIM_KEYS)
	encounter_ready = true

## Leçon du tir vers le bas : un gros sanglier bloque le passage entre deux bûches. De face, il pare ;
## il faut sauter d'une bûche à l'autre et tirer vers le bas ([S] + [L]) en passant au-dessus de lui.
func _log_lesson() -> void:
	encounter_ready = false
	gate_left = LOG_X - 225.0
	gate_x = LOG_X + 225.0
	wave.clear()
	player.locked_actions["sword_throw"] = true             # l'onde attendra : ici, on apprend à tirer vers le bas
	log_boar = _spawn_blocker_boar()
	wave.append(log_boar)
	# Sur une bûche : « saute par-dessus » (ESPACE marche d'ici). Au-dessus de lui, en l'air : le tir vers le bas.
	var told_jump := false
	while is_inside_tree() and is_instance_valid(log_boar) and not (not explaining and _above_log_boar()):
		if not told_jump and not explaining and _on_a_log():
			told_jump = true
			await _explain("Un sanglier bloqueur : de face, il pare tout.\nSaute par-dessus !", false)
			continue
		await get_tree().physics_frame
	if not is_inside_tree():
		return
	_unlock("shot_down")
	hints[8].reveal()
	if is_instance_valid(log_boar):
		await _explain("Tire vers le bas : [S] + [L] !", false, AIM_KEYS)
	jump_slow_state = "armed"
	jump_slow_grounded = player.is_on_floor()
	encounter_ready = true

## Posé sur une des deux bûches.
func _on_a_log() -> bool:
	var dx := absf(player.global_position.x - LOG_X)
	return player.is_on_floor() and player.global_position.y < FLOOR_TOP - LOG_SIZE.y * 0.5 \
		and absf(dx - LOG_SPREAD) <= LOG_SIZE.x * 0.5 + 8.0

## En l'air, juste au-dessus du sanglier bloqueur : un tir vers le bas, tout de suite, le touche.
func _above_log_boar() -> bool:
	if log_boar == null or not is_instance_valid(log_boar):
		return false
	return not player.is_on_floor() and absf(player.global_position.x - log_boar.global_position.x) <= LOG_ABOVE \
		and player.global_position.y < log_boar.global_position.y - LOG_BOAR_SIZE.y * 0.5

## Le sanglier de la leçon du tir vers le bas : planté entre les bûches, plus gros, il ne recule pas sous les coups.
func _spawn_blocker_boar() -> CharacterBody2D:
	var boar: CharacterBody2D = ENEMY_SCENE.instantiate()
	boar.set_meta("skin", "boar")
	boar.set_meta("guard_front", true)                      # GreenBolt : un tir qui ne vient pas d'en haut rebondit
	boar.health = LOG_BOAR_HP
	boar.chase_speed = 0.0
	boar.speed = 0.0
	boar.patrol_distance = 0.0
	boar.hit_knockback = 0.0
	boar.hit_hop_force = 0.0
	boar.attack_range = 44.0
	boar.aggro_start_delay = 0.6
	boar.direction = -1.0
	var shape := RectangleShape2D.new()
	shape.size = LOG_BOAR_SIZE
	(boar.get_node("CollisionShape2D") as CollisionShape2D).shape = shape
	boar.position = Vector2(LOG_X, FLOOR_TOP - LOG_BOAR_SIZE.y * 0.5)
	add_child(boar)
	var sprite := boar.get_node_or_null("VisualRoot/GargoyleSprite") as Sprite2D
	if sprite != null:
		var s: float = EnemyBase.SPRITE_SCALE * LOG_BOAR_SCALE
		sprite.scale = Vector2(s, s)
		sprite.position = Vector2(6.0 * LOG_BOAR_SCALE, LOG_BOAR_SIZE.y * 0.5 - 17.0 * s)
	return boar

## Durée d'un saut normal, du sol au même niveau (temps de jeu).
func _jump_airtime() -> float:
	return 2.0 * absf(float(player.jump_force)) / maxf(float(player.gravity), 1.0)

## Premier saut de la leçon : à 40 % du saut, le temps passe à 70 % pendant 1 s au plus,
## le temps de tirer une première fois ; il revient 0,1 s après le tir. Une seule fois.
func _update_first_jump_slow(delta: float) -> void:
	var grounded: bool = player.is_on_floor()
	match jump_slow_state:
		"armed":
			if not explaining and jump_slow_grounded and not grounded and player.velocity.y < 0.0:
				jump_slow_state = "jump"                     # il vient de sauter
				jump_slow_air = 0.0
		"jump":
			if grounded or explaining:
				jump_slow_state = "armed"                    # retombé avant : ce sera pour le prochain saut
			else:
				jump_slow_air += delta
				if jump_slow_air >= FIRST_JUMP_AT * _jump_airtime():
					jump_slow_state = "slow"
					Engine.time_scale = FIRST_JUMP_SLOW
					jump_slow_end = Time.get_ticks_msec() + int(FIRST_JUMP_MAX * 1000.0)
		"slow":
			if explaining:
				jump_slow_state = "done"                     # touché : l'explication reprend la main sur le temps
			elif Time.get_ticks_msec() >= jump_slow_end:
				_end_first_jump_slow()
	jump_slow_grounded = grounded

func _end_first_jump_slow() -> void:
	if jump_slow_state == "slow" and not explaining:
		Engine.time_scale = 1.0
	jump_slow_state = "done"

func _on_player_shot(_direction: Vector2) -> void:
	if jump_slow_state == "slow":
		jump_slow_end = mini(jump_slow_end, Time.get_ticks_msec() + int(FIRST_JUMP_AFTER_SHOT * 1000.0))

## Leçon du sort de protection : un sanglier fonce et mord ; tenir [S] au sol pare ses coups.
## Trois coups parés vident la bulle (elle revient d'un coup 15 s plus tard) : on l'achève alors avec [L].
func _guard_lesson() -> void:
	encounter_ready = false
	gate_left = GUARD_X - 160.0
	gate_x = GUARD_X + 30.0
	wave.clear()
	guard_blocks = 0
	player.guard.charges = player.guard.MAX_CHARGES
	for action in ["power_primary", "sword_throw", "shot_down"]:   # d'abord parer, pas frapper
		player.locked_actions[action] = true
	_spawn_beast("boar", GUARD_X + 460.0, 1, 150.0)
	wave[0].attack_cooldown = 1.2                         # le temps de voir chaque coup arriver
	await _until_in_reach(GUARD_REACH)
	if not is_inside_tree():
		return
	_unlock("guard")
	hints[9].reveal()
	guard_stage = 1
	await _explain("Un sanglier fonce sur toi.\nTiens [S] au sol : ta bulle pare 3 coups.", false)
	encounter_ready = true

func _on_guard_blocked() -> void:
	if phase == 10 and guard_stage == 1:
		guard_blocks += 1

## Trois coups parés : la bulle est vide. On rend les attaques pour l'achever.
func _guard_empty() -> void:
	encounter_ready = false
	for action in ["power_primary", "sword_throw", "shot_down"]:
		_unlock(action)
	await _explain("Bulle vide : elle revient dans 15 s.\nAchève-le avec [L] !", false)
	encounter_ready = true

func _on_boss_died() -> void:
	phase = 15
	boss_bar.visible = false
	Engine.time_scale = 0.35
	await _real_wait(minf(1.3, explain_auto * 4.0))
	Engine.time_scale = 1.0
	overlay.open("Bien joué !", true)
	overlay.marker.visible = false
	await _real_wait(minf(1.7, explain_auto * 4.0))
	finished.emit()

func _on_player_hurt() -> void:
	if phase >= 15 or player == null:
		return
	var cause := "enemy"
	if phase == 10 and guard_stage == 1:
		cause = "guard"
	if player.has_meta("hurt_by"):                   # sa propre grenade
		cause = String(player.get_meta("hurt_by"))
		player.remove_meta("hurt_by")
	elif boss != null and is_instance_valid(boss) and boss.last_cause != "":
		cause = boss.last_cause
		boss.last_cause = ""
		boss.make_easier()
	hits[cause] += 1
	if (cause != "enemy" and cause != "guard") or hits[cause] <= 2:   # les bêtes : expliqué deux fois, pas plus
		await _explain(WHY[cause], true)
	if is_instance_valid(player) and player.current_health <= 1:
		player.current_health = 3                    # on ne meurt pas ici
		PixelFx.spawn(self, "heal", player.global_position + Vector2(0, -10))

func _physics_process(delta: float) -> void:
	time += delta
	if player == null or not is_instance_valid(player):
		return
	if player.global_position.x > gate_x:
		player.global_position.x = gate_x
		player.velocity.x = minf(player.velocity.x, 0.0)
	if player.global_position.x < gate_left:
		player.global_position.x = gate_left
		player.velocity.x = maxf(player.velocity.x, 0.0)
	if player.is_dashing:
		dash_done = true
	var x: float = player.global_position.x
	match phase:
		0:
			if x > 560.0:
				phase = 1
				_unlock("jump")
				hints[1].reveal()
		1:
			if x > 1480.0:
				phase = 2
				_encounter(2060.0, [["boar", 1960.0, 2, 120.0]], "Un sanglier : c'est un ennemi.\nAppuie sur [L] pour l'attaquer.", "power_primary", 2, BOLT_REACH)
		3:
			if x > 2300.0:
				phase = 4
				_encounter(2880.0, [["bird", 2700.0, 1, 110.0], ["bird", 2790.0, 1, 130.0], ["bird", 2860.0, 1, 95.0]],
					"Des rapaces, à plusieurs.\nAppuie sur [M] pour lancer une onde large.", "sword_throw", 3, WAVE_REACH)
		5:
			if x > AIM_X - 30.0:
				phase = 6
				_aim_lesson()
		7:
			if x > LOG_X - 215.0:
				phase = 8
				_log_lesson()
		8:
			_update_first_jump_slow(delta)
			if encounter_ready and _wave_cleared():
				if jump_slow_state == "slow":
					_end_first_jump_slow()
				jump_slow_state = "done"
				_unlock("sword_throw")
				phase = 9
				gate_x = INF
				gate_left = -INF
		9:
			if x > GUARD_X - 150.0:
				phase = 10
				_guard_lesson()
		10:
			if guard_stage == 1 and guard_blocks >= GUARD_BLOCKS and not explaining:
				guard_stage = 2
				_guard_empty()
			elif guard_stage == 2 and encounter_ready and _wave_cleared():
				phase = 11
				gate_x = INF
				gate_left = -INF
		11:
			if x > 5200.0:
				phase = 12
				_encounter(5800.0, [["boar", 5680.0, 3, 140.0], ["boar", 5725.0, 3, 140.0]],
					"Deux sangliers : lance une grenade avec [K].\nElle roule et explose au bout de 2 s.", "grenade_throw", 7, GRENADE_REACH)
		13:
			if x > ARENA_LEFT + 460.0:
				phase = 14
				_start_boss()
		2, 4, 6, 12:
			if encounter_ready and _wave_cleared():
				if phase == 6:
					_turn_sign(aim_sign)
				phase += 1
				gate_x = INF
				gate_left = -INF
	for i in hearts.size():
		hearts[i].modulate = Color(1, 1, 1, 1) if i < player.current_health else Color(0.2, 0.2, 0.25, 0.5)
	arrow.visible = false                               # les pancartes suffisent
	arrow.position.x = -40.0 + sin(time * 5.0) * 10.0
	if boss != null and is_instance_valid(boss):
		boss_fill.size.x = 400.0 * clampf(float(boss.health) / float(boss.max_health), 0.0, 1.0)
