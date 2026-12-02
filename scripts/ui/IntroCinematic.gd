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
## Entrée, Espace, Tab ou Échap mettent en pause et demandent « Passer l'intro ? » :
## Entrée ou « Oui » passe, Échap ou « Non » reprend.

signal finished

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const StripSprite = preload("res://scripts/fx/StripSprite.gd")
const Anims = preload("res://scripts/enemies/ColossusAnims.gd")
const GemData = preload("res://scripts/core/GemData.gd")
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")
const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")

const SCREEN := Vector2(1280, 720)
const ART := 4.0                          # les décors (img/intro, 320 px de large) sont affichés x4
const CITY_ROSE := Vector2(484, 324)      # le vitrail, dans la vue d'ensemble
const CLOSE_ROSE := Vector2(640, 732)     # le vitrail, dans le gros plan de la cathédrale
const CLOSE_ROOF := Vector2(712, 410)     # le faîte du toit, dans le gros plan
const BRIDGE_Y := 580.0                   # le tablier du pont, dans la vue d'ensemble
const BAR_HEIGHT := 48.0                  # bandes noires de cinéma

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
var walkers: Array = []                   # gargouilles qui marchent dans la ville
var plates: Array = []                    # cartons plein écran en cours
# Où les gargouilles se posent dans la vue d'ensemble : toits, puis rues (aller-retour).
const PERCHES := [Vector2(132, 410), Vector2(40, 418), Vector2(1120, 414), Vector2(1228, 420), Vector2(640, 228), Vector2(720, 228),
	Vector2(860, 228), Vector2(176, 556), Vector2(1068, 556), Vector2(1216, 552), Vector2(300, 520), Vector2(1010, 524)]
const STREETS := [[Vector2(430, 580), Vector2(850, 580)], [Vector2(40, 612), Vector2(370, 598)], [Vector2(910, 598), Vector2(1240, 612)]]
var flash: ColorRect
var fade: ColorRect
var prompt: Control
var sfx: AudioStreamPlayer
var music: AudioStreamPlayer
var sounds: Array = []                    # bruitages en cours (plusieurs à la fois)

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
	music = AudioStreamPlayer.new()
	music.stream = AudioSynth.make_intro_music()
	if AudioServer.get_bus_index("Music") >= 0:
		music.bus = &"Music"
	add_child(music)
	music.play()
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
	# Bruitages calés sur l'image : [instant, son, hauteur, volume]
	var S := AudioSynth
	for cue in [
			[0.3, S.make_bell_sfx(), 1.0, -9.0], [2.6, S.make_bell_sfx(), 1.0, -11.0], [4.7, S.make_bell_sfx(), 1.0, -13.0],
			[0.9, S.make_chirp_sfx(), 1.0, -12.0], [1.8, S.make_chirp_sfx(), 1.25, -14.0], [3.5, S.make_chirp_sfx(), 0.9, -12.0], [4.3, S.make_chirp_sfx(), 1.15, -14.0],
			[5.55, S.make_portal_sfx(), 1.0, -3.0], [7.05, S.make_dash_sfx(), 0.5, -4.0],
			[8.55, S.make_laugh_sfx(), 1.0, -2.0], [15.05, S.make_roar_sfx(), 1.0, -1.0], [16.4, S.make_roar_sfx(), 0.8, -3.0],
			[17.62, S.make_glass_sfx(), 1.0, 0.0], [17.9, S.make_glass_sfx(), 0.8, -5.0],
			[19.25, S.make_roar_sfx(), 0.6, -2.0], [20.2, S.make_glass_sfx(), 1.2, -8.0], [21.4, S.make_explosion_sfx(), 0.4, -6.0],
			[30.5, S.make_land_sfx(), 0.9, -4.0], [31.0, S.make_land_sfx(), 1.0, -4.0], [31.5, S.make_land_sfx(), 0.9, -4.0], [32.0, S.make_land_sfx(), 1.0, -4.0],
			[35.05, S.make_sword_throw_sfx(), 0.7, -5.0]]:
		cues.append([cue[0], _play_sound.bind(cue[1], cue[2], cue[3])])
	for i in 9:                               # un rayon par gemme, de plus en plus aigu
		cues.append([10.62 + i * 0.36, _play_sound.bind(S.make_ray_sfx(), 0.8 + i * 0.07, -6.0)])
	for i in 9:                               # les gargouilles arrivent
		cues.append([23.6 + i * 0.7, _play_sound.bind(S.make_wing_sfx(), 0.8 + (i % 3) * 0.15, -4.0)])
		if i % 2 == 1:
			cues.append([23.9 + i * 0.7, _play_sound.bind(S.make_enemy_death_sfx(), 0.5, -9.0)])
	cues.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))

