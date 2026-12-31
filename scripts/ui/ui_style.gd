class_name UiStyle
extends RefCounted
## Centralized Obsidyen & Antik Altın luxury UI system for LoreConquest v2.3.1.
## Provides SIL OFL 1.1 typography (STIX Two Text serif + Inter sans), original SVG icon registry,
## hand-crafted obsidian gradient surfaces with antique brass corner filigree, diamond dividers,
## antique gold gradient primary buttons, and smooth modal open animations.

const GameTypes = preload("res://scripts/core/game_types.gd")

const BG_CANVAS := Color("#0E0C0A")
const BG_SURFACE := Color("#181511")
const BG_SURFACE_DEEP := Color("#0D0C0A")
const BG_SURFACE_INSET := Color("#13110E")
const BG_ELEVATED := Color("#221E19")
const BG_ELEVATED_HOVER := Color("#2C2720")
const BG_ELEVATED_PRESSED := Color("#1A1714")
const BG_DISABLED := Color("#161412")

const BORDER_SUBTLE := Color(1.0, 1.0, 1.0, 0.09)
const BORDER_HOVER := Color(1.0, 1.0, 1.0, 0.18)
const BORDER_GOLD := Color(0.820, 0.667, 0.353, 0.66)
const CHAMPAGNE_HIGHLIGHT := Color(0.953, 0.875, 0.690, 0.28)

const ACCENT_GOLD := Color("#D1AE5E")
const ACCENT_GOLD_TOP := Color("#D9B668")
const ACCENT_GOLD_BOTTOM := Color("#A67F31")
const ACCENT_GOLD_HOVER := Color("#E4C578")
const ACCENT_GOLD_PRESSED := Color("#9A742B")
const TEXT_ON_GOLD := Color("#141210")

const TEXT_PRIMARY := Color("#F4EFE6")
const TEXT_SECONDARY := Color("#B0A79A")
const TEXT_MUTED := Color("#7D756A")

const TEAM_ALPHA := Color("#4E96E0")
const TEAM_BRAVO := Color("#CF4E54")
const DANGER := Color("#B84242")
const SUCCESS := Color("#4FA371")

const RADIUS_SM: int = 4
const RADIUS_MD: int = 6

# SIL OFL 1.1 fonts (preloaded so WebGL .pck always bundles them)
const FONT_DISPLAY_BOLD: FontFile = preload("res://assets/fonts/STIXTwoText-Bold.otf")
const FONT_DISPLAY_SEMIBOLD: FontFile = preload("res://assets/fonts/STIXTwoText-SemiBold.otf")
const FONT_BODY_REGULAR: FontFile = preload("res://assets/fonts/Inter-Regular.ttf")
const FONT_BODY_SEMIBOLD: FontFile = preload("res://assets/fonts/Inter-SemiBold.ttf")
const FONT_BODY_BOLD: FontFile = preload("res://assets/fonts/Inter-Bold.ttf")

# Original project-authored SVG icons (preloaded for WebGL .pck)
const ICONS: Dictionary = {
	"piece_knight": preload("res://assets/icons/piece_knight.svg"),
	"piece_rook": preload("res://assets/icons/piece_rook.svg"),
	"piece_bishop": preload("res://assets/icons/piece_bishop.svg"),
	"piece_queen": preload("res://assets/icons/piece_queen.svg"),
	"piece_pawn": preload("res://assets/icons/piece_pawn.svg"),
	"cat_history": preload("res://assets/icons/cat_history.svg"),
	"cat_geography": preload("res://assets/icons/cat_geography.svg"),
	"cat_science": preload("res://assets/icons/cat_science.svg"),
	"cat_culture": preload("res://assets/icons/cat_culture.svg"),
	"cat_sports": preload("res://assets/icons/cat_sports.svg"),
	"cat_chess": preload("res://assets/icons/cat_chess.svg"),
	"tool_strike": preload("res://assets/icons/tool_strike.svg"),
	"tool_shield": preload("res://assets/icons/tool_shield.svg"),
	"tool_insight": preload("res://assets/icons/tool_insight.svg"),
}

