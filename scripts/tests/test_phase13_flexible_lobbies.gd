extends SceneTree
## Phase 13 Automated Test Suite:
## Verifies v1.3 Flexible Online Private Lobbies (1v1, 2v2, 2v1, seat locking),
## asymmetric engine parity, solo-team immediate lock & permanent captaincy,
## rematch/reconnect preservation, temporary 2D default, and v1.3 version label.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const RoleSelectView = preload("res://scripts/ui/role_select_view.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
const LocaleManagerScript = preload("res://scripts/localization/locale_manager.gd")
const LocalizationEmbedded = preload("res://scripts/core/localization_embedded.gd")

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	print("=== Chess Conquest 3v3 Phase 13 Flexible Lobbies Tests ===")
	_test_1v1_botless_board_and_solo_act2_lock()
	_test_2v1_asymmetric_act1_order_fair_quiz_and_stats()
	_test_lobby_seat_modes_presets_lock_guard_and_fill_bots()
	_test_rematch_and_reconnect_preserve_flexible_rosters()
	_test_2d_default_v13_label_and_local_quick_match_formats()
	_test_v13b_desync_fix_presets_invite_and_mobile_layout()
	_test_web_localization_fallback_and_key_resolution()
	print("=== Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		printerr("[FAIL] %s" % label)


func _test_1v1_botless_board_and_solo_act2_lock() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("F1V1", NetworkManager.TransportMode.WEBSOCKET, false)
	net.server_register_player(1, "AlphaHost", "tr", "F1V1", "tok_a")
	net.server_register_player(2, "BravoGuest", "tr", "F1V1", "tok_b")
	net.server_set_player_role(1, GameTypes.PieceRole.KNIGHT)
	net.server_apply_format_preset(1, GameTypes.LobbyFormatPreset.FORMAT_1V1)

	var roster: Dictionary = net.build_final_match_roster()
	var alpha_ids: Array = roster.get("alpha_piece_ids", [])
	var bravo_ids: Array = roster.get("bravo_piece_ids", [])
	var seats: Dictionary = roster.get("seats", {})

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	var err: Error = bridge.host_start_match(roster, "tr")
	var mm: MatchManager = bridge.get_host_match_manager()
	var board: BoardState = mm.get_board()

	var total_pieces: int = board.get_all_piece_ids().size()
	var alpha_king := board.get_king_tile(GameTypes.Team.ALPHA)
	var bravo_king := board.get_king_tile(GameTypes.Team.BRAVO)

	_assert_true(
		err == OK
		and alpha_ids.size() == 1 and bravo_ids.size() == 1 and seats.size() == 2
		and total_pieces == 2
		and alpha_king != null and alpha_king.king_hp == GameTypes.KING_INITIAL_HP
		and bravo_king != null and bravo_king.king_hp == GameTypes.KING_INITIAL_HP,
		"1v1 botless match spawns exactly 2 pieces + 2 Kings (4 HP each)"
	)

	# Act 2 solo team: permanent captain & immediate lock on single click
	board.current_turn = GameTypes.ACT_2_START_TURN # Turn 7 (Alpha attacking)
	mm._enter_phase(TurnResolver.TurnPhase.SELECTION)
	mm._elect_initial_captains_for_act2()
	var cap_transfer_res: Dictionary = mm.request_captain_transfer("alpha_0")
	var vote_res: Dictionary = mm.submit_team_move_vote("alpha_0", "alpha_0", Vector2i(1, 2))

	# HUD hides Change Leader for solo team
	var hud := HudPanel.new()
	var top := hud.create_top_panel()
	var bot := hud.create_bottom_panel()
	root.add_child(top)
	root.add_child(bot)
	hud.update_hud(7, TurnResolver.TurnPhase.SELECTION, 18.0, 18.0, 4, 4, GameTypes.PieceRole.KNIGHT, false, false, false, 0, "BOARD_ACT2_TEAM_VOTE", GameTypes.Team.ALPHA)
	var snap: Dictionary = mm.get_stage_snapshot()
	snap["local_piece_id"] = "alpha_0"
	snap["local_team"] = GameTypes.Team.ALPHA
	hud.update_stage_hud(snap)

	_assert_true(
		not bool(cap_transfer_res.get("ok", true)) and str(cap_transfer_res.get("reason", "")) == "solo_team"
		and bool(vote_res.get("accepted", false)) and bool(vote_res.get("locked", false))
		and str(vote_res.get("locked_by", "")) == "solo_player"
		and not hud.is_captain_transfer_visible(),
		"1v1 solo team has permanent captain, hides Change Leader in HUD, and locks Act 2 move immediately"
	)

	root.remove_child(top)
	root.remove_child(bot)
	top.free()
	bot.free()
	bridge.free()
	net.free()


func _test_2v1_asymmetric_act1_order_fair_quiz_and_stats() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("F2V1", NetworkManager.TransportMode.WEBSOCKET, false)
	net.server_register_player(1, "Alpha1", "en", "F2V1", "tok_1")
	net.server_register_player(2, "Bravo1", "en", "F2V1", "tok_2")
	net.server_register_player(3, "Alpha2", "en", "F2V1", "tok_3")
	net.server_set_player_team(3, GameTypes.Team.ALPHA)
	net.server_set_seat_mode(1, "bravo_1", GameTypes.SEAT_MODE_LOCKED)
	net.server_set_seat_mode(1, "bravo_2", GameTypes.SEAT_MODE_LOCKED)
	net.server_set_seat_mode(1, "alpha_2", GameTypes.SEAT_MODE_LOCKED)

	var roster: Dictionary = net.build_final_match_roster()
	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "en")
	var mm: MatchManager = bridge.get_host_match_manager()
	var board: BoardState = mm.get_board()

	# Act 1 alternating turns for 2v1: alpha_0 -> bravo_0 -> alpha_1 -> bravo_0 -> alpha_0 -> bravo_0
	var expected_order: Array[String] = ["alpha_0", "bravo_0", "alpha_1", "bravo_0", "alpha_0", "bravo_0"]
	var actual_order: Array[String] = []
	for t: int in range(1, 7):
		board.current_turn = t
		actual_order.append(mm.get_active_piece_id())

	_assert_true(
		actual_order == expected_order,
		"2v1 Act 1 alternates strictly Alpha/Bravo: %s" % str(actual_order)
	)

	# Fair quiz resolution: 1/1 (100%) vs 1/2 (50%) -> 100% wins
	var q_id: String = ""
	var bank := mm.get_question_bank()
	for q_var: Variant in bank._questions_by_id.values():
		var qd: Dictionary = q_var as Dictionary
		if str(qd.get("type", "")) == "multiple_choice":
			q_id = str(qd.get("id", ""))
			break
	var correct_ans: int = int(bank.get_question_raw(q_id).get("correct_index", 0))
	var wrong_ans: int = (correct_ans + 1) % 4

	var answers_100_vs_50: Dictionary = {
		"alpha_0": {"answer": correct_ans, "response_time_ms": 1000},
		"alpha_1": {"answer": wrong_ans, "response_time_ms": 1000},
		"bravo_0": {"answer": correct_ans, "response_time_ms": 3000},
	}
	var a_stats_50: Dictionary = mm.turn_resolver.score_team_answers(board, bank, q_id, GameTypes.Team.ALPHA, answers_100_vs_50)
	var b_stats_100: Dictionary = mm.turn_resolver.score_team_answers(board, bank, q_id, GameTypes.Team.BRAVO, answers_100_vs_50)
	var cmp_ratio: int = mm.turn_resolver.compare_team_answers(bank, q_id, a_stats_50, b_stats_100)

	# 1/1 (100%, 1500ms) vs 2/2 (100%, 3000ms) -> speed tiebreaker awards Bravo
	var answers_tie_speed: Dictionary = {
		"alpha_0": {"answer": correct_ans, "response_time_ms": 3000},
		"alpha_1": {"answer": correct_ans, "response_time_ms": 3000},
		"bravo_0": {"answer": correct_ans, "response_time_ms": 1500},
	}
	var a_stats_100: Dictionary = mm.turn_resolver.score_team_answers(board, bank, q_id, GameTypes.Team.ALPHA, answers_tie_speed)
	var b_stats_fast: Dictionary = mm.turn_resolver.score_team_answers(board, bank, q_id, GameTypes.Team.BRAVO, answers_tie_speed)
	var cmp_speed: int = mm.turn_resolver.compare_team_answers(bank, q_id, a_stats_100, b_stats_fast)

	var stats_dict: Dictionary = mm.get_match_stats().to_dict()
	var stats_seats: Dictionary = stats_dict.get("seats", {})

	_assert_true(
		cmp_ratio < 0 and cmp_speed < 0
		and stats_seats.size() == 3
		and str(stats_dict.get("format_label", "")) == "2v1",
		"2v1 fair quiz gives 100%% > 50%%, triggers speed tiebreaker on 1/1 vs 2/2, and MatchStats shows 3 players (2v1)"
	)

	bridge.free()
	net.free()


