extends Node2D

signal request_next_level(next_level_id: String)
signal request_replay
signal request_menu
const LevelRecapUI = preload("res://scripts/ui/LevelRecapUI.gd")
const UIThemeBuilder = preload("res://scripts/ui/UITheme.gd")
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")

@onready var hint_label: Label = $UILayer/Hint
@onready var hud_panel: Panel = $UILayer/HudPanel
@onready var hp_text_label: Label = $UILayer/HudPanel/HudMargin/HudVBox/HpText
@onready var hp_bar_fill: ColorRect = $UILayer/HudPanel/HudMargin/HudVBox/HpBarBg/HpBarFill
@onready var progress_text_label: Label = $UILayer/HudPanel/HudMargin/HudVBox/ProgressText
@onready var owned_list_label: Label = $UILayer/OwnedPanel/OwnedMargin/OwnedVBox/OwnedList
@onready var victory_panel: Panel = $UILayer/VictoryPanel
@onready var victory_title_label: Label = $UILayer/VictoryPanel/VBox/Title
@onready var victory_label: Label = $UILayer/VictoryPanel/VBox/VictoryText

var player_ref: Node2D
var time_accum := 0.0
var level_index := 1
var level_id := "niveau_1"
var level_completed := false
var transition_timer := 0.0
var pending_next_level_id := ""
var frozen_nodes: Array[Node] = []
var ui_theme: Theme
var intro_timer := 0.0
var level_number_label: Label

var ranged_enemy_scene := preload("res://scenes/enemies/RangedEnemy.tscn")
var ranged_kiter_scene := preload("res://scenes/enemies/RangedEnemyKiter.tscn")
var jumper_enemy_scene := preload("res://scenes/enemies/JumperEnemy.tscn")
var shadow_enemy_scene := preload("res://scenes/enemies/ShadowEnemy.tscn")
var miniboss_scene := preload("res://scenes/enemies/MiniBoss.tscn")
const MiniBossScript = preload("res://scripts/enemies/MiniBoss.gd")
var breakable_wall_scene := preload("res://scenes/interactables/BreakableWall.tscn")
var fragment_scene := preload("res://scenes/interactables/FragmentPickup.tscn")
var boss_boz_scene := preload("res://scenes/enemies/BossBOZ.tscn")
const BossColossus = preload("res://scripts/enemies/BossColossus.gd")
const PixelFx = preload("res://scripts/fx/PixelFx.gd")
const StoneGolem = preload("res://scripts/companions/StoneGolem.gd")

# --- Semi-boss du milieu du niveau (le Gardien), son butin, le golem ---
const GUARDIAN_ROOM := 760.0          # le tronçon dégagé où il attend, au milieu du couloir
const LOOT_BONUSES := ["heart", "attack", "speed", "golem"]
const LOOT_TEXT := {
	"cost": "+1 POINT DE COUT", "heart": "+1 COEUR", "attack": "+1 ATTAQUE",
	"speed": "VITESSE D'ATTAQUE x2", "golem": "GOLEM DE PIERRE", "gem": "VITRAIL",
}
const LOOT_COLOR := {
	"cost": Color(1.0, 0.85, 0.4), "heart": Color(1.0, 0.45, 0.5), "attack": Color(1.0, 0.55, 0.3),
	"speed": Color(0.75, 1.0, 0.55), "golem": Color(0.9, 0.82, 0.66), "gem": Color(1, 1, 1),
}
var miniboss_ref: Node2D
var guardian_kind := "roulant"        # quel Gardien (MiniBoss.KINDS) : tiré au sort à chaque couloir
var miniboss_x := 0.0                 # où il apparaît (repère sur la barre de progression)
var loot_pickup: Node2D               # son butin, tant qu'il n'est pas ramassé
var loot_gem_id := -1                 # le vitrail annoncé par ce butin
var loot_forced := ""                 # tests : impose le butin
var golem_ref: Node2D
var bonus_label: Label
var progress_guardian: TextureRect

const LEVEL_EXTRA := 1000.0      # le couloir a été allongé d'autant (il faisait 3 260 px) ; l'arène a reculé avec lui
# --- Arène du boss de fin de niveau ---
const ARENA_LEFT := 3920.0 + LEVEL_EXTRA       # bord gauche de l'arène (= bord de l'écran quand la caméra est en butée)
const ARENA_RIGHT := 5140.0 + LEVEL_EXTRA
const ARENA_TRIGGER_X := 4180.0 + LEVEL_EXTRA  # le combat démarre quand le joueur passe ici : les vantaux claquent derrière lui
const FORECOURT := 330.0         # devant la salle du boss : un parvis vide, avec le sceau qui ouvre le portail
const BossHall = preload("res://scripts/levels/BossHall.gd")
const TouchControlsScript = preload("res://scripts/ui/TouchControls.gd")
const BossArena = preload("res://scripts/levels/BossArena.gd")
const BOSS_SPAWN_X := 4930.0 + LEVEL_EXTRA
var arena_nodes: Array[Node] = []     # dalles, pièges et décor de l'arène du boss en cours
var arena_gem := -99
var boss_ref: Node2D
var boss_gems: Dictionary = {}
var boss_gems_rolled := false
var arena_active := false
var arena_wall: StaticBody2D
var boss_hall: Node2D               # le bâtiment du boss : façade, portail, vantaux
var boss_bar_root: Control
var boss_bar_fill: ColorRect
var pending_gem_id := -2         # gemme lâchée par le boss (-2 : tirage à la récompense)
var level_start_deaths := 0
var hud_stat_labels: Dictionary = {}
var level_start_score := 0
var level_enemy_count := 0         # ennemis apparus dans le niveau : la référence du score pour les étoiles
var level_start_kills := 0
const FAST_TIME := 190.0           # succès « Rapide » : niveau fini en moins de 3 min 10

# --- Barre de progression (haut de l'écran) ---
const PROGRESS_WIDTH := 420.0
var progress_root: Control
var progress_fill: ColorRect
var progress_player: TextureRect
var progress_boss: TextureRect
const BOSS_BAR_WIDTH := 520.0

const BACK_TEXTURE = preload("res://img/back.png")
const GROUND_TEXTURE = preload("res://img/sol.png")
const GemData = preload("res://scripts/core/GemData.gd")
const GemChoiceUI = preload("res://scripts/ui/GemChoiceUI.gd")
const PLATFORM_TEXTURE = preload("res://img/plateforme.png")
const FRAGILE_TEXTURE = preload("res://img/plateforme_fragile.png")
const PEDESTAL_TEXTURE = preload("res://img/socle.png")
## Le second pont (niveaux 5 a 8) : ardoise gris-bleu, arches brisees. Meme gabarit que le premier.
const SLATE_FROM_LEVEL := 5
const BRIDGE_STYLES := [
	{"ground": GROUND_TEXTURE, "slab": PLATFORM_TEXTURE, "fragile": FRAGILE_TEXTURE, "pedestal": PEDESTAL_TEXTURE,
		"vent": preload("res://img/trou.png")},
	{"ground": preload("res://img/sol_2.png"), "slab": preload("res://img/plateforme_2.png"), "fragile": preload("res://img/plateforme_fragile_2.png"),
		"pedestal": preload("res://img/socle_2.png"), "vent": preload("res://img/trou_2.png")},
]
const FlameVent = preload("res://scripts/traps/FlameVent.gd")
const FallingPlatform = preload("res://scripts/traps/FallingPlatform.gd")
const TiltPlatform = preload("res://scripts/traps/TiltPlatform.gd")
const LEVEL_LENGTH := 5000.0 + LEVEL_EXTRA
const PEDESTAL_DEPTH := 34.0      # de la ligne du sol au bord avant du tablier du pont
const SLAB_DEPTH := 5              # profondeur visible du dessus d'une dalle flottante, en pixels du décor
const SLAB_DROP := 6.0            # la face avant d'une dalle descend d'autant : on marche sur son dessus, pas sur son arête
const WALL_TOP_OFFSET := 16.0     # le dessin d'un muret remonte d'autant : sa collision dépasse son nœud de 10 px, et on marche un peu en avant du milieu du dessus, comme sur le tablier
const StoneWallArt = preload("res://scripts/fx/StoneWallArt.gd")
const PEDESTAL_BACK := 30.0       # de la ligne du sol au pied du parapet, au fond du tablier
const BG_PARALLAX_Y_OFFSET := -103.0
## Echelle des tuiles sol.png (plus grand que viewport/3).
const GROUND_SPRITE_VIEWPORT_FRACTION := 0.44
var bg_sprites: Array[Sprite2D] = []
var ground_sprites: Array[Sprite2D] = []
var bg_layer: Node2D
var ground_layer: Node2D
var bg_tile_width := 0.0
var ground_tile_width := 0.0
var bg_built := false
var camera_ref: Camera2D
var locked_camera_y := 0.0
var viewport_half_y := 360.0
var parallax_anchor_ready := false
var parallax_anchor_screen := Vector2.ZERO
var parallax_anchor_layer := Vector2.ZERO
var enemy_spawn_defs: Array[Dictionary] = []
var danger_vignette: ColorRect
var vignette_top: ColorRect
var vignette_bottom: ColorRect
var vignette_left: ColorRect
var vignette_right: ColorRect
var bridge_nodes: Array[CanvasItem] = []
## Le couloir avant l'arène est retiré au sort à chaque mort (fixe pendant les tests automatiques).
var procedural := not OS.has_environment("MENTCHIK_TEST")
var corridor_nodes: Array[Node] = []     # tout ce que le couloir a posé : à libérer avant de le refaire
var corridor_seed := 0
# Deux morts en moins de 5 s : on propose de recommencer le niveau (maintenir R pendant 1,2 s).
const RESTART_WINDOW_MS := 5000
const RESTART_HOLD := 1.2
var last_death_ms := -1000000
var restart_prompt: RestartPrompt
var restart_hold := 0.0
var restart_until_ms := 0
var restart_tick_ms := 0
var restart_key_forced := false     # tests : comme si R etait maintenu

## Touche R dans un carré, la jauge fait le tour et se remplit tant qu'on maintient.
class RestartPrompt extends Control:
	const SIDE := 44.0
	const RING := 5.0
	var fill := 0.0
	var font: Font = preload("res://fonts/PressStart2P-Regular.ttf")
	var text_font: Font = preload("res://fonts/NotoSans-Regular.ttf")
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var total := SIDE + 2.0 * (RING + 3.0)
		var o := RING + 3.0
		var inner := Rect2(Vector2(o, o), Vector2(SIDE, SIDE))
		draw_rect(inner, Color(0.1, 0.1, 0.14, 0.75))
		draw_rect(inner, Color(0.9, 0.9, 0.95, 0.9), false, 1.0)
		var h := RING * 0.5
		var a := h
		var b := total - h
		var mid := total * 0.5
		var path := [Vector2(mid, a), Vector2(b, a), Vector2(b, b), Vector2(a, b), Vector2(a, a), Vector2(mid, a)]
		draw_polyline(PackedVector2Array(path), Color(0, 0, 0, 0.5), RING)
		if fill > 0.0:                                        # portion de la jauge, dans le sens horaire
			var lengths: Array = []
			var whole := 0.0
			for i in path.size() - 1:
				lengths.append(path[i].distance_to(path[i + 1]))
				whole += lengths[i]
			var left := whole * clampf(fill, 0.0, 1.0)
			var part := PackedVector2Array([path[0]])
			for i in lengths.size():
				if left >= lengths[i]:
					part.append(path[i + 1])
					left -= lengths[i]
				else:
					part.append(path[i].lerp(path[i + 1], left / lengths[i]))
					break
			if part.size() >= 2:
				draw_polyline(part, Color(1.0, 0.82, 0.3), RING)
		var ts := font.get_string_size("R", HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
		draw_string(font, Vector2(mid - ts.x * 0.5, mid + 9.0), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1))
		var pos := Vector2(total + 12.0, mid + 8.0)
		draw_string_outline(text_font, pos, "Recommencer", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(0.02, 0.02, 0.06))
		draw_string(text_font, pos, "Recommencer", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1))
var enemy_upgrade_stacks := {
	"health": 0,
	"move_speed": 0,
	"attack_speed": 0,
	"extra_projectile": 0,
	"double_shot": 0
}
var owned_shard_texture: Texture2D
var owned_shard_container: HFlowContainer
var gem_status_labels: Dictionary = {}   # id de gemme -> Label du HUD
var power_shard_colors := {
	GameState.POWER_IDS.BLUE_VISION: Color(0.45, 0.75, 1.0, 1.0),
	GameState.POWER_IDS.RED_MIGHT: Color(1.0, 0.35, 0.35, 1.0),
	GameState.POWER_IDS.ORANGE_MOBILITY: Color(1.0, 0.62, 0.24, 1.0),
	GameState.POWER_IDS.GREEN_NATURE: Color(0.38, 0.95, 0.45, 1.0),
	GameState.POWER_IDS.YELLOW_TIME: Color(1.0, 0.9, 0.35, 1.0),
	GameState.POWER_IDS.VIOLET_SHADOW: Color(0.75, 0.5, 1.0, 1.0),
	GameState.POWER_IDS.WHITE_LIGHT: Color(1.0, 1.0, 1.0, 1.0),
	GameState.POWER_IDS.BLACK_CORRUPTION: Color(0.45, 0.45, 0.55, 1.0)
}
var heart_texture: Texture2D
var heart_icons: Array[TextureRect] = []
var heart_row: HBoxContainer
var final_boss_spawned := false
var final_boss_defeated := false
var final_fragment_spawned := false
var death_message_timer := 0.0

