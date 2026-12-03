extends SceneTree
## Écoute de la bande-son, sans toucher à la sauvegarde :
## la cinématique d'intro, puis une table où chaque bouton joue une musique ou un bruitage.
##   godot --path . -s tools/audio/ecoute.gd            (ajouter « -- table » pour sauter l'intro)

const IntroCinematic = preload("res://scripts/ui/IntroCinematic.gd")
const AudioSynth = preload("res://scripts/audio/AudioSynth.gd")

var music: AudioStreamPlayer

func _init() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db = -0.5
	limiter.threshold_db = -3.0
	AudioServer.add_bus_effect(0, limiter)
	if "table" in OS.get_cmdline_user_args():
		_table.call_deferred()
		return
	var intro := IntroCinematic.new()
	root.add_child.call_deferred(intro)
	intro.finished.connect(func() -> void:
		intro.queue_free()
		_table())

func _table() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var back := ColorRect.new()
	back.color = Color(0.07, 0.06, 0.1)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.position = Vector2(40, 40)
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	layer.add_child(grid)
	music = AudioStreamPlayer.new()
	music.bus = &"Music"
	root.add_child(music)
	var names := []
	var synth: Script = AudioSynth
	for method in synth.get_script_method_list():
		if String(method.name).begins_with("make_") and method.args.is_empty() and not names.has(method.name):
			names.append(method.name)
	var entries := []                              # [titre, son, musique ?]
	for method_name in names:
		var title := String(method_name).trim_prefix("make_").trim_suffix("_sfx").trim_suffix("_music")
		entries.append([title, synth.call(method_name), String(method_name).ends_with("_music")])
	entries.insert(3, ["level 2 (crypte)", AudioSynth.make_level_music_for(2), true])
	entries.insert(4, ["level 3 (assaut)", AudioSynth.make_level_music_for(3), true])
	for entry in entries:
		var stream: AudioStream = entry[1]
		var is_music: bool = entry[2]
		var button := Button.new()
		button.custom_minimum_size = Vector2(228, 56)
		button.text = ("♪ " if is_music else "") + String(entry[0])
		if stream.resource_path == "":
			button.text += "  (ancien 8-bit)"
			button.modulate = Color(1, 1, 1, 0.5)
		button.pressed.connect(_play.bind(stream, is_music))
		grid.add_child(button)
	var stop := Button.new()
	stop.custom_minimum_size = Vector2(228, 56)
	stop.text = "■ couper la musique"
	stop.pressed.connect(func() -> void: music.stop())
	grid.add_child(stop)

func _play(stream: AudioStream, is_music: bool) -> void:
	if is_music:
		music.stream = stream
		music.play()
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"SFX"
	root.add_child(player)
	player.play()
	player.finished.connect(player.queue_free)
