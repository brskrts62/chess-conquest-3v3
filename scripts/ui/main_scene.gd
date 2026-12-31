class_name MainScene
extends Control
## Top-level local 3v3 prototype controller connecting MatchManager, LocalBotAI,
## BoardView, HudPanel, QuestionModal, and the Match Over / Play Again overlay.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")
const TurnRevealCard = preload("res://scripts/ui/turn_reveal_card.gd")
const GoldenFinalPanel = preload("res://scripts/ui/golden_final_panel.gd")
const AuctionPanel = preload("res://scripts/ui/auction_panel.gd")
const PromotionPanel = preload("res://scripts/ui/promotion_panel.gd")
const OnboardingTracker = preload("res://scripts/core/onboarding_tracker.gd")
const FairPlayGuard = preload("res://scripts/core/fair_play_guard.gd")
const MomentumBar = preload("res://scripts/ui/momentum_bar.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const RoleSelectView = preload("res://scripts/ui/role_select_view.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const DedicatedServer = preload("res://scripts/network/dedicated_server.gd")
const RulesModal = preload("res://scripts/ui/rules_modal.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")

const HUMAN_PIECE_ID: String = "alpha_0"

enum ScreenState {
	MAIN_MENU = 0,
	ROLE_SELECT = 1,
	IN_MATCH = 2,
	ONLINE_LOBBY = 3,
}

var _match_manager: MatchManager = MatchManager.new()
var _bot_ai: LocalBotAI = LocalBotAI.new()
var _hud: HudPanel = HudPanel.new()
var _network_manager: NetworkManager
var _online_bridge: OnlineMatchBridge
var _dedicated_server: DedicatedServer = null

var _screen_state: int = ScreenState.MAIN_MENU
var _selected_human_role: int = GameTypes.PieceRole.KNIGHT
var _selected_match_settings: Dictionary = GameTypes.get_default_match_settings()
var _is_online_match: bool = false
var _local_piece_id: String = HUMAN_PIECE_ID
var _local_team: int = GameTypes.Team.ALPHA
var _online_last_visual_phase: int = TurnResolver.TurnPhase.IDLE
var _online_last_visual_turn: int = -1
var _online_last_visual_act: int = -1
var _online_last_visual_actor_key: String = ""
var _online_final_turn: int = 1

var _match_container: MarginContainer
var _main_vbox: VBoxContainer
var _content_hbox: HBoxContainer
var _side_panel: PanelContainer
var _portrait_resolution_slot: VBoxContainer
var _main_menu_view: MainMenuView
var _role_select_view: RoleSelectView
var _online_lobby_view: OnlineLobbyView
var _board_stage: Control
var _board_view: BoardView
var _board_view_3d: BoardView3D
var _momentum_bar: MomentumBar
var _is_3d_board_mode: bool = true
var _fair_play_guard: FairPlayGuard = FairPlayGuard.new()
var _question_modal: QuestionModal
var _turn_reveal_card: TurnRevealCard
var _golden_final_panel: GoldenFinalPanel
var _auction_panel: AuctionPanel
var _promotion_panel: PromotionPanel
var _rules_modal: RulesModal
var _onboarding: OnboardingTracker = OnboardingTracker.new()
var _match_over_overlay: Control
var _match_over_card: PanelContainer
var _match_over_body_box: VBoxContainer
var _winner_label: Label
var _match_over_reason_label: Label
var _summary_label: Label
var _series_score_label: Label
var _mvp_panel: PanelContainer
var _mvp_label: Label
var _turning_point_panel: PanelContainer
var _turning_point_header_label: Label
var _turning_point_desc_label: Label
var _mini_analysis_panel: PanelContainer
var _mini_analysis_label: Label
var _match_over_tab_row: HBoxContainer
var _tab_stats_button: Button
var _tab_answers_button: Button
var _stats_panel: PanelContainer
var _stats_scroll: ScrollContainer
var _stats_container: VBoxContainer
var _answers_panel: PanelContainer
var _wrong_only_toggle: CheckButton
var _answers_scroll: ScrollContainer
var _answers_list: VBoxContainer
var _share_result_button: Button
var _play_again_button: Button
var _return_lobby_button: Button
var _match_over_waiting_label: Label
var _main_menu_button: Button
var _match_over_actions_row: HBoxContainer
var _surrender_confirm_overlay: Control
var _surrender_confirm_panel: PanelContainer
var _surrender_confirm_label: Label
var _surrender_confirm_yes_btn: Button
var _surrender_confirm_no_btn: Button

var _match_over_winner_team: int = GameTypes.Team.NONE
var _match_over_reason: String = ""
var _match_over_active_tab: int = 0
var _review_wrong_only: bool = false
var _cached_match_over_stats: Dictionary = {}
var _local_series_wins: Dictionary = {
	GameTypes.Team.ALPHA: 0,
	GameTypes.Team.BRAVO: 0,
}
var _share_copied_feedback_remaining: float = 0.0

var _human_acted_this_phase: bool = false
var _human_voted_act2: bool = false
var _human_has_question: bool = false
var _status_key: String = "BOARD_SELECT_TARGET"

var _visual_resolution_remaining: float = 0.0
var _visual_resolution_turn: int = -1
var _post_resolution_phase: int = TurnResolver.TurnPhase.IDLE
var _turn_start_positions: Dictionary = {}
var _turn_start_roles: Dictionary = {}


func _ready() -> void:
	if DedicatedServer.has_server_flag():
		_network_manager = NetworkManager.new()
		_network_manager.name = "NetworkManager"
		add_child(_network_manager)

		_online_bridge = OnlineMatchBridge.new()
		_online_bridge.name = "OnlineMatchBridge"
		add_child(_online_bridge)
		_online_bridge.bind_network_manager(_network_manager)

		_dedicated_server = DedicatedServer.new()
		_dedicated_server.name = "DedicatedServer"
		add_child(_dedicated_server)
		_dedicated_server.attach_network(_network_manager, _online_bridge)
		var server_err: Error = _dedicated_server.start_from_cli()
		if server_err != OK:
			printerr("[DedicatedServer] Fatal startup error (err=%d:%s). Exiting with code 1." % [
				server_err,
				error_string(server_err),
			])
			get_tree().quit(1)
		return

	_apply_full_rect(self)
	theme = UiStyle.create_app_theme()
	_build_scene_tree()
	_connect_signals()
	_hud.bind_locale_manager(self)
	_hud.bind_sfx_manager(self)
	resized.connect(apply_responsive_layout)
	apply_responsive_layout()
	_show_screen(ScreenState.MAIN_MENU)
	call_deferred("_run_deferred_startup")


func _run_deferred_startup() -> void:
	var prewarm_ws_url: String = NetworkManager.DEFAULT_PRODUCTION_WSS_URL
	if OnlineLobbyView.is_web_platform():
		var raw_search: Variant = JavaScriptBridge.eval("try{return String(window.location.search||'');}catch(e){return '';}", true)
		var search_str: String = "" if raw_search == null or str(raw_search) == "null" else str(raw_search)
		var raw_proto: Variant = JavaScriptBridge.eval("try{return String(window.location.protocol||'');}catch(e){return '';}", true)
		var proto_str: String = "" if raw_proto == null or str(raw_proto) == "null" else str(raw_proto)
		apply_startup_invite_query(search_str, proto_str)
		var parsed_startup: Dictionary = NetworkManager.parse_invite_query(search_str, proto_str)
		var startup_ws: String = str(parsed_startup.get("ws_url", ""))
		if not startup_ws.is_empty():
			prewarm_ws_url = startup_ws
	if _network_manager != null:
		_network_manager.prewarm_server(prewarm_ws_url)


func apply_startup_invite_query(query_string: String, page_protocol: String = "") -> bool:
	if _online_lobby_view == null:
		return false
	var parsed: Dictionary = NetworkManager.parse_invite_query(query_string, page_protocol)
	var has_invite: bool = bool(parsed.get("has_invite", false))
	var wants_private: bool = (str(parsed.get("tab", "")) == "private")
	if not has_invite and not wants_private:
		return false
	_online_lobby_view.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PRIVATE if wants_private else OnlineLobbyView.LobbyEntryMode.PUBLIC)
	_online_lobby_view.apply_invite_query(query_string, page_protocol)
	_show_screen(ScreenState.ONLINE_LOBBY)
	return true


func _process(delta: float) -> void:
	if _dedicated_server != null:
		return
	if _screen_state != ScreenState.IN_MATCH:
		return

	if _hud != null:
		_hud.tick_signal_feedback(delta)

	if _fair_play_guard != null and _fair_play_guard.is_question_active() and _fair_play_guard.poll_web_focus_loss():
		_handle_fair_play_focus_loss()

	if _share_copied_feedback_remaining > 0.0:
		_share_copied_feedback_remaining = maxf(0.0, _share_copied_feedback_remaining - maxf(0.0, delta))
		if _share_copied_feedback_remaining <= 0.0:
			_share_copied_feedback_remaining = 0.0
			if _share_result_button != null:
				_share_result_button.text = TranslationServer.translate("UI_BTN_SHARE_RESULT")

	if _is_online_match:
		_process_online_match(delta)
		return

	if _match_manager == null:
		return

	var current_phase: int = _match_manager.get_phase()
	if current_phase == TurnResolver.TurnPhase.MATCH_OVER or current_phase == TurnResolver.TurnPhase.IDLE:
		return

	if _visual_resolution_remaining > 0.0:
		_visual_resolution_remaining = maxf(0.0, _visual_resolution_remaining - delta)
		var res_total: float = GameTypes.REVEAL_CARD_DURATION_SECONDS if _turn_reveal_card.visible else float(GameTypes.RESOLUTION_PHASE_SECONDS)
		_refresh_hud(TurnResolver.TurnPhase.RESOLUTION, _visual_resolution_remaining, res_total)
		if _turn_reveal_card.visible:
			_turn_reveal_card.update_progress(_visual_resolution_remaining, res_total)
		if _visual_resolution_remaining <= 0.0:
			_turn_reveal_card.close_reveal()
			_board_view.clear_resolution_highlights()
			if _board_view_3d != null:
				_board_view_3d.clear_resolution_highlights()
			_hud.hide_resolution_summary()
			_enter_visual_phase(_post_resolution_phase)
		return

	# Tick bots and core match timer.
	var bot_events: Array[Dictionary] = _bot_ai.tick(delta, _match_manager)
	for ev: Dictionary in bot_events:
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "bishop_support" and str(ev.get("ally_id", "")) == HUMAN_PIECE_ID:
			var res: Dictionary = ev.get("result", {})
			_question_modal.apply_bishop_elimination(res.get("eliminated_indices", []))
			_status_key = "BOARD_BISHOP_APPLIED"
		elif ev_type == "bot_selection" and _match_manager.get_current_act() == GameTypes.MatchAct.ACT_2_TEAM_WAR:
			_board_view.set_team_vote_pins(_match_manager.get_team_move_votes(), _match_manager.get_locked_stage_action())
			if _board_view_3d != null:
				_board_view_3d.set_team_vote_pins(_match_manager.get_team_move_votes(), _match_manager.get_locked_stage_action())
		elif ev_type == "bot_signal" and int(ev.get("team", GameTypes.Team.NONE)) == _local_team:
			_hud.show_team_signal_toast(_format_display_name_for_seat(str(ev.get("piece_id", ""))), int(ev.get("signal_id", 1)))
		elif ev_type == "bot_answer" and int(ev.get("team", GameTypes.Team.NONE)) == _local_team and str(ev.get("question_type", "")) == "multiple_choice":
			var ans_pid: String = str(ev.get("piece_id", ""))
			var ans_v: Variant = ev.get("answer", null)
			if ans_pid != HUMAN_PIECE_ID and _question_modal != null and _question_modal.visible and (typeof(ans_v) == TYPE_INT or typeof(ans_v) == TYPE_FLOAT):
				var b_p: BoardState.PieceState = _match_manager.get_board().get_piece(ans_pid)
				var r_lbl: String = _get_role_localized_name(b_p.role) if b_p != null else ""
				_question_modal.set_teammate_mc_hint(ans_pid, r_lbl, int(ans_v))

	var phase_before_tick: int = current_phase
	_match_manager.tick(delta)

	# Re-read phase in case tick() advanced it.
	current_phase = _match_manager.get_phase()
	if _visual_resolution_remaining > 0.0 or current_phase == TurnResolver.TurnPhase.MATCH_OVER:
		return

	# Fast-forward phase if human and all bots have already locked in (never on the same tick a phase just changed).
	if current_phase == phase_before_tick and _human_acted_this_phase and _bot_ai.all_bots_ready(current_phase):
		if current_phase == TurnResolver.TurnPhase.SELECTION:
			_match_manager.advance_to_question_phase()
			return
		elif current_phase == TurnResolver.TurnPhase.AUCTION and _match_manager.has_all_auction_bids():
			_match_manager.resolve_auction()
			return
		elif current_phase == TurnResolver.TurnPhase.QUESTION and _match_manager.has_all_active_players_answered():
			_match_manager.resolve_current_turn()
			return
		elif current_phase == TurnResolver.TurnPhase.FINAL_QUESTION and _match_manager.has_all_active_players_answered():
			_match_manager.resolve_final_question()
			return

	var remaining: float = _match_manager.turn_resolver.phase_time_remaining
	var total_dur: float = _match_manager.get_phase_duration(current_phase)
	_refresh_hud(current_phase, remaining, total_dur)
	if _question_modal.visible:
		_question_modal.update_timer(remaining, total_dur)
	if _golden_final_panel.visible:
		_golden_final_panel.update_timer(remaining, total_dur)
	if _auction_panel != null and _auction_panel.visible:
		_auction_panel.update_timer(remaining, total_dur)
	if _promotion_panel != null and _promotion_panel.visible:
		_promotion_panel.update_timer(remaining, total_dur)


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
	bg.color = UiStyle.BG_CANVAS
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_apply_full_rect(bg)

	_match_container = MarginContainer.new()
	_match_container.add_theme_constant_override("margin_left", 0)
	_match_container.add_theme_constant_override("margin_right", 0)
	_match_container.add_theme_constant_override("margin_top", 0)
	_match_container.add_theme_constant_override("margin_bottom", 0)
	_match_container.visible = false
	add_child(_match_container)
	_apply_full_rect(_match_container)

	_main_vbox = VBoxContainer.new()
	_main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_vbox.add_theme_constant_override("separation", 0)
	_match_container.add_child(_main_vbox)

	# 1. Top HUD + Portrait Resolution Summary Slot
	_main_vbox.add_child(_hud.create_top_panel())
	_portrait_resolution_slot = VBoxContainer.new()
	_portrait_resolution_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_vbox.add_child(_portrait_resolution_slot)
	var res_banner := _hud.create_resolution_banner()
	_portrait_resolution_slot.add_child(res_banner)

	# 2. Middle Content Row: Board Stage + Docked Right Command Panel (310-350px in landscape)
	_content_hbox = HBoxContainer.new()
	_content_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_hbox.add_theme_constant_override("separation", 0)
	_main_vbox.add_child(_content_hbox)

	_board_stage = Control.new()
	_board_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_stage.size_flags_stretch_ratio = 0.70
	_board_stage.clip_contents = true
	_content_hbox.add_child(_board_stage)

	_board_view = BoardView.new()
	_board_stage.add_child(_board_view)
	_apply_full_rect(_board_view)

	_board_view_3d = BoardView3D.new()
	_board_stage.add_child(_board_view_3d)
	_apply_full_rect(_board_view_3d)

	var turn_banner := _hud.create_board_turn_banner()
	_board_stage.add_child(turn_banner)

	_momentum_bar = MomentumBar.new()
	_momentum_bar.anchor_left = 0.0
	_momentum_bar.anchor_right = 0.0
	_momentum_bar.anchor_top = 0.0
	_momentum_bar.anchor_bottom = 1.0
	_momentum_bar.offset_left = 4.0
	_momentum_bar.offset_right = 13.0
	_momentum_bar.offset_top = 44.0
	_momentum_bar.offset_bottom = -10.0
	_momentum_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_stage.add_child(_momentum_bar)

	set_board_3d_mode(_is_3d_board_mode)

	_side_panel = _hud.create_side_command_panel()
	_side_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_hbox.add_child(_side_panel)

	# 3. Bottom HUD (Portrait mode only)
	_main_vbox.add_child(_hud.create_bottom_panel())

	# 4. Question Modal, Turn Reveal Card & Golden Final Panel
	_question_modal = QuestionModal.new()
	add_child(_question_modal)
	_apply_full_rect(_question_modal)

	_turn_reveal_card = TurnRevealCard.new()
	add_child(_turn_reveal_card)
	_apply_full_rect(_turn_reveal_card)

	_golden_final_panel = GoldenFinalPanel.new()
	add_child(_golden_final_panel)
	_apply_full_rect(_golden_final_panel)

	_auction_panel = AuctionPanel.new()
	add_child(_auction_panel)
	_apply_full_rect(_auction_panel)

	_promotion_panel = PromotionPanel.new()
	add_child(_promotion_panel)
	_apply_full_rect(_promotion_panel)

	# 5. Surrender Confirm Modal & Match Over Overlay
	_build_surrender_confirm_overlay()
	_build_match_over_overlay()

	# 6. Main Menu, Role Selection & Online Lobby Views
	_main_menu_view = MainMenuView.new()
	add_child(_main_menu_view)
	_apply_full_rect(_main_menu_view)

	_role_select_view = RoleSelectView.new()
	_role_select_view.visible = false
	add_child(_role_select_view)
	_apply_full_rect(_role_select_view)

	_network_manager = NetworkManager.new()
	_network_manager.name = "NetworkManager"
	add_child(_network_manager)

	_online_bridge = OnlineMatchBridge.new()
	_online_bridge.name = "OnlineMatchBridge"
	add_child(_online_bridge)
	_online_bridge.bind_network_manager(_network_manager)

	_online_lobby_view = OnlineLobbyView.new()
	_online_lobby_view.visible = false
	add_child(_online_lobby_view)
	_apply_full_rect(_online_lobby_view)
	_online_lobby_view.bind_network_manager(_network_manager)

	_rules_modal = RulesModal.new()
	add_child(_rules_modal)