static var _cached_display_bold: FontVariation = null
static var _cached_display_semibold: FontVariation = null
static var _cached_app_theme: Theme = null
static var _cached_gold_tex_normal: GradientTexture2D = null
static var _cached_gold_tex_hover: GradientTexture2D = null
static var _cached_gold_tex_pressed: GradientTexture2D = null
static var _cached_obsidian_grad_tex: GradientTexture2D = null


static func get_display_font() -> Font:
	if _cached_display_bold == null:
		_cached_display_bold = FontVariation.new()
		_cached_display_bold.base_font = FONT_DISPLAY_BOLD
		var fbs: Array[Font] = [FONT_BODY_BOLD]
		_cached_display_bold.fallbacks = fbs
	return _cached_display_bold


static func get_display_semibold_font() -> Font:
	if _cached_display_semibold == null:
		_cached_display_semibold = FontVariation.new()
		_cached_display_semibold.base_font = FONT_DISPLAY_SEMIBOLD
		var fbs: Array[Font] = [FONT_BODY_SEMIBOLD]
		_cached_display_semibold.fallbacks = fbs
	return _cached_display_semibold


static func get_body_font() -> Font:
	return FONT_BODY_REGULAR


static func get_body_semibold_font() -> Font:
	return FONT_BODY_SEMIBOLD


static func get_body_bold_font() -> Font:
	return FONT_BODY_BOLD


static func apply_display_font(ctrl: Control, semibold: bool = false) -> void:
	if ctrl == null:
		return
	ctrl.add_theme_font_override("font", get_display_semibold_font() if semibold else get_display_font())


static func create_app_theme() -> Theme:
	if _cached_app_theme != null:
		return _cached_app_theme
	var t := Theme.new()
	t.default_font = get_body_font()
	t.set_font("font", "Label", get_body_font())
	t.set_font("font", "Button", get_body_semibold_font())
	t.set_font("font", "LineEdit", get_body_font())
	t.set_font("font", "CheckButton", get_body_font())
	t.set_font("normal_font", "RichTextLabel", get_body_font())
	t.set_font("bold_font", "RichTextLabel", get_body_bold_font())
	_cached_app_theme = t
	return _cached_app_theme


static func get_icon(icon_name: String) -> Texture2D:
	return ICONS.get(icon_name, null) as Texture2D


static func get_piece_icon(role: int) -> Texture2D:
	match role:
		GameTypes.PieceRole.KNIGHT:
			return get_icon("piece_knight")
		GameTypes.PieceRole.ROOK:
			return get_icon("piece_rook")
		GameTypes.PieceRole.BISHOP:
			return get_icon("piece_bishop")
		GameTypes.PieceRole.QUEEN:
			return get_icon("piece_queen")
		GameTypes.PieceRole.PAWN:
			return get_icon("piece_pawn")
	return get_icon("piece_knight")


static func get_category_icon(category: String) -> Texture2D:
	var key: String = "cat_" + category.strip_edges().to_lower()
	return get_icon(key)


static func get_tool_icon(slot_idx: int) -> Texture2D:
	match slot_idx:
		0:
			return get_icon("tool_strike")
		1:
			return get_icon("tool_shield")
		2:
			return get_icon("tool_insight")
	return get_icon("tool_strike")


static func _get_obsidian_grad_tex() -> GradientTexture2D:
	if _cached_obsidian_grad_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 1.0])
		g.colors = PackedColorArray([BG_SURFACE, BG_SURFACE_DEEP])
		_cached_obsidian_grad_tex = GradientTexture2D.new()
		_cached_obsidian_grad_tex.gradient = g
		_cached_obsidian_grad_tex.width = 4
		_cached_obsidian_grad_tex.height = 64
		_cached_obsidian_grad_tex.fill_from = Vector2(0.5, 0.0)
		_cached_obsidian_grad_tex.fill_to = Vector2(0.5, 1.0)
	return _cached_obsidian_grad_tex


