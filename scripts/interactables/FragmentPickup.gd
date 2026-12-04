extends Area2D

@export var fragment_name := "Eclat principal"
@onready var visual: Polygon2D = $Visual
var glow_nodes: Array[Polygon2D] = []
var time_accum := 0.0
var gem_sprite: Sprite2D
var pickup_delay := 0.0  # secondes avant de pouvoir le ramasser (laisse voir l'apparition)
var loot := ""           # butin du semi-boss ("cost", "heart", "attack", "speed", "golem", "gem") ; vide : la gemme de fin de niveau

func _ready() -> void:
	visual.visible = false
	gem_sprite = Sprite2D.new()
	gem_sprite.texture = load("res://img/shard.png")
	gem_sprite.scale = Vector2(1.0, 1.0)
	gem_sprite.modulate = Color(1.0, 0.92, 0.55)
	add_child(gem_sprite)
	for i in range(3):
		var shard := Polygon2D.new()
		shard.polygon = PackedVector2Array([
			Vector2(0, -6),
			Vector2(4, 0),
			Vector2(0, 6),
			Vector2(-4, 0)
		])
		shard.color = Color(0.5, 0.85, 1.0, 0.65)
		add_child(shard)
		glow_nodes.append(shard)

func _process(delta: float) -> void:
	time_accum += delta
	gem_sprite.position.y = sin(time_accum * 3.2) * 3.0   # elle flotte
	gem_sprite.modulate.a = 0.85 + 0.15 * sin(time_accum * 7.0)
	for i in range(glow_nodes.size()):
		var angle := time_accum * 1.7 + i * TAU / glow_nodes.size()
		glow_nodes[i].position = Vector2(cos(angle), sin(angle)) * 22.0
		glow_nodes[i].rotation = -time_accum * 2.2
		glow_nodes[i].color.a = 0.35 + 0.3 * absf(sin(time_accum * 2.5 + i))

## Donne au pickup la couleur d'une gemme.
func set_gem_color(color: Color) -> void:
	gem_sprite.modulate = color.lightened(0.15)
	for shard in glow_nodes:
		shard.color = Color(color.r, color.g, color.b, 0.65)

## La couleur des éclats qui tournent autour (bleu vitrail par défaut).
func set_glow_color(color: Color) -> void:
	for shard in glow_nodes:
		shard.color = Color(color.r, color.g, color.b, 0.65)

## Une autre image que l'éclat (cœur, golem), ramenée à `height` pixels de haut.
func set_icon(texture: Texture2D, height: float) -> void:
	gem_sprite.texture = texture
	gem_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	gem_sprite.scale = Vector2.ONE * height / maxf(1.0, float(texture.get_height()))
	gem_sprite.modulate = Color(1, 1, 1)

func interact(player: Node) -> void:
	if time_accum < pickup_delay:
		return
	var level := player.get_parent()
	if loot != "":
		if level != null and level.has_method("on_loot_collected"):
			level.on_loot_collected(loot)
		queue_free()
		return
	if level != null and level.has_method("on_fragment_collected"):
		level.on_fragment_collected(fragment_name)
	queue_free()
