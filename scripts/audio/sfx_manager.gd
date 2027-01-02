extends Node
## Procedural audio synthesizer and mute manager for Chess Conquest 3v3.
## Generates lightweight 16-bit PCM AudioStreamWAV sound effects in memory
## with zero external WAV assets required.

signal mute_changed(is_muted: bool)

const SAMPLE_RATE: int = 22050
const SETTINGS_PATH: String = "user://settings.cfg"
const SETTINGS_SECTION: String = "audio"
const SETTINGS_KEY_MUTED: String = "muted"
const SETTINGS_KEY_VOLUME: String = "volume"
const PLAYER_POOL_SIZE: int = 6

var _muted: bool = false
var _volume_linear: float = 0.85
var _streams: Dictionary = {}
var _material_profile: String = "obsidian"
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
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null:
		if theme_mgr.has_method("get_theme"):
			set_material_profile_for_theme(str(theme_mgr.call("get_theme")))
		if theme_mgr.has_signal("theme_changed"):
			theme_mgr.connect("theme_changed", Callable(self, "set_material_profile_for_theme"))


func _input(event: InputEvent) -> void:
	if not _is_web_env or _web_audio_unlocked:
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		if event.is_pressed():
			unlock_web_audio()


func unlock_web_audio() -> void:
	_web_audio_unlocked = true
	if _is_web_env and OS.has_feature("web"):
		JavaScriptBridge.eval(
			"try{if(window.AudioContext||window.webkitAudioContext){var Ctx=window.AudioContext||window.webkitAudioContext;if(!window._cc3v3AudioCtx){window._cc3v3AudioCtx=new Ctx();}if(window._cc3v3AudioCtx.state==='suspended'){window._cc3v3AudioCtx.resume();}}}catch(e){}",
			true
		)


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


func get_volume_linear() -> float:
	return _volume_linear


func set_volume_linear(vol: float, save_preference: bool = true) -> void:
	_volume_linear = clampf(vol, 0.0, 1.0)
	var db_val: float = linear_to_db(maxf(_volume_linear, 0.0001)) - 3.0
	for p: AudioStreamPlayer in _players:
		if p != null:
			p.volume_db = db_val
	if save_preference:
		var config := ConfigFile.new()
		config.load(SETTINGS_PATH)
		config.set_value(SETTINGS_SECTION, SETTINGS_KEY_VOLUME, _volume_linear)
		config.save(SETTINGS_PATH)


func toggle_mute() -> bool:
	set_muted(not _muted, true)
	return _muted


func get_stream(sfx_name: String) -> AudioStreamWAV:
	return _streams.get(sfx_name, null) as AudioStreamWAV


func play_tile_select() -> void:
	_play("tile_select")


func set_material_profile_for_theme(theme_id: String) -> void:
	match theme_id.strip_edges().to_lower():
		"classic_walnut":
			_material_profile = "wood"
		"veined_marble":
			_material_profile = "marble"
		"crystal_glass":
			_material_profile = "glass"
		_:
			_material_profile = "obsidian"


func get_active_material_profile() -> String:
	return _material_profile


func get_material_stream(base_name: String, profile: String = "") -> AudioStreamWAV:
	var target: String = _material_profile if profile.is_empty() else profile
	var mat_key: String = "%s_%s" % [base_name, target]
	if _streams.has(mat_key):
		return _streams[mat_key] as AudioStreamWAV
	return get_stream(base_name)


func play_piece_place() -> void:
	_play("piece_place_%s" % _material_profile)


