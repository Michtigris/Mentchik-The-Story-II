extends Node2D
## Bouche à feu dans le sol : 4,5 s éteinte, puis 2 s de flammes. On saute par-dessus ou on attend.
## Juste avant de s'allumer, les grilles rougeoient et crachent des étincelles.
## Deux grilles l'une derrière l'autre barrent toute la largeur du tablier : on ne la contourne pas.
## Trois puissances, tirées à la création du niveau : faible, moyenne, forte. Chacune s'arrête à une hauteur
## calée sur les dalles des niveaux (hauteur du centre de la dalle au-dessus de la ligne de marche) :
##   basses 64-84, normales 112-126, moyennes 150-180 (arènes), hautes 200 et plus.
## Une dalle : dessus à 10 px au-dessus de son centre (17 px pour le dessus dessiné), bas de sa face à 19,8 px dessous.
## Le dessin et la zone qui brûle s'arrêtent à la même ligne.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const StripSprite = preload("res://scripts/fx/StripSprite.gd")
const IDLE_TIME := 4.5            # était 3 s : un cycle de 6,5 s au lieu de 5 (+30 %)
const FIRE_TIME := 2.0
const WARN_TIME := 0.7
const HALF_WIDTH := 26.0
const FLOOR_LINE := -8.0          # la ligne de marche, par rapport au nœud (le niveau le pose à floor_top + 8)
const SLAB_FACE_BELOW := 19.8     # le bas de la face avant d'une dalle, sous le centre de son corps (-4 + 9 px x 2,64, vue de 720 de haut)
## Par puissance : l'image du jet (img/fx/) et la hauteur du haut de la flamme au-dessus de la ligne de marche.
const POWERS := [
	{"fx": "vent_flame_0", "top": 70.0},     # faible : sous les pieds d'un ennemi posé sur une dalle basse (64 -> pieds à 74)
	{"fx": "vent_flame_1", "top": 88.0},     # moyenne : sous la face d'une dalle normale (112 -> bas de la face à 92)
	{"fx": "vent_flame_2", "top": 208.0},    # forte : par-dessus les dalles moyennes (180 -> dessus dessiné à 197), sous les pieds sur une dalle haute (200 -> 210)
]
const FLAME_FRAMES := 6
const MOUTHS := [-24.0, 4.0]    # les deux grilles, du fond du tablier vers le bord avant (y par rapport au nœud)
const LIP_ROW := 7                # img/trou.png : à partir de cette ligne, c'est le rebord avant
const FOOT_Y := 9.0               # le pied du jet, caché derrière ce rebord

var grid_texture: Texture2D        # la grille, dans la pierre du pont (fixée par le niveau avant l'ajout)
var power := 1                    # 0 faible, 1 moyenne, 2 forte (fixée par le niveau avant l'ajout)
var flame_top := 88.0              # hauteur du haut de la flamme au-dessus de la ligne de marche
var time := 0.0                   # décalage de départ : toutes les bouches ne s'allument pas ensemble
var hole: Sprite2D                # la grille du fond (les autres sont dans `holes`)
var holes: Array = []
var lips: Array = []
var flames: Array = []
var spark_timer := 0.0
var enemy_tick := 0.5             # les flammes brûlent aussi les ennemis : 0,25 toutes les 0,5 s

func _ready() -> void:
	z_index = -4                  # derrière les personnages
	add_to_group("flame_vent")
	var texture: Texture2D = grid_texture if grid_texture != null else load("res://img/trou.png")
	for i in MOUTHS.size():
		var front := i == MOUTHS.size() - 1
		var grid := Sprite2D.new()
		grid.texture = texture
		grid.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
		grid.position.y = MOUTHS[i]
		add_child(grid)
		holes.append(grid)
		var flame := StripSprite.new()
		flame.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
		flame.visible = false
		flame.z_index = 9 if front else 3     # le jet de devant passe devant les personnages, celui du fond derrière
		add_child(flame)
		flames.append(flame)
		var lip := Sprite2D.new()             # le rebord avant de la grille, par-dessus le pied du jet : la flamme sort de l'intérieur
		lip.texture = texture
		lip.region_enabled = true
		lip.region_rect = Rect2(0, LIP_ROW, texture.get_width(), texture.get_height() - LIP_ROW)
		lip.scale = grid.scale
		lip.position.y = MOUTHS[i] + (LIP_ROW + lip.region_rect.size.y * 0.5 - texture.get_height() * 0.5) * PixelFx.PIXEL
		lip.z_index = 10 if front else 3
		add_child(lip)
		lips.append(lip)
	hole = holes[0]
	set_power(power)

