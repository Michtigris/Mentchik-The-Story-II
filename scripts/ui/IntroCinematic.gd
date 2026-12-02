extends CanvasLayer
## Cinématique d'introduction, sans texte.
##
## 1. Chartres, belle et paisible : la lumière passe par le vitrail de la cathédrale.
## 2. Un démon est invoqué sur le toit.
## 3. Les rayons du vitrail le frappent.
## 4. Furieux, il brise le vitrail : les éclats (les 9 gemmes) s'envolent.
## 5. L'onde de choc assombrit le ciel et abîme la ville.
## 6. Des gargouilles descendent du ciel, prennent les éclats et s'enfuient.
## 7. Mentchik a tout vu : plans de plus en plus serrés, il est déterminé.
## 8. Fondu au noir, le jeu commence.
##
## N'importe quelle touche met en pause et demande « Passer l'intro ? » :
## Entrée ou « Oui » passe, Échap reprend.

signal finished

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const StripSprite = preload("res://scripts/fx/StripSprite.gd")
const Anims = preload("res://scripts/enemies/ColossusAnims.gd")
const GemData = preload("res://scripts/core/GemData.gd")
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")
const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")

const SCREEN := Vector2(1280, 720)
const ART := 4.0                          # les décors (img/intro, 320 px de large) sont affichés x4
const CITY_ROSE := Vector2(516, 268)      # le vitrail, dans la vue d'ensemble
const CLOSE_ROSE := Vector2(640, 732)     # le vitrail, dans le gros plan de la cathédrale
const CLOSE_ROOF := Vector2(712, 410)     # le faîte du toit, dans le gros plan
const BRIDGE_Y := 548.0                   # le tablier du pont, dans la vue d'ensemble
const BAR_HEIGHT := 64.0                  # bandes noires de cinéma

var stage: Node2D                         # tout le décor ; mis en pause pendant la question
var world: Node2D                         # le plan en cours (vidé à chaque changement de plan)
var bg: Sprite2D
var rose_at := Vector2.ZERO               # le vitrail dans le plan en cours
var cam_pos := SCREEN * 0.5               # point du décor au centre de l'écran
var cam_zoom := 1.0
var demon: Sprite2D
var demon_anim := ""
var demon_t := 0.0
var hero: AnimatedSprite2D
var rosace: Sprite2D
var beams: Array = []
var gems: Array = []                      # éclats de vitrail qui restent à l'écran
var flash: ColorRect
var fade: ColorRect
var prompt: Control
var sfx: AudioStreamPlayer

var clock := 0.0
var cues: Array = []                      # [instant, action]
var cue_index := 0
var tweens: Array = []
var shake_strength := 0.0
var shake_time := 0.0
var shake_duration := 0.01
var asking := false
var ended := false

