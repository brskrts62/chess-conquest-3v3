extends SceneTree

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)


func _run() -> void:
	TranslationServer.set_locale("tr")
	await _test_hud_overflow_and_king_hp()
	await _test_3d_framing_cleanup_and_fx()

	if _failures.is_empty():
		print("PASS: test_phase12_b_3d_polish_and_fx (all assertions)")
		quit(0)
	else:
		print("FAIL: test_phase12_b_3d_polish_and_fx (%d failures)" % _failures.size())
		quit(1)


func _test_hud_overflow_and_king_hp() -> void:
	var hud := HudPanel.new()
	var top_panel := hud.create_top_panel()
	var bot_panel := hud.create_bottom_panel()
	top_panel.size = Vector2(360, 220)
	root.add_child(top_panel)
	root.add_child(bot_panel)

	hud.update_hud(
		19,
		TurnResolver.TurnPhase.SELECTION,
		15.0,
		15.0,
		4,
		4,
		GameTypes.PieceRole.KNIGHT,
		false,
		false,
		false,
		0,
		"BOARD_SELECT_TARGET",
		GameTypes.Team.ALPHA
	)

	await process_frame
	await process_frame

	var min_size: Vector2 = top_panel.get_combined_minimum_size()
	_assert(min_size.x <= 360.0, "Top HUD minimum width %s exceeds 360px mobile width" % str(min_size.x))

	var alpha_hp_txt: String = hud.get_alpha_hp_text()
	var bravo_hp_txt: String = hud.get_bravo_hp_text()
	_assert(alpha_hp_txt.contains("4/%d" % GameTypes.KING_MAX_HP), "Alpha HP text should show 4/4, got: %s" % alpha_hp_txt)
	_assert(bravo_hp_txt.contains("4/%d" % GameTypes.KING_MAX_HP), "Bravo HP text should show 4/4, got: %s" % bravo_hp_txt)
	_assert(not alpha_hp_txt.contains("/5"), "Alpha HP text must not contain /5: %s" % alpha_hp_txt)
	_assert(not bravo_hp_txt.contains("/5"), "Bravo HP text must not contain /5: %s" % bravo_hp_txt)

	top_panel.queue_free()
	bot_panel.queue_free()
	await process_frame


func _test_3d_framing_cleanup_and_fx() -> void:
	var bv3d := BoardView3D.new()
	root.add_child(bv3d)

	var board := BoardState.new()
	board.setup_default_board()
	bv3d.set_board_state(board, "alpha_0")

	# Framing checks across 360x640 & 800x960 in both Alpha & Bravo perspectives
	var corners: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(GameTypes.BOARD_WIDTH - 1, 0),
		Vector2i(0, GameTypes.BOARD_HEIGHT - 1),
		Vector2i(GameTypes.BOARD_WIDTH - 1, GameTypes.BOARD_HEIGHT - 1),
	]
	for vp_sz in [Vector2(360, 640), Vector2(800, 960)]:
		bv3d.size = vp_sz
		bv3d._on_resized()
		await process_frame
		for team in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
			bv3d.set_perspective_for_team(team)
			await process_frame
			for c in corners:
				_assert(bv3d.is_coord_in_view(c), "Corner %s clipped at %s for team %d" % [str(c), str(vp_sz), team])

	# Valid move cleanup on clear_valid_moves() and set_interactive(false)
	var moves: Array[Vector2i] = [Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)]
	bv3d.set_interactive(true)
	bv3d.set_valid_moves(moves)
	await process_frame
	_assert(bv3d.get_active_valid_move_marker_count() == 3, "Expected 3 active 3D move markers")
	bv3d.clear_valid_moves()
	await process_frame
	_assert(bv3d.get_active_valid_move_marker_count() == 0, "Expected 0 markers after clear_valid_moves()")
	_assert(not bv3d.has_visible_valid_moves(), "has_visible_valid_moves() must be false after clear")

	bv3d.set_valid_moves(moves)
	await process_frame
	bv3d.set_interactive(false)
	await process_frame
	_assert(bv3d.get_active_valid_move_marker_count() == 0, "Expected 0 markers after set_interactive(false)")

	# Smooth movement tween (Knight jump)
	var knight: BoardState.PieceState = board.get_piece("alpha_0")
	if knight != null:
		knight.role = GameTypes.PieceRole.KNIGHT
		knight.coord = Vector2i(knight.coord.x, knight.coord.y + 1)
		bv3d.set_board_state(board, "alpha_0")
		await process_frame
		_assert(bv3d.has_active_move_animations(), "Expected active move tween after piece coordinate change")

	# Battle FX & Act 3 Golden Final atmosphere
	bv3d.trigger_king_hit_effect(GameTypes.BRAVO_KING_START, 0.25)
	bv3d.trigger_promotion_glow(Vector2i(3, 9), 0.60)
	bv3d.trigger_shield_break_effect(Vector2i(3, 4), 0.45)
	_assert(bv3d.is_shield_break_active(), "Expected shield break effect active")

	bv3d.set_match_act(GameTypes.MatchAct.ACT_3_GOLDEN_FINAL)
	_assert(bv3d.is_golden_final_atmosphere_active(), "Expected Act 3 Golden Final atmosphere active")
	bv3d.set_match_act(GameTypes.MatchAct.ACT_1_OPENING)
	_assert(not bv3d.is_golden_final_atmosphere_active(), "Expected Act 1 atmosphere reset")

	bv3d.queue_free()
	await process_frame
