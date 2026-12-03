extends Node2D
## La salle du boss, au bout du pont : un grand bâtiment fermé par deux vantaux.
## Dehors, sa façade cache tout l'intérieur. Devant le portail, un sceau au sol : on reste dessus,
## les vantaux s'ouvrent. Passé le portail, la façade s'efface (on voit la salle, plus le dehors),
## puis les vantaux se referment derrière le joueur — les gargouilles restées dehors y restent.

const PIXEL_FONT = preload("res://fonts/PressStart2P-Regular.ttf")
const GATE_SIZE := Vector2(46.0, 84.0)        # img/salle_portail.png, en pixels du décor
const OPENING := Vector2(6.0, 40.0)           # l'ouverture de l'arche : de x = 6 à x = 40
const LEAF_SIZE := Vector2(17.0, 64.0)        # img/salle_porte.png
const PLATE_BEFORE := 200.0                   # le sceau est posé à cette distance devant le portail
const PLATE_HALF := 46.0
const HOLD_TIME := 1.2                        # secondes à rester sur le sceau
const OPEN_TIME := 0.9
const SHUT_TIME := 0.35
const AJAR := 0.12                            # largeur d'un vantail ouvert (vu par la tranche)
const GOLD := Color(1.0, 0.85, 0.4)

var left := 0.0                               # bord gauche du bâtiment (le portail commence ici)
var floor_top := 0.0
var px := 2.64
var doors_open := false
var hold := 0.0                               # 0..1 : depuis combien de temps le joueur est sur le sceau
var leaf_width := 1.0                         # 1 = fermé, AJAR = ouvert
var inside := false                           # le joueur a passé le portail
var front: Node2D                             # tout ce qui est devant la salle, vu de dehors
var cover: Node2D                             # le mur qui remplace le dehors, vu de dedans
var leaves: Array = []
var blocker: StaticBody2D
var plate_rune: Sprite2D
var seal_rune: Sprite2D
var hint: Label
var leaf_tween: Tween

func plate_x() -> float:
	return left - PLATE_BEFORE

## Là où la salle commence vraiment, après l'épaisseur du portail.
func inner_left() -> float:
	return left + GATE_SIZE.x * px + 16.0