func _build_surrender_confirm_overlay() -> void:
	_surrender_confirm_overlay = Control.new()
	_surrender_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_surrender_confirm_overlay.visible = false
	add_child(_surrender_confirm_overlay)
	_apply_full_rect(_surrender_confirm_overlay)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.07, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surrender_confirm_overlay.add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	_surrender_confirm_overlay.add_child(center)
	_apply_full_rect(center)

	_surrender_confirm_panel = PanelContainer.new()
	_surrender_confirm_panel.custom_minimum_size = Vector2(520, 0)
	_surrender_confirm_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_SURFACE, UiStyle.DANGER, UiStyle.RADIUS_MD, 1, 24, 22))
	center.add_child(_surrender_confirm_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	_surrender_confirm_panel.add_child(vbox)

	_surrender_confirm_label = Label.new()
	_surrender_confirm_label.add_theme_font_size_override("font_size", 20)
	_surrender_confirm_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_surrender_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_surrender_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_surrender_confirm_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	_surrender_confirm_yes_btn = Button.new()
	_surrender_confirm_yes_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_surrender_confirm_yes_btn.custom_minimum_size = Vector2(0, 44)
	_surrender_confirm_yes_btn.add_theme_font_size_override("font_size", 16)
	UiStyle.style_danger_button(_surrender_confirm_yes_btn)
	_surrender_confirm_yes_btn.pressed.connect(_on_surrender_confirm_accepted)
	btn_row.add_child(_surrender_confirm_yes_btn)

	_surrender_confirm_no_btn = Button.new()
	_surrender_confirm_no_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_surrender_confirm_no_btn.custom_minimum_size = Vector2(0, 44)
	_surrender_confirm_no_btn.add_theme_font_size_override("font_size", 16)
	UiStyle.style_secondary_button(_surrender_confirm_no_btn)
	_surrender_confirm_no_btn.pressed.connect(_on_surrender_confirm_cancelled)
	btn_row.add_child(_surrender_confirm_no_btn)


func _refresh_surrender_confirm_texts() -> void:
	if _surrender_confirm_label != null:
		_surrender_confirm_label.text = TranslationServer.translate("SURRENDER_CONFIRM_PROMPT")
	if _surrender_confirm_yes_btn != null:
		_surrender_confirm_yes_btn.text = TranslationServer.translate("UI_BTN_CONFIRM")
	if _surrender_confirm_no_btn != null:
		_surrender_confirm_no_btn.text = TranslationServer.translate("UI_BTN_CANCEL")


func is_surrender_confirm_visible() -> bool:
	return _surrender_confirm_overlay != null and _surrender_confirm_overlay.visible


func _build_match_over_overlay() -> void:
	_match_over_overlay = Control.new()
	_match_over_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_match_over_overlay.visible = false
	add_child(_match_over_overlay)
	_apply_full_rect(_match_over_overlay)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.04, 0.035, 0.85)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_match_over_overlay.add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_match_over_overlay.add_child(center)
	_apply_full_rect(center)

	_match_over_card = PanelContainer.new()
	_match_over_card.custom_minimum_size = Vector2(540, 380)
	UiStyle.apply_crafted_panel(_match_over_card, UiStyle.BORDER_GOLD, 8, 12, 10, true)
	center.add_child(_match_over_card)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 4)
	_match_over_card.add_child(vbox)

	_winner_label = Label.new()
	_winner_label.add_theme_font_size_override("font_size", 19)
	_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_winner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.apply_display_font(_winner_label, false)
	vbox.add_child(_winner_label)

	_match_over_reason_label = Label.new()
	_match_over_reason_label.add_theme_font_size_override("font_size", 11)
	_match_over_reason_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_match_over_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_over_reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_over_reason_label.visible = false
	vbox.add_child(_match_over_reason_label)

	_summary_label = Label.new()
	_summary_label.add_theme_font_size_override("font_size", 11)
	_summary_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_summary_label)

	vbox.add_child(UiStyle.make_diamond_divider(UiStyle.ACCENT_GOLD, 8.0))

	_series_score_label = Label.new()
	_series_score_label.add_theme_font_size_override("font_size", 11)
	_series_score_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_series_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_series_score_label.visible = false
	vbox.add_child(_series_score_label)

	_match_over_body_box = VBoxContainer.new()
	_match_over_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_over_body_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_match_over_body_box.add_theme_constant_override("separation", 4)
	vbox.add_child(_match_over_body_box)

	var highlights_row := HBoxContainer.new()
	highlights_row.add_theme_constant_override("separation", 6)
	_match_over_body_box.add_child(highlights_row)

	_mvp_panel = PanelContainer.new()
	_mvp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mvp_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_ELEVATED.lerp(UiStyle.ACCENT_GOLD, 0.14), UiStyle.BORDER_GOLD, UiStyle.RADIUS_SM, 1, 8, 4)
	)
	_mvp_panel.visible = false
	highlights_row.add_child(_mvp_panel)

	_mvp_label = Label.new()
	_mvp_label.add_theme_font_size_override("font_size", 11)
	_mvp_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_mvp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mvp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mvp_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mvp_panel.add_child(_mvp_label)

	_turning_point_panel = PanelContainer.new()
	_turning_point_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_turning_point_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 8, 4)
	)
	_turning_point_panel.visible = false
	highlights_row.add_child(_turning_point_panel)

	var tp_vbox := VBoxContainer.new()
	tp_vbox.add_theme_constant_override("separation", 1)
	_turning_point_panel.add_child(tp_vbox)

	_turning_point_header_label = Label.new()
	_turning_point_header_label.add_theme_font_size_override("font_size", 10)
	_turning_point_header_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_turning_point_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turning_point_header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tp_vbox.add_child(_turning_point_header_label)

	_turning_point_desc_label = Label.new()
	_turning_point_desc_label.add_theme_font_size_override("font_size", 11)
	_turning_point_desc_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_turning_point_desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turning_point_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tp_vbox.add_child(_turning_point_desc_label)

	_mini_analysis_panel = PanelContainer.new()
	_mini_analysis_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mini_analysis_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(Color(0.09, 0.082, 0.068, 0.85), Color(0.82, 0.67, 0.35, 0.32), UiStyle.RADIUS_SM, 1, 8, 3)
	)
	_mini_analysis_panel.visible = false
	_match_over_body_box.add_child(_mini_analysis_panel)

	_mini_analysis_label = Label.new()
	_mini_analysis_label.add_theme_font_size_override("font_size", 10)
	_mini_analysis_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_mini_analysis_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mini_analysis_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mini_analysis_panel.add_child(_mini_analysis_label)

	_match_over_tab_row = HBoxContainer.new()
	_match_over_tab_row.add_theme_constant_override("separation", 8)
	_match_over_tab_row.visible = false
	_match_over_body_box.add_child(_match_over_tab_row)

	_tab_stats_button = Button.new()
	_tab_stats_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_stats_button.custom_minimum_size = Vector2(0, 26)
	_tab_stats_button.clip_text = false
	_tab_stats_button.add_theme_font_size_override("font_size", 12)
	_tab_stats_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tab_stats_button.pressed.connect(func() -> void: _select_match_over_tab(0))
	_match_over_tab_row.add_child(_tab_stats_button)

	_tab_answers_button = Button.new()
	_tab_answers_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_answers_button.custom_minimum_size = Vector2(0, 26)
	_tab_answers_button.clip_text = false
	_tab_answers_button.add_theme_font_size_override("font_size", 12)
	_tab_answers_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tab_answers_button.pressed.connect(func() -> void: _select_match_over_tab(1))
	_match_over_tab_row.add_child(_tab_answers_button)

	_stats_panel = PanelContainer.new()
	var st_style := UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 8, 6)
	_stats_panel.add_theme_stylebox_override("panel", st_style)
	_stats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_panel.visible = false
	_match_over_body_box.add_child(_stats_panel)

	_stats_scroll = ScrollContainer.new()
	_stats_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_scroll.clip_contents = true
	_stats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_stats_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_stats_panel.add_child(_stats_scroll)

	_stats_container = VBoxContainer.new()
	_stats_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_container.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_stats_container.add_theme_constant_override("separation", 2)
	_stats_scroll.add_child(_stats_container)

	_answers_panel = PanelContainer.new()
	_answers_panel.add_theme_stylebox_override("panel", st_style.duplicate())
	_answers_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answers_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_answers_panel.visible = false
	_match_over_body_box.add_child(_answers_panel)

	var answers_vbox := VBoxContainer.new()
	answers_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	answers_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	answers_vbox.add_theme_constant_override("separation", 4)
	_answers_panel.add_child(answers_vbox)

	_wrong_only_toggle = CheckButton.new()
	_wrong_only_toggle.add_theme_font_size_override("font_size", 11)
	_wrong_only_toggle.custom_minimum_size = Vector2(0, 22)
	_wrong_only_toggle.toggled.connect(_on_review_wrong_only_toggled)
	answers_vbox.add_child(_wrong_only_toggle)

	_answers_scroll = ScrollContainer.new()
	_answers_scroll.custom_minimum_size = Vector2(0, 180)
	_answers_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answers_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_answers_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_answers_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	answers_vbox.add_child(_answers_scroll)

	_answers_list = VBoxContainer.new()
	_answers_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answers_list.add_theme_constant_override("separation", 4)
	_answers_scroll.add_child(_answers_list)

	_match_over_waiting_label = Label.new()
	_match_over_waiting_label.add_theme_font_size_override("font_size", 11)
	_match_over_waiting_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_match_over_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_over_waiting_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_over_waiting_label.visible = false
	vbox.add_child(_match_over_waiting_label)

	_match_over_actions_row = HBoxContainer.new()
	_match_over_actions_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_over_actions_row.size_flags_vertical = Control.SIZE_SHRINK_END
	_match_over_actions_row.add_theme_constant_override("separation", 6)
	vbox.add_child(_match_over_actions_row)

	_share_result_button = Button.new()
	_share_result_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_share_result_button.custom_minimum_size = Vector2(0, 30)
	_share_result_button.clip_text = false
	_share_result_button.add_theme_font_size_override("font_size", 11)
	_share_result_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_secondary_button(_share_result_button, UiStyle.RADIUS_SM, 6, 2)
	_share_result_button.pressed.connect(_on_share_result_pressed)
	_match_over_actions_row.add_child(_share_result_button)

	_play_again_button = Button.new()
	_play_again_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_play_again_button.custom_minimum_size = Vector2(0, 30)
	_play_again_button.clip_text = false
	_play_again_button.add_theme_font_size_override("font_size", 11)
	_play_again_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_primary_button(_play_again_button, UiStyle.RADIUS_SM, 8, 2)
	_play_again_button.pressed.connect(_on_play_again_pressed)
	_match_over_actions_row.add_child(_play_again_button)

	_return_lobby_button = Button.new()
	_return_lobby_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_return_lobby_button.custom_minimum_size = Vector2(0, 30)
	_return_lobby_button.clip_text = false
	_return_lobby_button.add_theme_font_size_override("font_size", 11)
	_return_lobby_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_return_lobby_button.visible = false
	UiStyle.style_secondary_button(_return_lobby_button, UiStyle.RADIUS_SM, 6, 2)
	_return_lobby_button.pressed.connect(_on_return_lobby_pressed)
	_match_over_actions_row.add_child(_return_lobby_button)

	_main_menu_button = Button.new()
	_main_menu_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_menu_button.custom_minimum_size = Vector2(0, 30)
	_main_menu_button.clip_text = false
	_main_menu_button.add_theme_font_size_override("font_size", 11)
	_main_menu_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_secondary_button(_main_menu_button, UiStyle.RADIUS_SM, 6, 2)
	_main_menu_button.pressed.connect(_on_menu_requested)
	_match_over_actions_row.add_child(_main_menu_button)

	_update_match_over_card_width()


func is_landscape_layout() -> bool:
	var vp_size: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(1280.0, 720.0)
	return vp_size.x >= vp_size.y


func apply_responsive_layout() -> void:
	var vp_size: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(1280.0, 720.0)
	var is_landscape: bool = vp_size.x >= vp_size.y

	if _match_container != null:
		var m_val: int = 0 if is_landscape else 8
		_match_container.add_theme_constant_override("margin_left", m_val)
		_match_container.add_theme_constant_override("margin_right", m_val)
		_match_container.add_theme_constant_override("margin_top", m_val)
		_match_container.add_theme_constant_override("margin_bottom", m_val)
	if _main_vbox != null:
		_main_vbox.add_theme_constant_override("separation", 0 if is_landscape else 6)
	if _content_hbox != null:
		_content_hbox.add_theme_constant_override("separation", 0 if is_landscape else 6)

	if _hud != null:
		_hud.set_layout_mode(is_landscape)
		if _hud._resolution_banner != null:
			var target_res_parent: Node = _hud._side_resolution_slot if (is_landscape and _hud._side_resolution_slot != null) else _portrait_resolution_slot
			if target_res_parent != null and _hud._resolution_banner.get_parent() != target_res_parent:
				if _hud._resolution_banner.get_parent() != null:
					_hud._resolution_banner.get_parent().remove_child(_hud._resolution_banner)
				target_res_parent.add_child(_hud._resolution_banner)
		if _portrait_resolution_slot != null:
			_portrait_resolution_slot.visible = not is_landscape

	if _side_panel != null:
		_side_panel.visible = is_landscape
		if is_landscape:
			_side_panel.custom_minimum_size = Vector2(clampf(floorf(vp_size.x * 0.26), 310.0, 350.0), 0.0)
		else:
			_side_panel.custom_minimum_size = Vector2.ZERO

	_update_match_over_card_width()


func _update_match_over_card_width() -> void:
	var vp_w: float = size.x if size.x > 0.0 else 1280.0
	var vp_h: float = size.y if size.y > 0.0 else 720.0
	if _match_over_card != null:
		var target_w: float = minf(560.0, maxf(300.0, floorf(vp_w * 0.88)))
		var cap_h: float = minf(430.0, floorf(vp_h * 0.62)) if vp_h <= 768.0 else minf(520.0, floorf(vp_h * 0.62))
		var seat_cnt: int = maxi(1, (_cached_match_over_stats.get("seats", {}) as Dictionary).size())
		var est_h: float = clampf(320.0 + float(seat_cnt) * 16.0, 380.0, maxf(380.0, cap_h))
		_match_over_card.custom_minimum_size = Vector2(target_w, est_h)
		_match_over_card.size = Vector2(target_w, est_h)
	if _surrender_confirm_panel != null:
		var surr_w: float = minf(480.0, maxf(280.0, floorf(vp_w * 0.86))) if size.x > 0.0 else 480.0
		_surrender_confirm_panel.custom_minimum_size = Vector2(surr_w, 0.0)


func _connect_signals() -> void:
	_match_manager.phase_changed.connect(_on_match_phase_changed)
	_match_manager.turn_resolved.connect(_on_turn_resolved)
	_match_manager.match_ended.connect(_on_match_ended)
	_match_manager.team_signal_emitted.connect(_on_local_team_signal_emitted)
	_match_manager.surrender_vote_updated.connect(_on_local_surrender_vote_updated)
	_match_manager.captain_changed.connect(_on_captain_updated)
	_match_manager.captain_transfer_vote_updated.connect(_on_captain_transfer_vote_state_updated)
	_match_manager.auction_resolved.connect(_on_auction_resolved)
	_match_manager.piece_promoted.connect(_on_piece_promoted)
	_match_manager.king_escaped.connect(_on_king_escaped)

	_board_view.move_selected.connect(_on_board_move_selected)
	_board_view.team_vote_selected.connect(_on_board_team_vote_selected)
	_board_view.ally_piece_selected.connect(_on_board_ally_piece_selected)
	_board_view.invalid_piece_tapped.connect(_on_board_invalid_piece_tapped)
	_board_view.king_clicked.connect(_on_board_king_clicked)
	_board_view.king_escape_selected.connect(_on_board_king_escape_selected)
	if _board_view_3d != null:
		_board_view_3d.move_selected.connect(_on_board_move_selected)
		_board_view_3d.team_vote_selected.connect(_on_board_team_vote_selected)
		_board_view_3d.ally_piece_selected.connect(_on_board_ally_piece_selected)
		_board_view_3d.invalid_piece_tapped.connect(_on_board_invalid_piece_tapped)
		_board_view_3d.king_clicked.connect(_on_board_king_clicked)
		_board_view_3d.king_escape_selected.connect(_on_board_king_escape_selected)
	_hud.castle_requested.connect(_on_castle_requested)
	_hud.bishop_support_requested.connect(_on_bishop_support_requested)
	_hud.knight_shield_pierce_requested.connect(_on_knight_shield_pierce_requested)
	_hud.queen_critical_pressure_requested.connect(_on_queen_critical_pressure_requested)
	_hud.pass_requested.connect(_on_pass_requested)
	_hud.team_signal_requested.connect(_on_team_signal_requested)
	_hud.surrender_requested.connect(_on_surrender_requested)
	_hud.surrender_vote_submitted.connect(_on_surrender_vote_submitted)
	_hud.captain_transfer_requested.connect(_on_captain_transfer_requested)
	_hud.captain_transfer_vote_submitted.connect(_on_captain_transfer_vote_submitted)
	_hud.lock_move_requested.connect(_on_lock_move_requested)
	_hud.language_cycle_requested.connect(_on_language_cycle_requested)
	_hud.menu_requested.connect(_on_menu_requested)
	_hud.restart_requested.connect(_on_restart_requested)
	_hud.mute_toggle_requested.connect(_on_mute_toggle_requested)
	_hud.rules_requested.connect(_open_rules_modal)
	_hud.view_mode_toggle_requested.connect(_on_view_mode_toggle_requested)
	_hud.theme_cycle_requested.connect(_on_theme_cycle_requested)
	_hud.tactical_tool_requested.connect(_on_tactical_tool_requested)

	_turn_reveal_card.continue_requested.connect(_on_reveal_continue_requested)
	_golden_final_panel.risk_selected.connect(_on_golden_risk_selected)
	_auction_panel.bid_selected.connect(_on_auction_bid_selected)
	_promotion_panel.promotion_selected.connect(_on_promotion_selected)

	_main_menu_view.local_match_requested.connect(_on_main_menu_local_match)
	_main_menu_view.online_match_requested.connect(_on_main_menu_online_match)
	_main_menu_view.private_room_requested.connect(_on_main_menu_private_room)
	_role_select_view.back_requested.connect(_on_role_select_back)
	_role_select_view.role_confirmed.connect(_on_role_confirmed)
	_online_lobby_view.back_requested.connect(_on_online_lobby_back)
	_online_lobby_view.start_online_match_requested.connect(_on_online_start_requested)
	_online_lobby_view.rules_requested.connect(_open_rules_modal)

	_online_bridge.online_match_started.connect(_on_online_match_started)
	_online_bridge.state_synced.connect(_on_online_state_synced)
	_online_bridge.question_received.connect(_on_online_question_received)
	_online_bridge.bishop_support_applied.connect(_on_online_bishop_support_applied)
	_online_bridge.action_acknowledged.connect(_on_online_action_acknowledged)
	_online_bridge.turn_resolution_received.connect(_on_online_turn_resolution)
	_online_bridge.online_match_ended.connect(_on_online_match_ended)
	_online_bridge.team_votes_updated.connect(_on_online_team_votes_updated)
	_online_bridge.team_signal_received.connect(_on_local_team_signal_emitted)
	_online_bridge.captain_updated.connect(_on_captain_updated)
	_online_bridge.captain_transfer_vote_updated.connect(_on_online_captain_transfer_vote_updated)
	_online_bridge.captain_vote_state_updated.connect(_on_captain_transfer_vote_state_updated)
	_online_bridge.auction_resolved.connect(_on_auction_resolved)
	_online_bridge.piece_promoted.connect(_on_piece_promoted)
	_online_bridge.king_escaped.connect(_on_king_escaped)
	_online_bridge.piece_joker_applied.connect(_on_online_piece_joker_applied)
	_online_bridge.tactical_tool_applied.connect(_on_online_tactical_tool_applied)
	_online_bridge.teammate_mc_hint_received.connect(_on_online_teammate_mc_hint)
	_online_bridge.surrender_vote_updated.connect(_on_local_surrender_vote_updated)
	_online_bridge.returned_to_lobby.connect(_on_online_returned_to_lobby)
	_network_manager.lobby_state_changed.connect(_on_network_lobby_state_changed)
	_network_manager.connection_lost.connect(_on_network_connection_lost)

	_question_modal.answer_submitted.connect(_on_modal_answer_submitted)
	_question_modal.bishop_support_requested.connect(_on_bishop_support_requested)
	_question_modal.joker_requested.connect(_on_piece_joker_requested)

	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))


func _show_screen(target_screen: int) -> void:
	_screen_state = target_screen
	_main_menu_view.visible = (target_screen == ScreenState.MAIN_MENU)
	_role_select_view.visible = (target_screen == ScreenState.ROLE_SELECT)
	_online_lobby_view.visible = (target_screen == ScreenState.ONLINE_LOBBY)
	_match_container.visible = (target_screen == ScreenState.IN_MATCH)
	if _rules_modal != null:
		_rules_modal.close_modal()
	if target_screen != ScreenState.IN_MATCH:
		_question_modal.close_modal()
		if _turn_reveal_card != null:
			_turn_reveal_card.close_reveal()
		if _golden_final_panel != null:
			_golden_final_panel.close_panel()
		if _auction_panel != null:
			_auction_panel.close_panel()
		if _promotion_panel != null:
			_promotion_panel.close_panel()
		if _surrender_confirm_overlay != null:
			_surrender_confirm_overlay.visible = false
		_match_over_overlay.visible = false
		_hud.hide_resolution_summary()
		_hud.hide_team_signal_toast()
		_hud.hide_surrender_vote_bar()
		_hud.hide_leader_vote_bar()
		_hud.hide_onboarding_tip()
		if _board_view != null:
			_board_view.clear_resolution_highlights()
			_board_view.clear_team_vote_pins()


func _on_main_menu_local_match() -> void:
	_local_series_wins = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	_role_select_view.refresh_texts()
	_show_screen(ScreenState.ROLE_SELECT)


func _on_main_menu_online_match() -> void:
	_online_lobby_view.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PUBLIC)
	_show_screen(ScreenState.ONLINE_LOBBY)


func _on_main_menu_private_room() -> void:
	_online_lobby_view.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PRIVATE)
	_show_screen(ScreenState.ONLINE_LOBBY)


func _on_online_lobby_back() -> void:
	_main_menu_view.refresh_texts()
	_show_screen(ScreenState.MAIN_MENU)


func _on_online_start_requested() -> void:
	if _network_manager == null:
		return
	if not bool(_network_manager.can_start_match_with_current_roster().get("ok", false)):
		return
	if _network_manager.is_host() and not _network_manager.is_dedicated_server():
		var roster: Dictionary = _network_manager.build_final_match_roster()
		_online_bridge.host_start_match(roster, _get_active_locale())
	elif _network_manager.can_local_start_match():
		_network_manager.request_start_match()


func _on_role_select_back() -> void:
	_main_menu_view.refresh_texts()
	_show_screen(ScreenState.MAIN_MENU)


func _on_role_confirmed(selected_role: int) -> void:
	_selected_human_role = selected_role
	if _role_select_view != null:
		_selected_match_settings = _role_select_view.get_selected_match_settings()
	_start_new_match(selected_role)


func _on_menu_requested() -> void:
	_visual_resolution_remaining = 0.0
	_post_resolution_phase = TurnResolver.TurnPhase.IDLE
	_local_series_wins = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	if _is_online_match:
		_is_online_match = false
		_online_bridge.stop_match()
		_network_manager.leave_game()
	_hud.set_online_mode(false)
	_match_manager.turn_resolver.start_phase(TurnResolver.TurnPhase.IDLE)
	_main_menu_view.refresh_texts()
	_show_screen(ScreenState.MAIN_MENU)


func _on_restart_requested() -> void:
	_start_new_match(_selected_human_role)


func _build_balanced_teams(human_role: int, team_size: int = GameTypes.TEAM_SIZE) -> Dictionary:
	var clamped_size: int = clampi(team_size, 1, GameTypes.MAX_TEAM_SIZE)
	var alpha_roles: Array[int] = [human_role]
	var candidate_allies: Array[int] = [
		GameTypes.PieceRole.BISHOP,
		GameTypes.PieceRole.ROOK,
		GameTypes.PieceRole.QUEEN,
		GameTypes.PieceRole.KNIGHT,
		GameTypes.PieceRole.PAWN,
	]
	for role_id: int in candidate_allies:
		if alpha_roles.size() >= clamped_size:
			break
		if role_id == human_role:
			continue
		alpha_roles.append(role_id)
	while alpha_roles.size() < clamped_size:
		alpha_roles.append(candidate_allies[alpha_roles.size() % candidate_allies.size()])

	var bravo_candidates: Array[int] = [
		GameTypes.PieceRole.QUEEN,
		GameTypes.PieceRole.BISHOP,
		GameTypes.PieceRole.ROOK,
		GameTypes.PieceRole.KNIGHT,
		GameTypes.PieceRole.PAWN,
	]
	var bravo_roles: Array[int] = []
	for i: int in range(clamped_size):
		bravo_roles.append(bravo_candidates[i % bravo_candidates.size()])
	return {
		"alpha": alpha_roles,
		"bravo": bravo_roles,
	}


func _start_new_match(human_role: int = _selected_human_role) -> void:
	_is_online_match = false
	_local_piece_id = HUMAN_PIECE_ID
	_local_team = GameTypes.Team.ALPHA
	_hud.set_online_mode(false)
	_play_again_button.visible = true
	if _return_lobby_button != null:
		_return_lobby_button.visible = false
	if _match_over_waiting_label != null:
		_match_over_waiting_label.visible = false
	if _surrender_confirm_overlay != null:
		_surrender_confirm_overlay.visible = false
	_selected_human_role = human_role
	_match_over_reason = ""
	_match_over_overlay.visible = false
	_reset_match_over_review_state(true)
	_fair_play_guard.configure_match_mode(false, false)
	_fair_play_guard.reset_match()
	_question_modal.close_modal()
	if _turn_reveal_card != null:
		_turn_reveal_card.close_reveal()
	if _golden_final_panel != null:
		_golden_final_panel.close_panel()
	_hud.hide_resolution_summary()
	_hud.reset_match_feed()
	_hud.hide_team_signal_toast()
	_hud.hide_surrender_vote_bar()
	_hud.hide_leader_vote_bar()
	_hud.hide_onboarding_tip()
	_board_view.clear_resolution_highlights()
	_board_view.clear_team_vote_pins()
	_onboarding.load_state()
	_visual_resolution_remaining = 0.0
	_visual_resolution_turn = -1
	_post_resolution_phase = TurnResolver.TurnPhase.IDLE

	var locale_code: String = _get_active_locale()
	var local_team_size: int = clampi(int(_selected_match_settings.get("team_size", GameTypes.TEAM_SIZE)), 1, GameTypes.MAX_TEAM_SIZE)
	var teams: Dictionary = _build_balanced_teams(human_role, local_team_size)
	var alpha_roles: Array[int] = teams["alpha"]
	var bravo_roles: Array[int] = teams["bravo"]

	var bot_acc: float = GameTypes.get_bot_accuracy_for_difficulty(int(_selected_match_settings.get("bot_difficulty", GameTypes.BotDifficulty.MEDIUM)))
	_bot_ai.configure(HUMAN_PIECE_ID, bot_acc)
	var prev_seen_local: Array[String] = _match_manager.get_question_bank().export_seen_question_ids()
	var prev_recent_local: Array[String] = _match_manager.get_question_bank().export_recent_question_ids()
	var err: Error = _match_manager.start_match(alpha_roles, bravo_roles, locale_code, QuestionBank.DEFAULT_QUESTIONS_PATH, _selected_match_settings)
	if err != OK:
		push_error("MainScene: Failed to start match (error %d)" % err)
		return
	if not prev_seen_local.is_empty():
		_match_manager.get_question_bank().import_seen_question_ids(prev_seen_local)
	if not prev_recent_local.is_empty():
		_match_manager.get_question_bank().import_recent_question_ids(prev_recent_local)
	_match_manager.get_question_bank().reset_decks(true)

	_match_manager.set_roster_metadata({
		HUMAN_PIECE_ID: {
			"role": human_role,
			"name": "",
			"is_bot": false,
		}
	})

	_show_screen(ScreenState.IN_MATCH)
	_question_modal.set_question_bank(_match_manager.get_question_bank())
	_board_view.set_board_state(_match_manager.get_board(), HUMAN_PIECE_ID)
	_board_view.set_perspective_for_team(_local_team)
	_board_view.set_player_streaks(_match_manager.get_player_streaks())
	if _board_view_3d != null:
		_board_view_3d.set_board_state(_match_manager.get_board(), HUMAN_PIECE_ID)
		_board_view_3d.set_perspective_for_team(_local_team)
		_board_view_3d.set_player_streaks(_match_manager.get_player_streaks())
	_enter_visual_phase(TurnResolver.TurnPhase.SELECTION)


