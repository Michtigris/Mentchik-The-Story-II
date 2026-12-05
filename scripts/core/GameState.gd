extends Node

signal powers_changed
signal progression_changed
signal level_reward_granted(reward_data: Dictionary)
signal stats_changed
## Un vitrail équipé a monté de niveau et son nouveau coût dépasse le budget : il a été retiré.
signal gem_removed_over_budget(power_id: int)

const MAX_LEVEL := 8
const POWER_SLOT_START := 3
const POWER_SLOT_UPGRADED := 3
const POWER_IDS = preload("res://scripts/powers/StainedGlassPower.gd").PowerId
const GemData = preload("res://scripts/core/GemData.gd")
const ALL_POWERS: Array[int] = [
	POWER_IDS.BLUE_VISION,
	POWER_IDS.RED_MIGHT,
	POWER_IDS.GREEN_NATURE,
	POWER_IDS.YELLOW_TIME,
	POWER_IDS.VIOLET_SHADOW,
	POWER_IDS.WHITE_LIGHT,
	POWER_IDS.BLACK_CORRUPTION,
	POWER_IDS.ORANGE_MOBILITY,
	POWER_IDS.TIME
]

# --- Gemmes à niveaux ---
var gem_levels: Dictionary = {}      # id -> niveau (1 à 3)
var gem_choices: Dictionary = {}     # id -> option choisie pour le niveau actuel
var pending_choices: Array[int] = [] # gemmes qui attendent un choix d'option
var bonus_budget := 0                # +1 par succès de niveau
# Butin du semi-boss du niveau en cours : gardé seulement si le niveau est fini (perdu à la mort).
var level_loot_budget := 0           # points de coût provisoires
var level_loot_gem: Dictionary = {}  # vitrail provisoire : {"id", "level", "choice", "unlocked"} d'avant le butin
var dev_session := false             # mode test : rien n'est sauvegardé
var dev_snapshot: Dictionary = {}

var unlocked_powers: Array[int] = []
var equipped_powers: Array[int] = []
var max_power_slots := POWER_SLOT_START

var unlocked_levels: Array[String] = ["niveau_1"]
var completed_levels: Array[String] = []
var current_level_id := "niveau_1"
var fragments_collected := 0
var cathedral_restoration_stage := 0
var total_score := 0
var total_kills := 0
var level_snapshot: Dictionary = {}   # sauvegarde prise au début du niveau en cours (pour le refaire)
var total_deaths := 0
var level_start_health := 3
var dev_infinite_health := false
var dev_damage_multiplier := 1.0
# Recharge du sandevistan, gardée d'un niveau à l'autre (non sauvegardée).
var sandevistan_cooldown_left := 0.0
var sandevistan_cooldown_total := 0.0

const SCORE_PER_ENEMY_KILL := 120
const SCORE_DEATH_PENALTY := 180
const SCORE_TIME_BONUS_MAX := 1400
const SCORE_TIME_BONUS_PER_SECOND := 12

func _ready() -> void:
	SaveSystem.load_game()

func can_equip_more() -> bool:
	return equipped_powers.size() < GemData.MAX_EQUIPPED

func gem_level(power_id: int) -> int:
	return int(gem_levels.get(power_id, 0))

## Option active de la gemme (niveau + choix actuels). {} si non débloquée.
func gem_option(power_id: int) -> Dictionary:
	var lvl := gem_level(power_id)
	if lvl <= 0:
		return {}
	return GemData.option(power_id, lvl, int(gem_choices.get(power_id, 0)))

func gem_cost(power_id: int) -> int:
	return int(gem_option(power_id).get("cost", 0))

func equipped_cost() -> int:
	var total := 0
	for power_id in equipped_powers:
		total += gem_cost(power_id)
	return total

## Budget de coût : +1 par niveau terminé, +1 par succès.
func cost_budget() -> int:
	return completed_levels.size() + bonus_budget + level_loot_budget

## Butin du semi-boss : un point de coût, provisoire jusqu'à la fin du niveau.
func grant_level_loot_budget() -> void:
	level_loot_budget += 1
	progression_changed.emit()
	SaveSystem.save_game()

## Butin du semi-boss : un vitrail (nouveau, ou un niveau de plus), provisoire jusqu'à la fin du niveau.
## `power_id` : le vitrail annoncé par le butin (-1 : tiré ici). Renvoie son id, -1 s'il n'y en a plus à donner.
func grant_level_loot_gem(power_id: int = -1) -> int:
	if not level_loot_gem.is_empty():
		return -1
	if power_id < 0:
		power_id = roll_gem()
	if power_id < 0 or gem_level(power_id) >= GemData.MAX_GEM_LEVEL:
		return -1
	level_loot_gem = {"id": power_id, "level": gem_level(power_id), "choice": int(gem_choices.get(power_id, 0)), "unlocked": unlocked_powers.has(power_id)}
	grant_gem(power_id)
	if not pending_choices.has(power_id):
		auto_equip_power(power_id)
	return power_id

