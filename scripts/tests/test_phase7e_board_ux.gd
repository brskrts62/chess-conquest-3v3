extends SceneTree
## Headless unit tests for Phase 7E:
## - Local player "YOU" badge bottom-center rect never overlaps resolution or fortification badges
## - Tapping teammate, enemy, or King base in SELECTION triggers invalid_piece_tapped + attention flash without locking move
## - Tapping a valid move still emits move_selected cleanly and clears the HUD hint
## - TR/EN/RU localization keys for BOARD_HINT_OWN_PIECE_ONLY and LOBBY_BADGE_YOU
## Run: godot --headless --path . --script res://scripts/tests/test_phase7e_board_ux.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 7E Board UX Tests ===")
	_test_you_badge_non_overlap()
	_test_invalid_piece_tap_signal_and_attention()
	_test_main_scene_hint_lifecycle()
	_test_localization_keys()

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


func _test_you_badge_non_overlap() -> void:
	var all_clear: bool = true
	for tile_sz: float in [32.0, 48.0, 64.0, 96.0, 128.0]:
		var tile_rect := Rect2(Vector2(100.0, 100.0), Vector2(tile_sz, tile_sz))
		var you_rect: Rect2 = BoardView.get_local_you_badge_rect(tile_rect)
		var res_rect: Rect2 = BoardView.get_resolution_badge_rect(tile_rect)
		var fort_rect: Rect2 = BoardView.get_fortification_badge_rect(tile_rect)
		if not tile_rect.encloses(you_rect):
			all_clear = false
			printerr("[FAIL] YOU badge outside tile_rect at size %.1f: %s" % [tile_sz, str(you_rect)])
		if you_rect.intersects(res_rect):
			all_clear = false
			printerr("[FAIL] YOU badge intersects resolution badge at size %.1f" % tile_sz)
		if you_rect.intersects(fort_rect):
			all_clear = false
			printerr("[FAIL] YOU badge intersects fortification badge at size %.1f" % tile_sz)
	_assert_true(
		all_clear,
		"Local YOU badge (bottom-center) fits inside tile and never overlaps top-left or top-right badges"
	)


func _test_invalid_piece_tap_signal_and_attention() -> void:
	var board := BoardState.new()
	board.setup_default_board()

	var view := BoardView.new()
	view.size = Vector2(800, 1000)
	root.add_child(view)

	var valid_moves: Array[Vector2i] = MoveRules.get_valid_moves(board, "alpha_0")
	view.set_board_state(board, "alpha_0")
	view.set_valid_moves(valid_moves)
	view.set_interactive(true)

	var invalid_events: Array = []
	var move_events: Array = []
	view.invalid_piece_tapped.connect(func(pid: String, coord: Vector2i) -> void:
		invalid_events.append({"piece_id": pid, "coord": coord})
	)
	view.move_selected.connect(func(pid: String, coord: Vector2i) -> void:
		move_events.append({"piece_id": pid, "coord": coord})
	)

	var ally_piece: BoardState.PieceState = board.get_piece("alpha_1")
	var enemy_piece: BoardState.PieceState = board.get_piece("bravo_0")
	var king_tile = board.get_king_tile(GameTypes.Team.ALPHA)

	# 1) Tap teammate piece -> triggers invalid_piece_tapped + attention flash, no move_selected
	view._handle_tile_click(ally_piece.coord)
	_assert_true(
		invalid_events.size() == 1
		and str(invalid_events[0]["piece_id"]) == "alpha_1"
		and view.is_attention_flash_active()
		and move_events.is_empty(),
		"Tapping teammate piece emits invalid_piece_tapped, activates attention flash, and does not lock a move"
	)

	# 2) Tap enemy piece not in valid moves -> triggers invalid_piece_tapped, no move_selected
	invalid_events.clear()
	view._handle_tile_click(enemy_piece.coord)
	_assert_true(
		invalid_events.size() == 1
		and str(invalid_events[0]["piece_id"]) == "bravo_0"
		and move_events.is_empty(),
		"Tapping enemy piece emits invalid_piece_tapped without locking a move"
	)

	# 3) Tap own King base -> triggers king_clicked for King Escape without locking a move
	var king_events: Array = []
	view.king_clicked.connect(func(team_id: int) -> void: king_events.append(team_id))
	invalid_events.clear()
	view._handle_tile_click(king_tile.coord)
	_assert_true(
		king_events.size() == 1
		and int(king_events[0]) == GameTypes.Team.ALPHA
		and move_events.is_empty(),
		"Tapping own King base emits king_clicked for King Escape without locking a move"
	)

	# 4) Tap a valid move after invalid taps -> move_selected still works normally
	invalid_events.clear()
	var target: Vector2i = valid_moves[0]
	view._handle_tile_click(target)
	_assert_true(
		move_events.size() == 1
		and move_events[0]["coord"] == target
		and invalid_events.is_empty(),
		"Valid move selection still succeeds immediately after invalid piece taps"
	)

	root.remove_child(view)
	view.free()


