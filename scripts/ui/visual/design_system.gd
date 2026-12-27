class_name EKDesign
extends RefCounted
## Phase 4 pilot design system for Exploding Cats.
## Central tokens + reusable style factories. Pilot scope only:
## main menu and the settings dialog. Gameplay is untouched.

const EMERALD_950 := Color("#06231B")
const EMERALD_900 := Color("#0A3328")
const EMERALD_800 := Color("#0E4636")
const EMERALD_700 := Color("#145943")
const BRASS := Color("#B08D57")
const BRASS_LIGHT := Color("#D8B878")
const GOLD := Color("#D4AF37")
const WALNUT := Color("#2A180E")
const WALNUT_LIGHT := Color("#4A2C18")
const CREAM := Color("#F7ECD4")
const CREAM_MUTED := Color("#D8C7A6")
const DANGER := Color("#8E2432")
const DANGER_LIGHT := Color("#B03040")

const SPACE_XS := 4
const SPACE_SM := 8
const SPACE_MD := 16
const SPACE_LG := 24
const SPACE_XL := 32
const RADIUS_SM := 12
const RADIUS_MD := 18
const RADIUS_LG := 24
const TOUCH_MIN := 64.0
const TOUCH_PRIMARY := 88.0

const TYPE_DISPLAY := 56
const TYPE_TITLE := 34
const TYPE_HEADING := 28
const TYPE_BODY := 22
const TYPE_CAPTION := 18

enum ButtonKind { PRIMARY, SECONDARY, DANGER, GHOST }

static func _base(bg: Color, radius: int, border: Color, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.anti_aliasing = true
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_w)
	sb.border_color = border
	sb.content_margin_left = SPACE_MD
	sb.content_margin_right = SPACE_MD
	sb.content_margin_top = SPACE_SM
	sb.content_margin_bottom = SPACE_SM
	return sb

static func panel(elevated: bool = false) -> StyleBoxFlat:
	var sb := _base(EMERALD_900 if elevated else Color(EMERALD_950, 0.88), RADIUS_LG, Color(BRASS, 0.72), 2)
	sb.border_width_bottom = 4
	sb.set_content_margin_all(SPACE_LG)
	EKShadow.apply(sb, 0.85 if elevated else 0.45, 1.3)
	return sb

static func dialog() -> StyleBoxFlat:
	var sb := _base(Color("#0B2E23", 0.98), RADIUS_LG, Color(BRASS_LIGHT, 0.9), 2)
	sb.border_width_bottom = 5
	sb.set_content_margin_all(SPACE_LG)
	EKShadow.apply(sb, 1.0, 1.4)
	return sb

static func button(kind: int, state: String) -> StyleBoxFlat:
	var bg := DANGER
	var border := Color(BRASS_LIGHT, 0.95)
	match kind:
		ButtonKind.SECONDARY:
			bg = WALNUT_LIGHT
		ButtonKind.DANGER:
			bg = DANGER
		ButtonKind.GHOST:
			bg = Color(EMERALD_800, 0.92)
	if state == "hover":
		bg = bg.lightened(0.08)
	elif state == "pressed":
		bg = bg.darkened(0.22)
		border = Color(BRASS, 0.9)
	elif state == "disabled":
		bg = Color("#3A3F3D")
		border = Color(BRASS, 0.35)
	var sb := _base(bg, RADIUS_MD, border, 2)
	sb.border_width_bottom = 3 if state == "pressed" else 6
	EKShadow.apply(sb, 0.12 if state == "pressed" else 0.42, 1.25)
	return sb

static func apply_button(b: Button, kind: int, font: Font = null, size: int = TYPE_HEADING) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, TOUCH_MIN)
	b.add_theme_font_size_override("font_size", size)
	if font != null:
		b.add_theme_font_override("font", font)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, button(kind, state))
	b.add_theme_color_override("font_color", CREAM)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", CREAM)
	b.add_theme_color_override("font_disabled_color", Color(CREAM_MUTED, 0.65))
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	b.add_theme_constant_override("shadow_offset_x", 1)
	b.add_theme_constant_override("shadow_offset_y", 2)

static func field(state: String = "normal") -> StyleBoxFlat:
	var bg := Color(EMERALD_950, 0.92)
	if state == "hover":
		bg = Color(EMERALD_900, 0.96)
	elif state == "pressed":
		bg = Color(EMERALD_800, 0.98)
	var sb := _base(bg, RADIUS_SM, Color(BRASS, 0.55), 1)
	sb.border_width_bottom = 3
	EKShadow.apply(sb, 0.18, 1.1)
	return sb

static func apply_selector(c: Control, font: Font = null, size: int = 24) -> void:
	c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, TOUCH_MIN)
	c.add_theme_font_size_override("font_size", size)
	if font != null:
		c.add_theme_font_override("font", font)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		c.add_theme_stylebox_override(state, field(state))
	c.add_theme_color_override("font_color", CREAM)
	c.add_theme_color_override("font_hover_color", Color.WHITE)
	c.add_theme_color_override("font_pressed_color", CREAM)
	c.add_theme_color_override("font_disabled_color", Color(CREAM_MUTED, 0.6))
	if c is LineEdit:
		(c as LineEdit).alignment = HORIZONTAL_ALIGNMENT_CENTER
		(c as LineEdit).text_direction = Control.TEXT_DIRECTION_RTL

static func apply_label(l: Label, size: int, bold_font: Font = null, muted: bool = false) -> void:
	l.text_direction = Control.TEXT_DIRECTION_RTL
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", CREAM_MUTED if muted else CREAM)
	l.add_theme_color_override("font_shadow_color", Color(0.12, 0.05, 0.02, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("line_spacing", 6)
	if bold_font != null:
		l.add_theme_font_override("font", bold_font)