var power_names := {
	GameState.POWER_IDS.BLUE_VISION: "Bleu",
	GameState.POWER_IDS.RED_MIGHT: "Rouge",
	GameState.POWER_IDS.GREEN_NATURE: "Vert",
	GameState.POWER_IDS.YELLOW_TIME: "Jaune",
	GameState.POWER_IDS.VIOLET_SHADOW: "Violet",
	GameState.POWER_IDS.WHITE_LIGHT: "Blanc",
	GameState.POWER_IDS.BLACK_CORRUPTION: "Noir",
	GameState.POWER_IDS.ORANGE_MOBILITY: "Orange"
}

var level_names := {
	1: "La Vieille Ville",
	2: "Les Remparts",
	3: "Les Catacombes",
	4: "Le Cloitre",
	5: "Les Combles",
	6: "Le Labyrinthe",
	7: "Le Sanctuaire",
	8: "La Fleche"
}

func _ready() -> void:
	victory_panel.visible = false
	hud_panel.visible = true
	ui_theme = UIThemeBuilder.build_theme()
	var transparent_hud_style := UIThemeBuilder.build_hud_panel_style()
	transparent_hud_style.bg_color = Color(0, 0, 0, 0)
	transparent_hud_style.border_color = Color(0, 0, 0, 0)
	transparent_hud_style.shadow_color = Color(0, 0, 0, 0)
	transparent_hud_style.border_width_left = 0
	transparent_hud_style.border_width_top = 0
	transparent_hud_style.border_width_right = 0
	transparent_hud_style.border_width_bottom = 0
	hud_panel.add_theme_stylebox_override("panel", transparent_hud_style)
	hud_panel.theme = ui_theme
	$UILayer/OwnedPanel.add_theme_stylebox_override("panel", transparent_hud_style)
	$UILayer/OwnedPanel.theme = ui_theme
	victory_panel.add_theme_stylebox_override("panel", UIThemeBuilder.build_victory_panel_style())
	victory_panel.theme = ui_theme
	GameState.powers_changed.connect(_update_owned_vitraux)
	GameState.progression_changed.connect(_update_owned_vitraux)
	_setup_owned_shard_ui()
	if has_node("UILayer/OwnedPanel/OwnedMargin/OwnedVBox/OwnedTitle"):
		$UILayer/OwnedPanel/OwnedMargin/OwnedVBox/OwnedTitle.visible = false
	_update_owned_vitraux()
	_prepare_bg_layers()
	_prepare_danger_overlays()
	_setup_heart_hud()
	if has_node("UILayer/HudPanel/HudMargin/HudVBox/HpBarBg"):
		$UILayer/HudPanel/HudMargin/HudVBox/HpBarBg.visible = false
	progress_text_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	hp_text_label.visible = false   # texte vide : il gardait sa hauteur au-dessus des cœurs
	if has_node("Ground/GroundVisual"):
		$Ground/GroundVisual.visible = false

func setup_for_player(player: Node2D, requested_level_index: int = 1) -> void:
	player_ref = player
	level_index = clampi(requested_level_index, 1, GameState.MAX_LEVEL)
	level_id = "niveau_%d" % level_index
	ground_sprites.clear()
	bg_sprites.clear()
	enemy_spawn_defs.clear()
	bridge_nodes.clear()
	final_boss_spawned = false
	final_boss_defeated = false
	final_fragment_spawned = false
	boss_gems_rolled = false
	arena_nodes.clear()
	arena_gem = -99
	arena_active = false
	if is_inside_tree():
		get_tree().call_group("music_director", "boss_music", false)
	pending_gem_id = -2
	level_start_deaths = GameState.total_deaths
	level_start_score = GameState.total_score
	level_start_kills = GameState.total_kills
	GameState.begin_level_snapshot()
	enemy_upgrade_stacks = _compute_enemy_upgrade_stacks(level_index)

	if not player.has_node("Camera2D"):
		return
	var camera: Camera2D = player.get_node("Camera2D")
	camera_ref = camera
	camera.enabled = true
	camera.limit_left = -120
	camera.limit_top = 0
	camera.limit_right = int(LEVEL_LENGTH) + 200
	camera.limit_bottom = 720
	locked_camera_y = camera.global_position.y
	parallax_anchor_ready = false

	_build_bg_tiles()
	_apply_level_visual_intensity()
	_build_fixed_level_layout()
	_show_level_intro()
	if player_ref != null and player_ref.has_signal("respawned"):
		player_ref.respawned.connect(_on_player_respawned)
	_build_progress_bar()
	# Un choix d'option de gemme est resté en attente (partie quittée) : on le propose.
	if not GameState.pending_choices.is_empty():
		add_child.call_deferred(GemChoiceUI.new())

func _process(delta: float) -> void:
	time_accum += delta
	_update_restart_prompt()
	if camera_ref != null and camera_ref.zoom.y <= 1.01:   # rapprochée (téléphone) : le joueur la fait suivre
		camera_ref.global_position.y = locked_camera_y
	_update_bg_parallax()
	_place_owned_panel()

	if intro_timer > 0.0:
		intro_timer -= delta
		if intro_timer <= 0.0:
			hint_label.text = ""
	if death_message_timer > 0.0:
		death_message_timer -= delta
		hint_label.text = "VOUS ETES MORT !"
		hint_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.2, 1.0))

	if level_number_label != null:
		level_number_label.modulate.a = maxf(0.0, level_number_label.modulate.a - delta * 0.15)

	if level_completed and transition_timer > 0.0:
		transition_timer -= delta
		if transition_timer <= 0.0 and pending_next_level_id != "":
			request_next_level.emit(pending_next_level_id)

	if player_ref == null or not is_instance_valid(player_ref):
		return
	if boss_hall != null:
		boss_hall.tick(player_ref, delta)
	_update_boss_arena()
	_update_progress_bar()
	_refresh_gem_status()
	var hp: int = int(player_ref.get("current_health"))
	var max_hp: int = int(player_ref.get("max_health"))
	if intro_timer <= 0.0 and death_message_timer <= 0.0:
		hint_label.text = "" # les touches ne sont plus affichées : la barre de progression prend la place
	_update_hud(hp, max_hp)

func _build_fixed_level_layout() -> void:
	# Le sol physique suit la longueur du niveau : de x = -100 jusqu'à 500 px après la fin.
	var ground_shape := $Ground/CollisionShape2D.shape as RectangleShape2D
	if ground_shape != null:
		ground_shape.size.x = LEVEL_LENGTH + 600.0
		$Ground.position.x = LEVEL_LENGTH * 0.5 + 200.0
	var floor_top := float($Ground.global_position.y) - 40.0
	_add_boundary_wall(-100.0)
	_add_boundary_wall(LEVEL_LENGTH + 160.0)
	# Plateformes au-dessus du joueur debout (tete ~ floor_top - 62), pas au niveau pieds/tete : Y plus petit = plus haut.
	# La salle du boss : un bâtiment fermé, au bout du pont. Dedans, rien au sol (le boss et ses gargouilles
	# circulent d'un bout à l'autre) ; les dalles et le décor dépendent du boss tiré (_build_arena).
	var px_scale := get_viewport_rect().size.y * GROUND_SPRITE_VIEWPORT_FRACTION / maxf(1.0, float(GROUND_TEXTURE.get_height()))
	boss_hall = BossHall.new()
	add_child(boss_hall)
	boss_hall.setup(ARENA_LEFT, LEVEL_LENGTH + 700.0, floor_top, px_scale, bridge_style(), _stone_tint())

	_build_corridor(floor_top, randi())
	_respawn_all_enemies()

	if level_index >= GameState.MAX_LEVEL:
		_spawn_final_boss()

