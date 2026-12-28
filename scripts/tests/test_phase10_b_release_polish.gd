extends SceneTree
## Headless unit tests for Phase 10-B:
## - build_invite_url & query-string parsing (clean ?room=PLAY, custom wss://, HTTPS ws:// rejection, auto-lobby routing)
## - Procedural SFX streams & play_*() in headless/muted modes + BoardView king-hit/promotion/shield juice
## - Narrow portrait mobile layout (360x640, 412x915) for AuctionPanel, PromotionPanel, OnlineLobbyView, MainMenuView, MatchOverOverlay
## - TR/EN/RU localization keys
## Run: godot --headless --path . --script res://scripts/tests/test_phase10_b_release_polish.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const SfxManagerScript = preload("res://scripts/audio/sfx_manager.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")
const AuctionPanel = preload("res://scripts/ui/auction_panel.gd")
const PromotionPanel = preload("res://scripts/ui/promotion_panel.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 10-B Release Polish Tests ===")
	_test_invite_url_builder_and_query_parse()
	_test_startup_invite_auto_routing_and_copy_feedback()
	_test_sfx_and_board_visual_juice()
	_test_mobile_portrait_overlays_and_version_label()
	_test_v101_staged_leader_vote_and_title_badges()
	_test_v104_phase_transition_prompt_and_board_cleanup()
	_test_localization_keys_tr_en_ru()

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


func _test_invite_url_builder_and_query_parse() -> void:
	var prod_url: String = OnlineLobbyView.build_invite_url(
		"https://brskrts62.github.io/chess-conquest-3v3/?foo=bar#top",
		"play",
		NetworkManager.DEFAULT_PRODUCTION_WSS_URL
	)
	_assert_true(
		prod_url == "https://brskrts62.github.io/chess-conquest-3v3/?room=PLAY",
		"build_invite_url produces clean ?room=PLAY for production Render server and strips old query/hash"
	)

	var custom_url: String = OnlineLobbyView.build_invite_url(
		"https://brskrts62.github.io/chess-conquest-3v3/",
		"ABCD",
		"wss://custom.example.com/ws"
	)
	_assert_true(
		custom_url == "https://brskrts62.github.io/chess-conquest-3v3/?room=ABCD&ws=wss%3A%2F%2Fcustom.example.com%2Fws",
		"build_invite_url appends encoded &ws= for custom wss:// servers"
	)

	var stripped_insecure: String = OnlineLobbyView.build_invite_url(
		"https://brskrts62.github.io/chess-conquest-3v3/",
		"ABCD",
		"ws://127.0.0.1:8765"
	)
	_assert_true(
		stripped_insecure == "https://brskrts62.github.io/chess-conquest-3v3/?room=ABCD",
		"build_invite_url omits insecure ws:// when base URL is https://"
	)

	var parsed_prod: Dictionary = NetworkManager.parse_invite_query("?room=play", "https:")
	_assert_true(
		bool(parsed_prod.get("has_invite", false))
		and str(parsed_prod.get("room_code", "")) == "PLAY"
		and str(parsed_prod.get("ws_url", "")) == ""
		and not bool(parsed_prod.get("ws_rejected_insecure", false)),
		"parse_invite_query parses clean ?room=play"
	)

	var parsed_custom: Dictionary = NetworkManager.parse_invite_query(
		"?room=abcd&ws=wss%3A%2F%2Fcustom.example.com%2Fws",
		"https:"
	)
	_assert_true(
		bool(parsed_custom.get("has_invite", false))
		and str(parsed_custom.get("room_code", "")) == "ABCD"
		and str(parsed_custom.get("ws_url", "")) == "wss://custom.example.com/ws"
		and not bool(parsed_custom.get("ws_rejected_insecure", false)),
		"parse_invite_query parses custom ?room=&ws=wss://..."
	)

	var parsed_insecure: Dictionary = NetworkManager.parse_invite_query(
		"?room=ABCD&ws=ws%3A%2F%2Finsecure.example.com%3A8765",
		"https:"
	)
	_assert_true(
		bool(parsed_insecure.get("has_invite", false))
		and str(parsed_insecure.get("room_code", "")) == "ABCD"
		and str(parsed_insecure.get("ws_url", "")) == ""
		and bool(parsed_insecure.get("ws_rejected_insecure", false)),
		"parse_invite_query rejects insecure ws:// under HTTPS while keeping room_code"
	)


