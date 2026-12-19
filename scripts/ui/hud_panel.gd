class_name HudPanel
extends RefCounted
## Pure GDScript HUD builder and updater for Chess Conquest 3v3 (1080x1920 portrait).
## Builds separate Top HUD and Bottom HUD PanelContainers for clean 3-zone layout.

signal castle_requested
signal bishop_support_requested
signal pass_requested
signal language_cycle_requested
signal menu_requested
signal restart_requested
signal mute_toggle_requested

const GameTypes = preload("res://scripts/core/game_types.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")

var _top_panel: PanelContainer
var _bottom_panel: PanelContainer

var _turn_label: Label
var _sudden_death_label: Label
var _mute_button: Button
var _mute_icon: ChessPieceIcons.SpeakerIconControl
var _is_muted: bool = false
var _lang_button: Button
var _restart_button: Button
var _menu_button: Button
var _phase_label: Label
var _timer_label: Label
var _timer_bar: ProgressBar
var _alpha_hp_label: Label
var _alpha_hp_bar: ProgressBar
var _bravo_hp_label: Label
var _bravo_hp_bar: ProgressBar

var _role_label: Label
var _status_label: Label
var _castle_button: Button
var _bishop_button: Button
var _pass_button: Button

var _resolution_banner: PanelContainer
var _resolution_title_label: Label
var _resolution_summary_label: Label
var _resolution_items: Array[Dictionary] = []

var _last_turn: int = 1
var _last_phase: int = TurnResolver.TurnPhase.IDLE
var _last_time_remaining: float = 0.0
var _last_phase_duration: float = 7.0
var _last_alpha_hp: int = GameTypes.KING_INITIAL_HP
var _last_bravo_hp: int = GameTypes.KING_INITIAL_HP
var _last_human_role: int = GameTypes.PieceRole.KNIGHT
var _last_human_team: int = GameTypes.Team.ALPHA
var _last_can_castle: bool = false
var _last_castle_used: bool = false
var _last_can_bishop: bool = false
var _last_bishop_cd: int = 0
var _last_status_key: String = "BOARD_SELECT_TARGET"


func bind_locale_manager(owner_node: Node) -> void:
	var locale_mgr: Node = owner_node.get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		if not locale_mgr.is_connected("locale_changed", Callable(self, "_on_locale_changed")):
			locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))
	_refresh_localized_texts()


func bind_sfx_manager(owner_node: Node) -> void:
	var sfx_mgr: Node = owner_node.get_node_or_null("/root/SfxManager")
	if sfx_mgr != null:
		if sfx_mgr.has_signal("mute_changed") and not sfx_mgr.is_connected("mute_changed", Callable(self, "set_muted_visual")):
			sfx_mgr.connect("mute_changed", Callable(self, "set_muted_visual"))
		if sfx_mgr.has_method("is_muted"):
			set_muted_visual(bool(sfx_mgr.call("is_muted")))


func set_muted_visual(muted: bool) -> void:
	_is_muted = muted
	if _mute_icon != null:
		_mute_icon.set_muted(muted)
	if _mute_button != null:
		_mute_button.tooltip_text = TranslationServer.translate("UI_BTN_SOUND_OFF" if muted else "UI_BTN_SOUND_ON")


