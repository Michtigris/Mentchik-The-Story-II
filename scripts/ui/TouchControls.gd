extends CanvasLayer
## Contrôles tactiles (téléphone, version web) et pause quand la page est cachée.
##
## Les boutons n'inventent aucune commande : ils envoient au jeu les mêmes touches que le clavier
## (flèches, Espace, Maj, L, M, K, P, O, I, Échap, Entrée, R). Tout le code qui lit le clavier
## marche donc tel quel, et la version PC ne change pas.
## Ils n'apparaissent qu'après un premier toucher (ou d'emblée sur un écran tactile, en web).
## Gauche : une croix (glisser le pouce dessus = marcher, viser, plonger). Droite : les actions.

const FONT = preload("res://fonts/PressStart2P-Regular.ttf")

## Libellés des touches sur tactile : pancartes et textes du tutoriel montrent les boutons.
const LABELS := {
	"Q": "<", "A": "<", "D": ">", "Z": "^", "S": "v",
	"ESPACE": "SAUT", "MAJ": "DASH", "L": "TIR", "M": "ONDE", "K": "GRENADE",
	"P": "SOIN", "O": "TEMPS", "I": "VITRAUX", "ECHAP": "PAUSE", "ÉCHAP": "PAUSE", "ENTREE": "OK", "ENTRÉE": "OK",
}

static var touch_mode := false      # un doigt a touché l'écran : boutons affichés, libellés tactiles
## Bords de l'écran à éviter (encoche, coins arrondis de l'iPhone), en pixels du jeu. Sur le web, le jeu
## remplit tout l'écran (viewport-fit=cover) : boutons et HUD se tiennent à l'intérieur de ces marges.
static var safe_left := 0.0
static var safe_right := 0.0
static var safe_top := 0.0
static var safe_bottom := 0.0
var safe_poll := 0.0

const SIZE := 1.3                   # boutons tactiles : taille (1 = premier essai, jugé un peu petit)
const ZOOM := 1.3                   # téléphone : la caméra s'approche (monde et personnage plus grands)

## Touche citée entre crochets dans un texte du tutoriel -> bouton qui la porte.
const KEY_BUTTON := {"ESPACE": "jump", "MAJ": "dash", "L": "attack", "M": "wave", "K": "grenade", "P": "heal", "O": "time", "I": "gems"}
## Bouton -> action du joueur (verrouillée tant que le tutoriel ne l'a pas présentée).
const BUTTON_ACTION := {"jump": "jump", "dash": "dash", "attack": "power_primary", "wave": "sword_throw", "grenade": "grenade_throw", "heal": "power_secondary", "time": "sandevistan"}

## Le libellé à montrer pour une touche du clavier (le clavier sur PC, le bouton sur téléphone).
static func key_label(key: String) -> String:
	if not touch_mode:
		return key
	return String(LABELS.get(key.to_upper(), key))

class TouchButton:
	var id := ""
	var label := ""
	var key: Key = KEY_NONE
	var center := Vector2.ZERO
	var radius := 60.0
	var shown := false
	var held := false

var pad_root: Control
var buttons: Array[TouchButton] = []
var by_id := {}
var fingers := {}                   # index du doigt -> id du bouton ("pad" pour la croix)
var pad_dirs := {}                  # index du doigt -> directions tenues sur la croix
var pad_center := Vector2.ZERO
var pad_radius := 130.0
var pad_shown := false
var key_holds := {}                 # touche -> nombre de doigts qui la tiennent
var mode := ""
var explained := {}                 # boutons cités par le texte du tutoriel affiché
var pending_id := ""                # bouton touché pendant le texte : il agira dès que le jeu reprend
var pending_wait := 0.0

# Page cachée / téléphone en portrait (web) : le jeu s'arrête et se tait.
var web_hidden := false
var web_portrait := false
var halted := false
var paused_before := false
var muted_before := false
var js_callbacks: Array = []        # garder les rappels JS en vie

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	pad_root = PadView.new()
	pad_root.owner_controls = self
	pad_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad_root.mouse_filter = Control.MOUSE_FILTER_STOP   # un doigt sur un bouton ne clique pas le menu derrière
	add_child(pad_root)
	_add_button("jump", "SAUT", KEY_SPACE, 84.0)
	_add_button("attack", "TIR", KEY_L, 70.0)
	_add_button("wave", "ONDE", KEY_M, 58.0)
	_add_button("dash", "DASH", KEY_SHIFT, 58.0)
	_add_button("grenade", "GRENADE", KEY_K, 52.0)
	_add_button("heal", "SOIN", KEY_P, 44.0)
	_add_button("time", "TEMPS", KEY_O, 44.0)
	_add_button("menu", "PAUSE", KEY_ESCAPE, 40.0)   # Échap : le menu pause
	_add_button("gems", "VITRAUX", KEY_I, 40.0)
	_add_button("restart", "R", KEY_R, 46.0)
	_add_button("skip", "PASSER", KEY_ENTER, 52.0)
	_add_button("close", "FERMER", KEY_ESCAPE, 44.0)
	if OS.has_feature("web"):
		_setup_web()