func _on_match_phase_changed(new_phase: int, _duration: float) -> void:
	if new_phase in [
		TurnResolver.TurnPhase.RESOLUTION,
		TurnResolver.TurnPhase.AUCTION,
		TurnResolver.TurnPhase.QUESTION,
		TurnResolver.TurnPhase.FINAL_QUESTION,
		TurnResolver.TurnPhase.PROMOTION,
		TurnResolver.TurnPhase.MATCH_OVER,
	]:
		_clear_selection_board_overlays()
	if _visual_resolution_remaining > 0.0:
		_post_resolution_phase = new_phase
		return
	if new_phase == TurnResolver.TurnPhase.RESOLUTION:
		return
	_enter_visual_phase(new_phase)


func _clear_selection_board_overlays(next_status_key: String = "") -> void:
	if _board_view != null:
		_board_view.clear_team_vote_pins()
		_board_view.set_act2_team_selection(GameTypes.Team.NONE)
		_board_view.set_locked_target(Vector2i(-1, -1))
		_board_view.clear_move_highlights()
		_board_view.set_interactive(false)
	if _board_view_3d != null:
		_board_view_3d.cancel_active_drag()
		_board_view_3d.clear_team_vote_pins()
		_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE)
		_board_view_3d.set_locked_target(Vector2i(-1, -1))
		_board_view_3d.clear_move_highlights()
		_board_view_3d.set_interactive(false)
	if not next_status_key.is_empty():
		_status_key = next_status_key
	elif _status_key in [
		"BOARD_ACT2_ALLY_PIN",
		"BOARD_ACT2_TEAM_VOTE",
		"BOARD_ACT2_VOTE_READY",
		"BOARD_HINT_OWN_PIECE_ONLY",
		"BOARD_MOVE_LOCKED",
		"BOARD_CASTLE_LOCKED",
		"BOARD_PASS_LOCKED",
	]:
		_status_key = "BOARD_SELECT_TARGET"


func _on_turn_resolved(summary: Dictionary) -> void:
	_question_modal.close_modal()
	_golden_final_panel.close_panel()
	_clear_selection_board_overlays("PHASE_RESOLUTION")

	var feedback: Dictionary = _build_resolution_feedback(summary)
	_board_view.set_resolution_highlights(feedback["highlights"])
	_board_view.set_player_streaks(_match_manager.get_player_streaks())
	if _board_view_3d != null:
		_board_view_3d.set_resolution_highlights(feedback["highlights"])
		_board_view_3d.set_player_streaks(_match_manager.get_player_streaks())
	var resolved_turn_num: int = int(summary.get("resolved_turn", summary.get("turn", _match_manager.get_board().current_turn)))
	_visual_resolution_turn = resolved_turn_num
	_hud.show_resolution_summary(feedback["summary_items"])
	_hud.append_match_feed_turn(resolved_turn_num, feedback["summary_items"])
	if int(summary.get("bid_seized", 0)) > 0:
		var seize_team: int = int(summary.get("bid_seized_by_team", GameTypes.Team.NONE))
		var s_name: String = TranslationServer.translate("TEAM_ALPHA" if seize_team == GameTypes.Team.ALPHA else "TEAM_BRAVO")
		_hud.show_info_toast(TranslationServer.translate("AUCTION_BID_SEIZED_FMT") % [s_name, int(summary.get("bid_seized", 0))])
	_board_view.refresh_view()
	_play_resolution_sfx(summary)
	_trigger_resolution_juice(summary)

	var reveal_data: Dictionary = summary.get("reveal_data", {})
	var has_reveal_q: bool = not str(reveal_data.get("question_id", "")).is_empty()
	if has_reveal_q and _turn_reveal_card != null:
		var seats_meta: Dictionary = _match_manager.get_match_stats().to_dict().get("seats", {})
		_turn_reveal_card.open_reveal(reveal_data, _match_manager.get_question_bank(), seats_meta, HUMAN_PIECE_ID, true)
		_visual_resolution_remaining = GameTypes.REVEAL_CARD_DURATION_SECONDS
	else:
		_visual_resolution_remaining = float(GameTypes.RESOLUTION_PHASE_SECONDS)
	_post_resolution_phase = _match_manager.get_phase()
	_refresh_hud(TurnResolver.TurnPhase.RESOLUTION, _visual_resolution_remaining, _visual_resolution_remaining)


func _on_match_ended(winner_team: int, reason: String) -> void:
	_visual_resolution_remaining = 0.0
	_visual_resolution_turn = -1
	_match_over_reason = reason
	if winner_team == GameTypes.Team.ALPHA or winner_team == GameTypes.Team.BRAVO:
		_local_series_wins[winner_team] = int(_local_series_wins.get(winner_team, 0)) + 1
	_question_modal.close_modal()
	if _turn_reveal_card != null:
		_turn_reveal_card.close_reveal()
	if _golden_final_panel != null:
		_golden_final_panel.close_panel()
	if _surrender_confirm_overlay != null:
		_surrender_confirm_overlay.visible = false
	_hud.hide_surrender_vote_bar()
	_hud.hide_leader_vote_bar()
	_clear_selection_board_overlays("PHASE_MATCH_OVER")
	_board_view.refresh_view()
	_reset_match_over_review_state(false)
	_fair_play_guard.end_question()
	_update_match_over_texts(winner_team)
	_refresh_match_over_online_controls()
	_update_match_over_card_width()
	_match_over_overlay.visible = true
	UiStyle.animate_modal_open(_match_over_card, 0.18)
	if _stats_scroll != null:
		_stats_scroll.scroll_vertical = 0
		_stats_scroll.call_deferred("set", "scroll_vertical", 0)
	_refresh_hud(TurnResolver.TurnPhase.MATCH_OVER, 0.0, 0.0)
	_play_sfx("play_victory" if winner_team == _local_team else "play_defeat")


func _enter_visual_phase(phase: int) -> void:
	if _hud != null:
		_hud.hide_leader_vote_bar()
	var board: BoardState = _match_manager.get_board()
	_board_view.set_board_state(board, HUMAN_PIECE_ID)
	_board_view.set_player_streaks(_match_manager.get_player_streaks())
	if _board_view_3d != null:
		_board_view_3d.set_board_state(board, HUMAN_PIECE_ID)
		_board_view_3d.set_player_streaks(_match_manager.get_player_streaks())
		_board_view_3d.set_match_act(_match_manager.get_current_act())

	if phase == TurnResolver.TurnPhase.SELECTION:
		_visual_resolution_turn = -1
		_record_turn_start_snapshot(board)
		_question_modal.close_modal()
		if _turn_reveal_card != null:
			_turn_reveal_card.close_reveal()
		_hud.hide_team_signal_toast()
		_human_has_question = false
		_human_acted_this_phase = false
		_human_voted_act2 = false
		_board_view.set_locked_target(Vector2i(-1, -1))
		_board_view.clear_team_vote_pins()
		if _board_view_3d != null:
			_board_view_3d.cancel_active_drag()
			_board_view_3d.set_locked_target(Vector2i(-1, -1))
			_board_view_3d.clear_team_vote_pins()
		var act: int = _match_manager.get_current_act()
		var can_human_select: bool = false
		if act == GameTypes.MatchAct.ACT_1_OPENING:
			var active_pid: String = _match_manager.get_active_piece_id()
			_board_view.set_active_stage_piece(active_pid)
			_board_view.set_act2_team_selection(GameTypes.Team.NONE, HUMAN_PIECE_ID)
			if _board_view_3d != null:
				_board_view_3d.set_active_stage_piece(active_pid)
				_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE, HUMAN_PIECE_ID)
			can_human_select = (active_pid == HUMAN_PIECE_ID)
		elif act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
			var active_pid2: String = _match_manager.get_active_piece_id()
			_board_view.set_active_stage_piece(active_pid2)
			_board_view.set_act2_team_selection(GameTypes.Team.NONE, HUMAN_PIECE_ID)
			if _board_view_3d != null:
				_board_view_3d.set_active_stage_piece(active_pid2)
				_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE, HUMAN_PIECE_ID)
			can_human_select = (active_pid2 == HUMAN_PIECE_ID)
		elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
			_board_view.set_active_stage_piece("")
			_board_view.set_act2_team_selection(GameTypes.Team.NONE, HUMAN_PIECE_ID)
			if _board_view_3d != null:
				_board_view_3d.set_active_stage_piece("")
				_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE, HUMAN_PIECE_ID)
			if _golden_final_panel != null:
				_golden_final_panel.open_panel(
					_match_manager.get_golden_final_category(),
					_match_manager.get_team_score(GameTypes.Team.ALPHA),
					_match_manager.get_team_score(GameTypes.Team.BRAVO),
					_local_team
				)
		else:
			_board_view.set_active_stage_piece("")
			_board_view.set_act2_team_selection(GameTypes.Team.NONE, HUMAN_PIECE_ID)
			if _board_view_3d != null:
				_board_view_3d.set_active_stage_piece("")
				_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE, HUMAN_PIECE_ID)

		var tip_key: String = _onboarding.should_show_tip_for_turn(board.current_turn)
		if not tip_key.is_empty():
			_hud.show_onboarding_tip(tip_key)
			_onboarding.mark_turn_tip_seen(board.current_turn)

		if can_human_select:
			_visual_resolution_turn = -1
			_human_acted_this_phase = false
			_human_voted_act2 = false
			_status_key = "BOARD_SELECT_TARGET"
			_board_view.set_locked_target(Vector2i(-1, -1))
			var vm: Array[Vector2i] = MoveRules.get_valid_moves(board, HUMAN_PIECE_ID)
			_board_view.set_valid_moves(vm)
			_board_view.set_interactive(true)
			if _board_view_3d != null:
				_board_view_3d.cancel_active_drag()
				_board_view_3d.set_locked_target(Vector2i(-1, -1))
				_board_view_3d.set_interactive(true)
				_board_view_3d.set_valid_moves(vm)
		elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
			_human_acted_this_phase = false
			_status_key = "ACT_3_GOLDEN_FINAL"
			_board_view.clear_valid_moves()
			_board_view.set_interactive(false)
			if _board_view_3d != null:
				_board_view_3d.clear_valid_moves()
				_board_view_3d.set_interactive(false)
		else:
			_human_acted_this_phase = true
			_status_key = "STAGE_WAIT_OPPONENT_TEAM" if (act == GameTypes.MatchAct.ACT_2_TEAM_WAR and _match_manager.get_active_attacking_team() != _local_team) else "STAGE_WAIT_TURN"
			_board_view.clear_valid_moves()
			_board_view.set_interactive(false)
			if _board_view_3d != null:
				_board_view_3d.clear_valid_moves()
				_board_view_3d.set_interactive(false)
		_bot_ai.on_phase_started(phase, _match_manager)

	elif phase == TurnResolver.TurnPhase.AUCTION:
		if _golden_final_panel != null:
			_golden_final_panel.close_panel()
		if _promotion_panel != null:
			_promotion_panel.close_panel()
		_clear_selection_board_overlays("PHASE_AUCTION")
		_human_acted_this_phase = false
		var auc_snap: Dictionary = _match_manager.get_public_auction_snapshot()
		var raw_c: Array = auc_snap.get("target_coord", [-1, -1])
		var coord_txt: String = _coord_to_algebraic(Vector2i(int(raw_c[0]), int(raw_c[1]))) if raw_c.size() >= 2 else "?"
		if _auction_panel != null:
			_auction_panel.open_panel(coord_txt, _match_manager.get_team_score(_local_team), false)
		_play_sfx("play_auction_start")
		_bot_ai.on_phase_started(phase, _match_manager)

	elif phase == TurnResolver.TurnPhase.PROMOTION:
		if _auction_panel != null:
			_auction_panel.close_panel()
		_clear_selection_board_overlays("PHASE_PROMOTION")
		_human_acted_this_phase = false
		var prom_info: Dictionary = _match_manager.get_stage_snapshot().get("pending_promotion", {})
		var is_my_promo: bool = str(prom_info.get("piece_id", "")) == HUMAN_PIECE_ID
		if _promotion_panel != null:
			_promotion_panel.open_panel(is_my_promo)

	elif phase == TurnResolver.TurnPhase.QUESTION:
		if _golden_final_panel != null:
			_golden_final_panel.close_panel()
		if _auction_panel != null:
			_auction_panel.close_panel()
		if _promotion_panel != null:
			_promotion_panel.close_panel()
		_clear_selection_board_overlays("PHASE_QUESTION")
		var q_payload: Dictionary = _match_manager.get_assigned_question(HUMAN_PIECE_ID)
		_human_has_question = not q_payload.is_empty()
		_human_acted_this_phase = not _human_has_question
		if _human_has_question:
			_sync_question_modal_joker_state(false)
			_fair_play_guard.configure_match_mode(false, false)
			_fair_play_guard.begin_question()
			_question_modal.open_question(q_payload, false, _can_alpha_bishop_support(), _match_manager.get_last_auction_summary())
			_question_modal.update_timer(_match_manager.turn_resolver.phase_time_remaining, _match_manager.get_phase_duration(TurnResolver.TurnPhase.QUESTION))
			_play_sfx("play_question_open")
		else:
			_status_key = "BOARD_NO_QUESTION"
		_bot_ai.on_phase_started(phase, _match_manager)

	elif phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		_clear_selection_board_overlays("PHASE_FINAL_QUESTION")
		_human_has_question = true
		_human_acted_this_phase = false
		var final_payload: Dictionary = _match_manager.get_final_question_payload()
		_sync_question_modal_joker_state(true)
		_fair_play_guard.configure_match_mode(false, false)
		_fair_play_guard.begin_question()
		_question_modal.open_question(final_payload, true, false, {})
		_play_sfx("play_question_open")
		_bot_ai.on_phase_started(phase, _match_manager)

	var remaining: float = _match_manager.turn_resolver.phase_time_remaining
	var total_dur: float = _match_manager.get_phase_duration(phase)
	_refresh_hud(phase, remaining, total_dur)


func _on_board_invalid_piece_tapped(_clicked_piece_id: String, _coord: Vector2i) -> void:
	if _human_acted_this_phase:
		return
	if _is_online_match:
		if _online_bridge.get_current_phase() != TurnResolver.TurnPhase.SELECTION:
			return
		_status_key = "BOARD_HINT_OWN_PIECE_ONLY"
		_refresh_online_hud(
			_online_bridge.get_current_phase(),
			_online_bridge.get_phase_time_remaining(),
			_online_bridge.get_phase_duration()
		)
		return
	if _match_manager.get_phase() != TurnResolver.TurnPhase.SELECTION:
		return
	_status_key = "BOARD_HINT_OWN_PIECE_ONLY"
	_refresh_hud(
		_match_manager.get_phase(),
		_match_manager.turn_resolver.phase_time_remaining,
		_match_manager.get_phase_duration(_match_manager.get_phase())
	)


func _on_board_move_selected(piece_id: String, target_coord: Vector2i) -> void:
	if _is_online_match:
		_online_bridge.request_move(target_coord)
		return
	var res: Dictionary = _match_manager.submit_move(piece_id, target_coord)
	if bool(res.get("accepted", false)):
		_play_sfx("play_tile_select")
		# Only mark move locked if MatchManager stayed in SELECTION (did not synchronously advance to QUESTION/AUCTION).
		if _match_manager.get_phase() == TurnResolver.TurnPhase.SELECTION:
			_human_acted_this_phase = true
			_status_key = "BOARD_MOVE_LOCKED"
			_board_view.set_locked_target(target_coord)
			_board_view.set_valid_moves([])
			if _board_view_3d != null:
				_board_view_3d.set_locked_target(target_coord)
				_board_view_3d.set_valid_moves([])
			_refresh_hud(
				_match_manager.get_phase(),
				_match_manager.turn_resolver.phase_time_remaining,
				_match_manager.turn_resolver.get_phase_duration(_match_manager.get_phase())
			)


func _on_board_king_clicked(team: int) -> void:
	if team != _local_team or _human_acted_this_phase:
		return
	var cur_phase: int = _online_bridge.get_current_phase() if _is_online_match else _match_manager.get_phase()
	if cur_phase != TurnResolver.TurnPhase.SELECTION:
		return
	var board: BoardState = _online_bridge.get_display_board() if _is_online_match else _match_manager.get_board()
	if board == null:
		return
	if not board.can_use_king_escape(team):
		var cd_left: int = board.get_king_escape_cooldown(team)
		var cd_fmt: String = TranslationServer.translate("KING_ESCAPE_COOLDOWN_FMT")
		if cd_fmt == "KING_ESCAPE_COOLDOWN_FMT":
			cd_fmt = "Şah Kaçışı beklemede: %d tur"
		if _hud != null:
			_hud.show_info_toast(cd_fmt % cd_left)
		return
	var esc_moves: Array[Vector2i] = MoveRules.get_king_escape_moves(board, team)
	if esc_moves.is_empty():
		var no_sq: String = TranslationServer.translate("KING_ESCAPE_NO_SAFE_SQ")
		if _hud != null:
			_hud.show_info_toast(no_sq if no_sq != "KING_ESCAPE_NO_SAFE_SQ" else "Şah için güvenli kaçış karesi yok.")
		return
	if _board_view != null:
		_board_view.set_king_escape_moves(esc_moves)
	if _board_view_3d != null:
		_board_view_3d.set_king_escape_moves(esc_moves)
	var hint_msg: String = TranslationServer.translate("KING_ESCAPE_HINT")
	if _hud != null:
		_hud.show_info_toast(hint_msg if hint_msg != "KING_ESCAPE_HINT" else "Şah Kaçışı: Parlayan güvenli kareye tıklayın.")


func _on_board_king_escape_selected(target_coord: Vector2i) -> void:
	if _is_online_match:
		_online_bridge.request_king_escape(target_coord)
		if _board_view != null:
			_board_view.clear_king_escape_moves()
		if _board_view_3d != null:
			_board_view_3d.clear_king_escape_moves()
		return
	var res: Dictionary = _match_manager.execute_king_escape(HUMAN_PIECE_ID, target_coord)
	if bool(res.get("accepted", false)):
		_play_sfx("play_tile_select")
		if _board_view != null:
			_board_view.clear_king_escape_moves()
			_board_view.set_valid_moves(MoveRules.get_valid_moves(_match_manager.get_board(), HUMAN_PIECE_ID))
			_board_view.refresh_view()
		if _board_view_3d != null:
			_board_view_3d.clear_king_escape_moves()
			_board_view_3d.set_board_state(_match_manager.get_board(), HUMAN_PIECE_ID)
			_board_view_3d.set_valid_moves(MoveRules.get_valid_moves(_match_manager.get_board(), HUMAN_PIECE_ID))


func _on_king_escaped(team: int, _old_coord: Vector2i, new_coord: Vector2i) -> void:
	var t_name: String = TranslationServer.translate("TEAM_ALPHA" if team == GameTypes.Team.ALPHA else "TEAM_BRAVO")
	var msg_fmt: String = TranslationServer.translate("KING_ESCAPE_DONE_FMT")
	if msg_fmt == "KING_ESCAPE_DONE_FMT":
		msg_fmt = "%s Şah %s karesine kaçtı!"
	if _hud != null:
		_hud.show_info_toast(msg_fmt % [t_name, _coord_to_algebraic(new_coord)])
	_play_sfx("play_tile_select")


func _on_castle_requested() -> void:
	if _is_online_match:
		_online_bridge.request_castle()
		return
	var board: BoardState = _match_manager.get_board()
	var human_piece: BoardState.PieceState = board.get_piece(HUMAN_PIECE_ID)
	if human_piece == null or human_piece.role != GameTypes.PieceRole.ROOK:
		return
	if not MoveRules.can_castle(board, GameTypes.Team.ALPHA, HUMAN_PIECE_ID):
		return
	var rook_id: String = HUMAN_PIECE_ID
	var res: Dictionary = _match_manager.submit_castle(rook_id)
	if bool(res.get("accepted", false)):
		_play_sfx("play_tile_select")
		if _match_manager.get_phase() == TurnResolver.TurnPhase.SELECTION:
			_human_acted_this_phase = true
			_status_key = "BOARD_CASTLE_LOCKED"
			_board_view.set_locked_target(Vector2i(-1, -1))
			_board_view.set_valid_moves([])
			if _board_view_3d != null:
				_board_view_3d.set_locked_target(Vector2i(-1, -1))
				_board_view_3d.clear_valid_moves()
				_board_view_3d.set_interactive(false)
			_refresh_hud(
				_match_manager.get_phase(),
				_match_manager.turn_resolver.phase_time_remaining,
				_match_manager.turn_resolver.get_phase_duration(_match_manager.get_phase())
			)