func _test_lobby_seat_modes_presets_lock_guard_and_fill_bots() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("MODE", NetworkManager.TransportMode.WEBSOCKET, false)
	net.server_register_player(1, "Host", "tr", "MODE", "tok_h")

	# Non-host cannot change seat mode
	var non_host_deny: Dictionary = net.server_cycle_seat_mode(99, "bravo_0")
	# Host cycles bravo_0: open -> bot -> locked -> open
	var c1: Dictionary = net.server_cycle_seat_mode(1, "bravo_0")
	var c2: Dictionary = net.server_cycle_seat_mode(1, "bravo_0")
	var c3: Dictionary = net.server_cycle_seat_mode(1, "bravo_0")

	_assert_true(
		not bool(non_host_deny.get("ok", true))
		and str(c1.get("seat_mode", "")) == GameTypes.SEAT_MODE_BOT
		and str(c2.get("seat_mode", "")) == GameTypes.SEAT_MODE_LOCKED
		and str(c3.get("seat_mode", "")) == GameTypes.SEAT_MODE_OPEN,
		"Seat mode cycles open -> bot -> locked -> open for Host and rejects non-host"
	)

	# 0 participants on Bravo blocks match start; open seats do not auto-fill bots
	var zero_check: Dictionary = net.can_start_match_with_current_roster()
	var open_roster: Dictionary = net.build_final_match_roster()

	# Locked seat blocks player joining/moving there
	net.server_apply_format_preset(1, GameTypes.LobbyFormatPreset.FORMAT_1V1)
	net.server_register_player(2, "Guest", "tr", "MODE", "tok_g")
	var move_locked_res: Dictionary = net.server_move_player_to_seat(2, "alpha_1")
	var room_full_when_1v1: Dictionary = net.server_register_player(3, "Third", "tr", "MODE", "tok_3")

	# Fill open seats with bots leaves locked seats locked
	net.server_apply_format_preset(1, GameTypes.LobbyFormatPreset.FORMAT_2V2)
	var fill_res: Dictionary = net.server_fill_open_seats_with_bots(1)
	var snap_after_fill: Dictionary = net.get_lobby_snapshot()
	var fill_seats: Dictionary = snap_after_fill.get("seats", {})

	_assert_true(
		not bool(zero_check.get("ok", true))
		and (open_roster.get("seats", {}) as Dictionary).size() == 1
		and not bool(move_locked_res.get("ok", true)) and str(move_locked_res.get("reason", "")) == "ERR_SEAT_LOCKED"
		and not bool(room_full_when_1v1.get("ok", true))
		and int(fill_res.get("bots_added", 0)) == 2
		and str((fill_seats.get("alpha_1", {}) as Dictionary).get("seat_mode", "")) == GameTypes.SEAT_MODE_BOT
		and str((fill_seats.get("alpha_2", {}) as Dictionary).get("seat_mode", "")) == GameTypes.SEAT_MODE_LOCKED,
		"Start blocked with 0 on Bravo, open seats never auto-fill bots, locked seats block join/move, and Fill Bots respects locks"
	)

	# OnlineLobbyView renders Start disabled when invalid & enabled when valid
	var prev_loc: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")
	var lobby_view := OnlineLobbyView.new()
	root.add_child(lobby_view)
	if lobby_view._start_match_button == null:
		lobby_view._ready()
	lobby_view.bind_network_manager(net)
	lobby_view.show_connected_room()
	lobby_view._render_lobby_snapshot(net.get_lobby_snapshot())
	_assert_true(
		not lobby_view._start_match_button.disabled
		and lobby_view._start_match_button.text.find("2v2") != -1,
		"OnlineLobbyView enables Start button with dynamic 2v2 format label"
	)
	root.remove_child(lobby_view)
	lobby_view.free()
	TranslationServer.set_locale(prev_loc)
	net.free()