func _add_platform(pos: Vector2, width: float) -> void:
	var platform := StaticBody2D.new()
	platform.position = pos
	platform.add_to_group("platform")   # le boss passe à travers
	var shape := RectangleShape2D.new()
	shape.size = Vector2(width, 20.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.one_way_collision = true      # on la traverse par-dessous et par les côtés, on se pose dessus
	collision.one_way_collision_margin = 16.0   # sinon une chute rapide passe au travers
	platform.add_child(collision)
	# Dalle de pierre (img/plateforme.png, palette du pont), même taille de pixel que le sol.
	var px_scale := get_viewport_rect().size.y * GROUND_SPRITE_VIEWPORT_FRACTION / maxf(1.0, float(GROUND_TEXTURE.get_height()))
	var visual := NinePatchRect.new()
	visual.texture = _stone("slab")
	visual.patch_margin_left = 8
	visual.patch_margin_right = 8
	visual.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE
	visual.size = Vector2(width / px_scale, float(PLATFORM_TEXTURE.get_height()))
	visual.scale = Vector2(px_scale, px_scale)
	visual.position = Vector2(-width * 0.5, -10.0 + SLAB_DROP)
	visual.z_index = -3                   # sous les personnages : ils se tiennent sur son dessus
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.modulate = _stone_tint()
	_add_slab_shadow(visual)
	platform.add_child(visual)
	bridge_nodes.append(visual)
	add_child(platform)

## Dessin d'une dalle (NinePatch à la taille de pixel du décor), posé sur un corps de largeur `width`.
func _make_slab(width: float, texture: Texture2D) -> NinePatchRect:
	var px_scale := get_viewport_rect().size.y * GROUND_SPRITE_VIEWPORT_FRACTION / maxf(1.0, float(GROUND_TEXTURE.get_height()))
	var visual := NinePatchRect.new()
	visual.texture = texture
	visual.patch_margin_left = 8
	visual.patch_margin_right = 8
	visual.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE
	visual.size = Vector2(width / px_scale, float(texture.get_height()))
	visual.scale = Vector2(px_scale, px_scale)
	visual.position = Vector2(-width * 0.5, -10.0 + SLAB_DROP)
	visual.z_index = -3                   # sous les personnages : ils se tiennent sur son dessus
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.modulate = _stone_tint()
	_add_slab_shadow(visual)
	return visual

## Ombre portée sous une dalle : elle la détache du parapet et du tablier, qui ont la même pierre.
func _add_slab_shadow(slab: NinePatchRect) -> void:
	for data in [[1.0, 3.0, 0.5], [2.0, 2.0, 0.28], [3.0, 1.0, 0.14]]:      # décalage, épaisseur, opacité (en pixels du décor)
		var shadow := ColorRect.new()
		shadow.color = Color(0.03, 0.03, 0.06, data[2])
		shadow.position = Vector2(data[0], slab.size.y - 1.0 + (data[0] - 1.0) * 1.5)
		shadow.size = Vector2(slab.size.x - data[0] * 2.0, data[1])
		shadow.show_behind_parent = true
		shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slab.add_child(shadow)
	# Le dessus et le flanc, derrière la face avant : la dalle a une épaisseur, comme les murets et les caisses.
	var top := TextureRect.new()
	top.texture = StoneWallArt.slab_top(roundi(slab.size.x), roundi(slab.size.y), SLAB_DEPTH, bridge_style())
	top.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	top.position = Vector2(0.0, -SLAB_DEPTH)
	top.show_behind_parent = true
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slab.add_child(top)

## Muret de pierre maçonné, posé au sol : un bloc plein, en travers du tablier. On saute dessus ou par-dessus, les ennemis à pied
## sont arrêtés. `solid` faux : simple colonne de décor (elle porte une dalle), on passe devant.
func _add_pedestal(x: float, width: float, height: float, floor_top: float, solid: bool = true) -> void:
	var px_scale := get_viewport_rect().size.y * GROUND_SPRITE_VIEWPORT_FRACTION / maxf(1.0, float(GROUND_TEXTURE.get_height()))
	var body := StaticBody2D.new()
	body.position = Vector2(x, floor_top - height)
	body.add_to_group("platform")   # le boss passe à travers
	if solid:
		body.add_to_group("shot_blocker")   # les tirs s'écrasent dessus
		var shape := RectangleShape2D.new()
		shape.size = Vector2(width - 8.0, height + 10.0)      # du dessus jusqu'au sol
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.position = Vector2(0.0, (height - 10.0) * 0.5)
		body.add_child(collision)
	if solid:
		_add_wall_art(body, width, height, px_scale)
		add_child(body)
		return
	var visual := NinePatchRect.new()
	visual.texture = _stone("pedestal")
	visual.patch_margin_left = 8
	visual.patch_margin_right = 8
	visual.patch_margin_top = 8
	visual.patch_margin_bottom = 8
	visual.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE
	visual.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE
	visual.size = Vector2(width, height + 32.0) / px_scale
	visual.position = Vector2(-width * 0.5, -10.0)
	visual.scale = Vector2(px_scale, px_scale)
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.z_index = -3
	visual.modulate = _stone_tint()
	body.add_child(visual)
	bridge_nodes.append(visual)
	add_child(body)

## Le dessin d'un muret : vu de trois quarts comme les caisses (l'avant à gauche, le fond à droite),
## du parapet au bord avant du tablier. On marche au milieu de son dessus.
func _add_wall_art(body: Node2D, width: float, height: float, px_scale: float) -> void:
	var back := roundi(PEDESTAL_BACK / px_scale)
	var front := roundi(PEDESTAL_DEPTH / px_scale)
	var art: Array = StoneWallArt.build(roundi(width / px_scale), roundi((height + WALL_TOP_OFFSET) / px_scale) + 1, back, front, bridge_style())
	var walk_shift := float(StoneWallArt.skew_at(back, back + front))     # à la ligne où l'on marche, le dessin colle à la collision
	for i in art.size():
		var sprite := Sprite2D.new()
		sprite.texture = art[i]
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2(px_scale, px_scale)
		sprite.position = Vector2(-width * 0.5 - walk_shift * px_scale, -WALL_TOP_OFFSET - back * px_scale)
		sprite.z_index = -3 if i == 0 else 2      # le dessus sous les personnages, la face avant devant eux
		sprite.modulate = _stone_tint()
		body.add_child(sprite)
		bridge_nodes.append(sprite)

## Bouche à feu dans le tablier du pont. `phase` décale son cycle.
## `power` : 0 faible, 1 moyenne, 2 forte ; -1 = tirée au sort à la création du niveau.
func _add_flame_vent(x: float, floor_top: float, phase: float = 0.0, power: int = -1) -> void:
	var vent := FlameVent.new()
	vent.grid_texture = _stone("vent")
	vent.power = power if power >= 0 else randi() % 3
	vent.position = Vector2(x, floor_top + 8.0)
	vent.time = phase
	add_child(vent)

## Dalle fissurée qui s'effondre sous les pieds.
func _add_falling_platform(pos: Vector2, width: float) -> void:
	var platform := FallingPlatform.new()
	platform.position = pos
	platform.setup(width, _make_slab(width, _stone("fragile")))
	add_child(platform)

## Dalle fixée à gauche sur une colonne, qui bascule vers la droite. `left` : la charnière.
func _add_tilt_platform(left: Vector2, width: float, floor_top: float) -> void:
	_add_pedestal(left.x - 6.0, 44.0, floor_top - left.y - 10.0, floor_top, false)   # la colonne qui la porte
	var platform := TiltPlatform.new()
	platform.position = left
	platform.setup(width, _make_slab(width, _stone("slab")), floor_top - left.y)
	add_child(platform)

## Ce qui remplit le niveau entre les ennemis : marches vers les dalles hautes, bouches à feu,
## dalles qui s'effondrent, dalles qui basculent vers les ennemis. Plus le niveau est haut, plus il y en a.
func _build_traps_and_steps(floor_top: float) -> void:
	# Marches : un socle, puis une dalle, pour atteindre les dalles hautes (qui étaient hors de portée).
	for x in [250.0, 1180.0, 3330.0]:
		_add_pedestal(x, 120.0, 64.0, floor_top)
		_add_platform(Vector2(x + 110.0, floor_top - 126.0), 100.0)
	# Bouches à feu : on saute par-dessus, ou on attend.
	_add_flame_vent(900.0, floor_top, 0.0)
	_add_flame_vent(1700.0, floor_top, 1.6)
	_add_flame_vent(2660.0, floor_top, 3.2)
	if level_index >= 2:
		_add_flame_vent(1060.0, floor_top, 2.5)
		_add_flame_vent(3480.0, floor_top, 0.8)
	if level_index >= 4:
		_add_flame_vent(1790.0, floor_top, 4.1)
		_add_flame_vent(2740.0, floor_top, 0.7)
	if level_index >= 6:
		_add_flame_vent(500.0, floor_top, 2.0)
		_add_flame_vent(3100.0, floor_top, 3.6)
	# Dalles fissurées : un chemin au-dessus des flammes, à ne pas traîner dessus.
	_add_falling_platform(Vector2(1590.0, floor_top - 64.0), 110.0)
	_add_falling_platform(Vector2(1745.0, floor_top - 112.0), 110.0)
	_add_falling_platform(Vector2(1900.0, floor_top - 64.0), 110.0)
	_add_falling_platform(Vector2(2590.0, floor_top - 64.0), 110.0)
	_add_falling_platform(Vector2(2760.0, floor_top - 70.0), 110.0)
	# Dalles qui basculent : on y monte par un socle, elles jettent le joueur en glissade vers la droite.
	_add_pedestal(2010.0, 110.0, 60.0, floor_top)
	_add_tilt_platform(Vector2(2170.0, floor_top - 122.0), 230.0, floor_top)     # un vrai vide entre le muret et la colonne
	_add_pedestal(2900.0, 110.0, 60.0, floor_top)
	_add_tilt_platform(Vector2(3060.0, floor_top - 122.0), 220.0, floor_top)
	_register_enemy_spawn(shadow_enemy_scene, Vector2(3250.0, floor_top + 6.0))   # au pied de la seconde
	_add_breakable_wall(Vector2(1450.0, floor_top - 16.0))
	_add_breakable_wall(Vector2(3560.0, floor_top - 16.0))

## Le couloir entre le départ et l'arène : ennemis, pièges, dalles. Tiré au sort (`seed_value`) quand
## `procedural` est vrai, sinon le tracé fixe d'origine. Tout ce qu'il pose est noté dans `corridor_nodes`.
func _build_corridor(floor_top: float, seed_value: int) -> void:
	corridor_seed = seed_value
	enemy_spawn_defs.clear()
	var first := get_child_count()
	if procedural:
		_register_enemy_spawn(jumper_enemy_scene, Vector2(ARENA_LEFT - 110.0, floor_top + 6.0))      # les gardes du portail, sur le parvis
		if level_index >= 4:
			_register_enemy_spawn(ranged_enemy_scene, Vector2(ARENA_LEFT - 60.0, floor_top + 6.0))
		if level_index >= 5:
			_register_enemy_spawn(shadow_enemy_scene, Vector2(ARENA_LEFT - 300.0, floor_top + 6.0))
		_build_random_corridor(floor_top, seed_value)
	else:
		_add_platform(Vector2(420, 392), 320.0)
		_add_platform(Vector2(1350, 376), 320.0)
		_add_platform(Vector2(2450, 400), 320.0)
		_add_platform(Vector2(3500, 382), 320.0)
		_add_breakable_wall(Vector2(700, floor_top - 16.0))  # caisse un peu en avant de la ligne du sol
		_add_breakable_wall(Vector2(2800, floor_top - 16.0))  # caisse un peu en avant de la ligne du sol
		_build_traps_and_steps(floor_top)
		_register_enemy_spawn(shadow_enemy_scene, Vector2(560, floor_top + 6.0))
		_register_enemy_spawn(shadow_enemy_scene, Vector2(1520, floor_top + 6.0))
		_register_enemy_spawn(ranged_enemy_scene, Vector2(2320, floor_top + 6.0))
		_register_enemy_spawn(ranged_kiter_scene, Vector2(3540, floor_top + 6.0))
		_register_enemy_spawn(jumper_enemy_scene, Vector2(ARENA_LEFT - 110.0, floor_top + 6.0))     # le garde du portail
		_add_progressive_enemy_spawns(floor_top)
		# La rallonge du couloir : le Gardien y attend, sur un tronçon dégagé.
		_add_platform(Vector2(4180.0, floor_top - 84.0), 200.0)
		_register_guardian(4180.0, floor_top)
	corridor_nodes.clear()
	for i in range(first, get_child_count()):
		corridor_nodes.append(get_child(i))

## Efface le couloir et en tire un nouveau (à chaque mort).
func _rebuild_corridor(seed_value: int) -> void:
	for node in corridor_nodes:
		if is_instance_valid(node):
			bridge_nodes = bridge_nodes.filter(func(v: CanvasItem) -> bool: return is_instance_valid(v) and not node.is_ancestor_of(v))
			node.queue_free()
	corridor_nodes.clear()
	_build_corridor(float($Ground.global_position.y) - 40.0, seed_value)

## Couloir tiré au sort : des tronçons mis bout à bout (jamais deux fois le même de suite), puis les
## ennemis répartis sur les emplacements que ces tronçons proposent. Plus le niveau est haut, plus il y en a.
func _build_random_corridor(floor_top: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var ground_slots: Array[Vector2] = []
	var high_slots: Array[Vector2] = []
	var kinds := ["marche", "feu", "bascule", "caisse", "escalier", "socle"]
	var widths := {"marche": 600.0, "feu": 520.0, "bascule": 640.0, "caisse": 360.0, "escalier": 580.0, "socle": 430.0}
	var x := 330.0 + rng.randf_range(0.0, 60.0)
	var last := ""
	var tilts_left := 1 if rng.randf() < 0.5 else 0      # la dalle qui bascule : une fois par couloir au plus, et pas à chaque partie
	var corridor_end := ARENA_LEFT - FORECOURT
	var guardian_from := (x + corridor_end) * 0.5 - GUARDIAN_ROOM * 0.5     # le Gardien attend au milieu du couloir
	var guardian_placed := false
	while true:
		if not guardian_placed and x >= guardian_from - 200.0:
			# Son tronçon : rien au sol (il charge d'un bout à l'autre), une dalle basse pour lui passer au-dessus.
			guardian_placed = true
			last = ""
			_add_platform(Vector2(x + GUARDIAN_ROOM * 0.5, floor_top - 84.0), 200.0)
			_register_guardian(x + GUARDIAN_ROOM * 0.5, floor_top)
			x += GUARDIAN_ROOM + rng.randf_range(30.0, 110.0)
		var options: Array = kinds.filter(func(k: String) -> bool: return k != last and x + float(widths[k]) <= corridor_end and (k != "bascule" or tilts_left > 0))
		if options.is_empty():
			break
		var kind: String = options[rng.randi_range(0, options.size() - 1)]
		last = kind
		match kind:
			"marche":      # un socle, une marche, la grande dalle haute
				var top := floor_top - rng.randf_range(200.0, 224.0)
				_add_pedestal(x + 96.0, 64.0, 64.0, floor_top)
				_add_platform(Vector2(x + 180.0, floor_top - 126.0), 100.0)
				_add_platform(Vector2(x + 420.0, top), 320.0)
				ground_slots.append(Vector2(x + 430.0, floor_top + 6.0))
				high_slots.append(Vector2(x + 420.0, top - 44.0))
			"feu":         # des bouches à feu, des dalles fissurées pour passer au-dessus
				var vents := 2 + (1 if level_index >= 3 and rng.randf() < 0.6 else 0)
				for i in vents:
					_add_flame_vent(x + 110.0 + i * 150.0, floor_top, rng.randf_range(0.0, 5.0), rng.randi_range(0, 2))
				_add_falling_platform(Vector2(x + 90.0, floor_top - 64.0), 110.0)
				_add_falling_platform(Vector2(x + 245.0, floor_top - rng.randf_range(112.0, 120.0)), 110.0)     # dalle normale : le feu moyen passe juste dessous
				_add_falling_platform(Vector2(x + 400.0, floor_top - 64.0), 110.0)
				ground_slots.append(Vector2(x + 500.0, floor_top + 6.0))
			"bascule":     # la dalle qui bascule jette le joueur vers l'ennemi posté à son pied
				tilts_left -= 1
				_add_pedestal(x + 84.0, 64.0, 60.0, floor_top)
				_add_tilt_platform(Vector2(x + 230.0, floor_top - 122.0), 230.0, floor_top)     # un vrai vide entre le muret et la colonne
				ground_slots.append(Vector2(x + 550.0, floor_top + 6.0))
			"caisse":
				_add_breakable_wall(Vector2(x + 110.0, floor_top - 16.0))
				if level_index >= 2 and rng.randf() < 0.5:
					_add_flame_vent(x + 230.0, floor_top, rng.randf_range(0.0, 5.0), rng.randi_range(0, 2))
				ground_slots.append(Vector2(x + 300.0, floor_top + 6.0))
			"escalier":    # deux dalles fissurées montent vers une dalle haute, une flamme en dessous
				var top := floor_top - rng.randf_range(200.0, 218.0)
				_add_falling_platform(Vector2(x + 80.0, floor_top - 64.0), 110.0)
				_add_falling_platform(Vector2(x + 215.0, floor_top - 126.0), 110.0)
				_add_platform(Vector2(x + 420.0, top), 240.0)
				_add_flame_vent(x + 300.0, floor_top, rng.randf_range(0.0, 5.0), rng.randi_range(0, 2))
				ground_slots.append(Vector2(x + 480.0, floor_top + 6.0))
				high_slots.append(Vector2(x + 420.0, top - 44.0))
			"socle":       # un large socle à franchir, une caisse derrière
				_add_pedestal(x + 150.0, rng.randf_range(60.0, 84.0), rng.randf_range(58.0, 72.0), floor_top)
				_add_breakable_wall(Vector2(x + 330.0, floor_top - 16.0))
				ground_slots.append(Vector2(x + 400.0, floor_top + 6.0))
		x += float(widths[kind]) + rng.randf_range(30.0, 110.0)
	# Ennemis : ceux du sol d'abord, puis ceux perchés sur les dalles hautes.
	var ground_scenes := [shadow_enemy_scene, shadow_enemy_scene, ranged_enemy_scene, ranged_kiter_scene]
	var high_scenes := [jumper_enemy_scene, ranged_enemy_scene, ranged_kiter_scene]
	ground_slots = ground_slots.filter(func(v: Vector2) -> bool: return v.x >= 520.0)
	_shuffle_slots(ground_slots, rng)
	_shuffle_slots(high_slots, rng)
	if not ground_slots.is_empty():
		for i in 6 + maxi(0, level_index - 1):
			var lap := i / ground_slots.size()                          # plus d'ennemis que de places : on les décale
			var scene: PackedScene = ground_scenes[rng.randi_range(0, ground_scenes.size() - 1)]
			_register_enemy_spawn(scene, ground_slots[i % ground_slots.size()] + Vector2(70.0 * lap, 0.0))
	for i in mini(maxi(0, level_index - 1), high_slots.size()):
		var scene: PackedScene = high_scenes[rng.randi_range(0, high_scenes.size() - 1)]
		_register_enemy_spawn(scene, high_slots[i])

## Le Gardien (semi-boss) : il apparaît à `x`, avec les autres ennemis du couloir.
func _register_guardian(x: float, floor_top: float) -> void:
	miniboss_x = x
	# Un des cinq Gardiens au hasard (les tests gardent le roulant, sauf s'ils en choisissent un autre).
	if not OS.has_environment("MENTCHIK_TEST"):
		guardian_kind = MiniBossScript.KINDS[randi() % MiniBossScript.KINDS.size()]
	_register_enemy_spawn(miniboss_scene, Vector2(x + 110.0, floor_top - 40.0))

func _shuffle_slots(slots: Array[Vector2], rng: RandomNumberGenerator) -> void:
	for i in range(slots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := slots[i]
		slots[i] = slots[j]
		slots[j] = tmp

func _add_boundary_wall(x_pos: float) -> void:
	var wall := StaticBody2D.new()
	wall.position = Vector2(x_pos, 360.0)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(40.0, 1600.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	wall.add_child(collision)
	add_child(wall)

func _add_breakable_wall(pos: Vector2) -> void:
	var wall := breakable_wall_scene.instantiate()
	wall.add_to_group("shot_blocker")
	wall.add_to_group("crate")        # les ennemis peuvent la démolir
	wall.position = pos
	add_child(wall)

## Étoiles d'un niveau. La référence : tous ses ennemis tués, sans mourir (les morts retirent du score,
## finir vite en rajoute). 1 étoile : niveau fini ; 2 : la moitié de la référence ; 3 : 85 %.
static func stars_for(score_gain: int, enemy_count: int) -> int:
	var par := maxi(1, enemy_count) * GameState.SCORE_PER_ENEMY_KILL
	if score_gain >= int(par * 0.85):
		return 3
	return 2 if score_gain >= int(par * 0.5) else 1

func _spawn_enemy(scene: PackedScene, pos: Vector2) -> Node:
	level_enemy_count += 1
	var enemy := scene.instantiate()
	enemy.position = pos
	if enemy.has_method("setup_guardian"):
		enemy.kind = guardian_kind
		enemy.setup_guardian(level_index)
		enemy.defeated.connect(_on_miniboss_defeated)
		enemy.engaged.connect(_show_banner.bind(enemy.title(), Color(1.0, 0.75, 0.45)))
		enemy.engaged.connect(func() -> void: AudioSynth.play(self, AudioSynth.make_terror_sfx(), 1.0, 0.0))
		miniboss_ref = enemy
	add_child(enemy)
	call_deferred("_scale_enemy", enemy)
	return enemy

# ------------------------------------------------------------ semi-boss : butin, bonus, golem

## Le butin du Gardien d'après un tirage entre 0 et 1 : 40 % un point de coût, 30 % un bonus (cœur, attaque,
## vitesse d'attaque ou golem, à chances égales), 15 % un vitrail, 15 % rien.
static func miniboss_loot(roll: float) -> String:
	if roll < 0.40:
		return "cost"
	if roll < 0.70:
		return "bonus"
	if roll < 0.85:
		return "gem"
	return ""

func _on_miniboss_defeated(at: Vector2) -> void:
	miniboss_ref = null
	AudioSynth.play(self, AudioSynth.make_quake_sfx(), 1.2, -3.0)
	PixelFx.spawn(self, "ring_large", at, Color(1.0, 0.85, 0.6))
	if player_ref != null and is_instance_valid(player_ref) and player_ref.has_method("shake_camera"):
		player_ref.shake_camera(7.0, 0.3)
	var loot := loot_forced if loot_forced != "" else miniboss_loot(randf())
	if loot == "bonus":
		loot = LOOT_BONUSES[randi() % LOOT_BONUSES.size()]
	loot_gem_id = -1
	if loot == "gem":
		loot_gem_id = GameState.roll_gem()
		if loot_gem_id < 0:
			loot = ""                     # tous les vitraux sont déjà au maximum
	if loot == "":
		return
	_drop_loot(loot, at)

## Le butin jaillit du Gardien et se pose : on le ramasse en passant dessus.
func _drop_loot(loot: String, at: Vector2) -> void:
	_clear_loot_pickup()
	var floor_top := float($Ground.global_position.y) - 40.0
	var pickup := fragment_scene.instantiate()
	pickup.loot = loot
	pickup.position = at
	pickup.scale = Vector2(0.1, 0.1)
	pickup.pickup_delay = 0.9
	add_child(pickup)
	match loot:
		"heart":
			pickup.set_icon(heart_texture if heart_texture != null else load("res://img/coeur.png"), 30.0)
		"golem":
			var icon := AtlasTexture.new()
			icon.atlas = load("res://img/enemies/golem.png")
			icon.region = Rect2(0, 0, 44, 40)
			pickup.set_icon(icon, 56.0)
		"cost", "attack", "speed":
			# Pièce d'or, épée, double chevron (tools/make_loot_icons.py) : seul le vitrail a l'image d'un vitrail.
			# La pièce reste petite (même taille de pixel que les autres, 11 px de haut).
			pickup.set_icon(load("res://img/loot/%s.png" % loot), 22.0 if loot == "cost" else 34.0)
			pickup.set_glow_color(LOOT_COLOR[loot])
		"gem":
			pickup.set_gem_color(GemData.gem_color(loot_gem_id))
		_:
			pickup.set_gem_color(LOOT_COLOR[loot])
	var rest := Vector2(at.x, floor_top - 36.0)
	var tw := pickup.create_tween()
	tw.tween_property(pickup, "position", at + Vector2(0, -110.0), 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(pickup, "scale", Vector2(1.3, 1.3), 0.4)
	tw.tween_property(pickup, "position", rest, 0.5).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	loot_pickup = pickup

func _clear_loot_pickup() -> void:
	if loot_pickup != null and is_instance_valid(loot_pickup):
		loot_pickup.queue_free()
	loot_pickup = null

## Le joueur ramasse le butin du Gardien. Le point de coût et le vitrail ne sont acquis qu'à la fin du niveau
## (GameState.keep_level_loot) ; les bonus et le golem durent jusqu'à la fin du niveau ou la prochaine mort.
func on_loot_collected(loot: String) -> void:
	loot_pickup = null
	if level_completed or player_ref == null or not is_instance_valid(player_ref):
		return
	var text: String = LOOT_TEXT.get(loot, "")
	var color: Color = LOOT_COLOR.get(loot, Color.WHITE)
	match loot:
		"cost":
			GameState.grant_level_loot_budget()
		"heart", "attack", "speed":
			player_ref.add_level_bonus(loot)
		"golem":
			_spawn_golem(player_ref.global_position + Vector2(-40.0, -4.0))
		"gem":
			var gem_id := GameState.grant_level_loot_gem(loot_gem_id)
			if gem_id < 0:
				return
			text = "VITRAIL : %s" % GemData.gem_name(gem_id).to_upper()
			color = GemData.gem_color(gem_id).lightened(0.2)
			if GameState.pending_choices.has(gem_id):
				add_child(GemChoiceUI.new())      # niveau 2 ou 3 : on choisit son style tout de suite
	_play_vitrail_reward_sound()
	PixelFx.spawn(self, "ring_medium", player_ref.global_position, color)
	for i in 4:
		PixelFx.spawn(self, "spark", player_ref.global_position + Vector2(randf_range(-30, 30), randf_range(-44, 20)), color)
	_show_banner(text, color)

func _spawn_golem(at: Vector2) -> void:
	_clear_golem()
	var golem := StoneGolem.new()
	golem.setup(player_ref)
	golem.position = at
	add_child(golem)
	AudioSynth.play(self, AudioSynth.make_stomp_sfx(), 1.3, -6.0)          # il sort de terre
	golem.died.connect(func() -> void:
		golem_ref = null
		AudioSynth.play(self, AudioSynth.make_enemy_death_sfx(), 0.7, -2.0))
	PixelFx.spawn(self, "rock_break", at)
	golem_ref = golem
	if arena_active:
		golem.free_roam = true
		golem.roam_min_x = boss_hall.inner_left()

func _clear_golem() -> void:
	if golem_ref != null and is_instance_valid(golem_ref):
		golem_ref.queue_free()
	golem_ref = null

## Ce que le Gardien a donné pour ce niveau, sous les cœurs.
func _bonus_text() -> String:
	var parts: PackedStringArray = []
	if int(player_ref.get("bonus_attack")) > 0:
		parts.append("ATTAQUE +%d" % int(player_ref.get("bonus_attack")))
	if int(player_ref.get("attack_speed_stacks")) > 0:
		parts.append("VITESSE x%d" % int(pow(2.0, float(player_ref.get("attack_speed_stacks")))))
	if int(player_ref.get("bonus_hearts")) > 0:
		parts.append("COEUR +%d" % int(player_ref.get("bonus_hearts")))
	if golem_ref != null and is_instance_valid(golem_ref):
		parts.append("GOLEM")                  # son état se lit sur sa pierre, pas en chiffres
	if GameState.level_loot_budget > 0:
		parts.append("COUT +%d" % GameState.level_loot_budget)
	if not GameState.level_loot_gem.is_empty():
		parts.append("VITRAIL +1")
	return "   ".join(parts)

func _exit_tree() -> void:
	if not level_completed:
		GameState.revoke_level_loot()     # niveau quitté avant la fin : le butin provisoire n'est pas gardé

func _scale_enemy(enemy: Node) -> void:
	if not is_instance_valid(enemy):
		return
	var hp_stack := int(enemy_upgrade_stacks.get("health", 0))
	var move_stack := int(enemy_upgrade_stacks.get("move_speed", 0))
	var attack_speed_stack := int(enemy_upgrade_stacks.get("attack_speed", 0))
	var extra_projectile_stack := int(enemy_upgrade_stacks.get("extra_projectile", 0))
	var double_shot_stack := int(enemy_upgrade_stacks.get("double_shot", 0))
	if "health" in enemy:
		enemy.health += hp_stack * 3
	if "chase_speed" in enemy:
		enemy.chase_speed *= pow(1.35, float(move_stack))
	if "speed" in enemy:
		enemy.speed *= pow(1.35, float(move_stack))
	if "vision_range" in enemy:
		enemy.vision_range += float(move_stack) * 30.0
	if "attack_cooldown" in enemy:
		enemy.attack_cooldown = maxf(0.18, float(enemy.attack_cooldown) / pow(1.5, float(attack_speed_stack)))
	if "jump_interval" in enemy:
		enemy.jump_interval = maxf(0.28, float(enemy.jump_interval) / pow(1.4, float(attack_speed_stack)))
	if "jump_force" in enemy:
		enemy.jump_force = float(enemy.jump_force) * pow(1.12, float(move_stack))
	if enemy.has_method("apply_level_scaling"):
		enemy.apply_level_scaling({
			"attack_speed_stacks": attack_speed_stack,
			"extra_projectile_stacks": extra_projectile_stack,
			"double_shot_stacks": double_shot_stack
		})

func _register_enemy_spawn(scene: PackedScene, pos: Vector2) -> void:
	enemy_spawn_defs.append({"scene": scene, "pos": pos})

func _respawn_all_enemies() -> void:
	if final_boss_defeated:
		return # le boss est vaincu : plus rien ne réapparaît
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy != null and enemy.get_parent() == self:
			enemy.queue_free()
	if level_index >= GameState.MAX_LEVEL and not final_boss_defeated:
		final_boss_spawned = false
	for spawn_def in enemy_spawn_defs:
		_spawn_enemy(spawn_def["scene"], spawn_def["pos"])
	if level_index >= GameState.MAX_LEVEL and not final_boss_defeated:
		_spawn_final_boss()
	elif level_index < GameState.MAX_LEVEL and not final_boss_defeated:
		_spawn_colossus()

## Affiche / met à jour l'invite « R : recommencer ». Temps réel : elle marche aussi pendant un ralenti.
func _update_restart_prompt() -> void:
	var now := Time.get_ticks_msec()
	var dt := float(now - restart_tick_ms) / 1000.0
	restart_tick_ms = now
	if restart_prompt == null or not restart_prompt.visible:
		return
	if Input.is_key_pressed(KEY_R) or restart_key_forced:
		restart_hold += dt
	else:
		restart_hold = maxf(0.0, restart_hold - dt * 2.0)
	restart_prompt.fill = restart_hold / RESTART_HOLD
	restart_prompt.queue_redraw()
	if restart_hold >= RESTART_HOLD:
		restart_prompt.visible = false
		restart_hold = 0.0
		request_replay.emit()
	elif now > restart_until_ms and restart_hold <= 0.0:
		restart_prompt.visible = false

func _show_restart_prompt() -> void:
	if restart_prompt == null:
		restart_prompt = RestartPrompt.new()
		restart_prompt.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		restart_prompt.position = Vector2(18.0, get_viewport_rect().size.y - 150.0)
		$UILayer.add_child(restart_prompt)
	restart_hold = 0.0
	restart_prompt.fill = 0.0
	restart_prompt.visible = true
	restart_until_ms = Time.get_ticks_msec() + 12000

func _on_player_respawned() -> void:
	var now_ms := Time.get_ticks_msec()
	if now_ms - last_death_ms < RESTART_WINDOW_MS and not final_boss_defeated:
		_show_restart_prompt()
	last_death_ms = now_ms
	# Mort : le butin du Gardien est perdu (point de coût et vitrail provisoires, golem, butin resté au sol).
	_clear_loot_pickup()
	_clear_golem()
	GameState.revoke_level_loot()
	# Mort pendant le boss : retour au début du niveau, l'arène se rouvre et le boss se rendort.
	if arena_active:
		_end_arena()
	if boss_hall != null and not final_boss_defeated:
		boss_hall.reset()             # le portail se referme, le sceau s'éteint
	# À chaque mort, un nouveau boss est tiré (nouvelles gemmes, nouvelle apparence).
	if not final_boss_defeated:
		boss_gems_rolled = false
	# Le couloir est retiré au sort : chaque tentative est un autre parcours.
	if procedural and not final_boss_defeated:
		_rebuild_corridor(randi())
	_respawn_all_enemies()
	death_message_timer = 1.4

func set_combat_pause_from_ui(paused: bool) -> void:
	if level_completed:                                # écran de fin : tout est déjà figé, et le reste
		return
	for player in get_tree().get_nodes_in_group("player"):
		if player != null and player.get_parent() == self:
			if player.has_method("set_physics_process"):
				player.set_physics_process(not paused)
			if player.has_method("set_process"):
				player.set_process(not paused)
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy != null and enemy.get_parent() == self:
			if enemy.has_method("set_physics_process"):
				enemy.set_physics_process(not paused)
			if enemy.has_method("set_process"):
				enemy.set_process(not paused)
	for companion in get_tree().get_nodes_in_group("companion"):
		if companion.get_parent() == self:
			companion.set_physics_process(not paused)
	for projectile in get_tree().get_nodes_in_group("enemy_projectile"):
		if projectile != null and projectile.get_parent() == self:
			if projectile.has_method("set_physics_process"):
				projectile.set_physics_process(not paused)
			if projectile.has_method("set_process"):
				projectile.set_process(not paused)

## Récompense de fin de niveau : la gemme lâchée par le boss (ou un simple éclat si le niveau est déjà fini).
func _spawn_level_fragment(at: Vector2 = Vector2(BOSS_SPAWN_X - 10.0, 365.0)) -> void:
	if final_fragment_spawned:
		return
	final_fragment_spawned = true
	var floor_top := float($Ground.global_position.y) - 40.0
	var rest := Vector2(clampf(at.x, ARENA_LEFT + 220.0, ARENA_RIGHT - 80.0), floor_top - 58.0)
	var frag := fragment_scene.instantiate()
	frag.position = at
	frag.scale = Vector2(0.1, 0.1)
	frag.pickup_delay = 1.3
	add_child(frag)
	if not GameState.completed_levels.has(level_id):
		pending_gem_id = GameState.roll_gem()
		if pending_gem_id >= 0:
			frag.fragment_name = GemData.gem_name(pending_gem_id)
			frag.set_gem_color(GemData.gem_color(pending_gem_id))
	# Elle jaillit en l'air puis se pose, en flottant.
	var tw := frag.create_tween()
	tw.tween_property(frag, "position", at + Vector2(0, -150.0), 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(frag, "scale", Vector2(1.7, 1.7), 0.5)
	tw.tween_property(frag, "position", rest, 0.7).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)

# ------------------------------------------------------------ boss de niveau

## Gemmes du boss du niveau x : x+1 types (5 max), puis x tirages parmi eux (niveau 3 max).
func _roll_boss_gems(x: int) -> Dictionary:
	var pool: Array = GameState.ALL_POWERS.duplicate()
	pool.shuffle()
	var types: Array = pool.slice(0, mini(x + 1, 5))
	var levels := {}
	for _i in range(x):
		var candidates: Array = types.filter(func(id: int) -> bool: return int(levels.get(id, 0)) < GemData.MAX_GEM_LEVEL)
		if candidates.is_empty():
			break
		var picked: int = candidates[randi() % candidates.size()]
		levels[picked] = int(levels.get(picked, 0)) + 1
	var out := {}
	for id in levels:
		var options: Array = GemData.options(id, int(levels[id]))
		out[id] = {"level": int(levels[id]), "opt": options[randi() % options.size()]} # option au hasard
	return out

func _spawn_colossus() -> void:
	if not boss_gems_rolled:
		boss_gems_rolled = true
		boss_gems = _roll_boss_gems(level_index)
	var floor_top := float($Ground.global_position.y) - 40.0
	var boss := BossColossus.new()
	boss.setup(level_index, boss_gems)
	_build_arena(int(boss.main_gem))       # avant son entrée en scène : il repère les dalles en arrivant
	boss.position = Vector2(BOSS_SPAWN_X, floor_top - BossColossus.BODY_SIZE.y * 0.5 - 1.0)
	boss.arena_min_x = (boss_hall.inner_left() if boss_hall != null else ARENA_LEFT) + 50.0
	boss.arena_max_x = ARENA_RIGHT - 50.0
	add_child(boss)
	boss.boss_dying.connect(_on_boss_dying)
	boss.death_started.connect(func() -> void: final_boss_defeated = true)
	boss.fury_started.connect(_on_boss_fury)
	boss.minion_requested.connect(_spawn_boss_minions.bind(boss))
	boss_ref = boss
	if arena_active:
		boss.wake()
	_build_boss_bar(boss)

## L'arène à la façon du boss : ses dalles, ses pièges, son décor (BossArena). Refaite à chaque nouveau boss.
func _build_arena(gem: int) -> void:
	if boss_hall == null:
		return
	if gem == arena_gem and not arena_nodes.is_empty():
		return
	for node in arena_nodes:
		if is_instance_valid(node):
			bridge_nodes = bridge_nodes.filter(func(v: CanvasItem) -> bool: return is_instance_valid(v) and not node.is_ancestor_of(v))
			if node.is_in_group("platform"):
				node.remove_from_group("platform")
			node.queue_free()
	arena_nodes.clear()
	arena_gem = gem
	var floor_top := float($Ground.global_position.y) - 40.0
	var hall_mid: float = (boss_hall.inner_left() + ARENA_RIGHT) * 0.5
	var before := get_children()
	var px_scale := get_viewport_rect().size.y * GROUND_SPRITE_VIEWPORT_FRACTION / maxf(1.0, float(GROUND_TEXTURE.get_height()))
	add_child(BossArena.build_decor(gem, boss_hall.inner_left(), ARENA_RIGHT, floor_top, px_scale))
	for slab in BossArena.platforms(gem):
		_add_platform(Vector2(hall_mid + float(slab[0]), floor_top - float(slab[1])), float(slab[2]))
	for vent in BossArena.vents(gem):
		_add_flame_vent(hall_mid + float(vent[0]), floor_top, float(vent[1]), int(vent[2]))
	for node in get_children():
		if not before.has(node):
			arena_nodes.append(node)

## Barre de progression façon arcade : le petit héros avance vers l'icône du boss.
func _build_progress_bar() -> void:
	if progress_root != null and is_instance_valid(progress_root):
		progress_root.queue_free()
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.custom_minimum_size = Vector2(PROGRESS_WIDTH + 8.0, 44.0)
	$UILayer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 40)
	root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var bar_y := 22.0
	var frame := ColorRect.new()                       # cadre clair
	frame.position = Vector2(0, bar_y)
	frame.size = Vector2(PROGRESS_WIDTH + 8.0, 16.0)
	frame.color = Color(0.92, 0.86, 0.72)
	root.add_child(frame)
	var back := ColorRect.new()                        # fond sombre
	back.position = Vector2(2, 2)
	back.size = Vector2(PROGRESS_WIDTH + 4.0, 12.0)
	back.color = Color(0.06, 0.07, 0.1)
	frame.add_child(back)
	progress_fill = ColorRect.new()
	progress_fill.position = Vector2(2, 2)
	progress_fill.size = Vector2(0, 8.0)
	progress_fill.color = _level_accent_color()
	back.add_child(progress_fill)
	var shine := ColorRect.new()                       # reflet sur le haut du remplissage
	shine.size = Vector2(0, 2.0)
	shine.color = Color(1, 1, 1, 0.45)
	shine.name = "Shine"
	progress_fill.add_child(shine)
	for i in range(1, 10):                             # graduations
		var tick := ColorRect.new()
		tick.position = Vector2(2.0 + PROGRESS_WIDTH * i / 10.0, 2)
		tick.size = Vector2(2, 8)
		tick.color = Color(0.06, 0.07, 0.1, 0.55)
		back.add_child(tick)
	progress_boss = _make_progress_icon("res://img/fx/icon_boss.png")
	progress_boss.position = Vector2(PROGRESS_WIDTH + 8.0 - 20.0, bar_y - 22.0)
	root.add_child(progress_boss)
	progress_guardian = _make_progress_icon("res://img/fx/icon_boss.png")      # le Gardien : un petit crâne à mi-chemin
	progress_guardian.size *= 0.62
	progress_guardian.modulate = Color(1.0, 0.75, 0.45)
	progress_guardian.position.y = bar_y - 14.0
	root.add_child(progress_guardian)
	progress_player = _make_progress_icon("res://img/fx/icon_player.png")
	progress_player.position = Vector2(0, bar_y - 26.0)
	root.add_child(progress_player)
	progress_root = root

func _make_progress_icon(path: String) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = load(path)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.stretch_mode = TextureRect.STRETCH_SCALE
	icon.size = Vector2(icon.texture.get_width(), icon.texture.get_height()) * 3.0
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon

func _update_progress_bar() -> void:
	if progress_root == null or not is_instance_valid(progress_root):
		return
	# Pendant le combat, la barre de vie du boss prend la place.
	progress_root.visible = not arena_active and not level_completed
	var ratio := clampf((player_ref.global_position.x - 80.0) / (ARENA_TRIGGER_X - 80.0), 0.0, 1.0)
	if final_boss_defeated:
		ratio = 1.0
	progress_fill.size.x = PROGRESS_WIDTH * ratio
	progress_guardian.visible = miniboss_ref != null and is_instance_valid(miniboss_ref)
	progress_guardian.position.x = 4.0 + PROGRESS_WIDTH * clampf((miniboss_x - 80.0) / (ARENA_TRIGGER_X - 80.0), 0.0, 1.0) - progress_guardian.size.x * 0.5
	progress_fill.get_node("Shine").size.x = progress_fill.size.x
	# Le héros sautille en avançant ; le boss s'agite quand on approche.
	var hop := absf(sin(time_accum * 9.0)) * 3.0 if absf(player_ref.velocity.x) > 10.0 else 0.0
	progress_player.position.x = 4.0 + PROGRESS_WIDTH * ratio - progress_player.size.x * 0.5
	progress_player.position.y = 22.0 - 30.0 - hop
	var near := clampf((ratio - 0.7) / 0.3, 0.0, 1.0)
	progress_boss.position.y = 22.0 - 26.0 + sin(time_accum * 12.0) * 2.0 * near
	progress_boss.modulate = Color(1, 1, 1).lerp(Color(1.4, 0.7, 0.6), near * (0.5 + 0.5 * sin(time_accum * 8.0)))

## Le boss passe en fureur : bannière, barre de vie couleur lave.
func _on_boss_fury() -> void:
	get_tree().call_group("music_director", "boss_music_fury")
	_show_banner("FUREUR", Color(1.0, 0.35, 0.2))
	if boss_bar_fill != null and is_instance_valid(boss_bar_fill):
		boss_bar_fill.color = Color(1.0, 0.45, 0.12)

func _update_boss_arena() -> void:
	if boss_ref == null or not is_instance_valid(boss_ref):
		return
	if not arena_active and player_ref.global_position.x >= ARENA_TRIGGER_X:
		_start_arena()
	if boss_bar_root != null and is_instance_valid(boss_bar_root):
		boss_bar_root.visible = arena_active
		var ratio := clampf(float(boss_ref.health) / maxf(1.0, float(boss_ref.max_health)), 0.0, 1.0)
		boss_bar_fill.size.x = BOSS_BAR_WIDTH * ratio

## Le joueur entre dans l'arène : mur derrière lui, caméra fixe, réveil du boss.
func _start_arena() -> void:
	arena_active = true
	arena_wall = StaticBody2D.new()
	arena_wall.position = Vector2(boss_hall.inner_left() - 20.0, 360.0)     # juste derrière les vantaux
	var shape := RectangleShape2D.new()
	shape.size = Vector2(40.0, 1600.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	arena_wall.add_child(collision)
	add_child(arena_wall)
	if camera_ref != null:
		camera_ref.limit_left = int(ARENA_LEFT)
	player_ref.damage_taken_count = 0
	# Le golem passe le portail juste avant que les vantaux ne claquent, même s'il était loin derrière.
	if golem_ref != null and is_instance_valid(golem_ref):
		golem_ref.free_roam = true
		golem_ref.roam_min_x = boss_hall.inner_left()
		if golem_ref.global_position.x < boss_hall.inner_left() + 40.0:
			var floor_y: float = minf(golem_ref.global_position.y, player_ref.global_position.y + 6.0) if golem_ref.is_on_floor() else player_ref.global_position.y
			golem_ref.rush_into_hall(Vector2(boss_hall.inner_left() + 70.0, floor_y - 4.0), ARENA_LEFT, BossHall.SHUT_TIME - 0.05)
	boss_hall.shut()
	# Une gargouille prise dans le portail au moment où il claque est repoussée dehors.
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is Node2D and enemy != boss_ref and enemy.global_position.x > ARENA_LEFT - 10.0 and enemy.global_position.x < boss_hall.inner_left() + 10.0:
			enemy.global_position.x = ARENA_LEFT - 50.0
	if boss_ref.has_method("wake"):
		boss_ref.wake()
	get_tree().call_group("music_director", "boss_music", true)
	_show_banner(String(boss_ref.boss_name), Color(1.0, 0.82, 0.55))

func _end_arena() -> void:
	arena_active = false
	get_tree().call_group("music_director", "boss_music", false)
	if arena_wall != null and is_instance_valid(arena_wall):
		arena_wall.queue_free()
	arena_wall = null
	if camera_ref != null:
		camera_ref.limit_left = -120
	if boss_bar_root != null and is_instance_valid(boss_bar_root):
		boss_bar_root.queue_free()
	boss_bar_root = null

## Barre de vie du boss : nom, gemmes (couleur + niveau), vie.
func _build_boss_bar(boss: Node) -> void:
	if boss_bar_root != null and is_instance_valid(boss_bar_root):
		boss_bar_root.queue_free()
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	box.visible = false
	$UILayer.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 44)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 8)
	box.add_child(title_row)
	var name_label := Label.new()
	name_label.text = boss.boss_name
	name_label.add_theme_font_override("font", UIThemeBuilder.make_menu_title_font())
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.75))
	name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	name_label.add_theme_constant_override("outline_size", 5)
	title_row.add_child(name_label)
	for id in boss.gems:
		var chip := Label.new()
		chip.text = "%s %d" % [GemData.gem_name(id), int(boss.gems[id]["level"])]
		chip.add_theme_font_size_override("font_size", 13)
		chip.add_theme_color_override("font_color", GemData.gem_color(id))
		chip.add_theme_color_override("font_outline_color", Color.BLACK)
		chip.add_theme_constant_override("outline_size", 4)
		title_row.add_child(chip)
	var back := ColorRect.new()
	back.custom_minimum_size = Vector2(BOSS_BAR_WIDTH + 6.0, 18.0)
	back.color = Color(0, 0, 0, 0.7)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(back)
	boss_bar_fill = ColorRect.new()
	boss_bar_fill.position = Vector2(3, 3)
	boss_bar_fill.size = Vector2(BOSS_BAR_WIDTH, 12.0)
	boss_bar_fill.color = Color(0.85, 0.15, 0.2)
	back.add_child(boss_bar_fill)
	boss_bar_root = box

## Le boss invoque 2 petites gargouilles aux bords de l'arène.
func _spawn_boss_minions(boss: Node) -> void:
	var floor_top := float($Ground.global_position.y) - 40.0
	var spots: Array = [boss_hall.inner_left() + 90.0, ARENA_RIGHT - 90.0]
	if int(boss.phase) >= 1:
		spots.append((boss_hall.inner_left() + ARENA_RIGHT) * 0.5) # une de plus à partir de la 2e phase
	var width: float = ARENA_RIGHT - boss_hall.inner_left()
	for i in BossArena.extra_minions(int(boss.get("main_gem"))):      # certaines arènes grouillent : le sol est à eux
		spots.append(boss_hall.inner_left() + width * (0.3 + 0.4 * float(i)))
	for x in spots:
		var at := Vector2(x, floor_top + 6.0)
		PixelFx.spawn(self, "ring_medium", at + Vector2(0, -14.0), Color(0.8, 0.45, 1.0))
		var dust := PixelFx.spawn(self, "impact_small", at + Vector2(0, 14.0), Color(0.75, 0.6, 0.9))
		if dust != null:
			dust.position.y -= PixelFx.size_of("impact_small").y * 0.5
		var minion := _spawn_enemy(shadow_enemy_scene, at)
		# Elle sort du sol : apparition en fondu, grossie puis à sa taille.
		minion.modulate = Color(0.8, 0.45, 1.0, 0.0)
		var tw := minion.create_tween()
		tw.tween_property(minion, "modulate", Color(1, 1, 1, 1), 0.45)

## Le boss vient d'éclater : onde de choc qui balaie tous les ennemis, puis la gemme apparaît.
func _on_boss_dying(pos: Vector2) -> void:
	final_boss_defeated = true
	boss_ref = null
	_end_arena()
	_play_vitrail_reward_sound()
	# Onde de choc
	PixelFx.spawn(self, "ring_huge", pos, Color(1.0, 0.95, 0.8))
	# Les ennemis se désagrègent quand l'onde les atteint.
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is Node2D and enemy.get_parent() == self:
			_disintegrate(enemy, pos.distance_to(enemy.global_position) / 900.0)
	for projectile in get_tree().get_nodes_in_group("enemy_projectile"):
		projectile.queue_free()
	_spawn_level_fragment(pos + Vector2(0, -30.0))

func _disintegrate(enemy: Node2D, delay: float) -> void:
	enemy.remove_from_group("enemy")
	enemy.set_physics_process(false)
	enemy.set_process(false)
	var tw := enemy.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		for i in 10:
			var dust := ColorRect.new()
			dust.size = Vector2(5, 5)
			dust.color = Color(0.45, 0.4, 0.38, 0.9)
			dust.position = enemy.position + Vector2(randf_range(-16, 16), randf_range(-20, 16))
			dust.z_index = 30
			add_child(dust)
			var dtw := dust.create_tween()
			dtw.parallel().tween_property(dust, "position", dust.position + Vector2(randf_range(30, 90), randf_range(-70, -20)), 0.8)
			dtw.parallel().tween_property(dust, "modulate:a", 0.0, 0.8)
			dtw.tween_callback(dust.queue_free)
	)
	tw.tween_property(enemy, "modulate:a", 0.0, 0.35)
	tw.tween_callback(enemy.queue_free)

