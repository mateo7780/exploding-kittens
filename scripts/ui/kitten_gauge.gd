class_name EKKittenGauge
extends Control
## v1.16 speedometer kitten-chance gauge (official-style):
## white dial, green/yellow/red zones, needle, percent plate.

var percent := 0
var _label: Label
var _caption: Label

func _init(p_size := Vector2(150, 132)) -> void:
	custom_minimum_size = p_size
	size = p_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption = Label.new()
	_caption.text = "شانس گربه"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.text_direction = Control.TEXT_DIRECTION_RTL
	_caption.add_theme_font_size_override("font_size", 17)
	_caption.add_theme_color_override("font_color", Color(0.55, 0.16, 0.08))
	_caption.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_caption.offset_top = 0
	_caption.offset_bottom = 24
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.text_direction = Control.TEXT_DIRECTION_RTL
	_label.add_theme_font_size_override("font_size", 25)
	_label.add_theme_color_override("font_color", Color(0.82, 0.12, 0.10))
	_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_label.offset_top = -34
	_label.offset_bottom = 0
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	set_percent(0, "٪۰")

func set_percent(p: int, fa_text: String) -> void:
	percent = clampi(p, 0, 100)
	if _label != null:
		_label.text = fa_text
	queue_redraw()

func danger_color() -> Color:
	var t := clampf(float(percent) / 55.0, 0.0, 1.0)
	return Color(0.30, 0.80, 0.35).lerp(Color(0.94, 0.18, 0.12), t)

func _draw() -> void:
	var c := Vector2(size.x * 0.5, size.y * 0.58)
	var r := minf(size.x, size.y) * 0.42
	if r < 20.0:
		return
	draw_circle(c + Vector2(0, 5), r + 7.0, Color(0, 0, 0, 0.25))
	draw_circle(c, r + 6.0, Color(0.98, 0.96, 0.92))
	draw_arc(c, r + 6.0, 0, TAU, 64, Color(0.55, 0.30, 0.16), 3.0, true)
	# Zones: 210deg sweep from lower-left to lower-right.
	var start := PI * 0.78
	var sweep := PI * 1.44
	var zones := [[0.0, 0.45, Color(0.35, 0.85, 0.40)], [0.45, 0.75, Color(1, 0.78, 0.18)], [0.75, 1.0, Color(0.94, 0.22, 0.16)]]
	for z in zones:
		draw_arc(c, r - 8.0, start + sweep * float(z[0]), start + sweep * float(z[1]), 32, z[2] as Color, 15.0, true)
	for i in 11:
		var a := start + sweep * float(i) / 10.0
		var p1 := c + Vector2(cos(a), sin(a)) * (r - 20.0)
		var p2 := c + Vector2(cos(a), sin(a)) * (r - 13.0)
		draw_line(p1, p2, Color(0.25, 0.16, 0.10), 2.5, true)
	var na := start + sweep * float(percent) / 100.0
	var tip := c + Vector2(cos(na), sin(na)) * (r - 18.0)
	var side := Vector2(-sin(na), cos(na)) * 6.0
	draw_colored_polygon(PackedVector2Array([tip, c + side, c - side]), Color(0.88, 0.12, 0.10))
	draw_circle(c, 10.0, Color(0.88, 0.12, 0.10))
	draw_circle(c, 4.5, Color(1, 1, 1))
	# Percent plate.
	var plate := Rect2(c.x - 42, size.y - 36, 84, 34)
	draw_rect(plate, Color(1, 1, 1, 0.96))
	draw_rect(plate, Color(0.72, 0.35, 0.18), false, 2.5)