func _test_rematch_and_reconnect_preserve_flexible_rosters() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("REM2", NetworkManager.TransportMode.WEBSOCKET, false)
	net.server_register_player(1, "AlphaHost", "tr", "REM2", "tok_1")
	net.server_register_player(2, "BravoGuest", "tr", "REM2", "tok_2")
	net.server_apply_format_preset(1, GameTypes.LobbyFormatPreset.FORMAT_2V2)
	net.server_set_seat_mode(1, "alpha_1", GameTypes.SEAT_MODE_BOT)
	net.server_set_seat_mode(1, "bravo_1", GameTypes.SEAT_MODE_LOCKED)
	# Now roster is 2v1 (alpha_0 human, alpha_1 bot, bravo_0 human; alpha_2/bravo_1/bravo_2 locked)

	var roster: Dictionary = net.build_final_match_roster()
	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")
	net.set_in_match(true)

	# F5 reconnect mid-match preserves 2v1 (3 pieces)
	net.server_handle_peer_disconnected(2)
	net.server_register_player(99, "BravoGuest", "tr", "REM2", "tok_2")
	var rec_res: Dictionary = bridge.server_handle_reconnect_restore(99, "bravo_0", "BravoGuest")
	var client_bridge := OnlineMatchBridge.new()
	client_bridge.apply_reconnect_snapshot(rec_res.get("payload", {}))

	var rec_piece_count: int = client_bridge.get_display_board().get_all_piece_ids().size()

	# Rematch preserves 2v1 (3 pieces)
	var rematch_res: Dictionary = bridge.server_handle_rematch(1)
	var rematch_piece_count: int = bridge.get_host_match_manager().get_board().get_all_piece_ids().size()

	_assert_true(
		bool(rec_res.get("ok", false)) and rec_piece_count == 3
		and bool(rematch_res.get("ok", false)) and rematch_piece_count == 3,
		"F5 reconnect and Rematch both preserve 2v1 (3-piece) flexible roster"
	)

	client_bridge.free()
	bridge.free()
	net.free()

	# Also verify 1v1 Rematch + Reconnect preservation
	var net_1v1 := NetworkManager.new()
	net_1v1.configure_server_room_for_test("R1V1", NetworkManager.TransportMode.WEBSOCKET, false)
	net_1v1.server_register_player(1, "Host1", "tr", "R1V1", "tok_1")
	net_1v1.server_register_player(2, "Guest1", "tr", "R1V1", "tok_2")
	net_1v1.server_apply_format_preset(1, GameTypes.LobbyFormatPreset.FORMAT_1V1)

	var bridge_1v1 := OnlineMatchBridge.new()
	bridge_1v1.bind_network_manager(net_1v1)
	bridge_1v1.host_start_match(net_1v1.build_final_match_roster(), "tr")
	net_1v1.set_in_match(true)

	net_1v1.server_handle_peer_disconnected(2)
	net_1v1.server_register_player(55, "Guest1", "tr", "R1V1", "tok_2")
	var rec_1v1: Dictionary = bridge_1v1.server_handle_reconnect_restore(55, "bravo_0", "Guest1")
	var cb_1v1 := OnlineMatchBridge.new()
	cb_1v1.apply_reconnect_snapshot(rec_1v1.get("payload", {}))
	var rec_1v1_count: int = cb_1v1.get_display_board().get_all_piece_ids().size()

	var rm_1v1: Dictionary = bridge_1v1.server_handle_rematch(1)
	var rm_1v1_count: int = bridge_1v1.get_host_match_manager().get_board().get_all_piece_ids().size()

	_assert_true(
		bool(rec_1v1.get("ok", false)) and rec_1v1_count == 2
		and bool(rm_1v1.get("ok", false)) and rm_1v1_count == 2,
		"F5 reconnect and Rematch both preserve 1v1 (2-piece) flexible roster"
	)

	cb_1v1.free()
	bridge_1v1.free()
	net_1v1.free()


