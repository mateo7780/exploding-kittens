class_name EKKittenGauge
extends Control
## v1.15 kitten-chance indicator, designed as a slim ring that sits
## between/above the centre piles: hairline track, gold->red arc by
## danger, percent in the middle, tiny «شانس گربه» caption under it.
## No bar, no repetitive sentence — the ring IS the indicator.

var percent := 0
var _label: Label
var _caption: Label


func _init(p_size := Vector2(104, 104)) -> void:
	custom_minimum_size = p_size
	size = p_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.text_direction = Control.TEXT_DIRECTION_RTL
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_color_override("font_color",
		Color(0.98, 0.95, 0.88))
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.offset_bottom = -18
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_caption = Label.new()
	_caption.text = "شانس گربه"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.text_direction = Control.TEXT_DIRECTION_RTL
	_caption.add_theme_font_size_override("font_size", 16)
	_caption.add_theme_color_override("font_color",
		Color(0.98, 0.95, 0.88, 0.72))
	_caption.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_caption.offset_top = -24
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption)
	set_percent(0, "٪۰")


func set_percent(p: int, fa_text: String) -> void:
	percent = clampi(p, 0, 100)
	if _label != null:
		_label.text = fa_text
	queue_redraw()


func danger_color() -> Color:
	var t := clampf(float(percent) / 55.0, 0.0, 1.0)
	return Color(0.45, 0.85, 0.55).lerp(Color(0.96, 0.30, 0.16), t)


func _draw() -> void:
	var c := Vector2(size.x * 0.5, (size.y - 18.0) * 0.5)
	var r := minf(size.x, size.y - 18.0) * 0.5 - 7.0
	if r < 12.0:
		return
	# Soft disc so the ring reads over the felt and pile edges.
	draw_circle(c, r + 6.0, Color(0.05, 0.09, 0.07, 0.88))
	draw_arc(c, r, 0.0, TAU, 64, Color(1, 1, 1, 0.14), 7.0, true)
	if percent > 0:
		var start := -PI * 0.5
		var sweep := TAU * float(percent) / 100.0
		draw_arc(c, r, start, start + sweep, 64,
			danger_color(), 7.0, true)
		var end := c + Vector2(cos(start + sweep),
			sin(start + sweep)) * r
		draw_circle(end, 5.0, danger_color())