static func _make_gold_grad_tex(top_col: Color, bot_col: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([top_col, bot_col])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 4
	tex.height = 32
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	return tex


static func make_panel(
	bg: Color = BG_SURFACE,
	border: Color = BORDER_SUBTLE,
	radius: int = RADIUS_MD,
	border_w: int = 1,
	pad_h: int = 16,
	pad_v: int = 14,
	shadow: bool = false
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
	if shadow:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.52)
		sb.shadow_size = 14
		sb.shadow_offset = Vector2(0, 6)
	return sb


static func apply_crafted_panel(
	panel: PanelContainer,
	border: Color = BORDER_GOLD,
	radius: int = RADIUS_MD,
	pad_h: int = 16,
	pad_v: int = 14,
	show_corners: bool = true
) -> void:
	if panel == null:
		return
	var sb := make_panel(Color(0.086, 0.078, 0.067, 0.96), border, radius, 1, pad_h, pad_v, true)
	panel.add_theme_stylebox_override("panel", sb)
	if not panel.has_meta("crafted_decorated"):
		panel.set_meta("crafted_decorated", true)
		panel.draw.connect(func() -> void:
			draw_crafted_ornaments(panel, border, show_corners)
		)
	panel.queue_redraw()


static func draw_crafted_ornaments(canvas: CanvasItem, accent: Color = BORDER_GOLD, show_corners: bool = true) -> void:
	if canvas == null or not (canvas is Control):
		return
	var sz: Vector2 = (canvas as Control).size
	if sz.x < 16.0 or sz.y < 16.0:
		return
	# Subtle vertical obsidian sheen inside the frame
	canvas.draw_texture_rect(_get_obsidian_grad_tex(), Rect2(Vector2(1, 1), Vector2(sz.x - 2.0, sz.y - 2.0)), false, Color(1.0, 1.0, 1.0, 0.92))
	# 1px top champagne specular highlight
	canvas.draw_line(Vector2(6.0, 1.5), Vector2(sz.x - 6.0, 1.5), CHAMPAGNE_HIGHLIGHT, 1.0, false)
	# Subtle inner recessed hairline
	canvas.draw_rect(Rect2(Vector2(3.0, 3.0), sz - Vector2(6.0, 6.0)), Color(accent.r, accent.g, accent.b, 0.14), false, 1.0)
	if not show_corners:
		return
	var arm: float = minf(11.0, minf(sz.x, sz.y) * 0.18)
	var off: float = 4.0
	var brass := Color(accent.r, accent.g, accent.b, 0.72)
	# Top-left
	canvas.draw_line(Vector2(off, off), Vector2(off + arm, off), brass, 1.3, false)
	canvas.draw_line(Vector2(off, off), Vector2(off, off + arm), brass, 1.3, false)
	# Top-right
	canvas.draw_line(Vector2(sz.x - off, off), Vector2(sz.x - off - arm, off), brass, 1.3, false)
	canvas.draw_line(Vector2(sz.x - off, off), Vector2(sz.x - off, off + arm), brass, 1.3, false)
	# Bottom-left
	canvas.draw_line(Vector2(off, sz.y - off), Vector2(off + arm, sz.y - off), brass, 1.3, false)
	canvas.draw_line(Vector2(off, sz.y - off), Vector2(off, sz.y - off - arm), brass, 1.3, false)
	# Bottom-right
	canvas.draw_line(Vector2(sz.x - off, sz.y - off), Vector2(sz.x - off - arm, sz.y - off), brass, 1.3, false)
	canvas.draw_line(Vector2(sz.x - off, sz.y - off), Vector2(sz.x - off, sz.y - off - arm), brass, 1.3, false)
	# Tiny corner diamond accents
	for c_pt: Vector2 in [
		Vector2(off, off),
		Vector2(sz.x - off, off),
		Vector2(off, sz.y - off),
		Vector2(sz.x - off, sz.y - off),
	]:
		var d: float = 2.0
		canvas.draw_colored_polygon(PackedVector2Array([
			c_pt + Vector2(0, -d),
			c_pt + Vector2(d, 0),
			c_pt + Vector2(0, d),
			c_pt + Vector2(-d, 0),
		]), Color("#E8C97E"))


class DiamondDivider extends Control:
	var divider_color: Color = ACCENT_GOLD

	func _init(col: Color = ACCENT_GOLD, height: float = 10.0) -> void:
		divider_color = col
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(48, height)

	func _draw() -> void:
		var w: float = size.x
		var cy: float = size.y * 0.5
		var cx: float = w * 0.5
		var gap: float = 9.0
		var line_col := Color(divider_color.r, divider_color.g, divider_color.b, 0.42)
		var dim_col := Color(divider_color.r, divider_color.g, divider_color.b, 0.08)
		var left_end: float = maxf(0.0, cx - gap)
		var right_start: float = minf(w, cx + gap)
		if left_end > 8.0:
			draw_line(Vector2(8.0, cy), Vector2(left_end * 0.45, cy), dim_col, 1.0, false)
			draw_line(Vector2(left_end * 0.45, cy), Vector2(left_end, cy), line_col, 1.0, false)
		if w - right_start > 8.0:
			var mid_r: float = right_start + (w - 8.0 - right_start) * 0.55
			draw_line(Vector2(right_start, cy), Vector2(mid_r, cy), line_col, 1.0, false)
			draw_line(Vector2(mid_r, cy), Vector2(w - 8.0, cy), dim_col, 1.0, false)
		var r: float = 3.2
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx, cy - r),
			Vector2(cx + r, cy),
			Vector2(cx, cy + r),
			Vector2(cx - r, cy),
		]), divider_color)


