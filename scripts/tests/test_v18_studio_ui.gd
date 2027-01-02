extends SceneTree

const GameTypes = preload("res://scripts/core/game_types.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const ThemeManagerScript = preload("res://scripts/core/theme_manager.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v1.8 Studio UI & Overflow Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_invariants()
	await _test_main_menu_studio_layout()
	await _test_match_hud_no_clipping_and_feed()
	await _test_question_modal_bounds_and_layouts()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V18_TESTS_PASSED")
	quit(0)


func _collect_visible_buttons(node: Node, out: Array[Button]) -> void:
	if node is Control and not (node as Control).visible:
		return
	if node is Button:
		out.append(node as Button)
	for child in node.get_children():
		_collect_visible_buttons(child, out)


func _collect_visible_labels(node: Node, out: Array[Label]) -> void:
	if node is Control and not (node as Control).visible:
		return
	if node is Label:
		out.append(node as Label)
	for child in node.get_children():
		_collect_visible_labels(child, out)


func _rect_inside_viewport(rect: Rect2, vp: Vector2, tolerance: float = 2.0) -> bool:
	return (
		rect.position.x >= -tolerance
		and rect.position.y >= -tolerance
		and rect.end.x <= vp.x + tolerance
		and rect.end.y <= vp.y + tolerance
	)


func _button_text_fits(btn: Button) -> bool:
	if btn == null or btn.text.is_empty():
		return true
	var font: Font = btn.get_theme_font("font")
	var font_sz: int = btn.get_theme_font_size("font_size")
	var text_w: float = font.get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz).x
	return btn.size.x + 1.0 >= text_w


func _test_invariants() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")


func _test_main_menu_studio_layout() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	if locale_mgr != null:
		locale_mgr.call("set_locale", "tr", false)
	else:
		TranslationServer.set_locale("tr")

	var menu := MainMenuView.new()
	root.add_child(menu)
	menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu.size = Vector2(1280, 720)
	menu._update_card_widths()
	await process_frame
	await process_frame

	_assert(menu.get_version_text() == "v3.1.2", "MainMenuView version label is v3.1.2")
	_assert(menu.get_title_text() == "LoreConquest", "MainMenuView title is LoreConquest")

	var backdrop := menu.get_backdrop_3d()
	_assert(backdrop != null and backdrop.visible, "MainMenuView renders live 3D board backdrop")

	# Clicking theme button updates 3D backdrop immediately
	var t_btns: Dictionary = menu.get_theme_buttons()
	_assert(t_btns.size() == 5, "MainMenuView exposes all 5 theme buttons")
	var target_theme: String = "crystal_glass"
	if t_btns.has(target_theme):
		(t_btns[target_theme] as Button).emit_signal("pressed")
		await process_frame
		_assert(backdrop.get_board_theme() == target_theme, "MainMenuView theme switch updates 3D backdrop immediately")

	# Centered quick-play card fits cleanly within 1280px
	var col_w: float = menu._menu_card.size.x
	_assert(col_w >= 500.0 and col_w <= 1280.0, "Centered MainMenuView card width fits 1280px cleanly (got %.1f)" % col_w)

	# Cluttered amateur labels removed
	var labels: Array[Label] = []
	_collect_visible_labels(menu, labels)
	var forbidden_texts: Array[String] = ["Dil / Language / Язык", "3D Tema (Ücretsiz)", "8x10 Dikey Tahta"]
	for lbl: Label in labels:
		for bad: String in forbidden_texts:
			_assert(not lbl.text.contains(bad), "MainMenuView does not show cluttered label '%s'" % bad)

	# All visible buttons inside 1280x720 bounds and not clipped
	var btns: Array[Button] = []
	_collect_visible_buttons(menu, btns)
	for b: Button in btns:
		_assert(not b.clip_text, "MainMenuView button '%s' has clip_text=false" % b.text)
		_assert(_rect_inside_viewport(b.get_global_rect(), Vector2(1280, 720)), "MainMenuView button '%s' fits inside 1280x720" % b.text)
		if b.autowrap_mode == TextServer.AUTOWRAP_OFF:
			_assert(_button_text_fits(b), "MainMenuView button '%s' width fits text" % b.text)

	# Portrait 360x640 check
	menu.size = Vector2(360, 640)
	menu._update_card_widths()
	await process_frame
	_assert(_rect_inside_viewport(menu._menu_card.get_global_rect(), Vector2(360, 640)), "MainMenuView fits 360x640 portrait without overflow")

	if locale_mgr != null:
		locale_mgr.call("set_locale", prev_locale, false)
	else:
		TranslationServer.set_locale(prev_locale)
	root.remove_child(menu)
	menu.free()