func _spawn_final_boss() -> void:
	if final_boss_spawned:
		return
	final_boss_spawned = true
	var boss := boss_boz_scene.instantiate()
	boss.position = Vector2(BOSS_SPAWN_X - 60.0, 320)
	add_child(boss)
	if boss.has_signal("boss_defeated"):
		boss.boss_defeated.connect(_on_final_boss_defeated)
	boss_ref = boss
	_build_boss_bar(boss)

func _on_final_boss_defeated() -> void:
	var pos := Vector2(BOSS_SPAWN_X - 60.0, 420)
	if boss_ref != null and is_instance_valid(boss_ref):
		pos = boss_ref.global_position
	_on_boss_dying(pos)

func _compute_enemy_upgrade_stacks(current_level: int) -> Dictionary:
	var stacks := {
		"health": 0,
		"move_speed": 0,
		"attack_speed": 0,
		"extra_projectile": 0,
		"double_shot": 0
	}
	if current_level <= 1:
		return stacks
	var keys: PackedStringArray = ["health", "move_speed", "attack_speed", "extra_projectile", "double_shot"]
	for lvl in range(2, current_level + 1):
		var rng := RandomNumberGenerator.new()
		rng.seed = int(4242 + lvl * 1337)
		var choice: String = keys[rng.randi_range(0, keys.size() - 1)]
		stacks[choice] = int(stacks.get(choice, 0)) + 1
	return stacks

