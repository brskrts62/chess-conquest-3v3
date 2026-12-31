class_name FairPlayGuard
extends RefCounted
## Anti-Googling focus guard for LoreConquest.
## Monitors tab/window focus loss ONLY while an active question is awaiting submission.
## Strike 1: warning notice + revokes the +2 speed bonus for the current turn.
## Strike 2+ (same match): invalidates and locks the current turn's answer.

var _enforcement_enabled: bool = true
var _question_active: bool = false
var _answer_submitted_this_turn: bool = false
var _match_violation_count: int = 0
var _turn_speed_bonus_revoked: bool = false
var _turn_answer_invalidated: bool = false
var _web_hook_installed: bool = false
var _last_web_event_seq: int = 0


func set_enforcement_enabled(enabled: bool) -> void:
	_enforcement_enabled = enabled
	if not enabled:
		_turn_speed_bonus_revoked = false
		_turn_answer_invalidated = false


func is_enforcement_enabled() -> bool:
	return _enforcement_enabled


func set_strict_enforcement(enabled: bool) -> void:
	set_enforcement_enabled(enabled)


func is_strict_enforcement() -> bool:
	return is_enforcement_enabled()


func configure_match_mode(is_online: bool, has_human_opponent: bool) -> void:
	set_enforcement_enabled(is_online and has_human_opponent)


func reset_match() -> void:
	_question_active = false
	_answer_submitted_this_turn = false
	_match_violation_count = 0
	_turn_speed_bonus_revoked = false
	_turn_answer_invalidated = false
	if OS.has_feature("web"):
		poll_web_focus_loss()


func begin_question() -> void:
	_question_active = true
	_answer_submitted_this_turn = false
	_turn_speed_bonus_revoked = false
	_turn_answer_invalidated = false
	if OS.has_feature("web"):
		install_web_visibility_hook()
		poll_web_focus_loss()


func mark_answer_submitted() -> void:
	_answer_submitted_this_turn = true
	_question_active = false


func end_question() -> void:
	_question_active = false
	_answer_submitted_this_turn = false


func on_focus_lost() -> Dictionary:
	if not _enforcement_enabled:
		return {"triggered": false, "enforcement_disabled": true}
	if not _question_active or _answer_submitted_this_turn:
		return {"triggered": false}

	_match_violation_count += 1
	if _match_violation_count == 1:
		_turn_speed_bonus_revoked = true
		return {
			"triggered": true,
			"strike": 1,
			"speed_bonus_revoked": true,
			"answer_invalidated": false,
			"message_key": "FAIR_PLAY_WARN_1",
		}

	_turn_speed_bonus_revoked = true
	_turn_answer_invalidated = true
	_answer_submitted_this_turn = true
	_question_active = false
	return {
		"triggered": true,
		"strike": _match_violation_count,
		"speed_bonus_revoked": true,
		"answer_invalidated": true,
		"message_key": "FAIR_PLAY_LOCKED_2",
	}


func get_fair_play_flags() -> Dictionary:
	if not _enforcement_enabled:
		return {
			"speed_bonus_revoked": false,
			"answer_invalidated": false,
			"strike_count": 0,
		}
	return {
		"speed_bonus_revoked": _turn_speed_bonus_revoked,
		"answer_invalidated": _turn_answer_invalidated,
		"strike_count": _match_violation_count,
	}


func get_match_violation_count() -> int:
	return _match_violation_count


func is_speed_bonus_revoked() -> bool:
	return _turn_speed_bonus_revoked


func is_answer_invalidated() -> bool:
	return _turn_answer_invalidated


func is_question_active() -> bool:
	return _question_active


func install_web_visibility_hook() -> void:
	if _web_hook_installed or not OS.has_feature("web"):
		return
	_web_hook_installed = true
	JavaScriptBridge.eval(
		"try{if(!window._lcFairPlayInstalled){window._lcFairPlayInstalled=true;window._lcFocusLossSeq=0;document.addEventListener('visibilitychange',function(){if(document.hidden){window._lcFocusLossSeq=(window._lcFocusLossSeq||0)+1;}});window.addEventListener('blur',function(){window._lcFocusLossSeq=(window._lcFocusLossSeq||0)+1;});}}catch(e){}",
		true
	)
	var cur: Variant = JavaScriptBridge.eval("try{return Number(window._lcFocusLossSeq||0);}catch(e){return 0;}", true)
	_last_web_event_seq = int(cur) if cur != null else 0


func poll_web_focus_loss() -> bool:
	if not OS.has_feature("web"):
		return false
	if not _web_hook_installed:
		install_web_visibility_hook()
	var cur: Variant = JavaScriptBridge.eval("try{return Number(window._lcFocusLossSeq||0);}catch(e){return 0;}", true)
	var seq: int = int(cur) if cur != null else 0
	if seq > _last_web_event_seq:
		_last_web_event_seq = seq
		return true
	return false