func _test_2d_default_v13_label_and_local_quick_match_formats() -> void:
	var menu := MainMenuView.new()
	root.add_child(menu)
	if menu._version_label == null:
		menu._ready()
	var ver_ok: bool = (menu.get_version_text() == "v1.4")
	root.remove_child(menu)
	menu.free()

	var role_view := RoleSelectView.new()
	root.add_child(role_view)
	if role_view._title_label == null:
		role_view._ready()
	role_view._on_local_setting_changed("team_size", 1)
	var local_settings_1v1: Dictionary = role_view.get_selected_match_settings()
	root.remove_child(role_view)
	role_view.free()

	var scene := MainScene.new()
	root.add_child(scene)
	if scene._play_again_button == null:
		scene._ready()
	scene._selected_match_settings = local_settings_1v1
	scene._start_new_match(GameTypes.PieceRole.KNIGHT)
	var local_1v1_pieces: int = scene._match_manager.get_board().get_all_piece_ids().size()
	var is_3d_default: bool = scene.is_board_3d_mode() and (not scene._board_view.visible) and scene._board_view_3d.visible

	_assert_true(
		ver_ok and is_3d_default and int(local_settings_1v1.get("team_size", 3)) == 1 and local_1v1_pieces == 2,
		"MainMenuView shows v1.4, MainScene defaults to 3D, and local 1v1 quick match spawns 2 pieces"
	)

	root.remove_child(scene)
	scene.free()


