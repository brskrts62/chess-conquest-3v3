class_name MainScene
extends Control
## Top-level local 3v3 prototype controller connecting MatchManager, LocalBotAI,
## BoardView, HudPanel, QuestionModal, and the Match Over / Play Again overlay.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")

const HUMAN_PIECE_ID: String = "alpha_0"

var _match_manager: MatchManager = MatchManager.new()
var _bot_ai: LocalBotAI = LocalBotAI.new()
var _hud: HudPanel = HudPanel.new()

var _board_view: BoardView
var _question_modal: QuestionModal
var _match_over_overlay: Control
var _match_over_card: PanelContainer
var _winner_label: Label
var _summary_label: Label
var _play_again_button: Button

var _human_acted_this_phase: bool = false
var _human_has_question: bool = false
var _status_key: String = "BOARD_SELECT_TARGET"

var _visual_resolution_remaining: float = 0.0
var _post_resolution_phase: int = TurnResolver.TurnPhase.IDLE


func _ready() -> void:
	_apply_full_rect(self)
	_build_scene_tree()
	_connect_signals()
	_hud.bind_locale_manager(self)
	resized.connect(_update_match_over_card_width)
	_start_new_match()


func _process(delta: float) -> void:
	if _match_manager == null:
		return

	var current_phase: int = _match_manager.get_phase()
	if current_phase == TurnResolver.TurnPhase.MATCH_OVER or current_phase == TurnResolver.TurnPhase.IDLE:
		return

	if _visual_resolution_remaining > 0.0:
		_visual_resolution_remaining = maxf(0.0, _visual_resolution_remaining - delta)
		_refresh_hud(TurnResolver.TurnPhase.RESOLUTION, _visual_resolution_remaining, float(GameTypes.RESOLUTION_PHASE_SECONDS))
		if _visual_resolution_remaining <= 0.0:
			_enter_visual_phase(_post_resolution_phase)
		return

	# Tick bots and core match timer.
	var bot_events: Array[Dictionary] = _bot_ai.tick(delta, _match_manager)
	for ev: Dictionary in bot_events:
		if str(ev.get("type", "")) == "bishop_support" and str(ev.get("ally_id", "")) == HUMAN_PIECE_ID:
			var res: Dictionary = ev.get("result", {})
			_question_modal.apply_bishop_elimination(res.get("eliminated_indices", []))
			_status_key = "BOARD_BISHOP_APPLIED"

	_match_manager.tick(delta)

	# Re-read phase in case tick() advanced it.
	current_phase = _match_manager.get_phase()
	if _visual_resolution_remaining > 0.0 or current_phase == TurnResolver.TurnPhase.MATCH_OVER:
		return

	# Fast-forward phase if human and all 5 bots have already locked in.
	if _human_acted_this_phase and _bot_ai.all_bots_ready(current_phase):
		if current_phase == TurnResolver.TurnPhase.SELECTION:
			_match_manager.advance_to_question_phase()
			return
		elif current_phase == TurnResolver.TurnPhase.QUESTION:
			_match_manager.resolve_current_turn()
			return
		elif current_phase == TurnResolver.TurnPhase.FINAL_QUESTION:
			_match_manager.resolve_final_question()
			return

	var remaining: float = _match_manager.turn_resolver.phase_time_remaining
	var total_dur: float = _match_manager.turn_resolver.get_phase_duration(current_phase)
	_refresh_hud(current_phase, remaining, total_dur)
	if _question_modal.visible:
		_question_modal.update_timer(remaining, total_dur)


func _apply_full_rect(ctrl: Control) -> void:
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0
	ctrl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ctrl.grow_vertical = Control.GROW_DIRECTION_BOTH