func _add_button(id: String, label: String, key: Key, radius: float) -> void:
	var b := TouchButton.new()
	b.id = id
	b.label = label
	b.key = key
	b.radius = radius
	buttons.append(b)
	by_id[id] = b

# ------------------------------------------------------------------ ce qui est à l'écran
func _process(delta: float) -> void:
	var new_mode := _current_mode() if touch_mode else ""
	explained = _explained_buttons() if new_mode == "explain" else {}
	if new_mode != mode:
		# Jeu <-> texte du tutoriel : même croix, le pouce reste posé. Sinon on relâche tout.
		var keep := (mode == "game" or mode == "explain") and (new_mode == "game" or new_mode == "explain")
		mode = new_mode
		if not keep:
			_release_all()
	_layout()
	pad_root.visible = mode != ""
	pad_root.queue_redraw()
	_apply_zoom()
	_fire_pending(delta)
	if OS.has_feature("web"):
		safe_poll -= delta
		if safe_poll <= 0.0:
			safe_poll = 1.0                    # l'iPhone donne ses marges un peu après la rotation
			_read_web_safe_area()

## Les boutons dont parle le texte du tutoriel à l'écran : ils apparaissent avec le texte.
func _explained_buttons() -> Dictionary:
	var out := {}
	for group in ["tutorial", "gem_tutorial"]:
		var tuto := get_tree().get_first_node_in_group(group)
		if tuto == null:
			continue
		var overlay = tuto.get("overlay")
		var label = overlay.get("label") if overlay is Object and is_instance_valid(overlay) else null
		var text := String(label.get("text")) if label is Object else ""
		var rest := text
		while true:
			var a := rest.find("[")
			var b := rest.find("]", a + 1) if a >= 0 else -1
			if a < 0 or b < 0:
				break
			var key := rest.substr(a + 1, b - a - 1).to_upper()
			if KEY_BUTTON.has(key):
				out[KEY_BUTTON[key]] = true
			rest = rest.substr(b + 1)
	return out

## Bouton touché pendant un texte du tutoriel : la touche a fermé le texte ; dès que l'action
## est débloquée et que le joueur peut agir, on la rejoue. Un seul appui suffit.
func _fire_pending(delta: float) -> void:
	if pending_id == "":
		return
	if mode != "game":
		return
	pending_wait -= delta
	var action: String = BUTTON_ACTION.get(pending_id, "")
	if pending_wait > 0.0 or (action != "" and _locked(action)):
		if pending_wait < -1.5:
			pending_id = ""                    # l'action n'est jamais venue : on oublie
		return
	var b: TouchButton = by_id[pending_id]
	pending_id = ""
	if b.held:
		_send_key(b.key, false)            # toujours tenu : on relâche et on rappuie
		_send_key(b.key, true)
	else:
		_tap_key(b.key)

## Appui bref : enfoncée une image au moins, sinon le jeu ne la voit pas.
func _tap_key(key: Key) -> void:
	_send_key(key, true)
	await get_tree().create_timer(0.06, true, false, true).timeout
	if int(key_holds.get(key, 0)) == 0:
		_send_key(key, false)

## Téléphone : la caméra du joueur s'approche. Sur PC (jamais touché), rien ne change.
func _apply_zoom() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or not player.has_node("Camera2D"):
		return
	var cam := player.get_node("Camera2D") as Camera2D
	var want := Vector2.ONE * (ZOOM if touch_mode else 1.0)
	if cam.zoom != want:
		cam.zoom = want