func _on_pass_requested() -> void:
	if _is_online_match:
		_online_bridge.request_pass()
		return
	var res: Dictionary = _match_manager.submit_pass(HUMAN_PIECE_ID)
	if bool(res.get("accepted", false)):
		_play_sfx("play_tile_select")
		if _match_manager.get_phase() == TurnResolver.TurnPhase.SELECTION:
			_human_acted_this_phase = true
			_status_key = "BOARD_PASS_LOCKED"
			_board_view.set_locked_target(Vector2i(-1, -1))
			_board_view.set_valid_moves([])
			if _board_view_3d != null:
				_board_view_3d.set_locked_target(Vector2i(-1, -1))
				_board_view_3d.clear_valid_moves()
				_board_view_3d.set_interactive(false)
		_refresh_hud(
			_match_manager.get_phase(),
			_match_manager.turn_resolver.phase_time_remaining,
			_match_manager.turn_resolver.get_phase_duration(_match_manager.get_phase())
		)


func _on_bishop_support_requested() -> void:
	if _is_online_match:
		_online_bridge.request_bishop_support(_local_piece_id)
		return
	var bishop: BoardState.PieceState = _find_alpha_bishop()
	if bishop == null:
		return
	var res: Dictionary = _match_manager.use_bishop_support(bishop.piece_id, HUMAN_PIECE_ID)
	if bool(res.get("ok", false)):
		_status_key = "BOARD_BISHOP_APPLIED"
		_question_modal.apply_bishop_elimination(res.get("eliminated_indices", []))


func _on_knight_shield_pierce_requested() -> void:
	if _is_online_match:
		_online_bridge.request_knight_shield_pierce()
		return
	var res: Dictionary = _match_manager.activate_knight_shield_pierce(HUMAN_PIECE_ID)
	if bool(res.get("ok", false)):
		_play_sfx("play_tile_select")
		_hud.show_info_toast(TranslationServer.translate("ABILITY_SHIELD_PIERCE_TOAST"))
		var board: BoardState = _match_manager.get_board()
		if not _human_acted_this_phase:
			var vm_sp: Array[Vector2i] = MoveRules.get_valid_moves(board, HUMAN_PIECE_ID)
			if _board_view != null:
				_board_view.set_valid_moves(vm_sp)
			if _board_view_3d != null:
				_board_view_3d.set_valid_moves(vm_sp)
		_refresh_hud(
			_match_manager.get_phase(),
			_match_manager.turn_resolver.phase_time_remaining,
			_match_manager.get_phase_duration(_match_manager.get_phase())
		)


func _on_queen_critical_pressure_requested() -> void:
	if _is_online_match:
		_online_bridge.request_queen_critical_pressure()
		return
	var res: Dictionary = _match_manager.activate_queen_critical_pressure(HUMAN_PIECE_ID)
	if bool(res.get("ok", false)):
		_play_sfx("play_tile_select")
		_hud.show_info_toast(TranslationServer.translate("ABILITY_CRITICAL_PRESSURE_TOAST"))
		_refresh_hud(
			_match_manager.get_phase(),
			_match_manager.turn_resolver.phase_time_remaining,
			_match_manager.get_phase_duration(_match_manager.get_phase())
		)


func _on_piece_joker_requested() -> void:
	if _is_online_match:
		_online_bridge.request_piece_joker()
		return
	var res: Dictionary = _match_manager.use_piece_joker(HUMAN_PIECE_ID)
	if bool(res.get("ok", false)):
		_play_sfx("play_tile_select")
		_apply_local_joker_ui_result(res)
		_refresh_hud(
			_match_manager.get_phase(),
			_match_manager.turn_resolver.phase_time_remaining,
			_match_manager.get_phase_duration(_match_manager.get_phase())
		)


func _on_online_piece_joker_applied(piece_id: String, result: Dictionary) -> void:
	if not _is_online_match:
		return
	if piece_id == _local_piece_id:
		_play_sfx("play_tile_select")
		_apply_local_joker_ui_result(result)
	elif str(result.get("joker", "")) == "queen_gambit" and int(result.get("enemy_team", GameTypes.Team.NONE)) == _local_team:
		if _question_modal != null and _question_modal.visible:
			_question_modal.apply_opponent_blitz_penalty()
	_refresh_online_hud(_online_bridge.get_current_phase(), _online_bridge.get_phase_time_remaining(), _online_bridge.get_phase_duration())


func _on_online_teammate_mc_hint(piece_id: String, option_index: int) -> void:
	if not _is_online_match or _question_modal == null or not _question_modal.visible:
		return
	var seats: Dictionary = _online_bridge.get_seats_metadata()
	var entry: Dictionary = seats.get(piece_id, {})
	var role_id: int = int(entry.get("role", GameTypes.PieceRole.KNIGHT))
	_question_modal.set_teammate_mc_hint(piece_id, _get_role_localized_name(role_id), option_index)


func _apply_local_joker_ui_result(res: Dictionary) -> void:
	if _question_modal == null:
		return
	var j_kind: String = str(res.get("joker", ""))
	if j_kind == "bishop_insight":
		var b_kind: String = str(res.get("kind", ""))
		if b_kind == "mc_eliminate":
			_question_modal.apply_bishop_elimination(res.get("eliminated_indices", []))
		elif b_kind == "chess_hint":
			_question_modal.apply_bishop_chess_hint(str(res.get("hint_from_square", "")))
		elif b_kind == "numeric_range":
			_question_modal.apply_bishop_numeric_range(res.get("hint_range", []))
	elif j_kind == "knight_swap":
		var swapped_q: Dictionary = res.get("question_payload", {}) as Dictionary
		if not swapped_q.is_empty():
			_question_modal.replace_question_payload(swapped_q)
	elif j_kind == "pawn_double_answer":
		_question_modal.set_double_answer_active(true)
	elif j_kind == "rook_time_shield":
		_question_modal.set_rook_time_shield_active(true)
	elif j_kind == "queen_gambit":
		_question_modal.set_queen_gambit_active(true)
	_sync_question_modal_joker_state(_question_modal._is_final)


func _sync_question_modal_joker_state(_is_final_q: bool = false) -> void:
	if _question_modal == null:
		return
	var board: BoardState = _online_bridge.get_display_board() if _is_online_match else _match_manager.get_board()
	var my_pid: String = _local_piece_id if _is_online_match else HUMAN_PIECE_ID
	var my_piece: BoardState.PieceState = board.get_piece(my_pid) if board != null else null
	var role_id: int = my_piece.role if my_piece != null else GameTypes.PieceRole.KNIGHT
	var cd: int = my_piece.joker_cooldown if my_piece != null else 0
	var can_use: bool = _online_bridge.can_local_piece_joker() if _is_online_match else _match_manager.can_use_piece_joker(my_pid)
	var active_now: bool = false if _is_online_match else _match_manager.has_used_joker_this_turn(my_pid)
	_question_modal.set_joker_state(role_id, cd, can_use, active_now)


func _on_modal_answer_submitted(answer: Variant, response_time_ms: int) -> void:
	var fp_flags: Dictionary = _fair_play_guard.get_fair_play_flags()
	_fair_play_guard.mark_answer_submitted()
	if _is_online_match:
		_online_bridge.request_answer(answer, response_time_ms, fp_flags)
		_human_acted_this_phase = true
		return
	var res: Dictionary = _match_manager.submit_answer(HUMAN_PIECE_ID, answer, response_time_ms, fp_flags)
	if bool(res.get("accepted", false)):
		_human_acted_this_phase = true


func _on_language_cycle_requested() -> void:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("cycle_locale"):
		locale_mgr.call("cycle_locale")


func _on_mute_toggle_requested() -> void:
	var sfx: Node = get_node_or_null("/root/SfxManager")
	if sfx != null and sfx.has_method("toggle_mute"):
		sfx.call("toggle_mute")
		if sfx.has_method("play_tile_select"):
			sfx.call("play_tile_select")


func _play_sfx(method_name: String) -> void:
	var sfx: Node = get_node_or_null("/root/SfxManager")
	if sfx != null and sfx.has_method(method_name):
		sfx.call(method_name)


func _play_resolution_sfx(summary: Dictionary) -> void:
	var board: BoardState = _online_bridge.get_display_board() if _is_online_match else _match_manager.get_board()
	var events: Array = summary.get("events", [])
	var has_king_damage: bool = false
	var has_shield_break: bool = false
	var has_heavy_damage: bool = false
	var has_shield_gain: bool = false
	var has_defense_block: bool = false
	var has_tile_capture: bool = false
	var local_succeeded: bool = false
	var local_failed: bool = false

	for ev: Dictionary in events:
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "move_succeeded":
			var pid: String = str(ev.get("piece_id", ""))
			var target: Vector2i = ev.get("target_coord", Vector2i(-1, -1))
			var move_res: Dictionary = ev.get("move_result", {})
			var dmg: int = int(move_res.get("damage_dealt", 0))
			var captured: bool = bool(move_res.get("captured_tile", false))
			var tile: BoardTile = board.get_tile(target) if board != null else null
			var is_king_hit: bool = (tile != null and tile.is_king_base() and dmg > 0) or (bool(ev.get("was_enemy_king", false)) and dmg > 0)
			if bool(ev.get("was_enemy_king", false)) and _board_view_3d != null:
				_board_view_3d.trigger_hit_and_retreat_animation(pid, target)
			if is_king_hit:
				has_king_damage = true
				if _board_view != null:
					_board_view.trigger_king_hit_effect(target)
				if _board_view_3d != null:
					_board_view_3d.trigger_king_hit_effect(target)
				var check_fmt: String = TranslationServer.translate("HUD_CHECK_TOAST_FMT")
				if check_fmt == "HUD_CHECK_TOAST_FMT":
					check_fmt = "ŞAH! Rakip Şah -%d HP aldı."
				if _hud != null:
					_hud.show_info_toast(check_fmt % dmg)
			elif dmg >= 2:
				has_heavy_damage = true
			if captured:
				has_tile_capture = true
			if pid == _local_piece_id:
				local_succeeded = true
		elif ev_type == "power_star_shielded":
			has_shield_gain = true
			var sc: Vector2i = ev.get("coord", Vector2i(-1, -1))
			if _board_view != null:
				_board_view.trigger_shield_pulse(sc)
			if _board_view_3d != null:
				_board_view_3d.trigger_shield_pulse(sc)
		elif ev_type == "knight_shield_pierced":
			has_shield_break = true
			var pc: Vector2i = ev.get("coord", Vector2i(-1, -1))
			if _board_view_3d != null:
				_board_view_3d.trigger_shield_break_effect(pc)
		elif ev_type == "duel_resolved":
			has_tile_capture = true
			if str(ev.get("winner_piece_id", "")) == _local_piece_id:
				local_succeeded = true
			elif str(ev.get("loser_piece_id", "")) == _local_piece_id:
				local_failed = true
		elif ev_type == "move_blocked_by_defense" or ev_type == "team_attack_blocked":
			has_defense_block = true
			if bool(ev.get("was_enemy_king", false)) and _board_view_3d != null:
				_board_view_3d.trigger_hit_and_retreat_animation(str(ev.get("piece_id", "")), ev.get("target_coord", Vector2i(-1, -1)))
			if str(ev.get("piece_id", "")) == _local_piece_id:
				local_failed = true
		elif ev_type == "move_failed_wrong_answer" or ev_type == "move_failed_no_answer":
			if bool(ev.get("was_enemy_king", false)) and _board_view_3d != null:
				_board_view_3d.trigger_hit_and_retreat_animation(str(ev.get("piece_id", "")), ev.get("target_coord", Vector2i(-1, -1)))
			if str(ev.get("piece_id", "")) == _local_piece_id:
				local_failed = true

	if has_king_damage:
		_play_sfx("play_king_damage")
	elif has_shield_break:
		_play_sfx("play_shield_break")
	elif has_shield_gain:
		_play_sfx("play_shield_gain")
	elif has_heavy_damage:
		_play_sfx("play_damage")
	elif has_defense_block:
		_play_sfx("play_defense_block")
	elif local_succeeded and has_tile_capture:
		_play_sfx("play_tile_capture")
	elif local_succeeded:
		_play_sfx("play_answer_correct")
	elif local_failed:
		_play_sfx("play_answer_wrong")
	elif has_tile_capture:
		_play_sfx("play_tile_capture")


func _on_locale_changed(new_locale: String) -> void:
	_match_manager.active_locale = _match_manager.get_question_bank().resolve_locale(new_locale)
	if _board_view != null:
		_board_view.refresh_view()
	if _board_view_3d != null and _board_view_3d._overlay_2d != null:
		_board_view_3d._overlay_2d.queue_redraw()
	if _match_over_overlay.visible:
		_update_match_over_texts(_match_over_winner_team)
		_refresh_match_over_online_controls()
	if _surrender_confirm_overlay != null and _surrender_confirm_overlay.visible:
		_refresh_surrender_confirm_texts()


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

	var display_turn: int = _visual_resolution_turn if (phase == TurnResolver.TurnPhase.RESOLUTION and _visual_resolution_turn > 0) else board.current_turn
	_hud.update_hud(
		display_turn,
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
	var act: int = _match_manager.get_current_act()
	var can_knight_turn: bool = (
		phase == TurnResolver.TurnPhase.SELECTION
		and human_piece != null
		and human_piece.role == GameTypes.PieceRole.KNIGHT
		and human_piece.ability_cooldown == 0
		and not human_piece.shield_pierce_active
		and (
			(act == GameTypes.MatchAct.ACT_1_OPENING and _match_manager.get_active_piece_id() == HUMAN_PIECE_ID)
			or (act == GameTypes.MatchAct.ACT_2_TEAM_WAR and _match_manager.get_active_piece_id() == HUMAN_PIECE_ID)
		)
	)
	var knight_active: bool = (human_piece != null and human_piece.role == GameTypes.PieceRole.KNIGHT and human_piece.shield_pierce_active)
	var knight_cd: int = human_piece.ability_cooldown if (human_piece != null and human_piece.role == GameTypes.PieceRole.KNIGHT) else 0
	var can_queen_turn: bool = (
		(phase == TurnResolver.TurnPhase.SELECTION or phase == TurnResolver.TurnPhase.QUESTION)
		and human_piece != null
		and human_piece.role == GameTypes.PieceRole.QUEEN
		and human_piece.ability_cooldown == 0
		and not human_piece.critical_pressure_active
		and (
			(act == GameTypes.MatchAct.ACT_1_OPENING and _match_manager.get_active_piece_id() == HUMAN_PIECE_ID)
			or (act == GameTypes.MatchAct.ACT_2_TEAM_WAR and _match_manager.get_active_piece_id() == HUMAN_PIECE_ID)
			or act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL
		)
	)
	var queen_active: bool = (human_piece != null and human_piece.role == GameTypes.PieceRole.QUEEN and human_piece.critical_pressure_active)
	var queen_cd: int = human_piece.ability_cooldown if (human_piece != null and human_piece.role == GameTypes.PieceRole.QUEEN) else 0
	_hud.update_ability_buttons(can_knight_turn, knight_active, knight_cd, can_queen_turn, queen_active, queen_cd)
	var joker_cd_l: int = human_piece.joker_cooldown if human_piece != null else 0
	var streak_l: int = _match_manager.get_player_streak(HUMAN_PIECE_ID)
	_hud.update_joker_and_streak_hud(human_role, joker_cd_l, _match_manager.has_used_joker_this_turn(HUMAN_PIECE_ID), streak_l)
	var stage_snap: Dictionary = _match_manager.get_stage_snapshot()
	if phase == TurnResolver.TurnPhase.RESOLUTION and _visual_resolution_turn > 0:
		stage_snap["turn"] = _visual_resolution_turn
		stage_snap["act"] = GameTypes.get_match_act(_visual_resolution_turn, _match_manager.get_match_length())
	stage_snap["local_piece_id"] = HUMAN_PIECE_ID
	stage_snap["local_team"] = _local_team
	stage_snap["human_has_voted"] = _human_voted_act2
	stage_snap["human_lock_confirmed"] = _human_acted_this_phase
	stage_snap["series_wins"] = _local_series_wins.duplicate(true)
	_hud.update_stage_hud(stage_snap)
	_hud.update_tactical_tools(_match_manager.get_piece_tactical_tools_state(HUMAN_PIECE_ID))
	_update_momentum_bar(board, _match_manager.team_scores, _match_manager.get_player_streaks())


func _on_board_team_vote_selected(target_piece_id: String, target_coord: Vector2i) -> void:
	if _is_online_match:
		_online_bridge.request_team_move_vote(target_piece_id, target_coord)
		return
	var res: Dictionary = _match_manager.submit_team_move_vote(HUMAN_PIECE_ID, target_piece_id, target_coord)
	if bool(res.get("accepted", false)):
		_human_voted_act2 = true
		var solo_locked: bool = bool(res.get("locked", false)) and _match_manager.get_board().get_team_pieces(_local_team).size() <= 1
		if solo_locked:
			_human_acted_this_phase = true
			_status_key = "BOARD_MOVE_LOCKED"
			_board_view.set_valid_moves([])
			if _board_view_3d != null:
				_board_view_3d.set_valid_moves([])
		else:
			_status_key = "BOARD_ACT2_VOTE_READY"
		_board_view.set_locked_target(target_coord)
		_board_view.set_team_vote_pins(_match_manager.get_team_move_votes(), _match_manager.get_locked_stage_action())
		if _board_view_3d != null:
			_board_view_3d.set_locked_target(target_coord)
			_board_view_3d.set_team_vote_pins(_match_manager.get_team_move_votes(), _match_manager.get_locked_stage_action())
		_play_sfx("play_tile_select")
		_refresh_hud(_match_manager.get_phase(), _match_manager.turn_resolver.phase_time_remaining, _match_manager.get_phase_duration(_match_manager.get_phase()))


func _on_board_ally_piece_selected(piece_id: String) -> void:
	if piece_id != _local_piece_id:
		return
	var cur_phase: int = _online_bridge.get_current_phase() if _is_online_match else _match_manager.get_phase()
	if cur_phase != TurnResolver.TurnPhase.SELECTION:
		return
	var board: BoardState = _online_bridge.get_display_board() if _is_online_match else _match_manager.get_board()
	if board != null:
		var vm_ally: Array[Vector2i] = MoveRules.get_valid_moves(board, piece_id)
		_board_view.set_valid_moves(vm_ally)
		if _board_view_3d != null:
			_board_view_3d.set_valid_moves(vm_ally)
		if not _human_acted_this_phase:
			_status_key = "BOARD_ACT2_ALLY_PIN" if piece_id != _local_piece_id else "BOARD_ACT2_TEAM_VOTE"
			if _is_online_match:
				_refresh_online_hud(_online_bridge.get_current_phase(), _online_bridge.get_phase_time_remaining(), _online_bridge.get_phase_duration())
			else:
				_refresh_hud(_match_manager.get_phase(), _match_manager.turn_resolver.phase_time_remaining, _match_manager.get_phase_duration(_match_manager.get_phase()))


func _on_lock_move_requested() -> void:
	if _is_online_match:
		_human_acted_this_phase = true
		_status_key = "BOARD_MOVE_LOCKED"
		_refresh_online_hud(_online_bridge.get_current_phase(), _online_bridge.get_phase_time_remaining(), _online_bridge.get_phase_duration())
		return
	if not _human_voted_act2 or _match_manager.get_phase() != TurnResolver.TurnPhase.SELECTION:
		return
	_human_acted_this_phase = true
	_status_key = "BOARD_MOVE_LOCKED"
	_board_view.set_valid_moves([])
	if _board_view_3d != null:
		_board_view_3d.clear_valid_moves()
		_board_view_3d.set_interactive(false)
	_play_sfx("play_tile_select")
	_refresh_hud(_match_manager.get_phase(), _match_manager.turn_resolver.phase_time_remaining, _match_manager.get_phase_duration(_match_manager.get_phase()))


func _on_team_signal_requested(signal_id: int) -> void:
	if _is_online_match:
		_online_bridge.request_team_signal(signal_id)
		return
	_match_manager.send_team_signal(HUMAN_PIECE_ID, signal_id)


func _format_display_name_for_seat(piece_id: String) -> String:
	var seats: Dictionary = (
		_online_bridge.get_seats_metadata()
		if _is_online_match
		else _match_manager.get_match_stats().to_dict().get("seats", {})
	)
	if _is_online_match and seats.is_empty():
		seats = _online_bridge.get_stage_snapshot().get("seats", {})
	var entry: Dictionary = seats.get(piece_id, {})
	var role_id: int = int(entry.get("role", GameTypes.PieceRole.KNIGHT))
	var role_name: String = _hud._get_piece_name(role_id)
	return MatchStats.format_seat_display_name(
		piece_id,
		entry,
		role_name,
		_local_piece_id,
		not _is_online_match
	)


func _on_local_team_signal_emitted(team: int, piece_id: String, signal_id: int) -> void:
	if team == _local_team:
		_hud.show_team_signal_toast(_format_display_name_for_seat(piece_id), signal_id)
		_play_sfx("play_team_signal")


func _on_surrender_requested() -> void:
	if _surrender_confirm_overlay != null:
		_refresh_surrender_confirm_texts()
		_surrender_confirm_overlay.visible = true
		return
	_on_surrender_confirm_accepted()


func _on_surrender_confirm_accepted() -> void:
	if _surrender_confirm_overlay != null:
		_surrender_confirm_overlay.visible = false
	if _is_online_match:
		_online_bridge.request_surrender()
		return
	_match_manager.request_surrender(HUMAN_PIECE_ID)


func _on_surrender_confirm_cancelled() -> void:
	if _surrender_confirm_overlay != null:
		_surrender_confirm_overlay.visible = false


func _on_surrender_vote_submitted(agree: bool) -> void:
	if _is_online_match:
		_online_bridge.request_surrender_vote(agree)
		return
	_match_manager.vote_surrender(HUMAN_PIECE_ID, agree)


func _on_local_surrender_vote_updated(team: int, state: Dictionary) -> void:
	if team != _local_team:
		return
	if bool(state.get("cancelled", false)):
		_hud.hide_surrender_vote_bar()
	else:
		var votes: Dictionary = state.get("votes", {})
		var declines: Dictionary = state.get("declines", {})
		var already_voted: bool = bool(votes.get(_local_piece_id, false)) or bool(declines.get(_local_piece_id, false))
		_hud.show_surrender_vote_bar(_format_display_name_for_seat(str(state.get("initiator", ""))), not already_voted)


func _on_captain_transfer_requested() -> void:
	if _is_online_match:
		_online_bridge.request_captain_transfer()
		return
	_match_manager.request_captain_transfer(HUMAN_PIECE_ID)


func _on_captain_transfer_vote_submitted(agree: bool) -> void:
	if _is_online_match:
		_online_bridge.request_captain_transfer_vote(agree)
		return
	_match_manager.vote_captain_transfer(HUMAN_PIECE_ID, agree)


func _on_captain_transfer_vote_state_updated(team: int, state: Dictionary) -> void:
	if team != _local_team or _hud == null:
		return
	var status: String = str(state.get("status", ""))
	if status == "cancelled" or status == "expired" or bool(state.get("cancelled", false)):
		_hud.hide_leader_vote_bar()
		return
	var vote_count: int = int(state.get("vote_count", 0))
	var total_members: int = int(state.get("total_members", GameTypes.TEAM_SIZE))
	if status == "approved":
		var new_cap: String = str(state.get("new_captain_id", ""))
		var new_cap_name: String = _format_display_name_for_seat(new_cap)
		_hud.show_leader_vote_bar(
			TranslationServer.translate("LEADER_VOTE_APPROVED_FMT") % [vote_count, total_members, new_cap_name],
			false,
			2.5
		)
		return
	if status == "rejected":
		_hud.show_leader_vote_bar(
			TranslationServer.translate("LEADER_VOTE_REJECTED"),
			false,
			2.5
		)
		return
	var initiator: String = str(state.get("initiator", ""))
	var current_cap: String = str(state.get("current_captain", ""))
	var votes: Dictionary = state.get("votes", {})
	var declines: Dictionary = state.get("declines", {})
	var already_voted: bool = bool(votes.get(_local_piece_id, false)) or bool(declines.get(_local_piece_id, false))
	var can_vote: bool = (not already_voted) and (_local_piece_id != current_cap)
	_hud.show_leader_vote_bar(
		TranslationServer.translate("LEADER_VOTE_ACTIVE_FMT") % [_format_display_name_for_seat(initiator), vote_count, total_members],
		can_vote,
		0.0
	)


func _on_captain_updated(team: int, new_captain_id: String, reason: String) -> void:
	if team == _local_team and reason != "transfer_vote" and reason != "silent_transfer_vote":
		_hud.show_info_toast(TranslationServer.translate("CAPTAIN_ASSIGNED") % _format_display_name_for_seat(new_captain_id))
	if _screen_state == ScreenState.IN_MATCH and _visual_resolution_remaining <= 0.0:
		if _is_online_match:
			var cur_phase: int = _online_bridge.get_current_phase()
			var board: BoardState = _online_bridge.get_display_board()
			if team == _local_team and cur_phase == TurnResolver.TurnPhase.SELECTION and board != null:
				var snap: Dictionary = _online_bridge.get_stage_snapshot()
				var turn_num: int = board.current_turn
				var m_len_cap: int = int(_online_bridge.get_match_settings().get("match_length", GameTypes.MatchLengthPreset.STANDARD_19))
				var snap_matches: bool = (not snap.is_empty() and int(snap.get("turn", -1)) == turn_num)
				var act: int = int(snap.get("act", GameTypes.get_match_act(turn_num, m_len_cap))) if snap_matches else GameTypes.get_match_act(turn_num, m_len_cap)
				var active_pid_cap: String = str(snap.get("active_piece_id", "")) if snap_matches else GameTypes.get_act2_active_piece_id_for_rosters(
					turn_num,
					board.get_team_piece_ids(GameTypes.Team.ALPHA),
					board.get_team_piece_ids(GameTypes.Team.BRAVO),
					m_len_cap
				)
				if act == GameTypes.MatchAct.ACT_2_TEAM_WAR and active_pid_cap == _local_piece_id and not _human_acted_this_phase:
					var vm_cap_on: Array[Vector2i] = MoveRules.get_valid_moves(board, _local_piece_id)
					_board_view.set_act2_team_selection(GameTypes.Team.NONE, _local_piece_id)
					_board_view.set_valid_moves(vm_cap_on)
					_board_view.set_interactive(true)
					if _board_view_3d != null:
						_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE, _local_piece_id)
						_board_view_3d.set_interactive(true)
						_board_view_3d.set_valid_moves(vm_cap_on)
					_status_key = "BOARD_SELECT_TARGET"
			_refresh_online_hud(cur_phase, _online_bridge.get_phase_time_remaining(), _online_bridge.get_phase_duration())
		else:
			var cur_phase_l: int = _match_manager.get_phase()
			var board_l: BoardState = _match_manager.get_board()
			if team == _local_team and cur_phase_l == TurnResolver.TurnPhase.SELECTION and board_l != null:
				if _match_manager.get_current_act() == GameTypes.MatchAct.ACT_2_TEAM_WAR and _match_manager.get_active_piece_id() == HUMAN_PIECE_ID and not _human_acted_this_phase:
					var vm_cap_l: Array[Vector2i] = MoveRules.get_valid_moves(board_l, HUMAN_PIECE_ID)
					_board_view.set_act2_team_selection(GameTypes.Team.NONE, HUMAN_PIECE_ID)
					_board_view.set_valid_moves(vm_cap_l)
					_board_view.set_interactive(true)
					if _board_view_3d != null:
						_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE, HUMAN_PIECE_ID)
						_board_view_3d.set_interactive(true)
						_board_view_3d.set_valid_moves(vm_cap_l)
					_status_key = "BOARD_SELECT_TARGET"
			_refresh_hud(cur_phase_l, _match_manager.turn_resolver.phase_time_remaining, _match_manager.get_phase_duration(cur_phase_l))


