class_name EKPartyBackground
extends Control
## v1.17 dark-wood classic: luxurious leather-rim oval poker table,
## deep green felt, brass pinstripe. No balloons/confetti (Hosein:
## v1.16 felt childish). Original procedural art only.

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 97:
		var a := TAU * float(i) / 96.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	draw_rect(Rect2(0, 0, w, h), Color(0.10, 0.055, 0.03))
	var plank_h := 132.0
	var y := 0.0
	var row := 0
	while y < h:
		var base := Color(0.16, 0.09, 0.045).lerp(Color(0.21, 0.12, 0.06), float(row % 3) / 2.0)
		draw_rect(Rect2(0, y, w, plank_h), base)
		draw_line(Vector2(0, y + plank_h - 2), Vector2(w, y + plank_h - 2), Color(0.05, 0.025, 0.012, 0.85), 4.0)
		for g in 3:
			var gy := y + 30.0 + float(g) * 36.0
			var pts := PackedVector2Array()
			for i in 25:
				var x := w * float(i) / 24.0
				pts.append(Vector2(x, gy + sin(x * 0.016 + float(row * 3 + g)) * 3.0))
			draw_polyline(pts, Color(0.07, 0.04, 0.02, 0.35), 2.0, true)
		y += plank_h
		row += 1
	var c := Vector2(w * 0.5, h * 0.47)
	var rx := w * 0.545
	var ry := h * 0.455
	draw_colored_polygon(_ellipse(c + Vector2(0, 16), rx, ry), Color(0, 0, 0, 0.45))
	draw_colored_polygon(_ellipse(c, rx, ry), Color(0.23, 0.12, 0.06))
	draw_colored_polygon(_ellipse(c, rx * 0.965, ry * 0.975), Color(0.32, 0.18, 0.09))
	draw_colored_polygon(_ellipse(c, rx * 0.93, ry * 0.95), Color(0.20, 0.10, 0.05))
	for i in 72:
		var a := TAU * float(i) / 72.0
		var p := c + Vector2(cos(a) * rx * 0.948, sin(a) * ry * 0.962)
		draw_circle(p, 2.2, Color(0.85, 0.68, 0.38, 0.55))
	draw_polyline(_ellipse(c, rx * 0.905, ry * 0.932), Color(0.72, 0.55, 0.28, 0.9), 3.0, true)
	draw_colored_polygon(_ellipse(c, rx * 0.895, ry * 0.925), Color(0.045, 0.23, 0.16))
	for i in 22:
		var t := float(i) / 21.0
		draw_colored_polygon(_ellipse(c, rx * lerpf(0.88, 0.20, t), ry * lerpf(0.91, 0.22, t)), Color(0.35, 0.75, 0.55, 0.012))
	var ec := c + Vector2(0, ry * 0.06)
	var ink := Color(0.85, 0.70, 0.40, 0.13)
	draw_arc(ec, rx * 0.30, 0, TAU, 64, ink, 3.0, true)
	for s in [-1.0, 1.0]:
		var ear := ec + Vector2(s * rx * 0.20, -ry * 0.13)
		draw_polyline(PackedVector2Array([ear + Vector2(-rx * 0.09, ry * 0.05), ear + Vector2(s * rx * 0.02, -ry * 0.09), ear + Vector2(rx * 0.10, ry * 0.04)]), ink, 3.0, true)
		draw_arc(ec + Vector2(s * rx * 0.11, -ry * 0.015), rx * 0.035, 0, TAU, 24, ink, 3.0, true)
	draw_arc(ec + Vector2(0, ry * 0.055), rx * 0.07, 0.15 * PI, 0.85 * PI, 24, ink, 3.0, true)
	for i in 10:
		var t := float(i) / 9.0
		draw_rect(Rect2(0, 0, w, lerpf(90.0, 8.0, t)), Color(0, 0, 0, 0.035))
		draw_rect(Rect2(0, h - lerpf(90.0, 8.0, t), w, lerpf(90.0, 8.0, t)), Color(0, 0, 0, 0.045))
