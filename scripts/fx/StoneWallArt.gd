extends RefCounted
## Dessine un muret de pierre en volume, vu de trois quarts comme les caisses : la face avant à gauche,
## le fond décalé vers la droite, le flanc droit dans l'ombre. Il barre toute la profondeur du tablier.
## Tout est en pixels du décor (ceux du pont) ; le niveau agrandit ensuite l'image.

## Du plus sombre au plus clair : le calcaire du premier pont, puis l'ardoise du second.
const PALETTES := [
	[Color8(7, 7, 6), Color8(43, 41, 36), Color8(103, 95, 77), Color8(144, 133, 109), Color8(171, 158, 132), Color8(205, 193, 166), Color8(244, 234, 207)],
	[Color8(8, 10, 14), Color8(26, 38, 48), Color8(50, 70, 86), Color8(74, 100, 118), Color8(98, 128, 146), Color8(134, 166, 180), Color8(186, 214, 222)],
]

const COURSE := 8                # hauteur d'une assise
const BRICK := 16                # longueur d'une pierre

static var cache := {}

const SLOPE := 4                 # le fond part vers la droite d'un pixel toutes les 4 lignes : un biais léger, le même partout

## Décalage vers la droite de la ligne `row` du dessus (0 = le fond).
static func skew_at(row: int, depth: int) -> int:
	return (depth - 1 - row) / SLOPE

## Renvoie [dessus + flanc, face avant] : deux images de même taille, à superposer.
## `w`, `h` : largeur et hauteur du muret ; `back`, `front` : profondeur derrière et devant la ligne où l'on marche.
static func build(w: int, h: int, back: int, front: int, style: int) -> Array:
	var key := [w, h, back, front, style]
	if cache.has(key):
		return cache[key]
	var pal: Array = PALETTES[clampi(style, 0, PALETTES.size() - 1)]
	var depth := back + front
	var skew := depth / SLOPE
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

	# Le flanc droit, à peine dans l'ombre : les mêmes assises que la face avant, qui fuient vers le fond.
	for j in skew:
		var x := w + j
		var first := maxi(0, depth - SLOPE * (j + 1))
		var last := first + h + SLOPE - 1
		for y in range(first, last + 1):
			var local := y - first - SLOPE                    # la même hauteur que `ly` sur la face avant
			var course := maxi(local, 0) / COURSE
			var tone := 3
			if y >= last - SLOPE + 1 or j == skew - 1:
				tone = 0
			elif y < first + 2:
				tone = 4                                  # l'arête du haut
			elif local >= h - 5:
				tone = 2                                  # le socle
			elif local > 0 and local % (COURSE * 2) < SLOPE:
				tone = 2                                  # joint d'assise, qui fuit vers le fond
			top.set_pixel(x, mini(y, depth + h - 1), pal[tone])

	# La face avant : grosses pierres de taille comme le mur du pont, un bandeau en haut, un socle en bas.
	for ly in h:
		var course := ly / COURSE
		var shift := (course % 2) * (BRICK >> 1)
		for i in w:
			var tone := 4
			var brick := (i + shift) / BRICK
			if ly == 0 or ly == h - 1 or i == 0 or i == w - 1:
				tone = 0
			elif ly == 1:
				tone = 5                                  # bandeau sous le dessus
			elif ly >= h - 4:
				tone = 2 if ly == h - 4 else 3            # le socle
			elif ly % COURSE == 0 or (i + shift) % BRICK == 0:
				tone = 2                                  # joints
			elif ly % COURSE == 1 or i == 1:
				tone = 5                                  # le haut de chaque pierre et l'arête gauche, éclairés
			elif hash(Vector2i(brick, course) + Vector2i(w, h)) % 3 == 0:
				tone = 3                                  # une pierre plus sombre de temps en temps
			elif hash(Vector3i(i, ly, w)) % 23 == 0:
				tone = 3                                  # grain
			face.set_pixel(i, depth + ly, pal[tone])

	var result := [ImageTexture.create_from_image(top), ImageTexture.create_from_image(face)]
	cache[key] = result
	return result

## Le dessus et le flanc d'une dalle flottante, à glisser derrière sa face avant : sans eux elle a l'air
## d'une planche. `w` : largeur de la dalle, `thickness` : hauteur de sa face avant, `depth` : profondeur visible.
## L'image fait `depth` lignes de plus que la face avant, au-dessus d'elle.
static func slab_top(w: int, thickness: int, depth: int, style: int) -> ImageTexture:
	var key := ["slab", w, thickness, depth, style]
	if cache.has(key):
		return cache[key]
	var pal: Array = PALETTES[clampi(style, 0, PALETTES.size() - 1)]
	var skew := (depth + 1) / 2
	var image := Image.create(w + skew, depth + thickness, false, Image.FORMAT_RGBA8)
	for row in depth:
		var offset := (depth - row) / 2
		for i in w:
			var tone := 6
			if row == 0 or i == 0 or i == w - 1:
				tone = 0
			elif row == 1:
				tone = 5
			elif (i + row * 3) % 19 == 0:
				tone = 4                                  # joints, un peu en biais
			image.set_pixel(offset + i, row, pal[tone])
	for j in skew:
		var first := maxi(0, depth - 2 * (j + 1))
		var last := mini(first + thickness + 1, depth + thickness - 1)
		for y in range(first, last + 1):
			image.set_pixel(w + j, y, pal[0 if (y >= last - 1 or j == skew - 1 or y == first) else 3])
	var texture := ImageTexture.create_from_image(image)
	cache[key] = texture
	return texture