func _show_level_intro() -> void:
	var level_name: String = level_names.get(level_index, "Niveau %d" % level_index)
	hint_label.text = "NIVEAU %d  —  %s" % [level_index, level_name]
	intro_timer = 4.0
	_create_level_number_overlay()

func _create_level_number_overlay() -> void:
	level_number_label = Label.new()
	level_number_label.text = str(level_index)
	# Dans le thème : chiffre en pixels, doré, cerné de bleu nuit. Il est posé dans le décor, au point de
	# départ du joueur, juste à sa droite : on le laisse derrière soi en avançant.
	level_number_label.add_theme_font_override("font", load("res://fonts/PressStart2P-Regular.ttf"))
	level_number_label.add_theme_font_size_override("font_size", 200)
	level_number_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.5))
	level_number_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.14))
	level_number_label.add_theme_constant_override("outline_size", 20)
	level_number_label.modulate.a = 0.6
	level_number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	level_number_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	level_number_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_number_label.size = LEVEL_NUMBER_SIZE
	# À 1 m du bord gauche de l'écran du départ, juste sous le HUD (cœurs, drapeau, temps, crâne, pièces).
	var view := _start_screen_rect()
	var zoom_y := _start_zoom().y
	level_number_label.position = Vector2(
		view.position.x + LEVEL_NUMBER_MARGIN,
		view.position.y + (LEVEL_NUMBER_HUD_BOTTOM + LEVEL_NUMBER_GAP) / zoom_y - LEVEL_NUMBER_INK_TOP)
	level_number_label.z_index = -7                    # derrière les dalles et les personnages
	add_child(level_number_label)