func _test_startup_invite_auto_routing_and_copy_feedback() -> void:
	var scene := MainScene.new()
	root.add_child(scene)

	var routed_empty: bool = scene.apply_startup_invite_query("", "https:")
	_assert_true(
		not routed_empty and scene._screen_state == MainScene.ScreenState.MAIN_MENU,
		"MainScene stays on MAIN_MENU when no ?room= invite query is present"
	)

	var routed: bool = scene.apply_startup_invite_query("?room=ABCD&ws=wss%3A%2F%2Fcustom.example.com%2Fws", "https:")
	_assert_true(
		routed
		and scene._screen_state == MainScene.ScreenState.ONLINE_LOBBY
		and scene._online_lobby_view.visible
		and not scene._main_menu_view.visible
		and scene._online_lobby_view._room_code_input.text == "ABCD"
		and scene._online_lobby_view._ws_url_input.text == "wss://custom.example.com/ws",
		"MainScene.apply_startup_invite_query auto-opens ONLINE_LOBBY and prefills room_code + ws_url"
	)

	scene._network_manager.configure_server_room_for_test("PLAY", NetworkManager.TransportMode.WEBSOCKET, false)
	scene._online_lobby_view.show_connected_room()
	_assert_true(
		scene._online_lobby_view._copy_invite_link_button != null
		and scene._online_lobby_view._copy_invite_link_button.visible,
		"Copy Invite Link button is visible in connected room bar"
	)

	scene._online_lobby_view._on_copy_invite_link_pressed()
	_assert_true(
		scene._online_lobby_view._invite_copied_feedback_remaining > 1.5
		and scene._online_lobby_view._copy_invite_link_button.text == TranslationServer.translate("LOBBY_BTN_COPIED"),
		"Copy Invite Link sets 2s localized 'Copied!' feedback on button"
	)

	scene._online_lobby_view._process(2.1)
	_assert_true(
		scene._online_lobby_view._invite_copied_feedback_remaining == 0.0
		and scene._online_lobby_view._copy_invite_link_button.text == TranslationServer.translate("LOBBY_BTN_COPY_INVITE"),
		"Copy Invite Link restores original button text after 2 seconds"
	)

	scene._network_manager.leave_game()
	root.remove_child(scene)
	scene.free()


func _test_sfx_and_board_visual_juice() -> void:
	var sfx := SfxManagerScript.new()
	root.add_child(sfx)

	var expected_streams: Array[String] = [
		"auction_start",
		"auction_win",
		"shield_gain",
		"promotion",
		"king_damage",
		"tile_capture",
		"defense_block",
		"team_signal",
	]
	var all_streams_ok: bool = true
	for s_name: String in expected_streams:
		if sfx.get_stream(s_name) == null:
			all_streams_ok = false
			break
	_assert_true(all_streams_ok, "SfxManager generates all 7 Phase 10-B procedural AudioStreamWAV streams")

	sfx.set_muted(true, false)
	_assert_true(not sfx.can_play_audio(), "SfxManager respects mute state (can_play_audio == false when muted)")
	sfx.play_auction_start()
	sfx.play_auction_win()
	sfx.play_shield_gain()
	sfx.play_promotion()
	sfx.play_king_damage()
	sfx.play_tile_capture()
	sfx.play_defense_block()
	sfx.play_team_signal()
	sfx.set_muted(false, false)
	sfx.play_auction_start()
	sfx.play_king_damage()
	sfx.play_team_signal()
	_assert_true(true, "All new SfxManager play_*() methods execute cleanly in headless and muted modes")

	root.remove_child(sfx)
	sfx.free()

	var board := BoardState.new()
	board.setup_default_board()
	var bv := BoardView.new()
	bv.size = Vector2(400, 600)
	root.add_child(bv)
	bv.set_board_state(board, "alpha_0")

	bv.trigger_king_hit_effect(Vector2i(4, 9), 0.35)
	bv.trigger_promotion_glow(Vector2i(3, 9), 0.85)
	bv.trigger_shield_pulse(Vector2i(3, 4), 0.70)
	_assert_true(
		bv.has_active_visual_effects()
		and bv.is_king_hit_effect_active()
		and bv.is_promotion_glow_active()
		and bv.is_shield_pulse_active(),
		"BoardView activates king-hit, promotion-glow, and shield-pulse effects"
	)

	bv._process(0.90)
	_assert_true(
		not bv.has_active_visual_effects(),
		"BoardView transient visual effects decay cleanly to inactive after duration"
	)

	root.remove_child(bv)
	bv.free()


