extends CanvasLayer
## Cinématique d'introduction, sans texte.
##
## 1. Chartres, belle et paisible : la lumière passe par le vitrail de la cathédrale.
## 2. Un démon est invoqué sur le toit.
## 3. Les rayons du vitrail le frappent.
## 4. Furieux, il brise le vitrail : les éclats (les 9 gemmes) s'envolent.
## 5. L'onde de choc assombrit le ciel et abîme la ville.
## 6. Des gargouilles descendent du ciel, prennent les éclats et s'enfuient.
## 7. Mentchik, sur le pont : un dernier éclat de verre tombe devant lui, son bâton s'en embrase.
## 8. Il s'élance (travelling), et renvoie la lumière sur le vitrail brisé. Fondu au noir, le jeu commence.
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
const BEYOND := Vector2(3000, 3000)        # le noir déborde largement : aucune fenêtre ne voit au-delà

## Image de 1280 × 720 au milieu de la fenêtre, quelle que soit sa forme.
func _fit_screen() -> void:
	var view := get_viewport().get_visible_rect().size
	offset = ((view - SCREEN) * 0.5).floor()
const ART := 4.0                          # les décors (img/intro, 320 px de large) sont affichés x4
const CITY_ROSE := Vector2(484, 324)      # le vitrail, dans la vue d'ensemble
const CLOSE_ROSE := Vector2(640, 732)     # le vitrail, dans le gros plan de la cathédrale
const CLOSE_ROOF := Vector2(712, 410)     # le faîte du toit, dans le gros plan
const BRIDGE_Y := 580.0                   # le tablier du pont, dans la vue d'ensemble
const BAR_HEIGHT := 48.0                  # bandes noires de cinéma
const DEMON_SCALE := 2.52                 # le démon en gros plan (1,8 fois sa taille d'avant)
const DEMON_FAR := 1.26                   # le démon dans la vue d'ensemble
const BRIDGE_ROSE := Vector2(867, 353)    # le vitrail brisé, vu du pont (décor affiché x4)
## Où chaque rayon du vitrail le touche, en pixels du sprite par rapport à ses pieds (il regarde à droite) :
## torse, dos, aile, bout de l'aile, queue, genou, poing, tête, corne.
const BODY := [Vector2(4, -37), Vector2(-12, -46), Vector2(-27, -56), Vector2(-45, -67), Vector2(-38, -13),
	Vector2(-3, -14), Vector2(26, -24), Vector2(22, -48), Vector2(16, -71)]

