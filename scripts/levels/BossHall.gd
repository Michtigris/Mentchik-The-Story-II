extends Node2D
## La salle du boss, au bout du pont : un grand bâtiment fermé par deux vantaux.
## Son flanc, côté pont, est vu en biais comme le tablier : le portail occupe toute la profondeur
## du pont, de la balustrade au rebord avant, avec l'épaisseur du mur et le dallage qui passe dessous.
## Dehors, sa façade cache tout l'intérieur. Devant le portail, un sceau au sol : on reste dessus,
## les vantaux s'ouvrent. Passé le portail, la façade s'efface (on voit la salle, plus le dehors),
## puis les vantaux se referment derrière le joueur — les gargouilles restées dehors y restent.

const PIXEL_FONT = preload("res://fonts/PressStart2P-Regular.ttf")
const GATE_SIZE := Vector2(46.0, 84.0)        # img/salle_portail.png, en pixels du décor
const OPENING := Vector2(6.0, 40.0)           # l'ouverture de l'arche : de x = 6 à x = 40
const LEAF_SIZE := Vector2(17.0, 64.0)        # img/salle_porte.png
const PLATE_BEFORE := 170.0                   # le sceau est posé à cette distance devant les vantaux
# Le flanc biaisé (tools/make_hall_textures.py, salle_entree_*) : profondeur u, hauteur h, épaisseur x,
# en pixels du décor. Un point (x, u, h) s'affiche en (left + (x - u * ENTRY_S) * px, base - (u + h) * px).
const ENTRY_SIZE := Vector2(48.0, 400.0)
const ENTRY_S := 2.0                          # le biais du flanc
const ENTRY_T := 8.0                          # les vantaux sont au fond de l'embrasure
const ENTRY_U := Vector2(4.0, 21.0)           # l'ouverture, de l'avant du tablier vers la balustrade
const ENTRY_LEAF_H := 61.0                    # jusqu'à la pointe de l'arche
const ENTRY_MEDAL := Vector2(12.5, 70.0)      # le médaillon de la clef, (u, h)
const PLATE_HALF := 46.0
const HOLD_TIME := 1.2                        # secondes à rester sur le sceau
const OPEN_TIME := 0.9
const SHUT_TIME := 0.35
const AJAR := 0.12                            # largeur d'un vantail ouvert (vu par la tranche)
const GOLD := Color(1.0, 0.85, 0.4)

var left := 0.0                               # bord gauche du bâtiment (le portail commence ici)
var floor_top := 0.0
var base := 0.0                               # le rebord avant du tablier, au pied de la façade
var px := 2.64
var doors_open := false
var hold := 0.0                               # 0..1 : depuis combien de temps le joueur est sur le sceau
var leaf_width := 1.0                         # 1 = fermé, AJAR = ouvert
var inside := false                           # le joueur a passé le portail
var front: Node2D                             # tout ce qui est devant la salle, vu de dehors
var cover: Node2D                             # le mur qui remplace le dehors, vu de dedans
var leaves: Array = []                        # les vantaux, vus en biais au fond de l'embrasure
var inner_leaves: Array = []                  # les mêmes, vus de la salle (flanc en miroir)
var blocker: StaticBody2D
var plate_rune: Sprite2D
var seal_rune: Sprite2D
var hint: Label
var leaf_tween: Tween

func plate_x() -> float:
	return door_x() - PLATE_BEFORE

## Là où le joueur passe les vantaux, sur la ligne de ses pieds.
func door_x() -> float:
	return left + (ENTRY_T - (base - floor_top) / px * ENTRY_S) * px

## Un point du flanc : x dans l'épaisseur du mur, u en profondeur, h en hauteur (pixels du décor).
func _flank(x: float, u: float, h: float) -> Vector2:
	return Vector2(left + (x - u * ENTRY_S) * px, base - (u + h) * px)

## Là où la salle commence vraiment, après l'épaisseur du portail.
func inner_left() -> float:
	return left + GATE_SIZE.x * px + 16.0