func create_top_panel() -> PanelContainer:
	_top_panel = PanelContainer.new()
	_top_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var top_style := StyleBoxFlat.new()
	top_style.bg_color = Color(0.11, 0.13, 0.17, 0.96)
	top_style.border_color = Color(0.24, 0.28, 0.36, 1.0)
	top_style.set_border_width_all(2)
	top_style.set_corner_radius_all(14)
	top_style.content_margin_left = 20
	top_style.content_margin_right = 20
	top_style.content_margin_top = 16
	top_style.content_margin_bottom = 16
	_top_panel.add_theme_stylebox_override("panel", top_style)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 10)
	_top_panel.add_child(top_vbox)

	# Row 1: Turn, Sudden Death, Language Switcher
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	top_vbox.add_child(header_row)

	_turn_label = Label.new()
	_turn_label.add_theme_font_size_override("font_size", 36)
	_turn_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(_turn_label)

	_sudden_death_label = Label.new()
	_sudden_death_label.add_theme_font_size_override("font_size", 26)
	_sudden_death_label.add_theme_color_override("font_color", Color(1.0, 0.40, 0.25, 1.0))
	_sudden_death_label.visible = false
	header_row.add_child(_sudden_death_label)

	_mute_button = Button.new()
	_mute_button.custom_minimum_size = Vector2(68, 64)
	_mute_button.pressed.connect(func() -> void: mute_toggle_requested.emit())
	header_row.add_child(_mute_button)

	_mute_icon = ChessPieceIcons.SpeakerIconControl.new()
	_mute_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mute_icon.set_muted(_is_muted)
	_mute_button.add_child(_mute_icon)

	_lang_button = Button.new()
	_lang_button.custom_minimum_size = Vector2(126, 64)
	_lang_button.add_theme_font_size_override("font_size", 24)
	_lang_button.pressed.connect(func() -> void: language_cycle_requested.emit())
	header_row.add_child(_lang_button)

	_restart_button = Button.new()
	_restart_button.custom_minimum_size = Vector2(120, 64)
	_restart_button.add_theme_font_size_override("font_size", 24)
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	header_row.add_child(_restart_button)

	_menu_button = Button.new()
	_menu_button.custom_minimum_size = Vector2(108, 64)
	_menu_button.add_theme_font_size_override("font_size", 24)
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	header_row.add_child(_menu_button)

	# Row 2: Phase + Countdown Timer
	var timer_row := HBoxContainer.new()
	timer_row.add_theme_constant_override("separation", 12)
	top_vbox.add_child(timer_row)

	_phase_label = Label.new()
	_phase_label.add_theme_font_size_override("font_size", 28)
	_phase_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timer_row.add_child(_phase_label)

	_timer_label = Label.new()
	_timer_label.add_theme_font_size_override("font_size", 28)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	timer_row.add_child(_timer_label)

	_timer_bar = _make_progress_bar(22, 100.0, Color(0.24, 0.72, 0.96, 1.0))
	top_vbox.add_child(_timer_bar)

	# Row 3: Alpha vs Bravo King HP Bars
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 18)
	top_vbox.add_child(hp_row)

	var alpha_box := VBoxContainer.new()
	alpha_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	alpha_box.add_theme_constant_override("separation", 6)
	hp_row.add_child(alpha_box)

	_alpha_hp_label = Label.new()
	_alpha_hp_label.add_theme_font_size_override("font_size", 26)
	_alpha_hp_label.add_theme_color_override("font_color", Color(0.45, 0.75, 1.0, 1.0))
	alpha_box.add_child(_alpha_hp_label)

	_alpha_hp_bar = _make_progress_bar(20, float(GameTypes.KING_INITIAL_HP), Color(0.22, 0.58, 0.96, 1.0))
	alpha_box.add_child(_alpha_hp_bar)

	var bravo_box := VBoxContainer.new()
	bravo_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bravo_box.add_theme_constant_override("separation", 6)
	hp_row.add_child(bravo_box)

	_bravo_hp_label = Label.new()
	_bravo_hp_label.add_theme_font_size_override("font_size", 26)
	_bravo_hp_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45, 1.0))
	_bravo_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bravo_box.add_child(_bravo_hp_label)

	_bravo_hp_bar = _make_progress_bar(20, float(GameTypes.KING_INITIAL_HP), Color(0.92, 0.28, 0.28, 1.0))
	bravo_box.add_child(_bravo_hp_bar)

	return _top_panel


