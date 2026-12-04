extends Node2D
## La mort du golem : il se désassemble. Ses blocs (img/enemies/golem_debris.png, une pièce par image, à sa place
## dans le dessin) se disjoignent d'abord en tremblant, puis s'écroulent au sol, rebondissent un peu, roulent,
## et restent là un moment avant de s'effacer.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const PARTS := ["back", "body", "head", "front_leg", "arm"]     # comme GOLEM_PARTS dans tools/make_semiboss_sprites.py
const FRAME := Vector2i(44, 40)
const GRAVITY := 1100.0
const SPLIT_TIME := 0.35          # les blocs se disjoignent, encore debout
const LINGER := 3.5               # puis les débris restent au sol
const FADE := 0.8

var facing := 1.0
var origin := Vector2.ZERO        # le centre de l'image du golem, dans ce nœud
var scale_px := 1.9
var floor_y := 0.0                # le sol, dans ce nœud
var age := 0.0
var pieces: Array = []            # {sprite, home, vel, spin, half, landed}

func setup(dir: float, sprite_offset: Vector2, sprite_scale: float, ground_y: float) -> void:
	facing = 1.0 if dir >= 0.0 else -1.0
	origin = sprite_offset
	scale_px = sprite_scale
	floor_y = ground_y - position.y        # ground_y : le sol dans le repère du parent ; position déjà placée

func _ready() -> void:
	z_index = 2
	var texture: Texture2D = load("res://img/enemies/golem_debris.png")
	var image := texture.get_image()
	for i in PARTS.size():
		var cell := Rect2i(Vector2i(i * FRAME.x, 0), FRAME)
		var used := image.get_region(cell).get_used_rect()
		if used.size.x <= 0:
			continue
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(Vector2(cell.position + used.position), Vector2(used.size))
		var sprite := Sprite2D.new()
		sprite.texture = atlas
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.flip_h = facing < 0.0
		sprite.scale = Vector2(scale_px, scale_px)
		var center := Vector2(used.position) + Vector2(used.size) * 0.5 - Vector2(FRAME) * 0.5
		var home := origin + Vector2(center.x * facing, center.y) * scale_px
		sprite.position = home
		add_child(sprite)
		# Chaque bloc part de son côté : la tête vers le haut, les jambes restent basses, les bras s'écartent.
		var away := Vector2(center.x * facing, center.y).normalized()
		var vel := Vector2(away.x * randf_range(70.0, 150.0) + randf_range(-30.0, 30.0), randf_range(-260.0, -140.0))
		if PARTS[i] == "head":
			vel.y -= 120.0
		elif PARTS[i] in ["back", "front_leg"]:
			vel.y *= 0.4
		pieces.append({
			"sprite": sprite, "home": home, "vel": vel,
			"spin": randf_range(4.0, 9.0) * (1.0 if vel.x >= 0.0 else -1.0),
			"half": float(mini(used.size.x, used.size.y)) * scale_px * 0.5, "landed": 0,
		})

func _process(delta: float) -> void:
	age += delta
	if age < SPLIT_TIME:
		# Les blocs se disjoignent : ils tremblent et s'écartent un peu les uns des autres.
		var k := age / SPLIT_TIME
		for piece in pieces:
			var sprite: Sprite2D = piece["sprite"]
			var drift: Vector2 = (piece["home"] - origin) * 0.25 * k
			sprite.position = piece["home"] + drift + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5)) * k * scale_px
		return
	for piece in pieces:
		var sprite: Sprite2D = piece["sprite"]
		var vel: Vector2 = piece["vel"]
		if int(piece["landed"]) < 3:
			vel.y += GRAVITY * delta
			sprite.position += vel * delta
			sprite.rotation += float(piece["spin"]) * delta
			var bottom: float = floor_y - float(piece["half"])
			if sprite.position.y >= bottom and vel.y > 0.0:
				sprite.position.y = bottom
				piece["landed"] = int(piece["landed"]) + 1
				if int(piece["landed"]) == 1:
					PixelFx.spawn(get_parent(), "puff", global_position + Vector2(sprite.position.x, floor_y - 4.0))
				vel = Vector2(vel.x * 0.5, -vel.y * 0.3)       # un petit rebond, puis il roule et s'arrête
				piece["spin"] = float(piece["spin"]) * 0.4
				if absf(vel.y) < 40.0:
					piece["landed"] = 3
			piece["vel"] = vel
		else:
			# Posé : il finit de glisser et bascule à plat (quart de tour le plus proche).
			vel.x = move_toward(vel.x, 0.0, 400.0 * delta)
			sprite.position.x += vel.x * delta
			sprite.rotation = lerp_angle(sprite.rotation, round(sprite.rotation / (PI * 0.5)) * PI * 0.5, minf(1.0, 8.0 * delta))
			piece["vel"] = vel
	var fade_from := SPLIT_TIME + LINGER
	if age > fade_from:
		modulate.a = clampf(1.0 - (age - fade_from) / FADE, 0.0, 1.0)
		if age > fade_from + FADE:
			queue_free()