const LEVEL_NUMBER_MARGIN := 25.0 + 5.0               # 1 m (25 px) entre le bord gauche et le contour du chiffre
const LEVEL_NUMBER_HUD_BOTTOM := 92.0                  # bas du HUD (cœurs, drapeau/temps/crâne/pièces, « COUT +1 »), en pixels d'écran
const LEVEL_NUMBER_GAP := 12.0                         # écart entre le HUD et le haut du chiffre, en pixels d'écran
const LEVEL_NUMBER_INK_TOP := 0.0                      # blanc entre le haut du Label et le haut du chiffre dessiné

## Ce que montre la caméra au départ, en coordonnées du niveau (elle est bornée à gauche et en haut par les limites du niveau).
func _start_screen_rect() -> Rect2:
	if camera_ref == null or not is_inside_tree():
		return Rect2(Vector2(0.0, 0.0), Vector2(640.0, 370.0))
	var zoom := _start_zoom()
	var half := get_viewport().get_visible_rect().size / zoom * 0.5
	var at := camera_ref.global_position
	if zoom.y > 1.01:
		at.y = float(camera_ref.limit_bottom)    # téléphone : la caméra suit le joueur, posé au sol, donc bloquée en bas
	at.x = clampf(at.x, float(camera_ref.limit_left) + half.x, float(camera_ref.limit_right) - half.x)
	at.y = clampf(at.y, float(camera_ref.limit_top) + half.y, maxf(float(camera_ref.limit_top) + half.y, float(camera_ref.limit_bottom) - half.y))
	return Rect2(at - half, half * 2.0)
const LEVEL_NUMBER_SIZE := Vector2(320.0, 240.0)

## Zoom de la caméra une fois le niveau lancé : sur téléphone, les contrôles tactiles l'approchent juste après.
func _start_zoom() -> Vector2:
	if TouchControlsScript.touch_mode:
		return Vector2.ONE * TouchControlsScript.ZOOM
	return camera_ref.zoom if camera_ref != null else Vector2.ONE

func _level_accent_color() -> Color:
	var colors := [
		Color(0.4, 0.7, 1.0),
		Color(0.5, 0.8, 0.4),
		Color(0.9, 0.6, 0.2),
		Color(0.7, 0.4, 0.9),
		Color(0.3, 0.9, 0.85),
		Color(0.85, 0.2, 0.3),
		Color(0.95, 0.85, 0.3),
		Color(0.9, 0.9, 0.95)
	]
	return colors[clampi(level_index - 1, 0, colors.size() - 1)]