var stage: Node2D                         # tout le décor ; mis en pause pendant la question
var world: Node2D                         # le plan en cours (vidé à chaque changement de plan)
var bg: Sprite2D
var rose_at := Vector2.ZERO               # le vitrail dans le plan en cours
var cam_pos := SCREEN * 0.5               # point du décor au centre de l'écran
var cam_zoom := 1.0
var demon: Sprite2D
var demon_anim := ""
var demon_t := 0.0
var demon_flying := false                 # en l'air : il bat des ailes et flotte
var cracks: Array = []                    # fêlures du vitrail, juste avant qu'il éclate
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
	add_to_group("cinematic")          # les boutons tactiles montrent « PASSER »
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Fenêtre plus large ou plus haute que 16:9 : l'intro au centre (le cadrage du projet l'agrandit déjà
	# à la hauteur ou à la largeur de la fenêtre), et du noir seulement autour, des deux côtés pareil.
	_fit_screen()
	get_viewport().size_changed.connect(_fit_screen)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.position = -BEYOND
	black.size = SCREEN + BEYOND * 2.0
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
	flash.z_index = 99                        # au-dessus des effets du décor (qui montent jusqu'à 30)
	add_child(flash)
	for y in [BAR_HEIGHT - BEYOND.y, SCREEN.y - BAR_HEIGHT]:     # débordent largement hors de l'écran
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.position = Vector2(-BEYOND.x, y)
		bar.size = Vector2(SCREEN.x + BEYOND.x * 2.0, BEYOND.y)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.z_index = 100
		add_child(bar)
	for x in [-BEYOND.x, SCREEN.x]:     # bandes des côtés : le décor qui dépasse de l'image reste caché
		var side := ColorRect.new()
		side.color = Color.BLACK
		side.position = Vector2(x, -BEYOND.y)
		side.size = Vector2(BEYOND.x, SCREEN.y + BEYOND.y * 2.0)
		side.mouse_filter = Control.MOUSE_FILTER_IGNORE
		side.z_index = 100
		add_child(side)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.position = -BEYOND
	fade.size = SCREEN + BEYOND * 2.0
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.z_index = 101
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
		[15.6, _demon_takeoff],
		[17.0, _punch_windup],
		[17.48, _punch_lunge],
		[17.6, _smash_window],
		[18.45, _insert_hero_shock],
		[19.2, _shot_shockwave],
		[23.4, _shot_gargoyles],
		[30.4, _shot_bridge],
		[32.8, _shot_staff],
		[35.0, _shot_run],
		[37.0, _shot_answer],
		[39.9, _end],
	]
	# Bruitages calés sur l'image : [instant, son, hauteur, volume]
	var S := AudioSynth
	for cue in [
			[0.3, S.make_bell_sfx(), 1.0, -9.0], [2.6, S.make_bell_sfx(), 1.0, -11.0], [4.7, S.make_bell_sfx(), 1.0, -13.0],
			[0.9, S.make_chirp_sfx(), 1.0, -12.0], [1.8, S.make_chirp_sfx(), 1.25, -14.0], [3.5, S.make_chirp_sfx(), 0.9, -12.0], [4.3, S.make_chirp_sfx(), 1.15, -14.0],
			[5.55, S.make_portal_sfx(), 1.0, 0.0], [7.05, S.make_dash_sfx(), 0.5, -2.0], [7.0, S.make_growl_sfx(), 1.1, -3.0],
			[8.0, S.make_growl_sfx(), 0.9, 0.0],                      # il se redresse en grondant
			[8.55, S.make_laugh_sfx(), 1.0, 0.0],
			# sous les rayons il vacille : chaque pas ébranle le toit, il gronde de douleur
			[11.0, S.make_stomp_sfx(), 0.9, -3.0], [11.3, S.make_growl_sfx(), 1.2, -2.0], [12.1, S.make_stomp_sfx(), 1.0, -4.0],
			[13.1, S.make_stomp_sfx(), 0.85, -3.0], [13.4, S.make_growl_sfx(), 1.0, -1.0], [14.2, S.make_stomp_sfx(), 0.95, -3.0],
			[15.05, S.make_roar_sfx(), 1.0, 0.0], [15.0, S.make_terror_sfx(), 0.75, -1.0], [15.1, S.make_quake_sfx(), 0.8, -3.0],
			[15.6, S.make_stomp_sfx(), 0.8, -2.0],                    # il prend appui et décolle
			[15.82, S.make_wing_sfx(), 0.55, 0.0], [16.22, S.make_wing_sfx(), 0.6, 0.0], [16.62, S.make_wing_sfx(), 0.55, 0.0],
			[16.4, S.make_growl_sfx(), 0.8, -1.0], [17.0, S.make_wing_sfx(), 0.5, 0.0], [17.02, S.make_growl_sfx(), 0.7, 0.0],
			[17.46, S.make_dash_sfx(), 0.6, 0.0], [17.6, S.make_stomp_sfx(), 0.7, 0.0],
			[17.6, S.make_quake_sfx(), 0.9, 0.0], [17.62, S.make_glass_sfx(), 1.0, 0.0], [17.9, S.make_glass_sfx(), 0.8, -5.0],
			[19.25, S.make_roar_sfx(), 0.6, 0.0], [19.3, S.make_quake_sfx(), 0.6, -2.0],
			[20.2, S.make_glass_sfx(), 1.2, -8.0], [21.4, S.make_explosion_sfx(), 0.4, -4.0],
			[23.45, S.make_terror_sfx(), 1.15, -1.0],              # la plus grosse mène la meute
			[24.1, S.make_snarl_sfx(), 1.0, -5.0], [24.8, S.make_snarl_sfx(), 1.3, -7.0], [25.7, S.make_snarl_sfx(), 0.85, -5.0],
			[26.3, S.make_tear_sfx(), 1.0, -5.0], [27.0, S.make_snarl_sfx(), 1.15, -6.0], [27.9, S.make_tear_sfx(), 0.85, -4.0],
			[28.4, S.make_snarl_sfx(), 0.95, -5.0], [29.3, S.make_terror_sfx(), 1.3, -5.0], [29.6, S.make_snarl_sfx(), 1.2, -6.0],
			[23.5, S.make_screech_sfx(), 0.9, -3.0], [25.2, S.make_screech_sfx(), 1.15, -5.0], [26.6, S.make_growl_sfx(), 1.5, -6.0],
			[27.4, S.make_screech_sfx(), 0.8, -3.0], [28.9, S.make_screech_sfx(), 1.05, -5.0], [30.9, S.make_screech_sfx(), 0.9, -12.0],
			[30.5, S.make_land_sfx(), 0.9, -6.0], [30.95, S.make_land_sfx(), 1.0, -6.0], [31.4, S.make_land_sfx(), 0.9, -6.0], [31.85, S.make_land_sfx(), 1.0, -7.0],
			[32.26, S.make_glass_sfx(), 2.0, -9.0],                  # l'éclat se plante dans le pont
			[33.55, S.make_vitrail_reward_sfx(), 1.0, -2.0],         # le bâton s'embrase
			[35.0, S.make_dash_sfx(), 0.9, -3.0],
			[37.0, S.make_land_sfx(), 0.7, -2.0], [37.36, S.make_attack_sfx(), 0.8, -1.0], [37.4, S.make_sword_throw_sfx(), 0.7, -5.0],
			[38.2, S.make_lightning_sfx(), 1.3, -4.0], [38.22, S.make_vitrail_reward_sfx(), 0.8, 0.0], [38.25, S.make_bell_sfx(), 1.0, -5.0]]:
		cues.append([cue[0], _play_sound.bind(cue[1], cue[2], cue[3])])
	for i in 9:                               # un rayon par gemme, de plus en plus aigu
		cues.append([10.62 + i * 0.36, _play_sound.bind(S.make_ray_sfx(), 0.8 + i * 0.07, -6.0)])
	for i in 9:                               # son bâton prend les neuf couleurs
		cues.append([33.6 + i * 0.1, _play_sound.bind(S.make_ray_sfx(), 0.9 + i * 0.08, -12.0)])
	for i in 9:                               # il court
		cues.append([35.1 + i * 0.2, _play_sound.bind(S.make_land_sfx(), 1.2 + (i % 2) * 0.1, -7.0)])
	for i in 9:                               # les gargouilles arrivent
		cues.append([23.6 + i * 0.7, _play_sound.bind(S.make_wing_sfx(), 0.8 + (i % 3) * 0.15, -3.0)])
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
	cracks.clear()
	demon_flying = false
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

