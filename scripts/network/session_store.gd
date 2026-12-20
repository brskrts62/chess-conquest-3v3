class_name SessionStore
extends RefCounted
## Persists client reconnect session_token and last room metadata to user://session_state.json
## with a safe in-memory fallback when disk writes are unavailable (e.g. headless sandboxes).

const DEFAULT_PATH: String = "user://session_state.json"

var _state_path: String = DEFAULT_PATH
var _persistence_enabled: bool = true
var _disk_fallback_active: bool = false
var _memory_session: Dictionary = {}


func configure_persistence(path: String = DEFAULT_PATH, enabled: bool = true) -> void:
	_state_path = path if not path.is_empty() else DEFAULT_PATH
	_persistence_enabled = enabled
	_disk_fallback_active = false


func generate_token() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var chars := "abcdef0123456789"
	var out: String = ""
	for _i: int in range(24):
		out += chars.substr(rng.randi_range(0, chars.length() - 1), 1)
	return out


func get_or_create_token() -> String:
	var loaded: Dictionary = load_session()
	var existing: String = str(loaded.get("session_token", "")).strip_edges()
	if not existing.is_empty():
		return existing
	var created: String = generate_token()
	_memory_session["session_token"] = created
	if _persistence_enabled:
		save_session(
			created,
			str(_memory_session.get("room_code", "")),
			str(_memory_session.get("ws_url", "")),
			str(_memory_session.get("player_name", ""))
		)
	return created


func save_session(token: String, room_code: String = "", ws_url: String = "", player_name: String = "") -> bool:
	_memory_session = {
		"version": 1,
		"session_token": token,
		"room_code": room_code,
		"ws_url": ws_url,
		"player_name": player_name,
	}
	if not _persistence_enabled:
		return false
	var file := FileAccess.open(_state_path, FileAccess.WRITE)
	if file == null:
		_disk_fallback_active = true
		return false
	file.store_string(JSON.stringify(_memory_session))
	file.close()
	_disk_fallback_active = false
	return true


func load_session() -> Dictionary:
	if _persistence_enabled and FileAccess.file_exists(_state_path):
		var file := FileAccess.open(_state_path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				_memory_session = (parsed as Dictionary).duplicate(true)
	return _memory_session.duplicate(true)


func clear_session(save_to_disk: bool = true) -> void:
	_memory_session.clear()
	if save_to_disk and _persistence_enabled:
		var file := FileAccess.open(_state_path, FileAccess.WRITE)
		if file == null:
			_disk_fallback_active = true
			return
		file.store_string(JSON.stringify({}))
		file.close()


func is_disk_fallback_active() -> bool:
	return _disk_fallback_active