func _on_online_captain_transfer_vote_updated(_team: int, _voter_piece_id: String, _vote_count: int) -> void:
	return


func _on_reveal_continue_requested() -> void:
	if _turn_reveal_card != null:
		_turn_reveal_card.close_reveal()
	if _visual_resolution_remaining > 0.0:
		_visual_resolution_remaining = 0.01


func _on_golden_risk_selected(multiplier: int) -> void:
	if _is_online_match:
		_online_bridge.request_risk_multiplier(multiplier)
		_human_acted_this_phase = true
		return
	var res: Dictionary = _match_manager.submit_risk_multiplier(_local_team, multiplier)
	if bool(res.get("accepted", false)):
		_human_acted_this_phase = true
		_bot_ai.flush_risk_selections(_match_manager)
		if _match_manager.has_all_risk_multipliers() and _match_manager.get_phase() == TurnResolver.TurnPhase.SELECTION:
			_match_manager.advance_to_question_phase()


func _on_auction_bid_selected(amount: int) -> void:
	if _is_online_match:
		_online_bridge.request_auction_bid(amount)
		_human_acted_this_phase = true
		return
	var res: Dictionary = _match_manager.submit_auction_bid(HUMAN_PIECE_ID, amount)
	if bool(res.get("accepted", false)):
		_human_acted_this_phase = true


func _on_promotion_selected(chosen_role: int) -> void:
	if _is_online_match:
		_online_bridge.request_promotion_choice(chosen_role)
		_human_acted_this_phase = true
		return
	var res: Dictionary = _match_manager.submit_promotion_choice(HUMAN_PIECE_ID, chosen_role)
	if bool(res.get("accepted", false)):
		_human_acted_this_phase = true


func _on_auction_resolved(result: Dictionary) -> void:
	if _auction_panel != null:
		_auction_panel.close_panel()
	var win_team: int = int(result.get("winner_team", GameTypes.Team.NONE))
	var win_bid: int = int(result.get("winning_bid", 0))
	if win_team == GameTypes.Team.NONE:
		_hud.show_info_toast(TranslationServer.translate("AUCTION_RESULT_NONE"))
	else:
		_play_sfx("play_auction_win")
		var t_name: String = TranslationServer.translate("TEAM_ALPHA" if win_team == GameTypes.Team.ALPHA else "TEAM_BRAVO")
		_hud.show_info_toast(TranslationServer.translate("AUCTION_RESULT_WINNER") % [t_name, win_bid])


func _on_piece_promoted(piece_id: String, new_role: int) -> void:
	if _promotion_panel != null:
		_promotion_panel.close_panel()
	_play_sfx("play_promotion")
	var board: BoardState = _online_bridge.get_display_board() if _is_online_match else _match_manager.get_board()
	if board != null:
		var piece: BoardState.PieceState = board.get_piece(piece_id)
		if piece != null:
			if _board_view != null:
				_board_view.trigger_promotion_glow(piece.coord)
			if _board_view_3d != null:
				_board_view_3d.trigger_promotion_glow(piece.coord)
	if _board_view != null:
		_board_view.refresh_view()
	var role_name: String = _get_role_localized_name(new_role)
	_hud.show_info_toast(TranslationServer.translate("PROMOTION_DONE_FMT") % [_format_display_name_for_seat(piece_id), role_name])


func _on_online_team_votes_updated(team: int, votes: Dictionary, locked_action: Dictionary) -> void:
	if _online_bridge != null and _online_bridge.get_current_phase() != TurnResolver.TurnPhase.SELECTION:
		return
	if team == _local_team:
		if _board_view != null:
			_board_view.set_team_vote_pins(votes, locked_action)
		if _board_view_3d != null:
			_board_view_3d.set_team_vote_pins(votes, locked_action)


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
	_match_over_winner_team = winner_team
	_winner_label.text = TranslationServer.translate("GAME_WIN_ALPHA") if winner_team == GameTypes.Team.ALPHA else TranslationServer.translate("GAME_WIN_BRAVO")
	var col: Color = Color(0.45, 0.78, 1.0, 1.0) if winner_team == GameTypes.Team.ALPHA else Color(1.0, 0.45, 0.45, 1.0)
	_winner_label.add_theme_color_override("font_color", col)
	if _match_over_reason_label != null:
		if _match_over_reason == "surrender":
			var surr_team: int = GameTypes.get_enemy_team(winner_team)
			if _local_team == winner_team:
				_match_over_reason_label.text = TranslationServer.translate("MATCH_OVER_OPPONENT_SURRENDERED")
			elif _local_team == surr_team:
				_match_over_reason_label.text = TranslationServer.translate("MATCH_OVER_YOU_SURRENDERED")
			else:
				var team_str: String = TranslationServer.translate("TEAM_ALPHA" if surr_team == GameTypes.Team.ALPHA else "TEAM_BRAVO")
				_match_over_reason_label.text = TranslationServer.translate("MATCH_OVER_TEAM_SURRENDERED") % team_str
			_match_over_reason_label.visible = true
		elif _match_over_reason == "king_knockout":
			var mat_lbl: String = TranslationServer.translate("MATCH_OVER_CHECKMATE")
			_match_over_reason_label.text = mat_lbl if mat_lbl != "MATCH_OVER_CHECKMATE" else "MAT! Rakip Şah devrildi."
			_match_over_reason_label.visible = true
		else:
			_match_over_reason_label.visible = false
	var turn_count: int = _online_final_turn if _is_online_match else _match_manager.get_board().current_turn
	var base_summary_txt: String = TranslationServer.translate("GAME_FINAL_SUMMARY") % turn_count
	var stats_dict: Dictionary = (
		_online_bridge.get_final_stats_dict()
		if _is_online_match
		else _match_manager.get_match_stats().to_dict()
	)
	if (stats_dict.get("seats", {}) as Dictionary).is_empty():
		stats_dict = _build_fallback_match_over_stats(winner_team, turn_count)
	_cached_match_over_stats = stats_dict
	if _match_over_body_box != null:
		_match_over_body_box.visible = true
	_render_match_over_stats(stats_dict)
	_render_match_over_answers(stats_dict)
	_update_match_over_tabs(stats_dict)
	if _mini_analysis_panel != null and _mini_analysis_label != null:
		var analysis_txt: String = MatchStats.format_mini_analysis(stats_dict, _local_piece_id)
		_mini_analysis_label.text = analysis_txt
		_mini_analysis_panel.visible = not analysis_txt.is_empty()
	_share_copied_feedback_remaining = 0.0
	if _share_result_button != null:
		_share_result_button.text = TranslationServer.translate("UI_BTN_SHARE_RESULT")
	var s_wins: Dictionary = _get_active_series_wins(stats_dict)
	var a_w: int = int(s_wins.get(GameTypes.Team.ALPHA, 0))
	var b_w: int = int(s_wins.get(GameTypes.Team.BRAVO, 0))
	if (a_w + b_w) > 0:
		var series_txt: String = TranslationServer.translate("MATCH_OVER_SERIES_FMT") % [a_w, b_w]
		_summary_label.text = "%s • %s" % [base_summary_txt, series_txt]
		if _series_score_label != null:
			_series_score_label.text = series_txt
			_series_score_label.visible = false
	else:
		_summary_label.text = base_summary_txt
		if _series_score_label != null:
			_series_score_label.text = ""
			_series_score_label.visible = false
	_play_again_button.text = TranslationServer.translate("UI_BTN_REMATCH" if _is_online_match else "UI_BTN_PLAY_AGAIN")
	if _return_lobby_button != null:
		_return_lobby_button.text = TranslationServer.translate("UI_BTN_RETURN_LOBBY")
	if _main_menu_button != null:
		_main_menu_button.text = TranslationServer.translate("UI_BTN_MAIN_MENU")


func get_match_over_reason_text() -> String:
	return _match_over_reason_label.text if (_match_over_reason_label != null and _match_over_reason_label.visible) else ""


func get_turning_point_text() -> String:
	if _turning_point_panel == null or not _turning_point_panel.visible:
		return ""
	var hdr: String = _turning_point_header_label.text if _turning_point_header_label != null else ""
	var desc: String = _turning_point_desc_label.text if _turning_point_desc_label != null else ""
	if hdr.is_empty():
		return desc
	if desc.is_empty():
		return hdr
	return "%s\n%s" % [hdr, desc]


func _render_match_over_stats(stats_dict: Dictionary) -> void:
	if _mvp_panel == null or _stats_panel == null or _stats_container == null:
		return

	for child: Node in _stats_container.get_children():
		child.queue_free()

	var seats: Dictionary = stats_dict.get("seats", {})
	if seats.is_empty():
		_mvp_panel.visible = false
		if _turning_point_panel != null:
			_turning_point_panel.visible = false
		_stats_panel.visible = false
		return

	if _turning_point_panel != null:
		var tp_dict: Dictionary = stats_dict.get("turning_point", {}) as Dictionary
		var tp_fmt: Dictionary = MatchStats.format_turning_point(tp_dict, seats, _local_piece_id, not _is_online_match)
		if tp_fmt.is_empty():
			_turning_point_panel.visible = false
		else:
			if _turning_point_header_label != null:
				_turning_point_header_label.text = str(tp_fmt.get("header", ""))
			if _turning_point_desc_label != null:
				_turning_point_desc_label.text = str(tp_fmt.get("description", ""))
			_turning_point_panel.visible = true

	var mvp_id: String = str(stats_dict.get("mvp_piece_id", ""))
	if mvp_id.is_empty() or not seats.has(mvp_id):
		var reconstructed := MatchStats.new()
		reconstructed.from_dict(stats_dict)
		mvp_id = reconstructed.get_mvp_piece_id()

	if seats.has(mvp_id):
		var mvp_entry: Dictionary = seats[mvp_id] as Dictionary
		var mvp_name: String = _format_stats_player_name(mvp_id, mvp_entry)
		var mvp_team: String = (
			TranslationServer.translate("TEAM_ALPHA")
			if int(mvp_entry.get("team", GameTypes.Team.ALPHA)) == GameTypes.Team.ALPHA
			else TranslationServer.translate("TEAM_BRAVO")
		)
		var mvp_pts: int = int(mvp_entry.get("mvp_score", 0))
		_mvp_label.text = TranslationServer.translate("STATS_MVP_BADGE") % [mvp_name, mvp_team, mvp_pts]
		_mvp_panel.visible = true
	else:
		_mvp_panel.visible = false

	var alpha_stat_count: int = 0
	var bravo_stat_count: int = 0
	for s_id: String in MatchStats.SEAT_IDS:
		if not seats.has(s_id):
			continue
		var s_t: int = int((seats[s_id] as Dictionary).get("team", GameTypes.Team.ALPHA))
		if s_t == GameTypes.Team.BRAVO:
			bravo_stat_count += 1
		else:
			alpha_stat_count += 1
	var fmt_lbl: String = str(stats_dict.get("format_label", GameTypes.format_match_roster_label(alpha_stat_count, bravo_stat_count)))
	var title_lbl := Label.new()
	title_lbl.text = TranslationServer.translate("STATS_TITLE_FMT") % fmt_lbl
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(0.85, 0.90, 1.0, 1.0))
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_container.add_child(title_lbl)

	_add_stats_row(
		TranslationServer.translate("STATS_COL_PLAYER"),
		TranslationServer.translate("STATS_COL_TILES"),
		TranslationServer.translate("STATS_COL_ACC"),
		TranslationServer.translate("STATS_COL_DMG"),
		TranslationServer.translate("STATS_COL_MVP"),
		Color(0.68, 0.76, 0.88, 1.0),
		true
	)

	var player_titles: Dictionary = stats_dict.get("player_titles", {}) as Dictionary

	for seat_id: String in MatchStats.SEAT_IDS:
		if not seats.has(seat_id):
			continue
		var entry: Dictionary = seats[seat_id] as Dictionary
		var is_alpha: bool = int(entry.get("team", GameTypes.Team.ALPHA)) == GameTypes.Team.ALPHA
		var row_col: Color = UiStyle.TEAM_ALPHA if is_alpha else UiStyle.TEAM_BRAVO
		if seat_id == mvp_id:
			row_col = UiStyle.ACCENT_GOLD

		var label_name: String = _format_stats_player_name(seat_id, entry)
		if seat_id == mvp_id:
			label_name = "* " + label_name
		if seat_id == _local_piece_id and not str(entry.get("display_name", "")).strip_edges().is_empty():
			label_name += " [%s]" % TranslationServer.translate("LOBBY_BADGE_YOU")

		var title_key: String = str(player_titles.get(seat_id, ""))
		var title_text: String = TranslationServer.translate(title_key) if not title_key.is_empty() else ""

		var tiles_str: String = str(int(entry.get("tiles_captured", 0)))
		var q_ok: int = int(entry.get("questions_correct", 0))
		var q_all: int = int(entry.get("questions_answered", 0))
		var acc_pct: int = int(entry.get("accuracy_pct", MatchStats.compute_accuracy_percent(q_ok, q_all)))
		var acc_str: String = "%d/%d (%d%%)" % [q_ok, q_all, acc_pct]
		var dmg_str: String = str(int(entry.get("king_fort_damage", 0)))
		var mvp_str: String = str(int(entry.get("mvp_score", 0)))

		_add_stats_row(label_name, tiles_str, acc_str, dmg_str, mvp_str, row_col, false, title_text)

	_stats_panel.visible = true
	if _stats_scroll != null:
		_stats_scroll.scroll_vertical = 0
		_stats_scroll.call_deferred("set", "scroll_vertical", 0)


func _reset_match_over_review_state(clear_cache: bool = false) -> void:
	_match_over_active_tab = 0
	_review_wrong_only = false
	if _wrong_only_toggle != null:
		_wrong_only_toggle.set_pressed_no_signal(false)
	if clear_cache:
		_cached_match_over_stats.clear()
		if _turning_point_panel != null:
			_turning_point_panel.visible = false
		if _answers_panel != null:
			_answers_panel.visible = false


func _select_match_over_tab(tab_idx: int) -> void:
	_match_over_active_tab = clampi(tab_idx, 0, 1)
	_update_match_over_tabs(_cached_match_over_stats)
	if _match_over_active_tab == 0 and _stats_scroll != null:
		_stats_scroll.scroll_vertical = 0
		_stats_scroll.call_deferred("set", "scroll_vertical", 0)


func _on_review_wrong_only_toggled(toggled_on: bool) -> void:
	_review_wrong_only = toggled_on
	_render_match_over_answers(_cached_match_over_stats)


func _update_match_over_tabs(stats_dict: Dictionary) -> void:
	var seats: Dictionary = stats_dict.get("seats", {})
	var has_seats: bool = not seats.is_empty()
	if _match_over_tab_row != null:
		_match_over_tab_row.visible = has_seats
	if _stats_panel != null:
		_stats_panel.visible = has_seats and _match_over_active_tab == 0
	if _answers_panel != null:
		_answers_panel.visible = has_seats and _match_over_active_tab == 1

	var history: Array = []
	if seats.has(_local_piece_id):
		var local_entry: Dictionary = seats[_local_piece_id] as Dictionary
		var raw_hist: Variant = local_entry.get("answer_history", [])
		if typeof(raw_hist) == TYPE_ARRAY:
			history = raw_hist as Array
	var total_count: int = history.size()
	var correct_count: int = 0
	for item_v: Variant in history:
		if typeof(item_v) == TYPE_DICTIONARY and bool((item_v as Dictionary).get("is_correct", false)):
			correct_count += 1

	if _tab_stats_button != null:
		_tab_stats_button.text = TranslationServer.translate("REVIEW_TAB_STATS")
		_apply_tab_button_style(_tab_stats_button, _match_over_active_tab == 0)
	if _tab_answers_button != null:
		_tab_answers_button.text = TranslationServer.translate("REVIEW_TAB_ANSWERS") % [correct_count, total_count]
		_apply_tab_button_style(_tab_answers_button, _match_over_active_tab == 1)
	if _wrong_only_toggle != null:
		_wrong_only_toggle.text = TranslationServer.translate("REVIEW_FILTER_WRONG_ONLY")


func _apply_tab_button_style(btn: Button, is_active: bool) -> void:
	UiStyle.style_chip_button(btn, is_active, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 12, 6)


func _get_review_question_bank() -> QuestionBank:
	var bank: QuestionBank = _match_manager.get_question_bank()
	if bank.get_question_count() == 0:
		bank.load_from_file()
	return bank


