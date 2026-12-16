extends SceneTree
## Headless unit tests for Phase 5A: MiniChessBoard FEN parsing & tap-to-move,
## ChessPieceIcons mappings, and SfxManager procedural AudioStreamWAV synthesis.
## Run: godot --headless --path . --script res://scripts/tests/test_phase5a_ux.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")
const MiniChessBoard = preload("res://scripts/ui/mini_chess_board.gd")
const SfxManager = preload("res://scripts/audio/sfx_manager.gd")

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	print("=== Chess Conquest 3v3 Phase 5A UX Tests ===")
	_test_piece_icon_mappings()
	_test_mini_chess_board_fen_and_puzzles()
	_test_mini_chess_board_tap_to_move()
	_test_sfx_manager_procedural_streams()
	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_piece_icon_mappings() -> void:
	_assert_true(ChessPieceIcons.role_to_kind(GameTypes.PieceRole.KNIGHT) == ChessPieceIcons.PieceKind.KNIGHT, "Role KNIGHT maps to PieceKind.KNIGHT")
	_assert_true(ChessPieceIcons.role_to_kind(GameTypes.PieceRole.ROOK) == ChessPieceIcons.PieceKind.ROOK, "Role ROOK maps to PieceKind.ROOK")
	_assert_true(ChessPieceIcons.role_to_kind(GameTypes.PieceRole.BISHOP) == ChessPieceIcons.PieceKind.BISHOP, "Role BISHOP maps to PieceKind.BISHOP")
	_assert_true(ChessPieceIcons.role_to_kind(GameTypes.PieceRole.QUEEN) == ChessPieceIcons.PieceKind.QUEEN, "Role QUEEN maps to PieceKind.QUEEN")
	_assert_true(ChessPieceIcons.role_to_kind(GameTypes.PieceRole.PAWN) == ChessPieceIcons.PieceKind.PAWN, "Role PAWN maps to PieceKind.PAWN")
	_assert_true(ChessPieceIcons.fen_char_to_kind("K") == ChessPieceIcons.PieceKind.KING, "FEN 'K' maps to PieceKind.KING")
	_assert_true(ChessPieceIcons.fen_char_to_kind("n") == ChessPieceIcons.PieceKind.KNIGHT, "FEN 'n' maps to PieceKind.KNIGHT")
	_assert_true(ChessPieceIcons.fen_char_to_kind("x") == -1, "Invalid FEN char returns -1")


func _test_mini_chess_board_fen_and_puzzles() -> void:
	var bank := QuestionBank.new()
	var err: Error = bank.load_from_file()
	_assert_true(err == OK, "QuestionBank loads JSON for Mate-in-1 FEN verification")

	var mate_count: int = 0
	for i: int in range(1, 9):
		var q_id: String = "mate_%02d" % i
		var raw: Dictionary = bank.get_question_raw(q_id)
		if raw.is_empty():
			continue
		mate_count += 1
		var fen: String = str(raw.get("fen", ""))
		var sol: String = str(raw.get("solution_uci", ""))
		var parsed: Dictionary = MiniChessBoard.parse_fen(fen)
		var pieces: Dictionary = parsed.get("pieces", {})
		var from_coord: Vector2i = MiniChessBoard.algebraic_to_coord(sol.substr(0, 2))
		_assert_true(parsed.get("side_to_move", "") == "w", "%s parses white to move" % q_id)
		_assert_true(pieces.has(from_coord) and bool(pieces[from_coord].get("is_white", false)), "%s has white piece on solution origin %s" % [q_id, sol.substr(0, 2)])

	_assert_true(mate_count == 8, "Verified all 8 Mate-in-1 puzzles in questions_sample.json")


func _test_mini_chess_board_tap_to_move() -> void:
	var mini := MiniChessBoard.new()
	mini.set_fen("6k1/5ppp/8/8/8/8/5QPP/6K1 w - - 0 1")
	_assert_true(mini.get_piece_count() == 8, "MiniChessBoard parses 8 pieces from mate_01 FEN")

	var f2: Vector2i = MiniChessBoard.algebraic_to_coord("f2")
	var g1: Vector2i = MiniChessBoard.algebraic_to_coord("g1")
	var f7: Vector2i = MiniChessBoard.algebraic_to_coord("f7")
	var d1: Vector2i = MiniChessBoard.algebraic_to_coord("d1")
	var d8: Vector2i = MiniChessBoard.algebraic_to_coord("d8")

	_assert_true(f2 == Vector2i(5, 1) and f7 == Vector2i(5, 6), "Algebraic coordinates f2/f7 map accurately")

	# Tap empty square first -> ignored
	var uci_empty: String = mini.select_coord(Vector2i(0, 0))
	_assert_true(uci_empty.is_empty() and mini.get_selected_uci().is_empty(), "Tapping empty square first does not select a move")

	# Tap f2 (White Queen) -> origin selected
	var uci_1: String = mini.select_coord(f2)
	_assert_true(uci_1.is_empty() and mini.get_selected_uci().is_empty(), "Tapping origin f2 waits for target")

	# Tap another friendly piece g1 -> switches origin cleanly
	mini.select_coord(g1)
	# Re-tap g1 -> deselects
	mini.select_coord(g1)
	# Tap f2 then f7 -> completes "f2f7"
	mini.select_coord(f2)
	var uci_2: String = mini.select_coord(f7)
	_assert_true(uci_2 == "f2f7" and mini.get_selected_uci() == "f2f7", "Tapping f2 then f7 produces UCI 'f2f7'")

	# Sync from text input UCI
	mini.set_move_from_uci("d1d8")
	_assert_true(mini.get_selected_uci() == "d1d8" and d1 == Vector2i(3, 0) and d8 == Vector2i(3, 7), "set_move_from_uci syncs board selection")
	mini.free()


func _test_sfx_manager_procedural_streams() -> void:
	var sfx := SfxManager.new()
	var names: Array[String] = [
		"tile_select",
		"question_open",
		"answer_correct",
		"answer_wrong",
		"damage",
		"victory",
		"defeat",
	]
	for sfx_name: String in names:
		var wav: AudioStreamWAV = sfx.get_stream(sfx_name)
		_assert_true(wav != null and wav.data.size() > 0, "SfxManager generates non-empty AudioStreamWAV for '%s'" % sfx_name)

	_assert_true(not sfx.is_muted(), "SfxManager starts unmuted by default")
	sfx.set_muted(true, false)
	_assert_true(sfx.is_muted(), "SfxManager set_muted(true, false) mutes cleanly")
	sfx.set_muted(false, false)
	_assert_true(not sfx.is_muted(), "SfxManager set_muted(false, false) unmutes cleanly")
	sfx.free()