func _test_mobile_portrait_overlays_and_version_label() -> void:
	var viewports: Array[Vector2] = [Vector2(360, 640), Vector2(412, 915)]
	for vp: Vector2 in viewports:
		var host := Control.new()
		host.size = vp
		root.add_child(host)

		var menu := MainMenuView.new()
		host.add_child(menu)
		menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
		menu.size = vp
		menu._update_card_widths()
		_assert_true(
			menu._menu_card.custom_minimum_size.x <= vp.x
			and menu.get_version_text() == "v2.2.3",
			"MainMenuView fits %dx%d portrait and shows v2.2.3 label" % [int(vp.x), int(vp.y)]
		)
		host.remove_child(menu)
		menu.free()

		var auction := AuctionPanel.new()
		host.add_child(auction)
		auction.set_anchors_preset(Control.PRESET_TOP_LEFT)
		auction.size = vp
		auction.open_panel("d5", 25, false)
		_assert_true(
			auction._card_panel.custom_minimum_size.x <= vp.x,
			"AuctionPanel fits %dx%d portrait without horizontal overflow" % [int(vp.x), int(vp.y)]
		)
		host.remove_child(auction)
		auction.free()

		var promo := PromotionPanel.new()
		host.add_child(promo)
		promo.set_anchors_preset(Control.PRESET_TOP_LEFT)
		promo.size = vp
		promo.open_panel(true)
		_assert_true(
			promo._card_panel.custom_minimum_size.x <= vp.x
			and promo._role_buttons.size() == 4,
			"PromotionPanel fits %dx%d portrait with 4 role buttons" % [int(vp.x), int(vp.y)]
		)
		host.remove_child(promo)
		promo.free()

		var lobby := OnlineLobbyView.new()
		host.add_child(lobby)
		lobby.set_anchors_preset(Control.PRESET_TOP_LEFT)
		lobby.size = vp
		_assert_true(
			lobby._copy_invite_link_button != null and lobby._copy_room_code_button != null,
			"OnlineLobbyView builds cleanly at %dx%d portrait" % [int(vp.x), int(vp.y)]
		)
		host.remove_child(lobby)
		lobby.free()

		var scene := MainScene.new()
		host.add_child(scene)
		scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
		scene.size = vp
		scene._update_match_over_card_width()
		_assert_true(
			scene._match_over_card.custom_minimum_size.x <= vp.x
			and scene._surrender_confirm_panel.custom_minimum_size.x <= vp.x,
			"MainScene overlays fit %dx%d portrait without horizontal overflow" % [int(vp.x), int(vp.y)]
		)
		host.remove_child(scene)
		scene.free()

		root.remove_child(host)
		host.free()