## "game" (en jeu), "explain" (texte du tutoriel), "cinematic", "gems" (menu des Vitraux), "" (menus : on touche directement).
func _current_mode() -> String:
	if halted:
		return ""
	var tree := get_tree()
	var cinematic := tree.get_first_node_in_group("cinematic")
	if cinematic != null:
		return "" if bool(cinematic.get("asking")) else "cinematic"
	for node in tree.get_nodes_in_group("modal_ui"):
		if node is CanvasLayer and (node as CanvasLayer).visible:
			return ""
	var main := tree.current_scene
	if main != null and main.get("tutorial_prompt") != null and is_instance_valid(main.get("tutorial_prompt")):
		return ""
	var menu_layer = main.get("menu_ui_layer") if main != null else null
	if menu_layer is CanvasLayer and (menu_layer as CanvasLayer).visible:
		return ""
	var equipment := tree.get_first_node_in_group("equipment_ui")
	if equipment != null and equipment.has_method("is_panel_open") and equipment.is_panel_open():
		return "gems"
	var player := tree.get_first_node_in_group("player")
	if player == null or not (player as Node2D).is_visible_in_tree():
		return ""
	for group in ["tutorial", "gem_tutorial"]:
		var tuto := tree.get_first_node_in_group(group)
		if tuto != null and bool(tuto.get("explaining")):
			return "explain"
	return "game"

func _locked(action: String) -> bool:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return false
	var locks = player.get("locked_actions")
	return locks is Dictionary and (locks as Dictionary).has(action)

func _player_power(method: String, arg = null) -> bool:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return false
	var pm = player.get("power_manager")
	if pm == null or not pm.has_method(method):
		return false
	var result = pm.call(method) if arg == null else pm.call(method, arg)
	if result is Dictionary:
		return not (result as Dictionary).is_empty()
	return bool(result)

func _layout() -> void:
	var vs := pad_root.get_viewport_rect().size
	for b in buttons:
		b.shown = false
	pad_shown = false
	match mode:
		"game", "explain":
			pad_shown = true
			pad_radius = 128.0 * SIZE
			pad_center = Vector2(30.0 + safe_left + pad_radius, vs.y - 30.0 - safe_bottom - pad_radius)
			var br := Vector2(vs.x - safe_right, vs.y - safe_bottom)   # coin bas droit : les actions s'y rangent
			_place("jump", br - Vector2(146, 146), _usable("jump"), 84.0)
			_place("attack", br - Vector2(377, 112), _usable("attack"), 70.0)
			_place("wave", br - Vector2(340, 320), _usable("wave"), 58.0)
			_place("dash", br - Vector2(127, 380), _usable("dash") and _player_power("can_dash_ability"), 58.0)
			_place("grenade", br - Vector2(572, 91), _usable("grenade"), 52.0)
			_place("heal", br - Vector2(533, 260), _usable("heal") and _player_power("has_power", 3), 44.0)
			_place("time", br - Vector2(110, 518), _usable("time") and _player_power("time_option"), 44.0)
			# Coin haut droit : PAUSE et VITRAUX, assez grands pour le doigt (les vitraux du HUD passent à gauche).
			_place("menu", Vector2(vs.x - safe_right - 76.0, safe_top + 74.0), true, 50.0)
			var in_tuto := get_tree().get_first_node_in_group("tutorial") != null
			_place("gems", Vector2(vs.x - safe_right - 220.0, safe_top + 74.0), not in_tuto, 50.0)
			var level: Variant = get_tree().current_scene.get("current_level") if get_tree().current_scene != null else null
			var prompt: Variant = (level as Node).get("restart_prompt") if level is Node and is_instance_valid(level) else null
			_place("restart", Vector2(vs.x * 0.5, 160.0), prompt is Control and (prompt as Control).visible, 46.0)
		"cinematic":
			_place("skip", Vector2(vs.x - safe_right - 130.0, vs.y - safe_bottom - 110.0), true, 52.0)
		"gems":
			_place("close", Vector2(vs.x - safe_right - 90.0, safe_top + 90.0), true, 54.0)

## Bouton affiché : action déjà débloquée, ou citée par le texte du tutoriel à l'écran.
func _usable(id: String) -> bool:
	return explained.has(id) or not _locked(BUTTON_ACTION[id])

func _place(id: String, center: Vector2, shown: bool, radius: float) -> void:
	var b: TouchButton = by_id[id]
	b.center = center
	b.shown = shown
	b.radius = radius * SIZE