func _build_scene_tree() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.11, 1.0)
	add_child(bg)
	_apply_full_rect(bg)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	_apply_full_rect(margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_theme_constant_override("separation", 16)
	margin.add_child(main_vbox)

	# 1. Top HUD
	main_vbox.add_child(_hud.create_top_panel())

	# 2. Middle Expandable BoardView
	_board_view = BoardView.new()
	_board_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_view.clip_contents = true
	main_vbox.add_child(_board_view)

	# 3. Bottom HUD
	main_vbox.add_child(_hud.create_bottom_panel())

	# 4. Question Modal Overlay
	_question_modal = QuestionModal.new()
	add_child(_question_modal)
	_apply_full_rect(_question_modal)

	# 5. Match Over Overlay
	_build_match_over_overlay()


func _build_match_over_overlay() -> void:
	_match_over_overlay = Control.new()
	_match_over_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_match_over_overlay.visible = false
	add_child(_match_over_overlay)
	_apply_full_rect(_match_over_overlay)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.07, 0.85)
	_match_over_overlay.add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	_match_over_overlay.add_child(center)
	_apply_full_rect(center)

	_match_over_card = PanelContainer.new()
	_match_over_card.custom_minimum_size = Vector2(972, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.15, 0.21, 0.98)
	style.border_color = Color(1.0, 0.82, 0.25, 1.0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(36)
	_match_over_card.add_theme_stylebox_override("panel", style)
	center.add_child(_match_over_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	_match_over_card.add_child(vbox)

	_winner_label = Label.new()
	_winner_label.add_theme_font_size_override("font_size", 42)
	_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_winner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_winner_label)

	_summary_label = Label.new()
	_summary_label.add_theme_font_size_override("font_size", 30)
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_summary_label)

	_play_again_button = Button.new()
	_play_again_button.custom_minimum_size = Vector2(0, 80)
	_play_again_button.add_theme_font_size_override("font_size", 30)
	_play_again_button.pressed.connect(_start_new_match)
	vbox.add_child(_play_again_button)

	_update_match_over_card_width()


func _update_match_over_card_width() -> void:
	if _match_over_card == null:
		return
	var target_w: float = floorf(size.x * 0.90) if size.x > 0.0 else 972.0
	_match_over_card.custom_minimum_size = Vector2(maxf(320.0, target_w), 0.0)


func _connect_signals() -> void:
	_match_manager.phase_changed.connect(_on_match_phase_changed)
	_match_manager.turn_resolved.connect(_on_turn_resolved)
	_match_manager.match_ended.connect(_on_match_ended)

	_board_view.move_selected.connect(_on_board_move_selected)
	_hud.castle_requested.connect(_on_castle_requested)
	_hud.bishop_support_requested.connect(_on_bishop_support_requested)
	_hud.pass_requested.connect(_on_pass_requested)
	_hud.language_cycle_requested.connect(_on_language_cycle_requested)

	_question_modal.answer_submitted.connect(_on_modal_answer_submitted)
	_question_modal.bishop_support_requested.connect(_on_bishop_support_requested)

	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))


func _start_new_match() -> void:
	_match_over_overlay.visible = false
	_question_modal.close_modal()
	_visual_resolution_remaining = 0.0
	_post_resolution_phase = TurnResolver.TurnPhase.IDLE

	var locale_code: String = _get_active_locale()
	var alpha_roles: Array[int] = [
		GameTypes.PieceRole.KNIGHT,
		GameTypes.PieceRole.BISHOP,
		GameTypes.PieceRole.ROOK,
	]
	var bravo_roles: Array[int] = [
		GameTypes.PieceRole.QUEEN,
		GameTypes.PieceRole.BISHOP,
		GameTypes.PieceRole.ROOK,
	]

	_bot_ai.configure(HUMAN_PIECE_ID, 0.72)
	var err: Error = _match_manager.start_match(alpha_roles, bravo_roles, locale_code)
	if err != OK:
		push_error("MainScene: Failed to start match (error %d)" % err)
		return

	_question_modal.set_question_bank(_match_manager.get_question_bank())
	_board_view.set_board_state(_match_manager.get_board(), HUMAN_PIECE_ID)
	_enter_visual_phase(TurnResolver.TurnPhase.SELECTION)


func _on_match_phase_changed(new_phase: int, _duration: float) -> void:
	if _visual_resolution_remaining > 0.0:
		_post_resolution_phase = new_phase
		return
	if new_phase == TurnResolver.TurnPhase.RESOLUTION:
		return
	_enter_visual_phase(new_phase)


func _on_turn_resolved(_summary: Dictionary) -> void:
	_question_modal.close_modal()
	_board_view.set_valid_moves([])
	_board_view.set_locked_target(Vector2i(-1, -1))
	_board_view.set_interactive(false)
	_board_view.refresh_view()

	_visual_resolution_remaining = float(GameTypes.RESOLUTION_PHASE_SECONDS)
	_post_resolution_phase = _match_manager.get_phase()
	_refresh_hud(TurnResolver.TurnPhase.RESOLUTION, _visual_resolution_remaining, float(GameTypes.RESOLUTION_PHASE_SECONDS))


