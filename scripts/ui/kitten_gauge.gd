class_name EKKittenGauge
extends Control
## v1.20 unified bomb gauge: speedometer dial integrated on a
## dynamite bundle as ONE object, separate from the cards.
## Higher percent = hotter/redder dynamite, more sparks and glow.
## A subtle dotted line (no arrowhead) connects it to the draw deck.

var percent := 0
## v1.22 depth pass: contact shadow, bevelled dial rim, glass
## highlight, shaded stick sides, band/plate shadows. Heat and
## spark behaviour are unchanged.
const depth_layers := 4
## Point (in this control's local coords) the dotted line runs to —
## the draw-deck top. Vector2.ZERO disables the connector.
var connector_to := Vector2.ZERO
var show_caption := true:
	set(v):
		show_caption = v
		if _caption != null:
			_caption.visible = v
var _label: Label
var _caption: Label
var _t := 0.0

func _init(p_size := Vector2(196, 236)) -> void:
	custom_minimum_size = p_size
	size = p_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption = Label.new()
	_caption.text = "شانس گربه"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.text_direction = Control.TEXT_DIRECTION_RTL
	_caption.add_theme_font_size_override("font_size", 19)
	_caption.add_theme_color_override("font_color", Color(0.92, 0.78, 0.50))
	_caption.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	_caption.add_theme_constant_override("shadow_offset_x", 1)
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	_caption.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_caption.offset_top = 0
	_caption.offset_bottom = 26
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.text_direction = Control.TEXT_DIRECTION_RTL
	_label.add_theme_font_size_override("font_size", 27)
	_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_label.offset_top = -52
	_label.offset_bottom = -14
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	set_percent(0, "٪۰")

func set_percent(p: int, fa_text: String) -> void:
	percent = clampi(p, 0, 100)
	if _label != null:
		_label.text = fa_text
	queue_redraw()

## 0 = cold, 1 = red-hot. v1.21: full heat by 50% and a floor so
## even ~27% (Hosein's screenshot) visibly glows/sparks.
func heat_level() -> float:
	if percent <= 0:
		return 0.0
	return clampf(0.18 + float(percent) / 55.0, 0.0, 1.0)

func spark_count() -> int:
	return int(round(heat_level() * 24.0))

func danger_color() -> Color:
	var t := clampf(float(percent) / 55.0, 0.0, 1.0)
	return Color(0.25, 0.55, 0.35).lerp(Color(0.78, 0.16, 0.10), t)

func _process(delta: float) -> void:
	# Animate sparks/glow only when hot enough to matter (POCO-cheap).
	if percent >= 5 and is_visible_in_tree():
		_t += delta
		queue_redraw()

