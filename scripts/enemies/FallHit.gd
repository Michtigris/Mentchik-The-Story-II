## Touche d'une pierre qui tombe : sa boîte suit la pierre pendant toute la chute,
## et le test couvre tout le trajet depuis l'image précédente (une pierre rapide ne traverse pas le joueur).
extends RefCounted

const PLAYER_HALF := Vector2(12.0, 21.0)   # boîte du joueur (24 x 42, centrée sur lui)

## Vrai si la pierre (centre x, demi-taille), descendue de prev_y à cur_y, a croisé le joueur.
static func sweep(player: Node2D, x: float, half: Vector2, prev_y: float, cur_y: float) -> bool:
	if player == null or not player.has_method("take_damage") or not player.is_physics_processing():
		return false
	var p := player.global_position
	if absf(p.x - x) > half.x + PLAYER_HALF.x:
		return false
	var top := minf(prev_y, cur_y) - half.y
	var bottom := maxf(prev_y, cur_y) + half.y
	return p.y + PLAYER_HALF.y >= top and p.y - PLAYER_HALF.y <= bottom