func create_bottom_panel() -> PanelContainer:
	_bottom_panel = PanelContainer.new()
	_bottom_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bottom_panel.size_flags_vertical = Control.SIZE_SHRINK_END

	var bottom_style := StyleBoxFlat.new()
	bottom_style.bg_color = Color(0.11, 0.13, 0.17, 0.96)
	bottom_style.border_color = Color(0.24, 0.28, 0.36, 1.0)
	bottom_style.set_border_width_all(2)
	bottom_style.set_corner_radius_all(14)
	bottom_style.content_margin_left = 20
	bottom_style.content_margin_right = 20
	bottom_style.content_margin_top = 16
	bottom_style.content_margin_bottom = 16
	_bottom_panel.add_theme_stylebox_override("panel", bottom_style)

	var bottom_vbox := VBoxContainer.new()
	bottom_vbox.add_theme_constant_override("separation", 12)
	_bottom_panel.add_child(bottom_vbox)

	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 12)
	bottom_vbox.add_child(info_row)

	_role_label = Label.new()
	_role_label.add_theme_font_size_override("font_size", 26)
	_role_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_row.add_child(_role_label)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 26)
	_status_label.add_theme_color_override("font_color", Color(0.85, 0.92, 0.98, 1.0))
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_row.add_child(_status_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	bottom_vbox.add_child(btn_row)

	_castle_button = Button.new()
	_castle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_castle_button.custom_minimum_size = Vector2(0, 76)
	_castle_button.add_theme_font_size_override("font_size", 26)
	_castle_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_castle_button.pressed.connect(func() -> void: castle_requested.emit())
	btn_row.add_child(_castle_button)

	_bishop_button = Button.new()
	_bishop_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bishop_button.custom_minimum_size = Vector2(0, 76)
	_bishop_button.add_theme_font_size_override("font_size", 26)
	_bishop_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bishop_button.pressed.connect(func() -> void: bishop_support_requested.emit())
	btn_row.add_child(_bishop_button)

	_pass_button = Button.new()
	_pass_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pass_button.custom_minimum_size = Vector2(0, 76)
	_pass_button.add_theme_font_size_override("font_size", 26)
	_pass_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pass_button.pressed.connect(func() -> void: pass_requested.emit())
	btn_row.add_child(_pass_button)

	return _bottom_panel


func create_resolution_banner() -> PanelContainer:
	_resolution_banner = PanelContainer.new()
	_resolution_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_resolution_banner.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_resolution_banner.visible = false

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.17, 0.25, 0.96)
	style.border_color = Color(1.0, 0.80, 0.25, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	_resolution_banner.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_resolution_banner.add_child(vbox)

	_resolution_title_label = Label.new()
	_resolution_title_label.add_theme_font_size_override("font_size", 24)
	_resolution_title_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28, 1.0))
	vbox.add_child(_resolution_title_label)

	_resolution_summary_label = Label.new()
	_resolution_summary_label.add_theme_font_size_override("font_size", 22)
	_resolution_summary_label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 1.0))
	_resolution_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_resolution_summary_label)

	return _resolution_banner


func show_resolution_summary(items: Array[Dictionary]) -> void:
	_resolution_items = items.duplicate(true)
	if _resolution_banner != null:
		_resolution_banner.visible = true
		_refresh_resolution_banner_texts()


func hide_resolution_summary() -> void:
	_resolution_items.clear()
	if _resolution_banner != null:
		_resolution_banner.visible = false


func set_online_mode(is_online: bool) -> void:
	if _restart_button != null:
		_restart_button.visible = not is_online


func set_status_key(status_key: String) -> void:
	_last_status_key = status_key
	if _status_label != null:
		_status_label.text = _format_status_text(status_key, _get_piece_name(_last_human_role))
		_status_label.add_theme_color_override("font_color", _get_status_color(status_key))


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func _format_status_text(status_key: String, role_name: String) -> String:
	if status_key == "BOARD_HINT_OWN_PIECE_ONLY":
		return TranslationServer.translate(status_key) % role_name
	return TranslationServer.translate(status_key)


