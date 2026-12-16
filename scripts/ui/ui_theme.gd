class_name UITheme
extends RefCounted

const COL_BG_DARK := Color("#062016")
const COL_BG_FELT := Color("#093222")
const COL_PANEL_GLASS := Color(0.035, 0.13, 0.09, 0.88)
const COL_PANEL_MODAL := Color(0.03, 0.11, 0.075, 0.96)
const COL_GOLD := Color("#EAB308")
const COL_GOLD_BRIGHT := Color("#FACC15")
const COL_GOLD_DEEP := Color("#D97706")
const COL_GOLD_BORDER := Color(0.918, 0.702, 0.031, 0.45)
const COL_EMERALD := Color("#10B981")
const COL_EMERALD_DEEP := Color("#059669")
const COL_TEXT_LIGHT := Color("#F8FAFC")
const COL_TEXT_CREAM := Color("#FEF3C7")
const COL_TEXT_MUTED := Color("#A7F3D0")
const COL_TEXT_DARK := Color("#111827")
const COL_DANGER := Color("#EF4444")

static func make_panel_style(bg: Color = COL_PANEL_GLASS, border_col: Color = COL_GOLD_BORDER, radius: int = 18, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	return sb

static func make_pill_style(bg: Color, border_col: Color, radius: int = 999, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	return sb

static func apply_gold_button(btn: Button, radius: int = 20) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#F59E0B")
	normal.border_color = Color("#FDE047")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(radius)
	normal.shadow_color = Color(0.96, 0.62, 0.04, 0.35)
	normal.shadow_size = 10
	normal.shadow_offset = Vector2(0, 3)

	var hover := normal.duplicate()
	hover.bg_color = Color("#FBBF24")

	var pressed := normal.duplicate()
	pressed.bg_color = Color("#D97706")
	pressed.shadow_size = 3

	var disabled := normal.duplicate()
	disabled.bg_color = Color(0.45, 0.35, 0.15, 0.45)
	disabled.border_color = Color(0.7, 0.6, 0.3, 0.25)
	disabled.shadow_size = 0

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", COL_TEXT_DARK)
	btn.add_theme_color_override("font_hover_color", COL_TEXT_DARK)
	btn.add_theme_color_override("font_pressed_color", COL_TEXT_DARK)
	btn.add_theme_color_override("font_disabled_color", Color(0.9, 0.9, 0.9, 0.45))

static func apply_emerald_button(btn: Button, radius: int = 16) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#059669")
	normal.border_color = Color("#34D399")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(radius)

	var hover := normal.duplicate()
	hover.bg_color = Color("#10B981")

	var pressed := normal.duplicate()
	pressed.bg_color = Color("#047857")

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_color_override("font_color", COL_TEXT_LIGHT)
	btn.add_theme_color_override("font_hover_color", COL_TEXT_LIGHT)
	btn.add_theme_color_override("font_pressed_color", COL_TEXT_LIGHT)

static func apply_glass_button(btn: Button, active: bool = false, radius: int = 16) -> void:
	if active:
		apply_gold_button(btn, radius)
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.05, 0.19, 0.13, 0.85)
	normal.border_color = Color(0.918, 0.702, 0.031, 0.35)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(radius)

	var hover := normal.duplicate()
	hover.bg_color = Color(0.08, 0.26, 0.18, 0.92)
	hover.border_color = Color(0.918, 0.702, 0.031, 0.75)

	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.03, 0.14, 0.09, 0.95)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_color_override("font_color", COL_TEXT_LIGHT)
	btn.add_theme_color_override("font_hover_color", COL_TEXT_CREAM)
	btn.add_theme_color_override("font_pressed_color", COL_GOLD_BRIGHT)