func setup(hall_left: float, hall_right: float, ground_y: float, pixel: float, style: int, tint: Color) -> void:
	left = hall_left
	floor_top = ground_y
	px = pixel
	var suffix := "" if style == 0 else "_2"
	var base := floor_top + 34.0                  # le bord avant du tablier : la façade est posée dessus
	var back_base := floor_top - 30.0             # le fond du tablier : le mur du fond s'arrête là
	var top := -240.0
	var width := hall_right - hall_left
	var gate_top := base - GATE_SIZE.y * px
	var gate_texture: Texture2D = load("res://img/salle_portail%s.png" % suffix)
	var window_texture: Texture2D = load("res://img/salle_fenetre%s.png" % suffix)

	# --- L'intérieur : mur du fond dans l'ombre, vitraux, colonnes.
	var back := _tiled(load("res://img/salle_fond%s.png" % suffix), Vector2(left, top), Vector2(width, back_base - top))
	back.z_index = -6
	back.modulate = tint
	add_child(back)
	var count := int(width / 300.0)
	for i in count:
		var x := left + 250.0 + i * 300.0
		var column := ColorRect.new()
		column.color = Color(0.0, 0.0, 0.0, 0.3)
		column.position = Vector2(x - 150.0 - 14.0, top)
		column.size = Vector2(28.0, back_base - top)
		column.z_index = -6
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(column)
		var window := _sprite(window_texture, Vector2(x - 7.0 * px, back_base - 78.0 * px), -6)
		window.modulate = Color(1.5, 1.4, 1.3)      # éclairé de dehors
	var skirting := ColorRect.new()
	skirting.color = Color(0.0, 0.0, 0.0, 0.35)
	skirting.position = Vector2(left, back_base - 16.0)
	skirting.size = Vector2(width, 16.0)
	skirting.z_index = -6
	skirting.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(skirting)
	var inner_gate := _sprite(gate_texture, Vector2(left, gate_top), -4)      # le portail vu de dedans, à contre-jour
	inner_gate.modulate = Color(tint.r * 0.6, tint.g * 0.6, tint.b * 0.68)

	# --- Les deux vantaux : chacun tourne sur ses gonds, au bord de l'ouverture.
	for side in 2:
		var leaf := Sprite2D.new()
		leaf.texture = load("res://img/salle_porte.png")
		leaf.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		leaf.centered = false
		leaf.position = Vector2(left + (OPENING.x if side == 0 else OPENING.y) * px, base - LEAF_SIZE.y * px)
		add_child(leaf)
		leaves.append(leaf)

	# --- La façade : vue de dehors, elle cache la salle.
	front = Node2D.new()
	front.z_index = 20
	front.modulate = tint
	add_child(front)
	var wall_texture: Texture2D = load("res://img/salle_mur%s.png" % suffix)
	front.add_child(_tiled(wall_texture, Vector2(left, top), Vector2(GATE_SIZE.x * px, gate_top - top)))
	front.add_child(_tiled(wall_texture, Vector2(left + GATE_SIZE.x * px, top), Vector2(width - GATE_SIZE.x * px, base - top)))
	var gate := _sprite(gate_texture, Vector2(left, gate_top), 0)
	remove_child(gate)
	front.add_child(gate)
	seal_rune = _sprite(load("res://img/salle_sceau.png"), Vector2(left + 18.5 * px, gate_top + 5.5 * px), 0)
	remove_child(seal_rune)
	front.add_child(seal_rune)
	seal_rune.modulate = Color(GOLD.r, GOLD.g, GOLD.b, 0.0)
	# Reliefs : soubassement, deux corniches, une rosace au-dessus du portail, vitraux jumelés entre les contreforts.
	var wall_left := left + GATE_SIZE.x * px
	var upper := gate_top - 46.0 * px                              # la seconde corniche, au-dessus de la rosace
	front.add_child(_tiled(load("res://img/salle_socle%s.png" % suffix), Vector2(wall_left, base - 14.0 * px), Vector2(width - GATE_SIZE.x * px, 14.0 * px)))
	for i in count:
		var x := left + 250.0 + i * 300.0
		for side in [-1.0, 1.0]:
			var window := _sprite(window_texture, Vector2(x + side * 11.0 * px - 7.0 * px, base - 70.0 * px), 0)
			remove_child(window)
			front.add_child(window)
		front.add_child(_tiled(load("res://img/salle_contrefort%s.png" % suffix), Vector2(wall_left if i == 0 else x - 150.0 - 7.0 * px, top), Vector2(14.0 * px, base - top)))      # le premier fait l'angle du portail
	var cornice_texture: Texture2D = load("res://img/salle_corniche%s.png" % suffix)
	for y in [gate_top - 2.0 * px, upper]:
		front.add_child(_tiled(cornice_texture, Vector2(left, y), Vector2(width, 9.0 * px)))
	var rose := _sprite(load("res://img/salle_rosace%s.png" % suffix), Vector2(left + 6.0 * px, gate_top - 40.0 * px), 0)
	remove_child(rose)
	front.add_child(rose)

	# --- Vu de dedans : un mur plein à la place du dehors (on ne voit plus ni le pont ni le ciel).
	cover = Node2D.new()
	cover.z_index = 20
	cover.modulate = Color(tint.r, tint.g, tint.b, 0.0)
	add_child(cover)
	cover.add_child(_tiled(load("res://img/salle_fond%s.png" % suffix), Vector2(left - 2600.0, top), Vector2(2600.0, base - top)))
	var edge := ColorRect.new()                                    # l'arête du mur, côté salle
	edge.color = Color(0.0, 0.0, 0.0, 0.45)
	edge.position = Vector2(left - 14.0, top)
	edge.size = Vector2(14.0, base - top)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(edge)

	# --- Le sceau au sol, et la consigne.
	_sprite(load("res://img/salle_dalle%s.png" % suffix), Vector2(plate_x() - 15.0 * px, floor_top - 5.0 * px), -4).modulate = tint
	plate_rune = _sprite(load("res://img/salle_rune.png"), Vector2(plate_x() - 15.0 * px, floor_top - 5.0 * px), -4)
	hint = Label.new()
	hint.text = "RESTE SUR LE SCEAU"
	hint.add_theme_font_override("font", PIXEL_FONT)
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", GOLD)
	hint.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.14))
	hint.add_theme_constant_override("outline_size", 6)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.size = Vector2(320.0, 20.0)
	hint.position = Vector2(plate_x() - 160.0, floor_top - 128.0)
	hint.z_index = 21
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	reset()

