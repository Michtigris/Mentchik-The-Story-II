extends RefCounted
## L'arène de chaque colosse. Ils viennent de prendre la ville : chacun a aménagé la salle à la va-vite,
## selon son élément (sa gemme principale). Le niveau lit ici les dalles, les pièges et le nombre de sbires,
## et pose le décor que `build_decor` fabrique.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const StripSprite = preload("res://scripts/fx/StripSprite.gd")
const FxData = preload("res://scripts/fx/FxData.gd")
const GemData = preload("res://scripts/core/GemData.gd")
const P = preload("res://scripts/powers/StainedGlassPower.gd").PowerId

## Les dalles : [écart au milieu de la salle, hauteur au-dessus du sol, largeur].
## Un saut simple monte d'environ 100 : la plus basse reste à 80-84, et chaque marche fait moins de 90.
const DEFAULT_PLATFORMS := [[-300.0, 80.0, 170.0], [300.0, 80.0, 170.0], [0.0, 176.0, 280.0]]
const PLATFORMS := {
	# Écrasement : une salle tout en hauteur, quatre étages. Le sol grouille, on se bat en l'air.
	P.YELLOW_TIME: [[-400.0, 80.0, 150.0], [400.0, 80.0, 150.0], [-210.0, 166.0, 150.0], [210.0, 166.0, 150.0],
		[0.0, 252.0, 220.0], [-400.0, 252.0, 140.0], [400.0, 252.0, 140.0], [-200.0, 338.0, 150.0], [200.0, 338.0, 150.0]],
	# Corruption : le feu. Le sol brûle par endroits, les dalles sont le refuge.
	P.BLACK_CORRUPTION: [[-340.0, 84.0, 160.0], [340.0, 84.0, 160.0], [0.0, 170.0, 220.0]],
	# Impulsion (l'ailé) : des perchoirs étroits, en escalier d'un mur à l'autre.
	P.BLUE_VISION: [[-420.0, 80.0, 110.0], [-250.0, 150.0, 110.0], [-80.0, 84.0, 110.0], [90.0, 168.0, 110.0],
		[260.0, 96.0, 110.0], [420.0, 180.0, 110.0], [-60.0, 250.0, 130.0]],
	# Réflexion : tout est en miroir, deux à deux.
	P.RED_MIGHT: [[-370.0, 80.0, 160.0], [370.0, 80.0, 160.0], [-150.0, 166.0, 140.0], [150.0, 166.0, 140.0]],
	# Tir (le bicéphale) : deux longues galeries pour passer au-dessus des salves.
	P.ORANGE_MOBILITY: [[-270.0, 84.0, 320.0], [270.0, 84.0, 320.0], [0.0, 172.0, 170.0]],
	# Accélération (le molosse) : un terrain de course. Presque rien où se réfugier.
	P.GREEN_NATURE: [[-440.0, 84.0, 130.0], [440.0, 84.0, 130.0]],
	# Dash (le faucheur) : des pierres éparses, juste de quoi poser un pied.
	P.VIOLET_SHADOW: [[-390.0, 80.0, 100.0], [-130.0, 80.0, 100.0], [130.0, 80.0, 100.0], [390.0, 80.0, 100.0],
		[-260.0, 164.0, 100.0], [0.0, 164.0, 100.0], [260.0, 164.0, 100.0]],
	# Régénération (le marbre) : un autel, trois marches au milieu.
	P.WHITE_LIGHT: [[-320.0, 84.0, 200.0], [320.0, 84.0, 200.0], [0.0, 168.0, 170.0], [0.0, 252.0, 110.0]],
}
## Bouches à feu dans le sol : [écart au milieu, décalage du cycle, puissance]. Loin des coins et du milieu, où sortent les sbires.
const VENTS := {
	P.BLACK_CORRUPTION: [[-190.0, 0.0, 1], [200.0, 2.5, 1], [-300.0, 1.2, 0]],
}
## Sbires en plus à chaque invocation.
const EXTRA_MINIONS := {
	P.YELLOW_TIME: 2,
}

static func platforms(gem: int) -> Array:
	return PLATFORMS.get(gem, DEFAULT_PLATFORMS)

static func vents(gem: int) -> Array:
	return VENTS.get(gem, [])

static func extra_minions(gem: int) -> int:
	return int(EXTRA_MINIONS.get(gem, 0))

static func _tex(name: String) -> Texture2D:
	return load("res://img/arene/%s.png" % name)