static func make_diamond_divider(color: Color = ACCENT_GOLD, height: float = 10.0) -> Control:
	return DiamondDivider.new(color, height)


static func animate_modal_open(card: Control, duration: float = 0.18) -> void:
	if card == null or not card.is_inside_tree():
		return
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.96, 0.96)
	card.modulate = Color(1.0, 1.0, 1.0, 0.0)
	var tw := card.create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", Vector2.ONE, duration)
	tw.tween_property(card, "modulate:a", 1.0, duration)


static func make_docked_bar(
	bg: Color = BG_SURFACE,
	border_bottom: Color = BORDER_GOLD,
	pad_h: int = 16,
	pad_v: int = 6
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(border_bottom.r, border_bottom.g, border_bottom.b, 0.32)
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
	border_left: Color = BORDER_GOLD,
	pad_h: int = 14,
	pad_v: int = 10
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(border_left.r, border_left.g, border_left.b, 0.28)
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


static func _make_gold_btn_box(
	tex: GradientTexture2D,
	border: Color,
	pad_h: int,
	pad_v_top: int,
	pad_v_bot: int
) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.modulate_color = Color.WHITE
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v_top
	sb.content_margin_bottom = pad_v_bot
	sb.texture_margin_left = 2.0
	sb.texture_margin_right = 2.0
	sb.texture_margin_top = 2.0
	sb.texture_margin_bottom = 2.0
	return sb


static func style_primary_button(
	btn: Button,
	radius: int = 5,
	pad_h: int = 14,
	pad_v: int = 8
) -> void:
	if btn == null:
		return
	if _cached_gold_tex_normal == null:
		_cached_gold_tex_normal = _make_gold_grad_tex(ACCENT_GOLD_TOP, ACCENT_GOLD_BOTTOM)
		_cached_gold_tex_hover = _make_gold_grad_tex(Color("#E6C87D"), Color("#BA913D"))
		_cached_gold_tex_pressed = _make_gold_grad_tex(Color("#A88233"), Color("#876522"))

	var normal := _make_gold_btn_box(_cached_gold_tex_normal, ACCENT_GOLD_HOVER, pad_h, pad_v, pad_v)
	var hover := _make_gold_btn_box(_cached_gold_tex_hover, ACCENT_GOLD_HOVER, pad_h, pad_v, pad_v)
	var pressed := _make_gold_btn_box(_cached_gold_tex_pressed, ACCENT_GOLD, pad_h, pad_v + 1, maxi(1, pad_v - 1))
	var disabled := _make_btn_box(Color("#3A3222"), BORDER_SUBTLE, radius, 1, pad_h, pad_v)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_font_override("font", get_body_bold_font())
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
	var normal := _make_btn_box(BG_ELEVATED, Color(0.82, 0.67, 0.35, 0.16), radius, 1, pad_h, pad_v)
	var hover := _make_btn_box(BG_ELEVATED_HOVER, BORDER_GOLD, radius, 1, pad_h, pad_v)
	var pressed := _make_btn_box(BG_ELEVATED_PRESSED, ACCENT_GOLD, radius, 1, pad_h, pad_v)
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
		var active_bg := BG_ELEVATED.lerp(accent, 0.18)
		var hover_bg := BG_ELEVATED.lerp(accent, 0.26)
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