func _render_match_over_answers(stats_dict: Dictionary) -> void:
	if _answers_list == null:
		return
	for child: Node in _answers_list.get_children():
		child.queue_free()

	var seats: Dictionary = stats_dict.get("seats", {})
	var history: Array = []
	if seats.has(_local_piece_id):
		var local_entry: Dictionary = seats[_local_piece_id] as Dictionary
		var raw_hist: Variant = local_entry.get("answer_history", [])
		if typeof(raw_hist) == TYPE_ARRAY:
			history = raw_hist as Array

	var filtered: Array = []
	for item_v: Variant in history:
		if typeof(item_v) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = item_v as Dictionary
		if _review_wrong_only and bool(item.get("is_correct", false)):
			continue
		filtered.append(item)

	if filtered.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = TranslationServer.translate("REVIEW_NO_WRONG" if _review_wrong_only and not history.is_empty() else "REVIEW_EMPTY")
		empty_lbl.add_theme_font_size_override("font_size", 22)
		empty_lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.92, 1.0))
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.custom_minimum_size = Vector2(0, 80)
		_answers_list.add_child(empty_lbl)
		return

	var bank: QuestionBank = _get_review_question_bank()
	var active_loc: String = _get_active_locale()

	for item_v: Variant in filtered:
		var item: Dictionary = item_v as Dictionary
		var is_correct: bool = bool(item.get("is_correct", false))
		var player_ans: Variant = item.get("player_answer", null)
		var correct_ans: Variant = item.get("correct_answer", null)
		var q_id: String = str(item.get("question_id", ""))
		var q_type: String = str(item.get("question_type", ""))
		var turn_num: int = int(item.get("turn", 1))
		var is_final: bool = bool(item.get("is_final", false))
		var timed_out: bool = (player_ans == null)

		var localized_q: Dictionary = bank.get_localized_question(q_id, active_loc) if not q_id.is_empty() else {}
		if q_type.is_empty() and not localized_q.is_empty():
			q_type = str(localized_q.get("type", ""))
		var prompt_text: String = str(localized_q.get("prompt", q_id))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_border: Color = UiStyle.SUCCESS if is_correct else UiStyle.DANGER
		card.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_SURFACE, card_border, UiStyle.RADIUS_SM, 1, 8, 5))
		_answers_list.add_child(card)

		var card_vbox := VBoxContainer.new()
		card_vbox.add_theme_constant_override("separation", 2)
		card.add_child(card_vbox)

		var header_row := HBoxContainer.new()
		card_vbox.add_child(header_row)

		var turn_text: String = TranslationServer.translate("HUD_TURN") % turn_num
		if is_final:
			turn_text += " • %s" % TranslationServer.translate("REVIEW_FINAL_TAG")
		var turn_lbl := Label.new()
		turn_lbl.text = turn_text
		turn_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		turn_lbl.add_theme_font_size_override("font_size", 11)
		turn_lbl.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
		header_row.add_child(turn_lbl)

		var status_key: String = "REVIEW_STATUS_CORRECT" if is_correct else ("REVIEW_STATUS_TIMEOUT" if timed_out else "REVIEW_STATUS_WRONG")
		var status_lbl := Label.new()
		status_lbl.text = TranslationServer.translate(status_key)
		status_lbl.add_theme_font_size_override("font_size", 11)
		status_lbl.add_theme_color_override("font_color", UiStyle.SUCCESS if is_correct else UiStyle.DANGER)
		header_row.add_child(status_lbl)

		var prompt_lbl := Label.new()
		prompt_lbl.text = prompt_text
		prompt_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		prompt_lbl.add_theme_font_size_override("font_size", 12)
		prompt_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
		card_vbox.add_child(prompt_lbl)

		var player_str: String = TranslationServer.translate("REVIEW_NO_ANSWER") if timed_out else _format_review_answer(player_ans, q_type, localized_q)
		var player_lbl := Label.new()
		player_lbl.text = TranslationServer.translate("REVIEW_YOUR_ANSWER") % player_str
		player_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		player_lbl.add_theme_font_size_override("font_size", 11)
		player_lbl.add_theme_color_override("font_color", UiStyle.SUCCESS if is_correct else UiStyle.DANGER)
		card_vbox.add_child(player_lbl)

		var show_correct_answer: bool = not is_correct
		if not show_correct_answer and q_type == "numeric_estimation" and player_ans != null and correct_ans != null:
			show_correct_answer = not is_equal_approx(float(player_ans), float(correct_ans))
		if show_correct_answer:
			var correct_str: String = _format_review_answer(correct_ans, q_type, localized_q)
			var correct_lbl := Label.new()
			correct_lbl.text = TranslationServer.translate("REVIEW_CORRECT_ANSWER") % correct_str
			correct_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			correct_lbl.add_theme_font_size_override("font_size", 11)
			correct_lbl.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
			card_vbox.add_child(correct_lbl)


func _format_review_answer(answer_val: Variant, q_type: String, localized_q: Dictionary) -> String:
	if answer_val == null:
		return TranslationServer.translate("REVIEW_NO_ANSWER")
	if q_type == "multiple_choice":
		var options: Array = localized_q.get("options", [])
		var letters: Array[String] = ["A", "B", "C", "D"]
		if typeof(answer_val) == TYPE_ARRAY:
			var parts: Array[String] = []
			for item: Variant in (answer_val as Array):
				var a_idx: int = int(item)
				if a_idx >= 0 and a_idx < letters.size():
					parts.append(letters[a_idx])
			return " / ".join(parts) if not parts.is_empty() else str(answer_val)
		var idx: int = int(answer_val)
		if idx >= 0 and idx < options.size():
			var prefix: String = letters[idx] if idx < letters.size() else str(idx + 1)
			return "%s) %s" % [prefix, str(options[idx])]
		return str(answer_val)
	if q_type == "numeric_estimation":
		var num: float = float(answer_val)
		var num_str: String = str(int(roundf(num))) if is_equal_approx(num, roundf(num)) else str(num)
		var unit_str: String = str(localized_q.get("unit", "")).strip_edges()
		return ("%s %s" % [num_str, unit_str]) if not unit_str.is_empty() else num_str
	return str(answer_val)


func _add_stats_row(
	col_player: String,
	col_tiles: String,
	col_acc: String,
	col_dmg: String,
	col_mvp: String,
	color: Color,
	is_header: bool,
	title_text: String = ""
) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_stats_container.add_child(row)

	var f_size: int = 12 if is_header else 13
	if not is_header and not title_text.is_empty():
		var name_box := VBoxContainer.new()
		name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_box.size_flags_stretch_ratio = 2.4
		name_box.add_theme_constant_override("separation", 1)
		row.add_child(name_box)

		var name_lbl := Label.new()
		name_lbl.text = col_player
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_lbl.add_theme_font_size_override("font_size", f_size)
		name_lbl.add_theme_color_override("font_color", color)
		name_lbl.clip_text = true
		name_box.add_child(name_lbl)

		var title_pill := PanelContainer.new()
		title_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		title_pill.custom_minimum_size = Vector2(0, 18)
		var pill_style := StyleBoxFlat.new()
		pill_style.bg_color = Color(0.28, 0.21, 0.07, 0.94)
		pill_style.border_color = Color(0.95, 0.78, 0.30, 0.90)
		pill_style.set_border_width_all(1)
		pill_style.set_corner_radius_all(5)
		pill_style.content_margin_left = 6
		pill_style.content_margin_right = 6
		pill_style.content_margin_top = 1
		pill_style.content_margin_bottom = 1
		title_pill.add_theme_stylebox_override("panel", pill_style)
		name_box.add_child(title_pill)

		var title_lbl := Label.new()
		title_lbl.text = title_text
		title_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		title_lbl.add_theme_font_size_override("font_size", 11)
		title_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45, 1.0))
		title_lbl.clip_text = false
		title_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		title_pill.add_child(title_lbl)

		var tail_specs: Array = [
			{"text": col_tiles, "ratio": 0.7, "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": col_acc, "ratio": 1.3, "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": col_dmg, "ratio": 0.7, "align": HORIZONTAL_ALIGNMENT_CENTER},
			{"text": col_mvp, "ratio": 0.8, "align": HORIZONTAL_ALIGNMENT_RIGHT},
		]
		for spec_var: Variant in tail_specs:
			var spec: Dictionary = spec_var as Dictionary
			var lbl := Label.new()
			lbl.text = str(spec["text"])
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.size_flags_stretch_ratio = float(spec["ratio"])
			lbl.horizontal_alignment = int(spec["align"])
			lbl.add_theme_font_size_override("font_size", f_size)
			lbl.add_theme_color_override("font_color", color)
			lbl.clip_text = true
			row.add_child(lbl)
		return

	var specs: Array = [
		{"text": col_player, "ratio": 2.4, "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": col_tiles, "ratio": 0.7, "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": col_acc, "ratio": 1.3, "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": col_dmg, "ratio": 0.7, "align": HORIZONTAL_ALIGNMENT_CENTER},
		{"text": col_mvp, "ratio": 0.8, "align": HORIZONTAL_ALIGNMENT_RIGHT},
	]
	for spec_var: Variant in specs:
		var spec: Dictionary = spec_var as Dictionary
		var lbl := Label.new()
		lbl.text = str(spec["text"])
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.size_flags_stretch_ratio = float(spec["ratio"])
		lbl.horizontal_alignment = int(spec["align"])
		lbl.add_theme_font_size_override("font_size", f_size)
		lbl.add_theme_color_override("font_color", color)
		lbl.clip_text = true
		row.add_child(lbl)


func _format_stats_player_name(piece_id: String, entry: Dictionary) -> String:
	var role_name: String = _get_role_localized_name(int(entry.get("role", GameTypes.PieceRole.KNIGHT)))
	return MatchStats.format_seat_display_name(piece_id, entry, role_name, _local_piece_id, not _is_online_match)


func _get_role_localized_name(role_id: int) -> String:
	match role_id:
		GameTypes.PieceRole.KNIGHT:
			return TranslationServer.translate("PIECE_KNIGHT_NAME")
		GameTypes.PieceRole.ROOK:
			return TranslationServer.translate("PIECE_ROOK_NAME")
		GameTypes.PieceRole.BISHOP:
			return TranslationServer.translate("PIECE_BISHOP_NAME")
		GameTypes.PieceRole.QUEEN:
			return TranslationServer.translate("PIECE_QUEEN_NAME")
		GameTypes.PieceRole.PAWN:
			return TranslationServer.translate("PIECE_PAWN_NAME")
	return "?"


func _record_turn_start_snapshot(board: BoardState) -> void:
	_turn_start_positions.clear()
	_turn_start_roles.clear()
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		for piece: BoardState.PieceState in board.get_team_pieces(team):
			_turn_start_positions[piece.piece_id] = piece.coord
			_turn_start_roles[piece.piece_id] = piece.role


func _build_resolution_feedback(summary: Dictionary) -> Dictionary:
	var highlights: Array[Dictionary] = []
	var summary_items: Array[Dictionary] = []
	var board: BoardState = _online_bridge.get_display_board() if _is_online_match else _match_manager.get_board()
	var events: Array = summary.get("events", [])

	for ev: Dictionary in events:
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "castle":
			var castle_res: Dictionary = ev.get("result", {})
			if bool(castle_res.get("success", false)):
				var team: int = int(ev.get("team", GameTypes.Team.ALPHA))
				var new_king: Vector2i = castle_res.get("new_king_coord", Vector2i(-1, -1))
				highlights.append({
					"kind": "castle",
					"team": team,
					"from_coord": _turn_start_positions.get(str(ev.get("piece_id", "")), Vector2i(-1, -1)),
					"target_coord": new_king,
					"badge": "R+K",
				})
				summary_items.append({
					"kind": "castle",
					"team": team,
					"role": GameTypes.PieceRole.ROOK,
					"coord_str": _coord_to_algebraic(new_king),
				})
		elif ev_type == "move_succeeded":
			var pid: String = str(ev.get("piece_id", ""))
			var target: Vector2i = ev.get("target_coord", Vector2i(-1, -1))
			var move_res: Dictionary = ev.get("move_result", {})
			var piece: BoardState.PieceState = board.get_piece(pid)
			var team: int = piece.team if piece != null else _infer_team_from_id(pid)
			var role: int = int(_turn_start_roles.get(pid, piece.role if piece != null else GameTypes.PieceRole.PAWN))
			var from_coord: Vector2i = _turn_start_positions.get(pid, Vector2i(-1, -1))
			var dmg: int = int(move_res.get("damage_dealt", 0))
			var captured: bool = bool(move_res.get("captured_tile", false))
			var target_tile: BoardTile = board.get_tile(target)
			var hit_king: bool = (target_tile != null and target_tile.is_king_base() and dmg > 0) or (bool(ev.get("was_enemy_king", false)) and dmg > 0)
			var guard_broken: bool = bool(ev.get("guard_pawn_broken", false)) or bool(move_res.get("guard_pawn_broken", false))
			var repelled_pid: String = str(ev.get("repelled_piece_id", move_res.get("repelled_piece_id", "")))

			if hit_king:
				highlights.append({
					"kind": "damage",
					"team": team,
					"from_coord": from_coord,
					"target_coord": target,
					"badge": "-%d" % dmg,
				})
				summary_items.append({
					"kind": "king_hit",
					"team": team,
					"role": role,
					"coord_str": _coord_to_algebraic(target),
					"damage": dmg,
				})
			elif guard_broken:
				highlights.append({
					"kind": "capture",
					"team": team,
					"from_coord": from_coord,
					"target_coord": target,
					"badge": "OK",
				})
				summary_items.append({
					"kind": "guard_broken",
					"team": team,
					"role": role,
					"coord_str": _coord_to_algebraic(target),
				})
			elif not repelled_pid.is_empty():
				highlights.append({
					"kind": "duel_win",
					"team": team,
					"from_coord": from_coord,
					"target_coord": target,
					"badge": "OK",
				})
				summary_items.append({
					"kind": "repelled",
					"team": team,
					"role": role,
					"coord_str": _coord_to_algebraic(target),
				})
			elif captured:
				highlights.append({
					"kind": "capture",
					"team": team,
					"from_coord": from_coord,
					"target_coord": target,
					"badge": "OK",
				})
				summary_items.append({
					"kind": "capture",
					"team": team,
					"role": role,
					"coord_str": _coord_to_algebraic(target),
				})
			elif dmg > 0:
				highlights.append({
					"kind": "damage",
					"team": team,
					"from_coord": from_coord,
					"target_coord": target,
					"badge": "-%d" % dmg,
				})
				summary_items.append({
					"kind": "damage",
					"team": team,
					"role": role,
					"coord_str": _coord_to_algebraic(target),
					"damage": dmg,
				})
		elif ev_type == "duel_resolved":
			var winner_pid: String = str(ev.get("winner_piece_id", ""))
			var target: Vector2i = ev.get("target_coord", Vector2i(-1, -1))
			var winner_piece: BoardState.PieceState = board.get_piece(winner_pid)
			var team: int = winner_piece.team if winner_piece != null else _infer_team_from_id(winner_pid)
			var role: int = int(_turn_start_roles.get(winner_pid, winner_piece.role if winner_piece != null else GameTypes.PieceRole.PAWN))
			highlights.append({
				"kind": "duel_win",
				"team": team,
				"from_coord": _turn_start_positions.get(winner_pid, Vector2i(-1, -1)),
				"target_coord": target,
				"badge": "VS",
			})
			summary_items.append({
				"kind": "duel_win",
				"team": team,
				"role": role,
				"coord_str": _coord_to_algebraic(target),
			})
		elif ev_type == "duel_draw":
			var target: Vector2i = ev.get("target_coord", Vector2i(-1, -1))
			highlights.append({
				"kind": "duel_draw",
				"team": GameTypes.Team.NONE,
				"from_coord": Vector2i(-1, -1),
				"target_coord": target,
				"badge": "=",
			})
			summary_items.append({
				"kind": "duel_draw",
				"team": GameTypes.Team.NONE,
				"role": GameTypes.PieceRole.PAWN,
				"coord_str": _coord_to_algebraic(target),
			})
		elif ev_type == "move_failed_wrong_answer" or ev_type == "move_failed_no_answer" or ev_type == "move_blocked_by_defense" or ev_type == "team_attack_blocked":
			var pid: String = str(ev.get("piece_id", ""))
			var target: Vector2i = ev.get("target_coord", Vector2i(-1, -1))
			var piece: BoardState.PieceState = board.get_piece(pid)
			var team: int = piece.team if piece != null else _infer_team_from_id(pid)
			var role: int = int(_turn_start_roles.get(pid, piece.role if piece != null else GameTypes.PieceRole.PAWN))
			highlights.append({
				"kind": "fail",
				"team": team,
				"from_coord": _turn_start_positions.get(pid, Vector2i(-1, -1)),
				"target_coord": target,
				"badge": "X",
			})
			summary_items.append({
				"kind": "fail",
				"team": team,
				"role": role,
				"coord_str": _coord_to_algebraic(target),
			})
		elif ev_type == "auction_bid_seized" and int(ev.get("bid_seized", 0)) > 0:
			summary_items.append({
				"kind": "auction_bid_seized",
				"team": int(ev.get("winner_team", GameTypes.Team.NONE)),
				"bid_seized": int(ev.get("bid_seized", 0)),
			})

	var speed_tb: Dictionary = summary.get("speed_tiebreaker", {})
	if bool(speed_tb.get("used", false)):
		summary_items.append({
			"kind": "speed_tiebreaker",
			"team": int(speed_tb.get("winner_team", GameTypes.Team.NONE)),
			"alpha_avg_sec": float(speed_tb.get("alpha_avg_sec", 0.0)),
			"bravo_avg_sec": float(speed_tb.get("bravo_avg_sec", 0.0)),
		})

	return {
		"highlights": highlights,
		"summary_items": summary_items,
	}


func _infer_team_from_id(piece_id: String) -> int:
	if piece_id.begins_with("alpha"):
		return GameTypes.Team.ALPHA
	if piece_id.begins_with("bravo"):
		return GameTypes.Team.BRAVO
	return GameTypes.Team.NONE


func _coord_to_algebraic(coord: Vector2i) -> String:
	if not GameTypes.is_valid_coord(coord):
		return "?"
	var files := "abcdefgh"
	return "%s%d" % [files.substr(coord.x, 1), coord.y + 1]


func _get_active_locale() -> String:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("get_locale"):
		return str(locale_mgr.call("get_locale"))
	return TranslationServer.get_locale()


# --- Online 3v3 Match Handlers ---

func _process_online_match(delta: float) -> void:
	_online_bridge.process_host_tick(delta)

	if _visual_resolution_remaining > 0.0:
		_visual_resolution_remaining = maxf(0.0, _visual_resolution_remaining - delta)
		var res_total: float = GameTypes.REVEAL_CARD_DURATION_SECONDS if _turn_reveal_card.visible else float(GameTypes.RESOLUTION_PHASE_SECONDS)
		_refresh_online_hud(TurnResolver.TurnPhase.RESOLUTION, _visual_resolution_remaining, res_total)
		if _turn_reveal_card.visible:
			_turn_reveal_card.update_progress(_visual_resolution_remaining, res_total)
		if _visual_resolution_remaining <= 0.0:
			_turn_reveal_card.close_reveal()
			_board_view.clear_resolution_highlights()
			if _board_view_3d != null:
				_board_view_3d.clear_resolution_highlights()
			_hud.hide_resolution_summary()
			_enter_online_visual_phase(_post_resolution_phase)
		return

	var phase: int = _online_bridge.get_current_phase()
	if phase == TurnResolver.TurnPhase.MATCH_OVER or phase == TurnResolver.TurnPhase.IDLE:
		return

	var remaining: float = _online_bridge.get_phase_time_remaining()
	var total_dur: float = _online_bridge.get_phase_duration()
	_refresh_online_hud(phase, remaining, total_dur)
	if _question_modal.visible:
		_question_modal.update_timer(remaining, total_dur)
	if _golden_final_panel.visible:
		_golden_final_panel.update_timer(remaining, total_dur)
	if _auction_panel != null and _auction_panel.visible:
		_auction_panel.update_timer(remaining, total_dur)
	if _promotion_panel != null and _promotion_panel.visible:
		_promotion_panel.update_timer(remaining, total_dur)


func _force_close_all_match_popups() -> void:
	if _question_modal != null:
		_question_modal.close_modal()
	if _turn_reveal_card != null:
		_turn_reveal_card.close_reveal()
	if _golden_final_panel != null:
		_golden_final_panel.close_panel()
	if _auction_panel != null:
		_auction_panel.close_panel()
	if _promotion_panel != null:
		_promotion_panel.close_panel()
	if _surrender_confirm_overlay != null:
		_surrender_confirm_overlay.visible = false
	if _hud != null:
		_hud.hide_surrender_vote_bar()
		_hud.hide_leader_vote_bar()
		_hud.hide_resolution_summary()


func _on_online_match_started(_roster: Dictionary, my_piece_id: String, my_team: int) -> void:
	_is_online_match = true
	_local_piece_id = my_piece_id
	_local_team = my_team
	_online_last_visual_phase = TurnResolver.TurnPhase.IDLE
	_online_last_visual_turn = -1
	_online_last_visual_act = -1
	_online_last_visual_actor_key = ""
	_match_over_reason = ""
	_visual_resolution_remaining = 0.0
	_visual_resolution_turn = -1
	_post_resolution_phase = TurnResolver.TurnPhase.IDLE

	_match_over_overlay.visible = false
	_reset_match_over_review_state(true)
	_fair_play_guard.configure_match_mode(true, _online_bridge != null and _online_bridge.has_human_opponent())
	_fair_play_guard.reset_match()
	_play_again_button.visible = false
	if _return_lobby_button != null:
		_return_lobby_button.visible = false
	if _match_over_waiting_label != null:
		_match_over_waiting_label.visible = false
	_force_close_all_match_popups()
	_hud.hide_team_signal_toast()
	_hud.reset_match_feed()
	_hud.set_online_mode(true)
	_board_view.set_perspective_for_team(_local_team)
	_board_view.clear_resolution_highlights()
	_board_view.clear_team_vote_pins()
	if _board_view_3d != null:
		_board_view_3d.set_perspective_for_team(_local_team)
		_board_view_3d.clear_resolution_highlights()
		_board_view_3d.clear_team_vote_pins()

	_show_screen(ScreenState.IN_MATCH)
	var initial_phase: int = _online_bridge.get_current_phase()
	if initial_phase == TurnResolver.TurnPhase.IDLE:
		initial_phase = TurnResolver.TurnPhase.SELECTION
	_enter_online_visual_phase(initial_phase)