func play_shield_break() -> void:
	_play("shield_break")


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
	_play("tile_capture_%s" % _material_profile)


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
		{"freq_start": 760.0, "freq_end": 580.0, "duration": 0.042, "gain": 0.22, "wave": "sine"},
	])
	_streams["piece_place"] = _build_marble_place_wav()
	_streams["piece_place_wood"] = _build_wood_place_wav()
	_streams["piece_place_marble"] = _build_marble_place_wav()
	_streams["piece_place_glass"] = _build_glass_place_wav()
	_streams["piece_place_obsidian"] = _build_obsidian_place_wav()
	_streams["shield_break"] = _build_shield_break_wav()
	_streams["question_open"] = _build_tone_wav([
		{"freq_start": 523.25, "freq_end": 523.25, "duration": 0.075, "gain": 0.21, "wave": "sine"},
		{"freq_start": 783.99, "freq_end": 783.99, "duration": 0.095, "gain": 0.23, "wave": "sine"},
	])
	_streams["answer_correct"] = _build_tone_wav([
		{"freq_start": 523.25, "freq_end": 523.25, "duration": 0.07, "gain": 0.23, "wave": "sine"},
		{"freq_start": 659.25, "freq_end": 659.25, "duration": 0.07, "gain": 0.25, "wave": "sine"},
		{"freq_start": 783.99, "freq_end": 783.99, "duration": 0.12, "gain": 0.27, "wave": "sine"},
	])
	_streams["answer_wrong"] = _build_tone_wav([
		{"freq_start": 185.0, "freq_end": 152.0, "duration": 0.10, "gain": 0.20, "wave": "sine"},
		{"freq_start": 146.83, "freq_end": 123.47, "duration": 0.12, "gain": 0.18, "wave": "sine"},
	])
	_streams["damage"] = _build_impact_wav(168.0, 52.0, 0.21, 0.34)
	_streams["victory"] = _build_chord_wav([523.25, 659.25, 783.99, 1046.50], 0.48, 0.30)
	_streams["defeat"] = _build_chord_wav([392.00, 311.13, 261.63], 0.46, 0.26)
	_streams["auction_start"] = _build_tone_wav([
		{"freq_start": 587.33, "freq_end": 587.33, "duration": 0.075, "gain": 0.21, "wave": "sine"},
		{"freq_start": 880.00, "freq_end": 880.00, "duration": 0.095, "gain": 0.23, "wave": "sine"},
	])
	_streams["auction_win"] = _build_tone_wav([
		{"freq_start": 659.25, "freq_end": 659.25, "duration": 0.07, "gain": 0.22, "wave": "sine"},
		{"freq_start": 830.61, "freq_end": 830.61, "duration": 0.07, "gain": 0.24, "wave": "sine"},
		{"freq_start": 987.77, "freq_end": 987.77, "duration": 0.10, "gain": 0.26, "wave": "sine"},
	])
	_streams["shield_gain"] = _build_tone_wav([
		{"freq_start": 587.33, "freq_end": 587.33, "duration": 0.06, "gain": 0.20, "wave": "sine"},
		{"freq_start": 880.00, "freq_end": 880.00, "duration": 0.06, "gain": 0.22, "wave": "sine"},
		{"freq_start": 1174.66, "freq_end": 1174.66, "duration": 0.08, "gain": 0.24, "wave": "sine"},
	])
	_streams["promotion"] = _build_tone_wav([
		{"freq_start": 523.25, "freq_end": 523.25, "duration": 0.06, "gain": 0.22, "wave": "sine"},
		{"freq_start": 659.25, "freq_end": 659.25, "duration": 0.06, "gain": 0.23, "wave": "sine"},
		{"freq_start": 783.99, "freq_end": 783.99, "duration": 0.06, "gain": 0.24, "wave": "sine"},
		{"freq_start": 1046.50, "freq_end": 1046.50, "duration": 0.11, "gain": 0.26, "wave": "sine"},
	])
	_streams["king_damage"] = _build_impact_wav(135.0, 42.0, 0.26, 0.38)
	_streams["tile_capture"] = _build_impact_wav(210.0, 74.0, 0.15, 0.30)
	_streams["tile_capture_wood"] = _build_impact_wav(240.0, 96.0, 0.13, 0.28)
	_streams["tile_capture_marble"] = _build_impact_wav(320.0, 110.0, 0.15, 0.32)
	_streams["tile_capture_glass"] = _build_glass_place_wav(0.16, 1.18)
	_streams["tile_capture_obsidian"] = _build_impact_wav(155.0, 52.0, 0.19, 0.36)
	_streams["defense_block"] = _build_tone_wav([
		{"freq_start": 320.00, "freq_end": 220.00, "duration": 0.08, "gain": 0.22, "wave": "triangle"},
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


func _build_marble_place_wav() -> AudioStreamWAV:
	var duration: float = 0.095
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var phase_low: float = 0.0
	var phase_tap: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(maxi(1, count - 1))
		var freq_low: float = lerpf(145.0, 62.0, pow(t, 0.55))
		var freq_tap: float = lerpf(920.0, 380.0, pow(t, 0.4))
		phase_low += TAU * freq_low / float(SAMPLE_RATE)
		phase_tap += TAU * freq_tap / float(SAMPLE_RATE)
		var thud: float = sin(phase_low) * exp(-t * 14.0) * 0.72
		var tap: float = sin(phase_tap) * exp(-t * 36.0) * 0.28
		var sample_val: int = clampi(int((thud + tap) * 0.34 * 32767.0), -32767, 32767)
		pcm.encode_s16(i * 2, sample_val)
	return _wrap_pcm_wav(pcm)


func _build_wood_place_wav() -> AudioStreamWAV:
	var duration: float = 0.085
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var p_body: float = 0.0
	var p_click: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(maxi(1, count - 1))
		p_body += TAU * lerpf(235.0, 102.0, pow(t, 0.5)) / float(SAMPLE_RATE)
		p_click += TAU * lerpf(680.0, 310.0, pow(t, 0.45)) / float(SAMPLE_RATE)
		var body: float = sin(p_body) * exp(-t * 18.0) * 0.76
		var knock: float = sin(p_click) * exp(-t * 38.0) * 0.24
		pcm.encode_s16(i * 2, clampi(int((body + knock) * 0.34 * 32767.0), -32767, 32767))
	return _wrap_pcm_wav(pcm)


func _build_glass_place_wav(duration: float = 0.125, pitch_mult: float = 1.0) -> AudioStreamWAV:
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var p1: float = 0.0
	var p2: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(maxi(1, count - 1))
		p1 += TAU * (1680.0 * pitch_mult) / float(SAMPLE_RATE)
		p2 += TAU * (2520.0 * pitch_mult) / float(SAMPLE_RATE)
		var ring: float = (sin(p1) * 0.62 + sin(p2) * 0.28) * exp(-t * 11.5)
		pcm.encode_s16(i * 2, clampi(int(ring * 0.24 * 32767.0), -32767, 32767))
	return _wrap_pcm_wav(pcm)


func _build_obsidian_place_wav() -> AudioStreamWAV:
	var duration: float = 0.12
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var p_sub: float = 0.0
	var p_ov: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(maxi(1, count - 1))
		p_sub += TAU * lerpf(118.0, 48.0, pow(t, 0.6)) / float(SAMPLE_RATE)
		p_ov += TAU * lerpf(840.0, 460.0, pow(t, 0.5)) / float(SAMPLE_RATE)
		var sub: float = sin(p_sub) * exp(-t * 11.0) * 0.80
		var ov: float = sin(p_ov) * exp(-t * 28.0) * 0.20
		pcm.encode_s16(i * 2, clampi(int((sub + ov) * 0.36 * 32767.0), -32767, 32767))
	return _wrap_pcm_wav(pcm)


func _build_shield_break_wav() -> AudioStreamWAV:
	var duration: float = 0.24
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var p1: float = 0.0
	var p2: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 91823
	for i: int in range(count):
		var t: float = float(i) / float(maxi(1, count - 1))
		var f1: float = lerpf(1480.0, 420.0, pow(t, 0.65))
		var f2: float = lerpf(2120.0, 660.0, pow(t, 0.8))
		p1 += TAU * f1 / float(SAMPLE_RATE)
		p2 += TAU * f2 / float(SAMPLE_RATE)
		var chime: float = (sin(p1) * 0.52 + sin(p2) * 0.30) * exp(-t * 7.5)
		var sparkle: float = rng.randf_range(-1.0, 1.0) * 0.18 * exp(-t * 14.0)
		var sample_val: int = clampi(int((chime + sparkle) * 0.28 * 32767.0), -32767, 32767)
		pcm.encode_s16(i * 2, sample_val)
	return _wrap_pcm_wav(pcm)


func _build_chord_wav(freqs: Array[float], duration: float, gain: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var phases: Array[float] = []
	phases.resize(freqs.size())
	var attack_samples: int = mini(count / 6, int(0.015 * float(SAMPLE_RATE)))
	for i: int in range(count):
		var t: float = float(i) / float(maxi(1, count - 1))
		var mix: float = 0.0
		for fi: int in range(freqs.size()):
			phases[fi] = fmod(phases[fi] + TAU * freqs[fi] / float(SAMPLE_RATE), TAU)
			mix += sin(phases[fi])
		if not freqs.is_empty():
			mix /= float(freqs.size())
		var env: float = float(i) / float(attack_samples) if (i < attack_samples and attack_samples > 0) else pow(maxf(0.0, 1.0 - t), 1.35)
		var sample_val: int = clampi(int(mix * env * gain * 32767.0), -32767, 32767)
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
