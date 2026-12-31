extends SceneTree
## Headless unit & integration tests for v1.1-D:
## - RulesModal open/close, ESC dismissal, 4 tabs, TR/EN/RU content & 360x640 mobile portrait non-overflow
## - MainMenuView v1.1 version label & RulesModal opening
## - Rematch Series Score (OnlineMatchBridge): increments on win, persists across rematch & F5 reconnect, resets on Return to Lobby
## - HudPanel compact series badge & Match-Over Shareable Summary in TR/EN/RU
## Run: godot --headless --path . --script res://scripts/tests/test_phase11_d_guide_series_and_share.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const RulesModal = preload("res://scripts/ui/rules_modal.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 v1.1-D Guide, Series Score & Share Tests ===")
	_test_rules_modal_and_mobile_portrait()
	_test_series_score_rematch_reconnect_and_lobby_reset()
	_test_share_summary_and_localization_tr_en_ru()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)
	return true


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_rules_modal_and_mobile_portrait() -> void:
	var prev_locale: String = TranslationServer.get_locale()

	var host := Control.new()
	host.size = Vector2(360.0, 640.0)
	root.add_child(host)

	var modal := RulesModal.new()
	host.add_child(modal)
	modal.set_anchors_preset(Control.PRESET_TOP_LEFT)
	modal.size = Vector2(360.0, 640.0)
	modal.open_modal(0)

	_assert_true(
		modal.is_open()
		and modal.get_tab_count() == 4
		and modal._card_panel.custom_minimum_size.x <= 360.0
		and modal._scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"RulesModal opens on 360x640 mobile portrait without horizontal overflow"
	)

	var all_tabs_ok: bool = true
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		modal.refresh_texts()
		for t_idx: int in range(4):
			modal.select_tab(t_idx)
			var t_txt: String = modal.get_active_title_text()
			var b_txt: String = modal.get_active_body_text()
			if t_txt.is_empty() or b_txt.is_empty() or t_txt.begins_with("RULES_") or b_txt.begins_with("RULES_"):
				all_tabs_ok = false
	_assert_true(all_tabs_ok, "RulesModal renders all 4 tabs cleanly in TR, EN, and RU")

	# ESC key closes modal
	var esc_ev := InputEventKey.new()
	esc_ev.pressed = true
	esc_ev.keycode = KEY_ESCAPE
	modal._input(esc_ev)
	_assert_true(not modal.is_open(), "RulesModal closes on ESC key press")

	# MainMenuView v1.1 label & RulesModal integration
	var menu := MainMenuView.new()
	host.add_child(menu)
	menu._open_howto_modal()
	_assert_true(
		menu.get_version_text() == "v2.3.2" and menu.is_howto_open(),
		"MainMenuView displays v2.3.2 version label and opens RulesModal"
	)

	host.remove_child(menu)
	menu.free()
	host.remove_child(modal)
	modal.free()
	root.remove_child(host)
	host.free()
	TranslationServer.set_locale(prev_locale)