func _on_online_state_synced(phase: int, remaining: float, dur: float, turn_num: int) -> void:
	if not _is_online_match:
		return
	if phase == TurnResolver.TurnPhase.MATCH_OVER:
		_visual_resolution_remaining = 0.0
		_post_resolution_phase = TurnResolver.TurnPhase.IDLE
		if _online_last_visual_phase != TurnResolver.TurnPhase.MATCH_OVER or not _match_over_overlay.visible:
			_enter_online_visual_phase(TurnResolver.TurnPhase.MATCH_OVER)
		_refresh_online_hud(TurnResolver.TurnPhase.MATCH_OVER, 0.0, dur)
		return
	if _visual_resolution_remaining > 0.0:
		_post_resolution_phase = phase
		return
	var m_len_sync: int = int(_online_bridge.get_match_settings().get("match_length", GameTypes.MatchLengthPreset.STANDARD_19))
	var sync_act: int = GameTypes.get_match_act(turn_num, m_len_sync)
	var sync_snap: Dictionary = _online_bridge.get_stage_snapshot()
	var sync_actor_key: String = "%d|%s|%d" % [
		sync_act,
		str(sync_snap.get("active_piece_id", "")),
		int(sync_snap.get("attacking_team", GameTypes.Team.NONE)),
	]
	if _board_view != null:
		_board_view.set_player_streaks(_online_bridge.get_player_streaks())
		if phase == TurnResolver.TurnPhase.SELECTION and not _human_acted_this_phase and _online_bridge.is_local_knight_shield_pierce_active():
			var d_board: BoardState = _online_bridge.get_display_board()
			if d_board != null:
				var vm_sync: Array[Vector2i] = MoveRules.get_valid_moves(d_board, _local_piece_id)
				_board_view.set_valid_moves(vm_sync)
				if _board_view_3d != null:
					_board_view_3d.set_valid_moves(vm_sync)
	var needs_selection_heal: bool = false
	if phase == TurnResolver.TurnPhase.SELECTION:
		var d_board_heal: BoardState = _online_bridge.get_display_board()
		var server_locked_empty: bool = (sync_snap.get("locked_action", {}) as Dictionary).is_empty()
		var sync_active_pid: String = str(sync_snap.get("active_piece_id", ""))
		if sync_active_pid.is_empty() and d_board_heal != null:
			if sync_act == GameTypes.MatchAct.ACT_1_OPENING:
				sync_active_pid = GameTypes.get_act1_active_piece_id_for_rosters(
					turn_num,
					d_board_heal.get_team_piece_ids(GameTypes.Team.ALPHA),
					d_board_heal.get_team_piece_ids(GameTypes.Team.BRAVO),
					m_len_sync
				)
			elif sync_act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
				sync_active_pid = GameTypes.get_act2_active_piece_id_for_rosters(
					turn_num,
					d_board_heal.get_team_piece_ids(GameTypes.Team.ALPHA),
					d_board_heal.get_team_piece_ids(GameTypes.Team.BRAVO),
					m_len_sync
				)
		if sync_act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
			if _golden_final_panel != null:
				var gf_scores: Dictionary = sync_snap.get("team_scores", {})
				var gf_a: int = int(gf_scores.get(GameTypes.Team.ALPHA, gf_scores.get(str(GameTypes.Team.ALPHA), 0)))
				var gf_b: int = int(gf_scores.get(GameTypes.Team.BRAVO, gf_scores.get(str(GameTypes.Team.BRAVO), 0)))
				var gf_cat: String = str(sync_snap.get("golden_final_category", ""))
				if not _golden_final_panel.visible:
					needs_selection_heal = true
				else:
					_golden_final_panel.update_open_context(gf_cat, gf_a, gf_b, _local_team)
					var r_map: Dictionary = sync_snap.get("risk_multipliers", {})
					var my_risk: int = int(r_map.get(_local_team, r_map.get(str(_local_team), 0)))
					if my_risk > 0 and _golden_final_panel.get_selected_multiplier() <= 0:
						_golden_final_panel.set_locked_multiplier(my_risk)
		elif sync_active_pid == _local_piece_id and server_locked_empty and d_board_heal != null:
			var expected_moves: Array[Vector2i] = MoveRules.get_valid_moves(d_board_heal, _local_piece_id)
			var board_missing_moves: bool = (not expected_moves.is_empty() and _board_view != null and _board_view.get_valid_moves().is_empty())
			if _human_acted_this_phase or _status_key == "BOARD_MOVE_LOCKED" or board_missing_moves:
				needs_selection_heal = true

	if phase != _online_last_visual_phase or needs_selection_heal or (phase == TurnResolver.TurnPhase.SELECTION and (turn_num != _online_last_visual_turn or sync_act != _online_last_visual_act or sync_actor_key != _online_last_visual_actor_key)):
		_enter_online_visual_phase(phase)
	_refresh_online_hud(phase, remaining, dur)


func _enter_online_visual_phase(phase: int) -> void:
	if _hud != null:
		_hud.hide_leader_vote_bar()
	_online_last_visual_phase = phase
	var board: BoardState = _online_bridge.get_display_board()
	_online_last_visual_turn = board.current_turn if board != null else -1
	_board_view.set_board_state(board, _local_piece_id)
	_board_view.set_player_streaks(_online_bridge.get_player_streaks())
	if _board_view_3d != null:
		_board_view_3d.set_board_state(board, _local_piece_id)
		_board_view_3d.set_player_streaks(_online_bridge.get_player_streaks())
		var t_num_act: int = board.current_turn if board != null else 1
		var m_len_act: int = int(_online_bridge.get_match_settings().get("match_length", GameTypes.MatchLengthPreset.STANDARD_19))
		_board_view_3d.set_match_act(GameTypes.get_match_act(t_num_act, m_len_act))

	if phase == TurnResolver.TurnPhase.MATCH_OVER:
		_force_close_all_match_popups()
		_clear_selection_board_overlays("PHASE_MATCH_OVER")
		if not _match_over_overlay.visible:
			var snap: Dictionary = _online_bridge.get_stage_snapshot()
			var win_t: int = int(snap.get("winner_team", _online_bridge._last_winner_team))
			var fin_t: int = int(snap.get("turn", board.current_turn if board != null else _online_final_turn))
			_on_online_match_ended(win_t, _online_bridge._last_end_reason, fin_t)
			return
		_refresh_online_hud(TurnResolver.TurnPhase.MATCH_OVER, 0.0, 0.0)
		return

	if phase == TurnResolver.TurnPhase.SELECTION:
		_visual_resolution_turn = -1
		_record_turn_start_snapshot(board)
		_question_modal.close_modal()
		if _turn_reveal_card != null:
			_turn_reveal_card.close_reveal()
		_hud.hide_team_signal_toast()
		_hud.reset_signal_feedback()
		_human_has_question = false
		_human_acted_this_phase = false
		_human_voted_act2 = false
		_board_view.set_locked_target(Vector2i(-1, -1))
		_board_view.clear_team_vote_pins()
		if _board_view_3d != null:
			_board_view_3d.cancel_active_drag()
			_board_view_3d.set_locked_target(Vector2i(-1, -1))
			_board_view_3d.clear_team_vote_pins()

		var stage_snap: Dictionary = _online_bridge.get_stage_snapshot()
		var turn_num: int = board.current_turn if board != null else 1
		var m_len: int = int(_online_bridge.get_match_settings().get("match_length", GameTypes.MatchLengthPreset.STANDARD_19))
		var snap_matches_turn: bool = (not stage_snap.is_empty() and int(stage_snap.get("turn", -1)) == turn_num)
		var act: int = int(stage_snap.get("act", GameTypes.get_match_act(turn_num, m_len))) if snap_matches_turn else GameTypes.get_match_act(turn_num, m_len)
		var fallback_active_pid: String = ""
		if act == GameTypes.MatchAct.ACT_1_OPENING and board != null:
			fallback_active_pid = GameTypes.get_act1_active_piece_id_for_rosters(
				turn_num,
				board.get_team_piece_ids(GameTypes.Team.ALPHA),
				board.get_team_piece_ids(GameTypes.Team.BRAVO),
				m_len
			)
		var active_pid: String = str(stage_snap.get("active_piece_id", fallback_active_pid)) if snap_matches_turn else fallback_active_pid
		var atk_team: int = int(stage_snap.get("attacking_team", GameTypes.get_act2_attacking_team(turn_num, m_len) if act == GameTypes.MatchAct.ACT_2_TEAM_WAR else GameTypes.Team.NONE)) if snap_matches_turn else (GameTypes.get_act2_attacking_team(turn_num, m_len) if act == GameTypes.MatchAct.ACT_2_TEAM_WAR else GameTypes.Team.NONE)
		_online_last_visual_act = act
		_online_last_visual_actor_key = "%d|%s|%d" % [act, str(stage_snap.get("active_piece_id", "")), int(stage_snap.get("attacking_team", GameTypes.Team.NONE))]
		var can_local_select: bool = false

		if act == GameTypes.MatchAct.ACT_1_OPENING:
			_board_view.set_active_stage_piece(active_pid)
			_board_view.set_act2_team_selection(GameTypes.Team.NONE, _local_piece_id)
			if _board_view_3d != null:
				_board_view_3d.set_active_stage_piece(active_pid)
				_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE, _local_piece_id)
			can_local_select = (active_pid == _local_piece_id)
		elif act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
			var fallback_act2_pid: String = ""
			if board != null:
				fallback_act2_pid = GameTypes.get_act2_active_piece_id_for_rosters(
					turn_num,
					board.get_team_piece_ids(GameTypes.Team.ALPHA),
					board.get_team_piece_ids(GameTypes.Team.BRAVO),
					m_len
				)
			var active_act2_pid: String = str(stage_snap.get("active_piece_id", fallback_act2_pid)) if snap_matches_turn else fallback_act2_pid
			if active_act2_pid.is_empty():
				active_act2_pid = fallback_act2_pid
			_board_view.set_active_stage_piece(active_act2_pid)
			_board_view.set_act2_team_selection(GameTypes.Team.NONE, _local_piece_id)
			if _board_view_3d != null:
				_board_view_3d.set_active_stage_piece(active_act2_pid)
				_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE, _local_piece_id)
			can_local_select = (active_act2_pid == _local_piece_id)
		elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
			_board_view.set_active_stage_piece("")
			_board_view.set_act2_team_selection(GameTypes.Team.NONE, _local_piece_id)
			if _board_view_3d != null:
				_board_view_3d.set_active_stage_piece("")
				_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE, _local_piece_id)
			if _golden_final_panel != null:
				var scores: Dictionary = stage_snap.get("team_scores", {})
				var a_score: int = int(scores.get(GameTypes.Team.ALPHA, scores.get(str(GameTypes.Team.ALPHA), 0)))
				var b_score: int = int(scores.get(GameTypes.Team.BRAVO, scores.get(str(GameTypes.Team.BRAVO), 0)))
				var gf_cat: String = str(stage_snap.get("golden_final_category", ""))
				var r_map: Dictionary = stage_snap.get("risk_multipliers", {})
				var my_risk: int = int(r_map.get(_local_team, r_map.get(str(_local_team), 0)))
				if _golden_final_panel.visible and _golden_final_panel.get_selected_multiplier() > 0:
					_golden_final_panel.update_open_context(gf_cat, a_score, b_score, _local_team)
				else:
					_golden_final_panel.open_panel(gf_cat, a_score, b_score, _local_team)
					if my_risk > 0:
						_golden_final_panel.set_locked_multiplier(my_risk)
		else:
			_board_view.set_active_stage_piece("")
			_board_view.set_act2_team_selection(GameTypes.Team.NONE, _local_piece_id)
			if _board_view_3d != null:
				_board_view_3d.set_active_stage_piece("")
				_board_view_3d.set_act2_team_selection(GameTypes.Team.NONE, _local_piece_id)

		if act != GameTypes.MatchAct.ACT_3_GOLDEN_FINAL and _golden_final_panel != null:
			_golden_final_panel.close_panel()

		if can_local_select:
			_human_acted_this_phase = false
			_human_voted_act2 = false
			_status_key = "BOARD_SELECT_TARGET"
			var vm_on: Array[Vector2i] = MoveRules.get_valid_moves(board, _local_piece_id)
			_board_view.set_valid_moves(vm_on)
			_board_view.set_interactive(true)
			if _board_view_3d != null:
				_board_view_3d.set_interactive(true)
				_board_view_3d.set_valid_moves(vm_on)
		elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
			_human_acted_this_phase = false
			_status_key = "ACT_3_GOLDEN_FINAL"
			_board_view.clear_valid_moves()
			_board_view.set_interactive(false)
			if _board_view_3d != null:
				_board_view_3d.clear_valid_moves()
				_board_view_3d.set_interactive(false)
		else:
			_human_acted_this_phase = true
			_status_key = "STAGE_WAIT_OPPONENT_TEAM" if (act == GameTypes.MatchAct.ACT_2_TEAM_WAR and atk_team != _local_team) else "STAGE_WAIT_TURN"
			_board_view.clear_valid_moves()
			_board_view.set_interactive(false)
			if _board_view_3d != null:
				_board_view_3d.clear_valid_moves()
				_board_view_3d.set_interactive(false)
	elif phase == TurnResolver.TurnPhase.AUCTION:
		if _golden_final_panel != null:
			_golden_final_panel.close_panel()
		if _promotion_panel != null:
			_promotion_panel.close_panel()
		_board_view.set_interactive(false)
		_clear_selection_board_overlays("PHASE_AUCTION")
		var auc_snap: Dictionary = _online_bridge.get_stage_snapshot().get("auction_state", {})
		var raw_c: Array = auc_snap.get("target_coord", [-1, -1])
		var coord_txt: String = _coord_to_algebraic(Vector2i(int(raw_c[0]), int(raw_c[1]))) if raw_c.size() >= 2 else "?"
		var scores: Dictionary = _online_bridge.get_stage_snapshot().get("team_scores", {})
		var my_pts: int = int(scores.get(_local_team, scores.get(str(_local_team), 0)))
		var sub_map: Dictionary = auc_snap.get("submitted", {})
		var already_sub: bool = bool(sub_map.get(_local_team, sub_map.get(str(_local_team), false)))
		_human_acted_this_phase = already_sub
		if _auction_panel != null:
			_auction_panel.open_panel(coord_txt, my_pts, already_sub)
		_play_sfx("play_auction_start")
	elif phase == TurnResolver.TurnPhase.PROMOTION:
		if _auction_panel != null:
			_auction_panel.close_panel()
		_clear_selection_board_overlays("PHASE_PROMOTION")
		var prom_info: Dictionary = _online_bridge.get_stage_snapshot().get("pending_promotion", {})
		var is_my_promo: bool = str(prom_info.get("piece_id", "")) == _local_piece_id
		_human_acted_this_phase = not is_my_promo
		if _promotion_panel != null:
			_promotion_panel.open_panel(is_my_promo)
	elif phase == TurnResolver.TurnPhase.QUESTION or phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		if _golden_final_panel != null:
			_golden_final_panel.close_panel()
		if _auction_panel != null:
			_auction_panel.close_panel()
		if _promotion_panel != null:
			_promotion_panel.close_panel()
		_clear_selection_board_overlays("PHASE_FINAL_QUESTION" if phase == TurnResolver.TurnPhase.FINAL_QUESTION else "PHASE_QUESTION")
	elif phase == TurnResolver.TurnPhase.RESOLUTION:
		if _golden_final_panel != null:
			_golden_final_panel.close_panel()
		_question_modal.close_modal()
		_clear_selection_board_overlays("PHASE_RESOLUTION")

	_refresh_online_hud(phase, _online_bridge.get_phase_time_remaining(), _online_bridge.get_phase_duration())


func _on_online_question_received(payload: Dictionary, is_final: bool, can_bishop_support: bool) -> void:
	if not _is_online_match:
		return
	if _golden_final_panel != null:
		_golden_final_panel.close_panel()
	if not payload.is_empty() and _visual_resolution_remaining > 0.0:
		_visual_resolution_remaining = 0.0
		if _turn_reveal_card != null:
			_turn_reveal_card.close_reveal()
	_board_view.clear_valid_moves()
	_board_view.set_interactive(false)
	if _board_view_3d != null:
		_board_view_3d.clear_valid_moves()
		_board_view_3d.set_interactive(false)
	if payload.is_empty():
		_human_has_question = false
		_human_acted_this_phase = true
		_status_key = "BOARD_NO_QUESTION"
		_question_modal.close_modal()
	else:
		_human_has_question = true
		_human_acted_this_phase = false
		_status_key = "PHASE_FINAL_QUESTION" if is_final else "PHASE_QUESTION"
		var auc_summary: Dictionary = {}
		if not is_final:
			var raw_auc: Variant = payload.get("auction_summary", _online_bridge.get_last_auction_summary())
			if typeof(raw_auc) == TYPE_DICTIONARY:
				auc_summary = (raw_auc as Dictionary).duplicate(true)
		_sync_question_modal_joker_state(is_final)
		_fair_play_guard.configure_match_mode(true, _online_bridge != null and _online_bridge.has_human_opponent())
		_fair_play_guard.begin_question()
		_question_modal.open_question(payload, is_final, can_bishop_support, auc_summary)
		_play_sfx("play_question_open")
	_refresh_online_hud(_online_bridge.get_current_phase(), _online_bridge.get_phase_time_remaining(), _online_bridge.get_phase_duration())


func _on_online_bishop_support_applied(_bishop_id: String, ally_piece_id: String, eliminated_indices: Array) -> void:
	if not _is_online_match:
		return
	if ally_piece_id == _local_piece_id:
		_status_key = "BOARD_BISHOP_APPLIED"
		_question_modal.apply_bishop_elimination(eliminated_indices)


func _on_online_action_acknowledged(action_type: String, accepted: bool, _reason: String, target_coord: Vector2i) -> void:
	if not _is_online_match or not accepted:
		return
	if action_type == "knight_shield_pierce":
		_play_sfx("play_tile_select")
		_hud.show_info_toast(TranslationServer.translate("ABILITY_SHIELD_PIERCE_TOAST"))
		var b_knight: BoardState = _online_bridge.get_display_board()
		if b_knight != null and _board_view != null and not _human_acted_this_phase:
			_board_view.set_valid_moves(MoveRules.get_valid_moves(b_knight, _local_piece_id))
		_refresh_online_hud(_online_bridge.get_current_phase(), _online_bridge.get_phase_time_remaining(), _online_bridge.get_phase_duration())
		return
	if action_type == "queen_critical_pressure":
		_play_sfx("play_tile_select")
		_hud.show_info_toast(TranslationServer.translate("ABILITY_CRITICAL_PRESSURE_TOAST"))
		_refresh_online_hud(_online_bridge.get_current_phase(), _online_bridge.get_phase_time_remaining(), _online_bridge.get_phase_duration())
		return
	if action_type in ["move", "castle", "pass", "team_vote"]:
		if _online_bridge.get_current_phase() != TurnResolver.TurnPhase.SELECTION or _visual_resolution_remaining > 0.0:
			return
	_human_acted_this_phase = true
	if action_type == "move":
		_status_key = "BOARD_MOVE_LOCKED"
		_board_view.set_locked_target(target_coord)
		_board_view.set_valid_moves([])
		if _board_view_3d != null:
			_board_view_3d.set_locked_target(target_coord)
			_board_view_3d.set_valid_moves([])
	elif action_type == "castle":
		_status_key = "BOARD_CASTLE_LOCKED"
		_board_view.set_locked_target(Vector2i(-1, -1))
		_board_view.set_valid_moves([])
		if _board_view_3d != null:
			_board_view_3d.set_locked_target(Vector2i(-1, -1))
			_board_view_3d.clear_valid_moves()
			_board_view_3d.set_interactive(false)
	elif action_type == "pass":
		_status_key = "BOARD_PASS_LOCKED"
		_board_view.set_locked_target(Vector2i(-1, -1))
		_board_view.set_valid_moves([])
		if _board_view_3d != null:
			_board_view_3d.set_locked_target(Vector2i(-1, -1))
			_board_view_3d.clear_valid_moves()
			_board_view_3d.set_interactive(false)
	elif action_type == "team_vote":
		_human_voted_act2 = true
		var snap_tv: Dictionary = _online_bridge.get_stage_snapshot()
		var t_sizes: Dictionary = snap_tv.get("team_sizes", {})
		var my_sz: int = int(t_sizes.get(_local_team, t_sizes.get(str(_local_team), GameTypes.TEAM_SIZE)))
		var is_locked_tv: bool = not (snap_tv.get("locked_action", {}) as Dictionary).is_empty()
		if my_sz <= 1 or is_locked_tv:
			_status_key = "BOARD_MOVE_LOCKED"
			_board_view.set_valid_moves([])
			if _board_view_3d != null:
				_board_view_3d.set_valid_moves([])
		else:
			_human_acted_this_phase = false
			_status_key = "BOARD_ACT2_VOTE_READY"
		_board_view.set_locked_target(target_coord)
		if _board_view_3d != null:
			_board_view_3d.set_locked_target(target_coord)
	_play_sfx("play_tile_select")
	_refresh_online_hud(_online_bridge.get_current_phase(), _online_bridge.get_phase_time_remaining(), _online_bridge.get_phase_duration())


func _on_online_turn_resolution(summary: Dictionary, next_phase: int) -> void:
	if not _is_online_match:
		return
	_question_modal.close_modal()
	if _golden_final_panel != null:
		_golden_final_panel.close_panel()
	_clear_selection_board_overlays("PHASE_RESOLUTION")
	_board_view.set_board_state(_online_bridge.get_display_board(), _local_piece_id)
	_board_view.set_player_streaks(_online_bridge.get_player_streaks())

	var feedback: Dictionary = _build_resolution_feedback(summary)
	_board_view.set_resolution_highlights(feedback["highlights"])
	_board_view.set_player_streaks(_online_bridge.get_player_streaks())
	if _board_view_3d != null:
		_board_view_3d.set_board_state(_online_bridge.get_display_board(), _local_piece_id)
		_board_view_3d.set_player_streaks(_online_bridge.get_player_streaks())
		_board_view_3d.set_resolution_highlights(feedback["highlights"])
	var resolved_turn_on: int = int(summary.get("resolved_turn", summary.get("turn", _online_bridge.get_display_board().current_turn)))
	_visual_resolution_turn = resolved_turn_on
	_hud.show_resolution_summary(feedback["summary_items"])
	_hud.append_match_feed_turn(resolved_turn_on, feedback["summary_items"])
	if int(summary.get("bid_seized", 0)) > 0:
		var seize_team: int = int(summary.get("bid_seized_by_team", GameTypes.Team.NONE))
		var s_name: String = TranslationServer.translate("TEAM_ALPHA" if seize_team == GameTypes.Team.ALPHA else "TEAM_BRAVO")
		_hud.show_info_toast(TranslationServer.translate("AUCTION_BID_SEIZED_FMT") % [s_name, int(summary.get("bid_seized", 0))])
	_board_view.refresh_view()
	_play_resolution_sfx(summary)
	_trigger_resolution_juice(summary)

	if _online_bridge.get_current_phase() == TurnResolver.TurnPhase.MATCH_OVER:
		_visual_resolution_remaining = 0.0
		_post_resolution_phase = TurnResolver.TurnPhase.IDLE
		return

	var reveal_data: Dictionary = summary.get("reveal_data", {})
	if not str(reveal_data.get("question_id", "")).is_empty() and _turn_reveal_card != null:
		var seats_meta: Dictionary = _online_bridge.get_seats_metadata()
		_turn_reveal_card.open_reveal(reveal_data, _get_review_question_bank(), seats_meta, _local_piece_id, false)
		_visual_resolution_remaining = GameTypes.REVEAL_CARD_DURATION_SECONDS
	else:
		_visual_resolution_remaining = float(GameTypes.RESOLUTION_PHASE_SECONDS)
	_post_resolution_phase = next_phase
	_refresh_online_hud(TurnResolver.TurnPhase.RESOLUTION, _visual_resolution_remaining, _visual_resolution_remaining)


