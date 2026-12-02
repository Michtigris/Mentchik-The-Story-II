extends RefCounted
## Gestion du temps pendant les sandevistans (joueur et boss).
##
## Plusieurs sandevistans peuvent être actifs en même temps : le monde suit le plus fort.
##   - monde : ralenti du plus fort (ex. joueur 50 %, boss 30 % -> monde ralenti de 50 %)
##   - celui qui a un sandevistan actif est ralenti de :
##         (ralenti du monde - son ralenti) + 10 % de son ralenti
##     ex. le boss à 30 % dans un monde à 50 % : 20 % + 3 % = 23 %
##         le joueur à 50 % dans un monde à 50 % : 0 % + 5 % = 5 %
##   - ceux qui n'en ont pas subissent tout le ralenti du monde.

const PLAYER_SHARE := 0.10      # utilisateur : 10 % de son propre effet (70 % -> 7 %)
const COOLDOWN_SHARE := 0.50    # recharges d'attaque : 50 % (70 % -> 35 %)
const PROJECTILE_SHARE := 0.25  # munitions juste tirées : 25 % (70 % -> 17,5 %)
const CAMERA_SHARE := 0.90      # caméra : 90 % de l'effet
const CAMERA_SPEED_RATIO := 1.15  # vitesse max caméra = 115 % de la vitesse de course
const PROJECTILE_GRACE := 0.2   # durée (temps réel) avant de subir le ralenti complet

## Sandevistans actifs : qui ("player", "boss") -> ralenti demandé (0.5 = monde à 50 %).
static var slows: Dictionary = {}

static func set_slow(who: String, amount: float) -> void:
	slows[who] = clampf(amount, 0.0, 0.99)
	_apply()

static func clear_slow(who: String) -> void:
	slows.erase(who)
	_apply()

## Le monde suit le sandevistan le plus fort.
static func _apply() -> void:
	var strongest := 0.0
	for who in slows:
		strongest = maxf(strongest, float(slows[who]))
	Engine.time_scale = 1.0 - strongest

## Ralenti du sandevistan de `who` (0 s'il n'en a pas d'actif).
static func own_slow(who: String) -> float:
	return float(slows.get(who, 0.0))

## Ralentissement actuel du monde (0.7 si le monde tourne à 30 %).
static func slow_amount() -> float:
	return clampf(1.0 - Engine.time_scale, 0.0, 1.0)

## Delta en temps réel, sans aucun ralenti.
static func real_delta(world_delta: float) -> float:
	return world_delta / maxf(Engine.time_scale, 0.001)

## Vitesse de `who` par rapport au temps réel (1 = pas ralenti).
## `share` = part de son propre ralenti qu'il subit quand même.
static func user_factor(who: String, share: float) -> float:
	var world := slow_amount()
	var own := minf(own_slow(who), world)
	return 1.0 - ((world - own) + share * own)

## Delta vécu par `who`.
static func user_delta(world_delta: float, who: String, share: float) -> float:
	return real_delta(world_delta) * user_factor(who, share)

## Multiplicateur de vitesse à appliquer à move_and_slide (qui utilise le delta du monde).
static func user_velocity_factor(who: String, share: float) -> float:
	return user_factor(who, share) / maxf(Engine.time_scale, 0.001)

## Delta d'un projectile du joueur selon son âge réel (en secondes).
static func projectile_delta(world_delta: float, age: float) -> float:
	if age < PROJECTILE_GRACE:
		return user_delta(world_delta, "player", PROJECTILE_SHARE)
	return world_delta
