class_name PowerManager
extends Node
## Lit les gemmes équipées et expose leurs effets (selon niveau + option choisie).

signal powers_refreshed
const POWER_IDS = preload("res://scripts/powers/StainedGlassPower.gd").PowerId

var active_powers: Dictionary = {}

func _ready() -> void:
	GameState.powers_changed.connect(_refresh_active_powers)
	_refresh_active_powers()

func _refresh_active_powers() -> void:
	active_powers.clear()
	for power_id in GameState.equipped_powers:
		active_powers[power_id] = true
	powers_refreshed.emit()

func has_power(power_id: int) -> bool:
	return active_powers.has(power_id)

## Option active d'une gemme équipée ({} si non équipée).
func opt(power_id: int) -> Dictionary:
	if not has_power(power_id):
		return {}
	return GameState.gem_option(power_id)

# --- Temps (sandevistan) ---
func time_option() -> Dictionary:
	return opt(POWER_IDS.TIME)

# --- Impulsion (rose) ---
func blue_extra_jump_count() -> int:
	return int(opt(POWER_IDS.BLUE_VISION).get("extra_jumps", 0))

func air_jump_multiplier() -> float:
	return float(opt(POWER_IDS.BLUE_VISION).get("air_jump_mult", 1.0))

func can_glide() -> bool:
	return bool(opt(POWER_IDS.BLUE_VISION).get("glide", false))

func has_landing_shock() -> bool:
	return bool(opt(POWER_IDS.BLUE_VISION).get("landing_shock", false))

func has_bounce_kill() -> bool:
	return bool(opt(POWER_IDS.BLUE_VISION).get("bounce_kill", false))

func blue_reveals_hidden() -> bool:
	return has_power(POWER_IDS.BLUE_VISION)

# --- Réflexion (rouge) ---
func red_reflection_enabled() -> bool:
	return has_power(POWER_IDS.RED_MIGHT)

func reflect_damage() -> int:
	var mult := int(opt(POWER_IDS.RED_MIGHT).get("reflect_mult", 1))
	return mult if mult >= 2 else 0

func reflect_pierces() -> bool:
	return bool(opt(POWER_IDS.RED_MIGHT).get("pierce", false))

func shield_interval() -> float:
	return float(opt(POWER_IDS.RED_MIGHT).get("shield_interval", 0.0))

func has_riposte() -> bool:
	return bool(opt(POWER_IDS.RED_MIGHT).get("riposte", false))

# --- Tir croisé (orange) ---
func shot_pattern() -> String:
	return String(opt(POWER_IDS.ORANGE_MOBILITY).get("pattern", ""))

func shot_range_multiplier() -> float:
	return float(opt(POWER_IDS.ORANGE_MOBILITY).get("range_mult", 1.0))

func orange_dash_speed_multiplier() -> float:
	return float(opt(POWER_IDS.ORANGE_MOBILITY).get("dash_mult", 1.0))

func orange_attack_cooldown_multiplier() -> float:
	return float(opt(POWER_IDS.ORANGE_MOBILITY).get("attack_cd_mult", 1.0))

## Tir arrière pour l'onde et la grenade (motifs « croisé » et « étoile »).
func fires_backward() -> bool:
	return shot_pattern() in ["cross", "star"]

# --- Accélération (verte) ---
func green_speed_multiplier() -> float:
	return float(opt(POWER_IDS.GREEN_NATURE).get("speed", 1.0))

func green_cooldown_multiplier() -> float:
	return float(opt(POWER_IDS.GREEN_NATURE).get("cd", 1.0))

# --- Écrasement (jaune) ---
func yellow_stomp_enabled() -> bool:
	return has_power(POWER_IDS.YELLOW_TIME)

func stomp_option() -> Dictionary:
	return opt(POWER_IDS.YELLOW_TIME)

## Ancien crochet « temps jaune » lu par les ennemis : toujours 1.
func yellow_time_scale() -> float:
	return 1.0

# --- Dash (violette) ---
func can_dash_ability() -> bool:
	return has_power(POWER_IDS.VIOLET_SHADOW)

func dash_option() -> Dictionary:
	return opt(POWER_IDS.VIOLET_SHADOW)

# --- Régénération (blanche) ---
func white_heal_kill_threshold() -> int:
	return int(opt(POWER_IDS.WHITE_LIGHT).get("kills_per_heal", 0))

func white_overheal() -> int:
	return int(opt(POWER_IDS.WHITE_LIGHT).get("overheal", 0))

func has_phoenix() -> bool:
	return bool(opt(POWER_IDS.WHITE_LIGHT).get("phoenix", false))

# --- Corruption (noire) ---
func black_corruption_attack_bonus() -> float:
	return float(opt(POWER_IDS.BLACK_CORRUPTION).get("dmg", 1.0))

func black_forced_one_heart() -> bool:
	return has_power(POWER_IDS.BLACK_CORRUPTION)

## Nombre de cœurs max imposé par la Corruption (0 = pas de limite).
func black_heart_cap() -> int:
	return int(opt(POWER_IDS.BLACK_CORRUPTION).get("hearts", 0))

func frenzy_step() -> float:
	return float(opt(POWER_IDS.BLACK_CORRUPTION).get("frenzy", 0.0))

# --- Cœurs max ---
## Bonus / malus de cœurs max des gemmes (Accélération « Éclair », Régénération…).
func max_health_bonus() -> int:
	return int(opt(POWER_IDS.GREEN_NATURE).get("max_hp", 0)) + int(opt(POWER_IDS.WHITE_LIGHT).get("max_hp", 0))