func _on_match_ended(winner_team: int, _reason: String) -> void:
	_visual_resolution_remaining = 0.0
	_question_modal.close_modal()
	_board_view.set_interactive(false)
	_board_view.refresh_view()
	_update_match_over_texts(winner_team)
	_update_match_over_card_width()
	_match_over_overlay.visible = true


func _enter_visual_phase(phase: int) -> void:
	var board: BoardState = _match_manager.get_board()
	_board_view.set_board_state(board, HUMAN_PIECE_ID)

	if phase == TurnResolver.TurnPhase.SELECTION:
		_question_modal.close_modal()
		_human_acted_this_phase = false
		_human_has_question = false
		_status_key = "BOARD_SELECT_TARGET"
		_board_view.set_locked_target(Vector2i(-1, -1))
		_board_view.set_valid_moves(MoveRules.get_valid_moves(board, HUMAN_PIECE_ID))
		_board_view.set_interactive(true)
		_bot_ai.on_phase_started(phase, _match_manager)

	elif phase == TurnResolver.TurnPhase.QUESTION:
		_board_view.set_interactive(false)
		_board_view.set_valid_moves([])
		var q_payload: Dictionary = _match_manager.get_assigned_question(HUMAN_PIECE_ID)
		_human_has_question = not q_payload.is_empty()
		_human_acted_this_phase = not _human_has_question
		if _human_has_question:
			_question_modal.open_question(q_payload, false, _can_alpha_bishop_support())
		else:
			_status_key = "BOARD_NO_QUESTION"
		_bot_ai.on_phase_started(phase, _match_manager)

	elif phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		_board_view.set_interactive(false)
		_board_view.set_valid_moves([])
		_human_has_question = true
		_human_acted_this_phase = false
		var final_payload: Dictionary = _match_manager.get_final_question_payload()
		_question_modal.open_question(final_payload, true, false)
		_bot_ai.on_phase_started(phase, _match_manager)

	var remaining: float = _match_manager.turn_resolver.phase_time_remaining
	var total_dur: float = _match_manager.turn_resolver.get_phase_duration(phase)
	_refresh_hud(phase, remaining, total_dur)


func _on_board_move_selected(piece_id: String, target_coord: Vector2i) -> void:
	var res: Dictionary = _match_manager.submit_move(piece_id, target_coord)
	if bool(res.get("accepted", false)):
		_human_acted_this_phase = true
		_status_key = "BOARD_MOVE_LOCKED"
		_board_view.set_locked_target(target_coord)
		_board_view.set_valid_moves([])
		_refresh_hud(
			_match_manager.get_phase(),
			_match_manager.turn_resolver.phase_time_remaining,
			_match_manager.turn_resolver.get_phase_duration(_match_manager.get_phase())
		)


func _on_castle_requested() -> void:
	var rook_id: String = _find_castling_rook_id(GameTypes.Team.ALPHA)
	if rook_id.is_empty():
		return
	var res: Dictionary = _match_manager.submit_castle(rook_id)
	if bool(res.get("accepted", false)):
		_human_acted_this_phase = true
		_status_key = "BOARD_CASTLE_LOCKED"
		_board_view.set_locked_target(Vector2i(-1, -1))
		_board_view.set_valid_moves([])
		_refresh_hud(
			_match_manager.get_phase(),
			_match_manager.turn_resolver.phase_time_remaining,
			_match_manager.turn_resolver.get_phase_duration(_match_manager.get_phase())
		)


func _on_pass_requested() -> void:
	var res: Dictionary = _match_manager.submit_pass(HUMAN_PIECE_ID)
	if bool(res.get("accepted", false)):
		_human_acted_this_phase = true
		_status_key = "BOARD_PASS_LOCKED"
		_board_view.set_locked_target(Vector2i(-1, -1))
		_board_view.set_valid_moves([])
		_refresh_hud(
			_match_manager.get_phase(),
			_match_manager.turn_resolver.phase_time_remaining,
			_match_manager.turn_resolver.get_phase_duration(_match_manager.get_phase())
		)


