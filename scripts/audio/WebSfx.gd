extends Node
## Bruitages sans retard sur téléphone (version web).
##
## Dans le navigateur d'un téléphone, le mixeur de Godot 4.2 fait sortir les sons bien après
## l'action (jusqu'à une seconde sur iPhone). Ici, les bruitages courts sont donc joués en direct
## par le navigateur (Web Audio, voir tools/web_mobile.html) : ce script surveille les
## AudioStreamPlayer, repère chaque départ de son, le fait jouer côté navigateur et fait taire
## la copie de Godot. La musique reste dans Godot. Sur PC et dans l'exe, ce script ne fait rien.

const MUTED_BUS := &"WebMuted"
const MAX_SECONDS := 8.0

var bridge: JavaScriptObject
var players: Array = []            # [player, jouait, position, bus d'origine]
var loaded := {}                   # id du flux -> envoyé au navigateur
var refused := {}                  # id du flux -> pas jouable en direct (boucle, format, trop long)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	if not OS.has_feature("web"):
		return
	var window := JavaScriptBridge.get_interface("window")
	if window == null:
		return
	bridge = window.mentchikSfx
	if bridge == null:
		return                      # PC : le navigateur n'a pas installé le lecteur direct
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, MUTED_BUS)
	AudioServer.set_bus_mute(index, true)
	get_tree().node_added.connect(_on_node_added)
	for node in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		_on_node_added(node)
	set_process(true)

func _on_node_added(node: Node) -> void:
	if node is AudioStreamPlayer:
		players.append([node, false, 0.0, &""])

## Le flux peut-il être joué en direct ? Si oui, il est envoyé (une seule fois) au navigateur.
func _ready_stream(stream: AudioStream) -> bool:
	if stream == null:
		return false
	var id := stream.get_instance_id()
	if loaded.has(id):
		return true
	if refused.has(id):
		return false
	var wav := stream as AudioStreamWAV
	if wav == null or wav.format != AudioStreamWAV.FORMAT_16_BITS or wav.loop_mode != AudioStreamWAV.LOOP_DISABLED or wav.get_length() > MAX_SECONDS or wav.data.is_empty():
		refused[id] = true
		return false
	bridge.load(str(id), Marshalls.raw_to_base64(wav.data), wav.mix_rate, wav.stereo)
	loaded[id] = true
	return true

func _process(_delta: float) -> void:
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	var bus_gain := 1.0
	if sfx_bus >= 0:
		bus_gain = 0.0 if AudioServer.is_bus_mute(sfx_bus) else db_to_linear(AudioServer.get_bus_volume_db(sfx_bus))
	var i := players.size() - 1
	while i >= 0:
		var entry: Array = players[i]
		var player: AudioStreamPlayer = entry[0] if is_instance_valid(entry[0]) else null
		if player == null:
			players.remove_at(i)
			i -= 1
			continue
		i -= 1
		if not player.is_inside_tree():
			continue
		var direct := _ready_stream(player.stream)
		if direct and player.bus != MUTED_BUS:
			entry[3] = player.bus
			player.bus = MUTED_BUS             # Godot garde le son « en cours », mais muet
		elif not direct and player.bus == MUTED_BUS:
			player.bus = entry[3]              # le flux a changé (musique, boucle) : retour dans Godot
		var playing := player.playing
		var pos := player.get_playback_position() if playing else 0.0
		if direct and playing and (not entry[1] or pos < float(entry[2]) - 0.03):
			bridge.play(str(player.stream.get_instance_id()), db_to_linear(player.volume_db) * bus_gain, player.pitch_scale)
		entry[1] = playing
		entry[2] = pos
