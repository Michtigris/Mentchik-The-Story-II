extends Sprite2D
## Sprite animé à partir d'une bande horizontale d'images (img/fx, img/colosse).
## Joue une fois puis se supprime, ou tourne en boucle.

var fps := 12.0
var loop := false
var free_on_end := true
var frame_count := 1
var time := 0.0

func setup(strip: Texture2D, frames: int, speed: float, looping: bool) -> void:
	texture = strip
	frame_count = maxi(1, frames)
	hframes = frame_count
	frame = 0
	fps = speed
	loop = looping

func _process(delta: float) -> void:
	time += delta
	var index := int(time * fps)
	if index >= frame_count:
		if loop:
			index %= frame_count
		elif free_on_end:
			queue_free()
			return
		else:
			index = frame_count - 1
	frame = index
