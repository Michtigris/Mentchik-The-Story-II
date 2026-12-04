extends RefCounted
## Repousse un ennemi quand le joueur perd un cœur (PlayerController._repel_after_hit).
## Le déplacement suit les collisions : l'ennemi s'arrête contre un mur, et au bord du vide s'il était au sol
## (il ne tombe pas dans un trou ; en l'air, il n'est jamais poussé au-dessus d'un trou). Les autres ennemis ne
## l'arrêtent pas. Les distances se comptent entre les bords des deux corps, pas entre leurs centres.

const PX_PER_M := 25.0            # l'échelle du jeu : 25 px = 1 m
const STEP := 8.0                 # on avance par petits pas pour vérifier le vide sous ses pieds
const LEDGE_PROBE := 40.0         # profondeur du sol cherchée sous les pieds
const AIR_PROBE := 800.0          # en l'air : il faut au moins un sol quelque part en dessous (pas un trou)

## Demi-taille de la forme de collision d'un corps (son rectangle, à l'échelle).
static func half_extents(body: Node2D) -> Vector2:
	for child in body.get_children():
		if child is CollisionShape2D and child.shape != null and not child.disabled:
			var s: Vector2 = body.global_scale.abs() * child.scale.abs()
			if child.shape is RectangleShape2D:
				return child.shape.size * 0.5 * s
			if child.shape is CircleShape2D:
				return Vector2.ONE * child.shape.radius * s.x
			if child.shape is CapsuleShape2D:
				return Vector2(child.shape.radius, child.shape.height * 0.5) * s
	return Vector2(12.0, 15.0)

## Écart entre les bords de deux corps (0 s'ils se touchent ou se chevauchent).
static func gap(a: Node2D, b: Node2D) -> float:
	var d := (b.global_position - a.global_position).abs()
	var h := half_extents(a) + half_extents(b)
	return Vector2(maxf(0.0, d.x - h.x), maxf(0.0, d.y - h.y)).length()

## Pousse `body` à l'horizontale, loin de `from`, jusqu'à `to_px` d'écart (ou contre un mur, ou au bord du vide).
## `min_x`/`max_x` : limites de l'arène (un boss n'en sort jamais). Rend la distance parcourue.
static func shove(body: CharacterBody2D, from: Node2D, to_px: float, min_x: float = -INF, max_x: float = INF) -> float:
	var dx := body.global_position.x - from.global_position.x
	var dir := signf(dx)
	if dir == 0.0:
		dir = -signf(from.velocity.x) if from is CharacterBody2D and from.velocity.x != 0.0 else 1.0
	var reach := half_extents(body).x + half_extents(from).x + to_px + 2.0
	var target_x := clampf(from.global_position.x + dir * reach, min_x, max_x)
	var remaining := (target_x - body.global_position.x) * dir
	if remaining <= 0.0:
		return 0.0
	var start_x := body.global_position.x
	# Les autres ennemis ne l'arrêtent pas (sinon celui de derrière bloque tout) : seuls les murs et le vide comptent.
	# (Aucun ennemi n'a d'exception de collision vers un autre : on peut les ajouter puis les retirer sans rien perdre.)
	var ghosts: Array[PhysicsBody2D] = []
	for other in body.get_tree().get_nodes_in_group("enemy"):
		if other != body and other is PhysicsBody2D and not other.is_queued_for_deletion():
			body.add_collision_exception_with(other)
			ghosts.append(other)
	var probe := half_extents(body).y + (LEDGE_PROBE if body.is_on_floor() else AIR_PROBE)
	while remaining > 0.01:
		var step := minf(STEP, remaining)
		if not _floor_below(body, from, body.global_position + Vector2(dir * step, 0.0), probe):
			break   # le bord du vide : il s'arrête là
		var hit := body.move_and_collide(Vector2(dir * step, 0.0))
		if hit != null:
			if absf(hit.get_normal().x) > 0.7:
				break   # un mur
			var rest := hit.get_remainder().slide(hit.get_normal())   # une pente, une marche : il la suit
			if body.move_and_collide(rest) != null:
				break
		remaining -= step
	for other in ghosts:
		if is_instance_valid(other):
			body.remove_collision_exception_with(other)
	body.velocity.x = 0.0
	return absf(body.global_position.x - start_x)

static func _floor_below(body: CharacterBody2D, from: Node2D, at: Vector2, depth: float) -> bool:
	var space := body.get_world_2d().direct_space_state
	var skip: Array[RID] = [body.get_rid()]
	if from is CollisionObject2D:
		skip.append(from.get_rid())   # le joueur n'est pas un sol
	var query := PhysicsRayQueryParameters2D.create(at, at + Vector2(0.0, depth), body.collision_mask, skip)
	return not space.intersect_ray(query).is_empty()
