extends SceneTree
## LoreConquest v2.3.1 verification suite:
## - Match-Over modal fix (local + online + surrender + empty-stats fallback + pinned bottom buttons)
## - SIL OFL 1.1 serif & sans typography with Turkish & Cyrillic glyph coverage
## - 14 original SVG icons & LICENSES.md provenance
## - Grandmaster HUD (DiamondHpControl, MomentumBar, 5x3 Tactical Tools)
## - Clean 3D board (no raw uppercase TAR/COG/BIL/KUL/SPR labels, Obsidian-Gold hover card, Act 3 spot & zoom)
## - Material-aware procedural acoustics across themes
## - Pro keyboard shortcuts (1-4/A-D, Q/W/E, Space/Enter) respecting LineEdit focus
## - Anti-Googling FairPlayGuard (strike 1 speed bonus revoke, strike 2 answer invalidation)
## - Server question payload answer-leak sanitization

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const FairPlayGuard = preload("res://scripts/core/fair_play_guard.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")
const DiamondHpControl = preload("res://scripts/ui/diamond_hp_control.gd")
const MomentumBar = preload("res://scripts/ui/momentum_bar.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")
const TurnRevealCard = preload("res://scripts/ui/turn_reveal_card.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v2.3.1 Art, Match-Over Fix & Fair Play Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_invariants_fonts_icons_licenses()
	await _test_match_over_local_online_and_layout()
	await _test_hud_momentum_diamonds_and_3d_board()
	_test_material_acoustics()
	await _test_hotkeys_and_tactical_tools()
	_test_fair_play_guard_and_server_sanitization()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V23_1_TESTS_PASSED")
	quit(0)


func _test_invariants_fonts_icons_licenses() -> void:
	var proj := ConfigFile.new()
	_assert(proj.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(str(proj.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "Web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")

	# Fonts & TR/RU glyph support
	var disp_font: Font = UiStyle.get_display_font()
	var body_font: Font = UiStyle.get_body_font()
	_assert(disp_font != null and body_font != null, "SIL OFL display serif & body sans fonts load cleanly")
	var glyphs: String = "ğşıİöüçĞŞÖÜÇЖФЯёАБВ"
	for i: int in range(glyphs.length()):
		var ch: int = glyphs.unicode_at(i)
		_assert(disp_font.has_char(ch), "Display font supports '%s'" % glyphs[i])
		_assert(body_font.has_char(ch), "Body font supports '%s'" % glyphs[i])

	# 14 original SVG icons
	var icon_names: Array[String] = [
		"piece_knight", "piece_rook", "piece_bishop", "piece_queen", "piece_pawn",
		"cat_history", "cat_geography", "cat_science", "cat_culture", "cat_sports", "cat_chess",
		"tool_strike", "tool_shield", "tool_insight",
	]
	for n: String in icon_names:
		var p: String = "res://assets/icons/%s.svg" % n
		_assert(FileAccess.file_exists(p), "SVG icon file exists: %s" % p)
		_assert(UiStyle.get_icon(n) != null, "SVG icon loads via UiStyle.get_icon('%s')" % n)

	# LICENSES.md
	_assert(FileAccess.file_exists("res://LICENSES.md"), "LICENSES.md exists at repository root")
	var lic_txt: String = FileAccess.get_file_as_string("res://LICENSES.md")
	_assert(lic_txt.contains("SIL OFL 1.1") or lic_txt.contains("Open Font License"), "LICENSES.md documents SIL OFL 1.1 fonts")
	_assert(lic_txt.contains("assets/icons"), "LICENSES.md documents SVG icons")
	_assert(lic_txt.contains("sfx_manager.gd"), "LICENSES.md documents procedural audio")


func _test_match_over_local_online_and_layout() -> void:
	root.size = Vector2i(1280, 720)
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	if locale_mgr != null:
		locale_mgr.call("set_locale", "tr", false)

	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	await process_frame
	_assert(scene._main_menu_view.get_version_text() == "v2.3.1", "MainMenuView version is v2.3.1")

	# 1) Local surrender match end populates MVP, Turning Point, Stats, Answers, Mini Analysis
	scene._start_new_match(GameTypes.PieceRole.KNIGHT)
	await process_frame
	var mm: MatchManager = scene._match_manager
	mm.match_stats.record_answer_entry("alpha_0", 2, "q_test", "multiple_choice", 0, 0, true, false, 1800, "")
	mm.match_stats.record_answer_entry("alpha_0", 4, "q_test2", "multiple_choice", 1, 0, false, false, 6000, "")
	mm.match_stats.record_tile_capture("alpha_0")
	mm._execute_surrender(GameTypes.Team.BRAVO)
	await process_frame
	await process_frame

	_assert(scene._match_over_overlay.visible, "MatchOver overlay visible after local surrender")
	_assert(scene._mvp_panel.visible and not scene._mvp_label.text.is_empty(), "MatchOver MVP panel populated")
	_assert(scene._turning_point_panel.visible, "MatchOver Turning Point panel populated")
	_assert(scene._mini_analysis_panel.visible and not scene._mini_analysis_label.text.is_empty(), "MatchOver Mini Match Analysis populated")
	_assert(scene._stats_panel.visible and scene._stats_container.get_child_count() >= 2, "MatchOver Stats panel populated")
	_assert(scene._match_over_tab_row.visible, "MatchOver tab row visible")

	var card_rect: Rect2 = scene._match_over_card.get_global_rect()
	var body_rect: Rect2 = scene._match_over_body_box.get_global_rect()
	var actions_rect: Rect2 = scene._match_over_actions_row.get_global_rect()
	_assert(card_rect.size.x <= 560.0, "MatchOver card width <= 560px (got %.1f)" % card_rect.size.x)
	_assert(card_rect.size.y <= 430.0, "MatchOver card height <= 430px / 62%% vp (got %.1f)" % card_rect.size.y)
	_assert(actions_rect.position.y >= body_rect.end.y - 4.0, "MatchOver 4 action buttons stay below body content")
	_assert((card_rect.end.y - actions_rect.end.y) <= 24.0, "MatchOver action buttons pinned to bottom with no empty void (gap=%.1f)" % (card_rect.end.y - actions_rect.end.y))

	# Switch to My Answers tab
	scene._select_match_over_tab(1)
	await process_frame
	_assert(scene._answers_panel.visible and scene._answers_list.get_child_count() >= 1, "MatchOver My Answers tab populated")

	# 2) Online match end fallback when stats_dict arrives empty
	scene._is_online_match = true
	scene._online_bridge._final_stats_dict.clear()
	scene._online_bridge._last_winner_team = GameTypes.Team.ALPHA
	scene._online_bridge._last_end_reason = "king_knockout"
	scene._online_bridge._last_final_turn = 11
	var online_stats: Dictionary = scene._online_bridge.get_final_stats_dict()
	_assert(not (online_stats.get("seats", {}) as Dictionary).is_empty(), "OnlineMatchBridge.get_final_stats_dict() synthesizes non-empty fallback seats")
	scene._on_online_match_ended(GameTypes.Team.ALPHA, "king_knockout", 11)
	await process_frame
	_assert(scene._stats_container.get_child_count() >= 2, "Online MatchOver modal stays populated even with empty RPC stats")

	root.remove_child(scene)
	scene.free()


func _test_hud_momentum_diamonds_and_3d_board() -> void:
	# DiamondHpControl
	var d_hp := DiamondHpControl.new(GameTypes.Team.ALPHA)
	d_hp.set_hp(2, 4)
	_assert(d_hp.get_hp() == 2 and d_hp.get_max_hp() == 4, "DiamondHpControl tracks HP correctly")
	d_hp.free()

	# MomentumBar
	var mb := MomentumBar.new()
	var tied: float = MomentumBar.compute_alpha_ratio(10, 10, 4, 4, 2, 2, 0, 0)
	var a_lead: float = MomentumBar.compute_alpha_ratio(45, 10, 4, 2, 5, 1, 3, 0)
	var b_lead: float = MomentumBar.compute_alpha_ratio(10, 45, 2, 4, 1, 5, 0, 3)
	_assert(absf(tied - 0.5) < 0.02, "MomentumBar equilibrium is 0.50 when tied (got %.3f)" % tied)
	_assert(a_lead > 0.70, "MomentumBar swings up when Alpha leads (got %.3f)" % a_lead)
	_assert(b_lead < 0.30, "MomentumBar swings down when Bravo leads (got %.3f)" % b_lead)
	mb.free()

	# BoardView3D clean surfaces, hover card, Act 3 lighting
	var bv := BoardView3D.new()
	root.add_child(bv)
	bv.size = Vector2(880, 640)
	var board := BoardState.new()
	board.setup_default_board()
	bv.set_board_state(board, "alpha_0")
	await process_frame

	_assert(not bv.has_raw_category_text_labels(), "BoardView3D removes raw uppercase TAR/COG/BIL/KUL/SPR tile text")
	bv.set_hovered_coord(GameTypes.POWER_STAR_COORDS[0])
	var card_txt: String = bv.get_hover_card_text()
	_assert(card_txt.contains("★") or card_txt.contains("3"), "BoardView3D hover tile card shows Power Star info (got '%s')" % card_txt)

	bv.set_match_act(3)
	_assert(bv.is_golden_final_atmosphere_active(), "BoardView3D activates Golden Final atmosphere on Act 3")

	root.remove_child(bv)
	bv.free()


func _test_material_acoustics() -> void:
	var sfx: Node = root.get_node_or_null("SfxManager")
	_assert(sfx != null, "SfxManager autoload present")
	if sfx == null:
		return
	var expected := {
		"classic_walnut": "wood",
		"veined_marble": "marble",
		"crystal_glass": "glass",
		"royal_gold": "obsidian",
		"sculpted_baroque": "obsidian",
	}
	for theme_id: String in expected.keys():
		sfx.call("set_material_profile_for_theme", theme_id)
		var got_prof: String = str(sfx.call("get_active_material_profile"))
		_assert(got_prof == str(expected[theme_id]), "SfxManager maps theme '%s' -> '%s' (got '%s')" % [theme_id, expected[theme_id], got_prof])
		_assert(sfx.call("get_material_stream", "piece_place", got_prof) != null, "SfxManager synthesized piece_place_%s stream" % got_prof)
		_assert(sfx.call("get_material_stream", "tile_capture", got_prof) != null, "SfxManager synthesized tile_capture_%s stream" % got_prof)


func _test_hotkeys_and_tactical_tools() -> void:
	var mm := MatchManager.new()
	mm.start_match()
	var st_init: Dictionary = mm.get_piece_tactical_tools_state("alpha_0")
	_assert(int(st_init.get("remaining_charges", 0)) == 3, "Piece starts with 3/3 tactical tool charges")

	# Knight slot 0 (shield_pierce) in selection phase
	var r0: Dictionary = mm.use_tactical_tool("alpha_0", 0)
	_assert(bool(r0.get("ok", false)), "use_tactical_tool slot 0 succeeds in SELECTION")
	var st_after: Dictionary = mm.get_piece_tactical_tools_state("alpha_0")
	_assert(int(st_after.get("remaining_charges", 0)) == 2, "Remaining charges decremented to 2/3 after using slot 0")
	var r_dup: Dictionary = mm.use_tactical_tool("alpha_0", 0)
	_assert(not bool(r_dup.get("ok", false)), "Spent tactical tool slot 0 cannot be reused")

	# QuestionModal hotkey trigger
	var qm := QuestionModal.new()
	root.add_child(qm)
	qm.size = Vector2(1280, 720)
	var picked_ans := []
	qm.answer_submitted.connect(func(ans: Variant, _ms: int) -> void: picked_ans.append(ans))
	qm.open_question({
		"id": "hk_mc_1",
		"type": "multiple_choice",
		"category": "science",
		"difficulty": 1,
		"prompt": "Hotkey test?",
		"options": ["One", "Two", "Three", "Four"],
	}, false, false, {})
	await process_frame
	_assert(qm.trigger_mc_hotkey(2), "QuestionModal hotkey selects option index 2 (key 3 / C)")
	_assert(picked_ans.size() == 1 and int(picked_ans[0]) == 2, "QuestionModal emitted option index 2 via hotkey")
	root.remove_child(qm)
	qm.free()


func _test_fair_play_guard_and_server_sanitization() -> void:
	var guard := FairPlayGuard.new()
	guard.reset_match()

	# No penalty when no question is active
	var idle_ev: Dictionary = guard.on_focus_lost()
	_assert(not bool(idle_ev.get("triggered", false)), "FairPlayGuard ignores focus loss when no question active")

	# Strike 1: warning + speed bonus revoked
	guard.begin_question()
	var s1: Dictionary = guard.on_focus_lost()
	_assert(bool(s1.get("triggered", false)) and int(s1.get("strike", 0)) == 1, "FairPlayGuard strike 1 triggers warning")
	_assert(bool(s1.get("speed_bonus_revoked", false)) and not bool(s1.get("answer_invalidated", false)), "FairPlayGuard strike 1 revokes speed bonus without invalidating answer")

	# Verify MatchManager actually strips +2 speed bonus on strike 1
	var mm := MatchManager.new()
	mm.start_match()
	mm.board.current_turn = 1
	mm._enter_phase(TurnResolver.TurnPhase.QUESTION)
	var bank: QuestionBank = mm.get_question_bank()
	var drawn_q: Dictionary = bank.draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "tr")
	var q_id: String = str(drawn_q.get("id", ""))
	var raw_q: Dictionary = bank.get_question_raw(q_id)
	var corr_idx: int = int(raw_q.get("correct_index", 0))
	mm._assigned_questions["alpha_0"] = drawn_q
	mm.submit_answer("alpha_0", corr_idx, 1200, guard.get_fair_play_flags())
	mm._record_all_seat_question_scores(q_id, "alpha_0", GameTypes.Team.ALPHA)
	var bonus_info: Dictionary = mm._turn_seat_bonuses.get("alpha_0", {}) as Dictionary
	_assert(not bool(bonus_info.get("speed_bonus", true)), "Strike 1 revokes +2 speed bonus even for 1.2s fast correct answer")

	# After submission, focus loss is ignored
	guard.mark_answer_submitted()
	var post_ev: Dictionary = guard.on_focus_lost()
	_assert(not bool(post_ev.get("triggered", false)), "FairPlayGuard ignores focus loss after answer submitted")

	# Strike 2: answer invalidated & locked
	guard.begin_question()
	var s2: Dictionary = guard.on_focus_lost()
	_assert(bool(s2.get("triggered", false)) and int(s2.get("strike", 0)) == 2, "FairPlayGuard strike 2 triggers lock")
	_assert(bool(s2.get("answer_invalidated", false)), "FairPlayGuard strike 2 invalidates answer")

	var sub_res: Dictionary = mm.submit_answer("alpha_0", corr_idx, 1200, guard.get_fair_play_flags())
	_assert(bool(sub_res.get("answer_invalidated", false)), "MatchManager stores invalidated answer on strike 2")
	_assert(mm._submitted_answers["alpha_0"]["answer"] == null, "MatchManager clears answer payload when invalidated")

	# Server answer-leak sanitization check
	var leaky := {
		"id": "q_sec",
		"type": "multiple_choice",
		"prompt": "Secret?",
		"options": ["A", "B", "C", "D"],
		"correct_index": 2,
		"correct_value": 42,
		"solution_uci": "e1e8",
		"answer": 2,
		"correct_answer": 2,
	}
	var clean: Dictionary = OnlineMatchBridge.sanitize_client_question_payload(leaky)
	_assert(
		not clean.has("correct_index")
		and not clean.has("correct_value")
		and not clean.has("solution_uci")
		and not clean.has("answer")
		and not clean.has("correct_answer"),
		"OnlineMatchBridge.sanitize_client_question_payload strips all answer keys"
	)