## Niveau terminé : le butin du semi-boss est acquis.
func keep_level_loot() -> void:
	bonus_budget += level_loot_budget
	level_loot_budget = 0
	level_loot_gem = {}

## Mort, niveau quitté ou recommencé : le butin du semi-boss est repris.
func revoke_level_loot() -> void:
	if level_loot_budget == 0 and level_loot_gem.is_empty():
		return
	level_loot_budget = 0
	if not level_loot_gem.is_empty():
		var power_id := int(level_loot_gem.get("id", -1))
		var old_level := int(level_loot_gem.get("level", 0))
		pending_choices.erase(power_id)
		if old_level <= 0:
			gem_levels.erase(power_id)
			gem_choices.erase(power_id)
			equipped_powers.erase(power_id)
			if not bool(level_loot_gem.get("unlocked", false)):
				unlocked_powers.erase(power_id)
		else:
			gem_levels[power_id] = old_level
			gem_choices[power_id] = int(level_loot_gem.get("choice", 0))
		level_loot_gem = {}
	_enforce_budget()
	powers_changed.emit()
	progression_changed.emit()
	SaveSystem.save_game()

## Coût qui reste libre dans le budget.
func free_budget() -> int:
	return cost_budget() - equipped_cost()

## "" si la gemme peut être équipée, sinon la raison du refus.
func equip_block_reason(power_id: int) -> String:
	if not is_power_unlocked(power_id):
		return "Gemme non debloquee"
	if is_power_equipped(power_id):
		return ""
	if not can_equip_more():
		return "3 gemmes maximum"
	if equipped_cost() + gem_cost(power_id) > cost_budget():
		return "Cout trop eleve : %d + %d > budget %d. Retire un vitrail." % [equipped_cost(), gem_cost(power_id), cost_budget()]
	return ""

## Tire une gemme au hasard parmi celles qui ne sont pas au niveau max. -1 si aucune.
func roll_gem() -> int:
	var candidates: Array[int] = []
	for power_id in ALL_POWERS:
		if gem_level(power_id) < GemData.MAX_GEM_LEVEL:
			candidates.append(power_id)
	if candidates.is_empty():
		return -1
	return candidates[randi() % candidates.size()]

## Débloque la gemme (niveau 1) ou la monte d'un niveau.
func grant_gem(power_id: int) -> void:
	if power_id < 0 or gem_level(power_id) >= GemData.MAX_GEM_LEVEL:
		return
	gem_levels[power_id] = gem_level(power_id) + 1
	gem_choices[power_id] = 0
	if not unlocked_powers.has(power_id):
		unlocked_powers.append(power_id)
	if GemData.options(power_id, gem_level(power_id)).size() > 1 and not pending_choices.has(power_id):
		pending_choices.append(power_id)
	# Tant que le choix d'option n'est pas fait, on ne déséquipe rien (le coût n'est pas encore connu).
	var removed: Array[int] = []
	if not pending_choices.has(power_id):
		removed = _enforce_budget(power_id)
	powers_changed.emit()
	progression_changed.emit()
	SaveSystem.save_game()
	for id in removed:
		gem_removed_over_budget.emit(id)

## Choix d'option définitif pour cette partie.
func choose_gem_option(power_id: int, choice: int) -> void:
	gem_choices[power_id] = clampi(choice, 0, maxi(0, GemData.options(power_id, gem_level(power_id)).size() - 1))
	pending_choices.erase(power_id)
	var removed := _enforce_budget(power_id)
	powers_changed.emit()
	progression_changed.emit()
	SaveSystem.save_game()
	for id in removed:
		gem_removed_over_budget.emit(id)

## Si le coût dépasse le budget : retire d'abord `first` (la gemme qui vient de changer), puis les dernières.
## Renvoie les vitraux retirés. Une fois retiré, un vitrail ne se rééquipe que s'il rentre dans le budget.
func _enforce_budget(first: int = -1) -> Array[int]:
	var removed: Array[int] = []
	while not equipped_powers.is_empty() and (equipped_cost() > cost_budget() or equipped_powers.size() > GemData.MAX_EQUIPPED):
		if first != -1 and equipped_powers.has(first):
			equipped_powers.erase(first)
			removed.append(first)
			first = -1
		else:
			removed.append(equipped_powers.pop_back())
	return removed