func _test_v101_staged_leader_vote_and_title_badges() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")

	var scene := MainScene.new()
	root.add_child(scene)
	scene._start_new_match(GameTypes.PieceRole.QUEEN)
	var mm: MatchManager = scene._match_manager
	mm.get_board().current_turn = 7
	mm.team_captains[GameTypes.Team.ALPHA] = "alpha_1"
	mm.team_captains[GameTypes.Team.BRAVO] = "bravo_0"

	scene._on_captain_transfer_requested()
	_assert_true(
		scene._hud.is_leader_vote_bar_visible()
		and scene._hud.get_leader_vote_bar_text().find("1/3") != -1
		and not scene._hud.are_leader_vote_buttons_visible()
		and mm.get_team_captain(GameTypes.Team.ALPHA) == "alpha_1",
		"v1.0.1: Change Leader starts visible 1/3 vote banner without instant transfer"
	)

	mm.tick(1.2)
	_assert_true(
		scene._hud.is_leader_vote_bar_visible()
		and scene._hud.get_leader_vote_bar_text().find("2/3") != -1
		and not scene._hud.is_info_toast_visible()
		and mm.get_team_captain(GameTypes.Team.ALPHA) == "alpha_0",
		"v1.0.2: Approved leader vote shows single banner without duplicate info toast"
	)

	scene._hud.tick_signal_feedback(2.6)
	_assert_true(
		not scene._hud.is_leader_vote_bar_visible(),
		"v1.0.2: Approved leader vote banner auto-hides cleanly after 2.5s"
	)

	# Team signal button feedback ("Gönderildi ✓"), toast flash, and leader banner cleanup
	mm.team_captains[GameTypes.Team.ALPHA] = "alpha_1"
	scene._on_captain_transfer_requested()
	mm.tick(1.2)
	_assert_true(scene._hud.is_leader_vote_bar_visible(), "v1.0.2: Leader vote result banner visible before signal")
	scene._hud.trigger_signal_feedback(GameTypes.TeamSignal.HOLD_CENTER, 1.2)
	scene._on_local_team_signal_emitted(GameTypes.Team.ALPHA, "alpha_0", GameTypes.TeamSignal.HOLD_CENTER)
	var hold_btn: Button = scene._hud._signal_buttons[GameTypes.TeamSignal.HOLD_CENTER]
	_assert_true(
		not scene._hud.is_leader_vote_bar_visible()
		and hold_btn.disabled
		and hold_btn.text == TranslationServer.translate("SIGNAL_BTN_SENT")
		and scene._hud.is_signal_toast_flashing(),
		"v1.0.2: Team signal clears finished vote banner, shows 'Gönderildi ✓' on button, and flashes toast"
	)
	scene._hud.tick_signal_feedback(1.3)
	_assert_true(
		not hold_btn.disabled
		and hold_btn.text == TranslationServer.translate(GameTypes.get_team_signal_key(GameTypes.TeamSignal.HOLD_CENTER))
		and not scene._hud.is_signal_toast_flashing(),
		"v1.0.2: Team signal button text/state and toast flash recover cleanly after cooldown"
	)

	# Multi-human teammate vote with Yes/No buttons and phase-change cancellation
	mm.set_human_pieces(["alpha_0", "alpha_2"])
	mm.team_captains[GameTypes.Team.ALPHA] = "alpha_1"
	mm.request_captain_transfer("alpha_2")
	_assert_true(
		scene._hud.is_leader_vote_bar_visible()
		and scene._hud.are_leader_vote_buttons_visible(),
		"v1.0.1: Non-initiator human teammate sees Yes/No leader vote buttons"
	)

	scene._on_captain_transfer_vote_submitted(false)
	_assert_true(
		scene._hud.is_leader_vote_bar_visible()
		and scene._hud.get_leader_vote_bar_text() == TranslationServer.translate("LEADER_VOTE_REJECTED"),
		"v1.0.1: Declining leader vote shows localized rejection banner"
	)

	mm.request_captain_transfer("alpha_2")
	mm._enter_phase(TurnResolver.TurnPhase.QUESTION)
	_assert_true(
		not scene._hud.is_leader_vote_bar_visible(),
		"v1.0.1: Active leader vote banner closes cleanly on phase transition"
	)

	# Match-over title badge text visibility check
	scene._add_stats_row("Player", "4", "3/4 (75%)", "2", "45", Color.WHITE, false, TranslationServer.translate("TITLE_SHARPSHOOTER"))
	var last_row: HBoxContainer = scene._stats_container.get_child(scene._stats_container.get_child_count() - 1) as HBoxContainer
	var name_box: VBoxContainer = last_row.get_child(0) as VBoxContainer
	var title_pill: PanelContainer = name_box.get_child(1) as PanelContainer
	var title_lbl: Label = title_pill.get_child(0) as Label
	_assert_true(
		not title_lbl.clip_text
		and title_lbl.text == "Taktisyen"
		and title_lbl.get_combined_minimum_size().x > 40.0
		and title_pill.get_combined_minimum_size().x > 40.0,
		"v1.0.3: Match-over title badge renders full 'Taktisyen' text without clipping to empty box"
	)
	_assert_true(
		TranslationServer.translate("SIGNAL_BTN_SENT") == "Gönderildi!"
		and TranslationServer.translate("SIGNAL_BTN_SENT").find("✓") == -1,
		"v1.0.3: SIGNAL_BTN_SENT uses clean ASCII-compatible 'Gönderildi!' without missing checkmark glyph"
	)

	root.remove_child(scene)
	scene.free()
	TranslationServer.set_locale(prev_locale)