# ------------------------------------------------------------------ outils

func _tw() -> Tween:
	var tween := stage.create_tween()
	tweens.append(tween)
	return tween

func _play_sound(stream: AudioStream, pitch: float = 1.0, volume_db: float = -6.0) -> void:
	var player := AudioStreamPlayer.new()     # un lecteur par son : ils se superposent
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = volume_db
	add_child(player)
	player.play()
	sounds.append(player)
	player.finished.connect(func() -> void:
		sounds.erase(player)
		player.queue_free())

func _shake(strength: float, duration: float) -> void:
	shake_strength = strength
	shake_duration = maxf(0.01, duration)
	shake_time = duration

func _flash(alpha: float, duration: float) -> void:
	flash.color.a = alpha
	_tw().tween_property(flash, "color:a", 0.0, duration)

## Nouveau plan : on vide le décor.
func _cut() -> void:
	# Les animations du plan précédent s'arrêtent avec lui (elles visaient des images qu'on retire).
	for tween in tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	tweens.clear()
	flash.color.a = 0.0
	for plate in plates:
		if is_instance_valid(plate):
			plate.queue_free()
	plates.clear()
	for child in world.get_children():
		child.queue_free()
	beams.clear()
	gems.clear()
	walkers.clear()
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
func _add_beam(angle_deg: float, color: Color, length: float, width: float = 3.0, from: Vector2 = Vector2.INF) -> Sprite2D:
	var beam := Sprite2D.new()
	beam.texture = load("res://img/intro/beam.png")
	beam.centered = false
	beam.offset = Vector2(0, -5.5)
	beam.position = rose_at if from == Vector2.INF else from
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

## 1. Chartres, paisible. La lumière colorée sort de tout le vitrail ; Mentchik traverse le pont.
func _shot_city() -> void:
	_cut()
	_background("city_day")
	_camera(SCREEN * 0.5)
	_camera_to(Vector2(600, 350), 1.12, 5.6)
	rose_at = CITY_ROSE
	for i in 5:
		var color := GemData.gem_color(GemData.ORDER[(i * 2) % 9])
		color.a = 0.5
		var beam := _add_beam(50.0 + i * 20.0, color, 230.0, 1.6, rose_at + Vector2((i - 2) * 9.0, 4.0 - absf(i - 2.0) * 5.0))
		var pulse := _tw().set_loops(4)
		pulse.tween_property(beam, "modulate:a", 0.18, 0.7).set_delay(i * 0.1)
		pulse.tween_property(beam, "modulate:a", 0.5, 0.7)
	_add_hero(Vector2(420, BRIDGE_Y), 1.5, "walk")
	_tw().tween_property(hero, "position:x", hero.position.x + 150.0, 5.6)
	fade.color.a = 1.0
	_tw().tween_property(fade, "color:a", 0.0, 1.2)

## 2. Gros plan sur la cathédrale : un portail s'ouvre au-dessus du toit.
func _shot_roof() -> void:
	_cut()
	_background("cathedral_day")
	_camera(Vector2(640, 380))
	rose_at = CLOSE_ROSE
	rosace = _sprite("res://img/intro/rosace.png", rose_at, ART * 0.5)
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

## 3. Chaque verre du vitrail lance son rayon de couleur sur le démon : il vacille.
func _rays_strike() -> void:
	_demon_play("recover")
	_tw().tween_property(bg, "modulate", Color(1, 1, 1), 0.3)
	var target := demon.position + Vector2(0, -70)
	for i in 9:
		var from := rose_at + Vector2.from_angle(i * TAU / 9.0 - PI * 0.5) * (84.0 if i % 2 == 0 else 46.0)
		var color := GemData.gem_color(GemData.ORDER[i]).lightened(0.2)
		color.a = 0.9
		var reach := from.distance_to(target) + 20.0
		var beam := _add_beam(rad_to_deg((target - from).angle()), color, reach, 1.8, from)
		beam.scale.x = 0.05
		var grow := _tw()
		grow.tween_interval(0.12 * i)
		grow.tween_property(beam, "scale:x", reach / 140.0, 0.16)
		var flicker := _tw().set_loops(7)
		flicker.tween_property(beam, "modulate:a", 0.4, 0.2 + 0.02 * i)
		flicker.tween_property(beam, "modulate:a", 0.9, 0.28)
	var glow := _tw().set_loops(8)                # le vitrail palpite
	glow.tween_property(rosace, "modulate", Color(1.5, 1.5, 1.5), 0.25)
	glow.tween_property(rosace, "modulate", Color(1, 1, 1), 0.25)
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

