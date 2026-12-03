extends RefCounted
class_name AudioSynth
## Tout le son du jeu, fabriqué à la volée façon vieille console 8-bit :
## carrés (plusieurs rapports cycliques), triangle en escalier, bruit.
## Musiques : une liste de notes par piste (mélodie, arpège, basse, batterie), rendue en boucle.
## Bruitages : quelques glissés de carré / triangle et des bouffées de bruit.

const SQUARE := 0
const TRIANGLE := 1
const NOISE := 2
const KICK := 3
const AUDIO_DIR := "res://audio/"

## La bande-son enregistrée (res://audio/, fabriquée par tools/audio/render_audio.py) passe avant
## la synthèse 8-bit ci-dessous, qui ne sert plus que de secours si un fichier manque.
static func _recorded(path: String, loop: bool) -> AudioStream:
	if not ResourceLoader.exists(AUDIO_DIR + path):
		return null
	var stream: AudioStream = load(AUDIO_DIR + path)
	if stream is AudioStreamOggVorbis:
		stream.loop = loop
	return stream

static func _wav(data: PackedByteArray, rate: int = 44100, loop: bool = false) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
	if loop:
		stream.loop_begin = 0
		stream.loop_end = data.size() / 2
	return stream

static func _to_wav(buf: PackedFloat32Array, rate: int, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		var s := clampi(int(buf[i] * 32767.0), -32768, 32767)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	return _wav(data, rate, loop)

static func _midi(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)

## Ajoute une note dans `buf`. La fréquence glisse de f0 à f1 ; `duty` : largeur du carré (0,125 / 0,25 / 0,5).
## `wrap` : la note qui dépasse la fin revient au début (boucle de musique sans trou).
static func _tone(buf: PackedFloat32Array, rate: int, start: float, dur: float, f0: float, f1: float, wave: int,
		vol: float, duty: float = 0.5, sustain: float = 0.7, wrap: bool = false) -> void:
	var total := buf.size()
	var n := int(dur * rate)
	var first := int(start * rate)
	var phase := 0.0
	var attack := maxi(1, int(0.004 * rate))
	var release := maxi(1, int(minf(0.03, dur * 0.25) * rate))
	var decay := maxi(1, int(0.05 * rate))
	for i in n:
		var idx := first + i
		if idx >= total:
			if not wrap:
				break
			idx %= total
		var t := float(i) / float(maxi(1, n))
		var freq := f0 * pow(f1 / f0, t) if f0 != f1 else f0
		phase = fmod(phase + freq / float(rate), 1.0)
		var value := 0.0
		if wave == SQUARE:
			value = 1.0 if phase < duty else -1.0
		else:                                         # triangle en 16 marches, comme sur la vieille puce
			var tri := 4.0 * absf(phase - 0.5) - 1.0
			value = floor(tri * 8.0) / 8.0
		var env := 1.0
		if i < attack:
			env = float(i) / float(attack)
		elif i < attack + decay:
			env = lerpf(1.0, sustain, float(i - attack) / float(decay))
		else:
			env = sustain
		if i > n - release:
			env *= float(n - i) / float(release)
		buf[idx] += value * vol * env

## Bouffée de bruit : la valeur change toutes les `p0`..`p1` échantillons (petit = aigu, grand = grave).
static func _noise(buf: PackedFloat32Array, rate: int, start: float, dur: float, p0: float, p1: float, vol: float,
		wrap: bool = false, seed_value: int = 7) -> void:
	var total := buf.size()
	var n := int(dur * rate)
	var first := int(start * rate)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var value := 1.0
	var hold := 0.0
	for i in n:
		var idx := first + i
		if idx >= total:
			if not wrap:
				break
			idx %= total
		var t := float(i) / float(maxi(1, n))
		hold -= 1.0
		if hold <= 0.0:
			hold = lerpf(p0, p1, t) * float(rate) / 44100.0
			value = 1.0 if rng.randf() < 0.5 else -1.0
		buf[idx] += value * vol * (1.0 - t) * (1.0 - t)

# ------------------------------------------------------------------ musiques
## Rend un morceau. `bars` : une mesure = [fondamentale (midi), "maj" ou "min", mélodie [[note, pas], ...]].
## 16 pas par mesure ; note 0 = silence. `drums` : 0 aucune, 1 légère, 2 batterie complète.
static func _song(bpm: float, bars: Array, drums: int, lead_duty: float, lead_vol: float, bass_busy: bool) -> AudioStream:
	var rate := 22050
	var buf := PackedFloat32Array()
	buf.resize(int(bars.size() * 16 * (60.0 / bpm / 4.0) * rate))
	_bars_into(buf, rate, 0.0, bpm, bars, drums, lead_duty, lead_vol, bass_busy, true)
	for i in buf.size():                       # les carrés percent : la musique reste sous les bruitages
		buf[i] *= 0.6
	return _to_wav(buf, rate, true)

## Écrit des mesures dans `buf` à partir de l'instant `offset` (secondes).
static func _bars_into(buf: PackedFloat32Array, rate: int, offset: float, bpm: float, bars: Array, drums: int,
		lead_duty: float, lead_vol: float, bass_busy: bool, wrap: bool) -> void:
	var step := 60.0 / bpm / 4.0
	for b in bars.size():
		var bar: Array = bars[b]
		var root: int = bar[0]
		var third := 4 if bar[1] == "maj" else 3
		var t0 := offset + b * 16 * step
		# mélodie
		var pos := 0
		for note in bar[2]:
			if note[0] > 0:
				var f := _midi(note[0])
				_tone(buf, rate, t0 + pos * step, note[1] * step * 0.94, f, f, SQUARE, lead_vol, lead_duty, 0.6, wrap)
			pos += int(note[1])
		# arpège de l'accord, en croches
		var chord := [root + 12, root + 12 + third, root + 19, root + 24, root + 19, root + 12 + third, root + 12, root + 19]
		for k in 8:
			var f := _midi(chord[k])
			_tone(buf, rate, t0 + k * 2 * step, step * 1.6, f, f, SQUARE, lead_vol * 0.42, 0.125, 0.4, wrap)
		# basse au triangle
		var bass_steps := [0, 2, 4, 6, 8, 10, 12, 14] if bass_busy else [0, 6, 8, 14]
		for k in bass_steps.size():
			var s: int = bass_steps[k]
			var octave := 12 if (bass_busy and k % 4 == 2) else 0
			var f := _midi(root - 12 + octave)
			_tone(buf, rate, t0 + s * step, step * (1.7 if bass_busy else 3.0), f, f, TRIANGLE, 0.2, 0.5, 0.9, wrap)
		# batterie
		if drums >= 1:
			for s in range(0, 16, 2):
				if drums >= 2 or s % 4 == 2:
					_noise(buf, rate, t0 + s * step, step * 0.5, 1.0, 2.0, 0.035, wrap, 3 + s)      # charleston
		if drums >= 2:
			for s in [0, 8, 10]:
				_tone(buf, rate, t0 + s * step, 0.11, 150.0, 45.0, TRIANGLE, 0.3, 0.5, 0.8, wrap)   # grosse caisse
			for s in [4, 12]:
				_noise(buf, rate, t0 + s * step, 0.13, 3.0, 9.0, 0.11, wrap, 11 + s)               # caisse claire

## Intro : un seul morceau de 40 s calé sur les plans. La ville paisible (0 s), le démon (5,5 s),
## le vitrail qui éclate (17,6 s), les gargouilles (23,4 s), le héros (30,4 s).
static func make_intro_music() -> AudioStream:
	var recorded := _recorded("music/intro.ogg", false)
	if recorded != null:
		return recorded
	var rate := 22050
	var buf := PackedFloat32Array()
	buf.resize(int(40.6 * rate))
	_bars_into(buf, rate, 0.0, 240.0 / 2.75, [
		[48, "maj", [[76, 4], [79, 4], [84, 4], [79, 4]]],
		[53, "maj", [[81, 4], [77, 4], [79, 8]]],
	], 0, 0.25, 0.08, false, false)
	_tone(buf, rate, 5.5, 12.0, 55.0, 55.0, TRIANGLE, 0.15, 0.5, 0.9)          # bourdon grave
	_tone(buf, rate, 10.5, 7.0, 82.4, 82.4, SQUARE, 0.03, 0.125, 0.9)
	_bars_into(buf, rate, 5.5, 240.0 / 3.025, [
		[45, "min", [[0, 8], [69, 4], [68, 4]]],
		[44, "min", [[0, 4], [68, 4], [71, 4], [68, 4]]],
		[45, "min", [[72, 4], [71, 4], [69, 4], [68, 4]]],
		[40, "maj", [[64, 4], [68, 4], [71, 4], [76, 4]]],
	], 0, 0.5, 0.065, false, false)
	_bars_into(buf, rate, 17.6, 240.0 / 1.45, [
		[45, "min", [[81, 2], [80, 2], [81, 2], [84, 2], [83, 2], [81, 2], [80, 2], [77, 2]]],
		[41, "maj", [[77, 2], [81, 2], [84, 4], [81, 2], [77, 2], [76, 4]]],
		[45, "min", [[81, 2], [80, 2], [81, 2], [84, 2], [88, 2], [84, 2], [81, 2], [80, 2]]],
		[40, "maj", [[76, 4], [80, 4], [83, 4], [88, 4]]],
	], 2, 0.5, 0.075, true, false)
	_bars_into(buf, rate, 23.4, 240.0 / 1.75, [
		[50, "min", [[62, 4], [65, 4], [69, 4], [68, 4]]],
		[50, "min", [[62, 4], [65, 4], [70, 4], [69, 4]]],
		[46, "maj", [[65, 4], [70, 4], [74, 4], [72, 4]]],
		[45, "maj", [[73, 8], [69, 8]]],
	], 2, 0.25, 0.075, true, false)
	_bars_into(buf, rate, 30.4, 240.0 / 2.275, [
		[50, "min", [[74, 4], [77, 4], [81, 8]]],
		[46, "maj", [[82, 4], [81, 4], [77, 8]]],
		[48, "maj", [[79, 4], [84, 4], [88, 8]]],
		[50, "maj", [[90, 2], [86, 2], [90, 2], [93, 10]]],
	], 1, 0.5, 0.085, false, false)
	for i in buf.size():
		buf[i] *= 0.6
	return _to_wav(buf, rate, false)

## Menu : thème héroïque et un peu mystérieux, en la mineur.
static func make_menu_music() -> AudioStream:
	var recorded := _recorded("music/menu.ogg", true)
	if recorded != null:
		return recorded
	return _song(100.0, [
		[57, "min", [[69, 4], [72, 4], [76, 6], [74, 2]]],
		[53, "maj", [[72, 6], [69, 2], [65, 4], [69, 4]]],
		[48, "maj", [[67, 4], [72, 4], [76, 6], [74, 2]]],
		[55, "maj", [[74, 8], [71, 4], [67, 4]]],
		[57, "min", [[69, 4], [72, 4], [76, 4], [81, 4]]],
		[53, "maj", [[79, 6], [77, 2], [76, 4], [72, 4]]],
		[52, "maj", [[71, 4], [76, 4], [80, 6], [76, 2]]],
		[57, "min", [[81, 12], [0, 4]]],
	], 1, 0.25, 0.085, false)

## Niveau : ça pousse, ré mineur, batterie complète.
static func make_level_music() -> AudioStream:
	var recorded := _recorded("music/level_1.ogg", true)
	if recorded != null:
		return recorded
	return _song(140.0, [
		[50, "min", [[74, 2], [77, 2], [81, 4], [79, 2], [77, 2], [76, 2], [74, 2]]],
		[50, "min", [[69, 4], [74, 4], [77, 4], [76, 4]]],
		[46, "maj", [[74, 2], [77, 2], [82, 4], [81, 2], [79, 2], [77, 4]]],
		[48, "maj", [[76, 4], [79, 4], [84, 4], [79, 4]]],
		[50, "min", [[74, 2], [77, 2], [81, 4], [79, 2], [77, 2], [76, 2], [74, 2]]],
		[50, "min", [[81, 4], [86, 4], [84, 4], [81, 4]]],
		[46, "maj", [[82, 4], [81, 4], [79, 4], [77, 4]]],
		[45, "maj", [[76, 4], [73, 4], [69, 4], [76, 4]]],
	], 2, 0.5, 0.075, true)

## Prairie du tutoriel : léger et joyeux, do majeur.
static func make_meadow_music() -> AudioStream:
	var recorded := _recorded("music/meadow.ogg", true)
	if recorded != null:
		return recorded
	return _song(120.0, [
		[48, "maj", [[76, 2], [79, 2], [84, 4], [79, 4], [76, 4]]],
		[55, "maj", [[74, 2], [79, 2], [83, 4], [79, 4], [74, 4]]],
		[57, "min", [[72, 2], [76, 2], [81, 4], [76, 4], [72, 4]]],
		[53, "maj", [[77, 4], [81, 4], [84, 4], [81, 4]]],
		[48, "maj", [[76, 4], [79, 4], [84, 6], [83, 2]]],
		[55, "maj", [[86, 4], [83, 4], [79, 8]]],
		[53, "maj", [[81, 4], [77, 4], [81, 4], [84, 4]]],
		[48, "maj", [[84, 12], [0, 4]]],
	], 1, 0.25, 0.08, false)

## Un thème par niveau, à tour de rôle : la marche (1, 4, 7), la crypte (2, 5, 8), l'assaut (3, 6).
static func make_level_music_for(level_index: int) -> AudioStream:
	var recorded := _recorded("music/level_%d.ogg" % (posmod(level_index - 1, 3) + 1), true)
	return recorded if recorded != null else make_level_music()

## Combat contre un colosse.
static func make_boss_music() -> AudioStream:
	var recorded := _recorded("music/boss.ogg", true)
	return recorded if recorded != null else make_level_music()

## Joue un son une fois, sur un lecteur à lui (plusieurs sons se superposent), accroché à `parent`.
static func play(parent: Node, stream: AudioStream, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = volume_db
	parent.add_child(player)
	player.play()
	player.finished.connect(player.queue_free)

# ------------------------------------------------------------------ bruitages
static func _buffer(dur: float) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(int(dur * 44100))
	return buf

## Suite de notes carrées très courtes (arpège de console).
static func _arp(buf: PackedFloat32Array, start: float, freqs: Array, each: float, vol: float, duty: float) -> void:
	for i in freqs.size():
		_tone(buf, 44100, start + i * each, each, freqs[i], freqs[i], SQUARE, vol, duty, 0.8)

# UI : deux notes qui montent
static func make_ui_open() -> AudioStream:
	var recorded := _recorded("sfx/ui_open.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.11)
	_arp(buf, 0.0, [880.0, 1320.0], 0.05, 0.16, 0.5)
	return _to_wav(buf, 44100)

# UI : deux notes qui descendent
static func make_ui_close() -> AudioStream:
	var recorded := _recorded("sfx/ui_close.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.12)
	_arp(buf, 0.0, [660.0, 440.0], 0.055, 0.16, 0.5)
	return _to_wav(buf, 44100)

# Attaque : « piou » qui tombe
static func make_attack_sfx() -> AudioStream:
	var recorded := _recorded("sfx/attack.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.11)
	_tone(buf, 44100, 0.0, 0.1, 1100.0, 320.0, SQUARE, 0.2, 0.25, 0.6)
	_noise(buf, 44100, 0.0, 0.035, 1.0, 3.0, 0.1)
	return _to_wav(buf, 44100)

# Dash : souffle qui monte
static func make_dash_sfx() -> AudioStream:
	var recorded := _recorded("sfx/dash.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.17)
	_noise(buf, 44100, 0.0, 0.16, 10.0, 1.0, 0.16)
	_tone(buf, 44100, 0.0, 0.14, 260.0, 1300.0, SQUARE, 0.1, 0.125, 0.7)
	return _to_wav(buf, 44100)

# Saut : le glissé montant classique
static func make_jump_sfx() -> AudioStream:
	var recorded := _recorded("sfx/jump.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.14)
	_tone(buf, 44100, 0.0, 0.13, 300.0, 920.0, SQUARE, 0.17, 0.25, 0.7)
	return _to_wav(buf, 44100)

# Touché : carré qui dégringole, bruit à l'impact
static func make_hurt_sfx() -> AudioStream:
	var recorded := _recorded("sfx/hurt.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.26)
	_noise(buf, 44100, 0.0, 0.07, 3.0, 8.0, 0.2)
	_tone(buf, 44100, 0.0, 0.09, 520.0, 260.0, SQUARE, 0.2, 0.5, 0.8)
	_tone(buf, 44100, 0.09, 0.15, 300.0, 110.0, SQUARE, 0.2, 0.5, 0.6)
	return _to_wav(buf, 44100)

# Onde (K) : arpège rapide et pointu
static func make_sword_throw_sfx() -> AudioStream:
	var recorded := _recorded("sfx/sword_throw.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.19)
	_arp(buf, 0.0, [620.0, 830.0, 1040.0, 1390.0, 1040.0, 1390.0], 0.03, 0.15, 0.125)
	return _to_wav(buf, 44100)

# Grenade lancée : « poc » grave
static func make_grenade_throw_sfx() -> AudioStream:
	var recorded := _recorded("sfx/grenade_throw.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.13)
	_tone(buf, 44100, 0.0, 0.12, 520.0, 170.0, TRIANGLE, 0.34, 0.5, 0.8)
	return _to_wav(buf, 44100)

# Explosion : bruit qui s'assombrit, grondement
static func make_explosion_sfx() -> AudioStream:
	var recorded := _recorded("sfx/explosion.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.55)
	_noise(buf, 44100, 0.0, 0.54, 2.0, 46.0, 0.34)
	_tone(buf, 44100, 0.0, 0.32, 130.0, 38.0, TRIANGLE, 0.34, 0.5, 0.7)
	return _to_wav(buf, 44100)

# Ennemi vaincu : chute rapide puis poussière
static func make_enemy_death_sfx() -> AudioStream:
	var recorded := _recorded("sfx/enemy_death.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.26)
	_tone(buf, 44100, 0.0, 0.16, 880.0, 110.0, SQUARE, 0.17, 0.25, 0.7)
	_noise(buf, 44100, 0.1, 0.15, 4.0, 14.0, 0.14)
	return _to_wav(buf, 44100)

# Éclair : trille carré très rapide, grésillement
static func make_lightning_sfx() -> AudioStream:
	var recorded := _recorded("sfx/lightning.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.24)
	var trill := []
	for i in 14:
		trill.append(1760.0 if i % 2 == 0 else 880.0 - i * 20.0)
	_arp(buf, 0.0, trill, 0.015, 0.14, 0.5)
	_noise(buf, 44100, 0.0, 0.22, 1.0, 5.0, 0.12)
	return _to_wav(buf, 44100)

# Gemme obtenue : fanfare en arpège, dernière note tenue
static func make_vitrail_reward_sfx() -> AudioStream:
	var recorded := _recorded("sfx/vitrail_reward.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.85)
	_arp(buf, 0.0, [523.25, 659.25, 783.99, 1046.5, 1318.5], 0.085, 0.15, 0.5)
	_tone(buf, 44100, 0.425, 0.4, 1568.0, 1568.0, SQUARE, 0.14, 0.25, 0.5)
	_tone(buf, 44100, 0.425, 0.4, 1046.5, 1046.5, SQUARE, 0.07, 0.125, 0.5)
	return _to_wav(buf, 44100)

# Atterrissage : petit choc sourd
static func make_land_sfx() -> AudioStream:
	var recorded := _recorded("sfx/land.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.08)
	_noise(buf, 44100, 0.0, 0.05, 8.0, 20.0, 0.12)
	_tone(buf, 44100, 0.0, 0.07, 170.0, 70.0, TRIANGLE, 0.26, 0.5, 0.7)
	return _to_wav(buf, 44100)

# ------------------------------------------------------------------ bruitages de l'intro
# Cloche de la cathédrale
static func make_bell_sfx() -> AudioStream:
	var recorded := _recorded("sfx/bell.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(1.3)
	_tone(buf, 44100, 0.0, 1.25, 392.0, 392.0, SQUARE, 0.12, 0.5, 0.22)
	_tone(buf, 44100, 0.0, 0.9, 784.0, 784.0, SQUARE, 0.06, 0.25, 0.2)
	_tone(buf, 44100, 0.0, 0.5, 1176.0, 1176.0, TRIANGLE, 0.07, 0.5, 0.2)
	return _to_wav(buf, 44100)

# Oiseau : trois petits cris
static func make_chirp_sfx() -> AudioStream:
	var recorded := _recorded("sfx/chirp.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.24)
	_tone(buf, 44100, 0.0, 0.05, 2400.0, 3200.0, SQUARE, 0.07, 0.25, 0.8)
	_tone(buf, 44100, 0.07, 0.05, 3000.0, 2300.0, SQUARE, 0.07, 0.25, 0.8)
	_tone(buf, 44100, 0.15, 0.06, 2600.0, 3500.0, SQUARE, 0.07, 0.25, 0.8)
	return _to_wav(buf, 44100)

# Portail qui s'ouvre : montée grave vers aigu, souffle
static func make_portal_sfx() -> AudioStream:
	var recorded := _recorded("sfx/portal.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(1.0)
	_tone(buf, 44100, 0.0, 0.9, 70.0, 660.0, SQUARE, 0.13, 0.125, 0.8)
	_tone(buf, 44100, 0.0, 0.9, 52.0, 495.0, TRIANGLE, 0.16, 0.5, 0.9)
	_noise(buf, 44100, 0.0, 0.9, 28.0, 3.0, 0.12)
	return _to_wav(buf, 44100)

# Rire du démon : « ha ha ha » grave qui descend
static func make_laugh_sfx() -> AudioStream:
	var recorded := _recorded("sfx/laugh.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(1.1)
	for i in 6:
		var f := 196.0 * pow(0.93, i)
		_tone(buf, 44100, i * 0.16, 0.11, f, f * 0.78, SQUARE, 0.17, 0.25, 0.8)
		_tone(buf, 44100, i * 0.16, 0.11, f * 0.5, f * 0.39, TRIANGLE, 0.18, 0.5, 0.9)
	return _to_wav(buf, 44100)

# Rugissement
static func make_roar_sfx() -> AudioStream:
	var recorded := _recorded("sfx/roar.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(1.0)
	_tone(buf, 44100, 0.0, 0.95, 130.0, 55.0, SQUARE, 0.16, 0.5, 0.9)
	_tone(buf, 44100, 0.0, 0.95, 137.0, 58.0, SQUARE, 0.1, 0.25, 0.9)
	_noise(buf, 44100, 0.0, 0.95, 10.0, 40.0, 0.2)
	return _to_wav(buf, 44100)

# Grognement long et grave (démon, colosses)
static func make_growl_sfx() -> AudioStream:
	var recorded := _recorded("sfx/growl.wav", false)
	return recorded if recorded != null else make_roar_sfx()

# Cri strident de gargouille
static func make_screech_sfx() -> AudioStream:
	var recorded := _recorded("sfx/screech.wav", false)
	return recorded if recorded != null else make_enemy_death_sfx()

# Petite gargouille : grognement de gorge
static func make_snarl_sfx() -> AudioStream:
	var recorded := _recorded("sfx/snarl.wav", false)
	return recorded if recorded != null else make_enemy_death_sfx()

# Morsure : les crocs claquent et arrachent
static func make_bite_sfx() -> AudioStream:
	var recorded := _recorded("sfx/bite.wav", false)
	return recorded if recorded != null else make_attack_sfx()

# Déchiquètement
static func make_tear_sfx() -> AudioStream:
	var recorded := _recorded("sfx/tear.wav", false)
	return recorded if recorded != null else make_hurt_sfx()

# Hurlement terrifiant du gros (Gardien, démon)
static func make_terror_sfx() -> AudioStream:
	var recorded := _recorded("sfx/terror.wav", false)
	return recorded if recorded != null else make_roar_sfx()

# Pas lourd : le sol tremble
static func make_stomp_sfx() -> AudioStream:
	var recorded := _recorded("sfx/stomp.wav", false)
	return recorded if recorded != null else make_land_sfx()

# Masse qui s'abat : choc, grondement, gravats
static func make_quake_sfx() -> AudioStream:
	var recorded := _recorded("sfx/quake.wav", false)
	return recorded if recorded != null else make_explosion_sfx()

# Rayon de lumière
static func make_ray_sfx() -> AudioStream:
	var recorded := _recorded("sfx/ray.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.3)
	_tone(buf, 44100, 0.0, 0.26, 1500.0, 520.0, SQUARE, 0.09, 0.125, 0.7)
	_tone(buf, 44100, 0.0, 0.2, 660.0, 1320.0, TRIANGLE, 0.12, 0.5, 0.8)
	return _to_wav(buf, 44100)

# Verre qui éclate : claquement puis pluie de tintements
static func make_glass_sfx() -> AudioStream:
	var recorded := _recorded("sfx/glass.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.8)
	_noise(buf, 44100, 0.0, 0.3, 1.0, 4.0, 0.3)
	_arp(buf, 0.04, [3136.0, 2637.0, 3520.0, 2093.0, 2794.0, 3951.0, 2349.0, 3136.0, 1760.0, 2637.0, 3520.0, 2093.0], 0.055, 0.07, 0.25)
	return _to_wav(buf, 44100)

# Battement d'ailes
static func make_wing_sfx() -> AudioStream:
	var recorded := _recorded("sfx/wing.wav", false)
	if recorded != null:
		return recorded
	var buf := _buffer(0.2)
	_noise(buf, 44100, 0.0, 0.17, 9.0, 30.0, 0.2)
	_tone(buf, 44100, 0.0, 0.1, 220.0, 110.0, TRIANGLE, 0.1, 0.5, 0.7)
	return _to_wav(buf, 44100)