func _count_locked_seats(snapshot: Dictionary) -> int:
	var count: int = 0
	var seats: Dictionary = snapshot.get("seats", {})
	for sid: String in NetworkManager.SEAT_IDS:
		var seat: Dictionary = seats.get(sid, {})
		if int(seat.get("peer_id", 0)) <= 0 and str(seat.get("seat_mode", "")) == GameTypes.SEAT_MODE_LOCKED:
			count += 1
	return count


func _test_v13b_desync_fix_presets_invite_and_mobile_layout() -> void:
	var prev_loc: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")

	# a) 3v3 selected with Alpha=1, Bravo=0 must NOT show 1v1 anywhere
	var net := NetworkManager.new()
	net.configure_server_room_for_test("PLAY", NetworkManager.TransportMode.WEBSOCKET, false)
	net.server_register_player(1, "HostAlpha", "tr", "PLAY", "tok_h")

	var lobby := OnlineLobbyView.new()
	root.add_child(lobby)
	if lobby._start_match_button == null:
		lobby._ready()
	lobby.bind_network_manager(net)
	lobby.show_connected_room()
	lobby._render_lobby_snapshot(net.get_lobby_snapshot())

	var info_1v0: String = lobby._room_info_label.text
	var start_txt_1v0: String = lobby._start_match_button.text
	var public_title: String = lobby._title_label.text
	_assert_true(
		info_1v0.find("1v0") != -1 and info_1v0.find("3v3") != -1 and info_1v0.find("1v1") == -1
		and lobby._start_match_button.disabled and start_txt_1v0.find("1v1") == -1
		and public_title == TranslationServer.translate("LOBBY_TITLE_PUBLIC"),
		"3v3 with Alpha=1/Bravo=0 shows 1v0 & 3v3 (no 1v1 desync) and dynamic Public Lobby title"
	)

	# 3v3 with Alpha=1, Bravo=1 blocks start with ERR_PRESET_INCOMPLETE; Custom allows 1v1
	net.server_register_player(2, "GuestBravo", "tr", "PLAY", "tok_g")
	var incomplete_check: Dictionary = net.can_start_match_with_current_roster()
	lobby._render_lobby_snapshot(net.get_lobby_snapshot())
	var incomplete_btn_disabled: bool = lobby._start_match_button.disabled
	var incomplete_warn_visible: bool = lobby._start_validation_label.visible

	net.server_apply_format_preset(1, GameTypes.LobbyFormatPreset.FORMAT_CUSTOM)
	var custom_check: Dictionary = net.can_start_match_with_current_roster()
	lobby._render_lobby_snapshot(net.get_lobby_snapshot())

	_assert_true(
		not bool(incomplete_check.get("ok", true))
		and str(incomplete_check.get("reason", "")) == "ERR_PRESET_INCOMPLETE"
		and incomplete_btn_disabled and incomplete_warn_visible
		and bool(custom_check.get("ok", false))
		and not lobby._start_match_button.disabled
		and lobby._start_match_button.text.find("1v1") != -1,
		"3v3 blocks incomplete 1v1 start with warning, while Custom preset enables 1v1 start"
	)

	# b) Preset lock counts (3v3=0, 2v2=2, 1v1=4) & manual seat edit switches to Custom
	net.server_apply_format_preset(1, GameTypes.LobbyFormatPreset.FORMAT_3V3)
	var locked_3v3: int = _count_locked_seats(net.get_lobby_snapshot())
	net.server_apply_format_preset(1, GameTypes.LobbyFormatPreset.FORMAT_2V2)
	var locked_2v2: int = _count_locked_seats(net.get_lobby_snapshot())
	net.server_apply_format_preset(1, GameTypes.LobbyFormatPreset.FORMAT_1V1)
	var locked_1v1: int = _count_locked_seats(net.get_lobby_snapshot())
	var manual_res: Dictionary = net.server_set_seat_mode(1, "alpha_1", GameTypes.SEAT_MODE_BOT)
	lobby._render_lobby_snapshot(net.get_lobby_snapshot())
	var custom_hint_vis: bool = lobby._custom_format_hint_label.visible

	_assert_true(
		locked_3v3 == 0 and locked_2v2 == 2 and locked_1v1 == 4
		and int(manual_res.get("format_preset", -1)) == GameTypes.LobbyFormatPreset.FORMAT_CUSTOM
		and custom_hint_vis,
		"Presets lock 0/2/4 seats and manual seat edit automatically switches to Custom with hint"
	)

	# c) Private room title, seat + Invite button feedback, and Invite Message content
	var priv_net := NetworkManager.new()
	priv_net.configure_server_room_for_test("PV9K", NetworkManager.TransportMode.WEBSOCKET, false)
	priv_net.server_register_player(1, "HostPriv", "tr", "PV9K", "tok_p")
	lobby.bind_network_manager(priv_net)
	lobby.show_connected_room()
	lobby._render_lobby_snapshot(priv_net.get_lobby_snapshot())

	var priv_title: String = lobby._title_label.text
	var open_actions: Dictionary = lobby._seat_action_buttons.get("bravo_0", {})
	var inv_btn: Button = open_actions.get("invite", null)
	var inv_btn_visible: bool = (inv_btn != null and inv_btn.visible)
	lobby._on_seat_invite_pressed("bravo_0")
	var inv_btn_copied: bool = (inv_btn != null and inv_btn.text == TranslationServer.translate("LOBBY_BTN_COPIED"))
	var inv_msg: String = lobby._on_copy_invite_message_pressed()

	_assert_true(
		priv_title == TranslationServer.translate("LOBBY_TITLE_PRIVATE")
		and inv_btn_visible and inv_btn_copied
		and inv_msg.find("PV9K") != -1 and inv_msg.find("room=PV9K") != -1,
		"Private Room title, open-seat + Invite feedback, and Invite Message (code + link) work"
	)

	# d) 360x640 mobile portrait layout has no horizontal overflow
	lobby.custom_minimum_size = Vector2(360, 640)
	lobby.size = Vector2(360, 640)
	lobby._apply_responsive_layout()
	var connected_min_x: float = lobby.get_combined_minimum_size().x
	lobby.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PRIVATE)
	lobby.size = Vector2(360, 640)
	lobby._apply_responsive_layout()
	var idle_min_x: float = lobby.get_combined_minimum_size().x

	_assert_true(
		connected_min_x <= 360.0 and idle_min_x <= 360.0,
		"OnlineLobbyView fits within 360x640 mobile portrait without horizontal overflow (conn=%.1f, idle=%.1f)" % [connected_min_x, idle_min_x]
	)

	root.remove_child(lobby)
	lobby.free()
	priv_net.free()
	net.free()
	TranslationServer.set_locale(prev_loc)