# ------------------------------------------------------------------ doigts
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not touch_mode:
			touch_mode = true
			mode = _current_mode()
			_layout()
		if st.pressed:
			var hit := _hit(st.position)
			if hit != "":
				fingers[st.index] = hit
				_finger_on(st.index, hit, st.position)
				get_viewport().set_input_as_handled()
			elif mode == "explain":
				# Un texte du tutoriel : toucher l'écran n'importe où le ferme (comme Entrée).
				_tap_key(KEY_ENTER)
				get_viewport().set_input_as_handled()
		elif fingers.has(st.index):
			_finger_off(st.index)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if not fingers.has(sd.index):
			return
		var current: String = fingers[sd.index]
		if current == "pad":
			_pad_update(sd.index, sd.position)
		else:
			var hit := _hit(sd.position)
			if hit != "" and hit != "pad" and hit != current:   # le pouce glisse d'un bouton à l'autre
				_finger_off(sd.index)
				fingers[sd.index] = hit
				_finger_on(sd.index, hit, sd.position)
		get_viewport().set_input_as_handled()

## Le bouton sous ce point ("pad" pour la croix), "" si aucun.
func _hit(pos: Vector2) -> String:
	if mode == "":
		return ""
	var best := ""
	var best_d := INF
	for b in buttons:
		if not b.shown:
			continue
		var d := pos.distance_to(b.center)
		if d <= b.radius * 1.18 and d < best_d:
			best = b.id
			best_d = d
	if best != "":
		return best
	if pad_shown and pos.distance_to(pad_center) <= pad_radius * 1.35:
		return "pad"
	return ""

func _finger_on(index: int, id: String, pos: Vector2) -> void:
	if id == "pad":
		pad_dirs[index] = []
		_pad_update(index, pos)
		return
	var b: TouchButton = by_id[id]
	b.held = true
	if mode == "explain" and BUTTON_ACTION.has(id):
		pending_id = id                    # ferme le texte, puis l'action partira toute seule
		pending_wait = 0.16                # après le court blocage qui suit chaque texte
	_hold(b.key, true)

func _finger_off(index: int) -> void:
	var id: String = fingers[index]
	fingers.erase(index)
	if id == "pad":
		for key in pad_dirs.get(index, []):
			_hold(key, false)
		pad_dirs.erase(index)
		return
	var b: TouchButton = by_id[id]
	_hold(b.key, false)
	b.held = fingers.values().has(id)

func _pad_update(index: int, pos: Vector2) -> void:
	var d := pos - pad_center
	var wanted: Array = []
	if d.length() > pad_radius * 0.22:
		var ang := d.angle()                          # 8 secteurs : diagonales = deux touches
		if absf(d.x) > pad_radius * 0.2 and cos(ang) > 0.38:
			wanted.append(KEY_RIGHT)
		elif absf(d.x) > pad_radius * 0.2 and cos(ang) < -0.38:
			wanted.append(KEY_LEFT)
		if sin(ang) < -0.5:
			wanted.append(KEY_UP)
		elif sin(ang) > 0.5:
			wanted.append(KEY_DOWN)
	var before: Array = pad_dirs.get(index, [])
	for key in before:
		if not wanted.has(key):
			_hold(key, false)
	for key in wanted:
		if not before.has(key):
			_hold(key, true)
	pad_dirs[index] = wanted

func _hold(key: Key, pressed: bool) -> void:
	var count: int = key_holds.get(key, 0)
	count = count + 1 if pressed else maxi(0, count - 1)
	key_holds[key] = count
	if pressed and count == 1:
		_send_key(key, true)
	elif not pressed and count == 0:
		_send_key(key, false)