func on_fragment_collected(_fragment_name: String) -> void:
	if level_completed:
		return
	level_completed = true
	if player_ref != null and is_instance_valid(player_ref) and player_ref.has_method("on_level_completed"):
		player_ref.on_level_completed() # sandevistan : -50 % de la recharge totale
	if player_ref != null and is_instance_valid(player_ref):
		GameState.register_level_completed_health(int(player_ref.get("current_health")))
	GameState.register_level_time_bonus(time_accum)
	_set_combat_frozen(true)
	# Étoiles du niveau, d'après son score. Trois étoiles : +1 de budget de coût.
	var no_death := GameState.total_deaths == level_start_deaths
	var untouched := player_ref != null and is_instance_valid(player_ref) and int(player_ref.get("damage_taken_count")) == 0
	var stars := stars_for(GameState.total_score - level_start_score, level_enemy_count)
	var success := stars >= 3
	var reward_data := GameState.grant_level_completion_rewards(level_id, pending_gem_id, success)
	var new_power_id: int = reward_data.get("new_power_id", -1)
	hud_panel.visible = false
	pending_next_level_id = String(reward_data.get("next_level_id", ""))
	transition_timer = 0.0
	var recap := {
		"level": level_index,
		"gem_id": new_power_id,
		"gem_level": int(reward_data.get("gem_level", 0)),
		"kills": GameState.total_kills - level_start_kills,
		"total_kills": GameState.total_kills,
		"score_gain": GameState.total_score - level_start_score,
		"total_score": GameState.total_score,
		"time": time_accum,
		"deaths": GameState.total_deaths - level_start_deaths,
		"no_death": no_death,
		"untouched": untouched,
		"fast": time_accum <= FAST_TIME,
		"stars": stars,
		"bonus": bool(reward_data.get("success", false)),
		"budget": GameState.cost_budget(),
		"cost_used": GameState.equipped_cost(),
		"auto_equipped": bool(reward_data.get("auto_equipped", false)),
		"next": pending_next_level_id,
	}
	_play_reward_sequence(recap, bool(reward_data.get("needs_choice", false)))

## Fin de niveau : la gemme s'élève et est absorbée, puis (choix d'option éventuel) l'écran de récap.
func _play_reward_sequence(recap: Dictionary, needs_choice: bool) -> void:
	await _play_gem_animation(int(recap.get("gem_id", -1)))
	if not is_inside_tree():
		return
	if needs_choice:
		var choice := GemChoiceUI.new()
		add_child(choice)
		await choice.tree_exited
		if not is_inside_tree():
			return
	var recap_ui := LevelRecapUI.new()
	recap_ui.setup(recap)
	recap_ui.next_pressed.connect(_on_recap_next)
	recap_ui.replay_pressed.connect(_on_recap_replay)
	recap_ui.menu_pressed.connect(_on_recap_menu)
	add_child(recap_ui)

func _on_recap_next() -> void:
	request_next_level.emit(pending_next_level_id)

func _on_recap_replay() -> void:
	request_replay.emit()

func _on_recap_menu() -> void:
	request_menu.emit()

## La gemme monte au-dessus de Mentchik, rayonne, puis il l'absorbe dans un éclat.
func _play_gem_animation(gem_id: int) -> void:
	_play_vitrail_reward_sound()
	if player_ref == null or not is_instance_valid(player_ref):
		return
	var color := GemData.gem_color(gem_id) if gem_id >= 0 else Color(1.0, 0.92, 0.55)
	var root := Node2D.new()
	root.position = player_ref.global_position + Vector2(0, -20)
	root.z_index = 60
	add_child(root)
	var rays := Node2D.new()
	root.add_child(rays)
	var beam_texture: Texture2D = load("res://img/intro/beam.png")
	var tween := create_tween().set_parallel(true)
	for i in 8:
		var beam := Sprite2D.new()
		beam.texture = beam_texture
		beam.centered = false
		beam.offset = Vector2(0, -5.5)
		beam.rotation = i * TAU / 8.0
		beam.scale = Vector2(0.01, 1.6)
		beam.modulate = Color(color.r, color.g, color.b, 0.75).lightened(0.25)
		rays.add_child(beam)
		tween.tween_property(beam, "scale:x", 0.95 if i % 2 == 0 else 0.6, 0.45).set_delay(0.4)
	var gem := Sprite2D.new()
	gem.texture = load("res://img/shard.png")
	gem.scale = Vector2(1.0, 1.0)
	gem.modulate = color.lightened(0.15)
	root.add_child(gem)
	var top := Vector2(0, -84)
	tween.tween_property(gem, "position", top, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(gem, "scale", Vector2(2.4, 2.4), 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(rays, "position", top, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(rays, "rotation", TAU * 0.5, 1.75)
	# Absorption : la gemme redescend dans Mentchik, anneau et étincelles.
	tween.tween_property(gem, "position", Vector2(0, 0), 0.22).set_delay(1.3).set_ease(Tween.EASE_IN)
	tween.tween_property(gem, "scale", Vector2(0.15, 0.15), 0.22).set_delay(1.3).set_ease(Tween.EASE_IN)
	tween.tween_property(rays, "modulate:a", 0.0, 0.2).set_delay(1.3)
	tween.tween_callback(_gem_absorbed.bind(root.position, color)).set_delay(1.52)
	tween.tween_interval(1.75)
	await tween.finished
	if is_instance_valid(root):
		root.queue_free()

func _gem_absorbed(at: Vector2, color: Color) -> void:
	PixelFx.spawn(self, "ring_huge", at, color.lightened(0.3))
	for i in 6:
		PixelFx.spawn(self, "spark", at + Vector2(randf_range(-46, 46), randf_range(-56, 30)), color.lightened(0.4))
	if player_ref != null and is_instance_valid(player_ref) and player_ref.has_method("shake_camera"):
		player_ref.shake_camera(6.0, 0.25)

func _update_hud(hp: int, max_hp: int) -> void:
	var shown_max := clampi(maxi(hp, max_hp), 1, 16)
	_ensure_heart_icon_count(shown_max)
	var safe_hp := clampi(hp, 0, shown_max)
	hp_text_label.text = ""
	if not heart_icons.is_empty():
		for i in range(heart_icons.size()):
			heart_icons[i].visible = i < safe_hp
	if player_ref != null:
		var progress := clampf(player_ref.global_position.x / LEVEL_LENGTH, 0.0, 1.0)
		progress_text_label.visible = false
		if hud_stat_labels.is_empty():
			_build_hud_stats()
		hud_stat_labels["level"].text = str(level_index)
		hud_stat_labels["time"].text = "%d:%02d" % [int(time_accum) / 60, int(time_accum) % 60]
		hud_stat_labels["deaths"].text = str(GameState.total_deaths)
		hud_stat_labels["score"].text = str(GameState.total_score)
		if bonus_label == null:
			bonus_label = Label.new()
			bonus_label.add_theme_font_override("font", load("res://fonts/PressStart2P-Regular.ttf"))
			bonus_label.add_theme_font_size_override("font_size", 10)
			bonus_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.5))
			bonus_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.06))
			bonus_label.add_theme_constant_override("outline_size", 5)
			progress_text_label.get_parent().add_child(bonus_label)
		var bonus_text := _bonus_text()
		if bonus_label.text != bonus_text:
			bonus_label.text = bonus_text
		bonus_label.visible = bonus_text != ""

## Bandeau du haut : une icône et un chiffre pour le niveau, le temps, les morts et le score.
func _build_hud_stats() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override("separation", 3)
	progress_text_label.get_parent().add_child(row)
	progress_text_label.get_parent().move_child(row, progress_text_label.get_index() + 1)
	for key in ["level", "time", "deaths", "score"]:
		var icon := TextureRect.new()
		icon.texture = load("res://img/ui/hud_%s.png" % key)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		row.add_child(icon)
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", Color(1, 1, 1))
		label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.06))
		label.add_theme_constant_override("outline_size", 4)
		row.add_child(label)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(5, 0)
		row.add_child(gap)
		hud_stat_labels[key] = label

func _setup_heart_hud() -> void:
	heart_texture = _resolve_heart_texture()
	if heart_texture == null:
		return
	var hud_vbox := $UILayer/HudPanel/HudMargin/HudVBox
	heart_row = HBoxContainer.new()
	heart_row.name = "HeartRow"
	heart_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	heart_row.add_theme_constant_override("separation", 6)
	hud_vbox.add_child(heart_row)
	hud_vbox.move_child(heart_row, 1)
	heart_icons.clear()
	_ensure_heart_icon_count(3)

func _ensure_heart_icon_count(required_count: int) -> void:
	if heart_row == null or heart_texture == null:
		return
	required_count = clampi(required_count, 1, 16)
	while heart_icons.size() < required_count:
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(38, 38)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = heart_texture
		heart_row.add_child(icon)
		heart_icons.append(icon)
	for i in range(heart_icons.size()):
		heart_icons[i].visible = i < required_count

func _resolve_heart_texture() -> Texture2D:
	var candidates := [
		"res://img/coeur.png",
		"res://img/heart.png",
		"res://img/coeur_full.png",
		"res://img/heart_full.png"
	]
	for p in candidates:
		if ResourceLoader.exists(p):
			var t := load(p)
			if t is Texture2D:
				return t
	var files := DirAccess.get_files_at("res://img")
	for f in files:
		var lower := f.to_lower()
		if not lower.ends_with(".png"):
			continue
		if lower.contains("coeur") or lower.contains("heart"):
			var path := "res://img/%s" % f
			if ResourceLoader.exists(path):
				var tex := load(path)
				if tex is Texture2D:
					return tex
	return null

## HUD en haut à droite : seulement les gemmes équipées (image, état).
func _update_owned_vitraux() -> void:
	owned_list_label.visible = false
	if owned_shard_container == null:
		return
	for child in owned_shard_container.get_children():
		child.queue_free()
	gem_status_labels.clear()
	for power_id in GameState.equipped_powers:
		var pid := int(power_id)
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(30, 30)
		icon.texture = owned_shard_texture
		icon.modulate = GemData.gem_color(pid)
		chip.add_child(icon)
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", GemData.gem_color(pid).lightened(0.3))
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 4)
		chip.add_child(label)
		owned_shard_container.add_child(chip)
		gem_status_labels[pid] = label
	# Les vitraux possédés mais non équipés n'apparaissent pas ici : ce coin montre seulement ce qui est équipé.
	_refresh_gem_status()

## Téléphone : les boutons ronds VITRAUX et PAUSE occupent le coin haut droit. Les vitraux équipés
## passent alors à gauche, sous les cœurs (sur PC, ils restent en haut à droite).
## Sur le web, le HUD s'écarte aussi de l'encoche et des coins arrondis (TouchControls.safe_*).
var owned_panel_touch := false
var hud_layout_key := Vector3.ZERO           # (tactile, marge gauche, marge haute) déjà appliqués
func _place_owned_panel() -> void:
	if not has_node("UILayer/OwnedPanel"):
		return
	var safe_left: float = TouchControlsScript.safe_left
	var safe_top: float = TouchControlsScript.safe_top
	var key := Vector3(1.0 if TouchControlsScript.touch_mode else 0.0, safe_left, safe_top)
	if key == hud_layout_key:
		return
	hud_layout_key = key
	owned_panel_touch = TouchControlsScript.touch_mode
	hud_panel.offset_left = 12.0 + safe_left
	hud_panel.offset_right = 380.0 + safe_left
	hud_panel.offset_top = 8.0 + safe_top
	hud_panel.offset_bottom = 92.0 + safe_top
	var panel: Control = $UILayer/OwnedPanel
	if owned_panel_touch:
		panel.anchor_left = 0.0
		panel.anchor_right = 0.0
		panel.offset_left = 12.0 + safe_left
		panel.offset_right = 410.0 + safe_left
		panel.offset_top = 92.0 + safe_top
		panel.offset_bottom = 150.0 + safe_top
	else:
		panel.anchor_left = 1.0
		panel.anchor_right = 1.0
		panel.offset_left = -310.0
		panel.offset_right = -12.0
		panel.offset_top = 12.0
		panel.offset_bottom = 110.0
	if owned_shard_container != null:
		owned_shard_container.alignment = FlowContainer.ALIGNMENT_BEGIN if owned_panel_touch else FlowContainer.ALIGNMENT_END

func _refresh_gem_status() -> void:
	for pid in gem_status_labels:
		var label: Label = gem_status_labels[pid]
		if not is_instance_valid(label):
			continue
		var text := ""                                 # pas de nom : l'image du vitrail suffit, plus son état s'il en a un
		if player_ref != null and is_instance_valid(player_ref) and player_ref.has_method("gem_status"):
			text = player_ref.gem_status(pid)
		label.text = text

