extends Node
## Procedural audio synthesizer and mute manager for Chess Conquest 3v3.
## Generates lightweight 16-bit PCM AudioStreamWAV sound effects in memory
## with zero external WAV assets required.

signal mute_changed(is_muted: bool)

const SAMPLE_RATE: int = 22050
const SETTINGS_PATH: String = "user://settings.cfg"
const SETTINGS_SECTION: String = "audio"
const SETTINGS_KEY_MUTED: String = "muted"
const PLAYER_POOL_SIZE: int = 4

var _muted: bool = false
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _is_web_env: bool = OS.has_feature("web")
var _web_audio_unlocked: bool = not OS.has_feature("web")


func _init() -> void:
	_build_all_streams()


func _ready() -> void:
	_load_mute_preference()
	for i: int in range(PLAYER_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		player.volume_db = -6.0
		add_child(player)
		_players.append(player)


func _input(event: InputEvent) -> void:
	if not _is_web_env or _web_audio_unlocked:
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		if event.is_pressed():
			unlock_web_audio()


func unlock_web_audio() -> void:
	_web_audio_unlocked = true


func is_web_audio_unlocked() -> bool:
	return _web_audio_unlocked


func configure_web_env_for_test(is_web: bool, unlocked: bool = false) -> void:
	_is_web_env = is_web
	_web_audio_unlocked = unlocked if is_web else true


func can_play_audio() -> bool:
	if _muted or _players.is_empty() or not is_inside_tree():
		return false
	if _is_web_env and not _web_audio_unlocked:
		return false
	return true


func is_muted() -> bool:
	return _muted


func set_muted(muted: bool, save_preference: bool = true) -> void:
	var changed: bool = _muted != muted
	_muted = muted
	if save_preference:
		_save_mute_preference(muted)
	if changed:
		mute_changed.emit(_muted)


func toggle_mute() -> bool:
	set_muted(not _muted, true)
	return _muted


func get_stream(sfx_name: String) -> AudioStreamWAV:
	return _streams.get(sfx_name, null) as AudioStreamWAV


func play_tile_select() -> void:
	_play("tile_select")


func play_question_open() -> void:
	_play("question_open")


func play_answer_correct() -> void:
	_play("answer_correct")


func play_answer_wrong() -> void:
	_play("answer_wrong")


func play_damage() -> void:
	_play("damage")


func play_victory() -> void:
	_play("victory")


func play_defeat() -> void:
	_play("defeat")


func play_auction_start() -> void:
	_play("auction_start")


func play_auction_win() -> void:
	_play("auction_win")


func play_shield_gain() -> void:
	_play("shield_gain")


func play_promotion() -> void:
	_play("promotion")


func play_king_damage() -> void:
	_play("king_damage")


func play_tile_capture() -> void:
	_play("tile_capture")


func play_defense_block() -> void:
	_play("defense_block")


func play_team_signal() -> void:
	_play("team_signal")


func _play(sfx_name: String) -> void:
	if not can_play_audio():
		return
	var stream: AudioStreamWAV = get_stream(sfx_name)
	if stream == null:
		return
	var player: AudioStreamPlayer = _players[_pool_cursor % _players.size()]
	_pool_cursor += 1
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	if player.playing:
		player.stop()
	player.stream = stream
	player.play()


func _build_all_streams() -> void:
	_streams["tile_select"] = _build_tone_wav([
		{"freq_start": 680.0, "freq_end": 520.0, "duration": 0.055, "gain": 0.28, "wave": "sine"},
	])
	_streams["question_open"] = _build_tone_wav([
		{"freq_start": 523.25, "freq_end": 523.25, "duration": 0.08, "gain": 0.22, "wave": "sine"},
		{"freq_start": 783.99, "freq_end": 783.99, "duration": 0.09, "gain": 0.24, "wave": "sine"},
	])
	_streams["answer_correct"] = _build_tone_wav([
		{"freq_start": 523.25, "freq_end": 523.25, "duration": 0.075, "gain": 0.24, "wave": "sine"},
		{"freq_start": 659.25, "freq_end": 659.25, "duration": 0.075, "gain": 0.26, "wave": "sine"},
		{"freq_start": 783.99, "freq_end": 783.99, "duration": 0.11, "gain": 0.28, "wave": "sine"},
	])
	_streams["answer_wrong"] = _build_tone_wav([
		{"freq_start": 196.0, "freq_end": 164.81, "duration": 0.11, "gain": 0.24, "wave": "triangle"},
		{"freq_start": 155.56, "freq_end": 130.81, "duration": 0.13, "gain": 0.24, "wave": "triangle"},
	])
	_streams["damage"] = _build_impact_wav(180.0, 58.0, 0.20, 0.34)
	_streams["victory"] = _build_tone_wav([
		{"freq_start": 523.25, "freq_end": 523.25, "duration": 0.10, "gain": 0.24, "wave": "sine"},
		{"freq_start": 659.25, "freq_end": 659.25, "duration": 0.10, "gain": 0.25, "wave": "sine"},
		{"freq_start": 783.99, "freq_end": 783.99, "duration": 0.11, "gain": 0.26, "wave": "sine"},
		{"freq_start": 1046.50, "freq_end": 1046.50, "duration": 0.21, "gain": 0.28, "wave": "sine"},
	])
	_streams["defeat"] = _build_tone_wav([
		{"freq_start": 392.00, "freq_end": 392.00, "duration": 0.13, "gain": 0.22, "wave": "triangle"},
		{"freq_start": 311.13, "freq_end": 311.13, "duration": 0.14, "gain": 0.22, "wave": "triangle"},
		{"freq_start": 261.63, "freq_end": 233.08, "duration": 0.19, "gain": 0.24, "wave": "triangle"},
	])
	_streams["auction_start"] = _build_tone_wav([
		{"freq_start": 587.33, "freq_end": 587.33, "duration": 0.08, "gain": 0.22, "wave": "sine"},
		{"freq_start": 880.00, "freq_end": 880.00, "duration": 0.09, "gain": 0.24, "wave": "sine"},
	])
	_streams["auction_win"] = _build_tone_wav([
		{"freq_start": 659.25, "freq_end": 659.25, "duration": 0.075, "gain": 0.23, "wave": "sine"},
		{"freq_start": 830.61, "freq_end": 830.61, "duration": 0.075, "gain": 0.24, "wave": "sine"},
		{"freq_start": 987.77, "freq_end": 987.77, "duration": 0.09, "gain": 0.26, "wave": "sine"},
	])
	_streams["shield_gain"] = _build_tone_wav([
		{"freq_start": 587.33, "freq_end": 587.33, "duration": 0.06, "gain": 0.20, "wave": "sine"},
		{"freq_start": 880.00, "freq_end": 880.00, "duration": 0.06, "gain": 0.22, "wave": "sine"},
		{"freq_start": 1174.66, "freq_end": 1174.66, "duration": 0.07, "gain": 0.24, "wave": "sine"},
	])
	_streams["promotion"] = _build_tone_wav([
		{"freq_start": 523.25, "freq_end": 523.25, "duration": 0.06, "gain": 0.22, "wave": "sine"},
		{"freq_start": 659.25, "freq_end": 659.25, "duration": 0.06, "gain": 0.23, "wave": "sine"},
		{"freq_start": 783.99, "freq_end": 783.99, "duration": 0.06, "gain": 0.24, "wave": "sine"},
		{"freq_start": 1046.50, "freq_end": 1046.50, "duration": 0.09, "gain": 0.26, "wave": "sine"},
	])
	_streams["king_damage"] = _build_impact_wav(150.0, 44.0, 0.24, 0.36)
	_streams["tile_capture"] = _build_tone_wav([
		{"freq_start": 440.00, "freq_end": 440.00, "duration": 0.06, "gain": 0.20, "wave": "sine"},
		{"freq_start": 659.25, "freq_end": 659.25, "duration": 0.07, "gain": 0.22, "wave": "sine"},
	])
	_streams["defense_block"] = _build_tone_wav([
		{"freq_start": 320.00, "freq_end": 220.00, "duration": 0.09, "gain": 0.24, "wave": "triangle"},
		{"freq_start": 440.00, "freq_end": 440.00, "duration": 0.06, "gain": 0.18, "wave": "sine"},
	])
	_streams["team_signal"] = _build_tone_wav([
		{"freq_start": 740.00, "freq_end": 740.00, "duration": 0.05, "gain": 0.20, "wave": "sine"},
		{"freq_start": 987.77, "freq_end": 987.77, "duration": 0.06, "gain": 0.20, "wave": "sine"},
	])


func _build_tone_wav(notes: Array[Dictionary]) -> AudioStreamWAV:
	var total_samples: int = 0
	for note: Dictionary in notes:
		total_samples += maxi(1, int(float(note.get("duration", 0.08)) * float(SAMPLE_RATE)))

	var pcm := PackedByteArray()
	pcm.resize(total_samples * 2)

	var write_idx: int = 0
	var phase: float = 0.0
	for note: Dictionary in notes:
		var dur: float = float(note.get("duration", 0.08))
		var count: int = maxi(1, int(dur * float(SAMPLE_RATE)))
		var f0: float = float(note.get("freq_start", 440.0))
		var f1: float = float(note.get("freq_end", f0))
		var gain: float = float(note.get("gain", 0.25))
		var wave_type: String = str(note.get("wave", "sine"))
		var attack_samples: int = mini(count / 4, int(0.008 * float(SAMPLE_RATE)))

		for i: int in range(count):
			var t: float = float(i) / float(maxi(1, count - 1))
			var freq: float = lerpf(f0, f1, t)
			phase += TAU * freq / float(SAMPLE_RATE)
			if phase > TAU:
				phase = fmod(phase, TAU)

			var raw_sample: float = 0.0
			if wave_type == "triangle":
				raw_sample = 2.0 * absf(2.0 * (phase / TAU - floorf(phase / TAU + 0.5))) - 1.0
			else:
				raw_sample = sin(phase)

			var env: float = 1.0
			if i < attack_samples and attack_samples > 0:
				env = float(i) / float(attack_samples)
			else:
				env = pow(maxf(0.0, 1.0 - t), 1.4)

			var sample_val: int = clampi(int(raw_sample * env * gain * 32767.0), -32767, 32767)
			pcm.encode_s16(write_idx * 2, sample_val)
			write_idx += 1

	return _wrap_pcm_wav(pcm)


func _build_impact_wav(freq_start: float, freq_end: float, duration: float, gain: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)

	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 54321

	for i: int in range(count):
		var t: float = float(i) / float(maxi(1, count - 1))
		var freq: float = lerpf(freq_start, freq_end, pow(t, 0.7))
		phase += TAU * freq / float(SAMPLE_RATE)
		if phase > TAU:
			phase = fmod(phase, TAU)

		var tone: float = sin(phase) * 0.78
		var noise: float = rng.randf_range(-1.0, 1.0) * 0.22 * exp(-t * 9.0)
		var env: float = exp(-t * 4.5)
		var sample_val: int = clampi(int((tone + noise) * env * gain * 32767.0), -32767, 32767)
		pcm.encode_s16(i * 2, sample_val)

	return _wrap_pcm_wav(pcm)


func _wrap_pcm_wav(pcm: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav


func _load_mute_preference() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	if config.has_section_key(SETTINGS_SECTION, SETTINGS_KEY_MUTED):
		_muted = bool(config.get_value(SETTINGS_SECTION, SETTINGS_KEY_MUTED, false))


func _save_mute_preference(muted: bool) -> void:
	var config := ConfigFile.new()
	if FileAccess.file_exists(SETTINGS_PATH):
		config.load(SETTINGS_PATH)
	config.set_value(SETTINGS_SECTION, SETTINGS_KEY_MUTED, muted)
	config.save(SETTINGS_PATH)
