extends SceneTree

const GameTypes = preload("res://scripts/core/game_types.gd")
const AuctionPanel = preload("res://scripts/ui/auction_panel.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v2.0.3 Modals, Glyphs & Lobby Sync Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_invariants()
	await _test_compact_auction_modal()
	await _test_compact_match_over_and_answers_modal()
	_test_badge_glyph_cleanup()
	await _test_lobby_format_template_seat_sync()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V20_3_TESTS_PASSED")
	quit(0)


func _test_invariants() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")


func _test_compact_auction_modal() -> void:
	root.size = Vector2i(1280, 720)
	var ap := AuctionPanel.new()
	root.add_child(ap)
	ap.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ap.size = Vector2(1280, 720)
	ap.open_panel("D5", 25, false)
	await process_frame
	await process_frame

	var rect: Rect2 = ap._card_panel.get_global_rect()
	_assert(rect.size.x <= 580.0, "AuctionPanel width <= 580px at 1280x720 (got %.1f)" % rect.size.x)
	_assert(rect.size.y <= 460.0, "AuctionPanel height <= 460px at 1280x720 (got %.1f)" % rect.size.y)
	_assert(rect.position.y >= 0.0 and rect.end.y <= 720.0, "AuctionPanel fits vertically inside 1280x720")

	root.remove_child(ap)
	ap.free()


func _test_compact_match_over_and_answers_modal() -> void:
	root.size = Vector2i(1280, 720)
	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	await process_frame
	await process_frame

	var sample_history: Array = []
	for i: int in range(6):
		sample_history.append({
			"turn": i + 1,
			"question_id": "q_sample_%d" % i,
			"question_type": "multiple_choice",
			"player_answer": 0,
			"correct_answer": 0 if (i % 2 == 0) else 1,
			"is_correct": (i % 2 == 0),
			"is_final": false,
		})

	scene._cached_match_over_stats = {
		"seats": {
			"alpha_0": {
				"team": GameTypes.Team.ALPHA,
				"role": GameTypes.PieceRole.KNIGHT,
				"name": "Player",
				"score": 45,
				"correct": 3,
				"answered": 6,
				"answer_history": sample_history,
			}
		}
	}
	scene._match_over_winner_team = GameTypes.Team.ALPHA
	scene._match_over_reason = "king_knockout"
	scene._match_over_overlay.visible = true
	scene._match_over_tab_row.visible = true
	scene._mvp_panel.visible = true
	scene._turning_point_panel.visible = true
	scene._return_lobby_button.visible = false
	scene._update_match_over_card_width()
	scene._select_match_over_tab(1)
	await process_frame
	await process_frame

	var card_rect: Rect2 = scene._match_over_card.get_global_rect()
	var win_rect: Rect2 = scene._winner_label.get_global_rect()
	_assert(card_rect.size.x <= 880.0, "MatchOver card width <= 880px at 1280x720 (got %.1f)" % card_rect.size.x)
	_assert(card_rect.position.y >= -2.0 and card_rect.end.y <= 722.0, "MatchOver card fits vertically inside 1280x720 (pos=%.1f, end=%.1f)" % [card_rect.position.y, card_rect.end.y])
	_assert(win_rect.position.y >= 0.0 and win_rect.end.y <= 720.0, "MatchOver winner header is visible and not clipped (y=%.1f)" % win_rect.position.y)

	var scroll_rect: Rect2 = scene._answers_scroll.get_global_rect()
	_assert(scroll_rect.size.y >= 220.0, "Cevaplarım scroll area height >= 220px (got %.1f)" % scroll_rect.size.y)

	var share_y: float = scene._share_result_button.get_global_rect().position.y
	var play_y: float = scene._play_again_button.get_global_rect().position.y
	var menu_y: float = scene._main_menu_button.get_global_rect().position.y
	_assert(absf(share_y - play_y) <= 4.0 and absf(play_y - menu_y) <= 4.0, "Bottom action buttons share single horizontal row (y=%.1f, %.1f, %.1f)" % [share_y, play_y, menu_y])

	root.remove_child(scene)
	scene.free()


func _test_badge_glyph_cleanup() -> void:
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	var prev_locale: String = TranslationServer.get_locale()
	for loc: String in ["tr", "en", "ru"]:
		if locale_mgr != null:
			locale_mgr.call("set_locale", loc, false)
		else:
			TranslationServer.set_locale(loc)
		for key: String in ["REVEAL_BADGE_CORRECT", "REVEAL_BADGE_WRONG", "REVEAL_BADGE_NONE"]:
			var txt: String = TranslationServer.translate(key)
			_assert(not txt.contains("✓") and not txt.contains("✗"), "%s (%s) contains no unsupported box glyphs (got '%s')" % [key, loc, txt])
			_assert(not txt.is_empty() and txt != key, "%s (%s) translates cleanly" % [key, loc])

	if locale_mgr != null:
		locale_mgr.call("set_locale", prev_locale, false)
	else:
		TranslationServer.set_locale(prev_locale)


func _test_lobby_format_template_seat_sync() -> void:
	root.size = Vector2i(1280, 720)
	var lobby := OnlineLobbyView.new()
	root.add_child(lobby)
	lobby.set_anchors_preset(Control.PRESET_TOP_LEFT)
	lobby.size = Vector2(1280, 720)
	lobby.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PUBLIC)
	await process_frame

	lobby._on_format_preset_pressed(GameTypes.LobbyFormatPreset.FORMAT_1V1)
	await process_frame

	_assert(lobby._room_info_label.text.contains("1v1"), "Selecting 1v1 updates room info label to 1v1 (got '%s')" % lobby._room_info_label.text)

	var open_count: int = 0
	var locked_count: int = 0
	for sid: String in lobby._seat_buttons.keys():
		var btn: Button = lobby._seat_buttons[sid] as Button
		if btn.text.contains(TranslationServer.translate("LOBBY_SEAT_OPEN")):
			open_count += 1
		elif btn.text.contains(TranslationServer.translate("LOBBY_SEAT_LOCKED")):
			locked_count += 1
	_assert(open_count == 2 and locked_count == 4, "1v1 preview shows 2 open seats and 4 locked seats (open=%d, locked=%d)" % [open_count, locked_count])

	# Switching between Public Lobby and Private Room preserves format/preview sync
	lobby._set_room_entry_mode(OnlineLobbyView.LobbyEntryMode.PRIVATE)
	await process_frame
	_assert(lobby._room_info_label.text.contains("1v1"), "Switching to Private Room keeps 1v1 template synced")

	root.remove_child(lobby)
	lobby.free()
