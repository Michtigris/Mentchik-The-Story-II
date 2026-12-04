extends RefCounted
## Données des 9 gemmes : nom, couleur, et pour chaque niveau (1 à 3) les options.
## Niveau 1 = 1 option, niveau 2 = 2 options, niveau 3 = 3 options.
## Chaque option : name, desc, cost, + paramètres lus par PowerManager.

const POWER_IDS = preload("res://scripts/powers/StainedGlassPower.gd").PowerId

const MAX_GEM_LEVEL := 3
const MAX_EQUIPPED := 3

## Vitraux jamais équipés automatiquement (gain, butin, choix d'option) : le joueur les équipe lui-même.
const MANUAL_EQUIP_ONLY := [POWER_IDS.BLACK_CORRUPTION]

const ORDER := [
	POWER_IDS.TIME,
	POWER_IDS.BLUE_VISION,
	POWER_IDS.RED_MIGHT,
	POWER_IDS.ORANGE_MOBILITY,
	POWER_IDS.GREEN_NATURE,
	POWER_IDS.YELLOW_TIME,
	POWER_IDS.VIOLET_SHADOW,
	POWER_IDS.WHITE_LIGHT,
	POWER_IDS.BLACK_CORRUPTION,
]

const GEMS := {
	POWER_IDS.TIME: {
		"name": "Temps", "color": Color(0.25, 0.92, 0.82),
		"levels": [
			[{"name": "Sandevistan", "desc": "Touche U : ralentit le monde de 25 % pendant 5 s (recharge 20 s).", "cost": 1, "slow": 0.25, "duration": 5.0, "cooldown": 20.0}],
			[
				{"name": "Patience", "desc": "Ralenti 20 % pendant 10 s (recharge 30 s).", "cost": 1, "slow": 0.20, "duration": 10.0, "cooldown": 30.0},
				{"name": "Rafale", "desc": "Ralenti 50 % pendant 4 s (recharge 20 s).", "cost": 3, "slow": 0.50, "duration": 4.0, "cooldown": 20.0},
			],
			[
				{"name": "Éternité", "desc": "Ralenti 30 % pendant 15 s (recharge 45 s).", "cost": 2, "slow": 0.30, "duration": 15.0, "cooldown": 45.0},
				{"name": "Falcon", "desc": "Ralenti 60 % pendant 8 s (recharge 32 s).", "cost": 3, "slow": 0.60, "duration": 8.0, "cooldown": 32.0},
				{"name": "Arrêt du temps", "desc": "Ralenti 99 % pendant 3 s (recharge 18 s).", "cost": 4, "slow": 0.99, "duration": 3.0, "cooldown": 18.0},
			],
		],
	},
	POWER_IDS.BLUE_VISION: {
		"name": "Impulsion", "color": Color(1.0, 0.45, 0.78),
		"levels": [
			[{"name": "Impulsion", "desc": "+1 saut en l'air. Révèle les plateformes invisibles.", "cost": 1, "extra_jumps": 1}],
			[
				{"name": "Plume", "desc": "+2 sauts en l'air, chacun 15 % moins haut.", "cost": 1, "extra_jumps": 2, "air_jump_mult": 0.85},
				{"name": "Ressort", "desc": "+1 saut en l'air 40 % plus haut.", "cost": 3, "extra_jumps": 1, "air_jump_mult": 1.4},
			],
			[
				{"name": "Nuage", "desc": "+3 sauts. Maintiens Espace en tombant pour planer.", "cost": 2, "extra_jumps": 3, "air_jump_mult": 0.85, "glide": true},
				{"name": "Fusée", "desc": "+1 saut 60 % plus haut. Onde de choc à l'atterrissage (1 dégât).", "cost": 4, "extra_jumps": 1, "air_jump_mult": 1.6, "landing_shock": true},
				{"name": "Rebond", "desc": "+1 saut. Sauter sur un ennemi le blesse et rend tes sauts.", "cost": 3, "extra_jumps": 1, "bounce_kill": true},
			],
		],
	},
	POWER_IDS.RED_MIGHT: {
		"name": "Réflexion", "color": Color(1.0, 0.3, 0.3),
		"levels": [
			[{"name": "Réflexion", "desc": "Tes tirs renvoient les projectiles ennemis.", "cost": 1, "reflect": true, "reflect_mult": 1}],
			[
				{"name": "Miroir", "desc": "Les projectiles renvoyés blessent les ennemis (x2).", "cost": 3, "reflect": true, "reflect_mult": 2},
				{"name": "Bouclier", "desc": "Bloque automatiquement 1 projectile toutes les 8 s.", "cost": 1, "reflect": true, "reflect_mult": 1, "shield_interval": 8.0},
			],
			[
				{"name": "Miroir+", "desc": "Renvoyés : x2 dégâts et traversent les ennemis.", "cost": 4, "reflect": true, "reflect_mult": 2, "pierce": true},
				{"name": "Bouclier+", "desc": "Bloque automatiquement 1 projectile toutes les 5 s.", "cost": 2, "reflect": true, "reflect_mult": 1, "shield_interval": 5.0},
				{"name": "Riposte", "desc": "Attaquer renvoie les projectiles proches avec x3 dégâts.", "cost": 3, "reflect": true, "reflect_mult": 3, "riposte": true},
			],
		],
	},
	POWER_IDS.ORANGE_MOBILITY: {
		"name": "Tir croisé", "color": Color(1.0, 0.6, 0.2),
		"levels": [
			[{"name": "Tir croisé", "desc": "Tire aussi derrière toi. Dash +35 %, attaque +30 % de recharge.", "cost": 1, "pattern": "cross", "dash_mult": 1.35, "attack_cd_mult": 1.3}],
			[
				{"name": "Éventail", "desc": "3 tirs en éventail devant toi. Attaque +30 % de recharge.", "cost": 3, "pattern": "fan3", "attack_cd_mult": 1.3},
				{"name": "Double", "desc": "2 tirs devant toi, sans malus.", "cost": 1, "pattern": "double"},
			],
			[
				{"name": "Gerbe", "desc": "5 tirs en éventail à courte portée. Attaque +30 % de recharge.", "cost": 3, "pattern": "fan5", "attack_cd_mult": 1.3, "range_mult": 0.6},
				{"name": "Étoile", "desc": "Tirs devant, derrière et en haut. Attaque +20 % de recharge.", "cost": 3, "pattern": "star", "attack_cd_mult": 1.2},
				{"name": "Lance", "desc": "Un tir qui traverse tout, x2 dégâts. Attaque +60 % de recharge.", "cost": 2, "pattern": "lance", "attack_cd_mult": 1.6},
			],
		],
	},
	POWER_IDS.GREEN_NATURE: {
		"name": "Accélération", "color": Color(0.38, 0.95, 0.45),
		"levels": [
			[{"name": "Accélération", "desc": "Course +35 %, recharges -30 %. L : rend 1 cœur (25 s).", "cost": 1, "speed": 1.35, "cd": 0.7}],
			[
				{"name": "Sprint", "desc": "Course +50 %, recharges -15 %. L : soin.", "cost": 2, "speed": 1.5, "cd": 0.85},
				{"name": "Flux", "desc": "Course +15 %, recharges -45 %. L : soin.", "cost": 2, "speed": 1.15, "cd": 0.55},
			],
			[
				{"name": "Éclair", "desc": "Course +70 %, recharges -15 %, mais -1 cœur max. L : soin.", "cost": 2, "speed": 1.7, "cd": 0.85, "max_hp": -1},
				{"name": "Flux+", "desc": "Course +15 %, recharges -60 %. L : soin.", "cost": 3, "speed": 1.15, "cd": 0.4},
				{"name": "Équilibre", "desc": "Course +40 %, recharges -40 %. L : soin.", "cost": 3, "speed": 1.4, "cd": 0.6},
			],
		],
	},
	POWER_IDS.YELLOW_TIME: {
		"name": "Écrasement", "color": Color(1.0, 0.88, 0.3),
		"levels": [
			[{"name": "Écrasement", "desc": "Retomber sur un ennemi : 3 dégâts.", "cost": 1, "stomp_dmg": 3}],
			[
				{"name": "Enclume", "desc": "Écrasement : 5 dégâts.", "cost": 3, "stomp_dmg": 5},
				{"name": "Trampoline", "desc": "3 dégâts et tu rebondis très haut.", "cost": 1, "stomp_dmg": 3, "bounce": 1.3},
			],
			[
				{"name": "Séisme", "desc": "8 dégâts et une onde autour (2 dégâts).", "cost": 4, "stomp_dmg": 8, "quake": true},
				{"name": "Combo", "desc": "Rebonds enchaînés : +1 dégât par rebond.", "cost": 3, "stomp_dmg": 3, "bounce": 1.2, "combo": true},
				{"name": "Météore", "desc": "Bas en l'air : plongée qui fait 3 dégâts en zone.", "cost": 3, "stomp_dmg": 3, "meteor": true},
			],
		],
	},
	POWER_IDS.VIOLET_SHADOW: {
		"name": "Dash", "color": Color(0.72, 0.45, 1.0),
		"levels": [
			[{"name": "Dash", "desc": "Débloque le dash (Shift).", "cost": 1, "charges": 1, "dash_cd": 1.5}],
			[
				{"name": "Fantôme", "desc": "Invincible pendant le dash.", "cost": 3, "charges": 1, "dash_cd": 1.5, "invuln": true},
				{"name": "Double", "desc": "2 dashs d'affilée.", "cost": 2, "charges": 2, "dash_cd": 1.8},
			],
			[
				{"name": "Lame", "desc": "Invincible, et le dash blesse les ennemis traversés.", "cost": 4, "charges": 1, "dash_cd": 1.5, "invuln": true, "blade": true},
				{"name": "Triple", "desc": "3 dashs d'affilée, recharge plus longue.", "cost": 2, "charges": 3, "dash_cd": 2.5},
				{"name": "Blink", "desc": "Téléportation courte, recharge rapide.", "cost": 3, "charges": 1, "dash_cd": 0.8, "blink": true},
			],
		],
	},
	POWER_IDS.WHITE_LIGHT: {
		"name": "Régénération", "color": Color(0.95, 0.95, 1.0),
		"levels": [
			[{"name": "Régénération", "desc": "+1 cœur tous les 2 ennemis tués.", "cost": 1, "kills_per_heal": 2}],
			[
				{"name": "Robuste", "desc": "+1 cœur max. Soin tous les 3 ennemis tués.", "cost": 2, "kills_per_heal": 3, "max_hp": 1},
				{"name": "Surplus", "desc": "Soin tous les 2 tués, peut dépasser le max (+2).", "cost": 2, "kills_per_heal": 2, "overheal": 2},
			],
			[
				{"name": "Colosse", "desc": "+2 cœurs max. Soin tous les 3 ennemis tués.", "cost": 3, "kills_per_heal": 3, "max_hp": 2},
				{"name": "Vampire", "desc": "+1 cœur par ennemi tué, mais -1 cœur max.", "cost": 3, "kills_per_heal": 1, "max_hp": -1},
				{"name": "Phénix", "desc": "Une fois par niveau, tu ressuscites sur place.", "cost": 3, "kills_per_heal": 3, "phoenix": true},
			],
		],
	},
	POWER_IDS.BLACK_CORRUPTION: {
		"name": "Corruption", "color": Color(0.45, 0.4, 0.55),
		"levels": [
			# Le vitrail noir coûte 2 dès le stade 1 ; aucune option ne descend sous ce prix.
			[{"name": "Corruption", "desc": "Dégâts x2, mais 1 cœur.", "cost": 2, "dmg": 2.0, "hearts": 1}],
			[
				{"name": "Abîme", "desc": "Dégâts x3, 1 cœur.", "cost": 3, "dmg": 3.0, "hearts": 1},
				{"name": "Ombre", "desc": "Dégâts x1,5, 2 cœurs.", "cost": 2, "dmg": 1.5, "hearts": 2},
			],
			[
				{"name": "Néant", "desc": "Dégâts x4, 1 cœur.", "cost": 4, "dmg": 4.0, "hearts": 1},
				{"name": "Pacte", "desc": "Dégâts x2, 2 cœurs.", "cost": 2, "dmg": 2.0, "hearts": 2},
				{"name": "Frénésie", "desc": "2 cœurs. +25 % de dégâts par ennemi tué, perdu au premier coup.", "cost": 3, "dmg": 1.5, "hearts": 2, "frenzy": 0.25},
			],
		],
	},
}

static func can_auto_equip(id: int) -> bool:
	return not MANUAL_EQUIP_ONLY.has(id)

static func gem_name(id: int) -> String:
	return String(GEMS.get(id, {}).get("name", "?"))

static func gem_color(id: int) -> Color:
	return GEMS.get(id, {}).get("color", Color.WHITE)

## Options proposées à un niveau donné (1 à 3).
static func options(id: int, level: int) -> Array:
	var levels: Array = GEMS.get(id, {}).get("levels", [])
	if level < 1 or level > levels.size():
		return []
	return levels[level - 1]

## Option active (dictionnaire) pour un niveau et un choix donnés.
static func option(id: int, level: int, choice: int) -> Dictionary:
	var opts := options(id, level)
	if opts.is_empty():
		return {}
	return opts[clampi(choice, 0, opts.size() - 1)]