func _test_match_hud_no_clipping_and_feed() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")

	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	scene._start_new_match(GameTypes.PieceRole.KNIGHT)
	scene.apply_responsive_layout()
	await process_frame
	await process_frame

	var vp := Vector2(1280, 720)
	var top_panel: PanelContainer = scene._hud._top_panel
	_assert(top_panel != null and top_panel.size.y <= 52.0, "Top HUD bar height is compact <=52px (got %.1f)" % (top_panel.size.y if top_panel else -1.0))
	_assert(absf(top_panel.size.x - 1280.0) <= 2.0, "Top HUD bar spans full 1280px width (got %.1f)" % (top_panel.size.x if top_panel else -1.0))

	# Act/Turn label visible and not collapsed
	var turn_lbl: Label = scene._hud._turn_label
	_assert(turn_lbl != null and turn_lbl.visible and not turn_lbl.clip_text, "Turn label visible with clip_text=false")
	_assert(turn_lbl.size.x > 60.0 and not turn_lbl.text.is_empty(), "Turn label not collapsed (w=%.1f, text='%s')" % [turn_lbl.size.x, turn_lbl.text])

	# Right command panel 310-350px and Match Feed populated
	var side_panel: PanelContainer = scene._side_panel
	_assert(side_panel != null and side_panel.visible, "Right command panel visible in 1280x720")
	_assert(side_panel.size.x >= 305.0 and side_panel.size.x <= 355.0, "Right command panel width is 310-350px (got %.1f)" % side_panel.size.x)
	_assert(_rect_inside_viewport(side_panel.get_global_rect(), vp), "Right command panel fits inside 1280x720")

	var feed_before: int = scene._hud.get_match_feed_count()
	_assert(feed_before >= 1, "Match Feed starts with initial entry (count=%d)" % feed_before)
	scene._hud.append_match_feed_turn(1, [{"kind": "capture", "team": GameTypes.Team.ALPHA, "role": GameTypes.PieceRole.KNIGHT, "coord_str": "d5"}])
	await process_frame
	_assert(scene._hud.get_match_feed_count() >= 1, "Match Feed updates on turn resolution")

	# Check utility buttons in TR, EN, RU for zero clipping
	for loc: String in ["tr", "en", "ru"]:
		if locale_mgr != null:
			locale_mgr.call("set_locale", loc, false)
		else:
			TranslationServer.set_locale(loc)
		scene._hud._refresh_localized_texts()
		await process_frame
		var util_btns: Array[Button] = [
			scene._hud._mute_button,
			scene._hud._lang_button,
			scene._hud._theme_button,
			scene._hud._view_mode_button,
			scene._hud._rules_button,
			scene._hud._restart_button,
			scene._hud._menu_button,
		]
		for ub: Button in util_btns:
			if ub != null and ub.visible:
				_assert(not ub.clip_text, "Top HUD button '%s' (%s) has clip_text=false" % [ub.text, loc])
				_assert(_rect_inside_viewport(ub.get_global_rect(), vp), "Top HUD button '%s' (%s) fits in 1280x720" % [ub.text, loc])
				if ub != scene._hud._mute_button:
					_assert(_button_text_fits(ub), "Top HUD button '%s' (%s) width fits full text" % [ub.text, loc])

	# Check action buttons fit inside side panel
	var side_btns: Array[Button] = []
	_collect_visible_buttons(side_panel, side_btns)
	for sb: Button in side_btns:
		_assert(_rect_inside_viewport(sb.get_global_rect(), vp), "Side panel button '%s' fits inside 1280x720" % sb.text)

	if locale_mgr != null:
		locale_mgr.call("set_locale", prev_locale, false)
	else:
		TranslationServer.set_locale(prev_locale)
	root.remove_child(scene)
	scene.free()


