class_name Bgm
extends Node
## Gentle looping procedural background music with "map" and "battle" moods.
## Generates looping 16-bit mono AudioStreamWAV motifs in code (zero binary assets needed),
## while letting recordings at assets/audio/bgm_<mood>.ogg or .wav override them if added later.

const AUDIO_DIR := "res://assets/audio/"
const MIX_RATE := 22050
const DEFAULT_VOLUME_DB := -10.0
const MUTED_VOLUME_DB := -45.0
const MOODS: Array[StringName] = [&"map", &"battle"]

## Note frequencies in Hz.
const NOTES := {
	"A2": 110.00, "Bb2": 116.54, "C3": 130.81, "D3": 146.83, "F3": 174.61, "G3": 196.00, "A3": 220.00,
	"C4": 261.63, "D4": 293.66, "E4": 329.63, "F4": 349.23, "G4": 392.00, "A4": 440.00,
	"C5": 523.25, "D5": 587.33, "E5": 659.25, "F5": 698.46, "G5": 783.99,
}

static var enabled: bool = true
static var paused: bool = false
static var current_mood: StringName = &""
static var _instance: Bgm

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _active := 0
var _active_mood: StringName = &""
var _fade_tween: Tween


func _init() -> void:
	name = "Bgm"
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.volume_db = DEFAULT_VOLUME_DB
		add_child(player)
		_players.append(player)


func _enter_tree() -> void:
	if _instance == null:
		_instance = self


func _exit_tree() -> void:
	if _fade_tween:
		_fade_tween.kill()
		_fade_tween = null
	if _instance == self:
		_instance = null


static func names() -> Array[StringName]:
	return MOODS.duplicate()


static func set_enabled(value: bool, fade_seconds := 0.25) -> void:
	enabled = value
	if not is_instance_valid(_instance):
		if enabled and not paused and current_mood != &"":
			play(current_mood, fade_seconds)
		return
	_instance._apply_playback_state(fade_seconds)


static func is_enabled() -> bool:
	return enabled


static func set_paused(value: bool) -> void:
	paused = value
	if not is_instance_valid(_instance):
		return
	_instance._apply_playback_state(0.0)


static func is_playing() -> bool:
	if not enabled or paused or not is_instance_valid(_instance):
		return false
	var player := _instance._current_player()
	return player != null and player.playing and not player.stream_paused


static func play(mood: StringName = &"map", fade_seconds := 0.4) -> void:
	var target := _normalize_mood(mood)
	current_mood = target
	var inst := _ensure_instance()
	if inst == null:
		return
	inst._play_mood(target, fade_seconds)


static func stop(fade_seconds := 0.3) -> void:
	current_mood = &""
	if not is_instance_valid(_instance):
		return
	_instance._stop_all(fade_seconds)


static func _normalize_mood(mood: StringName) -> StringName:
	if mood in MOODS:
		return mood
	return &"map"


static func _ensure_instance() -> Bgm:
	if is_instance_valid(_instance):
		return _instance
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	_instance = Bgm.new()
	tree.root.add_child.call_deferred(_instance)
	return _instance