## Change la puissance : image du jet et hauteur brûlante.
func set_power(value: int) -> void:
	power = clampi(value, 0, POWERS.size() - 1)
	flame_top = float(POWERS[power]["top"])
	for i in flames.size():
		flames[i].setup(load("res://img/fx/%s.png" % POWERS[power]["fx"]), FLAME_FRAMES, 12.0, true)
		flames[i].time = i * 0.21             # les deux jets ne dansent pas ensemble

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
	var glow := Color(1, 1, 1)
	for flame in flames:
		flame.visible = burning
	if burning:
		var grow := grow_at(phase)
		for i in flames.size():
			_place_flame(i, grow)
		glow = Color(2.0, 1.2, 0.8)
		_burn_player()
		enemy_tick -= delta
		if enemy_tick <= 0.0:
			enemy_tick = 0.5
			_burn_enemies()
	elif warning:
		var pulse := 0.5 + 0.5 * sin(time * 26.0)
		glow = Color(1.2 + pulse * 0.8, 0.9, 0.8)
		spark_timer -= delta
		if spark_timer <= 0.0:
			spark_timer = 0.08
			var mouth: float = MOUTHS[randi() % MOUTHS.size()]
			PixelFx.spawn(get_parent(), "spark", global_position + Vector2(randf_range(-14, 14), mouth + randf_range(-26, -4)), Color(1.0, 0.6, 0.25))
	for grid in holes:
		grid.modulate = glow
	for lip in lips:
		lip.modulate = glow
	if not burning:
		enemy_tick = 0.5

## Le haut de la flamme sortie en entier, par rapport au nœud.
func flame_top_y() -> float:
	return FLOOR_LINE - flame_top

## Part de la flamme sortie à ce moment du cycle : elle monte en 0,15 s, redescend dans les 0,2 dernières.
func grow_at(phase: float) -> float:
	return clampf((phase - IDLE_TIME) / 0.15, 0.2, 1.0) * clampf((IDLE_TIME + FIRE_TIME - phase) / 0.2, 0.2, 1.0)

## Le haut du jet `i` tel qu'il est dessiné pour cette part sortie.
func _jet_top_y(i: int, grow: float) -> float:
	var foot: float = MOUTHS[i] + FOOT_Y
	return foot - (foot - flame_top_y()) * grow

## Le haut de la flamme telle qu'elle est dessinée maintenant (le plus haut des deux jets), par rapport au nœud.
## Éteinte : sous la grille, rien ne brûle. La zone qui brûle monte et redescend avec elle.
func visible_top_y() -> float:
	var phase := fmod(time, IDLE_TIME + FIRE_TIME)
	if phase < IDLE_TIME:
		return INF
	var grow := grow_at(phase)
	var top := INF
	for i in MOUTHS.size():
		top = minf(top, _jet_top_y(i, grow))
	return top

## Étire le jet `i` de son pied (dans le trou) jusqu'au haut de la flamme : les deux jets s'arrêtent à la même ligne.
func _place_flame(i: int, grow: float) -> void:
	var foot: float = MOUTHS[i] + FOOT_Y
	var length := foot - _jet_top_y(i, grow)
	var image_height: float = flames[i].texture.get_height() if flames[i].texture != null else 1.0
	flames[i].scale.y = length / image_height
	flames[i].position.y = foot - length * 0.5     # le pied du jet reste dans le trou

## Le bas d'un personnage (ses pieds), d'après sa forme de collision.
static func feet_y(body: Node2D) -> float:
	for child in body.get_children():
		if child is CollisionShape2D and not child.disabled and child.shape != null:
			return child.global_position.y + child.shape.get_rect().end.y * absf(child.global_scale.y)
	return body.global_position.y + 15.0

## Vrai si ce personnage touche la partie déjà sortie des flammes : ses pieds sous le haut du jet dessiné, au-dessus de la grille.
func _in_flames(body: Node2D) -> bool:
	var offset := body.global_position - global_position
	return absf(offset.x) < HALF_WIDTH and feet_y(body) - global_position.y > visible_top_y() and offset.y < 30.0

func _burn_enemies() -> void:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.has_method("take_burn") and _in_flames(enemy):
			enemy.take_burn(0.25)

func _burn_player() -> void:
	for player in get_tree().get_nodes_in_group("player"):
		if _in_flames(player) and player.has_method("take_damage"):
			player.take_damage(1, global_position.x)
