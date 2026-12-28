extends SceneTree
## LoreConquest v2.2.3 verification suite:
## - 19-turn & 27-turn Act 2 post-turn-12 selection lock/valid-moves + turn numbering sync
## - Compact QuestionModal (with active joker) and MatchOver (<= 560x430 @ 1280x720)
## - Dynamic 1v1-5v5 5+5 Online Lobby, automatic empty-seat filtering (1v1/3v3/5v5/2v3),
##   Epic (27 Turn) mode, and clean status text without wss:// leak.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const RoleSelectView = preload("res://scripts/ui/role_select_view.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")
const TurnRevealCard = preload("res://scripts/ui/turn_reveal_card.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v2.2.3 Dynamic 1v1-5v5, Act 2 Sync & Compact Modals Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	await _test_invariants_and_version()
	await _test_act2_post_turn12_selection_and_turn_sync_19_and_27()
	await _test_online_act2_sync_and_early_continue_no_lock()
	await _test_compact_question_modal_with_joker_and_match_over_bounds()
	await _test_dynamic_5v5_lobby_epic27_and_clean_status()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V22_2_TESTS_PASSED")
	quit(0)


func _test_invariants_and_version() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(
		str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility",
		"Web renderer remains gl_compatibility"
	)

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(
		exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false,
		"Web export thread_support remains false"
	)

	var menu := MainMenuView.new()
	root.add_child(menu)
	await process_frame
	_assert(menu.get_version_text() == "v2.2.3", "MainMenuView version label is v2.2.3 (got '%s')" % menu.get_version_text())
	root.remove_child(menu)
	menu.free()


func _test_act2_post_turn12_selection_and_turn_sync_19_and_27() -> void:
	root.size = Vector2i(1280, 720)
	for match_len: int in [GameTypes.MatchLengthPreset.STANDARD_19, GameTypes.MatchLengthPreset.EPIC_27]:
		var scene := MainScene.new()
		root.add_child(scene)
		scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
		scene.size = Vector2(1280, 720)
		await process_frame

		var team_sz: int = 3 if match_len == GameTypes.MatchLengthPreset.STANDARD_19 else 5
		scene._selected_match_settings = GameTypes.sanitize_match_settings({
			"team_size": team_sz,
			"match_length": match_len,
		})
		scene._start_new_match(GameTypes.PieceRole.BISHOP)
		await process_frame

		var mm: MatchManager = scene._match_manager
		var board: BoardState = mm.get_board()
		var len_cfg: Dictionary = GameTypes.get_match_length_config(match_len)
		var total_turns: int = int(len_cfg["total_turns"])
		var act2_start: int = int(len_cfg["act2_start"])
		var act2_end: int = int(len_cfg["act2_end"])
		var golden_turn: int = int(len_cfg["golden_final_turn"])

		# Verify golden final triggers on expected turn (19 or 27)
		_assert(
			GameTypes.get_match_act(golden_turn, match_len) == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL,
			"Match length %d triggers Act 3 Golden Final on turn %d" % [match_len, golden_turn]
		)

		var checked_local_act2_turns: int = 0
		var checked_nonlocal_act2_turns: int = 0
		var turn13_verified: bool = false

		# Walk through all turns 1..total_turns (including post-turn-12 turns 13..act2_end)
		for t: int in range(1, act2_end + 1):
			board.current_turn = t
			# Ensure piece stays on a tile with valid moves and simulate stale lock before entering SELECTION
			scene._visual_resolution_remaining = 0.0
			scene._human_acted_this_phase = true
			scene._status_key = "BOARD_MOVE_LOCKED"
			mm._clear_turn_buffers()
			mm._enter_phase(TurnResolver.TurnPhase.SELECTION)
			await process_frame

			var active_pid: String = mm.get_active_piece_id()
			var act: int = mm.get_current_act()
			var banner_txt: String = scene._hud._turn_banner_label.text if scene._hud._turn_banner_label != null else ""

			if active_pid == "alpha_0":
				if act == GameTypes.MatchAct.ACT_2_TEAM_WAR and t >= 13:
					checked_local_act2_turns += 1
				var expected_vm: Array[Vector2i] = MoveRules.get_valid_moves(board, "alpha_0")
				_assert(
					not scene._human_acted_this_phase,
					"Len %d Turn %d (local active): _human_acted_this_phase reset to false" % [match_len, t]
				)
				_assert(
					scene._status_key != "BOARD_MOVE_LOCKED",
					"Len %d Turn %d (local active): status is not BOARD_MOVE_LOCKED (got '%s')" % [match_len, t, scene._status_key]
				)
				if not expected_vm.is_empty():
					_assert(
						not scene._board_view.get_valid_moves().is_empty(),
						"Len %d Turn %d (local active): 2D valid moves opened" % [match_len, t]
					)
					_assert(
						scene._board_view_3d.has_visible_valid_moves(),
						"Len %d Turn %d (local active): 3D green valid target squares opened" % [match_len, t]
					)
				# Also test resolving the first local turn >= 13 for exact turn numbering match
				if not turn13_verified and t >= 13 and not expected_vm.is_empty():
					var target: Vector2i = expected_vm[0]
					scene._on_board_move_selected("alpha_0", target)
					if mm.get_phase() == TurnResolver.TurnPhase.SELECTION:
						mm.advance_to_question_phase()
					await process_frame
					if mm.get_phase() == TurnResolver.TurnPhase.AUCTION:
						mm.submit_auction_bid("alpha_0", 0)
						mm.resolve_auction()
					# Submit answers for all assigned seats and resolve
					for pid_k: Variant in mm._assigned_questions.keys():
						mm.submit_answer(str(pid_k), 0, 1200)
					if mm.get_phase() == TurnResolver.TurnPhase.QUESTION:
						mm.resolve_current_turn()
					await process_frame

					var hud_turn_txt: String = scene._hud._turn_label.text
					var reveal_title: String = scene._turn_reveal_card.get_title_text()
					var feed_entries: Array[String] = scene._hud.get_match_feed_texts()
					var last_feed: String = feed_entries[feed_entries.size() - 1] if not feed_entries.is_empty() else ""
					var expected_num_str: String = "%d/%d" % [t, total_turns]
					var expected_feed_token: String = TranslationServer.translate("HUD_TURN") % t
					_assert(
						hud_turn_txt.contains(expected_num_str),
						"Len %d Turn %d resolution: Top HUD shows %s (got '%s')" % [match_len, t, expected_num_str, hud_turn_txt]
					)
					_assert(
						reveal_title.contains(expected_num_str),
						"Len %d Turn %d resolution: TurnRevealCard shows %s (got '%s')" % [match_len, t, expected_num_str, reveal_title]
					)
					_assert(
						last_feed.contains(expected_feed_token),
						"Len %d Turn %d resolution: Match Feed logs '%s' (got '%s')" % [match_len, t, expected_feed_token, last_feed]
					)
					turn13_verified = true
			else:
				if act == GameTypes.MatchAct.ACT_2_TEAM_WAR and t >= 13:
					checked_nonlocal_act2_turns += 1
				var your_turn_str: String = TranslationServer.translate("HUD_BANNER_YOUR_TURN")
				_assert(
					not banner_txt.contains(your_turn_str),
					"Len %d Turn %d (active=%s != alpha_0): Banner must NOT claim '%s' (got '%s')" % [match_len, t, active_pid, your_turn_str, banner_txt]
				)

		_assert(checked_local_act2_turns >= 1, "Len %d verified >= 1 local Act 2 turn after turn 12 (count=%d)" % [match_len, checked_local_act2_turns])
		_assert(checked_nonlocal_act2_turns >= 2, "Len %d verified >= 2 non-local Act 2 turns after turn 12 (count=%d)" % [match_len, checked_nonlocal_act2_turns])
		_assert(turn13_verified, "Len %d verified Turn 13 resolution numbering consistency" % match_len)

		root.remove_child(scene)
		scene.free()


func _test_online_act2_sync_and_early_continue_no_lock() -> void:
	root.size = Vector2i(1280, 720)
	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	await process_frame

	var net: NetworkManager = scene._network_manager
	var bridge: OnlineMatchBridge = scene._online_bridge
	net.configure_server_room_for_test("SYNC", NetworkManager.TransportMode.WEBSOCKET, false)
	net.server_register_player(1, "HostAlpha", "tr", "SYNC", "tok_h")
	net.server_set_seat_mode(1, "bravo_0", GameTypes.SEAT_MODE_BOT)
	net.server_set_seat_mode(1, "alpha_1", GameTypes.SEAT_MODE_BOT)
	net.server_set_seat_mode(1, "bravo_1", GameTypes.SEAT_MODE_BOT)
	net.server_set_seat_mode(1, "alpha_2", GameTypes.SEAT_MODE_BOT)
	net.server_set_seat_mode(1, "bravo_2", GameTypes.SEAT_MODE_BOT)
	var roster: Dictionary = net.build_final_match_roster()
	bridge.host_start_match(roster, "tr")
	await process_frame

	# Jump host match to Turn 13 (Act 2, alpha_0 turn) and verify stale locked state self-heals on state_sync
	var mm: MatchManager = bridge._match_manager
	mm.get_board().current_turn = 13
	mm._clear_turn_buffers()
	mm._enter_phase(TurnResolver.TurnPhase.SELECTION)
	# Simulate client having stale BOARD_MOVE_LOCKED and empty valid moves on same turn
	scene._visual_resolution_remaining = 0.0
	scene._human_acted_this_phase = true
	scene._status_key = "BOARD_MOVE_LOCKED"
	scene._board_view.clear_valid_moves()
	scene._board_view_3d.clear_valid_moves()
	bridge._broadcast_state_sync()
	await process_frame

	_assert(not scene._human_acted_this_phase, "Online Turn 13 state_sync self-heals stale _human_acted_this_phase")
	_assert(scene._status_key != "BOARD_MOVE_LOCKED", "Online Turn 13 state_sync clears stale BOARD_MOVE_LOCKED (got '%s')" % scene._status_key)
	_assert(not scene._board_view.get_valid_moves().is_empty(), "Online Turn 13 state_sync opens 2D valid moves")
	_assert(scene._board_view_3d.has_visible_valid_moves(), "Online Turn 13 state_sync opens 3D green target squares")

	# Now verify early move submission during _host_resolution_pause ends pause cleanly and accepts move
	bridge._host_resolution_pause = 3.0
	var vm_13: Array[Vector2i] = MoveRules.get_valid_moves(mm.get_board(), "alpha_0")
	var early_res: Dictionary = bridge.server_handle_move(1, vm_13[0])
	_assert(bool(early_res.get("accepted", false)), "Early move during host resolution pause ends pause cleanly and accepts move")
	_assert(bridge._host_resolution_pause <= 0.0, "Host resolution pause cleared cleanly upon early move")

	bridge.stop_match()
	root.remove_child(scene)
	scene.free()


func _test_compact_question_modal_with_joker_and_match_over_bounds() -> void:
	root.size = Vector2i(1280, 720)
	var bank := QuestionBank.new()
	bank.load_from_file()
	var mc_q: Dictionary = {}
	for q_id: String in bank.get_all_question_ids():
		var raw: Dictionary = bank.get_question_raw(q_id)
		if str(raw.get("type", "")) == "multiple_choice":
			mc_q = bank.get_localized_question(q_id, "tr")
			break

	var qm := QuestionModal.new()
	qm.set_question_bank(bank)
	root.add_child(qm)
	qm.set_anchors_preset(Control.PRESET_TOP_LEFT)
	qm.size = Vector2(1280, 720)
	qm.set_joker_state(GameTypes.PieceRole.QUEEN, 0, true, false)
	qm.open_question(mc_q, false, false, {"winner_team": GameTypes.Team.ALPHA, "winning_bid": 10})
	await process_frame
	await process_frame

	var h_before: float = qm._card_panel.get_global_rect().size.y
	qm.set_queen_gambit_active(true)
	await process_frame
	await process_frame
	await process_frame

	var card_rect: Rect2 = qm._card_panel.get_global_rect()
	var info_rect: Rect2 = qm._info_col.get_global_rect()
	var bottom_gap: float = card_rect.end.y - info_rect.end.y
	_assert(card_rect.size.y <= 470.0, "QuestionModal with Queen Gambit + Auction stays compact <= 470px (got %.1f, before=%.1f)" % [card_rect.size.y, h_before])
	_assert(bottom_gap <= 32.0, "QuestionModal has zero bloated empty space below options (bottom_gap=%.1fpx)" % bottom_gap)

	root.remove_child(qm)
	qm.free()

	# MatchOver modal bounds @ 1280x720: width <= 560, height <= 430
	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	await process_frame

	var hist: Array = []
	for i: int in range(6):
		hist.append({
			"turn": i + 1,
			"question_id": str(mc_q.get("id", "q_0")),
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
				"role": GameTypes.PieceRole.QUEEN,
				"name": "Player",
				"score": 80,
				"mvp_score": 80,
				"correct": 3,
				"answered": 6,
				"answer_history": hist,
			}
		},
		"mvp_piece_id": "alpha_0",
		"turning_point": {"turn": 13, "type": "king_damage", "piece_id": "alpha_0", "team": GameTypes.Team.ALPHA},
	}
	scene._local_series_wins = {GameTypes.Team.ALPHA: 2, GameTypes.Team.BRAVO: 1}
	scene._match_over_winner_team = GameTypes.Team.ALPHA
	scene._render_match_over_stats(scene._cached_match_over_stats)
	scene._render_match_over_answers(scene._cached_match_over_stats)
	scene._update_match_over_tabs(scene._cached_match_over_stats)
	scene._return_lobby_button.visible = true
	scene._match_over_overlay.visible = true
	scene._update_match_over_card_width()
	scene._select_match_over_tab(1)
	await process_frame
	await process_frame

	var mo_rect: Rect2 = scene._match_over_card.get_global_rect()
	_assert(mo_rect.size.x <= 560.0, "MatchOver card width <= 560px at 1280x720 (got %.1f)" % mo_rect.size.x)
	_assert(mo_rect.size.y <= 430.0, "MatchOver card height <= 430px at 1280x720 (got %.1f)" % mo_rect.size.y)
	var b_h: float = scene._play_again_button.get_global_rect().size.y
	_assert(b_h <= 34.0, "MatchOver action buttons slim <= 34px (got %.1f)" % b_h)

	root.remove_child(scene)
	scene.free()