func _test_series_score_rematch_reconnect_and_lobby_reset() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("D11D", NetworkManager.TransportMode.WEBSOCKET, false)
	net.server_register_player(1, "HostAlpha", "tr", "D11D", "tok_h")
	net.server_register_player(2, "GuestBravo", "tr", "D11D", "tok_g")
	net.server_set_player_team(2, GameTypes.Team.BRAVO)

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	var roster: Dictionary = net.build_final_match_roster()
	bridge.host_start_match(roster, "tr")
	net.set_in_match(true)

	_assert_true(bridge.get_series_total_matches() == 0, "Series score starts at 0-0 for new room")

	# Simulate Alpha win (1-0)
	bridge._on_host_match_ended(GameTypes.Team.ALPHA, "score_victory")
	_assert_true(
		int(bridge.get_series_wins().get(GameTypes.Team.ALPHA, 0)) == 1
		and int(bridge.get_series_wins().get(GameTypes.Team.BRAVO, 0)) == 0,
		"Series score increments to Alpha 1 - 0 Bravo after Alpha wins"
	)

	# Rematch preserves series score
	var rm1: Dictionary = bridge.server_handle_rematch(1)
	_assert_true(
		bool(rm1.get("ok", false))
		and int(bridge.get_series_wins().get(GameTypes.Team.ALPHA, 0)) == 1
		and int(bridge.get_series_wins().get(GameTypes.Team.BRAVO, 0)) == 0,
		"Series score 1-0 is preserved across server_handle_rematch"
	)

	# Simulate Bravo win (1-1), then F5 reconnect
	bridge._on_host_match_ended(GameTypes.Team.BRAVO, "king_knockout")
	net.server_handle_peer_disconnected(2)
	net.server_register_player(88, "GuestBravo", "tr", "D11D", "tok_g")
	var rec_res: Dictionary = bridge.server_handle_reconnect_restore(88, "bravo_0", "GuestBravo")
	var client_bridge := OnlineMatchBridge.new()
	client_bridge.apply_reconnect_snapshot(rec_res.get("payload", {}))
	_assert_true(
		int(client_bridge.get_series_wins().get(GameTypes.Team.ALPHA, 0)) == 1
		and int(client_bridge.get_series_wins().get(GameTypes.Team.BRAVO, 0)) == 1,
		"F5 reconnect snapshot preserves 1-1 series score on client"
	)

	# HudPanel displays compact series badge when series > 0
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")
	var hud := HudPanel.new()
	var top: PanelContainer = hud.create_top_panel()
	var bottom: PanelContainer = hud.create_bottom_panel()
	root.add_child(top)
	root.add_child(bottom)
	hud.update_hud(1, TurnResolver.TurnPhase.SELECTION, 12.0, 12.0, 4, 4, GameTypes.PieceRole.KNIGHT, false, false, false, 0, "BOARD_SELECT_TARGET", GameTypes.Team.ALPHA)
	var snap: Dictionary = bridge.get_stage_snapshot()
	snap["local_piece_id"] = "alpha_0"
	snap["local_team"] = GameTypes.Team.ALPHA
	hud.update_stage_hud(snap)
	_assert_true(
		hud.is_series_badge_visible() and hud.get_series_badge_text() == (TranslationServer.translate("HUD_SERIES_SHORT_FMT") % [1, 1]),
		"HudPanel displays compact Series 1-1 badge in Top HUD"
	)
	root.remove_child(top)
	root.remove_child(bottom)
	top.free()
	bottom.free()
	TranslationServer.set_locale(prev_locale)

	# Return to Lobby resets series score to 0-0
	bridge.server_handle_return_to_lobby(1)
	_assert_true(
		bridge.get_series_total_matches() == 0,
		"Returning to lobby resets series score back to 0-0"
	)

	client_bridge.free()
	bridge.free()
	net.free()


func _test_share_summary_and_localization_tr_en_ru() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var series: Dictionary = {GameTypes.Team.ALPHA: 2, GameTypes.Team.BRAVO: 1}
	var all_share_ok: bool = true
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var summary_txt: String = MainScene.build_match_share_summary(
			GameTypes.Team.ALPHA,
			85,
			60,
			3,
			0,
			"MVP: HostAlpha (95)",
			"Turn 15: Alpha Queen -2 HP",
			series
		)
		if (
			summary_txt.find("85") == -1
			or summary_txt.find("60") == -1
			or summary_txt.find("MVP: HostAlpha") == -1
			or summary_txt.find("Turn 15") == -1
			or summary_txt.find("2 - 1") == -1
			or summary_txt.find(OnlineLobbyView.DEFAULT_WEB_INVITE_BASE_URL) == -1
		):
			all_share_ok = false
			printerr("Share summary incomplete for '%s':\n%s" % [loc, summary_txt])
	_assert_true(all_share_ok, "MainScene.build_match_share_summary produces complete share text with score, MVP, turning point, series & URL in TR/EN/RU")

	var keys: Array[String] = [
		"UI_BTN_RULES_SHORT", "RULES_MODAL_TITLE",
		"RULES_TAB_FLOW", "RULES_FLOW_TITLE", "RULES_FLOW_BODY",
		"RULES_TAB_AUCTION", "RULES_AUCTION_TITLE", "RULES_AUCTION_BODY",
		"RULES_TAB_PIECES", "RULES_PIECES_TITLE", "RULES_PIECES_BODY",
		"RULES_TAB_TEAM", "RULES_TEAM_TITLE", "RULES_TEAM_BODY",
		"MATCH_OVER_SERIES_FMT", "HUD_SERIES_SHORT_FMT",
		"UI_BTN_SHARE_RESULT", "SHARE_SCORE_LINE_FMT", "SHARE_PLAY_LINK_FMT",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for k: String in keys:
			var val: String = TranslationServer.translate(k)
			if val.is_empty() or val == k:
				all_ok = false
				printerr("[FAIL] Missing v1.1-D translation for '%s' in '%s'" % [k, loc])
		_assert_true(all_ok, "All v1.1-D localization keys translate cleanly in '%s'" % loc)

	TranslationServer.set_locale(prev_locale)
