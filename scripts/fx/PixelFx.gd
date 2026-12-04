extends RefCounted
## Effets en pixel art (img/fx). Données générées par tools/make_fx_sprites.py.

const FxData = preload("res://scripts/fx/FxData.gd")
const StripSprite = preload("res://scripts/fx/StripSprite.gd")
const PIXEL := 2.64   # taille d'un pixel de sprite à l'écran (comme le décor)

## Crée l'effet sans l'ajouter à la scène.
static func make(fx_name: String, tint: Color = Color.WHITE) -> Sprite2D:
	var info: Dictionary = FxData.FX[fx_name]
	var sprite := StripSprite.new()
	sprite.setup(load("res://img/fx/%s.png" % fx_name), int(info["frames"]), float(info["fps"]), bool(info["loop"]))
	sprite.scale = Vector2(PIXEL, PIXEL)
	sprite.modulate = tint
	sprite.z_index = 30
	return sprite

## Joue l'effet à un endroit du niveau. Renvoie null si le niveau est en train d'être quitté.
static func spawn(parent: Node, fx_name: String, at: Vector2, tint: Color = Color.WHITE, flip: bool = false) -> Sprite2D:
	if parent == null or not parent.is_inside_tree() or parent.is_queued_for_deletion():
		return null
	var sprite := make(fx_name, tint)
	parent.add_child(sprite)
	sprite.global_position = at
	if flip:
		sprite.scale.x = -PIXEL
	return sprite

## Attaques du joueur : avec le vitrail noir équipé, la deuxième texture démoniaque (« <nom>_dark ») si elle existe.
static func attack_fx(fx_name: String, demonic: bool) -> String:
	var dark := fx_name + "_dark"
	return dark if demonic and FxData.FX.has(dark) else fx_name

## Vrai si le joueur porte le vitrail noir : ses attaques passent en version démoniaque.
static func is_demonic(player: Node) -> bool:
	if player == null or not is_instance_valid(player) or not player.has_node("PowerManager"):
		return false
	return player.get_node("PowerManager").has_power(GameState.POWER_IDS.BLACK_CORRUPTION)

## Taille à l'écran d'une image de l'effet.
static func size_of(fx_name: String) -> Vector2:
	var info: Dictionary = FxData.FX[fx_name]
	return Vector2(float(info["w"]), float(info["h"])) * PIXEL