func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = SCREEN
	black.mouse_filter = Control.MOUSE_FILTER_STOP    # les clics n'atteignent pas le menu derrière
	add_child(black)
	stage = Node2D.new()
	add_child(stage)
	world = Node2D.new()
	stage.add_child(world)
	flash = ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	flash.size = SCREEN
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	for y in [BAR_HEIGHT - 600.0, SCREEN.y - BAR_HEIGHT]:     # débordent largement hors de l'écran
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.position = Vector2(-600, y)
		bar.size = Vector2(SCREEN.x + 1200.0, 600.0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.size = SCREEN
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	sfx = AudioStreamPlayer.new()
	add_child(sfx)
	_build_prompt()
	cues = [
		[0.0, _shot_city],
		[5.5, _shot_roof],
		[7.0, _demon_arrives],
		[8.5, _insert_demon_laugh],
		[10.5, _rays_strike],
		[15.0, _demon_rage],
		[17.6, _smash_window],
		[18.45, _insert_hero_shock],
		[19.2, _shot_shockwave],
		[23.4, _shot_gargoyles],
		[30.4, _shot_hero_far],
		[32.8, _shot_hero_near],
		[35.0, _shot_hero_eyes],
		[37.0, _shot_hero_wink],
		[39.5, _end],
	]

# ------------------------------------------------------------------ outils

func _tw() -> Tween:
	var tween := stage.create_tween()
	tweens.append(tween)
	return tween

func _play_sound(stream: AudioStream, pitch: float = 1.0, volume_db: float = -6.0) -> void:
	sfx.stream = stream
	sfx.pitch_scale = pitch
	sfx.volume_db = volume_db
	sfx.play()

func _shake(strength: float, duration: float) -> void:
	shake_strength = strength
	shake_duration = maxf(0.01, duration)
	shake_time = duration

func _flash(alpha: float, duration: float) -> void:
	flash.color.a = alpha
	_tw().tween_property(flash, "color:a", 0.0, duration)

## Nouveau plan : on vide le décor.
func _cut() -> void:
	for child in world.get_children():
		child.queue_free()
	beams.clear()
	gems.clear()
	demon = null
	hero = null
	rosace = null
	bg = null

func _apply_camera() -> void:
	world.scale = Vector2(cam_zoom, cam_zoom)
	world.position = SCREEN * 0.5 - cam_pos * cam_zoom

func _camera(at: Vector2, zoom: float = 1.0) -> void:
	cam_pos = at
	cam_zoom = zoom
	_apply_camera()

## Mouvement de caméra en douceur.
func _camera_to(at: Vector2, zoom: float, duration: float) -> void:
	var tween := _tw().set_parallel(true)
	tween.tween_property(self, "cam_pos", at, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "cam_zoom", zoom, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## Décor peint (img/intro/<nom>.png).
func _background(image_name: String, scale_factor: float = ART, at: Vector2 = Vector2.ZERO) -> Sprite2D:
	bg = Sprite2D.new()
	bg.texture = load("res://img/intro/%s.png" % image_name)
	bg.centered = false
	bg.scale = Vector2(scale_factor, scale_factor)
	bg.position = at
	world.add_child(bg)
	return bg

func _sprite(path: String, at: Vector2, scale_factor: float, frames: int = 1) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = load(path)
	sprite.hframes = frames
	sprite.scale = Vector2(scale_factor, scale_factor)
	sprite.position = at
	world.add_child(sprite)
	return sprite

func _strip(path: String, frames: int, fps: float, at: Vector2, scale_factor: float) -> Sprite2D:
	var sprite := StripSprite.new()
	sprite.setup(load(path), frames, fps, true)
	sprite.scale = Vector2(scale_factor, scale_factor)
	sprite.position = at
	world.add_child(sprite)
	return sprite

## Rayon de lumière qui part du vitrail dans une direction (en degrés), teinté.
func _add_beam(angle_deg: float, color: Color, length: float, width: float = 3.0) -> Sprite2D:
	var beam := Sprite2D.new()
	beam.texture = load("res://img/intro/beam.png")
	beam.centered = false
	beam.offset = Vector2(0, -5.5)
	beam.position = rose_at
	beam.rotation = deg_to_rad(angle_deg)
	beam.scale = Vector2(length / 140.0, width)
	beam.modulate = color
	world.add_child(beam)
	beams.append(beam)
	return beam

func _demon_play(anim_name: String) -> void:
	if demon == null:
		return
	demon_anim = anim_name
	demon_t = 0.0
	demon.texture = load("res://img/boss/corruption/%s.png" % anim_name)
	demon.hframes = int(Anims.ANIMS[anim_name]["frames"])
	demon.frame = 0

func _add_demon(feet: Vector2, scale_factor: float) -> void:
	demon = Sprite2D.new()
	demon.centered = false
	demon.offset = -Anims.ORIGIN
	demon.scale = Vector2(-scale_factor, scale_factor)   # tourné vers la gauche, vers la ville
	demon.position = feet
	world.add_child(demon)
	_demon_play("idle")

func _add_hero(feet: Vector2, scale_factor: float, anim_name: String) -> void:
	var frames := SpriteFrames.new()
	var sets := {
		"idle": ["res://animation/mench_wait/courir_hero_right_%d.png", 2, 3.0],
		"walk": ["res://animation/mench_wald_right/courir_hero_right_%d.png", 6, 9.0],
		"shot": ["res://animation/mench_shot_right/tir_hero_right_%d.png", 8, 10.0],
	}
	for key in sets:
		frames.add_animation(key)
		frames.set_animation_speed(key, float(sets[key][2]))
		frames.set_animation_loop(key, key != "shot")
		for i in range(1, int(sets[key][1]) + 1):
			frames.add_frame(key, load(String(sets[key][0]) % i))
	hero = AnimatedSprite2D.new()
	hero.sprite_frames = frames
	hero.centered = false
	hero.scale = Vector2(scale_factor, scale_factor)
	hero.position = feet
	world.add_child(hero)
	_hero_play(anim_name)

func _hero_play(anim_name: String) -> void:
	# Les images de tir sont dans un cadre plus grand : on recale les pieds.
	hero.offset = Vector2(-13, -64) if anim_name == "shot" else Vector2(-15, -32)
	hero.play(anim_name)

## Gargouille volante (bande de 4 images), tournée vers la droite si `facing` > 0.
func _add_gargoyle(at: Vector2, scale_factor: float, facing: float, tint: Color) -> Sprite2D:
	var g := _strip("res://img/enemies/flyer.png", 4, 9.0, at, scale_factor)
	g.scale.x = scale_factor * facing
	g.modulate = tint
	return g

# ------------------------------------------------------------------ les plans

## 1. Chartres, paisible. La lumière colorée sort du vitrail ; Mentchik traverse le pont.
func _shot_city() -> void:
	_cut()
	_background("city_day")
	_camera(SCREEN * 0.5)
	_camera_to(Vector2(600, 330), 1.12, 5.6)
	rose_at = CITY_ROSE
	for data in [[58.0, Color(1.0, 0.45, 0.4, 0.5)], [90.0, Color(1.0, 0.9, 0.45, 0.55)], [122.0, Color(0.4, 0.9, 1.0, 0.5)]]:
		var beam := _add_beam(data[0], data[1], 260.0, 2.4)
		var pulse := _tw().set_loops(4)
		pulse.tween_property(beam, "modulate:a", 0.2, 0.7)
		pulse.tween_property(beam, "modulate:a", float(data[1].a), 0.7)
	_add_hero(Vector2(380, BRIDGE_Y), 1.5, "walk")
	_tw().tween_property(hero, "position:x", hero.position.x + 110.0, 5.6)
	fade.color.a = 1.0
	_tw().tween_property(fade, "color:a", 0.0, 1.2)

## 2. Gros plan sur la cathédrale : un portail s'ouvre au-dessus du toit.
func _shot_roof() -> void:
	_cut()
	_background("cathedral_day")
	_camera(Vector2(640, 380))
	rose_at = CLOSE_ROSE
	rosace = _sprite("res://img/intro/rosace.png", rose_at, ART)
	var portal := _strip("res://img/intro/portal.png", 6, 10.0, CLOSE_ROOF + Vector2(0, -190), 0.1)
	portal.name = "Portal"
	_tw().tween_property(portal, "scale", Vector2(6.0, 6.0), 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw().tween_property(bg, "modulate", Color(0.86, 0.8, 0.9), 2.5)
	_play_sound(AudioSynth.make_lightning_sfx(), 0.6)
	_shake(4.0, 0.5)

## Le démon sort du portail et se pose sur le toit.
func _demon_arrives() -> void:
	_add_demon(CLOSE_ROOF + Vector2(0, -180), 1.4)
	demon.modulate = Color(1, 1, 1, 0)
	_demon_play("fall")
	var tween := _tw()
	tween.tween_property(demon, "modulate:a", 1.0, 0.4)
	tween.parallel().tween_property(demon, "position", CLOSE_ROOF, 0.9).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		_demon_play("land")
		demon.scale = Vector2(-1.4 * 1.25, 1.4 * 0.75)                  # il s'écrase en se posant, puis rebondit
		_tw().tween_property(demon, "scale", Vector2(-1.4, 1.4), 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		_shake(7.0, 0.35)
		_play_sound(AudioSynth.make_land_sfx(), 0.6, 0.0)
	)
	tween.tween_interval(0.5)
	tween.tween_callback(_demon_play.bind("idle"))
	if world.has_node("Portal"):
		var portal := world.get_node("Portal")
		var close := _tw()
		close.tween_interval(1.4)
		close.tween_property(portal, "scale", Vector2(0.1, 0.1), 0.6)
		close.tween_callback(portal.queue_free)
	_camera_to(Vector2(640, 550), 1.0, 2.6)       # la caméra descend : le vitrail entre dans le cadre

## 3. Les rayons du vitrail le frappent : il vacille.
func _rays_strike() -> void:
	_demon_play("recover")
	_tw().tween_property(bg, "modulate", Color(1, 1, 1), 0.3)
	var target := demon.position + Vector2(0, -70)
	var base_angle := rad_to_deg((target - rose_at).angle())
	var reach := rose_at.distance_to(target) + 30.0
	var colors := [Color(1.0, 0.35, 0.3, 0.9), Color(1.0, 0.9, 0.4, 0.95), Color(0.3, 0.95, 0.85, 0.9)]
	for i in 3:
		var beam := _add_beam(base_angle + (i - 1) * 7.0, colors[i], reach)
		beam.scale.x = 0.05
		var grow := _tw()
		grow.tween_interval(0.25 * i)
		grow.tween_property(beam, "scale:x", reach / 140.0, 0.18)
		var flicker := _tw().set_loops(7)
		flicker.tween_property(beam, "modulate:a", 0.45, 0.28)
		flicker.tween_property(beam, "modulate:a", 0.95, 0.28)
	var hits := _tw().set_loops(8)
	hits.tween_callback(func() -> void:
		if demon != null:
			demon.modulate = Color(2.0, 1.5, 1.2)
			PixelFx.spawn(world, "spark", demon.position + Vector2(randf_range(-40, 40), randf_range(-120, -20)), Color(1.0, 0.95, 0.7))
	)
	hits.tween_interval(0.12)
	hits.tween_callback(func() -> void:
		if demon != null:
			demon.modulate = Color(1, 1, 1)
	)
	hits.tween_interval(0.4)
	_play_sound(AudioSynth.make_lightning_sfx(), 1.2)
	_shake(3.0, 4.0)

## 4. Il entre en rage : les rayons s'éteignent, il rugit puis bondit devant le vitrail.
func _demon_rage() -> void:
	for beam in beams:
		_tw().tween_property(beam, "modulate:a", 0.0, 0.3)
	_demon_play("roar")
	demon.modulate = Color(1.5, 0.75, 0.8)
	_shake(9.0, 1.2)
	_play_sound(AudioSynth.make_explosion_sfx(), 0.5)
	var tween := _tw()
	tween.tween_interval(1.5)
	tween.tween_callback(_demon_play.bind("slam_ready"))
	tween.parallel().tween_property(demon, "position", rose_at + Vector2(120, 110), 0.9).set_ease(Tween.EASE_IN_OUT)
	_camera_to(Vector2(640, 600), 1.0, 2.2)

## Il brise le vitrail : éclair blanc, les 9 éclats de couleur jaillissent.
func _smash_window() -> void:
	_demon_play("slam")
	_flash(1.0, 0.7)
	_shake(18.0, 0.9)
	_play_sound(AudioSynth.make_explosion_sfx(), 0.8, 0.0)
	rosace.texture = load("res://img/intro/rosace_broken.png")
	PixelFx.spawn(world, "explosion", rose_at)
	for i in 44:
		var shard := _sprite("res://img/intro/glass.png", rose_at, 5.0, 4)
		shard.frame = i % 4
		shard.modulate = GemData.gem_color(GemData.ORDER[i % 9])
		var angle := randf() * TAU
		var distance := randf_range(260.0, 760.0)
		var target := rose_at + Vector2(cos(angle), sin(angle) * 0.8) * distance
		var tween := _tw()
		tween.tween_property(shard, "position", target, randf_range(0.7, 1.3)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.parallel().tween_property(shard, "rotation", randf_range(-9.0, 9.0), 1.3)

## 5. Vue d'ensemble : l'onde de choc traverse la ville, qui tombe en ruine sous un ciel noir.
func _shot_shockwave() -> void:
	_cut()
	_background("city_day")
	_camera(SCREEN * 0.5)
	rose_at = CITY_ROSE
	var ruin := _sprite("res://img/intro/city_dark.png", Vector2.ZERO, ART)
	ruin.centered = false
	ruin.modulate.a = 0.0
	_tw().tween_property(ruin, "modulate:a", 1.0, 1.6).set_delay(0.25)
	_flash(0.9, 0.9)
	_shake(14.0, 1.6)
	_play_sound(AudioSynth.make_explosion_sfx(), 0.45, 0.0)
	for i in 2:
		var ring := PixelFx.make("ring_huge", Color(1.0, 0.95, 0.85))
		ring.scale = Vector2(2.2, 2.2) * (1.0 + i * 0.7)
		ring.position = rose_at
		world.add_child(ring)
	# Les 9 éclats (les futures gemmes) sont projetés dans le ciel.
	for i in 9:
		var gem := _sprite("res://img/fx/gem.png", rose_at, 2.6)
		gem.modulate = GemData.gem_color(GemData.ORDER[i])
		var target := Vector2(150.0 + i * 122.0, 150.0 + 70.0 * sin(i * 1.9) + (30.0 if i % 2 else 0.0))
		var tween := _tw()
		tween.tween_property(gem, "position", target, 1.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.tween_property(gem, "position:y", target.y + 14.0, 1.4).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		gems.append(gem)
	# Le démon s'envole et disparaît.
	_add_demon(rose_at + Vector2(40, -20), 0.7)
	_demon_play("jump_up")
	var leave := _tw()
	leave.tween_property(demon, "position", rose_at + Vector2(520, -520), 2.4).set_ease(Tween.EASE_IN)

## 6. Des gargouilles de toutes tailles descendent du ciel, prennent les éclats et s'enfuient.
func _shot_gargoyles() -> void:
	_shake(2.5, 6.0)
	# Au loin : petites silhouettes qui tombent du ciel.
	for i in 22:
		var size := randf_range(0.5, 1.5)
		var g := _add_gargoyle(Vector2(randf_range(40.0, 1240.0), -60.0 - randf_range(0.0, 260.0)), size, 1.0 if i % 2 else -1.0, Color(0.08, 0.08, 0.12, 0.9))
		var fall := _tw()
		fall.tween_interval(randf_range(0.0, 3.5))
		fall.tween_property(g, "position", Vector2(g.position.x + randf_range(-160.0, 160.0), randf_range(330.0, 560.0)), randf_range(2.0, 3.4)).set_ease(Tween.EASE_IN)
		fall.tween_property(g, "modulate:a", 0.0, 0.5)
	# Devant : une gargouille par éclat. Elle fond dessus, le saisit, puis s'enfuit avec.
	for i in gems.size():
		var gem: Sprite2D = gems[i]
		var from_left := i % 2 == 0
		var start := Vector2(-120.0 if from_left else 1400.0, randf_range(-80.0, 200.0))
		var size := randf_range(2.2, 3.6)
		var g := _add_gargoyle(start, size, 1.0 if from_left else -1.0, Color(0.72, 0.72, 0.8))
		var grab_time := 0.9 + i * 0.32
		var escape := Vector2(1500.0 if i % 3 != 0 else -220.0, randf_range(-160.0, 620.0))
		var tween := _tw()
		tween.tween_interval(0.3 * i)
		tween.tween_property(g, "position", gem.position + Vector2(0, -26), grab_time).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		tween.tween_callback(func() -> void:
			g.scale.x = absf(g.scale.x) * (1.0 if escape.x > g.position.x else -1.0)
			PixelFx.spawn(world, "spark", gem.position, gem.modulate)
		)
		tween.tween_property(g, "position", escape, 1.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		var carry := _tw()
		carry.tween_interval(0.3 * i + grab_time)
		carry.tween_property(gem, "position", escape + Vector2(0, 26), 1.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

## 7a. Mentchik, sur le pont, a tout vu.
func _shot_hero_far() -> void:
	_cut()
	_background("bridge_dark")
	_camera(SCREEN * 0.5)
	_camera_to(Vector2(600, 390), 1.1, 2.6)
	for i in 5:   # des gargouilles s'enfuient au loin
		var g := _add_gargoyle(Vector2(900.0 + i * 130.0, 150.0 + i * 40.0), 1.6, -1.0, Color(0.08, 0.08, 0.12))
		_tw().tween_property(g, "position:x", g.position.x - 900.0, 3.0)
	_add_hero(Vector2(300, 640), 7.0, "idle")

## 7b. Plus près : son portrait, la cathédrale en ruine derrière lui. Son bâton s'allume.
func _shot_hero_near() -> void:
	_cut()
	_background("bridge_dark", 8.0, Vector2(-1000, -300))
	_camera(SCREEN * 0.5)
	_tw().tween_property(bg, "position:x", bg.position.x - 40.0, 2.4)
	var bust := _sprite("res://img/intro/portrait.png", Vector2(400, 470), 5.0)
	_tw().tween_property(bust, "position:y", 396.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_shake(3.0, 0.4)
	var tween := _tw()
	tween.tween_interval(0.6)
	tween.tween_callback(func() -> void:
		var glow := PixelFx.spawn(world, "bolt_hit", Vector2(600, 236))
		if glow != null:
			glow.scale *= 3.0
		_flash(0.35, 0.4)
		_play_sound(AudioSynth.make_attack_sfx(), 0.9)
	)

## 7c. Très gros plan : son regard, une étincelle dorée.
func _shot_hero_eyes() -> void:
	_cut()
	_sprite("res://img/intro/eyes.png", SCREEN * 0.5, 8.0)
	_camera(SCREEN * 0.5)
	_camera_to(SCREEN * 0.5, 1.07, 2.0)
	_shake(5.0, 0.3)
	var glint := PixelFx.spawn(world, "spark", Vector2(320, 420), Color(1.0, 0.9, 0.5))
	if glint != null:
		glint.scale *= 4.0

## 7d. Façon vieux dessin animé : sourire en coin, puis clin d'œil à la caméra.
func _shot_hero_wink() -> void:
	_cut()
	_camera(SCREEN * 0.5)
	var plate := _insert(2.6, Color(0.1, 0.42, 0.62), Color(0.16, 0.56, 0.74))
	var face := _face(plate, "res://img/intro/faces.png", 3, 1, Vector2(640, 392), 5.5)
	face.rotation = -0.06
	_tw().tween_property(face, "rotation", 0.05, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tween := _tw()
	tween.tween_interval(0.7)
	tween.tween_callback(func() -> void:
		face.frame = 2
		_squash(face, 5.5)
		var glint := PixelFx.spawn(plate, "spark", Vector2(700, 378), Color(1.0, 0.95, 0.6))
		if glint != null:
			glint.scale *= 4.0
		_play_sound(AudioSynth.make_vitrail_reward_sfx(), 1.0)
	)
	_tw().tween_property(fade, "color:a", 1.0, 0.8).set_delay(1.6)

# ------------------------------------------------------------------ gros plans de dessin animé

## Carton plein écran par-dessus le plan en cours : fond uni à rayons qui tournent. Se retire seul.
func _insert(duration: float, dark: Color, light: Color) -> Node2D:
	var plate := Node2D.new()
	stage.add_child(plate)
	var back := ColorRect.new()
	back.color = dark
	back.position = Vector2(-200, -200)
	back.size = SCREEN + Vector2(400, 400)
	plate.add_child(back)
	var burst := Node2D.new()
	burst.position = SCREEN * 0.5 + Vector2(0, 20)
	plate.add_child(burst)
	for i in 12:
		var wedge := Polygon2D.new()
		var angle := i * TAU / 12.0
		wedge.polygon = PackedVector2Array([Vector2.ZERO, Vector2.from_angle(angle) * 1100.0, Vector2.from_angle(angle + TAU / 24.0) * 1100.0])
		wedge.color = light
		burst.add_child(wedge)
	_tw().tween_property(burst, "rotation", duration * 0.5, duration)
	var remove := _tw()
	remove.tween_interval(duration)
	remove.tween_callback(plate.queue_free)
	return plate

func _face(parent: Node, path: String, frames: int, frame: int, at: Vector2, scale_factor: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = load(path)
	sprite.hframes = frames
	sprite.frame = frame
	sprite.position = at
	sprite.scale = Vector2(scale_factor, scale_factor)
	parent.add_child(sprite)
	return sprite

## Écrasement puis rebond, comme dans un dessin animé.
func _squash(sprite: Node2D, base: float) -> void:
	sprite.scale = Vector2(base * 1.22, base * 0.8)
	_tw().tween_property(sprite, "scale", Vector2(base, base), 0.32).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

## Le démon ricane face caméra : mâchoire qui claque, tête qui tressaute.
func _insert_demon_laugh() -> void:
	var plate := _insert(1.9, Color(0.26, 0.06, 0.3), Color(0.42, 0.1, 0.4))
	var face := _face(plate, "res://img/intro/demon_face.png", 3, 0, Vector2(640, 372), 5.0)
	_squash(face, 5.0)
	var laugh := _tw().set_loops(6)
	for step in [[1, -10.0], [2, -22.0], [1, -8.0], [0, 6.0]]:
		laugh.tween_callback(func() -> void:
			face.frame = int(step[0])
			face.position.y = 372.0 + float(step[1])
		)
		laugh.tween_interval(0.075)
	var sway := _tw().set_loops(3)
	sway.tween_property(face, "rotation", 0.07, 0.3)
	sway.tween_property(face, "rotation", -0.07, 0.3)
	_play_sound(AudioSynth.make_enemy_death_sfx(), 0.55, -2.0)
	_shake(4.0, 1.8)

## Mentchik voit le vitrail exploser : bouche bée, chapeau qui décolle.
func _insert_hero_shock() -> void:
	var plate := _insert(0.75, Color(0.86, 0.5, 0.1), Color(1.0, 0.76, 0.2))
	var face := _face(plate, "res://img/intro/faces.png", 3, 0, Vector2(640, 392), 2.0)
	_tw().tween_property(face, "scale", Vector2(5.6, 5.6), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tremble := _tw().set_loops(8)
	tremble.tween_property(face, "position:x", 646.0, 0.04)
	tremble.tween_property(face, "position:x", 634.0, 0.04)
	_play_sound(AudioSynth.make_hurt_sfx(), 1.3, -4.0)

## 8. Fondu au noir : le jeu commence.
func _end() -> void:
	if ended:
		return
	ended = true
	_hide_prompt()
	var tween := create_tween()      # lié à la cinématique elle-même : il joue même si le décor est en pause
	tween.tween_property(fade, "color:a", 1.0, 0.35)
	tween.tween_callback(func() -> void: finished.emit())

# ------------------------------------------------------------------ déroulement

func _process(delta: float) -> void:
	if ended or asking:
		return
	clock += delta
	while cue_index < cues.size() and clock >= float(cues[cue_index][0]):
		var action: Callable = cues[cue_index][1]
		cue_index += 1
		action.call()
		if ended:
			return
	# Animation du démon (bandes d'images des boss).
	if demon != null and is_instance_valid(demon) and demon_anim != "":
		var info: Dictionary = Anims.ANIMS[demon_anim]
		demon_t += delta
		var index := int(demon_t * float(info["fps"]))
		var count := int(info["frames"])
		demon.frame = index % count if bool(info["loop"]) else mini(index, count - 1)
	_apply_camera()
	# Secousse de caméra.
	if shake_time > 0.0:
		shake_time -= delta
		var power := shake_strength * clampf(shake_time / shake_duration, 0.0, 1.0)
		stage.position = Vector2(randf_range(-power, power), randf_range(-power, power))
	else:
		stage.position = Vector2.ZERO

# ------------------------------------------------------------------ passer l'intro

func _build_prompt() -> void:
	prompt = Control.new()
	prompt.size = SCREEN
	prompt.visible = false
	prompt.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(prompt)
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.6)
	veil.size = SCREEN
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.add_child(veil)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	prompt.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	var title := Label.new()
	title.text = "Passer l'intro ?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UIThemeBuilder.make_menu_title_font())
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
	box.add_child(title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	box.add_child(row)
	var yes := Button.new()
	yes.text = "Oui  [Entree]"
	yes.custom_minimum_size = Vector2(190, 48)
	yes.focus_mode = Control.FOCUS_NONE
	yes.pressed.connect(_end)
	row.add_child(yes)
	var no := Button.new()
	no.text = "Non  [Echap]"
	no.custom_minimum_size = Vector2(190, 48)
	no.focus_mode = Control.FOCUS_NONE
	no.pressed.connect(_hide_prompt)
	row.add_child(no)

func _show_prompt() -> void:
	asking = true
	prompt.visible = true
	stage.process_mode = Node.PROCESS_MODE_DISABLED   # le décor et ses animations s'arrêtent
	for tween in tweens:
		if tween != null and tween.is_valid():
			tween.pause()
	sfx.stream_paused = true

func _hide_prompt() -> void:
	asking = false
	prompt.visible = false
	stage.process_mode = Node.PROCESS_MODE_INHERIT
	for tween in tweens:
		if tween != null and tween.is_valid():
			tween.play()
	sfx.stream_paused = false

func _input(event: InputEvent) -> void:
	if ended:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if not asking:
			_show_prompt()           # n'importe quelle touche : on demande
		elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			_end()                   # Entrée : on passe
		elif event.keycode == KEY_ESCAPE:
			_hide_prompt()           # Échap : on reprend
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not asking:
		get_viewport().set_input_as_handled()
		_show_prompt()