## Morceau de vitrail (la même texture que les vitraux du menu d'équipement), teinté.
func _shard(at: Vector2, color: Color, scale_factor: float) -> Sprite2D:
	var shard := _sprite("res://img/shard.png", at, scale_factor)
	shard.modulate = color.lightened(0.12)
	return shard

## Il brise le vitrail : éclair blanc, les morceaux de verre de couleur jaillissent.
func _smash_window() -> void:
	_demon_play("slam")
	_flash(1.0, 0.7)
	_shake(18.0, 0.9)
	_play_sound(AudioSynth.make_explosion_sfx(), 0.8, 0.0)
	rosace.texture = load("res://img/intro/rosace_broken.png")
	rosace.modulate = Color(1, 1, 1)
	PixelFx.spawn(world, "explosion", rose_at)
	for i in 46:
		var color := GemData.gem_color(GemData.ORDER[i % 9])
		var piece: Sprite2D
		if i % 3 == 0:
			piece = _shard(rose_at, color, randf_range(1.2, 2.0))
			piece.flip_h = i % 2 == 0
		else:
			piece = _sprite("res://img/intro/glass.png", rose_at, randf_range(2.4, 3.6), 6)
			piece.frame = i % 6
			piece.modulate = color.lightened(0.1)
		var angle := randf() * TAU
		var target := rose_at + Vector2(cos(angle), sin(angle) * 0.8) * randf_range(260.0, 760.0)
		var tween := _tw()
		tween.tween_property(piece, "position", target, randf_range(0.7, 1.3)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.parallel().tween_property(piece, "rotation", randf_range(-9.0, 9.0), 1.3)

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
	# Les 9 éclats de vitrail (les futures gemmes) sont projetés dans le ciel, et y tournoient.
	for i in 9:
		var gem := _shard(rose_at, GemData.gem_color(GemData.ORDER[i]), 1.7)
		gem.z_index = 3
		var target := Vector2(150.0 + i * 122.0, 150.0 + 60.0 * sin(i * 1.9) + (30.0 if i % 2 else 0.0))
		var tween := _tw()
		tween.tween_property(gem, "position", target, 1.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.parallel().tween_property(gem, "rotation", TAU * (1.0 if i % 2 else -1.0), 1.5).set_ease(Tween.EASE_OUT)
		tween.tween_property(gem, "position:y", target.y + 14.0, 1.4).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		gems.append(gem)
	# Le démon s'envole et disparaît.
	_add_demon(rose_at + Vector2(40, -20), 0.7)
	_demon_play("jump_up")
	var leave := _tw()
	leave.tween_property(demon, "position", rose_at + Vector2(520, -520), 2.4).set_ease(Tween.EASE_IN)

## Gargouille posée dans la ville : "jumper" (accroupie sur un toit) ou "shooter" (dans la rue).
func _landed_gargoyle(kind: String, at: Vector2, scale_factor: float) -> Sprite2D:
	var g := _sprite("res://img/enemies/%s.png" % kind, at, scale_factor, 6 if kind == "shooter" else 4)
	g.offset = Vector2(0, -17)                    # les pieds sur le point d'appui
	g.modulate = Color(0.6, 0.6, 0.72)
	g.z_index = 2
	PixelFx.spawn(world, "puff", at, Color(0.7, 0.7, 0.8))
	return g

## Une gargouille tombe du ciel sur un toit, s'y accroupit et y reste : elle bondit sur place et saccage.
func _gargoyle_on_roof(perch: Vector2, delay: float) -> void:
	var size := randf_range(1.5, 2.1)
	var faller := _add_gargoyle(Vector2(perch.x + randf_range(-220.0, 220.0), -80.0), size, 1.0 if perch.x > 640.0 else -1.0, Color(0.1, 0.1, 0.15))
	var fall := _tw()
	fall.tween_interval(delay)
	fall.tween_property(faller, "position", perch + Vector2(0, -20), randf_range(1.1, 1.7)).set_ease(Tween.EASE_IN)
	fall.tween_callback(func() -> void:
		faller.queue_free()
		_shake(2.5, 0.2)
		var g := _landed_gargoyle("jumper", perch, size)
		g.flip_h = perch.x > 640.0
		var life := _tw().set_loops(12)
		life.tween_callback(func() -> void: g.frame = 1)
		life.tween_interval(randf_range(0.3, 0.9))
		life.tween_callback(func() -> void: g.frame = 2)
		life.tween_property(g, "position:y", perch.y - 26.0, 0.16).set_ease(Tween.EASE_OUT)
		life.tween_callback(func() -> void: g.frame = 3)
		life.tween_property(g, "position:y", perch.y, 0.16).set_ease(Tween.EASE_IN)
		life.tween_callback(func() -> void:
			g.frame = 0
			PixelFx.spawn(world, "puff", perch, Color(0.6, 0.6, 0.7))      # elle retombe : tuiles et poussière
		)
		life.tween_interval(randf_range(0.2, 0.5))
	)

## Une gargouille se pose dans une rue et fait des allers-retours en crachant du feu.
func _gargoyle_in_street(street: Array, delay: float) -> void:
	var from: Vector2 = street[0]
	var to: Vector2 = street[1]
	var faller := _add_gargoyle(Vector2(from.x, -80.0), 1.9, 1.0, Color(0.1, 0.1, 0.15))
	var fall := _tw()
	fall.tween_interval(delay)
	fall.tween_property(faller, "position", from + Vector2(0, -20), 1.3).set_ease(Tween.EASE_IN)
	fall.tween_callback(func() -> void:
		faller.queue_free()
		var g := _landed_gargoyle("shooter", from, 1.9)
		walkers.append(g)
		var patrol := _tw().set_loops(4)
		patrol.tween_callback(func() -> void: g.flip_h = false)
		patrol.tween_property(g, "position", to, 2.2)
		patrol.tween_callback(func() -> void:
			g.set_meta("fire_until", clock + 0.45)
			PixelFx.spawn(world, "explosion", g.position + Vector2(46, -30))
		)
		patrol.tween_interval(0.45)
		patrol.tween_callback(func() -> void: g.flip_h = true)
		patrol.tween_property(g, "position", from, 2.2)
	)

## 6. Des gargouilles descendent du ciel : les unes s'abattent sur la ville et y restent,
## les autres fondent sur les éclats, les saisissent et s'enfuient.
func _shot_gargoyles() -> void:
	_shake(2.5, 6.0)
	for i in PERCHES.size():
		_gargoyle_on_roof(PERCHES[i], 0.25 * i + randf_range(0.0, 0.3))
	for i in STREETS.size():
		_gargoyle_in_street(STREETS[i], 0.6 + i * 0.7)
	for i in gems.size():
		var gem: Sprite2D = gems[i]
		var from_left := i % 2 == 0
		var start := Vector2(-120.0 if from_left else 1400.0, randf_range(-80.0, 200.0))
		var size := randf_range(2.2, 3.4)
		var g := _add_gargoyle(start, size, 1.0 if from_left else -1.0, Color(0.72, 0.72, 0.8))
		g.z_index = 4
		var grab_time := 0.9 + i * 0.32
		var escape := Vector2(1500.0 if i % 3 != 0 else -220.0, randf_range(-160.0, 420.0))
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

# ------------------------------------------------------------------ gros plans de dessin animé
# Clin d'œil assumé aux cinématiques des vieux jeux d'aventure sur console : aplats, trait noir,
# bouche qui parle dans le vide, zoom sur le regard, clin d'œil à la caméra.

## Gros plan plein écran de Mentchik (img/intro/toon.png : 0 sourire, 1-2 il parle, 3 bouche bée, 4 clin d'œil).
func _toon(parent: Node, frame: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = load("res://img/intro/toon.png")
	sprite.hframes = 5
	sprite.frame = frame
	sprite.position = SCREEN * 0.5
	sprite.scale = Vector2(ART, ART)
	parent.add_child(sprite)
	return sprite

## 7b. Gros plan : le sourire en coin, le poing levé.
func _shot_hero_near() -> void:
	_cut()
	_camera(SCREEN * 0.5)
	var face := _toon(world, 0)
	face.scale = Vector2(ART * 1.25, ART * 1.25)
	_tw().tween_property(face, "scale", Vector2(ART, ART), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_camera_to(Vector2(630, 350), 1.06, 2.2)
	_play_sound(AudioSynth.make_attack_sfx(), 0.9)

## 7c. Zoom brutal sur le regard, une étincelle.
func _shot_hero_eyes() -> void:
	_cut()
	_toon(world, 0)
	_camera(Vector2(612, 290), 2.3)
	_camera_to(Vector2(612, 290), 2.6, 2.0)
	_shake(5.0, 0.3)
	var glint := PixelFx.spawn(world, "spark", Vector2(560, 276), Color(1.0, 0.9, 0.5))
	if glint != null:
		glint.scale *= 2.0

## 7d. Il parle (dans le vide), puis clin d'œil à la caméra. Fondu au noir.
func _shot_hero_wink() -> void:
	_cut()
	_camera(SCREEN * 0.5)
	var face := _toon(world, 1)
	var talk := _tw().set_loops(5)
	talk.tween_callback(func() -> void:
		face.frame = 2
		_play_sound(AudioSynth.make_ui_open(), randf_range(1.2, 1.6), -10.0)
	)
	talk.tween_interval(0.11)
	talk.tween_callback(func() -> void: face.frame = 1)
	talk.tween_interval(0.11)
	var tween := _tw()
	tween.tween_interval(1.15)
	tween.tween_callback(func() -> void:
		face.frame = 4
		_squash(face, ART)
		var glint := PixelFx.spawn(world, "spark", Vector2(712, 268), Color(1.0, 0.95, 0.6))
		if glint != null:
			glint.scale *= 4.0
		_play_sound(AudioSynth.make_vitrail_reward_sfx(), 1.0)
	)
	_tw().tween_property(fade, "color:a", 1.0, 0.7).set_delay(1.9)

## Carton plein écran par-dessus le plan en cours : fond uni à rayons qui tournent. Se retire seul.
func _insert(duration: float, dark: Color, light: Color) -> Node2D:
	var plate := Node2D.new()
	stage.add_child(plate)
	plates.append(plate)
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
	sprite.scale = Vector2(base * 1.12, base * 0.9)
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
	var plate := Node2D.new()
	stage.add_child(plate)
	plates.append(plate)
	var face := _toon(plate, 3)
	face.scale = Vector2(ART * 1.3, ART * 1.3)
	_tw().tween_property(face, "scale", Vector2(ART * 1.04, ART * 1.04), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tremble := _tw().set_loops(8)
	tremble.tween_property(face, "position:x", 646.0, 0.04)
	tremble.tween_property(face, "position:x", 634.0, 0.04)
	var remove := _tw()
	remove.tween_interval(0.75)
	remove.tween_callback(plate.queue_free)
	_play_sound(AudioSynth.make_hurt_sfx(), 1.3, -4.0)

## 8. Fondu au noir : le jeu commence.
func _end() -> void:
	if ended:
		return
	ended = true
	_hide_prompt()
	var tween := create_tween()      # lié à la cinématique elle-même : il joue même si le décor est en pause
	tween.tween_property(fade, "color:a", 1.0, 0.35)
	tween.parallel().tween_property(music, "volume_db", -50.0, 0.35)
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
	for g in walkers:
		if is_instance_valid(g):
			g.frame = 5 if clock < float(g.get_meta("fire_until", 0.0)) else int(clock * 9.0) % 4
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
	yes.text = "Oui"
	yes.custom_minimum_size = Vector2(190, 48)
	yes.focus_mode = Control.FOCUS_NONE
	yes.pressed.connect(_end)
	row.add_child(yes)
	var no := Button.new()
	no.text = "Non"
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
	music.stream_paused = true
	for player in sounds:
		player.stream_paused = true

func _hide_prompt() -> void:
	asking = false
	prompt.visible = false
	stage.process_mode = Node.PROCESS_MODE_INHERIT
	for tween in tweens:
		if tween != null and tween.is_valid():
			tween.play()
	music.stream_paused = false
	for player in sounds:
		player.stream_paused = false

func _input(event: InputEvent) -> void:
	if ended:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()      # aucune touche n'atteint le menu derrière
		if not event.pressed or event.echo:
			return
		var key: int = event.keycode
		if not asking:
			if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_TAB, KEY_ESCAPE]:
				_show_prompt()           # ces touches seulement : on demande
		elif key == KEY_ENTER or key == KEY_KP_ENTER:
			_end()                       # Entrée : on passe
		elif key == KEY_ESCAPE:
			_hide_prompt()               # Échap : on reprend
