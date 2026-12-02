extends RefCounted
## Dessine un muret de pierre en volume, vu de trois quarts comme les caisses : la face avant à gauche,
## le fond décalé vers la droite, le flanc droit dans l'ombre. Il barre toute la profondeur du tablier.
## Tout est en pixels du décor (ceux du pont) ; le niveau agrandit ensuite l'image.

## Du plus sombre au plus clair : le calcaire du premier pont, puis l'ardoise du second.
const PALETTES := [
	[Color8(7, 7, 6), Color8(43, 41, 36), Color8(103, 95, 77), Color8(144, 133, 109), Color8(171, 158, 132), Color8(205, 193, 166), Color8(244, 234, 207)],
	[Color8(8, 10, 14), Color8(26, 38, 48), Color8(50, 70, 86), Color8(74, 100, 118), Color8(98, 128, 146), Color8(134, 166, 180), Color8(186, 214, 222)],
]

static var cache := {}

## Décalage vers la droite de la ligne `row` du dessus (0 = le fond) : un pixel toutes les deux lignes.
static func skew_at(row: int, depth: int) -> int:
	return (depth - 1 - row) >> 1

## Renvoie [dessus + flanc, face avant] : deux images de même taille, à superposer.
## `w`, `h` : largeur et hauteur du muret ; `back`, `front` : profondeur derrière et devant la ligne où l'on marche.
static func build(w: int, h: int, back: int, front: int, style: int) -> Array:
	var key := [w, h, back, front, style]
	if cache.has(key):
		return cache[key]
	var pal: Array = PALETTES[clampi(style, 0, PALETTES.size() - 1)]
	var depth := back + front
	var skew := depth >> 1
	var top := Image.create(w + skew, depth + h, false, Image.FORMAT_RGBA8)
	var face := Image.create(w + skew, depth + h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)

	# Le dessus : de grandes dalles de couverture, joints dans la profondeur.
	var slabs := maxi(1, roundi(w / 12.0))
	for row in depth:
		var offset := skew_at(row, depth)
		for i in w:
			var slab := i * slabs / w
			var tone := 5
			if row == 0 or i == 0 or i == w - 1:
				tone = 0
			elif row == depth - 1:
				tone = 6                                  # l'arête avant, en pleine lumière
			elif row == 1:
				tone = 4                                  # le fond, un peu dans l'ombre
			elif i > 0 and (i - 1) * slabs / w != slab:
				tone = 3                                  # joint entre deux dalles
			elif row == (depth >> 1) + (2 if slab % 2 == 0 else -3):
				tone = 3                                  # joint en travers, décalé d'une dalle à l'autre
			elif rng.randf() < 0.04:
				tone = 4
			top.set_pixel(offset + i, row, pal[tone])

	# Le flanc droit, dans l'ombre : il remonte vers le fond.
	for j in skew:
		var x := w + j
		var first := maxi(0, depth - 2 * (j + 1))
		var last := first + h + 1
		for y in range(first, last + 1):
			var tone := 2
			if y >= last - 1 or j == skew - 1:
				tone = 0
			elif y == first:
				tone = 3
			elif y - first == (h >> 1) + 1:
				tone = 1                                  # une assise, à mi-hauteur
			top.set_pixel(x, mini(y, depth + h - 1), pal[tone])

	# La face avant : assises de pierre de taille, un bandeau en haut, un socle en bas.
	for ly in h:
		var course := ly / 5
		for i in w:
			var tone := 4
			var brick := (i + (course % 2) * 5) / 10
			if ly == 0 or ly == h - 1 or i == 0 or i == w - 1:
				tone = 0
			elif ly == 1:
				tone = 5                                  # bandeau sous le dessus
			elif ly == 2:
				tone = 2                                  # son ombre
			elif ly >= h - 4:
				tone = 2 if ly == h - 4 else 3            # le socle
			elif ly % 5 == 2 or (i + (course % 2) * 5) % 10 == 0:
				tone = 2                                  # joints
			elif i == 1:
				tone = 5                                  # arête gauche éclairée
			elif hash(Vector2i(brick, course) + Vector2i(w, h)) % 3 == 0:
				tone = 3                                  # une pierre plus sombre de temps en temps
			face.set_pixel(i, depth + ly, pal[tone])

	var result := [ImageTexture.create_from_image(top), ImageTexture.create_from_image(face)]
	cache[key] = result
	return result