func is_power_unlocked(power_id: int) -> bool:
	return unlocked_powers.has(power_id)

func is_power_equipped(power_id: int) -> bool:
	return equipped_powers.has(power_id)

func equip_power(power_id: int) -> bool:
	if not is_power_unlocked(power_id):
		return false
	if is_power_equipped(power_id):
		return false
	if equip_block_reason(power_id) != "":
		return false
	equipped_powers.append(power_id)
	powers_changed.emit()
	SaveSystem.save_game()
	return true

## Équipement automatique (vitrail gagné, option choisie) : jamais pour le vitrail noir,
## que le joueur équipe lui-même ; les autres s'équipent s'il reste place et points de coût.
func auto_equip_power(power_id: int) -> bool:
	if not GemData.can_auto_equip(power_id) or is_power_equipped(power_id):
		return false
	return equip_power(power_id)

func unequip_power(power_id: int) -> bool:
	if not is_power_equipped(power_id):
		return false
	equipped_powers.erase(power_id)
	powers_changed.emit()
	SaveSystem.save_game()
	return true

func unlock_power(power_id: int) -> void:
	if unlocked_powers.has(power_id):
		return
	unlocked_powers.append(power_id)
	progression_changed.emit()
	SaveSystem.save_game()

func unlock_level(level_id: String) -> void:
	if unlocked_levels.has(level_id):
		return
	unlocked_levels.append(level_id)
	progression_changed.emit()
	SaveSystem.save_game()

func collect_fragment() -> void:
	fragments_collected += 1
	cathedral_restoration_stage = mini(4, fragments_collected / 2)
	progression_changed.emit()
	SaveSystem.save_game()

func grant_random_new_power() -> int:
	var candidates: Array[int] = []
	for power_id in ALL_POWERS:
		if not unlocked_powers.has(power_id):
			candidates.append(power_id)
	if candidates.is_empty():
		return -1
	var index := randi() % candidates.size()
	var chosen := candidates[index]
	unlock_power(chosen)
	return chosen

func complete_level(level_id: String) -> void:
	if not completed_levels.has(level_id):
		completed_levels.append(level_id)
	var idx := _level_id_to_index(level_id)
	if idx < MAX_LEVEL:
		var next_id := "niveau_%d" % (idx + 1)
		unlock_level(next_id)
		current_level_id = next_id
	SaveSystem.save_game()

func get_next_level_id(from_level_id: String) -> String:
	var idx := _level_id_to_index(from_level_id)
	if idx < MAX_LEVEL:
		return "niveau_%d" % (idx + 1)
	return ""

func _level_id_to_index(level_id: String) -> int:
	var parts := level_id.split("_")
	if parts.size() >= 2:
		return int(parts[1])
	return 1

## gem_id : gemme lâchée par le boss (-2 = tirage ici, -1 = aucune). success : succès du niveau (+1 budget).
func grant_level_completion_rewards(level_id: String, gem_id: int = -2, success: bool = false) -> Dictionary:
	var already_completed := completed_levels.has(level_id)
	var new_power_id := -1
	var auto_equipped := false
	keep_level_loot()
	if not already_completed:
		collect_fragment()
		complete_level(level_id) # d'abord : le budget de coût augmente
		if success:
			bonus_budget += 1
		new_power_id = roll_gem() if gem_id == -2 else gem_id
		if new_power_id != -1:
			grant_gem(new_power_id)
			if not pending_choices.has(new_power_id):
				auto_equipped = auto_equip_power(new_power_id)
	var next_level_id := get_next_level_id(level_id)
	var is_campaign_complete := next_level_id == ""
	var reward_data := {
		"completed_level_id": level_id,
		"next_level_id": next_level_id,
		"is_campaign_complete": is_campaign_complete,
		"new_power_id": new_power_id,
		"gem_level": gem_level(new_power_id) if new_power_id != -1 else 0,
		"needs_choice": pending_choices.has(new_power_id),
		"success": success and not already_completed,
		"auto_equipped": auto_equipped,
		"already_completed": already_completed
	}
	level_reward_granted.emit(reward_data)
	SaveSystem.save_game()
	return reward_data

func get_current_level_index() -> int:
	return _level_id_to_index(current_level_id)

