extends Node2D
## Sort de protection : au sol, [S] (ou la croix tactile vers le bas) tenu = une bulle qui pare les coups.
## Elle bloque 3 attaques en tout ; les charges restantes sont gardées quand on relâche,
## et elles reviennent toutes d'un coup 15 s après la première charge dépensée.
## Pendant le sort, Mentchik reste planté (il incante).
## Après chaque coup paré, la bulle se reforme pendant 0,4 s : les coups qui arrivent alors passent.

const PixelFx = preload("res://scripts/fx/PixelFx.gd")

signal blocked                  # un coup vient d'être paré
const MAX_CHARGES := 3
const REGEN_TIME := 15.0        # toutes les charges reviennent d'un coup
const BLOCK_COOLDOWN := 0.4     # après un coup paré, la bulle ne pare plus rien pendant ce temps
const RADIUS := 34.0
const P := 3.0                  # un « pixel » du dessin

var charges := MAX_CHARGES
var regen_timer := 0.0          # temps avant la recharge complète (compte dès qu'une charge manque)
var up := false                 # la bulle est levée
var cooldown := 0.0             # temps avant que la bulle pare de nouveau
var last_block_frame := -1      # un même coup qui touche deux fois dans la même image ne coûte qu'une charge
var age := 0.0
var flash := 0.0                # éclat d'un coup paré
var wait_release := false       # apparition du joueur : la bulle attend que S soit relâché

var player   # le joueur (PlayerController), parent du sort

func _ready() -> void:
	player = get_parent()
	z_index = 2

## Appelé à chaque image physique par le joueur (temps des recharges).
func tick(cd_delta: float, delta: float) -> void:
	age += delta
	cooldown = maxf(0.0, cooldown - delta)
	flash = maxf(0.0, flash - delta * 3.0)
	if charges < MAX_CHARGES:
		regen_timer -= cd_delta
		if regen_timer <= 0.0:
			charges = MAX_CHARGES
			regen_timer = 0.0
			if player != null:
				PixelFx.spawn(player.get_parent(), "ring_small", player.global_position, Color(0.6, 0.85, 1.0))
	var was_up := up
	up = _wants_up()
	if up and not was_up and player != null:
		PixelFx.spawn(player.get_parent(), "puff", player.global_position + Vector2(0, 14.0), Color(0.7, 0.9, 1.0))
	queue_redraw()

func _wants_up() -> bool:
	if player == null or charges <= 0:
		return false
	var held := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	if wait_release:
		if held or float(player.get("spawn_lock")) > 0.0:
			return false                    # apparition : S tenu d'avant ne compte pas, il faut le relâcher
		wait_release = false
	if player.locked_actions.has("guard") or player.is_dashing or not player.is_on_floor():
		return false
	return held

## Mort du joueur : les 3 charges reviennent tout de suite, plus de recharge en cours.
func reset_charges() -> void:
	charges = MAX_CHARGES
	regen_timer = 0.0
	cooldown = 0.0
	flash = 0.0
	up = false
	queue_redraw()

## Un coup arrive : la bulle le pare s'il lui reste une charge. Renvoie vrai si le coup est arrêté.
func try_block() -> bool:
	if not up:
		return false
	if last_block_frame == Engine.get_physics_frames():
		return true                         # le même coup, au même instant
	if cooldown > 0.0:
		return false                        # la bulle se reforme : le coup passe
	charges -= 1
	if charges == MAX_CHARGES - 1:
		regen_timer = REGEN_TIME            # la recharge part à la première charge dépensée
	cooldown = BLOCK_COOLDOWN
	last_block_frame = Engine.get_physics_frames()
	flash = 1.0
	PixelFx.spawn(player.get_parent(), "ring_small", player.global_position, Color(0.6, 0.85, 1.0))
	PixelFx.spawn(player.get_parent(), "spark", player.global_position + Vector2(0, -6.0), Color(0.75, 0.95, 1.0))
	if charges <= 0:
		up = false
	queue_redraw()
	blocked.emit()
	return true

func _draw() -> void:
	if not up and flash <= 0.0:
		return
	var a := 1.0 if up else flash
	var pulse := 0.85 + 0.15 * sin(age * 7.0)
	# Pendant le délai, la bulle est pâle et son bord se reforme du bas vers le haut.
	var ready_part := 1.0 - cooldown / BLOCK_COOLDOWN
	var fill := 0.35 if cooldown > 0.0 else 1.0
	var c := Color(0.55, 0.85, 1.0, 0.22 * a * pulse * fill + 0.25 * flash)
	# Bulle en pixels : un disque plein pâle, puis son bord en carrés.
	var r := RADIUS
	var y := -r
	while y <= r:
		var half := sqrt(maxf(0.0, r * r - y * y))
		var x0 := roundf(-half / P) * P
		draw_rect(Rect2(x0, y - 4.0, -x0 * 2.0, P), c)
		var edge := 0.75 * a
		if cooldown > 0.0 and (r - y) / (2.0 * r) > ready_part:
			edge *= 0.2                     # partie du bord pas encore reformée
		draw_rect(Rect2(x0 - P, y - 4.0, P, P), Color(0.8, 0.95, 1.0, edge))
		draw_rect(Rect2(-x0, y - 4.0, P, P), Color(0.8, 0.95, 1.0, edge))
		y += P
	# Charges restantes : trois losanges au-dessus de la tête.
	for i in MAX_CHARGES:
		var cx := (i - 1) * 12.0
		var col := Color(0.75, 0.95, 1.0, a) if i < charges else Color(0.2, 0.25, 0.35, 0.6 * a)
		var cy := -r - 16.0
		draw_rect(Rect2(cx - P, cy - P, 2.0 * P, 2.0 * P), col)
		draw_rect(Rect2(cx - P * 0.5, cy - 2.0 * P, P, 4.0 * P), col)
		draw_rect(Rect2(cx - 2.0 * P, cy - P * 0.5, 4.0 * P, P), col)