func _test_dynamic_5v5_lobby_epic27_and_clean_status() -> void:
	root.size = Vector2i(1280, 720)
	var net := NetworkManager.new()
	net.configure_server_room_for_test("AB12", NetworkManager.TransportMode.WEBSOCKET, false)

	var lobby := OnlineLobbyView.new()
	lobby.bind_network_manager(net)
	root.add_child(lobby)
	lobby.set_anchors_preset(Control.PRESET_TOP_LEFT)
	lobby.size = Vector2(1280, 720)
	lobby.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PUBLIC)
	await process_frame

	# 1) 5+5 seats present, no format preset button row, Epic 27 button present
	_assert(lobby._seat_buttons.size() == 10, "OnlineLobbyView builds 5+5=10 seat rows (got %d)" % lobby._seat_buttons.size())
	_assert(lobby._format_buttons.is_empty(), "OnlineLobbyView removed legacy Room Format preset button row")
	_assert(
		lobby._match_len_buttons.has(GameTypes.MatchLengthPreset.EPIC_27),
		"OnlineLobbyView includes Epic (27 Turns) match length option"
	)

	# 2) Clean connected status text without wss:// leak & single Room Code display & single invite row
	lobby._on_connection_succeeded(false)
	await process_frame
	var status_txt: String = lobby._status_label.text
	_assert(
		not status_txt.contains("wss://") and not status_txt.contains("ws://") and status_txt.contains("AB12"),
		"Connected lobby status hides wss:// URL and shows room code (got '%s')" % status_txt
	)
	_assert(
		not lobby._room_code_input_row.visible and lobby._room_code_bar.visible,
		"Connected lobby hides duplicate Room Code input and shows single display bar"
	)
	var link_y: float = lobby._copy_invite_link_button.get_global_rect().position.y
	var code_y: float = lobby._copy_room_code_button.get_global_rect().position.y
	var msg_y: float = lobby._copy_invite_message_button.get_global_rect().position.y
	_assert(
		absf(link_y - code_y) <= 4.0 and absf(code_y - msg_y) <= 4.0,
		"Invite Link, Copy Code, and Invite Message share one compact horizontal row"
	)

	# 3) Dynamic 1v1, 3v3, 5v5, and 2v3 automatic starts without locking empty seats + non-overlapping board spawn
	var scenarios: Array[Dictionary] = [
		{"a": 1, "b": 1, "label": "1v1"},
		{"a": 3, "b": 3, "label": "3v3"},
		{"a": 5, "b": 5, "label": "5v5"},
		{"a": 2, "b": 3, "label": "2v3"},
	]
	for sc: Dictionary in scenarios:
		net.init_empty_seats()
		net.configure_server_room_for_test("DY55", NetworkManager.TransportMode.WEBSOCKET, false)
		net.server_register_player(1, "Host", "tr", "DY55", "tok_host")
		var a_target: int = int(sc["a"])
		var b_target: int = int(sc["b"])
		for i: int in range(1, a_target):
			net.server_set_seat_mode(1, "alpha_%d" % i, GameTypes.SEAT_MODE_BOT)
		for j: int in range(0, b_target):
			net.server_set_seat_mode(1, "bravo_%d" % j, GameTypes.SEAT_MODE_BOT)

		var chk: Dictionary = net.can_start_match_with_current_roster()
		_assert(
			bool(chk.get("ok", false)) and str(chk.get("format_label", "")) == str(sc["label"]),
			"Dynamic lobby allows %s start without locking empty seats (chk=%s)" % [str(sc["label"]), str(chk)]
		)

		var roster: Dictionary = net.build_final_match_roster()
		var a_roles: Array[int] = []
		for r: Variant in roster.get("alpha_roles", []):
			a_roles.append(int(r))
		var b_roles: Array[int] = []
		for r: Variant in roster.get("bravo_roles", []):
			b_roles.append(int(r))
		var a_ids: Array[String] = []
		for pid: Variant in roster.get("alpha_piece_ids", []):
			a_ids.append(str(pid))
		var b_ids: Array[String] = []
		for pid: Variant in roster.get("bravo_piece_ids", []):
			b_ids.append(str(pid))

		_assert(
			a_ids.size() == a_target and b_ids.size() == b_target,
			"Dynamic %s roster auto-ignores empty seats (alpha=%d, bravo=%d)" % [str(sc["label"]), a_ids.size(), b_ids.size()]
		)

		var test_board := BoardState.new()
		test_board.setup_default_board(a_roles, b_roles, a_ids, b_ids)
		var occupied: Dictionary = {
			GameTypes.ALPHA_KING_START: "alpha_king",
			GameTypes.BRAVO_KING_START: "bravo_king",
		}
		var no_overlap: bool = true
		for pid: String in test_board.get_all_piece_ids():
			var p: BoardState.PieceState = test_board.get_piece(pid)
			if p == null or occupied.has(p.coord):
				no_overlap = false
				break
			occupied[p.coord] = pid
		_assert(
			no_overlap and test_board.get_all_piece_ids().size() == (a_target + b_target),
			"BoardState spawns %s (%d pieces + 2 Kings) with zero overlap" % [str(sc["label"]), a_target + b_target]
		)

	# 4) RoleSelectView local options: 1v1, 2v2, 3v3, 5v5 and Epic (27 Turns)
	var rs := RoleSelectView.new()
	root.add_child(rs)
	await process_frame
	_assert(
		rs._team_size_buttons.has(1) and rs._team_size_buttons.has(2) and rs._team_size_buttons.has(3) and rs._team_size_buttons.has(5),
		"RoleSelectView provides 1v1, 2v2, 3v3, and 5v5 local formats"
	)
	_assert(
		rs._match_len_buttons.has(GameTypes.MatchLengthPreset.EPIC_27),
		"RoleSelectView provides Epic (27 Turns) match length option"
	)
	root.remove_child(rs)
	rs.free()

	root.remove_child(lobby)
	lobby.free()
	net.free()