## Prolonge le décor en cours des deux côtés (en miroir) : la caméra peut reculer sans montrer de vide.
func _widen_background() -> void:
	for x in [0.0, bg.texture.get_width() * 2.0]:
		var side := Sprite2D.new()
		side.texture = bg.texture
		side.centered = false
		side.scale.x = -1.0
		side.position.x = x
		bg.add_child(side)

func _sprite(path: String, at: Vector2, scale_factor: float, frames: int = 1) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = load(path)
	sprite.hframes = frames
	sprite.scale = Vector2(scale_factor, scale_factor)
	sprite.position = at
	world.add_child(sprite)
	return sprite

## Effet en pixel art posé dans le décor (il suit la caméra du plan).
func _fx(fx_name: String, at: Vector2, tint: Color = Color.WHITE) -> Sprite2D:
	var sprite := PixelFx.make(fx_name, tint)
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

## Un point de son corps (voir BODY), dans le décor.
func _demon_point(part: Vector2) -> Vector2:
	return demon.position + part * demon.scale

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
	_widen_background()
	_camera(Vector2(640, 345))
	rose_at = CLOSE_ROSE
	rosace = _sprite("res://img/intro/rosace.png", rose_at, ART * 0.5)
	var portal := _strip("res://img/intro/portal.png", 6, 10.0, CLOSE_ROOF + Vector2(0, -205), 0.1)
	portal.name = "Portal"
	_tw().tween_property(portal, "scale", Vector2(8.0, 8.0), 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw().tween_property(bg, "modulate", Color(0.86, 0.8, 0.9), 2.5)
	_play_sound(AudioSynth.make_lightning_sfx(), 0.6)
	_shake(4.0, 0.5)

## Le démon sort du portail et se pose sur le toit.
func _demon_arrives() -> void:
	_add_demon(CLOSE_ROOF + Vector2(0, -100), DEMON_SCALE)
	demon.modulate = Color(1, 1, 1, 0)
	_demon_play("fall")
	var tween := _tw()
	tween.tween_property(demon, "modulate:a", 1.0, 0.4)
	tween.parallel().tween_property(demon, "position", CLOSE_ROOF, 0.9).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		_demon_play("land")
		demon.scale = Vector2(-DEMON_SCALE * 1.25, DEMON_SCALE * 0.75)  # il s'écrase en se posant, puis rebondit
		_tw().tween_property(demon, "scale", Vector2(-DEMON_SCALE, DEMON_SCALE), 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		_shake(16.0, 0.8)
		_play_sound(AudioSynth.make_quake_sfx(), 1.0, 0.0)             # il pèse : tout le toit tremble
	)
	tween.tween_interval(0.5)
	tween.tween_callback(_demon_play.bind("idle"))
	if world.has_node("Portal"):
		var portal := world.get_node("Portal")
		var close := _tw()
		close.tween_interval(1.4)
		close.tween_property(portal, "scale", Vector2(0.1, 0.1), 0.6)
		close.tween_callback(portal.queue_free)
	_camera_to(Vector2(640, 495), 0.88, 2.6)      # la caméra descend et recule : lui et le vitrail tiennent dans le cadre

## 3. Chaque verre du vitrail lance son rayon de couleur sur le démon, chacun sur une partie
## différente de son corps (torse, dos, ailes, queue, genou, poing, tête, corne) : il vacille.
func _rays_strike() -> void:
	_demon_play("recover")
	_tw().tween_property(bg, "modulate", Color(1, 1, 1), 0.3)
	for i in 9:
		var from := rose_at + Vector2.from_angle(i * TAU / 9.0 - PI * 0.5) * (84.0 if i % 2 == 0 else 46.0)
		var target := _demon_point(BODY[i])
		var color := GemData.gem_color(GemData.ORDER[i]).lightened(0.2)
		color.a = 0.9
		var reach := from.distance_to(target)
		var beam := _add_beam(rad_to_deg((target - from).angle()), color, reach, 1.8, from)
		beam.scale.x = 0.05
		var grow := _tw()
		grow.tween_interval(0.12 * i)
		grow.tween_property(beam, "scale:x", reach / 140.0, 0.16)
		var flicker := _tw().set_loops(7)
		flicker.tween_property(beam, "modulate:a", 0.4, 0.2 + 0.02 * i)
		flicker.tween_property(beam, "modulate:a", 0.9, 0.28)
		# Là où le rayon le touche, ça crépite, de la couleur du rayon.
		var burn := _tw().set_loops(8)
		burn.tween_interval(0.12 * i + 0.16 if i < 4 else 0.3 + 0.03 * i)
		burn.tween_callback(func() -> void:
			if demon != null:
				var spark := _fx("spark", _demon_point(BODY[i]) + Vector2(randf_range(-8, 8), randf_range(-8, 8)), color.lightened(0.4))
				if spark != null:
					spark.scale *= 1.7
		)
		burn.tween_interval(0.22)
	var glow := _tw().set_loops(8)                # le vitrail palpite
	glow.tween_property(rosace, "modulate", Color(1.5, 1.5, 1.5), 0.25)
	glow.tween_property(rosace, "modulate", Color(1, 1, 1), 0.25)
	var hits := _tw().set_loops(8)
	hits.tween_callback(func() -> void:
		if demon != null:
			demon.modulate = Color(2.0, 1.5, 1.2)
	)
	hits.tween_interval(0.12)
	hits.tween_callback(func() -> void:
		if demon != null:
			demon.modulate = Color(1, 1, 1)
	)
	hits.tween_interval(0.4)
	_play_sound(AudioSynth.make_lightning_sfx(), 1.2)
	_shake(3.0, 4.0)

## 4. Il entre en rage : les rayons s'éteignent, il rugit.
func _demon_rage() -> void:
	for beam in beams:
		_tw().tween_property(beam, "modulate:a", 0.0, 0.3)
	_demon_play("roar")
	demon.modulate = Color(1.5, 0.75, 0.8)
	_shake(9.0, 1.0)
	_play_sound(AudioSynth.make_explosion_sfx(), 0.5)

## Il prend appui, décolle et descend en battant des ailes jusque devant le vitrail, où il reste en l'air.
func _demon_takeoff() -> void:
	_demon_play("jump_ready")
	demon.scale = Vector2(-DEMON_SCALE * 1.15, DEMON_SCALE * 0.85)
	var hover_at := rose_at + Vector2(300, 70)
	var tween := _tw()
	tween.tween_property(demon, "scale", Vector2(-DEMON_SCALE, DEMON_SCALE), 0.2)
	tween.tween_callback(func() -> void:
		_demon_play("hover")
		demon_flying = true
		_fx("puff", CLOSE_ROOF, Color(0.7, 0.75, 0.7))
		_shake(5.0, 0.3)
	)
	tween.tween_property(demon, "position", CLOSE_ROOF + Vector2(60, -24), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(demon, "position", hover_at, 0.86).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_camera_to(Vector2(640, 600), 1.0, 1.3)       # la caméra descend avec lui

## Le coup de poing, l'élan : il recule en armant le bras, la caméra se resserre sur le vitrail.
func _punch_windup() -> void:
	_demon_play("claw_ready")
	var tween := _tw().set_parallel(true)
	tween.tween_property(demon, "position", rose_at + Vector2(400, 20), 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(demon, "rotation", 0.24, 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(demon, "modulate", Color(2.1, 0.8, 0.8), 0.44)
	tween.tween_property(rosace, "modulate", Color(1.6, 1.6, 1.6), 0.44)
	_camera_to(Vector2(700, 628), 1.1, 0.46)
	_shake(3.0, 0.45)

## Le coup part : il fond sur le vitrail, étiré par la vitesse, en laissant des images de lui derrière.
func _punch_lunge() -> void:
	_demon_play("claw_hit")
	demon.scale = Vector2(-DEMON_SCALE * 1.22, DEMON_SCALE * 0.88)
	var tween := _tw().set_parallel(true)
	tween.tween_property(demon, "position", rose_at + Vector2(100, 88), 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(demon, "rotation", -0.2, 0.11)
	var trail := _tw().set_loops(4)
	trail.tween_callback(func() -> void:
		if demon == null:
			return
		var ghost: Sprite2D = demon.duplicate()
		ghost.modulate = Color(1.6, 0.4, 0.5, 0.5)
		world.add_child(ghost)
		world.move_child(ghost, demon.get_index())
		var vanish := _tw()
		vanish.tween_property(ghost, "modulate:a", 0.0, 0.25)
		vanish.tween_callback(ghost.queue_free)
	)
	trail.tween_interval(0.028)

## Morceau de vitrail (la même texture que les vitraux du menu d'équipement), teinté.
func _shard(at: Vector2, color: Color, scale_factor: float) -> Sprite2D:
	var shard := _sprite("res://img/shard.png", at, scale_factor)
	shard.modulate = color.lightened(0.12)
	return shard

## L'impact : tout se fige un instant. Le poing est dans le verre, le vitrail se fêle de part en part,
## la caméra encaisse le coup. Puis il éclate.
func _smash_window() -> void:
	var hit := rose_at + Vector2(26, 8)
	demon_anim = ""                               # arrêt sur image
	demon.frame = 1                               # le bras tendu
	demon.scale = Vector2(-DEMON_SCALE, DEMON_SCALE)
	demon.modulate = Color(1.4, 0.9, 0.9)
	_flash(0.85, 0.14)
	_shake(9.0, 0.13)
	_camera(Vector2(660, 682), 1.3)               # la caméra plonge sur l'impact
	rosace.modulate = Color(2.4, 2.4, 2.4)
	rosace.scale = Vector2(ART * 0.5, ART * 0.5) * 1.07
	var spark := _fx("spark", hit, Color(1, 1, 1))
	if spark != null:
		spark.scale *= 3.0
	for i in 9:                                   # fêlures en étoile, jusqu'au bord du vitrail
		var crack := Line2D.new()
		crack.width = 3.0 if i % 2 == 0 else 2.0
		crack.default_color = Color(1, 1, 1, 0.95)
		crack.z_index = 5
		var angle := i * TAU / 9.0 + randf_range(-0.25, 0.25)
		var edge := rose_at + Vector2.from_angle(angle) * 100.0
		var points := PackedVector2Array([hit])
		for step in [0.3, 0.55, 0.8]:
			points.append(hit.lerp(edge, step) + Vector2(randf_range(-9, 9), randf_range(-9, 9)))
		points.append(edge)
		crack.points = points
		world.add_child(crack)
		cracks.append(crack)
	var tween := _tw()
	tween.tween_interval(0.13)
	tween.tween_callback(_shatter)

## Le vitrail vole en éclats : éclair blanc, onde, les morceaux de verre de couleur jaillissent.
func _shatter() -> void:
	for crack in cracks:
		crack.queue_free()
	cracks.clear()
	_demon_play("claw_hit")
	demon_t = 0.2
	var recoil := _tw().set_parallel(true)        # le contrecoup le repousse
	recoil.tween_property(demon, "position", rose_at + Vector2(190, 96), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	recoil.tween_property(demon, "rotation", 0.0, 0.3)
	recoil.tween_property(demon, "modulate", Color(1.2, 0.9, 0.95), 0.4)
	_flash(1.0, 0.6)
	_shake(20.0, 0.95)
	_play_sound(AudioSynth.make_explosion_sfx(), 0.8, 0.0)
	_camera_to(Vector2(640, 600), 1.0, 0.55)      # et la caméra recule d'un coup
	rosace.texture = load("res://img/intro/rosace_broken.png")
	rosace.modulate = Color(1, 1, 1)
	rosace.scale = Vector2(ART * 0.5, ART * 0.5)
	_fx("explosion", rose_at)
	var ring := _fx("ring_large", rose_at, Color(1.0, 0.95, 0.85))
	if ring != null:
		ring.scale *= 1.6
	for i in 46:
		var color := GemData.gem_color(GemData.ORDER[i % 9])
		var piece: Sprite2D
		var size := randf_range(1.2, 2.0)
		if i % 3 == 0:
			piece = _shard(rose_at, color, size)
			piece.flip_h = i % 2 == 0
		else:
			size = randf_range(2.4, 3.6)
			piece = _sprite("res://img/intro/glass.png", rose_at, size, 6)
			piece.frame = i % 6
			piece.modulate = color.lightened(0.1)
		piece.z_index = 6
		var angle := randf() * TAU
		var target := rose_at + Vector2(cos(angle), sin(angle) * 0.8) * randf_range(260.0, 760.0)
		var tween := _tw()
		tween.tween_property(piece, "position", target, randf_range(0.7, 1.3)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.parallel().tween_property(piece, "rotation", randf_range(-9.0, 9.0), 1.3)
		if i % 5 == 0:                            # quelques-uns foncent vers la caméra
			tween.parallel().tween_property(piece, "scale", Vector2(size, size) * 3.2, 0.9).set_ease(Tween.EASE_IN)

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
	# Les 9 éclats de vitrail (les futures gemmes) sont projetés dans le ciel. Chacun a sa taille
	# (les petits sont loin, les gros tout près) et son inclinaison ; puis ils retombent doucement.
	var sizes := [1.7, 1.0, 2.25, 1.3, 0.8, 1.95, 1.1, 2.45, 1.45]
	var tilts := [-0.5, 0.9, 0.25, -1.2, 2.3, -0.15, 1.5, 0.6, -2.0]
	for i in 9:
		var size: float = sizes[i]
		var gem := _shard(rose_at, GemData.gem_color(GemData.ORDER[i]).darkened(0.22 * (1.0 - (size - 0.8) / 1.65)), 0.4)
		gem.flip_h = i % 3 == 1
		gem.z_index = 3
		var target := Vector2(150.0 + i * 122.0, 130.0 + 60.0 * sin(i * 1.9) + (30.0 if i % 2 else 0.0))
		var spin := 1.0 if i % 2 else -1.0
		var tilt: float = tilts[i]
		var fall_speed := 7.0 + size * 5.0                    # pixels par seconde : les proches tombent plus vite
		var tween := _tw().set_parallel(true)
		tween.tween_property(gem, "position", target, 1.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.tween_property(gem, "rotation", tilt + TAU * spin, 1.5).set_ease(Tween.EASE_OUT)
		tween.tween_property(gem, "scale", Vector2(size, size), 1.2).set_ease(Tween.EASE_OUT)
		var fall := _tw()
		fall.tween_interval(1.5)
		fall.tween_callback(func() -> void:
			var sway := _tw().set_loops(6)                    # ils se balancent en tombant, comme des feuilles
			var rest := tilt + TAU * spin
			sway.tween_property(gem, "rotation", rest + 0.22 * spin, 0.9 + 0.05 * i).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			sway.tween_property(gem, "rotation", rest - 0.22 * spin, 0.9 + 0.05 * i).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			gem.set_meta("sway", sway)
		)
		fall.tween_property(gem, "position:y", target.y + fall_speed * 12.0, 12.0)
		gem.set_meta("fall", fall)
		gem.set_meta("fall_speed", fall_speed)
		gems.append(gem)
	# Le démon s'envole et disparaît.
	_add_demon(rose_at + Vector2(40, -10), DEMON_FAR)
	_demon_play("hover")
	demon_flying = true
	var leave := _tw()
	leave.tween_property(demon, "position", rose_at + Vector2(520, -520), 2.4).set_ease(Tween.EASE_IN)

## Gargouille posée dans la ville : "jumper" (accroupie sur un toit) ou "shooter" (dans la rue).
func _landed_gargoyle(kind: String, at: Vector2, scale_factor: float) -> Sprite2D:
	var g := _sprite("res://img/enemies/%s.png" % kind, at, scale_factor, 6 if kind == "shooter" else 4)
	g.offset = Vector2(0, -17)                    # les pieds sur le point d'appui
	g.modulate = Color(0.6, 0.6, 0.72)
	g.z_index = 2
	_fx("puff", at, Color(0.7, 0.7, 0.8))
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
		_play_sound(AudioSynth.make_stomp_sfx(), randf_range(1.0, 1.35), -7.0)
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
			_fx("puff", perch, Color(0.6, 0.6, 0.7))      # elle retombe : tuiles et poussière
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
		_shake(5.0, 0.3)
		_play_sound(AudioSynth.make_stomp_sfx(), 0.85, -2.0)
		walkers.append(g)
		var patrol := _tw().set_loops(4)
		patrol.tween_callback(func() -> void: g.flip_h = false)
		patrol.tween_property(g, "position", to, 2.2)
		patrol.tween_callback(func() -> void:
			g.set_meta("fire_until", clock + 0.45)
			_fx("explosion", g.position + Vector2(46, -30))
			_play_sound(AudioSynth.make_explosion_sfx(), 1.5, -11.0)       # le jet de feu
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
		var gem_size := gem.scale.x
		var size := 0.95 + gem_size * 0.4                     # même profondeur que l'éclat qu'elle vise
		var wait := 0.3 * i
		var grab_time := 0.9 + i * 0.32
		# L'éclat tombe encore : elles visent l'endroit où il sera quand elles l'atteignent, et l'attrapent au vol.
		var catch_at := gem.position + Vector2(0, float(gem.get_meta("fall_speed")) * (wait + grab_time))
		var escape := Vector2(1500.0 if i % 3 != 0 else -220.0, randf_range(-160.0, 420.0))
		# Un gros éclat est trop lourd pour une seule : elles s'y mettent à deux, une de chaque côté.
		var holds := [Vector2(-15.0, -9.0) * gem_size, Vector2(15.0, -9.0) * gem_size] if gem_size >= 1.9 else [Vector2(0, -8.0) * gem_size]
		for k in holds.size():
			var hold: Vector2 = holds[k]
			var from_left := (i + k) % 2 == 0
			var start := Vector2(-120.0 if from_left else 1400.0, randf_range(-80.0, 200.0))
			var g := _add_gargoyle(start, size, 1.0 if from_left else -1.0, Color(0.72, 0.72, 0.8))
			g.z_index = 4
			var tween := _tw()
			tween.tween_interval(wait)
			tween.tween_property(g, "position", catch_at + hold, grab_time).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
			tween.tween_callback(func() -> void:
				g.scale.x = absf(g.scale.x) * (1.0 if escape.x > g.position.x else -1.0)
				if k > 0:
					return
				for key in ["fall", "sway"]:                   # il ne tombe plus : elles l'emportent
					var old: Tween = gem.get_meta(key, null)
					if old != null and old.is_valid():
						old.kill()
				_fx("spark", gem.position, gem.modulate)
				_play_sound(AudioSynth.make_bite_sfx(), randf_range(0.8, 1.1), -5.0)   # la gueule se referme sur l'éclat
				_tw().tween_property(gem, "position", escape, 1.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			)
			tween.tween_property(g, "position", escape + hold, 1.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

## Dernier éclat de verre du vitrail, sans couleur, qui luit encore.
func _splinter(at: Vector2, scale_factor: float) -> Sprite2D:
	var piece := _sprite("res://img/shard.png", at, scale_factor)
	piece.modulate = Color(1.15, 1.15, 1.1)
	piece.z_index = 6
	return piece

## 7a. Le pont, sous le ciel noir. Travelling le long du parapet : Mentchik s'arrête, les gargouilles filent
## vers la cathédrale. Un dernier éclat de verre tombe du ciel et se plante devant lui : il luit encore.
func _shot_bridge() -> void:
	_cut()
	_background("bridge_dark", 5.0)
	_camera(Vector2(640, 480))
	_tw().tween_property(self, "cam_pos:x", 900.0, 2.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for i in 5:   # des gargouilles s'enfuient vers la cathédrale
		var g := _add_gargoyle(Vector2(420.0 + i * 150.0, 250.0 + i * 34.0), 2.0, 1.0, Color(0.08, 0.08, 0.12))
		_tw().tween_property(g, "position", g.position + Vector2(820.0, -60.0), 2.6)
	_add_hero(Vector2(430, 772), 6.0, "walk")
	hero.modulate = Color(0.72, 0.72, 0.9)
	var walk := _tw()
	walk.tween_property(hero, "position:x", 640.0, 1.5).set_ease(Tween.EASE_OUT)
	walk.tween_callback(_hero_play.bind("idle"))
	var land_at := Vector2(752, 768)
	var piece := _splinter(Vector2(830, 120), 1.0)
	var fall := _tw()
	fall.tween_interval(0.75)
	fall.tween_property(piece, "position", land_at, 1.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.parallel().tween_property(piece, "rotation", TAU * 2.0 + 2.6, 1.1)
	fall.tween_callback(func() -> void:
		_shake(2.0, 0.15)
		var spark := _fx("spark", land_at, Color(1.0, 1.0, 0.85))
		if spark != null:
			spark.scale *= 1.6
		var ray := _add_beam(-90.0, Color(1.0, 1.0, 0.9, 0.0), 420.0, 1.4, land_at)   # un filet de lumière monte de l'éclat
		_tw().tween_property(ray, "modulate:a", 0.4, 0.3)
		var pulse := _tw().set_loops(3)
		pulse.tween_property(piece, "modulate", Color(1.9, 1.9, 1.7), 0.14)
		pulse.tween_property(piece, "modulate", Color(1.1, 1.1, 1.05), 0.14)
	)

## 7b. Contre-plongée, travelling vertical des bottes au chapeau : l'éclat monte jusqu'au bâton,
## qui s'embrase aux neuf couleurs du vitrail et éclaire Mentchik.
func _shot_staff() -> void:
	_cut()
	_background("bridge_dark", 10.0, Vector2(-1500, -900))
	bg.modulate = Color(0.5, 0.5, 0.66)
	_add_hero(Vector2(560, 700), 16.0, "idle")
	hero.modulate = Color(0.5, 0.5, 0.72)
	var tip := hero.position + Vector2(13, -13) * 16.0        # le bout du bâton
	_camera(Vector2(640, 640), 1.5)
	_camera_to(Vector2(690, 470), 1.0, 1.9)
	var piece := _splinter(Vector2(790, 690), 2.4)
	var rise := _tw()
	rise.tween_property(piece, "position", tip, 0.72).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	rise.parallel().tween_property(piece, "rotation", TAU - 0.5, 0.72)
	rise.tween_callback(func() -> void:
		_flash(0.55, 0.5)
		_shake(4.0, 0.35)
		var spark := _fx("spark", tip, Color(1.0, 1.0, 0.8))
		if spark != null:
			spark.scale *= 4.0
		_tw().tween_property(hero, "modulate", Color(1.2, 1.15, 1.02), 0.5)
		_tw().tween_property(bg, "modulate", Color(0.72, 0.7, 0.84), 0.8)
		piece.modulate = Color(1.7, 1.7, 1.5)
		_tw().tween_property(piece, "scale", Vector2(3.1, 3.1), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var halo := Node2D.new()                  # neuf rayons, un par couleur, qui tournent autour du bâton
		halo.position = tip
		world.add_child(halo)
		world.move_child(halo, hero.get_index())
		for i in 9:
			var color := GemData.gem_color(GemData.ORDER[i]).lightened(0.25)
			color.a = 0.75
			var beam := Sprite2D.new()
			beam.texture = load("res://img/intro/beam.png")
			beam.centered = false
			beam.offset = Vector2(0, -5.5)
			beam.rotation = i * TAU / 9.0 - PI * 0.5
			beam.scale = Vector2(0.05, 1.5)
			beam.modulate = color
			halo.add_child(beam)
			var grow := _tw()
			grow.tween_interval(0.05 + i * 0.1)
			grow.tween_property(beam, "scale:x", (300.0 + (i % 3) * 70.0) / 140.0, 0.22).set_ease(Tween.EASE_OUT)
		_tw().tween_property(halo, "rotation", 0.5, 1.6)
	)

## 7c. Il s'élance. Travelling latéral : la caméra court avec lui, le parapet défile, la cathédrale
## glisse lentement au fond, la lumière du bâton laisse une traînée de couleurs.
func _shot_run() -> void:
	_cut()
	_camera(SCREEN * 0.5)
	_background("bridge_dark", 4.5, Vector2(0, -64))          # le fond, loin : il bouge à peine
	bg.modulate = Color(0.85, 0.83, 0.95)
	_tw().tween_property(bg, "position:x", -150.0, 2.05)
	var deck := Sprite2D.new()                                # le pont, tout près : il file
	deck.texture = bg.texture
	deck.centered = false
	deck.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	deck.region_enabled = true
	deck.region_rect = Rect2(0, 127, 640, 53)
	deck.scale = Vector2(ART, ART)
	deck.position = Vector2(0, 127 * ART)
	world.add_child(deck)
	_tw().tween_method(func(x: float) -> void: deck.region_rect = Rect2(x, 127, 640, 53), 0.0, 330.0, 2.05)
	_add_hero(Vector2(-140, 640), 7.0, "walk")
	hero.speed_scale = 1.9
	hero.modulate = Color(1.15, 1.1, 1.0)
	hero.z_index = 3
	var run := _tw()
	run.tween_property(hero, "position:x", 500.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	run.tween_property(hero, "position:x", 660.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var light := Sprite2D.new()                               # l'éclat, au bout du bâton
	light.texture = load("res://img/shard.png")
	light.scale = Vector2(0.2, 0.2)
	light.position = Vector2(13, -13)
	light.rotation = -0.5
	light.modulate = Color(1.7, 1.7, 1.5)
	hero.add_child(light)
	var streaks := _tw().set_loops(34)                        # traînée aux couleurs du vitrail
	streaks.tween_callback(func() -> void:
		if hero == null:
			return
		var streak := ColorRect.new()
		var color := GemData.gem_color(GemData.ORDER[randi() % 9]).lightened(0.35)
		color.a = 0.85
		streak.color = color
		streak.size = Vector2(randf_range(50.0, 110.0), 4.0)
		streak.position = hero.position + Vector2(12, -11) * 7.0 + Vector2(-streak.size.x, randf_range(-14.0, 10.0))
		streak.z_index = 2
		world.add_child(streak)
		var away := _tw().set_parallel(true)
		away.tween_property(streak, "position:x", streak.position.x - 520.0, 0.4)
		away.tween_property(streak, "color:a", 0.0, 0.4)
		away.chain().tween_callback(streak.queue_free)
	)
	streaks.tween_interval(0.06)
	for i in 12:                                              # filets de vitesse
		var line := ColorRect.new()
		line.color = Color(1, 1, 1, 0.22)
		line.size = Vector2(randf_range(120.0, 260.0), 2.0)
		line.position = Vector2(1300.0, randf_range(70.0, 660.0))
		line.z_index = 4
		world.add_child(line)
		var rush := _tw().set_loops(6)
		rush.tween_interval(i * 0.05)
		rush.tween_property(line, "position:x", -300.0, 0.32)
		rush.tween_property(line, "position:x", 1300.0, 0.0)
	var dust := _tw().set_loops(9)                            # la poussière sous ses pas
	dust.tween_interval(0.2)
	dust.tween_callback(func() -> void:
		if hero == null:
			return
		var puff := _fx("puff", hero.position + Vector2(-20, -4), Color(0.75, 0.75, 0.85))
		if puff != null:
			_tw().tween_property(puff, "position:x", puff.position.x - 190.0, 0.3)
	)
	_shake(2.0, 2.0)

## 7d. Au bout du pont il se campe et tire : la caméra suit le trait de lumière jusqu'au vitrail brisé,
## qui lui répond de ses neuf couleurs. La nuit recule un instant. Fondu au noir.
func _shot_answer() -> void:
	_cut()
	_background("bridge_dark")
	_camera(Vector2(540, 420), 1.2)
	_flash(0.45, 0.4)
	_shake(6.0, 0.35)
	_add_hero(Vector2(300, 640), 7.0, "shot")
	hero.speed_scale = 1.6
	hero.modulate = Color(1.15, 1.1, 1.0)
	_fx("puff", hero.position + Vector2(40, -4), Color(0.75, 0.75, 0.85))   # il freine des deux pieds
	var muzzle := hero.position + Vector2(16, -15) * 7.0
	var fire := _tw()
	fire.tween_interval(0.36)
	fire.tween_callback(func() -> void:
		_shake(4.0, 0.2)
		_camera_to(BRIDGE_ROSE, 1.7, 0.84)        # travelling : on suit le trait
		var bolt := _splinter(muzzle, 1.5)        # l'éclat, lancé comme un trait de lumière
		bolt.modulate = Color(1.8, 1.8, 1.6)
		_tw().tween_property(bolt, "rotation", TAU * 3.0, 0.84)
		var tail := _add_beam(rad_to_deg((muzzle - BRIDGE_ROSE).angle()), Color(1.0, 0.97, 0.8, 0.8), 150.0, 1.2, muzzle)
		var fly := _tw()
		fly.tween_property(bolt, "position", BRIDGE_ROSE, 0.84).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fly.parallel().tween_property(tail, "position", BRIDGE_ROSE, 0.84).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fly.tween_callback(func() -> void:
			bolt.queue_free()
			tail.visible = false
			_flash(0.9, 0.8)
			_shake(11.0, 0.7)
			var ring := _fx("ring_large", BRIDGE_ROSE, Color(1.0, 0.97, 0.85))
			if ring != null:
				ring.scale *= 1.3
			_tw().tween_property(bg, "modulate", Color(1.3, 1.22, 1.3), 0.5)
			var halo := Node2D.new()              # le vitrail répond : neuf rayons de couleur dans la nuit
			halo.position = BRIDGE_ROSE
			world.add_child(halo)
			for i in 9:
				var color := GemData.gem_color(GemData.ORDER[i]).lightened(0.25)
				color.a = 0.8
				var beam := Sprite2D.new()
				beam.texture = load("res://img/intro/beam.png")
				beam.centered = false
				beam.offset = Vector2(0, -5.5)
				beam.rotation = i * TAU / 9.0 - PI * 0.5
				beam.scale = Vector2(0.05, 1.3)
				beam.modulate = color
				halo.add_child(beam)
				var grow := _tw()
				grow.tween_interval(i * 0.04)
				grow.tween_property(beam, "scale:x", (330.0 + (i % 2) * 120.0) / 140.0, 0.3).set_ease(Tween.EASE_OUT)
				var pulse := _tw().set_loops(4)
				pulse.tween_property(beam, "modulate:a", 0.45, 0.2 + 0.02 * i)
				pulse.tween_property(beam, "modulate:a", 0.8, 0.2)
			_tw().tween_property(halo, "rotation", 0.35, 1.7)
			_camera_to(Vector2(760, 385), 1.3, 1.6)       # la caméra recule : lui, le pont, la lumière
		)
	)
	_tw().tween_property(fade, "color:a", 1.0, 0.6).set_delay(2.25)

## Gros plan plein écran de Mentchik (img/intro/toon.png ; l'image 3 : bouche bée).
func _toon(parent: Node, frame: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = load("res://img/intro/toon.png")
	sprite.hframes = 5
	sprite.frame = frame
	sprite.position = SCREEN * 0.5
	sprite.scale = Vector2(ART, ART)
	parent.add_child(sprite)
	return sprite

## Carton plein écran par-dessus le plan en cours : fond uni à rayons qui tournent. Se retire seul.
func _insert(duration: float, dark: Color, light: Color) -> Node2D:
	var plate := Node2D.new()
	plate.z_index = 50                            # devant tout le décor, éclats de verre compris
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
	_shake(6.0, 1.8)

## Mentchik voit le vitrail exploser : bouche bée, chapeau qui décolle.
func _insert_hero_shock() -> void:
	var plate := Node2D.new()
	plate.z_index = 50                            # devant tout le décor, éclats de verre compris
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
	if demon != null and is_instance_valid(demon):
		# En l'air il monte et descend à chaque battement d'ailes (2,5 par seconde, comme l'animation).
		demon.offset.y = -Anims.ORIGIN.y + (sin(clock * TAU * 2.5) * 3.0 if demon_flying else 0.0)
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
	prompt.z_index = 102
	add_child(prompt)
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.6)
	veil.position = -BEYOND
	veil.size = SCREEN + BEYOND * 2.0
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
	var was_asking := asking
	asking = false
	prompt.visible = false
	stage.process_mode = Node.PROCESS_MODE_INHERIT
	for tween in tweens:
		if was_asking and tween != null and tween.is_valid():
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