func _get_status_color(status_key: String) -> Color:
	if status_key == "BOARD_HINT_OWN_PIECE_ONLY":
		return Color(1.0, 0.86, 0.42, 1.0)
	return Color(0.85, 0.92, 0.98, 1.0)


func update_hud(
	turn: int,
	phase: int,
	time_remaining: float,
	phase_duration: float,
	alpha_king_hp: int,
	bravo_king_hp: int,
	human_role: int,
	can_castle: bool,
	castle_used: bool,
	can_bishop_support: bool,
	bishop_cooldown: int,
	status_key: String = "",
	human_team: int = GameTypes.Team.ALPHA
) -> void:
	_last_turn = turn
	_last_phase = phase
	_last_time_remaining = time_remaining
	_last_phase_duration = maxf(0.01, phase_duration)
	_last_alpha_hp = alpha_king_hp
	_last_bravo_hp = bravo_king_hp
	_last_human_role = human_role
	_last_human_team = human_team
	_last_can_castle = can_castle
	_last_castle_used = castle_used
	_last_can_bishop = can_bishop_support
	_last_bishop_cd = bishop_cooldown
	if not status_key.is_empty():
		_last_status_key = status_key

	_refresh_localized_texts()


func _make_progress_bar(min_h: int, max_val: float, fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, min_h)
	bar.max_value = max_val
	bar.value = max_val
	bar.show_percentage = false

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.07, 0.10, 1.0)
	bg.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bg)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("fill", fill)

	return bar


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_localized_texts()


func _refresh_localized_texts() -> void:
	if _turn_label == null or _castle_button == null:
		return

	_turn_label.text = TranslationServer.translate("HUD_TURN") % _last_turn
	_sudden_death_label.text = TranslationServer.translate("HUD_SUDDEN_DEATH")
	_sudden_death_label.visible = _last_turn > GameTypes.SUDDEN_DEATH_TURN
	_lang_button.text = TranslationServer.translate("UI_BTN_LANG")
	if _mute_button != null:
		_mute_button.tooltip_text = TranslationServer.translate("UI_BTN_SOUND_OFF" if _is_muted else "UI_BTN_SOUND_ON")
	if _restart_button != null:
		_restart_button.text = TranslationServer.translate("UI_BTN_RESTART")
	if _menu_button != null:
		_menu_button.text = TranslationServer.translate("UI_BTN_MENU")
	if _resolution_banner != null and _resolution_banner.visible:
		_refresh_resolution_banner_texts()

	_phase_label.text = _get_phase_text(_last_phase)
	_timer_label.text = TranslationServer.translate("HUD_TIMER_SEC") % int(ceilf(_last_time_remaining))
	_timer_bar.value = clampf((_last_time_remaining / _last_phase_duration) * 100.0, 0.0, 100.0)

	_alpha_hp_label.text = TranslationServer.translate("HUD_ALPHA_KING") % _last_alpha_hp
	_alpha_hp_bar.value = float(_last_alpha_hp)
	_bravo_hp_label.text = TranslationServer.translate("HUD_BRAVO_KING") % _last_bravo_hp
	_bravo_hp_bar.value = float(_last_bravo_hp)

	var role_name: String = _get_piece_name(_last_human_role)
	_role_label.text = TranslationServer.translate("HUD_YOU_LABEL") % [role_name, _get_team_short(_last_human_team)]
	_status_label.text = _format_status_text(_last_status_key, role_name)
	_status_label.add_theme_color_override("font_color", _get_status_color(_last_status_key))

	if _last_castle_used:
		_castle_button.text = TranslationServer.translate("UI_BTN_CASTLE_USED")
	else:
		_castle_button.text = TranslationServer.translate("UI_BTN_CASTLE")
	_castle_button.disabled = not (_last_phase == TurnResolver.TurnPhase.SELECTION and _last_can_castle and not _last_castle_used)

	if _last_bishop_cd > 0:
		_bishop_button.text = TranslationServer.translate("UI_BTN_BISHOP_COOLDOWN") % _last_bishop_cd
	else:
		_bishop_button.text = TranslationServer.translate("UI_BTN_BISHOP_SUPPORT")
	_bishop_button.disabled = not (_last_phase == TurnResolver.TurnPhase.QUESTION and _last_can_bishop and _last_bishop_cd == 0)

	_pass_button.text = TranslationServer.translate("UI_BTN_PASS")
	_pass_button.disabled = _last_phase != TurnResolver.TurnPhase.SELECTION


