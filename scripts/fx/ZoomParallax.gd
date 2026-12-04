extends ParallaxBackground
## Décor en parallaxe des tutoriels. Sur téléphone, la caméra s'approche (zoom) : sans précaution,
## le décor grossit autour du coin de l'écran et glisse vers le bas (maisons cachées sous le sol).
## Ici il garde sa taille et reste posé sur le sol, comme sur PC.

var floor_top := 566.0          # haut du sol, en coordonnées du niveau
var bottom := 720.0             # limite basse de la caméra

func _ready() -> void:
	scroll_ignore_camera_zoom = true

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	var zoom := cam.zoom.y if cam != null else 1.0
	# Caméra bloquée en bas : le sol remonte à l'écran de (bas - sol) × (zoom - 1) ; le décor suit.
	offset.y = (floor_top - bottom) * (zoom - 1.0)
