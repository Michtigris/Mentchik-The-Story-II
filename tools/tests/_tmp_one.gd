extends "res://tools/tests/test_all.gd"
## Lanceur temporaire : un seul test.
func _ready() -> void:
	main = get_node("Main")
	await get_tree().process_frame
	await test_victory_is_safe()
	GameState.reset_for_new_adventure()
	print("RESULTAT: %d verifications, %d echec(s)" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
