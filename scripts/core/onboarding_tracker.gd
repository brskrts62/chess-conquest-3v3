class_name OnboardingTracker
extends RefCounted
## Tracks the 3 lightweight first-match onboarding tips (Turn 1, Turn 7, Turn 19)
## persisted to user://onboarding_state.json with safe in-memory fallback.

const DEFAULT_PATH: String = "user://onboarding_state.json"

const TIP_ACT1_ID: String = "act1_opening"
const TIP_ACT2_ID: String = "act2_team_war"
const TIP_ACT3_ID: String = "act3_golden_final"

var _state_path: String = DEFAULT_PATH
var _persistence_enabled: bool = true
var _disk_fallback_active: bool = false
var _seen_tips: Dictionary = {}


func configure_persistence(path: String = DEFAULT_PATH, enabled: bool = true) -> void:
	_state_path = path if not path.is_empty() else DEFAULT_PATH
	_persistence_enabled = enabled
	_disk_fallback_active = false


func load_state() -> bool:
	if not _persistence_enabled:
		return false
	if not FileAccess.file_exists(_state_path):
		return false
	var file := FileAccess.open(_state_path, FileAccess.READ)
	if file == null:
		_disk_fallback_active = true
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = parsed as Dictionary
	var raw_seen: Variant = data.get("seen_tips", {})
	if typeof(raw_seen) != TYPE_DICTIONARY:
		return false
	_seen_tips = (raw_seen as Dictionary).duplicate()
	return true


func save_state() -> bool:
	if not _persistence_enabled:
		return false
	var file := FileAccess.open(_state_path, FileAccess.WRITE)
	if file == null:
		_disk_fallback_active = true
		return false
	var payload: Dictionary = {
		"version": 1,
		"seen_tips": _seen_tips.duplicate(),
	}
	file.store_string(JSON.stringify(payload))
	file.close()
	_disk_fallback_active = false
	return true


func is_disk_fallback_active() -> bool:
	return _disk_fallback_active


func is_tip_seen(tip_id: String) -> bool:
	return bool(_seen_tips.get(tip_id, false))


func mark_tip_seen(tip_id: String) -> void:
	if tip_id.is_empty():
		return
	_seen_tips[tip_id] = true
	if _persistence_enabled:
		save_state()


func mark_turn_tip_seen(turn: int) -> void:
	var tip_id: String = _get_tip_id_for_turn(turn)
	if not tip_id.is_empty():
		mark_tip_seen(tip_id)


func should_show_tip_for_turn(turn: int) -> String:
	var tip_id: String = _get_tip_id_for_turn(turn)
	if tip_id.is_empty() or is_tip_seen(tip_id):
		return ""
	return _get_localization_key_for_tip(tip_id)


func reset_state(save_to_disk: bool = true) -> void:
	_seen_tips.clear()
	if save_to_disk and _persistence_enabled:
		save_state()


static func _get_tip_id_for_turn(turn: int) -> String:
	if turn == 1:
		return TIP_ACT1_ID
	if turn == 7:
		return TIP_ACT2_ID
	if turn == 19:
		return TIP_ACT3_ID
	return ""


static func _get_localization_key_for_tip(tip_id: String) -> String:
	match tip_id:
		TIP_ACT1_ID:
			return "TIP_ACT1_OPENING"
		TIP_ACT2_ID:
			return "TIP_ACT2_TEAM_WAR"
		TIP_ACT3_ID:
			return "TIP_ACT3_GOLDEN_FINAL"
	return ""