func _test_web_localization_fallback_and_key_resolution() -> void:
	var prev_loc: String = TranslationServer.get_locale()
	var probe_keys: Array[String] = [
		"GAME_TITLE",
		"MENU_BTN_ONLINE_3V3",
		"MENU_BTN_PRIVATE_ROOM",
		"QUIZ_WHITE_TITLE",
		"LOBBY_TITLE",
		"LOBBY_TITLE_PUBLIC",
		"LOBBY_SEAT_OPEN",
		"LOBBY_SEAT_BTN_INVITE",
		"BOARD_BADGE_YOU",
	]
	var embedded_ok: bool = true
	for loc: String in ["tr", "en", "ru"]:
		var loc_dict: Dictionary = LocalizationEmbedded.TRANSLATIONS.get(loc, {})
		for key: String in probe_keys:
			if not loc_dict.has(key) or str(loc_dict[key]).is_empty():
				embedded_ok = false
				break
	_assert_true(embedded_ok, "LocalizationEmbedded contains all core UI and lobby keys in tr/en/ru")

	var direct_ok: bool = true
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		for key: String in probe_keys:
			var val: String = TranslationServer.translate(key)
			if val.is_empty() or val == key:
				direct_ok = false
				break
	_assert_true(direct_ok, "Core UI and lobby keys translate in tr/en/ru (no raw keys)")

	_assert_true(LocaleManagerScript.DEFAULT_LOCALE == "tr", "LocaleManager.DEFAULT_LOCALE is 'tr'")

	var bank := QuestionBank.new()
	var load_err: Error = bank.load_from_file()
	_assert_true(load_err == OK, "QuestionBank loads default questions_sample.json")
	var q_tr: Dictionary = bank.get_localized_question("mc_01", "tr")
	var q_ru: Dictionary = bank.get_localized_question("mc_01", "ru")
	_assert_true(
		str(q_tr.get("locale", "")) == "tr" and not str(q_tr.get("prompt", "")).is_empty() and str(q_tr.get("prompt", "")) != str(q_ru.get("prompt", "")),
		"QuestionBank returns Turkish prompt for 'tr' distinct from 'ru'"
	)

	# Simulate Web binary .translation load failure by clearing TranslationServer
	TranslationServer.clear()
	var lm := LocaleManagerScript.new()
	var after_init: bool = lm.are_core_translations_loaded()
	TranslationServer.clear()
	var after_embedded: int = lm.register_embedded_translations()
	var after_fallback: bool = lm.are_core_translations_loaded()

	var expected_you: Dictionary = {"tr": "SEN", "en": "YOU", "ru": "ВЫ"}
	var fallback_ok: bool = after_init and after_embedded == 3 and after_fallback
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		for key: String in probe_keys:
			var val: String = TranslationServer.translate(key)
			if val.is_empty() or val == key:
				fallback_ok = false
		if TranslationServer.translate("BOARD_BADGE_YOU") != str(expected_you[loc]):
			fallback_ok = false

	_assert_true(
		fallback_ok,
		"LocaleManager embedded GDScript fallback restores tr/en/ru translations in _init() and register_embedded_translations()"
	)
	lm.free()
	TranslationServer.set_locale(prev_loc)