## Grand titre au centre de l'écran (arrivée du boss…).
func _show_banner(text: String, color: Color) -> void:
	var banner := Label.new()
	banner.text = text
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_override("font", UIThemeBuilder.make_menu_title_font())
	banner.add_theme_font_size_override("font_size", 34)
	banner.add_theme_color_override("font_color", color)
	banner.add_theme_color_override("font_outline_color", Color.BLACK)
	banner.add_theme_constant_override("outline_size", 10)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.modulate.a = 0.0
	$UILayer.add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.position.y -= 110.0
	var tw := banner.create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.25)
	tw.tween_interval(1.6)
	tw.tween_property(banner, "modulate:a", 0.0, 0.6)
	tw.tween_callback(banner.queue_free)

func _setup_owned_shard_ui() -> void:
	if not ResourceLoader.exists("res://img/shard.png"):
		return
	owned_shard_texture = load("res://img/shard.png") as Texture2D
	if owned_shard_texture == null:
		return
	owned_shard_container = HFlowContainer.new()
	owned_shard_container.name = "OwnedShardContainer"
	owned_shard_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	owned_shard_container.alignment = FlowContainer.ALIGNMENT_END
	owned_shard_container.add_theme_constant_override("h_separation", 10)
	owned_shard_container.add_theme_constant_override("v_separation", 6)
	$UILayer/OwnedPanel/OwnedMargin/OwnedVBox.add_child(owned_shard_container)

func _set_combat_frozen(should_freeze: bool) -> void:
	if should_freeze:
		frozen_nodes.clear()
		_collect_freezable_nodes(self)
		for node in frozen_nodes:
			if node.has_method("set_physics_process"):
				node.set_physics_process(false)
			if node.has_method("set_process") and node != self:
				node.set_process(false)
		return
	for node in frozen_nodes:
		if node.has_method("set_physics_process"):
			node.set_physics_process(true)
		if node.has_method("set_process") and node != self:
			node.set_process(true)
	frozen_nodes.clear()

func _collect_freezable_nodes(root: Node) -> void:
	for child in root.get_children():
		if child is CharacterBody2D or child is Area2D:
			frozen_nodes.append(child)
		_collect_freezable_nodes(child)

func _prepare_bg_layers() -> void:
	if has_node("Background"):
		$Background.visible = false
	bg_layer = Node2D.new()
	bg_layer.name = "BgLayer"
	bg_layer.z_index = -30
	add_child(bg_layer)
	ground_layer = Node2D.new()
	ground_layer.name = "GroundLayer"
	ground_layer.z_index = -10
	add_child(ground_layer)

func _build_bg_tiles() -> void:
	if bg_built:
		return
	bg_built = true
	# Utilise la taille de viewport reelle pour garantir que le fond couvre tout l'ecran
	# (haut -> bas) quel que soit le mode fenetre/plein ecran.
	var vp_size := get_viewport_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 1280)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 720))
		)
	viewport_half_y = float(vp_size.y) * 0.5

	var tex_h := maxf(1.0, float(BACK_TEXTURE.get_height()))
	var tex_w := maxf(1.0, float(BACK_TEXTURE.get_width()))
	# +2 px d'overscan evite un filet vide en bas sur certains ratios/echelles.
	var scale_y := (float(vp_size.y) + 2.0) / tex_h
	bg_tile_width = tex_w * scale_y
	var total_w := LEVEL_LENGTH + 1200.0
	var count := int(ceil(total_w / bg_tile_width)) + 4
	for i in range(-2, count):
		var spr := Sprite2D.new()
		spr.texture = BACK_TEXTURE
		spr.scale = Vector2(scale_y, scale_y)
		spr.position.x = float(i) * bg_tile_width + bg_tile_width * 0.5
		spr.position.y = viewport_half_y + 105
		bg_layer.add_child(spr)
		bg_sprites.append(spr)

	if not has_node("Ground"):
		return
	var ground_node := $Ground
	var ground_h := float(vp_size.y) * GROUND_SPRITE_VIEWPORT_FRACTION
	var g_tex_h := maxf(1.0, float(GROUND_TEXTURE.get_height()))
	var g_tex_w := maxf(1.0, float(GROUND_TEXTURE.get_width()))
	var g_scale := ground_h / g_tex_h
	ground_tile_width = g_tex_w * g_scale
	var g_count := int(ceil(total_w / ground_tile_width)) + 4
	var ground_y := float(ground_node.global_position.y)
	var sol_y := ground_y + ground_h * 0.22 - ground_h / 3.0 + 60.0
	for i in range(-2, g_count):
		var spr := Sprite2D.new()
		spr.texture = _ground_texture()
		spr.scale = Vector2(g_scale, g_scale)
		spr.position.x = float(i) * ground_tile_width + ground_tile_width * 0.5
		spr.position.y = sol_y
		ground_layer.add_child(spr)
		ground_sprites.append(spr)

## Le pont, avec son parapet repoussé dans la brume du fond : il est derrière le tablier, les dalles
## basses et les ennemis qui passent devant doivent s'en détacher.
static var hazed_grounds := {}        # un pont embrume par style
const RAIL_ROWS := 24                 # img/sol.png : les lignes du parapet, au-dessus du tablier
const RAIL_HAZE := Color(0.42, 0.5, 0.54)

## 0 : le pont de calcaire clair (niveaux 1 a 4). 1 : le pont d'ardoise (niveaux 5 a 8).
func bridge_style() -> int:
	return 1 if level_index >= SLATE_FROM_LEVEL else 0

## La texture d'un element de pierre ("slab", "fragile", "pedestal", "vent") dans la pierre du pont.
func _stone(part: String) -> Texture2D:
	return BRIDGE_STYLES[bridge_style()][part]

## La teinte de la pierre : le pont clair rougit avec le danger, l'ardoise reste froide (sinon elle vire au rose).
func _stone_tint() -> Color:
	if bridge_style() == 1:
		return Color(1, 1, 1, 1)
	var danger := _danger_intensity()
	return Color(lerpf(1.0, 1.2, danger), lerpf(1.0, 0.55, danger), lerpf(1.0, 0.55, danger), 1.0)

func _ground_texture() -> Texture2D:
	var style := bridge_style()
	if not hazed_grounds.has(style):
		var image: Image = BRIDGE_STYLES[style]["ground"].get_image()
		image.convert(Image.FORMAT_RGBA8)
		for y in mini(RAIL_ROWS, image.get_height()):
			for x in image.get_width():
				var c := image.get_pixel(x, y)
				if c.a > 0.0:
					var hazed := c.lerp(RAIL_HAZE, 0.42)
					hazed.a = c.a
					image.set_pixel(x, y, hazed)
		hazed_grounds[style] = ImageTexture.create_from_image(image)
	return hazed_grounds[style]

func _danger_intensity() -> float:
	return clampf(float(level_index - 1) / float(GameState.MAX_LEVEL - 1), 0.0, 1.0)

func _prepare_danger_overlays() -> void:
	danger_vignette = ColorRect.new()
	danger_vignette.name = "DangerVignette"
	danger_vignette.anchors_preset = Control.PRESET_FULL_RECT
	danger_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	danger_vignette.color = Color(0.35, 0.0, 0.0, 0.0)
	$UILayer.add_child(danger_vignette)
	$UILayer.move_child(danger_vignette, 0)

	vignette_top = ColorRect.new()
	vignette_top.anchors_preset = Control.PRESET_TOP_WIDE
	vignette_top.offset_bottom = 190.0
	vignette_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_top.color = Color(0.0, 0.0, 0.0, 0.0)
	$UILayer.add_child(vignette_top)
	$UILayer.move_child(vignette_top, 1)

	vignette_bottom = ColorRect.new()
	vignette_bottom.anchors_preset = Control.PRESET_BOTTOM_WIDE
	vignette_bottom.offset_top = -190.0
	vignette_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_bottom.color = Color(0.0, 0.0, 0.0, 0.0)
	$UILayer.add_child(vignette_bottom)
	$UILayer.move_child(vignette_bottom, 1)

	vignette_left = ColorRect.new()
	vignette_left.anchors_preset = Control.PRESET_LEFT_WIDE
	vignette_left.offset_right = 160.0
	vignette_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_left.color = Color(0.0, 0.0, 0.0, 0.0)
	$UILayer.add_child(vignette_left)
	$UILayer.move_child(vignette_left, 1)

	vignette_right = ColorRect.new()
	vignette_right.anchors_preset = Control.PRESET_RIGHT_WIDE
	vignette_right.offset_left = -160.0
	vignette_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_right.color = Color(0.0, 0.0, 0.0, 0.0)
	$UILayer.add_child(vignette_right)
	$UILayer.move_child(vignette_right, 1)

func _apply_level_visual_intensity() -> void:
	var danger := _danger_intensity()
	if danger_vignette != null:
		danger_vignette.color = Color(0.3, 0.02, 0.02, lerpf(0.0, 0.5, danger))
	if vignette_top != null:
		vignette_top.color = Color(0.35, 0.0, 0.0, lerpf(0.0, 0.55, danger))
	if vignette_bottom != null:
		vignette_bottom.color = Color(0.35, 0.0, 0.0, lerpf(0.0, 0.55, danger))
	if vignette_left != null:
		vignette_left.color = Color(0.3, 0.0, 0.0, lerpf(0.0, 0.5, danger))
	if vignette_right != null:
		vignette_right.color = Color(0.3, 0.0, 0.0, lerpf(0.0, 0.5, danger))
	if has_node("Background"):
		var base := Color(0.06, 0.08, 0.16, 1)
		$Background.color = Color(lerpf(base.r, 0.16, danger), lerpf(base.g, 0.03, danger), lerpf(base.b, 0.05, danger), 1.0)
	# Le pont clair rougit avec le danger ; l'ardoise reste froide (sinon elle vire au rose).
	for spr in ground_sprites:
		spr.modulate = _stone_tint()

func _add_progressive_enemy_spawns(floor_top: float) -> void:
	var extra_ground_positions: Array[Vector2] = [
		Vector2(980, floor_top + 6.0),
		Vector2(1880, floor_top + 6.0),
		Vector2(2980, floor_top + 6.0),
		Vector2(3800, floor_top + 6.0),
		Vector2(3420, floor_top + 6.0)
	]
	var platform_positions: Array[Vector2] = [
		Vector2(420, 348),
		Vector2(1350, 332),
		Vector2(2450, 356),
		Vector2(3500, 338),
		Vector2(2520, 356)
	]
	var extra_count := maxi(0, level_index - 1)
	for i in range(extra_count):
		var ground_pos: Vector2 = extra_ground_positions[i % extra_ground_positions.size()]
		var ground_scene := ranged_enemy_scene if i % 2 == 0 else shadow_enemy_scene
		_register_enemy_spawn(ground_scene, ground_pos)
		var plat_pos: Vector2 = platform_positions[i % platform_positions.size()]
		var platform_scene := jumper_enemy_scene if i % 2 == 0 else (ranged_kiter_scene if i % 3 == 0 else ranged_enemy_scene)
		_register_enemy_spawn(platform_scene, plat_pos)

func _update_bg_parallax() -> void:
	if camera_ref == null or bg_sprites.is_empty():
		return
	var screen_center := camera_ref.get_screen_center_position()
	# La cam verticale est verrouillee sur locked_camera_y ; ne pas ancrer Y avec
	# get_screen_center_position() (souvent faux sur la 1re frame apres transition),
	# sinon le decalage reste faux pour tout le niveau.
	var cam_y := locked_camera_y
	if camera_ref.zoom.y > 1.01 and parallax_anchor_ready:
		# Caméra rapprochée qui suit en hauteur : le fond suit l'écran comme sans zoom.
		var rest_y := clampf(locked_camera_y, float(camera_ref.limit_top) + 360.0, float(camera_ref.limit_bottom) - 360.0)
		cam_y = locked_camera_y + (screen_center.y - rest_y)
	if not parallax_anchor_ready:
		parallax_anchor_ready = true
		parallax_anchor_screen = Vector2(screen_center.x, cam_y)
		parallax_anchor_layer = bg_layer.position
	var start_lock_x := 320.0
	var end_lock_x := LEVEL_LENGTH - 320.0
	var anchor_x := clampf(parallax_anchor_screen.x, start_lock_x, end_lock_x)
	var parallax_source_x := clampf(screen_center.x, start_lock_x, end_lock_x)
	bg_layer.position.x = parallax_anchor_layer.x + (parallax_source_x - anchor_x) * 0.6
	bg_layer.position.y = parallax_anchor_layer.y + (cam_y - parallax_anchor_screen.y) + BG_PARALLAX_Y_OFFSET

func _power_name(power_id: int) -> String:
	if power_id < 0:
		return "Aucune"
	return "%s niveau %d" % [GemData.gem_name(power_id), GameState.gem_level(power_id)]

func _power_description(power_id: int) -> String:
	return String(GameState.gem_option(power_id).get("desc", ""))

func _play_vitrail_reward_sound() -> void:
	var sfx := AudioStreamPlayer.new()
	sfx.stream = AudioSynth.make_vitrail_reward_sfx()
	sfx.volume_db = -3.0
	add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)