func setup(hall_left: float, hall_right: float, ground_y: float, pixel: float, style: int, tint: Color) -> void:
	left = hall_left
	floor_top = ground_y
	px = pixel
	var suffix := "" if style == 0 else "_2"
	base = floor_top + 34.0                       # le bord avant du tablier : la façade est posée dessus
	var back_base := floor_top - 30.0             # le fond du tablier : le mur du fond s'arrête là
	var top := -240.0
	var width := hall_right - hall_left
	var gate_top := base - GATE_SIZE.y * px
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

	# --- La façade : vue de dehors, elle cache la salle.
	front = Node2D.new()
	front.z_index = 20
	front.modulate = tint
	add_child(front)
	var wall_texture: Texture2D = load("res://img/salle_mur%s.png" % suffix)
	front.add_child(_tiled(wall_texture, Vector2(left, top), Vector2(width, base - top)))
	# Le flanc, côté pont, vu en biais. Dans l'ordre : la salle derrière les vantaux, les vantaux,
	# le flanc derrière Mentchik avec l'embrasure (sous lui), et le pan de flanc devant lui (sur lui).
	var flank_at := Vector2(left - ENTRY_SIZE.x * px, base - ENTRY_SIZE.y * px)
	_front_sprite(load("res://img/salle_entree_dedans%s.png" % suffix), flank_at, -22)
	for side in 2:
		var leaf := Polygon2D.new()
		leaf.texture = load("res://img/salle_porte.png")
		leaf.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		leaf.uv = PackedVector2Array([Vector2(0, LEAF_SIZE.y), Vector2(LEAF_SIZE.x, LEAF_SIZE.y), Vector2(LEAF_SIZE.x, 0), Vector2(0, 0)])
		leaf.z_index = -22
		front.add_child(leaf)
		leaves.append(leaf)
	_front_sprite(load("res://img/salle_entree_fond%s.png" % suffix), flank_at, -21)
	_front_sprite(load("res://img/salle_entree_avant%s.png" % suffix), flank_at, 0)
	seal_rune = _front_sprite(load("res://img/salle_sceau.png"), _flank(0.0, ENTRY_MEDAL.x, ENTRY_MEDAL.y) - Vector2(4.5, 4.5) * px, 0)
	seal_rune.modulate = Color(GOLD.r, GOLD.g, GOLD.b, 0.0)
	# Reliefs : soubassement, deux corniches, une rosace au-dessus du portail, vitraux jumelés entre les contreforts.
	var wall_left := left
	var upper := gate_top - 46.0 * px                              # la seconde corniche, au-dessus de la rosace
	front.add_child(_tiled(load("res://img/salle_socle%s.png" % suffix), Vector2(wall_left, base - 14.0 * px), Vector2(width, 14.0 * px)))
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
	_front_sprite(load("res://img/salle_rosace%s.png" % suffix), Vector2(left + 20.0 * px, gate_top - 40.0 * px), 0)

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
	# Le portail vu de dedans : le même flanc qu'à l'entrée, sur toute la profondeur du pont,
	# retourné en miroir autour du coin du bâtiment (x = left).
	var mirror := Node2D.new()
	mirror.position = Vector2(2.0 * left, 0.0)
	mirror.scale = Vector2(-1.0, 1.0)
	mirror.modulate = Color(0.82, 0.82, 0.86)                      # côté salle, à l'ombre
	cover.add_child(mirror)
	for layer in [["dedans", -22], ["vantaux", -22], ["fond", -21], ["avant", 0]]:
		if layer[0] == "vantaux":
			for side in 2:
				var leaf := Polygon2D.new()
				leaf.texture = load("res://img/salle_porte.png")
				leaf.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				leaf.uv = PackedVector2Array([Vector2(0, LEAF_SIZE.y), Vector2(LEAF_SIZE.x, LEAF_SIZE.y), Vector2(LEAF_SIZE.x, 0), Vector2(0, 0)])
				leaf.z_index = layer[1]
				mirror.add_child(leaf)
				inner_leaves.append(leaf)
			continue
		var sprite := _sprite(load("res://img/salle_entree_%s%s.png" % [layer[0], suffix]), flank_at, layer[1])
		remove_child(sprite)
		mirror.add_child(sprite)

	# --- Le sceau au sol, et la consigne.
	var plate_at := Vector2(plate_x() - 15.0 * px, floor_top - 7.0 * px)      # centré sur la ligne des pieds
	_sprite(load("res://img/salle_dalle%s.png" % suffix), plate_at, -2).modulate = tint
	plate_rune = _sprite(load("res://img/salle_rune.png"), plate_at, -2)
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

func _front_sprite(texture: Texture2D, at: Vector2, z: int) -> Sprite2D:
	var sprite := _sprite(texture, at, z)
	remove_child(sprite)
	front.add_child(sprite)
	return sprite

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
	blocker.position = Vector2(door_x() + 4.0, 300.0)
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
	# Vus de dehors : chaque vantail tourne sur ses gonds, au bord de l'ouverture, et s'ouvre vers la salle.
	var half := (ENTRY_U.y - ENTRY_U.x) * 0.5
	var turn := inverse_lerp(AJAR, 1.0, leaf_width)          # 1 = fermé, 0 = grand ouvert (90°)
	var swing := sqrt(maxf(0.0, 1.0 - turn * turn))
	for side in leaves.size():
		var hinge := ENTRY_U.x if side == 0 else ENTRY_U.y
		var tip_u := hinge + half * turn * (1.0 if side == 0 else -1.0)
		var tip_x := ENTRY_T + half * ENTRY_S * swing   # ouvert à plat contre le mur : sa vraie largeur, sans biais
		var leaf: Polygon2D = leaves[side]
		leaf.polygon = PackedVector2Array([_flank(ENTRY_T, hinge, 0.0), _flank(tip_x, tip_u, 0.0),
				_flank(tip_x, tip_u, ENTRY_LEAF_H), _flank(ENTRY_T, hinge, ENTRY_LEAF_H)])
		var lit := lerpf(0.82, 1.0, inverse_lerp(AJAR, 1.0, leaf_width))
		leaf.color = Color(lit, lit, lit)
		inner_leaves[side].polygon = leaf.polygon
		inner_leaves[side].color = leaf.color
	var glow := 1.0 if doors_open else hold
	plate_rune.modulate = Color(GOLD.r, GOLD.g, GOLD.b, 0.25 + 0.75 * glow)
	seal_rune.modulate = Color(GOLD.r, GOLD.g, GOLD.b, glow)
