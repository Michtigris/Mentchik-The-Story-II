extends Node2D
## Gros rocher qui rebondit sur le pont (gemme d'Écrasement du boss).
## Sa position est au niveau du sol ; on passe dessous quand il est en l'air, ou on le saute au rebond.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const GroundWave = preload("res://scripts/enemies/GroundWave.gd")

var direction := 1.0
var speed := 300.0
var damage := 1
var min_x := -100000.0
var max_x := 100000.0
var age := 0.0
var hit_done := false
var sprite: Sprite2D
const BOUNCE_HEIGHT := 120.0
const BOUNCE_TIME := 0.72
const RADIUS := 34.0

func _ready() -> void:
	add_to_group("enemy_projectile")
	add_to_group("boss_wave")
	sprite = Sprite2D.new()
	sprite.texture = load("res://img/fx/boulder.png")
	sprite.scale = Vector2(PixelFx.PIXEL, PixelFx.PIXEL)
	sprite.z_index = 18
	add_child(sprite)

func _physics_process(delta: float) -> void:
	age += delta
	position.x += direction * speed * delta
	var phase := fmod(age, BOUNCE_TIME) / BOUNCE_TIME
	var height := sin(phase * PI) * BOUNCE_HEIGHT
	sprite.position.y = -RADIUS - height
	sprite.rotation += direction * 7.0 * delta
	if fmod(age, BOUNCE_TIME) < delta and age > delta:   # il touche le sol : poussière
		var dust := PixelFx.spawn(get_parent(), "impact_small", global_position, Color(0.9, 0.86, 0.78, 0.8))
		if dust != null:
			dust.position.y -= PixelFx.size_of("impact_small").y * 0.5
	# Hors de l'arène, ou au bord de la surface où il roule (une dalle, un trou) : il se brise.
	if global_position.x < min_x or global_position.x > max_x or not GroundWave.has_ground_under(self, global_position + Vector2(direction * RADIUS * 0.6, 0.0)):
		var burst := PixelFx.spawn(get_parent(), "rock_break", global_position)
		if burst != null:
			burst.position.y -= PixelFx.size_of("rock_break").y * 0.5
		queue_free()
		return
	if hit_done:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not player.has_method("take_damage"):
		return
	var center := global_position + Vector2(0, -RADIUS - height)
	if player.global_position.distance_to(center) <= RADIUS + 16.0:
		hit_done = true
		var hits_before := int(player.get("damage_taken_count"))
		player.take_damage(damage, global_position.x - direction * 10.0)
		if int(player.get("damage_taken_count")) != hits_before and player.has_method("apply_knockback"):
			player.apply_knockback(direction, 560.0, -340.0, 0.32)
			player.set("invulnerability_timer", maxf(float(player.get("invulnerability_timer")), 1.3))