func _on_bishop_support_requested() -> void:
	var bishop: BoardState.PieceState = _find_alpha_bishop()
	if bishop == null:
		return
	var res: Dictionary = _match_manager.use_bishop_support(bishop.piece_id, HUMAN_PIECE_ID)
	if bool(res.get("ok", false)):
		_status_key = "BOARD_BISHOP_APPLIED"
		_question_modal.apply_bishop_elimination(res.get("eliminated_indices", []))


func _on_modal_answer_submitted(answer: Variant, response_time_ms: int) -> void:
	var res: Dictionary = _match_manager.submit_answer(HUMAN_PIECE_ID, answer, response_time_ms)
	if bool(res.get("accepted", false)):
		_human_acted_this_phase = true


func _on_language_cycle_requested() -> void:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("cycle_locale"):
		locale_mgr.call("cycle_locale")


func _on_locale_changed(new_locale: String) -> void:
	_match_manager.active_locale = _match_manager.get_question_bank().resolve_locale(new_locale)
	if _match_over_overlay.visible:
		_update_match_over_texts(_match_manager.get_winner_team())


func _refresh_hud(phase: int, time_remaining: float, phase_duration: float) -> void:
	var board: BoardState = _match_manager.get_board()
	var alpha_king: BoardTile = board.get_king_tile(GameTypes.Team.ALPHA)
	var bravo_king: BoardTile = board.get_king_tile(GameTypes.Team.BRAVO)
	var human_piece: BoardState.PieceState = board.get_piece(HUMAN_PIECE_ID)
	var bishop: BoardState.PieceState = _find_alpha_bishop()

	var alpha_hp: int = alpha_king.king_hp if alpha_king != null else 0
	var bravo_hp: int = bravo_king.king_hp if bravo_king != null else 0
	var human_role: int = human_piece.role if human_piece != null else GameTypes.PieceRole.KNIGHT
	var can_castle: bool = not _find_castling_rook_id(GameTypes.Team.ALPHA).is_empty()
	var castle_used: bool = board.has_used_castling(GameTypes.Team.ALPHA)
	var can_bishop: bool = _can_alpha_bishop_support()
	var bishop_cd: int = bishop.ability_cooldown if bishop != null else 0

	_hud.update_hud(
		board.current_turn,
		phase,
		time_remaining,
		phase_duration,
		alpha_hp,
		bravo_hp,
		human_role,
		can_castle,
		castle_used,
		can_bishop,
		bishop_cd,
		_status_key
	)


func _find_castling_rook_id(team: int) -> String:
	var board: BoardState = _match_manager.get_board()
	for piece: BoardState.PieceState in board.get_team_pieces(team):
		if piece.role == GameTypes.PieceRole.ROOK and MoveRules.can_castle(board, team, piece.piece_id):
			return piece.piece_id
	return ""


func _find_alpha_bishop() -> BoardState.PieceState:
	var board: BoardState = _match_manager.get_board()
	for piece: BoardState.PieceState in board.get_team_pieces(GameTypes.Team.ALPHA):
		if piece.role == GameTypes.PieceRole.BISHOP:
			return piece
	return null


func _can_alpha_bishop_support() -> bool:
	var bishop: BoardState.PieceState = _find_alpha_bishop()
	if bishop == null or bishop.ability_cooldown > 0:
		return false
	var q_payload: Dictionary = _match_manager.get_assigned_question(HUMAN_PIECE_ID)
	if q_payload.is_empty():
		return false
	if str(q_payload.get("type", "")) != "multiple_choice":
		return false
	return not q_payload.has("eliminated_indices")


func _update_match_over_texts(winner_team: int) -> void:
	_winner_label.text = TranslationServer.translate("GAME_WIN_ALPHA") if winner_team == GameTypes.Team.ALPHA else TranslationServer.translate("GAME_WIN_BRAVO")
	var col: Color = Color(0.45, 0.78, 1.0, 1.0) if winner_team == GameTypes.Team.ALPHA else Color(1.0, 0.45, 0.45, 1.0)
	_winner_label.add_theme_color_override("font_color", col)
	_summary_label.text = TranslationServer.translate("GAME_FINAL_SUMMARY") % _match_manager.get_board().current_turn
	_play_again_button.text = TranslationServer.translate("UI_BTN_PLAY_AGAIN")


func _get_active_locale() -> String:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("get_locale"):
		return str(locale_mgr.call("get_locale"))
	return TranslationServer.get_locale()