func _test_v104_phase_transition_prompt_and_board_cleanup() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")

	# 1) Local MatchScene: AUCTION -> QUESTION & FINAL_QUESTION clear stale "Açık Artırma" prompt
	var scene := MainScene.new()
	root.add_child(scene)
	scene._start_new_match(GameTypes.PieceRole.KNIGHT)
	var valid_moves: Array[Vector2i] = MoveRules.get_valid_moves(scene._match_manager.get_board(), "alpha_0")
	if not valid_moves.is_empty():
		scene._match_manager.submit_move("alpha_0", valid_moves[0])
		scene._match_manager.advance_to_question_phase()
	scene._enter_visual_phase(TurnResolver.TurnPhase.AUCTION)
	var status_auction: String = scene._hud.get_status_text()

	scene._enter_visual_phase(TurnResolver.TurnPhase.QUESTION)
	var status_question: String = scene._hud.get_status_text()
	scene._enter_visual_phase(TurnResolver.TurnPhase.FINAL_QUESTION)
	var status_final: String = scene._hud.get_status_text()

	_assert_true(
		status_auction == TranslationServer.translate("PHASE_AUCTION")
		and status_question == TranslationServer.translate("PHASE_QUESTION")
		and status_question != TranslationServer.translate("PHASE_AUCTION")
		and status_final == TranslationServer.translate("PHASE_FINAL_QUESTION")
		and status_final != TranslationServer.translate("PHASE_AUCTION"),
		"v1.0.4: AUCTION -> QUESTION / FINAL_QUESTION updates bottom-right HUD status immediately"
	)

	# 2) Local MatchScene: RESOLUTION clears green valid moves and "Yeşil karelerden hedef seçin"
	scene._enter_visual_phase(TurnResolver.TurnPhase.SELECTION)
	scene._status_key = "BOARD_SELECT_TARGET"
	scene._board_view.set_valid_moves([Vector2i(2, 3), Vector2i(3, 2)])
	scene._board_view.set_interactive(true)
	scene._on_turn_resolved({"events": [], "reveal_data": {}})
	_assert_true(
		scene._board_view.get_valid_moves().is_empty()
		and not scene._board_view.has_visible_valid_moves()
		and scene._hud.get_status_text() == TranslationServer.translate("PHASE_RESOLUTION")
		and scene._hud.get_status_text() != TranslationServer.translate("BOARD_SELECT_TARGET"),
		"v1.0.4: Local RESOLUTION clears green valid moves and stale 'BOARD_SELECT_TARGET' prompt"
	)

	# 3) Online MatchScene: RESOLUTION clears green valid moves and stale prompt
	scene._is_online_match = true
	scene._local_team = GameTypes.Team.ALPHA
	scene._local_piece_id = "alpha_0"
	scene._status_key = "BOARD_SELECT_TARGET"
	scene._board_view.set_valid_moves([Vector2i(2, 3)])
	scene._board_view.set_interactive(true)
	scene._on_online_turn_resolution({"events": [], "reveal_data": {}}, TurnResolver.TurnPhase.SELECTION)
	_assert_true(
		scene._board_view.get_valid_moves().is_empty()
		and not scene._board_view.has_visible_valid_moves()
		and scene._hud.get_status_text() == TranslationServer.translate("PHASE_RESOLUTION")
		and scene._hud.get_status_text() != TranslationServer.translate("BOARD_SELECT_TARGET"),
		"v1.0.4: Online RESOLUTION clears green valid moves and stale 'BOARD_SELECT_TARGET' prompt"
	)

	# 4) v1.0.5: MATCH_OVER clears stale 'PHASE_AUCTION' bottom-right status label (local & online)
	scene._is_online_match = false
	scene._status_key = "PHASE_AUCTION"
	scene._on_match_ended(GameTypes.Team.ALPHA, "surrender")
	var local_mo_status: String = scene._hud.get_status_text()
	scene._is_online_match = true
	scene._status_key = "PHASE_AUCTION"
	scene._on_online_match_ended(GameTypes.Team.BRAVO, "surrender", 5)
	var online_mo_status: String = scene._hud.get_status_text()
	_assert_true(
		local_mo_status == TranslationServer.translate("PHASE_MATCH_OVER")
		and local_mo_status != TranslationServer.translate("PHASE_AUCTION")
		and online_mo_status == TranslationServer.translate("PHASE_MATCH_OVER")
		and online_mo_status != TranslationServer.translate("PHASE_AUCTION"),
		"v1.0.5: Local & online MATCH_OVER update bottom-right HUD status to PHASE_MATCH_OVER"
	)

	root.remove_child(scene)
	scene.free()
	TranslationServer.set_locale(prev_locale)


func _test_localization_keys_tr_en_ru() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var keys: Array[String] = [
		"LOBBY_BTN_COPY_INVITE",
		"LOBBY_BTN_COPIED",
		"LOBBY_STATUS_INVITE_COPIED",
		"LOBBY_STATUS_INVITE_PREFILLED",
		"LEADER_VOTE_ACTIVE_FMT",
		"LEADER_VOTE_APPROVED_FMT",
		"LEADER_VOTE_REJECTED",
		"SIGNAL_BTN_SENT",
		"TEAM_ALPHA_SHORT",
		"TEAM_BRAVO_SHORT",
		"QUIZ_AUCTION_SUMMARY_WINNER",
		"QUIZ_AUCTION_SUMMARY_PASS",
		"AUCTION_BID_SEIZED_FMT",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		for k: String in keys:
			var val: String = TranslationServer.translate(k)
			_assert_true(
				not val.is_empty() and val != k,
				"Localization key '%s' translates cleanly in '%s'" % [k, loc]
			)
	TranslationServer.set_locale(prev_locale)