func _draw() -> void:
	var heat := heat_level()
	var cx := size.x * 0.5
	var dial_c := Vector2(cx, size.y * 0.40)
	var r := minf(size.x, size.y) * 0.27
	if r < 24.0:
		return
	# Dotted connector to the draw deck — dots only, NO arrowhead.
	if connector_to != Vector2.ZERO:
		var from := Vector2(cx, size.y - 6.0)
		var dist := from.distance_to(connector_to)
		var steps := maxi(2, int(dist / 15.0))
		for i in range(1, steps):
			var p := from.lerp(connector_to, float(i) / float(steps))
			draw_circle(p, 3.2, Color(0.85, 0.70, 0.42, 0.75))
	# Heat glow behind the whole unified object.
	if heat > 0.05:
		for i in 4:
			var pulse := 1.0 + 0.06 * sin(_t * 6.0 + float(i))
			var gr := r * (1.85 - float(i) * 0.30) * pulse
			draw_circle(Vector2(cx, size.y * 0.52), gr,
				Color(1.0, 0.36, 0.08, 0.22 * heat * (1.0 - float(i) * 0.20)))
	# Dynamite bundle: three sticks forming the base; the dial sits
	# on them so gauge + dynamite read as one natural object.
	var stick_top := dial_c.y + r * 0.42
	var stick_bottom := size.y - 10.0
	var stick_w := size.x * 0.20
	var cold := Color(0.50, 0.18, 0.13)
	var hot := Color(1.0, 0.34, 0.08)
	var stick_col := cold.lerp(hot, heat)
	# v1.22 contact shadow under the whole bundle.
	for s in 3:
		var sh := Rect2(cx - stick_w * 1.62 + 5.0 + float(s) * 3.0,
			stick_top + 8.0 + float(s) * 4.0, stick_w * 3.24,
			stick_bottom - stick_top)
		draw_rect(sh, Color(0, 0, 0, 0.16 - float(s) * 0.04))
	for i in 3:
		var x := cx + float(i - 1) * (stick_w + 5.0) - stick_w * 0.5
		var rect := Rect2(x, stick_top, stick_w, stick_bottom - stick_top)
		draw_rect(rect, Color(0, 0, 0, 0.25))
		rect.position.y -= 3.0
		draw_rect(rect, stick_col)
		# Rounded cap + highlight + heat core.
		draw_circle(Vector2(x + stick_w * 0.5, rect.position.y + 2.0),
			stick_w * 0.5, stick_col.lightened(0.12))
		draw_arc(Vector2(x + stick_w * 0.5, rect.position.y + 2.0),
			stick_w * 0.5 - 2.0, PI * 1.05, PI * 1.75, 16,
			Color(1, 1, 1, 0.30), 3.0, true)
		draw_rect(Rect2(x + 3.0, rect.position.y + 6.0, 5.0,
			rect.size.y - 12.0), Color(1, 1, 1, 0.16))
		# v1.22 shaded right side: sticks read as cylinders.
		draw_rect(Rect2(x + stick_w - 7.0, rect.position.y + 4.0, 7.0,
			rect.size.y - 8.0), Color(0, 0, 0, 0.28))
		draw_rect(Rect2(x + stick_w - 11.0, rect.position.y + 4.0, 4.0,
			rect.size.y - 8.0), Color(0, 0, 0, 0.14))
		if heat > 0.10:
			draw_rect(Rect2(x + stick_w * 0.22, rect.position.y + 8.0,
				stick_w * 0.56, rect.size.y - 16.0),
				Color(1.0, 0.58, 0.14, 0.62 * heat))
			draw_rect(Rect2(x + stick_w * 0.38, rect.position.y + 12.0,
				stick_w * 0.24, rect.size.y - 24.0),
				Color(1.0, 0.85, 0.35, 0.55 * heat))
	# Brass bands tying the bundle together.
	for fy in [0.30, 0.78]:
		var by := lerpf(stick_top, stick_bottom, fy)
		# v1.22 band drop shadow + bottom shade for depth.
		draw_rect(Rect2(cx - stick_w * 1.62 + 2.0, by + 4.0,
			stick_w * 3.24, 13.0), Color(0, 0, 0, 0.30))
		draw_rect(Rect2(cx - stick_w * 1.62, by, stick_w * 3.24, 13.0),
			Color(0.62, 0.47, 0.24))
		draw_rect(Rect2(cx - stick_w * 1.62, by, stick_w * 3.24, 3.0),
			Color(0.88, 0.72, 0.42))
		draw_rect(Rect2(cx - stick_w * 1.62, by + 10.0, stick_w * 3.24, 3.0),
			Color(0.30, 0.21, 0.09))
	# Dial integrated on top of the bundle.
	# v1.22 layered shadow + bevelled brass rim (dark base ring,
	# lit top arc, shaded bottom arc) so the dial sits proud.
	draw_circle(dial_c + Vector2(4, 9), r + 8.0, Color(0, 0, 0, 0.30))
	draw_circle(dial_c + Vector2(2, 6), r + 7.0, Color(0, 0, 0, 0.28))
	draw_circle(dial_c, r + 6.0, Color(0.09, 0.06, 0.045))
	draw_arc(dial_c, r + 4.0, PI * 0.95, PI * 1.95, 40,
		Color(1.0, 0.88, 0.55, 0.55), 3.0, true)
	draw_arc(dial_c, r + 4.0, PI * 0.05, PI * 0.85, 40,
		Color(0, 0, 0, 0.45), 3.0, true)
	draw_arc(dial_c, r + 6.0, 0, TAU, 64,
		Color(0.85, 0.45, 0.20).lerp(Color(1.0, 0.55, 0.15), heat)
			if heat > 0.55 else Color(0.78, 0.62, 0.32), 4.0, true)
	var start := PI * 0.78
	var sweep := PI * 1.44
	var zones := [[0.0, 0.45, Color(0.25, 0.55, 0.35)],
		[0.45, 0.75, Color(0.82, 0.62, 0.25)],
		[0.75, 1.0, Color(0.78, 0.16, 0.10)]]
	for z in zones:
		draw_arc(dial_c, r - 9.0, start + sweep * float(z[0]),
			start + sweep * float(z[1]), 32, z[2] as Color, 16.0, true)
	for i in 11:
		var a := start + sweep * float(i) / 10.0
		var p1 := dial_c + Vector2(cos(a), sin(a)) * (r - 22.0)
		var p2 := dial_c + Vector2(cos(a), sin(a)) * (r - 14.0)
		draw_line(p1, p2, Color(0.88, 0.74, 0.46, 0.85), 2.5, true)
	var na := start + sweep * float(percent) / 100.0
	var tip := dial_c + Vector2(cos(na), sin(na)) * (r - 20.0)
	var side := Vector2(-sin(na), cos(na)) * 6.5
	# v1.22 needle drop shadow + glass highlight over the dial.
	draw_colored_polygon(PackedVector2Array([tip + Vector2(3, 4),
		dial_c + side + Vector2(3, 4), dial_c - side + Vector2(3, 4)]),
		Color(0, 0, 0, 0.35))
	draw_colored_polygon(PackedVector2Array([tip, dial_c + side,
		dial_c - side]), Color(0.88, 0.68, 0.34))
	draw_circle(dial_c + Vector2(2, 3), 10.5, Color(0, 0, 0, 0.35))
	draw_circle(dial_c, 10.5, Color(0.82, 0.65, 0.33))
	draw_circle(dial_c + Vector2(-3, -3), 4.0, Color(1, 0.95, 0.80, 0.8))
	draw_circle(dial_c, 4.5, Color(1, 1, 1))
	draw_arc(dial_c, r - 4.0, PI * 1.08, PI * 1.62, 32,
		Color(1, 1, 1, 0.20), 7.0, true)
	draw_arc(dial_c, r - 13.0, PI * 1.15, PI * 1.50, 24,
		Color(1, 1, 1, 0.10), 12.0, true)
	# v1.28 dial depth: inner shadow crescent at the bottom of the
	# glass, four brass screws on the rim, stronger glass sweep.
	draw_arc(dial_c, r - 16.0, PI * 0.12, PI * 0.88, 32,
		Color(0, 0, 0, 0.30), 9.0, true)
	draw_arc(dial_c, r - 6.0, PI * 1.02, PI * 1.70, 36,
		Color(1, 1, 1, 0.16), 10.0, true)
	for si in 4:
		var sa := PI * 0.25 + float(si) * PI * 0.5
		var sp2 := dial_c + Vector2(cos(sa), sin(sa)) * (r + 1.0)
		draw_circle(sp2 + Vector2(0.8, 1.2), 4.0, Color(0, 0, 0, 0.45))
		draw_circle(sp2, 3.8, Color(0.70, 0.54, 0.28))
		draw_circle(sp2 + Vector2(-1.0, -1.2), 1.7,
			Color(0.98, 0.86, 0.54))
		draw_line(sp2 + Vector2(-2.2, 0), sp2 + Vector2(2.2, 0),
			Color(0.30, 0.21, 0.09, 0.9), 1.4, true)
	# Fuse curling from the bundle top beside the dial, sparking
	# harder as percent rises.
	var fuse_base := Vector2(cx + stick_w * 1.45, stick_top + 4.0)
	var fuse_pts := PackedVector2Array()
	for i in 13:
		var t := float(i) / 12.0
		fuse_pts.append(fuse_base + Vector2(
			sin(t * PI * 1.4) * 14.0 + t * 16.0, -t * r * 0.95))
	draw_polyline(fuse_pts, Color(0.55, 0.42, 0.28), 4.5, true)
	var fuse_tip := fuse_pts[fuse_pts.size() - 1]
	var sparks := spark_count()
	for i in sparks:
		var ang := _t * (2.2 + float(i % 5) * 0.7) + float(i) * 2.399
		var rad := 6.0 + fmod(_t * 26.0 + float(i) * 7.0, 20.0)
		var sp := fuse_tip + Vector2(cos(ang), sin(ang)) * rad
		draw_line(fuse_tip, sp, Color(1.0, 0.72, 0.25, 0.95), 3.0, true)
		draw_circle(sp, 3.4, Color(1.0, 0.88, 0.50))
	if sparks > 0:
		draw_circle(fuse_tip, 8.0 + heat * 7.0, Color(1.0, 0.55, 0.12, 0.45))
		draw_circle(fuse_tip, 5.0 + heat * 4.5, Color(1.0, 0.65, 0.18, 0.95))
		draw_circle(fuse_tip, 2.6, Color(1.0, 0.92, 0.70))
	# Percent plate across the bundle.
	var plate := Rect2(cx - 42, size.y - 54, 84, 40)
	# v1.22 plate shadow + top light edge.
	draw_rect(Rect2(plate.position + Vector2(3, 5), plate.size),
		Color(0, 0, 0, 0.38))
	draw_rect(plate, Color(0.09, 0.06, 0.04, 0.96))
	draw_line(plate.position + Vector2(2, 1.5),
		plate.position + Vector2(plate.size.x - 2, 1.5),
		Color(1, 0.90, 0.62, 0.45), 2.0, true)
	draw_rect(plate, Color(0.78, 0.62, 0.32).lerp(
		Color(1.0, 0.45, 0.15), heat), false, 2.5)
	# v1.28 brass screws pinning the percent plate.
	for px in [plate.position.x + 7.0, plate.position.x + plate.size.x - 7.0]:
		for py in [plate.position.y + 7.0,
				plate.position.y + plate.size.y - 7.0]:
			draw_circle(Vector2(px, py), 2.8, Color(0.72, 0.56, 0.30))
			draw_circle(Vector2(px - 0.8, py - 0.9), 1.2,
				Color(0.99, 0.88, 0.58))