## Generates a deterministic looping 16-bit mono AudioStreamWAV for `mood` ("map" or "battle").
static func build_track(mood: StringName) -> AudioStreamWAV:
	var target := _normalize_mood(mood)
	var duration := 8.0 if target == &"map" else 6.4
	var sample_count := roundi(duration * MIX_RATE)
	var mix := PackedFloat32Array()
	mix.resize(sample_count)

	if target == &"map":
		_compose_map(mix, duration)
	else:
		_compose_battle(mix, duration)

	# Normalize softly so music stays gentle beneath sound effects, and feather loop edges.
	var peak := 0.0
	for s in mix:
		peak = maxf(peak, absf(s))
	var gain := 0.34 / peak if peak > 0.001 else 0.0
	var edge := mini(roundi(0.025 * MIX_RATE), sample_count / 4)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in sample_count:
		var env := 1.0
		if i < edge:
			env = float(i) / float(edge)
		elif i >= sample_count - edge:
			env = float(sample_count - 1 - i) / float(edge)
		var value := clampf(mix[i] * gain * env, -1.0, 1.0)
		data.encode_s16(i * 2, roundi(value * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = sample_count
	stream.data = data
	return stream


static func _compose_map(mix: PackedFloat32Array, _duration: float) -> void:
	# Warm C-pentatonic fairy-tale motif: soft pad chords + gentle harp/flute notes.
	var pads := [
		{"note": "C3", "start": 0.0, "len": 2.0},
		{"note": "G3", "start": 2.0, "len": 2.0},
		{"note": "A3", "start": 4.0, "len": 2.0},
		{"note": "F3", "start": 6.0, "len": 2.0},
	]
	for p in pads:
		_add_note(mix, float(NOTES[p["note"]]), p["start"], p["len"], 0.24, true)

	var melody := [
		["E4", 0.0, 0.75], ["G4", 0.5, 0.75], ["C5", 1.0, 1.0], ["A4", 1.5, 0.75],
		["G4", 2.0, 0.9], ["E4", 2.5, 0.75], ["D4", 3.0, 1.1],
		["E4", 4.0, 0.75], ["A4", 4.5, 0.75], ["C5", 5.0, 0.9], ["D5", 5.5, 0.85],
		["C5", 6.0, 0.9], ["A4", 6.5, 0.75], ["G4", 7.0, 0.9],
	]
	for m in melody:
		_add_note(mix, float(NOTES[m[0]]), float(m[1]), float(m[2]), 0.34, false)


static func _compose_battle(mix: PackedFloat32Array, _duration: float) -> void:
	# Heroic D-minor pentatonic pulse: rhythmic warm bass + buoyant adventure melody.
	var step := 0.4
	var bass_seq := ["D3", "D3", "A2", "D3", "C3", "C3", "G3", "C3", "Bb2", "Bb2", "F3", "Bb2", "A2", "A2", "C3", "A2"]
	for i in bass_seq.size():
		_add_note(mix, float(NOTES[bass_seq[i]]), i * step, 0.36, 0.28, true)

	var melody := [
		["D4", 0.0, 0.5], ["F4", 0.4, 0.5], ["A4", 0.8, 0.7], ["G4", 1.2, 0.45],
		["A4", 1.6, 0.6], ["C5", 2.0, 0.5], ["D5", 2.4, 0.75], ["C5", 2.8, 0.45],
		["A4", 3.2, 0.55], ["F4", 3.6, 0.45], ["G4", 4.0, 0.65], ["A4", 4.4, 0.45],
		["F4", 4.8, 0.5], ["D4", 5.2, 0.5], ["E4", 5.6, 0.7],
	]
	for m in melody:
		_add_note(mix, float(NOTES[m[0]]), float(m[1]), float(m[2]), 0.32, false)


static func _add_note(mix: PackedFloat32Array, freq: float, start: float, length: float, volume: float, pad: bool) -> void:
	var first := maxi(roundi(start * MIX_RATE), 0)
	var count := mini(roundi(length * MIX_RATE), mix.size() - first)
	if count <= 0:
		return
	var attack := 0.06 if pad else 0.014
	var release := 0.14 if pad else 0.08
	for i in count:
		var t := float(i) / MIX_RATE
		var attack_env := minf(t / attack, 1.0)
		var tail := length - t
		var release_env := minf(tail / release, 1.0)
		var decay := 1.0 if pad else exp(-t * 2.4)
		var env := attack_env * release_env * decay
		var phase := TAU * freq * t
		# Fundamental + gentle second harmonic gives a soft flute/harp timbre.
		var wave := sin(phase) * 0.78 + sin(phase * 2.0) * (0.14 if pad else 0.22)
		mix[first + i] += wave * volume * env


func _current_player() -> AudioStreamPlayer:
	return _players[_active] if _active < _players.size() else null


func _kill_tween() -> void:
	if _fade_tween:
		_fade_tween.kill()
		_fade_tween = null


func _stream(mood: StringName) -> AudioStream:
	if not _streams.has(mood):
		var loaded: AudioStream = null
		for ext in ["ogg", "wav"]:
			var path := "%sbgm_%s.%s" % [AUDIO_DIR, String(mood), ext]
			if ResourceLoader.exists(path):
				loaded = load(path)
				break
		if loaded == null:
			loaded = build_track(mood)
		_streams[mood] = loaded
	return _streams[mood]


func _play_mood(mood: StringName, fade_seconds: float, retry := true) -> void:
	if not is_inside_tree():
		if retry:
			_play_mood.call_deferred(mood, fade_seconds, false)
		return
	var current := _current_player()
	if _active_mood == mood and current.playing:
		_apply_playback_state(fade_seconds)
		return

	var stream := _stream(mood)
	if stream == null:
		return
	_kill_tween()

	var previous := current
	_active = (_active + 1) % _players.size()
	var next := _players[_active]
	_active_mood = mood
	next.stream = stream
	next.stream_paused = false
	next.volume_db = MUTED_VOLUME_DB if (fade_seconds > 0.0 or not enabled) else DEFAULT_VOLUME_DB
	next.play()

	if not enabled or paused:
		next.stream_paused = true
		if previous and previous != next and previous.playing:
			previous.stop()
		return

	if fade_seconds > 0.0:
		_fade_tween = create_tween().set_parallel()
		_fade_tween.tween_property(next, "volume_db", DEFAULT_VOLUME_DB, fade_seconds).set_trans(Tween.TRANS_SINE)
		if previous and previous != next and previous.playing:
			_fade_tween.tween_property(previous, "volume_db", MUTED_VOLUME_DB, fade_seconds).set_trans(Tween.TRANS_SINE)
			_fade_tween.chain().tween_callback(previous.stop)
	elif previous and previous != next and previous.playing:
		previous.stop()


func _apply_playback_state(fade_seconds: float) -> void:
	if not is_inside_tree():
		return
	var active := _current_player()
	if active == null:
		return
	_kill_tween()
	if paused:
		for p in _players:
			if p.playing:
				p.stream_paused = true
		return
	if not enabled:
		if not active.playing:
			return
		if fade_seconds > 0.0:
			_fade_tween = create_tween()
			_fade_tween.tween_property(active, "volume_db", MUTED_VOLUME_DB, fade_seconds).set_trans(Tween.TRANS_SINE)
			_fade_tween.tween_callback(func() -> void:
				if not enabled or paused:
					active.stream_paused = true)
		else:
			active.volume_db = MUTED_VOLUME_DB
			active.stream_paused = true
		return

	# Enabled and unpaused: resume or start current_mood smoothly.
	if active.stream != null and _active_mood == current_mood and active.playing:
		active.stream_paused = false
		if fade_seconds > 0.0:
			_fade_tween = create_tween()
			_fade_tween.tween_property(active, "volume_db", DEFAULT_VOLUME_DB, fade_seconds).set_trans(Tween.TRANS_SINE)
		else:
			active.volume_db = DEFAULT_VOLUME_DB
	elif current_mood != &"":
		_play_mood(current_mood, fade_seconds)


func _stop_all(fade_seconds: float) -> void:
	_kill_tween()
	_active_mood = &""
	if not is_inside_tree() or fade_seconds <= 0.0:
		for p in _players:
			p.stop()
		return
	_fade_tween = create_tween().set_parallel()
	for p in _players:
		if p.playing:
			_fade_tween.tween_property(p, "volume_db", MUTED_VOLUME_DB, fade_seconds).set_trans(Tween.TRANS_SINE)
	_fade_tween.chain().tween_callback(func() -> void:
		for p in _players:
			p.stop())
