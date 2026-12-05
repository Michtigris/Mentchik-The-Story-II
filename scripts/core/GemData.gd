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
			[{"name": "Sandevistan", "desc": "[O] : ralentit le monde de 25 % pendant 5 s, toi presque pas. Recharge 20 s.", "cost": 1, "slow": 0.25, "duration": 5.0, "cooldown": 20.0}],
			[
				{"name": "Patience", "desc": "[O] : ralentit le monde de 20 % pendant 10 s. Recharge 30 s.", "cost": 1, "slow": 0.20, "duration": 10.0, "cooldown": 30.0},
				{"name": "Rafale", "desc": "[O] : ralentit le monde de 50 % pendant 4 s. Recharge 20 s.", "cost": 3, "slow": 0.50, "duration": 4.0, "cooldown": 20.0},
			],
			[
				{"name": "Éternité", "desc": "[O] : ralentit le monde de 30 % pendant 15 s. Recharge 45 s.", "cost": 2, "slow": 0.30, "duration": 15.0, "cooldown": 45.0},
				{"name": "Falcon", "desc": "[O] : ralentit le monde de 60 % pendant 8 s. Recharge 32 s.", "cost": 3, "slow": 0.60, "duration": 8.0, "cooldown": 32.0},
				{"name": "Arrêt du temps", "desc": "[O] : le monde presque figé (ralenti 99 %) pendant 3 s. Recharge 18 s.", "cost": 4, "slow": 0.99, "duration": 3.0, "cooldown": 18.0},
			],
		],
	},
	POWER_IDS.BLUE_VISION: {
		"name": "Impulsion", "color": Color(1.0, 0.45, 0.78),
		"levels": [
			[{"name": "Impulsion", "desc": "+1 saut en l'air.", "cost": 1, "extra_jumps": 1}],
			[
				{"name": "Plume", "desc": "+2 sauts en l'air, 15 % moins hauts.", "cost": 1, "extra_jumps": 2, "air_jump_mult": 0.85},
				{"name": "Ressort", "desc": "+1 saut en l'air, 40 % plus haut.", "cost": 3, "extra_jumps": 1, "air_jump_mult": 1.4},
			],
			[
				{"name": "Nuage", "desc": "+3 sauts en l'air, 15 % moins hauts. Garde [ESPACE] en tombant pour planer.", "cost": 2, "extra_jumps": 3, "air_jump_mult": 0.85, "glide": true},
				{"name": "Fusée", "desc": "+1 saut en l'air, 60 % plus haut. Après un saut en l'air, l'atterrissage fait 1 dégât autour de toi.", "cost": 4, "extra_jumps": 1, "air_jump_mult": 1.6, "landing_shock": true},
				{"name": "Rebond", "desc": "+1 saut en l'air. Retomber sur un ennemi lui fait 1 dégât (plus avec Écrasement) et te rend tous tes sauts.", "cost": 3, "extra_jumps": 1, "bounce_kill": true},
			],
		],
	},
	POWER_IDS.RED_MIGHT: {
		"name": "Réflexion", "color": Color(1.0, 0.3, 0.3),
		"levels": [
			[{"name": "Réflexion", "desc": "Tes tirs [L] et ton onde [M] renvoient les projectiles ennemis, sans les rendre dangereux pour les ennemis.", "cost": 1, "reflect": true, "reflect_mult": 1}],
			[
				{"name": "Miroir", "desc": "Comme Réflexion, mais un projectile renvoyé par ton tir [L] fait 2 dégâts aux ennemis.", "cost": 3, "reflect": true, "reflect_mult": 2},
				{"name": "Bouclier", "desc": "Tes tirs renvoient les projectiles. En plus, un bouclier bloque 1 projectile toutes les 8 s et le renvoie (1 dégât).", "cost": 1, "reflect": true, "reflect_mult": 1, "shield_interval": 8.0},
			],
			[
				{"name": "Miroir+", "desc": "Un projectile renvoyé par ton tir [L] fait 2 dégâts et traverse les ennemis.", "cost": 4, "reflect": true, "reflect_mult": 2, "pierce": true},
				{"name": "Bouclier+", "desc": "Tes tirs renvoient les projectiles. En plus, un bouclier bloque 1 projectile toutes les 5 s et le renvoie (1 dégât).", "cost": 2, "reflect": true, "reflect_mult": 1, "shield_interval": 5.0},
				{"name": "Riposte", "desc": "Chaque tir [L] renvoie aussi les projectiles proches de toi. Tout projectile renvoyé par tes tirs fait 3 dégâts.", "cost": 3, "reflect": true, "reflect_mult": 3, "riposte": true},
			],
		],
	},
	POWER_IDS.ORANGE_MOBILITY: {
		"name": "Tir croisé", "color": Color(1.0, 0.6, 0.2),
		"levels": [
			[{"name": "Tir croisé", "desc": "Tes tirs, ondes et grenades partent aussi derrière toi. Dash 35 % plus rapide. Recharge des attaques +30 %.", "cost": 1, "pattern": "cross", "dash_mult": 1.35, "attack_cd_mult": 1.3}],
			[
				{"name": "Éventail", "desc": "Ton tir [L] part en 3, en éventail devant toi. Recharge des attaques +30 %.", "cost": 3, "pattern": "fan3", "attack_cd_mult": 1.3},
				{"name": "Double", "desc": "Ton tir [L] part en 2, côte à côte. Pas de malus.", "cost": 1, "pattern": "double"},
			],
			[
				{"name": "Gerbe", "desc": "Ton tir [L] part en 5, en éventail, mais va moins loin (60 %). Recharge des attaques +30 %.", "cost": 3, "pattern": "fan5", "attack_cd_mult": 1.3, "range_mult": 0.6},
				{"name": "Étoile", "desc": "Ton tir [L] part devant, derrière et vers le haut ; ondes et grenades aussi derrière toi. Recharge des attaques +20 %.", "cost": 3, "pattern": "star", "attack_cd_mult": 1.2},
				{"name": "Lance", "desc": "Un seul tir, plus rapide, qui traverse les ennemis et fait 2x dégâts. Recharge des attaques +60 %.", "cost": 2, "pattern": "lance", "attack_cd_mult": 1.6},
			],
		],
	},
	POWER_IDS.GREEN_NATURE: {
		"name": "Accélération", "color": Color(0.38, 0.95, 0.45),
		"levels": [
			[{"name": "Accélération", "desc": "Course +35 %. Toutes tes recharges -30 % (attaques, dash, soin). [P] : rend 1 cœur (recharge 25 s).", "cost": 1, "speed": 1.35, "cd": 0.7}],
			[
				{"name": "Sprint", "desc": "Course +50 %. Recharges -15 %. [P] : rend 1 cœur.", "cost": 2, "speed": 1.5, "cd": 0.85},
				{"name": "Flux", "desc": "Course +15 %. Recharges -45 %. [P] : rend 1 cœur.", "cost": 2, "speed": 1.15, "cd": 0.55},
			],
			[
				{"name": "Éclair", "desc": "Course +70 %. Recharges -15 %, mais -1 cœur max. [P] : rend 1 cœur.", "cost": 2, "speed": 1.7, "cd": 0.85, "max_hp": -1},
				{"name": "Flux+", "desc": "Course +15 %. Recharges -60 %. [P] : rend 1 cœur.", "cost": 3, "speed": 1.15, "cd": 0.4},
				{"name": "Équilibre", "desc": "Course +40 %. Recharges -40 %. [P] : rend 1 cœur.", "cost": 3, "speed": 1.4, "cd": 0.6},
			],
		],
	},
	POWER_IDS.YELLOW_TIME: {
		"name": "Écrasement", "color": Color(1.0, 0.88, 0.3),
		"levels": [
			[{"name": "Écrasement", "desc": "Retomber sur un ennemi lui fait 3 dégâts et te fait rebondir. Une fois toutes les 2 s.", "cost": 1, "stomp_dmg": 3}],
			[
				{"name": "Enclume", "desc": "Retomber sur un ennemi lui fait 5 dégâts. Une fois toutes les 2 s.", "cost": 3, "stomp_dmg": 5},
				{"name": "Trampoline", "desc": "Retomber sur un ennemi lui fait 3 dégâts, et tu rebondis plus haut qu'un saut. Une fois toutes les 2 s.", "cost": 1, "stomp_dmg": 3, "bounce": 1.3},
			],
			[
				{"name": "Séisme", "desc": "Retomber sur un ennemi lui fait 8 dégâts, et 2 dégâts aux ennemis autour. Une fois toutes les 2 s.", "cost": 4, "stomp_dmg": 8, "quake": true},
				{"name": "Combo", "desc": "Écrasements à la chaîne : 3 dégâts, +1 par rebond enchaîné sans toucher le sol.", "cost": 3, "stomp_dmg": 3, "bounce": 1.2, "combo": true},
				{"name": "Météore", "desc": "En l'air, [S] ou [BAS] : tu plonges. À l'atterrissage, 3 dégâts autour de toi. Écraser un ennemi : 3 dégâts.", "cost": 3, "stomp_dmg": 3, "meteor": true},
			],
		],
	},
	POWER_IDS.VIOLET_SHADOW: {
		"name": "Dash", "color": Color(0.72, 0.45, 1.0),
		"levels": [
			[{"name": "Dash", "desc": "[MAJ] : dash, une petite ruée droit devant. Recharge 1,5 s.", "cost": 1, "charges": 1, "dash_cd": 1.5}],
			[
				{"name": "Fantôme", "desc": "Dash qui te rend invincible : tu traverses les ennemis. Recharge 1,5 s.", "cost": 3, "charges": 1, "dash_cd": 1.5, "invuln": true},
				{"name": "Double", "desc": "2 dashs d'affilée. Recharge 1,8 s.", "cost": 2, "charges": 2, "dash_cd": 1.8},
			],
			[
				{"name": "Lame", "desc": "Dash invincible qui fait 1 dégât aux ennemis traversés. Recharge 1,5 s.", "cost": 4, "charges": 1, "dash_cd": 1.5, "invuln": true, "blade": true},
				{"name": "Triple", "desc": "3 dashs d'affilée. Recharge 2,5 s.", "cost": 2, "charges": 3, "dash_cd": 2.5},
				{"name": "Blink", "desc": "[MAJ] : téléportation courte vers l'avant (un mur l'arrête). Recharge 0,8 s.", "cost": 3, "charges": 1, "dash_cd": 0.8, "blink": true},
			],
		],
	},
	POWER_IDS.WHITE_LIGHT: {
		"name": "Régénération", "color": Color(0.95, 0.95, 1.0),
		"levels": [
			[{"name": "Régénération", "desc": "Tous les 2 ennemis tués, tu regagnes 1 cœur.", "cost": 1, "kills_per_heal": 2}],
			[
				{"name": "Robuste", "desc": "+1 cœur max. Tous les 3 ennemis tués, tu regagnes 1 cœur.", "cost": 2, "kills_per_heal": 3, "max_hp": 1},
				{"name": "Surplus", "desc": "Tous les 2 ennemis tués, 1 cœur, même au-delà du max (jusqu'à +2).", "cost": 2, "kills_per_heal": 2, "overheal": 2},
			],
			[
				{"name": "Colosse", "desc": "+2 cœurs max. Tous les 3 ennemis tués, tu regagnes 1 cœur.", "cost": 3, "kills_per_heal": 3, "max_hp": 2},
				{"name": "Vampire", "desc": "Chaque ennemi tué rend 1 cœur, mais -1 cœur max.", "cost": 3, "kills_per_heal": 1, "max_hp": -1},
				{"name": "Phénix", "desc": "Une fois par niveau, au lieu de mourir tu restes debout avec 2 cœurs. 1 cœur tous les 3 tués.", "cost": 3, "kills_per_heal": 3, "phoenix": true},
			],
		],
	},
	POWER_IDS.BLACK_CORRUPTION: {
		"name": "Corruption", "color": Color(0.45, 0.4, 0.55),
		"levels": [
			# Le vitrail noir coûte 2 dès le stade 1 ; aucune option ne descend sous ce prix.
			[{"name": "Corruption", "desc": "Tous tes dégâts x2, mais 1 seul cœur max.", "cost": 2, "dmg": 2.0, "hearts": 1}],
			[
				{"name": "Abîme", "desc": "Tous tes dégâts x3, mais 1 seul cœur max.", "cost": 3, "dmg": 3.0, "hearts": 1},
				{"name": "Ombre", "desc": "Tous tes dégâts x1,5, mais 2 cœurs max.", "cost": 2, "dmg": 1.5, "hearts": 2},
			],
			[
				{"name": "Néant", "desc": "Tous tes dégâts x4, mais 1 seul cœur max.", "cost": 4, "dmg": 4.0, "hearts": 1},
				{"name": "Pacte", "desc": "Tous tes dégâts x2, mais 2 cœurs max.", "cost": 2, "dmg": 2.0, "hearts": 2},
				{"name": "Frénésie", "desc": "Dégâts x1,5, 2 cœurs max. +25 % de dégâts par ennemi tué (8 fois max), perdu dès que tu es touché.", "cost": 3, "dmg": 1.5, "hearts": 2, "frenzy": 0.25},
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
