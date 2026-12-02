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
var enemy_tick := 0.5             # les flammes brûlent aussi les ennemis : 0,25 toutes les 0,5 s
const FLAME_SIZE := 50.0          # hauteur de l'image du jet (img/fx/vent_flame.png)
const LIP_ROW := 7                # img/trou.png : à partir de cette ligne, c'est le rebord avant
const FOOT_Y := 9.0               # le pied du jet, caché derrière ce rebord
var lip: Sprite2D

func _ready() -> void:
	z_index = -4                  # derrière les personnages
	add_to_group("flame_vent")
	hole = Sprite2D.new()
	hole.texture = load("res://img/trou.png")
	hole.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
	add_child(hole)
	var flame := StripSprite.new()        # un jet étroit qui sort de la grille
	flame.setup(load("res://img/fx/vent_flame.png"), 6, 12.0, true)
	flame.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
	flame.visible = false
	flame.z_index = 9             # les flammes passent devant les personnages
	add_child(flame)
	flames.append(flame)
	lip = Sprite2D.new()                  # le rebord avant de la bouche, par-dessus le pied du jet : la flamme sort de l'intérieur
	lip.texture = hole.texture
	lip.region_enabled = true
	lip.region_rect = Rect2(0, LIP_ROW, hole.texture.get_width(), hole.texture.get_height() - LIP_ROW)
	lip.scale = hole.scale
	lip.position.y = (LIP_ROW + lip.region_rect.size.y * 0.5 - hole.texture.get_height() * 0.5) * PixelFx.PIXEL
	lip.z_index = 10
	add_child(lip)

## Allumée, ou sur le point de l'être : les ennemis attendent.
func is_dangerous() -> bool:
	return fmod(time, IDLE_TIME + FIRE_TIME) >= IDLE_TIME - WARN_TIME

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
		for flame in flames:
			flame.scale.y = PixelFx.PIXEL * grow
			flame.position.y = FOOT_Y - FLAME_SIZE * 0.5 * PixelFx.PIXEL * grow     # le pied du jet reste dans le trou
		hole.modulate = Color(2.0, 1.2, 0.8)
		_burn_player()
		enemy_tick -= delta
		if enemy_tick <= 0.0:
			enemy_tick = 0.5
			_burn_enemies()
	elif warning:
		var pulse := 0.5 + 0.5 * sin(time * 26.0)
		hole.modulate = Color(1.2 + pulse * 0.8, 0.9, 0.8)
		spark_timer -= delta
		if spark_timer <= 0.0:
			spark_timer = 0.12
			PixelFx.spawn(get_parent(), "spark", global_position + Vector2(randf_range(-14, 14), randf_range(-26, -4)), Color(1.0, 0.6, 0.25))
	else:
		hole.modulate = Color(1, 1, 1)
	lip.modulate = hole.modulate
	if not burning:
		enemy_tick = 0.5

func _burn_enemies() -> void:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not enemy.has_method("take_burn"):
			continue
		var offset: Vector2 = enemy.global_position - global_position
		if absf(offset.x) < HALF_WIDTH and offset.y > -FLAME_HEIGHT - 20.0 and offset.y < 30.0:
			enemy.take_burn(0.25)

func _burn_player() -> void:
	for player in get_tree().get_nodes_in_group("player"):
		var offset: Vector2 = player.global_position - global_position
		if absf(offset.x) < HALF_WIDTH and offset.y > -FLAME_HEIGHT - 20.0 and offset.y < 30.0 and player.has_method("take_damage"):
			player.take_damage(1, global_position.x)