func _on_online_match_ended(winner_team: int, reason: String, final_turn: int) -> void:
	if not _is_online_match:
		return
	_online_final_turn = final_turn
	_match_over_reason = reason
	_online_last_visual_phase = TurnResolver.TurnPhase.MATCH_OVER
	_visual_resolution_remaining = 0.0
	_post_resolution_phase = TurnResolver.TurnPhase.IDLE
	_force_close_all_match_popups()
	_clear_selection_board_overlays("PHASE_MATCH_OVER")
	_board_view.set_board_state(_online_bridge.get_display_board(), _local_piece_id)
	_reset_match_over_review_state(false)
	_fair_play_guard.end_question()
	_update_match_over_texts(winner_team)
	_update_match_over_card_width()
	_refresh_match_over_online_controls()
	_match_over_overlay.visible = true
	UiStyle.animate_modal_open(_match_over_card, 0.18)
	if _stats_scroll != null:
		_stats_scroll.scroll_vertical = 0
		_stats_scroll.call_deferred("set", "scroll_vertical", 0)
	_refresh_online_hud(TurnResolver.TurnPhase.MATCH_OVER, 0.0, 0.0)
	_play_sfx("play_victory" if winner_team == _local_team else "play_defeat")


func _refresh_match_over_online_controls() -> void:
	if not _is_online_match:
		_play_again_button.visible = true
		_play_again_button.disabled = false
		if _return_lobby_button != null:
			_return_lobby_button.visible = false
		if _match_over_waiting_label != null:
			_match_over_waiting_label.visible = false
		return

	var can_rematch: bool = _network_manager != null and _network_manager.can_local_start_match()
	_play_again_button.visible = can_rematch
	_play_again_button.disabled = not can_rematch
	if _return_lobby_button != null:
		_return_lobby_button.visible = can_rematch
		_return_lobby_button.disabled = not can_rematch
	if _match_over_waiting_label != null:
		_match_over_waiting_label.text = TranslationServer.translate("MATCH_OVER_WAITING_HOST")
		_match_over_waiting_label.visible = not can_rematch


func _on_network_lobby_state_changed(_snapshot: Dictionary) -> void:
	if _is_online_match and _match_over_overlay != null and _match_over_overlay.visible:
		_refresh_match_over_online_controls()


func _on_play_again_pressed() -> void:
	if _is_online_match:
		_online_bridge.request_rematch()
		return
	_start_new_match(_selected_human_role)


func _on_return_lobby_pressed() -> void:
	if _is_online_match:
		_online_bridge.request_return_to_lobby()


func _on_online_returned_to_lobby() -> void:
	_is_online_match = false
	_visual_resolution_remaining = 0.0
	_question_modal.close_modal()
	if _turn_reveal_card != null:
		_turn_reveal_card.close_reveal()
	if _golden_final_panel != null:
		_golden_final_panel.close_panel()
	if _surrender_confirm_overlay != null:
		_surrender_confirm_overlay.visible = false
	_match_over_overlay.visible = false
	_hud.set_online_mode(false)
	_hud.hide_leader_vote_bar()
	_online_lobby_view.show_connected_room()
	_show_screen(ScreenState.ONLINE_LOBBY)


func _on_network_connection_lost(_reason_key: String) -> void:
	if _is_online_match:
		_is_online_match = false
		_online_bridge.stop_match()
		_hud.set_online_mode(false)
		_show_screen(ScreenState.ONLINE_LOBBY)


func _refresh_online_hud(phase: int, time_remaining: float, phase_duration: float) -> void:
	var board: BoardState = _online_bridge.get_display_board()
	if board == null:
		return
	var alpha_king: BoardTile = board.get_king_tile(GameTypes.Team.ALPHA)
	var bravo_king: BoardTile = board.get_king_tile(GameTypes.Team.BRAVO)
	var my_piece: BoardState.PieceState = board.get_piece(_local_piece_id)

	var alpha_hp: int = alpha_king.king_hp if alpha_king != null else 0
	var bravo_hp: int = bravo_king.king_hp if bravo_king != null else 0
	var my_role: int = my_piece.role if my_piece != null else GameTypes.PieceRole.KNIGHT
	var can_castle: bool = _online_bridge.can_local_castle()
	var castle_used: bool = board.has_used_castling(_local_team)
	var can_bishop: bool = _online_bridge.can_local_bishop_support()
	var bishop_cd: int = _online_bridge.get_local_bishop_cooldown()

	var display_turn_on: int = _visual_resolution_turn if (phase == TurnResolver.TurnPhase.RESOLUTION and _visual_resolution_turn > 0) else board.current_turn
	_hud.update_hud(
		display_turn_on,
		phase,
		time_remaining,
		phase_duration,
		alpha_hp,
		bravo_hp,
		my_role,
		can_castle,
		castle_used,
		can_bishop,
		bishop_cd,
		_status_key,
		_local_team
	)
	_hud.update_ability_buttons(
		_online_bridge.can_local_knight_shield_pierce(),
		_online_bridge.is_local_knight_shield_pierce_active(),
		_online_bridge.get_local_knight_cooldown(),
		_online_bridge.can_local_queen_critical_pressure(),
		_online_bridge.is_local_queen_critical_pressure_active(),
		_online_bridge.get_local_queen_cooldown()
	)
	var stage_snap: Dictionary = _online_bridge.get_stage_snapshot()
	if not stage_snap.is_empty():
		if phase == TurnResolver.TurnPhase.RESOLUTION and _visual_resolution_turn > 0:
			var m_len_on: int = int(_online_bridge.get_match_settings().get("match_length", GameTypes.MatchLengthPreset.STANDARD_19))
			stage_snap["turn"] = _visual_resolution_turn
			stage_snap["act"] = GameTypes.get_match_act(_visual_resolution_turn, m_len_on)
		stage_snap["local_piece_id"] = _local_piece_id
		stage_snap["local_team"] = _local_team
		stage_snap["human_has_voted"] = _human_voted_act2
		stage_snap["human_lock_confirmed"] = _human_acted_this_phase
		if not stage_snap.has("series_wins"):
			stage_snap["series_wins"] = _online_bridge.get_series_wins()
		_hud.update_stage_hud(stage_snap)
	var joker_cd_on: int = _online_bridge.get_local_joker_cooldown()
	var streaks_on: Dictionary = _online_bridge.get_player_streaks()
	_hud.update_joker_and_streak_hud(my_role, joker_cd_on, false, int(streaks_on.get(_local_piece_id, 0)))
	var tt_all: Dictionary = stage_snap.get("tactical_tools", {}) as Dictionary
	if tt_all.has(_local_piece_id):
		_hud.update_tactical_tools(tt_all[_local_piece_id] as Dictionary)
	_update_momentum_bar(board, stage_snap.get("team_scores", {}), streaks_on)


func _open_rules_modal() -> void:
	if _rules_modal != null:
		_rules_modal.open_modal(0)


func _on_view_mode_toggle_requested() -> void:
	set_board_3d_mode(not _is_3d_board_mode)
	_play_sfx("play_tile_select")


func _on_theme_cycle_requested() -> void:
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_method("cycle_theme"):
		theme_mgr.call("cycle_theme")
	_play_sfx("play_tile_select")


func set_board_3d_mode(enabled: bool) -> void:
	_is_3d_board_mode = enabled
	if _board_view_3d != null:
		_board_view_3d.visible = enabled
	if _board_view != null:
		_board_view.visible = not enabled
	if _hud != null:
		_hud.set_view_3d_visual(enabled)
	if enabled and _board_view_3d != null and _board_view != null:
		_sync_board_3d_state()


func is_board_3d_mode() -> bool:
	return _is_3d_board_mode


func _sync_board_3d_state() -> void:
	if _board_view_3d == null or _board_view == null:
		return
	if _board_view._board != null:
		_board_view_3d.set_board_state(_board_view._board, _board_view._human_piece_id)
	_board_view_3d.set_perspective_flipped(_board_view.is_perspective_flipped())
	_board_view_3d.set_player_streaks(_board_view._player_streaks)
	_board_view_3d.set_active_stage_piece(_board_view._active_stage_piece_id)
	_board_view_3d.set_act2_team_selection(_board_view._selectable_team, _board_view._selected_piece_id)
	_board_view_3d.set_locked_target(_board_view._locked_target)
	_board_view_3d.set_interactive(_board_view._interactive)
	_board_view_3d.set_valid_moves(_board_view.get_valid_moves())
	_board_view_3d.set_resolution_highlights(_board_view._resolution_highlights)


func _get_active_series_wins(stats_dict: Dictionary = {}) -> Dictionary:
	if _is_online_match:
		var raw_s: Variant = stats_dict.get("series_wins", _online_bridge.get_series_wins())
		if typeof(raw_s) == TYPE_DICTIONARY:
			var d: Dictionary = raw_s as Dictionary
			return {
				GameTypes.Team.ALPHA: int(d.get(GameTypes.Team.ALPHA, d.get(str(GameTypes.Team.ALPHA), 0))),
				GameTypes.Team.BRAVO: int(d.get(GameTypes.Team.BRAVO, d.get(str(GameTypes.Team.BRAVO), 0))),
			}
		return _online_bridge.get_series_wins()
	return _local_series_wins.duplicate(true)


func get_series_score_text() -> String:
	return _series_score_label.text if _series_score_label != null else ""


func get_match_over_share_text() -> String:
	var board: BoardState = _online_bridge.get_display_board() if _is_online_match else _match_manager.get_board()
	var a_hp: int = 0
	var b_hp: int = 0
	if board != null:
		var ak: BoardTile = board.get_king_tile(GameTypes.Team.ALPHA)
		var bk: BoardTile = board.get_king_tile(GameTypes.Team.BRAVO)
		a_hp = ak.king_hp if ak != null else 0
		b_hp = bk.king_hp if bk != null else 0
	var a_score: int = 0
	var b_score: int = 0
	if _is_online_match:
		var snap: Dictionary = _online_bridge.get_stage_snapshot()
		var scores: Dictionary = snap.get("team_scores", {})
		a_score = int(scores.get(GameTypes.Team.ALPHA, scores.get(str(GameTypes.Team.ALPHA), 0)))
		b_score = int(scores.get(GameTypes.Team.BRAVO, scores.get(str(GameTypes.Team.BRAVO), 0)))
	elif _match_manager != null:
		a_score = _match_manager.get_team_score(GameTypes.Team.ALPHA)
		b_score = _match_manager.get_team_score(GameTypes.Team.BRAVO)
	var mvp_txt: String = _mvp_label.text if (_mvp_panel != null and _mvp_panel.visible and _mvp_label != null) else ""
	var tp_txt: String = get_turning_point_text().replace("\n", " - ")
	var s_wins: Dictionary = _get_active_series_wins(_cached_match_over_stats)
	return build_match_share_summary(
		_match_over_winner_team,
		a_score,
		b_score,
		a_hp,
		b_hp,
		mvp_txt,
		tp_txt,
		s_wins
	)


static func build_match_share_summary(
	winner_team: int,
	alpha_score: int,
	bravo_score: int,
	alpha_king_hp: int,
	bravo_king_hp: int,
	mvp_text: String,
	turning_point_text: String,
	series_wins: Dictionary = {},
	share_url: String = OnlineLobbyView.DEFAULT_WEB_INVITE_BASE_URL
) -> String:
	var lines: Array[String] = []
	var title: String = TranslationServer.translate("GAME_TITLE")
	var win_str: String = TranslationServer.translate("GAME_WIN_ALPHA" if winner_team == GameTypes.Team.ALPHA else "GAME_WIN_BRAVO")
	lines.append("%s — %s" % [title, win_str])
	lines.append(TranslationServer.translate("SHARE_SCORE_LINE_FMT") % [alpha_score, bravo_score, alpha_king_hp, bravo_king_hp])
	if not mvp_text.strip_edges().is_empty():
		lines.append(mvp_text.strip_edges())
	if not turning_point_text.strip_edges().is_empty():
		lines.append(turning_point_text.strip_edges())
	var a_w: int = int(series_wins.get(GameTypes.Team.ALPHA, series_wins.get(str(GameTypes.Team.ALPHA), 0)))
	var b_w: int = int(series_wins.get(GameTypes.Team.BRAVO, series_wins.get(str(GameTypes.Team.BRAVO), 0)))
	if (a_w + b_w) > 0:
		lines.append(TranslationServer.translate("MATCH_OVER_SERIES_FMT") % [a_w, b_w])
	if not share_url.strip_edges().is_empty():
		lines.append(TranslationServer.translate("SHARE_PLAY_LINK_FMT") % share_url.strip_edges())
	return "\n".join(lines)


func _on_share_result_pressed() -> void:
	var text: String = get_match_over_share_text()
	if OS.has_feature("web"):
		JavaScriptBridge.eval(
			"(function(t){try{if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(t);}}catch(e){}})(%s)" % JSON.stringify(text),
			true
		)
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(text)
	_share_copied_feedback_remaining = 1.5
	if _share_result_button != null:
		_share_result_button.text = TranslationServer.translate("LOBBY_BTN_COPIED")


func _build_fallback_match_over_stats(winner_team: int, turn_count: int) -> Dictionary:
	var board_ref: BoardState = _online_bridge.get_display_board() if _is_online_match else _match_manager.get_board()
	if board_ref != null and board_ref.get_all_piece_ids().is_empty():
		board_ref = null
	var seats_meta: Dictionary = _online_bridge.get_seats_metadata() if _is_online_match else {}
	var fb := MatchStats.new()
	fb.reset(board_ref, seats_meta)
	fb.finalize_match(winner_team, _match_over_reason, maxi(1, turn_count))
	var out: Dictionary = fb.to_dict()
	out["series_wins"] = _get_active_series_wins(out)
	return out


func _update_momentum_bar(board: BoardState, scores: Dictionary, streaks: Dictionary) -> void:
	if _momentum_bar == null or board == null:
		return
	var a_score: int = int(scores.get(GameTypes.Team.ALPHA, scores.get(str(GameTypes.Team.ALPHA), 0)))
	var b_score: int = int(scores.get(GameTypes.Team.BRAVO, scores.get(str(GameTypes.Team.BRAVO), 0)))
	var a_king: BoardTile = board.get_king_tile(GameTypes.Team.ALPHA)
	var b_king: BoardTile = board.get_king_tile(GameTypes.Team.BRAVO)
	var a_hp: int = a_king.king_hp if a_king != null else GameTypes.KING_INITIAL_HP
	var b_hp: int = b_king.king_hp if b_king != null else GameTypes.KING_INITIAL_HP
	var a_tiles: int = 0
	var b_tiles: int = 0
	for y in range(GameTypes.BOARD_HEIGHT):
		for x in range(GameTypes.BOARD_WIDTH):
			var t: BoardTile = board.get_tile(Vector2i(x, y))
			if t == null:
				continue
			if t.owner_team == GameTypes.Team.ALPHA:
				a_tiles += 1
			elif t.owner_team == GameTypes.Team.BRAVO:
				b_tiles += 1
	var a_streak: int = 0
	var b_streak: int = 0
	for pid_v: Variant in streaks.keys():
		var s_val: int = int(streaks[pid_v])
		if str(pid_v).begins_with("alpha"):
			a_streak = maxi(a_streak, s_val)
		elif str(pid_v).begins_with("bravo"):
			b_streak = maxi(b_streak, s_val)
	var ratio: float = MomentumBar.compute_alpha_ratio(a_score, b_score, a_hp, b_hp, a_tiles, b_tiles, a_streak, b_streak)
	_momentum_bar.set_momentum(ratio, true)


func _trigger_resolution_juice(summary: Dictionary) -> void:
	var events: Array = summary.get("events", [])
	for ev_v: Variant in events:
		if typeof(ev_v) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = ev_v as Dictionary
		if str(ev.get("type", "")) == "move_succeeded":
			var mr: Dictionary = ev.get("move_result", {})
			if bool(mr.get("captured_tile", false)) and _board_view_3d != null:
				var tc: Variant = ev.get("target_coord", Vector2i(-1, -1))
				if typeof(tc) == TYPE_VECTOR2I:
					_board_view_3d.trigger_tile_capture_sparkle(tc, int(ev.get("team", GameTypes.Team.NONE)))
	var reveal_data: Dictionary = summary.get("reveal_data", {})
	var seats: Dictionary = reveal_data.get("seats", {}) as Dictionary
	var my_pid: String = _local_piece_id if _is_online_match else HUMAN_PIECE_ID
	if seats.has(my_pid):
		var me: Dictionary = seats[my_pid] as Dictionary
		if bool(me.get("is_correct", false)):
			var pts: int = 12 if bool(me.get("speed_bonus", false)) else 10
			_spawn_floating_points(pts, true)


func _spawn_floating_points(points: int, is_positive: bool = true) -> void:
	if not is_inside_tree() or _board_stage == null:
		return
	var lbl := Label.new()
	lbl.text = ("%+d" % points) if is_positive else ("%d" % points)
	lbl.add_theme_font_size_override("font_size", 28)
	lbl.add_theme_color_override("font_color", Color("#F2CF78") if is_positive else UiStyle.DANGER)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.apply_display_font(lbl, false)
	var start_pos := Vector2(maxf(40.0, _board_stage.size.x * 0.5 - 24.0), maxf(60.0, _board_stage.size.y * 0.42))
	lbl.position = start_pos
	_board_stage.add_child(lbl)
	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "position:y", start_pos.y - 44.0, 0.85)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.85)
	tw.chain().tween_callback(lbl.queue_free)


func _on_tactical_tool_requested(slot_idx: int) -> void:
	if _is_online_match:
		_online_bridge.request_tactical_tool(slot_idx)
		return
	var res: Dictionary = _match_manager.use_tactical_tool(HUMAN_PIECE_ID, slot_idx)
	if bool(res.get("ok", false)):
		_apply_tactical_tool_feedback(res)
		var remaining: float = _match_manager.turn_resolver.phase_time_remaining
		var dur: float = _match_manager.get_phase_duration(_match_manager.get_phase())
		_refresh_hud(_match_manager.get_phase(), remaining, dur)


func _on_online_tactical_tool_applied(piece_id: String, result: Dictionary) -> void:
	if piece_id != _local_piece_id:
		return
	_apply_tactical_tool_feedback(result)


func _apply_tactical_tool_feedback(res: Dictionary) -> void:
	var eff: String = str(res.get("effect", res.get("tool_id", "")))
	if res.has("eliminated_indices") and _question_modal != null and _question_modal.visible:
		_question_modal.apply_bishop_elimination(res["eliminated_indices"])
	elif res.has("hint_square") and _question_modal != null and _question_modal.visible:
		_question_modal.apply_bishop_chess_hint(str(res["hint_square"]))
	elif res.has("hint_range") and _question_modal != null and _question_modal.visible:
		_question_modal.apply_bishop_numeric_range(res["hint_range"])
	elif res.has("new_question") and _question_modal != null and _question_modal.visible:
		_question_modal.replace_question_payload(res["new_question"])
	elif eff == "pawn_double_answer" and _question_modal != null and _question_modal.visible:
		_question_modal.set_double_answer_active(true)
	elif eff == "rook_time_shield" and _question_modal != null and _question_modal.visible:
		_question_modal.set_rook_time_shield_active(true)
	elif eff == "queen_gambit" and _question_modal != null and _question_modal.visible:
		_question_modal.set_queen_gambit_active(true)
	_play_sfx("play_shield_gain")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_handle_fair_play_focus_loss()


func is_fair_play_strict_mode() -> bool:
	return _is_online_match and _online_bridge != null and _online_bridge.has_human_opponent()


func _handle_fair_play_focus_loss() -> void:
	if _screen_state != ScreenState.IN_MATCH or _fair_play_guard == null:
		return
	if not is_fair_play_strict_mode():
		return
	_fair_play_guard.configure_match_mode(true, true)
	var res: Dictionary = _fair_play_guard.on_focus_lost()
	if not bool(res.get("triggered", false)):
		return
	var msg_key: String = str(res.get("message_key", "FAIR_PLAY_WARN_1"))
	var msg_text: String = TranslationServer.translate(msg_key)
	if msg_text == msg_key:
		msg_text = "Fair Play: Focus lost during question."
	if bool(res.get("answer_invalidated", false)):
		if _question_modal != null and _question_modal.visible:
			_question_modal.lock_for_fair_play(msg_text)
		var fp_flags: Dictionary = _fair_play_guard.get_fair_play_flags()
		if _is_online_match:
			_online_bridge.request_answer(null, 99999, fp_flags)
			_human_acted_this_phase = true
		else:
			var sub_res: Dictionary = _match_manager.submit_answer(HUMAN_PIECE_ID, null, 99999, fp_flags)
			if bool(sub_res.get("accepted", false)):
				_human_acted_this_phase = true
		if _hud != null:
			_hud.show_info_toast(msg_text)
			var feed_note: String = TranslationServer.translate("FAIR_PLAY_FEED_NOTE")
			if feed_note == "FAIR_PLAY_FEED_NOTE":
				feed_note = "Fair Play: Window changed during question"
			var t_num: int = _match_manager.get_board().current_turn if not _is_online_match else (_online_bridge.get_display_board().current_turn if _online_bridge.get_display_board() != null else 1)
			_hud.append_match_feed_turn(t_num, [], feed_note)
	else:
		if _question_modal != null and _question_modal.visible:
			_question_modal.set_fair_play_notice(msg_text)
		if _hud != null:
			_hud.show_info_toast(msg_text)


func _is_text_input_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focus_owner := vp.gui_get_focus_owner()
	return (focus_owner is LineEdit) or (focus_owner is TextEdit)


func _input(event: InputEvent) -> void:
	if _screen_state != ScreenState.IN_MATCH:
		return
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo or key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	if _is_text_input_focused():
		return

	if _turn_reveal_card != null and _turn_reveal_card.visible:
		if key_ev.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			_on_reveal_continue_requested()
			get_viewport().set_input_as_handled()
		return

	if _question_modal != null and _question_modal.visible:
		match key_ev.keycode:
			KEY_1, KEY_A:
				if _question_modal.trigger_mc_hotkey(0):
					get_viewport().set_input_as_handled()
			KEY_2, KEY_B:
				if _question_modal.trigger_mc_hotkey(1):
					get_viewport().set_input_as_handled()
			KEY_3, KEY_C:
				if _question_modal.trigger_mc_hotkey(2):
					get_viewport().set_input_as_handled()
			KEY_4, KEY_D:
				if _question_modal.trigger_mc_hotkey(3):
					get_viewport().set_input_as_handled()
			KEY_Q:
				_on_tactical_tool_requested(0)
				get_viewport().set_input_as_handled()
			KEY_W:
				_on_tactical_tool_requested(1)
				get_viewport().set_input_as_handled()
			KEY_E:
				_on_tactical_tool_requested(2)
				get_viewport().set_input_as_handled()
		return

	match key_ev.keycode:
		KEY_Q:
			_on_tactical_tool_requested(0)
			get_viewport().set_input_as_handled()
		KEY_W:
			_on_tactical_tool_requested(1)
			get_viewport().set_input_as_handled()
		KEY_E:
			_on_tactical_tool_requested(2)
			get_viewport().set_input_as_handled()