func _test_question_modal_bounds_and_layouts() -> void:
	var modal := QuestionModal.new()
	root.add_child(modal)
	modal.set_anchors_preset(Control.PRESET_TOP_LEFT)

	var chess_payload := {
		"id": "test_mate_1",
		"type": "mate_in_1",
		"category": "chess",
		"difficulty": 2,
		"prompt": "Find the forced mate in 1 move for White.",
		"fen": "6k1/5ppp/8/8/8/8/5PPP/4Q1K1 w - - 0 1",
		"answer": "e1e8",
	}
	var mc_payload := {
		"id": "test_mc_1",
		"type": "multiple_choice",
		"category": "history",
		"difficulty": 1,
		"prompt": "Which empire built the Hagia Sophia in its current monumental form in 537 AD?",
		"options": ["Byzantine Empire", "Roman Republic", "Persian Empire", "Ottoman Empire"],
		"correct_index": 0,
	}
	var num_payload := {
		"id": "test_num_1",
		"type": "numeric_estimation",
		"category": "science",
		"difficulty": 2,
		"prompt": "Approximate speed of light in vacuum (km/s)?",
		"unit": "km/s",
		"answer": 299792,
	}

	var desktop_vps: Array[Vector2] = [Vector2(1280, 720), Vector2(1366, 768), Vector2(1920, 1080)]
	for vp: Vector2 in desktop_vps:
		modal.size = vp
		for p: Dictionary in [chess_payload, mc_payload, num_payload]:
			modal.open_question(p, false, p["type"] == "multiple_choice", {})
			await process_frame
			await process_frame

			var card_rect: Rect2 = modal._card_panel.get_global_rect()
			_assert(card_rect.size.y >= 180.0, "QuestionModal (%s) is not collapsed at %s (got %.1f)" % [p["type"], str(vp), card_rect.size.y])
			_assert(card_rect.size.x <= vp.x * 0.82 + 2.0, "QuestionModal (%s) width <= 82%% at %s (got %.1f)" % [p["type"], str(vp), card_rect.size.x])
			_assert(card_rect.size.y <= vp.y * 0.82 + 2.0, "QuestionModal (%s) height <= 82%% at %s (got %.1f)" % [p["type"], str(vp), card_rect.size.y])
			_assert(_rect_inside_viewport(card_rect, vp), "QuestionModal (%s) fits inside %s" % [p["type"], str(vp)])

			var labels: Array[Label] = []
			_collect_visible_labels(modal, labels)
			for lbl: Label in labels:
				_assert(not lbl.text.contains("FEN:"), "QuestionModal never displays raw FEN debug text")

			if p["type"] == "mate_in_1":
				var board_rect: Rect2 = modal._mini_board.get_global_rect()
				var submit_rect: Rect2 = modal._submit_button.get_global_rect()
				_assert(board_rect.position.x < submit_rect.position.x, "Chess puzzle uses horizontal 2-column layout at %s" % str(vp))
				_assert(absf(board_rect.size.x - board_rect.size.y) <= 2.0, "Chess puzzle mini board is square at %s" % str(vp))
				_assert(board_rect.size.x <= 402.0, "Chess puzzle mini board <= 400px at %s (got %.1f)" % [str(vp), board_rect.size.x])
			elif p["type"] == "multiple_choice":
				_assert(modal._mc_container.columns == 2, "Multiple choice uses 2x2 grid at %s" % str(vp))

	# Portrait 360x640 fallback
	modal.size = Vector2(360, 640)
	modal.open_question(chess_payload, false, false, {})
	await process_frame
	await process_frame
	var port_rect: Rect2 = modal._card_panel.get_global_rect()
	_assert(modal._body_split.vertical, "Chess puzzle collapses to single column on 360x640 portrait")
	_assert(_rect_inside_viewport(port_rect, Vector2(360, 640)), "QuestionModal fits inside 360x640 portrait")

	root.remove_child(modal)
	modal.free()
