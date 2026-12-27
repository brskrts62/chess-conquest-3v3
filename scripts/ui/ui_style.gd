class_name UiStyle
extends RefCounted
## Centralized Obsidyen & Antik Altın studio UI styling system for LoreConquest.

const BG_CANVAS := Color("#11100F")
const BG_SURFACE := Color("#181614")
const BG_SURFACE_INSET := Color("#141210")
const BG_ELEVATED := Color("#221F1C")
const BG_ELEVATED_HOVER := Color("#2C2824")
const BG_ELEVATED_PRESSED := Color("#1A1816")
const BG_DISABLED := Color("#161412")

const BORDER_SUBTLE := Color(1.0, 1.0, 1.0, 0.08)
const BORDER_HOVER := Color(1.0, 1.0, 1.0, 0.16)
const BORDER_GOLD := Color(0.784, 0.635, 0.322, 0.60)

const ACCENT_GOLD := Color("#C8A252")
const ACCENT_GOLD_HOVER := Color("#D8B464")
const ACCENT_GOLD_PRESSED := Color("#B08C40")
const TEXT_ON_GOLD := Color("#141210")

const TEXT_PRIMARY := Color("#F2EDE4")
const TEXT_SECONDARY := Color("#A8A095")
const TEXT_MUTED := Color("#787168")

const TEAM_ALPHA := Color("#4B8FD6")
const TEAM_BRAVO := Color("#C84B4B")
const DANGER := Color("#B84242")
const SUCCESS := Color("#4C9A6A")

const RADIUS_SM: int = 4
const RADIUS_MD: int = 6


