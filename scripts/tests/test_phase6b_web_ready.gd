extends SceneTree
## Headless unit tests for Phase 6B:
## - Local human stats label (Sen/You/Вы without Bot prefix)
## - Clarified chess starting pieces question (num_09)
## - OnlineLobbyView web mode transport/host guards & wss:// URL defaults
## - SfxManager web audio gesture gating
## - project.godot, export_presets.cfg, and .gitignore validation
## Run: godot --headless --path . --script res://scripts/tests/test_phase6b_web_ready.gd

const MatchStats = preload("res://scripts/core/match_stats.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const SfxManagerScript = preload("res://scripts/audio/sfx_manager.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 6B Web Readiness & Cosmetic Tests ===")
	_test_local_player_stats_label()
	_test_clarified_chess_pieces_question()
	_test_web_lobby_guards_and_urls()
	_test_sfx_web_audio_gating()
	_test_project_and_export_config()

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


func _test_local_player_stats_label() -> void:
	var prev_locale: String = TranslationServer.get_locale()

	var human_entry := {"display_name": "", "is_bot": false}
	var bot_entry := {"display_name": "", "is_bot": true}
	var online_named := {"display_name": "Alice", "is_bot": false}

	TranslationServer.set_locale("tr")
	var tr_human: String = MatchStats.format_seat_display_name("alpha_0", human_entry, TranslationServer.translate("PIECE_ROOK_NAME"), "alpha_0", true)
	var tr_bot: String = MatchStats.format_seat_display_name("alpha_1", bot_entry, TranslationServer.translate("PIECE_BISHOP_NAME"), "alpha_0", true)
	_assert_true(
		tr_human == "Sen (Kale)" and tr_human.find("Bot") == -1,
		"Local human stats label in TR is 'Sen (Kale)' without Bot prefix (got '%s')" % tr_human
	)
	_assert_true(
		tr_bot == "Bot (Fil)",
		"Local bot stats label in TR keeps Bot prefix (got '%s')" % tr_bot
	)

	TranslationServer.set_locale("en")
	var en_human: String = MatchStats.format_seat_display_name("alpha_0", human_entry, TranslationServer.translate("PIECE_ROOK_NAME"), "alpha_0", true)
	_assert_true(
		en_human == "You (Rook)" and en_human.find("Bot") == -1,
		"Local human stats label in EN is 'You (Rook)' without Bot prefix (got '%s')" % en_human
	)

	TranslationServer.set_locale("ru")
	var ru_human: String = MatchStats.format_seat_display_name("alpha_0", human_entry, TranslationServer.translate("PIECE_ROOK_NAME"), "alpha_0", true)
	var ru_bot: String = MatchStats.format_seat_display_name("bravo_0", bot_entry, TranslationServer.translate("PIECE_QUEEN_NAME"), "alpha_0", true)
	_assert_true(
		ru_human == "Вы (Ладья)" and ru_human.find("Бот") == -1,
		"Local human stats label in RU is 'Вы (Ладья)' without Бот prefix (got '%s')" % ru_human
	)
	_assert_true(
		ru_bot == "Бот (Ферзь)",
		"Local bot stats label in RU keeps Бот prefix (got '%s')" % ru_bot
	)

	var online_lbl: String = MatchStats.format_seat_display_name("alpha_0", online_named, "Rook", "alpha_0", false)
	_assert_true(
		online_lbl == "Alice (Rook)",
		"Online named player stats label preserves 'Name (Role)' (got '%s')" % online_lbl
	)

	TranslationServer.set_locale(prev_locale)


func _test_clarified_chess_pieces_question() -> void:
	var bank := QuestionBank.new()
	var err: Error = bank.load_from_file()
	_assert_true(err == OK, "QuestionBank loads for num_09 check")

	var q: Dictionary = bank.get_question_raw("num_09")
	_assert_true(not q.is_empty(), "Question num_09 exists in questions_sample.json")
	_assert_true(is_equal_approx(float(q.get("correct_value", 0.0)), 32.0), "num_09 correct_value is 32.0")

	var prompts: Dictionary = q.get("prompt", {})
	var tr_p: String = str(prompts.get("tr", "")).to_lower()
	var en_p: String = str(prompts.get("en", "")).to_lower()
	var ru_p: String = str(prompts.get("ru", "")).to_lower()

	_assert_true(
		tr_p.find("beyaz") != -1 and tr_p.find("siyah") != -1 and tr_p.find("piyon") != -1,
		"num_09 TR prompt clarifies white+black and pawns"
	)
	_assert_true(
		en_p.find("white") != -1 and en_p.find("black") != -1 and en_p.find("pawn") != -1,
		"num_09 EN prompt clarifies white+black and pawns"
	)
	_assert_true(
		ru_p.find("белых") != -1 and ru_p.find("чёрных") != -1 and ru_p.find("пешки") != -1,
		"num_09 RU prompt clarifies white+black and pawns"
	)

	var res_32: Dictionary = bank.validate_answer("num_09", 32)
	var res_16: Dictionary = bank.validate_answer("num_09", 16)
	_assert_true(
		bool(res_32.get("is_correct", false)) and not bool(res_16.get("is_correct", true)),
		"num_09 accepts 32 and rejects 16"
	)


func _test_web_lobby_guards_and_urls() -> void:
	_assert_true(
		OnlineLobbyView.resolve_transport_mode(NetworkManager.TransportMode.ENET, true) == NetworkManager.TransportMode.WEBSOCKET,
		"Web mode forces ENET requests to WEBSOCKET"
	)
	_assert_true(
		OnlineLobbyView.resolve_transport_mode(NetworkManager.TransportMode.ENET, false) == NetworkManager.TransportMode.ENET,
		"Desktop mode preserves ENET transport selection"
	)
	_assert_true(
		not OnlineLobbyView.can_host_on_platform(true) and OnlineLobbyView.can_host_on_platform(false),
		"Hosting is disallowed on Web and allowed on Desktop"
	)
	_assert_true(
		OnlineLobbyView.get_default_ws_url_for_context(true, "https:", "chess.example.com") == "wss://chess.example.com",
		"HTTPS web context defaults to wss://<host>"
	)
	_assert_true(
		OnlineLobbyView.get_default_ws_url_for_context(true, "https:", "") == "wss://127.0.0.1:8765",
		"HTTPS web context without host falls back to wss://127.0.0.1:8765"
	)
	_assert_true(
		OnlineLobbyView.get_default_ws_url_for_context(true, "http:", "192.168.1.50:8000") == "ws://192.168.1.50:8765",
		"HTTP web context strips HTTP port and uses ws://<host>:8765"
	)

	var lobby := OnlineLobbyView.new()
	root.add_child(lobby)

	lobby.set_web_mode_for_test(true, "https:", "play.example.org")
	lobby.open_server_settings()
	_assert_true(
		not lobby._enet_mode_button.visible
		and lobby._enet_mode_button.disabled
		and not lobby._host_button.visible
		and lobby._host_button.disabled
		and lobby._ws_mode_button.visible
		and lobby._join_button.visible
		and not lobby._join_button.disabled,
		"OnlineLobbyView hides/disables ENet and Host in Web mode while keeping WebSocket and Join active"
	)
	_assert_true(
		lobby._ws_url_input.text == "wss://play.example.org",
		"OnlineLobbyView populates wss:// URL in HTTPS Web mode"
	)

	lobby.set_web_mode_for_test(false)
	_assert_true(
		lobby._enet_mode_button.visible and lobby._host_button.visible and not lobby._host_button.disabled,
		"OnlineLobbyView restores ENet and Host visibility in Desktop mode"
	)

	root.remove_child(lobby)
	lobby.free()


func _test_sfx_web_audio_gating() -> void:
	var sfx := SfxManagerScript.new()
	root.add_child(sfx)
	sfx.set_muted(false, false)

	sfx.configure_web_env_for_test(true, false)
	_assert_true(
		not sfx.can_play_audio() and not sfx.is_web_audio_unlocked(),
		"SfxManager blocks playback in Web mode before user gesture unlock"
	)
	sfx.play_tile_select()

	sfx.unlock_web_audio()
	_assert_true(
		sfx.can_play_audio() and sfx.is_web_audio_unlocked(),
		"SfxManager allows playback in Web mode after unlock_web_audio()"
	)

	root.remove_child(sfx)
	sfx.free()


func _test_project_and_export_config() -> void:
	var proj := ConfigFile.new()
	var proj_err: Error = proj.load("res://project.godot")
	_assert_true(proj_err == OK, "project.godot loads as ConfigFile")
	_assert_true(
		str(proj.get_value("rendering", "renderer/rendering_method", "")) == "mobile"
		and str(proj.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility",
		"project.godot keeps mobile desktop renderer and sets gl_compatibility for web"
	)

	var exp_cfg := ConfigFile.new()
	var exp_err: Error = exp_cfg.load("res://export_presets.cfg")
	_assert_true(exp_err == OK, "export_presets.cfg exists and loads cleanly")
	_assert_true(
		str(exp_cfg.get_value("preset.0", "platform", "")) == "Web"
		and str(exp_cfg.get_value("preset.0", "export_path", "")) == "build/web/index.html"
		and bool(exp_cfg.get_value("preset.0.options", "variant/thread_support", true)) == false
		and bool(exp_cfg.get_value("preset.0.options", "progressive_web_app/ensure_cross_origin_isolation_headers", true)) == false,
		"export_presets.cfg configures single-threaded Web export to build/web/index.html without COOP/COEP"
	)

	var gitignore_text: String = FileAccess.get_file_as_string("res://.gitignore")
	_assert_true(
		gitignore_text.find("build/") != -1,
		".gitignore excludes build/"
	)
