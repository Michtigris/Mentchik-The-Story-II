extends Node2D
## Bouche à feu dans le sol : 3 s éteinte, puis 2 s de flammes. On saute par-dessus ou on attend.
## Juste avant de s'allumer, le trou rougeoie et crache des étincelles.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const StripSprite = preload("res://scripts/fx/StripSprite.gd")
const IDLE_TIME := 3.0
const FIRE_TIME := 2.0
const WARN_TIME := 0.7
const HALF_WIDTH := 26.0
const FLAME_HEIGHT := 118.0

var time := 0.0                   # décalage de départ : toutes les bouches ne s'allument pas ensemble
var hole: Sprite2D
var flames: Array = []
var spark_timer := 0.0

func _ready() -> void:
	z_index = -4                  # derrière les personnages
	hole = Sprite2D.new()
	hole.texture = load("res://img/trou.png")
	hole.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
	add_child(hole)
	for i in 2:
		var flame := StripSprite.new()
		flame.setup(load("res://img/fx/flame.png"), 9, 13.0 + i * 3.0, true)
		flame.time = i * 0.31
		flame.scale = Vector2(PixelFx.PIXEL * (1.0 - i * 0.25), PixelFx.PIXEL * (1.0 + i * 0.12))
		flame.position = Vector2((i * 2 - 1) * 5.0, -62.0 - i * 6.0)
		flame.visible = false
		flame.z_index = 9         # les flammes passent devant les personnages
		add_child(flame)
		flames.append(flame)

func is_burning() -> bool:
	return fmod(time, IDLE_TIME + FIRE_TIME) >= IDLE_TIME

func _process(delta: float) -> void:
	time += delta
	var phase := fmod(time, IDLE_TIME + FIRE_TIME)
	var burning := phase >= IDLE_TIME
	var warning := not burning and phase >= IDLE_TIME - WARN_TIME
	for flame in flames:
		flame.visible = burning
	if burning:
		var grow := clampf((phase - IDLE_TIME) / 0.15, 0.2, 1.0) * clampf((IDLE_TIME + FIRE_TIME - phase) / 0.2, 0.2, 1.0)
		for i in flames.size():
			flames[i].scale.y = PixelFx.PIXEL * (1.0 + i * 0.12) * grow
			flames[i].position.y = (-62.0 - i * 6.0) * grow
		hole.modulate = Color(2.0, 1.2, 0.8)
		_burn_player()
	elif warning:
		var pulse := 0.5 + 0.5 * sin(time * 26.0)
		hole.modulate = Color(1.2 + pulse * 0.8, 0.9, 0.8)
		spark_timer -= delta
		if spark_timer <= 0.0:
			spark_timer = 0.12
			PixelFx.spawn(get_parent(), "spark", global_position + Vector2(randf_range(-14, 14), randf_range(-26, -4)), Color(1.0, 0.6, 0.25))
	else:
		hole.modulate = Color(1, 1, 1)

func _burn_player() -> void:
	for player in get_tree().get_nodes_in_group("player"):
		var offset: Vector2 = player.global_position - global_position
		if absf(offset.x) < HALF_WIDTH and offset.y > -FLAME_HEIGHT - 20.0 and offset.y < 30.0 and player.has_method("take_damage"):
			player.take_damage(1, global_position.x)