static func make_panel(
	bg: Color = BG_SURFACE,
	border: Color = BORDER_SUBTLE,
	radius: int = RADIUS_MD,
	border_w: int = 1,
	pad_h: int = 16,
	pad_v: int = 14
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func make_docked_bar(
	bg: Color = BG_SURFACE,
	border_bottom: Color = BORDER_SUBTLE,
	pad_h: int = 16,
	pad_v: int = 6
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_bottom
	sb.border_width_left = 0
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func make_docked_side(
	bg: Color = BG_SURFACE,
	border_left: Color = BORDER_SUBTLE,
	pad_h: int = 14,
	pad_v: int = 12
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_left
	sb.border_width_left = 1
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.set_corner_radius_all(0)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func _make_btn_box(
	bg: Color,
	border: Color,
	radius: int,
	border_w: int,
	pad_h: int,
	pad_v: int
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func style_primary_button(
	btn: Button,
	radius: int = 5,
	pad_h: int = 14,
	pad_v: int = 8
) -> void:
	if btn == null:
		return
	var normal := _make_btn_box(ACCENT_GOLD, ACCENT_GOLD_HOVER, radius, 1, pad_h, pad_v)
	var hover := _make_btn_box(ACCENT_GOLD_HOVER, ACCENT_GOLD_HOVER, radius, 1, pad_h, pad_v)
	var pressed := _make_btn_box(ACCENT_GOLD_PRESSED, ACCENT_GOLD, radius, 1, pad_h, pad_v)
	var disabled := _make_btn_box(Color("#3A3222"), BORDER_SUBTLE, radius, 1, pad_h, pad_v)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", TEXT_ON_GOLD)
	btn.add_theme_color_override("font_hover_color", TEXT_ON_GOLD)
	btn.add_theme_color_override("font_pressed_color", TEXT_ON_GOLD)
	btn.add_theme_color_override("font_focus_color", TEXT_ON_GOLD)
	btn.add_theme_color_override("font_disabled_color", TEXT_MUTED)


static func style_secondary_button(
	btn: Button,
	radius: int = 5,
	pad_h: int = 12,
	pad_v: int = 6
) -> void:
	if btn == null:
		return
	var normal := _make_btn_box(BG_ELEVATED, BORDER_SUBTLE, radius, 1, pad_h, pad_v)
	var hover := _make_btn_box(BG_ELEVATED_HOVER, BORDER_HOVER, radius, 1, pad_h, pad_v)
	var pressed := _make_btn_box(BG_ELEVATED_PRESSED, BORDER_GOLD, radius, 1, pad_h, pad_v)
	var disabled := _make_btn_box(BG_DISABLED, Color(1.0, 1.0, 1.0, 0.04), radius, 1, pad_h, pad_v)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_pressed_color", ACCENT_GOLD)
	btn.add_theme_color_override("font_focus_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", TEXT_MUTED)


static func style_ghost_button(
	btn: Button,
	radius: int = RADIUS_SM,
	pad_h: int = 10,
	pad_v: int = 4
) -> void:
	if btn == null:
		return
	var normal := _make_btn_box(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), radius, 0, pad_h, pad_v)
	var hover := _make_btn_box(BG_ELEVATED, BORDER_SUBTLE, radius, 1, pad_h, pad_v)
	var pressed := _make_btn_box(BG_ELEVATED_PRESSED, BORDER_HOVER, radius, 1, pad_h, pad_v)
	var disabled := _make_btn_box(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), radius, 0, pad_h, pad_v)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", TEXT_SECONDARY)
	btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_pressed_color", ACCENT_GOLD)
	btn.add_theme_color_override("font_focus_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", TEXT_MUTED)


static func style_chip_button(
	btn: Button,
	is_active: bool,
	accent: Color = ACCENT_GOLD,
	radius: int = RADIUS_SM,
	pad_h: int = 10,
	pad_v: int = 4
) -> void:
	if btn == null:
		return
	if is_active:
		var active_bg := BG_ELEVATED.lerp(accent, 0.16)
		var hover_bg := BG_ELEVATED.lerp(accent, 0.24)
		var dis_bg := BG_ELEVATED.lerp(accent, 0.12)
		var normal := _make_btn_box(active_bg, accent, radius, 2, pad_h, pad_v)
		var hover := _make_btn_box(hover_bg, ACCENT_GOLD_HOVER, radius, 2, pad_h, pad_v)
		var disabled := _make_btn_box(dis_bg, Color(accent.r, accent.g, accent.b, 0.65), radius, 2, pad_h, pad_v)
		btn.add_theme_stylebox_override("normal", normal)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", hover)
		btn.add_theme_stylebox_override("focus", hover)
		btn.add_theme_stylebox_override("disabled", disabled)
		btn.add_theme_color_override("font_color", TEXT_PRIMARY)
		btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
		btn.add_theme_color_override("font_pressed_color", TEXT_PRIMARY)
		btn.add_theme_color_override("font_focus_color", TEXT_PRIMARY)
		btn.add_theme_color_override("font_disabled_color", TEXT_PRIMARY)
	else:
		var normal := _make_btn_box(BG_ELEVATED, Color(1.0, 1.0, 1.0, 0.14), radius, 1, pad_h, pad_v)
		var hover := _make_btn_box(BG_ELEVATED_HOVER, BORDER_GOLD, radius, 1, pad_h, pad_v)
		var pressed := _make_btn_box(BG_ELEVATED_PRESSED, accent, radius, 1, pad_h, pad_v)
		var disabled := _make_btn_box(BG_SURFACE_INSET, Color(1.0, 1.0, 1.0, 0.12), radius, 1, pad_h, pad_v)
		btn.add_theme_stylebox_override("normal", normal)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", pressed)
		btn.add_theme_stylebox_override("focus", pressed)
		btn.add_theme_stylebox_override("disabled", disabled)
		btn.add_theme_color_override("font_color", TEXT_SECONDARY)
		btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
		btn.add_theme_color_override("font_pressed_color", TEXT_PRIMARY)
		btn.add_theme_color_override("font_focus_color", TEXT_PRIMARY)
		btn.add_theme_color_override("font_disabled_color", TEXT_SECONDARY)


static func style_danger_button(
	btn: Button,
	radius: int = 5,
	pad_h: int = 12,
	pad_v: int = 6
) -> void:
	if btn == null:
		return
	var border_col := Color(DANGER.r, DANGER.g, DANGER.b, 0.55)
	var normal := _make_btn_box(Color("#2A1818"), border_col, radius, 1, pad_h, pad_v)
	var hover := _make_btn_box(Color("#381F1F"), DANGER, radius, 1, pad_h, pad_v)
	var pressed := _make_btn_box(Color("#221212"), DANGER, radius, 1, pad_h, pad_v)
	var disabled := _make_btn_box(BG_DISABLED, Color(1.0, 1.0, 1.0, 0.04), radius, 1, pad_h, pad_v)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_pressed_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", TEXT_MUTED)


static func style_progress_bar(
	bar: ProgressBar,
	height: int,
	fill_color: Color,
	radius: int = 3
) -> void:
	if bar == null:
		return
	bar.custom_minimum_size = Vector2(bar.custom_minimum_size.x, float(height))
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = BG_ELEVATED
	bg.set_corner_radius_all(radius)
	bar.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(radius)
	bar.add_theme_stylebox_override("fill", fill)


static func style_line_edit(le: LineEdit, radius: int = 5) -> void:
	if le == null:
		return
	var normal := _make_btn_box(BG_SURFACE_INSET, BORDER_SUBTLE, radius, 1, 12, 8)
	var focus := _make_btn_box(BG_SURFACE_INSET, ACCENT_GOLD, radius, 1, 12, 8)
	var ro := _make_btn_box(BG_DISABLED, Color(1.0, 1.0, 1.0, 0.04), radius, 1, 12, 8)
	le.add_theme_stylebox_override("normal", normal)
	le.add_theme_stylebox_override("focus", focus)
	le.add_theme_stylebox_override("read_only", ro)
	le.add_theme_color_override("font_color", TEXT_PRIMARY)
	le.add_theme_color_override("font_placeholder_color", TEXT_MUTED)
	le.add_theme_color_override("caret_color", ACCENT_GOLD)
