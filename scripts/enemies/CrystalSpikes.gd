extends Node2D
## Piques de cristal (Colosse de Marbre, capacité « Cristaux »).
## Deux zones tirées au hasard dans l'arène, sans chevauchement, avec toujours un endroit sûr.
## Chaque zone : 4 à 7 piques serrées, chacune d'une hauteur tirée au hasard (faible, moyenne, haute).
## Le sol se fend et s'éclaire d'abord (alerte), puis les piques jaillissent, restent un instant et éclatent.
## Sa position est (0, sol) : chaque pique est placée à son x, au niveau du sol.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")

const ZONES := 2
const MIN_SPIKES := 4
const MAX_SPIKES := 7
## Hauteur de chaque taille par rapport à la pique faible (celle de l'ancien cristal) : ×1, ×1,8, ×2,5.
const SIZE_MULT: Array[float] = [1.0, 1.8, 2.5]
## Taille du cristal dans l'image (px de sprite), comme SPIKE_SIZES de tools/make_fx_sprites.py.
const ART_SIZE: Array[Vector2] = [Vector2(11, 24), Vector2(13, 43), Vector2(15, 60)]
const SPACING := 30.0        # écart entre deux piques d'une zone (px à l'écran) : elles se touchent presque
const ZONE_GAP := 70.0       # au moins cet écart entre les deux zones
const SAFE_GAP := 160.0      # au moins un espace libre de cette largeur pour se mettre à l'abri
const WARN_TIME := 1.15      # alerte au sol avant qu'elles sortent
const UP_TIME := 0.8         # temps où elles restent dressées
const RISE_TIME := 0.23      # le temps de sortir du sol (5 images à 22 i/s)
const PLAYER_HALF := Vector2(12, 21)   # demi-taille du joueur (Player.tscn)

var zones: Array = []        # [{"left", "right", "spikes": [{"x", "size"}]}] : voir plan()
var damage := 1
var tint := Color(1, 1, 1)
var age := 0.0
var risen := false
var hit_done := false
var warnings: Array[Node2D] = []
var spikes: Array[Sprite2D] = []

## Hauteur à l'écran d'une pique de cette taille (0 faible, 1 moyenne, 2 haute).
static func spike_height(size: int) -> float:
	var art: Vector2 = ART_SIZE[size]
	return art.y * PixelFx.PIXEL

## Tire les zones : 4 à 7 piques chacune, hauteurs au hasard, placées entre min_x et max_x
## sans se chevaucher, avec au moins un espace libre de SAFE_GAP.
static func plan(rng: RandomNumberGenerator, min_x: float, max_x: float, zone_count: int = ZONES) -> Array:
	var counts: Array[int] = []
	var widths: Array[float] = []
	var total := 0.0
	for i in zone_count:
		var n := rng.randi_range(MIN_SPIKES, MAX_SPIKES)
		counts.append(n)
		widths.append(n * SPACING)
		total += n * SPACING
	var free_space := maxf(0.0, (max_x - min_x) - total)
	# On coupe l'espace libre en zone_count + 1 trous (avant, entre, après les zones).
	var gaps: Array[float] = []
	for attempt in 60:
		var cuts: Array[float] = []
		for i in zone_count:
			cuts.append(rng.randf() * free_space)
		cuts.sort()
		gaps = [cuts[0]]
		for i in range(1, zone_count):
			gaps.append(cuts[i] - cuts[i - 1])
		gaps.append(free_space - cuts[zone_count - 1])
		if _gaps_ok(gaps):
			break
		gaps = []
	if gaps.is_empty():
		# Repli : trous égaux.
		for i in zone_count + 1:
			gaps.append(free_space / float(zone_count + 1))
	var out: Array = []
	var x := min_x
	for i in zone_count:
		x += gaps[i]
		var zone := {"left": x, "right": x + widths[i], "spikes": []}
		for k in counts[i]:
			zone["spikes"].append({"x": x + SPACING * (k + 0.5), "size": rng.randi_range(0, 2)})
		out.append(zone)
		x += widths[i]
	return out

static func _gaps_ok(gaps: Array[float]) -> bool:
	var widest := 0.0
	for i in gaps.size():
		widest = maxf(widest, gaps[i])
		if i > 0 and i < gaps.size() - 1 and gaps[i] < ZONE_GAP:
			return false
	return widest >= SAFE_GAP