func _test_main_scene_hint_lifecycle() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("set_locale"):
		locale_mgr.call("set_locale", "tr", false)
	else:
		TranslationServer.set_locale("tr")

	var scene := MainScene.new()
	root.add_child(scene)
	scene._start_new_match(GameTypes.PieceRole.KNIGHT)

	var board: BoardState = scene._match_manager.get_board()
	var ally: BoardState.PieceState = board.get_piece("alpha_1")
	scene._board_view._handle_tile_click(ally.coord)

	var role_name: String = TranslationServer.translate("PIECE_KNIGHT_NAME")
	_assert_true(
		scene._status_key == "BOARD_HINT_OWN_PIECE_ONLY"
		and scene._hud.get_status_text().find(role_name) != -1
		and not scene._human_acted_this_phase,
		"MainScene shows localized own-piece hint with role name when tapping teammate"
	)

	# Valid move clears hint
	var valid_moves: Array[Vector2i] = MoveRules.get_valid_moves(board, "alpha_0")
	scene._board_view._handle_tile_click(valid_moves[0])
	_assert_true(
		scene._status_key == "BOARD_MOVE_LOCKED"
		and scene._human_acted_this_phase,
		"Selecting a valid move clears the teammate-tap hint to BOARD_MOVE_LOCKED"
	)

	# Test pass clearing hint in a fresh match
	scene._start_new_match(GameTypes.PieceRole.ROOK)
	board = scene._match_manager.get_board()
	ally = board.get_piece("alpha_1")
	scene._board_view._handle_tile_click(ally.coord)
	_assert_true(
		scene._status_key == "BOARD_HINT_OWN_PIECE_ONLY",
		"Hint appears for Rook local player on teammate tap"
	)
	scene._on_pass_requested()
	_assert_true(
		scene._status_key == "BOARD_PASS_LOCKED",
		"Passing clears the teammate-tap hint to BOARD_PASS_LOCKED"
	)

	# Test phase transition clearing hint
	scene._start_new_match(GameTypes.PieceRole.BISHOP)
	board = scene._match_manager.get_board()
	ally = board.get_piece("alpha_1")
	scene._board_view._handle_tile_click(ally.coord)
	scene._enter_visual_phase(TurnResolver.TurnPhase.QUESTION)
	_assert_true(
		scene._status_key != "BOARD_HINT_OWN_PIECE_ONLY",
		"Entering QUESTION phase clears the teammate-tap hint"
	)

	TranslationServer.set_locale(prev_locale)
	root.remove_child(scene)
	scene.free()


func _test_localization_keys() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var hint_raw: String = TranslationServer.translate("BOARD_HINT_OWN_PIECE_ONLY")
		var you_badge: String = TranslationServer.translate("LOBBY_BADGE_YOU")
		_assert_true(
			not hint_raw.is_empty()
			and hint_raw != "BOARD_HINT_OWN_PIECE_ONLY"
			and hint_raw.find("%s") != -1
			and not you_badge.is_empty()
			and you_badge != "LOBBY_BADGE_YOU",
			"BOARD_HINT_OWN_PIECE_ONLY and LOBBY_BADGE_YOU translate cleanly in '%s'" % loc
		)
	TranslationServer.set_locale(prev_locale)