func export_save_data() -> Dictionary:
	return {
		"unlocked_powers": unlocked_powers,
		"equipped_powers": equipped_powers,
		"max_power_slots": max_power_slots,
		"unlocked_levels": unlocked_levels,
		"completed_levels": completed_levels,
		"current_level_id": current_level_id,
		"fragments_collected": fragments_collected,
		"cathedral_restoration_stage": cathedral_restoration_stage,
		"total_score": total_score,
		"total_kills": total_kills,
		"total_deaths": total_deaths,
		"level_start_health": level_start_health,
		"gem_levels": gem_levels,
		"gem_choices": gem_choices,
		"pending_choices": pending_choices,
		"bonus_budget": bonus_budget,
		"level_loot_budget": level_loot_budget,
		"level_loot_gem": level_loot_gem
	}

func import_save_data(data: Dictionary) -> void:
	unlocked_powers = _to_int_array(data.get("unlocked_powers", unlocked_powers))
	equipped_powers = _to_int_array(data.get("equipped_powers", equipped_powers))
	max_power_slots = POWER_SLOT_START
	gem_levels = _to_int_dict(data.get("gem_levels", {}))
	gem_choices = _to_int_dict(data.get("gem_choices", {}))
	pending_choices = _to_int_array(data.get("pending_choices", []))
	bonus_budget = maxi(0, int(data.get("bonus_budget", 0)))
	# Sauvegarde abîmée : on ne garde que les choix qui ont vraiment plusieurs options.
	var valid_pending: Array[int] = []
	for id in pending_choices:
		if GemData.options(id, int(gem_levels.get(id, 0))).size() > 1:
			valid_pending.append(id)
	pending_choices = valid_pending
	# Ancienne sauvegarde (sans niveaux) : chaque gemme débloquée passe niveau 1.
	for power_id in unlocked_powers:
		if not gem_levels.has(power_id):
			gem_levels[power_id] = 1
	unlocked_levels = _to_string_array(data.get("unlocked_levels", unlocked_levels))
	if unlocked_levels.has("vieille_ville"):
		unlocked_levels.erase("vieille_ville")
		unlocked_levels.append("niveau_1")
	completed_levels = _to_string_array(data.get("completed_levels", completed_levels))
	# Un butin de semi-boss resté provisoire (partie quittée en plein niveau) n'est pas gardé.
	level_loot_budget = maxi(0, int(data.get("level_loot_budget", 0)))
	var loot: Variant = data.get("level_loot_gem", {})
	level_loot_gem = (loot as Dictionary).duplicate() if loot is Dictionary else {}
	# Ancienne sauvegarde : le vitrail noir coûte désormais plus cher. Si le total dépasse le budget,
	# c'est lui qui est retiré en premier (les autres vitraux restent équipés).
	_enforce_budget(POWER_IDS.BLACK_CORRUPTION)
	current_level_id = data.get("current_level_id", current_level_id)
	fragments_collected = data.get("fragments_collected", 0)
	cathedral_restoration_stage = data.get("cathedral_restoration_stage", 0)
	total_score = maxi(0, int(data.get("total_score", total_score)))
	total_kills = maxi(0, int(data.get("total_kills", 0)))
	total_deaths = maxi(0, int(data.get("total_deaths", total_deaths)))
	level_start_health = maxi(1, int(data.get("level_start_health", level_start_health)))
	var repaired := ensure_valid_progression()
	revoke_level_loot()                  # tout est chargé : on peut reprendre ce butin (et sauvegarder)
	powers_changed.emit()
	progression_changed.emit()
	stats_changed.emit()
	if repaired:
		SaveSystem.save_game()

func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		for item in value:
			out.append(int(item))
	return out