func _refresh_resolution_banner_texts() -> void:
	if _resolution_banner == null or _resolution_title_label == null or _resolution_summary_label == null:
		return
	_resolution_title_label.text = TranslationServer.translate("RES_BANNER_TITLE")
	if _resolution_items.is_empty():
		_resolution_summary_label.text = TranslationServer.translate("RES_SUMMARY_QUIET")
		return

	var lines: Array[String] = []
	var max_lines: int = mini(_resolution_items.size(), 4)
	for i: int in range(max_lines):
		lines.append(_format_resolution_item(_resolution_items[i]))
	_resolution_summary_label.text = "  •  ".join(lines)


func _format_resolution_item(item: Dictionary) -> String:
	var kind: String = str(item.get("kind", ""))
	var actor_team: int = int(item.get("team", GameTypes.Team.NONE))
	var actor_role: int = int(item.get("role", GameTypes.PieceRole.PAWN))
	var coord_str: String = str(item.get("coord_str", ""))
	var actor_label: String = "%s (%s)" % [_get_piece_name(actor_role), _get_team_short(actor_team)]

	match kind:
		"capture":
			return TranslationServer.translate("RES_SUMMARY_CAPTURE") % [actor_label, coord_str]
		"king_hit":
			return TranslationServer.translate("RES_SUMMARY_KING_HIT") % [actor_label, int(item.get("damage", 1))]
		"damage":
			return TranslationServer.translate("RES_SUMMARY_DAMAGE") % [actor_label, coord_str, int(item.get("damage", 1))]
		"duel_win":
			return TranslationServer.translate("RES_SUMMARY_DUEL_WIN") % [coord_str, actor_label]
		"duel_draw":
			return TranslationServer.translate("RES_SUMMARY_DUEL_DRAW") % coord_str
		"castle":
			return TranslationServer.translate("RES_SUMMARY_CASTLE") % _get_team_short(actor_team)
		"fail":
			return TranslationServer.translate("RES_SUMMARY_FAIL") % [actor_label, coord_str]
	return ""


func _get_team_short(team: int) -> String:
	if team == GameTypes.Team.ALPHA:
		return TranslationServer.translate("TEAM_ALPHA")
	if team == GameTypes.Team.BRAVO:
		return TranslationServer.translate("TEAM_BRAVO")
	return ""


func _get_phase_text(phase: int) -> String:
	match phase:
		TurnResolver.TurnPhase.IDLE:
			return TranslationServer.translate("PHASE_IDLE")
		TurnResolver.TurnPhase.SELECTION:
			return TranslationServer.translate("PHASE_SELECTION")
		TurnResolver.TurnPhase.QUESTION:
			return TranslationServer.translate("PHASE_QUESTION")
		TurnResolver.TurnPhase.RESOLUTION:
			return TranslationServer.translate("PHASE_RESOLUTION")
		TurnResolver.TurnPhase.FINAL_QUESTION:
			return TranslationServer.translate("PHASE_FINAL_QUESTION")
		TurnResolver.TurnPhase.MATCH_OVER:
			return TranslationServer.translate("PHASE_MATCH_OVER")
	return TranslationServer.translate("PHASE_IDLE")


func _get_piece_name(role: int) -> String:
	match role:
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
	return ""
