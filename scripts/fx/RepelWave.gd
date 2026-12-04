extends Node2D
## Onde de répulsion du joueur (il vient de perdre un cœur) : un anneau qui s'étend jusqu'où les ennemis
## sont repoussés, avec un éclair au centre. `strong` : l'onde des 2 cœurs perdus en 5 s (plus grande, bleutée,
## un second anneau). Purement visuelle.

var radius := 50.0
var strong := false
var life := 0.35
var age := 0.0

func _ready() -> void:
	z_index = 40
	if strong:
		life = 0.5

func _process(delta: float) -> void:
	age += delta
	if age >= life:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var k := age / life
	var grow := 1.0 - pow(1.0 - k, 3.0)
	var color := Color(0.65, 0.9, 1.0) if strong else Color(1.0, 0.95, 0.8)
	# Éclair au centre, très bref.
	if k < 0.35:
		var flash := 1.0 - k / 0.35
		draw_circle(Vector2.ZERO, 22.0 + 30.0 * k, Color(1, 1, 1, 0.55 * flash))
	var r := maxf(4.0, radius * grow)
	var alpha := 1.0 - k
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(color, 0.9 * alpha), 5.0 if strong else 3.0)
	draw_arc(Vector2.ZERO, r * 0.82, 0.0, TAU, 48, Color(color, 0.35 * alpha), 2.0)
	if strong:
		var r2 := maxf(4.0, radius * 0.6 * grow)
		draw_arc(Vector2.ZERO, r2, 0.0, TAU, 40, Color(1, 1, 1, 0.6 * alpha), 3.0)
