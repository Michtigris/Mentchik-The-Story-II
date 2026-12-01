extends RefCounted
## Calcul des deltas pendant le sandevistan.
## Le monde tourne à Engine.time_scale ; chaque élément du joueur ne subit
## qu'une part ("share") du ralentissement.

const PLAYER_SHARE := 0.10      # joueur : 10 % de l'effet (70 % -> 7 %)
const COOLDOWN_SHARE := 0.50    # recharges d'attaque : 50 % (70 % -> 35 %)
const PROJECTILE_SHARE := 0.25  # munitions juste tirées : 25 % (70 % -> 17,5 %)
const CAMERA_SHARE := 0.80      # caméra : 80 % de l'effet
const CAMERA_SPEED_RATIO := 1.15  # vitesse max caméra = 115 % de la vitesse de course
const PROJECTILE_GRACE := 0.2   # durée (temps réel) avant de subir le ralenti complet

## Modèles de sandevistan (choix avec la touche M).
## slow = ralentissement du monde, duration / cooldown en secondes.
const MODELS := {
	"militech": {"name": "Militech", "slow": 0.40, "duration": 20.0, "cooldown": 50.0},
	"falcon": {"name": "Falcon", "slow": 0.70, "duration": 10.0, "cooldown": 40.0},
	"david": {"name": "David", "slow": 0.90, "duration": 8.0, "cooldown": 45.0},
}
const MODEL_ORDER := ["militech", "falcon", "david"]
const DEFAULT_MODEL := "falcon"

static func get_model(id: String) -> Dictionary:
	return MODELS.get(id, MODELS[DEFAULT_MODEL])

## Ralentissement actuel (0.7 si le monde tourne à 30 %).
static func slow_amount() -> float:
	return clampf(1.0 - Engine.time_scale, 0.0, 1.0)

## Delta en temps réel, sans aucun ralenti.
static func real_delta(world_delta: float) -> float:
	return world_delta / maxf(Engine.time_scale, 0.001)

## Delta qui ne subit que `share` du ralentissement.
static func share_delta(world_delta: float, share: float) -> float:
	return real_delta(world_delta) * (1.0 - share * slow_amount())

## Multiplicateur de vitesse à appliquer à move_and_slide (qui utilise le delta du monde).
static func share_velocity_factor(share: float) -> float:
	return (1.0 - share * slow_amount()) / maxf(Engine.time_scale, 0.001)

## Delta d'un projectile du joueur selon son âge réel (en secondes).
static func projectile_delta(world_delta: float, age: float) -> float:
	if age < PROJECTILE_GRACE:
		return share_delta(world_delta, PROJECTILE_SHARE)
	return world_delta