func _tiled(texture: Texture2D, at: Vector2, size_px: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.stretch_mode = TextureRect.STRETCH_TILE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.size = size_px / px
	rect.scale = Vector2(px, px)
	rect.position = at
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect

func _sprite(texture: Texture2D, at: Vector2, z: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.scale = Vector2(px, px)
	sprite.position = at
	sprite.z_index = z
	add_child(sprite)
	return sprite

## Tout revient comme à l'arrivée : vantaux fermés, sceau éteint.
func reset() -> void:
	if leaf_tween != null:
		leaf_tween.kill()
	doors_open = false
	hold = 0.0
	leaf_width = 1.0
	inside = false
	front.modulate.a = 1.0
	cover.modulate.a = 0.0
	_set_blocker(true)
	_apply()

func _set_blocker(on: bool) -> void:
	if on == (blocker != null and is_instance_valid(blocker)):
		return
	if not on:
		blocker.queue_free()
		blocker = null
		return
	blocker = StaticBody2D.new()                 # vantaux fermés : personne ne passe
	blocker.position = Vector2(left + 10.0, 300.0)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(24.0, 1400.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	blocker.add_child(collision)
	add_child(blocker)

func open_doors() -> void:
	if doors_open:
		return
	doors_open = true
	_set_blocker(false)
	_swing(AJAR, OPEN_TIME)

## Les vantaux claquent derrière le joueur.
func shut() -> void:
	doors_open = false
	_swing(1.0, SHUT_TIME)

func _swing(target: float, time: float) -> void:
	if leaf_tween != null:
		leaf_tween.kill()
	leaf_tween = create_tween()
	leaf_tween.tween_property(self, "leaf_width", target, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

## À appeler à chaque image avec le joueur.
func tick(player: Node2D, delta: float) -> void:
	var x := player.global_position.x
	if not doors_open and not inside:
		var on_plate: bool = absf(x - plate_x()) < PLATE_HALF and player.has_method("is_on_floor") and player.is_on_floor()
		hold = clampf(hold + (delta / HOLD_TIME if on_plate else -delta * 1.5), 0.0, 1.0)
		if hold >= 1.0:
			open_doors()
			if player.has_method("shake_camera"):
				player.shake_camera(4.0, 0.35)
	inside = x > left + GATE_SIZE.x * px * 0.5
	front.modulate.a = move_toward(front.modulate.a, 0.0 if inside else 1.0, delta * 3.0)
	cover.modulate.a = 1.0 - front.modulate.a
	hint.visible = not doors_open and not inside and absf(x - plate_x()) < 420.0
	_apply()

func _apply() -> void:
	var seen_inside := front.modulate.a < 0.5
	for side in leaves.size():
		var leaf: Sprite2D = leaves[side]
		leaf.scale = Vector2(px * leaf_width * (1.0 if side == 0 else -1.0), px)
		leaf.z_index = -5 if seen_inside else 19      # derrière le portail, qu'on le voie de dehors ou de dedans
		var shade := lerpf(0.5, 1.0, inverse_lerp(AJAR, 1.0, leaf_width)) * (0.7 if seen_inside else 1.0)
		leaf.modulate = Color(shade, shade, shade)
	var glow := 1.0 if doors_open else hold
	plate_rune.modulate = Color(GOLD.r, GOLD.g, GOLD.b, 0.25 + 0.75 * glow)
	seal_rune.modulate = Color(GOLD.r, GOLD.g, GOLD.b, glow)