func _ready() -> void:
	add_to_group("enemy_projectile")   # mis en pause et nettoyé comme les projectiles
	add_to_group("boss_marker")
	for zone in zones:
		# Marque rouge sous toute la zone, comme les autres attaques du boss…
		var mark := PixelFx.make("warning_medium", Color(0.95, 0.28, 0.22, 0.62))
		var mark_w := PixelFx.size_of("warning_medium").x
		mark.scale.x *= (float(zone["right"]) - float(zone["left"]) + 24.0) / mark_w
		mark.position = Vector2((float(zone["left"]) + float(zone["right"])) * 0.5 - position.x, 0.0)
		mark.z_index = 5
		add_child(mark)
		warnings.append(mark)
		# …et sous chaque pique, le sol se fend et s'éclaire.
		for s in zone["spikes"]:
			var crack := PixelFx.make("crystal_warn", tint)
			crack.position = Vector2(float(s["x"]) - position.x, -PixelFx.size_of("crystal_warn").y * 0.5 + 3.0 * PixelFx.PIXEL)
			crack.z_index = 6
			add_child(crack)
			warnings.append(crack)

func _physics_process(delta: float) -> void:
	age += delta
	if not risen:
		# L'alerte clignote de plus en plus vite.
		var blink := 0.7 + 0.3 * sin(age * (8.0 + age * 10.0))
		for w in warnings:
			w.self_modulate.a = blink
		if age >= WARN_TIME:
			_rise()
		return
	if age >= WARN_TIME + UP_TIME:
		_shatter()
		return
	if not hit_done:
		_check_hit()

func _rise() -> void:
	risen = true
	for w in warnings:
		w.queue_free()
	warnings.clear()
	for zone in zones:
		for s in zone["spikes"]:
			var size := int(s["size"])
			var spike := PixelFx.make("crystal_spike_%d" % size, tint)
			spike.set("free_on_end", false)
			var h: float = PixelFx.size_of("crystal_spike_%d" % size).y
			spike.position = Vector2(float(s["x"]) - position.x, -h * 0.5 + 3.0 * PixelFx.PIXEL)
			spike.z_index = 7 - size    # les petites devant les grandes
			add_child(spike)
			spikes.append(spike)
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("shake_camera"):
		player.shake_camera(5.0, 0.25)
	AudioSynth.play(self, AudioSynth.make_glass_sfx(), 1.25, -7.0)

## La zone de dégâts de chaque pique suit sa hauteur (et grandit pendant qu'elle sort du sol).
func _check_hit() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not player.has_method("take_damage") or not player.is_physics_processing():
		return
	var grow := clampf((age - WARN_TIME) / RISE_TIME, 0.15, 1.0)
	var feet := player.global_position.y + PLAYER_HALF.y
	for zone in zones:
		for s in zone["spikes"]:
			var size := int(s["size"])
			var half_w: float = ART_SIZE[size].x * PixelFx.PIXEL * 0.4
			var top: float = global_position.y - spike_height(size) * 0.9 * grow   # la pointe est fine : on ne compte pas le dernier dixième
			var sx := float(s["x"])
			if absf(player.global_position.x - sx) <= half_w + PLAYER_HALF.x and feet > top:
				_hit(player, sx, zone)
				return

func _hit(player: Node2D, from_x: float, zone: Dictionary) -> void:
	hit_done = true
	var hits_before := int(player.get("damage_taken_count"))
	player.take_damage(damage, from_x)
	if int(player.get("damage_taken_count")) == hits_before:
		return
	# Projeté vers le bord de la zone le plus proche, et en l'air.
	var mid := (float(zone["left"]) + float(zone["right"])) * 0.5
	var side := -1.0 if player.global_position.x < mid else 1.0
	if player.has_method("apply_knockback"):
		player.apply_knockback(side, 380.0, -460.0, 0.3)
	player.set("invulnerability_timer", maxf(float(player.get("invulnerability_timer")), 1.3))

func _shatter() -> void:
	var level := get_parent()
	for spike in spikes:
		if is_instance_valid(spike):
			var burst := PixelFx.spawn(level, "rock_break", spike.global_position, Color(0.7, 0.95, 1.0))
			if burst != null:
				burst.z_index = 7
	AudioSynth.play(level, AudioSynth.make_glass_sfx(), 1.5, -12.0)
	queue_free()