func _to_int_dict(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for key in value:
			out[int(key)] = int(value[key])
	return out

func _to_string_array(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is Array:
		for item in value:
			out.append(str(item))
	return out


func ensure_valid_progression() -> bool:
	var dirty := false
	var cleaned: Array[String] = []
	for item in unlocked_levels:
		var s := str(item).strip_edges()
		if s != "":
			cleaned.append(s)
	if cleaned.is_empty():
		cleaned.append("niveau_1")
		dirty = true
	if cleaned.size() != unlocked_levels.size():
		dirty = true
	else:
		for i in cleaned.size():
			if str(unlocked_levels[i]) != cleaned[i]:
				dirty = true
				break
	unlocked_levels = cleaned

	var lid := str(current_level_id).strip_edges()
	if lid == "" or not unlocked_levels.has(lid):
		current_level_id = "niveau_1" if unlocked_levels.has("niveau_1") else unlocked_levels[0]
		dirty = true
	return dirty


func reset_for_new_adventure() -> void:
	dev_session = false
	sandevistan_cooldown_left = 0.0
	gem_levels.clear()
	gem_choices.clear()
	pending_choices.clear()
	bonus_budget = 0
	level_loot_budget = 0
	level_loot_gem = {}
	unlocked_powers.clear()
	equipped_powers.clear()
	max_power_slots = POWER_SLOT_START
	unlocked_levels = ["niveau_1"]
	completed_levels.clear()
	current_level_id = "niveau_1"
	fragments_collected = 0
	cathedral_restoration_stage = 0
	total_score = 0
	total_kills = 0
	level_snapshot = {}
	total_deaths = 0
	level_start_health = 3
	clear_dev_combat_modifiers()
	powers_changed.emit()
	progression_changed.emit()
	stats_changed.emit()
	SaveSystem.save_game()

func prepare_dev_vitraux_selection() -> void:
	# Mode test : toutes les gemmes au niveau 3 (option au hasard), gros budget.
	# On garde une copie de la vraie partie : elle est restaurée en quittant le mode test.
	if not dev_session:
		dev_snapshot = export_save_data().duplicate(true)
		dev_session = true
	for power_id in ALL_POWERS:
		if not unlocked_powers.has(power_id):
			unlocked_powers.append(power_id)
		gem_levels[power_id] = GemData.MAX_GEM_LEVEL
		gem_choices[power_id] = randi() % GemData.options(power_id, GemData.MAX_GEM_LEVEL).size()
	pending_choices.clear()
	bonus_budget = maxi(bonus_budget, 99)
	max_power_slots = GemData.MAX_EQUIPPED
	var candidates: Array[int] = []
	for power_id in unlocked_powers:
		if not candidates.has(power_id):
			candidates.append(power_id)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	equipped_powers.clear()
	var target_count := GemData.MAX_EQUIPPED
	for i in range(mini(target_count, candidates.size())):
		equipped_powers.append(candidates[i])
	powers_changed.emit()
	progression_changed.emit()

## Tutoriel des Vitraux : la vraie partie est mise de côté (rien n'est sauvegardé), on repart sans vitrail
## avec un budget de coût fixe. end_sandbox() la remet telle quelle.
func begin_gem_sandbox(budget: int) -> void:
	if not dev_session:
		dev_snapshot = export_save_data().duplicate(true)
		dev_session = true
	gem_levels.clear()
	gem_choices.clear()
	pending_choices.clear()
	unlocked_powers.clear()
	equipped_powers.clear()
	bonus_budget = budget - completed_levels.size()
	powers_changed.emit()
	progression_changed.emit()

func end_sandbox() -> void:
	if dev_session:
		dev_session = false
		import_save_data(dev_snapshot)

func activate_dev_combat_modifiers() -> void:
	dev_infinite_health = true
	dev_damage_multiplier = 2.0

func clear_dev_combat_modifiers() -> void:
	dev_infinite_health = false
	dev_damage_multiplier = 1.0
	if dev_session:
		dev_session = false
		import_save_data(dev_snapshot)

## Réduit la recharge restante du sandevistan d'une part de la recharge TOTALE.
func reduce_sandevistan_cooldown(fraction_of_total: float) -> void:
	sandevistan_cooldown_left = maxf(0.0, sandevistan_cooldown_left - sandevistan_cooldown_total * fraction_of_total)

func get_dev_damage_multiplier() -> float:
	return maxf(1.0, dev_damage_multiplier)

func add_score(points: int) -> void:
	if points == 0:
		return
	total_score = maxi(0, total_score + points)
	stats_changed.emit()
	SaveSystem.save_game()

func register_enemy_kill() -> void:
	total_kills += 1
	add_score(SCORE_PER_ENEMY_KILL)

## Début d'un niveau : on garde l'état de la partie, pour pouvoir refaire le niveau.
func begin_level_snapshot() -> void:
	level_snapshot = export_save_data().duplicate(true)

## Refaire le niveau : la partie revient à l'état d'avant le niveau (gemme, score, morts...). Sans retour.
func restore_level_snapshot() -> bool:
	if level_snapshot.is_empty():
		return false
	import_save_data(level_snapshot.duplicate(true))
	SaveSystem.save_game()
	return true

func register_death() -> void:
	total_deaths += 1
	add_score(-SCORE_DEATH_PENALTY)
	stats_changed.emit()
	SaveSystem.save_game()

func register_level_time_bonus(elapsed_seconds: float) -> void:
	var bonus := maxi(0, SCORE_TIME_BONUS_MAX - int(round(elapsed_seconds * SCORE_TIME_BONUS_PER_SECOND)))
	add_score(bonus)

func get_level_start_health() -> int:
	return maxi(1, level_start_health)

func register_level_completed_health(remaining_health: int) -> void:
	level_start_health = maxi(1, remaining_health) + 1
	SaveSystem.save_game()
