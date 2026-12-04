extends Node2D
## Débris de pierre des gargouilles (à la place du sang) :
##   chips() : quelques éclats gris qui volent un peu puis retombent (un coup) ;
##   pile()  : un petit tas de cailloux posé au sol, effacé en fondu 2 s après la mort.
## Tout est dessiné ici en pixel art, à la couleur de la pierre de la gargouille.

const PIXEL := 1.9               # taille d'un pixel à l'écran : celle des gargouilles
const CHIP_LIFE := 0.6           # durée de vie d'un éclat
const GRAVITY := 900.0
const PILE_LIFE := 2.0           # 2 s après la mort, le tas a disparu (chute comprise)...
const PILE_FADE := 0.7           # ...dont un fondu à la fin
const OUTLINE := Color8(24, 24, 30)

# Éclats : [position, vitesse, taille (pixels), couleur]
var chips_left: Array = []
var age := 0.0

## Quelques éclats de pierre (3 à 5) qui partent vers le haut, s'écartent un peu et retombent.
## `push` : sens où l'éclat est projeté (-1 gauche, 1 droite, 0 au hasard).
static func chips(parent: Node, at: Vector2, stone: Color, count: int = -1, push: float = 0.0) -> Node2D:
	if parent == null or not parent.is_inside_tree() or parent.is_queued_for_deletion():
		return null
	var fx: Node2D = load("res://scripts/fx/StoneDebris.gd").new()
	fx.name = "StoneChips"
	fx.z_index = 30
	var n := clampi(count if count > 0 else randi_range(3, 5), 1, 5)
	var tones := [stone.darkened(0.35), stone, stone.lightened(0.25)]
	for i in n:
		var dir := push if push != 0.0 else (-1.0 if randf() < 0.5 else 1.0)
		var vel := Vector2(dir * randf_range(30.0, 110.0) + randf_range(-25.0, 25.0), randf_range(-230.0, -130.0))
		var size := Vector2(randi_range(2, 3), 2) * PIXEL
		fx.chips_left.append([Vector2(randf_range(-6.0, 6.0), randf_range(-4.0, 4.0)), vel, size, tones[i % tones.size()]])
	parent.add_child(fx)
	fx.global_position = at
	return fx

## Petit tas de cailloux là où la gargouille est morte. S'il est en l'air (une volante), il tombe jusqu'au sol.
## `body` : l'ennemi mort (son corps n'est pas un sol) ; `feet` : où sont ses pieds.
static func pile(parent: Node, feet: Vector2, stone: Color, body: CollisionObject2D = null) -> Sprite2D:
	if parent == null or not parent.is_inside_tree() or parent.is_queued_for_deletion():
		return null
	var heap := Sprite2D.new()
	heap.name = "RubblePile"
	heap.texture = ImageTexture.create_from_image(pile_image(stone))
	heap.centered = false
	heap.scale = Vector2(PIXEL, PIXEL)
	heap.offset = Vector2(-heap.texture.get_width() * 0.5, -heap.texture.get_height())   # posé par le bas
	heap.z_index = -1                    # derrière les ennemis et le joueur
	heap.add_to_group("rubble_pile")
	parent.add_child(heap)
	heap.global_position = feet
	var ground := _ground_below(heap, feet, body)
	var tw := heap.create_tween()
	var fall := 0.0
	if ground > feet.y + 2.0:
		fall = minf(sqrt(2.0 * (ground - feet.y) / GRAVITY), PILE_LIFE - PILE_FADE)
		tw.tween_property(heap, "global_position:y", ground, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_interval(maxf(0.01, PILE_LIFE - PILE_FADE - fall))
	tw.tween_property(heap, "modulate:a", 0.0, PILE_FADE)
	tw.tween_callback(heap.queue_free)
	return heap

## Le tas en pixel art : 4 à 5 cailloux ronds empilés, contour sombre, éclairés en haut à gauche (16 x 8).
static func pile_image(stone: Color) -> Image:
	var img := Image.create(16, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var dark := stone.darkened(0.4)
	var light := stone.lightened(0.3)
	# [centre x, centre y, rayon x, rayon y] : la base d'abord, puis ceux qui reposent dessus.
	var stones := [[3.5, 6.0, 3.0, 1.8], [8.0, 6.0, 3.2, 2.0], [12.5, 6.2, 2.6, 1.6], [6.0, 3.6, 2.6, 1.9], [10.0, 3.8, 2.2, 1.7]]
	for s in stones:
		var cx: float = s[0]
		var cy: float = s[1]
		var rx: float = s[2]
		var ry: float = s[3]
		for y in 8:
			for x in 16:
				var dx := (x + 0.5 - cx) / rx
				var dy := (y + 0.5 - cy) / ry
				var d := dx * dx + dy * dy
				if d > 1.0:
					continue
				var c := stone
				if d > 0.62:
					c = OUTLINE
				elif dx + dy < -0.55:
					c = light
				elif dx + dy > 0.45:
					c = dark
				img.set_pixel(x, y, c)
	return img

func _process(delta: float) -> void:
	age += delta
	for chip in chips_left:
		chip[1].y += GRAVITY * delta
		chip[0] += chip[1] * delta
	if age >= CHIP_LIFE:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var alpha := clampf((CHIP_LIFE - age) / 0.2, 0.0, 1.0)   # s'effacent dans les derniers instants
	for chip in chips_left:
		var c: Color = chip[3]
		c.a = alpha
		var edge := OUTLINE
		edge.a = alpha
		draw_rect(Rect2(chip[0] - chip[2] * 0.5 - Vector2(1, 1), chip[2] + Vector2(2, 2)), edge)   # contour sombre, lisible sur la pierre
		draw_rect(Rect2(chip[0] - chip[2] * 0.5, chip[2]), c)

## Hauteur du sol sous `at` (jusqu'à 600 px plus bas), sans compter les ennemis ni le joueur. `at.y` s'il n'y en a pas.
static func _ground_below(node: Node2D, at: Vector2, body: CollisionObject2D) -> float:
	var space := node.get_world_2d().direct_space_state
	var skip: Array[RID] = []
	if body != null and is_instance_valid(body):
		skip.append(body.get_rid())
	var mask: int = body.collision_mask if body != null and is_instance_valid(body) else 1
	for _i in 6:
		var query := PhysicsRayQueryParameters2D.create(at + Vector2(0, -4), at + Vector2(0, 600), mask, skip)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return at.y
		var other: Object = hit["collider"]
		if other is CharacterBody2D:          # un autre ennemi, le joueur, le golem : on passe à travers
			skip.append(hit["rid"])
			continue
		return maxf(at.y, hit["position"].y)
	return at.y