## Le décor de la salle, de `left` à `right`. `floor_top` : la ligne du sol. Tout est derrière les personnages.
static func build_decor(gem: int, left: float, right: float, floor_top: float, px: float) -> Node2D:
	var root := Node2D.new()
	root.z_index = -5                              # devant le mur du fond (-6), derrière le portail et les dalles
	var color: Color = GemData.gem_color(gem) if gem >= 0 else Color(0.8, 0.6, 0.4)
	var mid := (left + right) * 0.5
	var wall := floor_top - 30.0                   # le pied du mur du fond
	var ground := floor_top - 18.0                 # posé au fond du tablier
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + gem

	# La lumière de la gemme sur les murs.
	var wash := ColorRect.new()
	wash.color = Color(color.r, color.g, color.b, 0.09)
	wash.position = Vector2(left - 140.0, -240.0)
	wash.size = Vector2(right - left + 400.0, wall + 240.0)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(wash)

	# Partout : ses bannières accrochées de travers, des gravats, des coups de griffes.
	var banner_xs: Array = [left + 262.0, left + 562.0, left + 862.0]      # sur les piliers
	for i in banner_xs.size():
		var banner := _put(root, "banniere", Vector2(banner_xs[i], wall - 300.0 + rng.randf_range(-24.0, 24.0)), px, true)
		banner.modulate = color.lerp(Color.WHITE, 0.15)
		banner.rotation = rng.randf_range(-0.09, 0.09)
		if gem == P.VIOLET_SHADOW:                 # le faucheur les a tranchées
			banner.region_enabled = true
			banner.region_rect = Rect2(0, 0, 16, 16 + i * 7)
	for i in 3:
		_put(root, "gravats", Vector2(rng.randf_range(left + 60.0, right - 60.0), ground), px).flip_h = rng.randf() < 0.5
	for i in 2:
		_put(root, "griffes", Vector2(rng.randf_range(left + 80.0, right - 80.0), wall - rng.randf_range(40.0, 150.0)), px)

	match gem:
		P.BLACK_CORRUPTION:
			wash.color = Color(1.0, 0.35, 0.1, 0.16)
			for i in 6:                             # des pans de mur noircis, encore en feu
				var at := Vector2(left + 110.0 + i * 185.0 + rng.randf_range(-30.0, 30.0), wall - rng.randf_range(0.0, 150.0))
				var burn := _put(root, "brulure", at, px * rng.randf_range(1.2, 1.9))
				burn.flip_h = i % 2 == 0
				if i % 2 == 0:
					_flame(root, at + Vector2(rng.randf_range(-20.0, 20.0), -30.0), px, 0.8)
			for i in 4:                             # des poutres tombées, qui brûlent
				var at := Vector2(left + 170.0 + i * 260.0 + rng.randf_range(-40.0, 40.0), ground)
				var beam := _put(root, "poutre", at, px)
				beam.rotation = rng.randf_range(-0.16, 0.16)
				_flame(root, at + Vector2(rng.randf_range(-36.0, 36.0), -8.0), px, 1.0)
				_flame(root, at + Vector2(rng.randf_range(-50.0, 50.0), -4.0), px, 0.65)
		P.YELLOW_TIME:
			for i in 6:                             # il a tout fendu en sautant
				var crack := _put(root, "fissure", Vector2(left + 90.0 + i * 190.0 + rng.randf_range(-30.0, 30.0), wall - rng.randf_range(0.0, 220.0)), px * rng.randf_range(1.0, 1.7))
				crack.flip_h = rng.randf() < 0.5
			for i in 7:
				_put(root, "gravats", Vector2(left + 70.0 + i * 160.0 + rng.randf_range(-40.0, 40.0), ground), px * rng.randf_range(1.0, 1.5)).flip_h = i % 2 == 0
		P.BLUE_VISION:
			for i in 5:                             # ses nids, et les chaînes où il se suspend
				_put(root, "nid", Vector2(left + 130.0 + i * 220.0 + rng.randf_range(-30.0, 30.0), ground), px)
			for x in [mid - 330.0, mid - 20.0, mid + 300.0]:
				var chain := _chain(root, x, 240.0 + rng.randf_range(0.0, 110.0), px)
				_put(root, "nid", Vector2(x, (chain.size.y + 12.0) * px), px)      # un nid suspendu au bout
			for i in 4:
				_put(root, "griffes", Vector2(rng.randf_range(left + 80.0, right - 80.0), wall - rng.randf_range(160.0, 320.0)), px)
		P.RED_MIGHT:
			for dx in [130.0, 400.0]:               # des miroirs volés en ville, appuyés contre le mur, deux à deux
				for side in [-1.0, 1.0]:
					var mirror := _put(root, "miroir", Vector2(mid + side * dx, wall + 4.0), px)
					mirror.flip_h = side > 0.0
					mirror.rotation = side * 0.04
			_put(root, "miroir", Vector2(mid, wall - 150.0), px * 1.3)
		P.ORANGE_MOBILITY:
			for i in 5:                             # il s'entraîne : des cibles peintes à même le mur, criblées
				var at := Vector2(left + 150.0 + i * 215.0 + rng.randf_range(-30.0, 30.0), wall - rng.randf_range(60.0, 250.0))
				_put(root, "cible", at, px * rng.randf_range(1.0, 1.5))
				_put(root, "brulure", at + Vector2(rng.randf_range(-50.0, 50.0), rng.randf_range(0.0, 50.0)), px * 0.5)
		P.GREEN_NATURE:
			for i in 9:                             # sa tanière : des os partout, les chaînes qu'il a arrachées
				var bone := _put(root, "os", Vector2(left + 60.0 + i * 125.0 + rng.randf_range(-40.0, 40.0), ground + rng.randf_range(-6.0, 4.0)), px)
				bone.rotation = rng.randf_range(-0.5, 0.5)
				bone.flip_h = i % 2 == 0
			for x in [left + 120.0, mid - 170.0, mid + 210.0, right - 110.0]:
				_chain(root, x, rng.randf_range(150.0, 330.0), px)
			for i in 5:
				_put(root, "griffes", Vector2(rng.randf_range(left + 80.0, right - 80.0), wall - rng.randf_range(10.0, 110.0)), px * 1.3)
		P.VIOLET_SHADOW:
			for i in 7:                             # la faux a entaillé tous les murs
				var gash := _put(root, "entaille", Vector2(left + 90.0 + i * 160.0 + rng.randf_range(-30.0, 30.0), wall - rng.randf_range(30.0, 290.0)), px * rng.randf_range(1.0, 1.6))
				gash.flip_h = i % 2 == 0
		P.WHITE_LIGHT:
			wash.color = Color(0.5, 1.0, 0.6, 0.08)
			for i in 9:                             # le lierre a repoussé sur tout ce qu'il touche
				var ivy := _put(root, "lierre", Vector2(left + 60.0 + i * 128.0 + rng.randf_range(-30.0, 30.0), rng.randf_range(100.0, 330.0)), px * rng.randf_range(1.0, 1.5))
				ivy.flip_h = i % 2 == 0
			for i in 4:
				_put(root, "lierre", Vector2(left + 180.0 + i * 270.0, wall + 6.0), px * 0.8).flip_v = true      # et monte du sol
		_:
			# Le Temps : une horloge d'église décrochée, dont le balancier bat encore ; d'autres arrêtées.
			var clock := _put(root, "horloge", Vector2(mid, wall - 215.0), px * 1.6)
			var rod := Sprite2D.new()
			rod.texture = _tex("pendule")
			rod.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			rod.centered = false
			rod.offset = Vector2(-5.0, 0.0)             # il pivote autour de son sommet
			rod.scale = Vector2(px * 1.6, px * 1.6)
			rod.position = clock.position + Vector2(0.0, -6.0)
			rod.rotation = -0.4
			root.add_child(rod)
			root.move_child(rod, clock.get_index())
			rod.tree_entered.connect(func() -> void:
				var swing := rod.create_tween().set_loops()
				swing.tween_property(rod, "rotation", 0.4, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				swing.tween_property(rod, "rotation", -0.4, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT), CONNECT_ONE_SHOT)
			for side in [-1.0, 1.0]:
				var small := _put(root, "horloge", Vector2(mid + side * 370.0, ground + 6.0), px)
				small.rotation = side * 0.3
				_put(root, "fissure", Vector2(mid + side * 210.0, wall - 60.0), px * 1.3).flip_h = side > 0.0
	return root

## Pose un sprite : `at` est le milieu de son bord bas (ou de son bord haut si `hang`).
static func _put(root: Node2D, name: String, at: Vector2, scale: float, hang: bool = false) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = _tex(name)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	sprite.offset = Vector2(-sprite.texture.get_width() * 0.5, 0.0 if hang else -float(sprite.texture.get_height()))
	sprite.scale = Vector2(scale, scale)
	sprite.position = at
	root.add_child(sprite)
	return sprite

## Une chaîne qui pend du plafond, longue de `length`.
static func _chain(root: Node2D, x: float, length: float, px: float) -> TextureRect:
	var chain := TextureRect.new()
	chain.texture = _tex("chaine")
	chain.stretch_mode = TextureRect.STRETCH_TILE
	chain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	chain.size = Vector2(5.0, roundf(length / px / 8.0) * 8.0)
	chain.scale = Vector2(px, px)
	chain.position = Vector2(x - 2.5 * px, 0.0)
	chain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(chain)
	return chain

## Une flamme de décor, en boucle (elle ne brûle pas). `at` : son pied.
static func _flame(root: Node2D, at: Vector2, px: float, size: float) -> void:
	var info: Dictionary = FxData.FX["flame"]
	var flame := StripSprite.new()
	flame.setup(load("res://img/fx/flame.png"), int(info["frames"]), float(info["fps"]) * 0.8, true)
	flame.time = at.x * 0.013                      # toutes ne dansent pas ensemble
	flame.scale = Vector2(px * size * 0.8, px * size * 0.8)
	flame.position = at + Vector2(0.0, -float(info["h"]) * 0.5 * px * size * 0.8 + 6.0)
	flame.modulate = Color(1.0, 0.72, 0.4, 0.92)
	root.add_child(flame)