func _send_key(key: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = pressed
	Input.parse_input_event(ev)

## Tout relâcher (changement d'écran, page cachée) : aucune touche ne reste enfoncée.
func _release_all() -> void:
	for key in key_holds.keys():
		if int(key_holds[key]) > 0:
			_send_key(key, false)
	key_holds.clear()
	fingers.clear()
	pad_dirs.clear()
	for b in buttons:
		b.held = false

# ------------------------------------------------------------------ dessin
class PadView extends Control:
	var owner_controls
	func _has_point(point: Vector2) -> bool:
		return owner_controls != null and owner_controls._hit(point) != ""
	func _draw() -> void:
		var c = owner_controls
		if c == null or c.mode == "":
			return
		if c.pad_shown:
			_draw_pad(c)
		for b in c.buttons:
			if b.shown:
				_draw_button(b)
	func _draw_pad(c) -> void:
		var center: Vector2 = c.pad_center
		var r: float = c.pad_radius
		draw_circle(center, r, Color(0.05, 0.06, 0.12, 0.3))
		draw_arc(center, r, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 3.0, true)
		var held := {}
		for dirs in c.pad_dirs.values():
			for key in dirs:
				held[key] = true
		var arms := [[KEY_RIGHT, Vector2.RIGHT], [KEY_LEFT, Vector2.LEFT], [KEY_UP, Vector2.UP], [KEY_DOWN, Vector2.DOWN]]
		for arm in arms:
			var dir: Vector2 = arm[1]
			var on: bool = held.has(arm[0])
			var tip := center + dir * r * 0.82
			var side := dir.orthogonal() * r * 0.2
			var base := center + dir * r * 0.5
			draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), Color(1, 0.9, 0.55, 0.85) if on else Color(1, 1, 1, 0.45))
		draw_circle(center, r * 0.16, Color(1, 1, 1, 0.18))
	func _draw_button(b) -> void:
		var fill := Color(1.0, 0.86, 0.45, 0.45) if b.held else Color(0.05, 0.06, 0.12, 0.34)
		draw_circle(b.center, b.radius, fill)
		draw_arc(b.center, b.radius, 0.0, TAU, 40, Color(1, 1, 1, 0.5), 3.0, true)
		var fs := 20 if b.label.length() <= 4 else (16 if b.label.length() <= 6 else 14)
		# Le mot tient dans le rond (police à chasse fixe : une lettre = fs pixels de large).
		fs = mini(fs, int(b.radius * 1.5 / maxf(1.0, float(b.label.length()))))
		var ts := FONT.get_string_size(b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var pos: Vector2 = b.center + Vector2(-ts.x * 0.5, fs * 0.5)
		draw_string_outline(FONT, pos, b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.6))
		draw_string(FONT, pos, b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.9))

# ------------------------------------------------------------------ web : page cachée, portrait
func _setup_web() -> void:
	var touch = JavaScriptBridge.eval("document.documentElement.classList.contains('mentchik-touch')", true)
	if bool(touch):
		touch_mode = true
	var on_vis := JavaScriptBridge.create_callback(_on_web_visibility)
	js_callbacks.append(on_vis)
	var document := JavaScriptBridge.get_interface("document")
	if document != null:
		document.addEventListener("visibilitychange", on_vis)
	var window := JavaScriptBridge.get_interface("window")
	if window != null:
		var on_resize := JavaScriptBridge.create_callback(_on_web_resize)
		js_callbacks.append(on_resize)
		window.addEventListener("resize", on_resize)
		window.addEventListener("orientationchange", on_resize)
		window.addEventListener("pagehide", on_vis)
		window.addEventListener("pageshow", on_vis)
	_on_web_visibility([])
	_on_web_resize([])

## Marges sûres de la page (env(safe-area-inset-*), lues par tools/web_mobile.html), converties en pixels du jeu.
func _read_web_safe_area() -> void:
	var raw = JavaScriptBridge.eval("window.mentchikSafe ? window.mentchikSafe() : ''", true)
	var parts := String(raw).split(",")
	if parts.size() < 5 or float(parts[4]) <= 0.0:
		return
	var ratio := pad_root.get_viewport_rect().size.x / float(parts[4])
	safe_left = float(parts[0]) * ratio
	safe_top = float(parts[1]) * ratio
	safe_right = float(parts[2]) * ratio
	safe_bottom = float(parts[3]) * ratio

func _on_web_visibility(_args: Array) -> void:
	web_hidden = bool(JavaScriptBridge.eval("document.hidden", true))
	_update_halt()

func _on_web_resize(_args: Array) -> void:
	web_portrait = bool(JavaScriptBridge.eval("document.documentElement.classList.contains('mentchik-touch') && window.innerHeight > window.innerWidth", true))
	_read_web_safe_area()
	_update_halt()

## Page cachée, ou téléphone tenu droit (l'écran « tourne ton téléphone » couvre le jeu) : pause et silence.
func _update_halt() -> void:
	var want := web_hidden or web_portrait
	if want == halted:
		return
	halted = want
	JavaScriptBridge.eval("window.mentchikSfx && window.mentchikSfx.mute(%s)" % ("true" if halted else "false"), true)   # bruitages en direct (WebSfx)
	if halted:
		_release_all()
		paused_before = get_tree().paused
		get_tree().paused = true
		muted_before = AudioServer.is_bus_mute(0)
		AudioServer.set_bus_mute(0, true)
	else:
		AudioServer.set_bus_mute(0, muted_before)
		# Deux images d'attente : la première, au retour, porte tout le temps passé caché.
		await get_tree().process_frame
		await get_tree().process_frame
		if not halted:
			get_tree().paused = paused_before
