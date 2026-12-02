extends Node

const SAVE_PATH := "user://save_game.json"
const TEST_SAVE_PATH := "user://save_test.json"

## Les tests automatiques (variable MENTCHIK_TEST) utilisent une sauvegarde à part.
func _path() -> String:
	return TEST_SAVE_PATH if OS.has_environment("MENTCHIK_TEST") else SAVE_PATH

func save_game() -> void:
	if GameState.dev_session:
		return # mode test du menu : la vraie partie n'est pas écrasée
	var file := FileAccess.open(_path(), FileAccess.WRITE)
	if file == null:
		return

	var data := GameState.export_save_data()
	file.store_string(JSON.stringify(data))

func load_game() -> void:
	if not FileAccess.file_exists(_path()):
		return

	var file := FileAccess.open(_path(), FileAccess.READ)
	if file == null:
		return

	var raw_text := file.get_as_text()
	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) == TYPE_DICTIONARY:
		GameState.import_save_data(parsed)
