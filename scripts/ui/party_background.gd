class_name EKPartyBackground
extends Control
## v1.16 official-style party table: warm wooden planks, grain,
## knots, confetti and balloons. Original procedural art only.

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	# Warm planks.
	var plank_h := 118.0
	var y := 0.0
	var row := 0
	while y < h:
		var base := Color(0.62, 0.34, 0.16).lerp(Color(0.72, 0.42, 0.20), float(row % 3) / 2.0)
		draw_rect(Rect2(0, y, w, plank_h), base)
		draw_rect(Rect2(0, y, w, 5), Color(1, 0.85, 0.55, 0.16))
		draw_line(Vector2(0, y + plank_h - 2), Vector2(w, y + plank_h - 2), Color(0.30, 0.15, 0.06, 0.75), 4.0)
		# Grain waves + joints + nails.
		for g in 4:
			var gy := y + 22.0 + float(g) * 25.0
			var pts := PackedVector2Array()
			for i in 25:
				var x := w * float(i) / 24.0
				pts.append(Vector2(x, gy + sin(x * 0.018 + float(row * 3 + g)) * 3.0))
			draw_polyline(pts, Color(0.42, 0.20, 0.08, 0.28), 2.0, true)
		var joint := fposmod(float(row * 271), w)
		draw_line(Vector2(joint, y + 4), Vector2(joint, y + plank_h - 4), Color(0.30, 0.15, 0.06, 0.55), 3.0)
		for nx in [18.0, w - 18.0]:
			draw_circle(Vector2(nx, y + plank_h * 0.5), 5.0, Color(0.35, 0.18, 0.08, 0.8))
			draw_circle(Vector2(nx - 1.5, y + plank_h * 0.5 - 1.5), 1.6, Color(1, 0.8, 0.5, 0.7))
		# Occasional knot.
		if row % 3 == 1:
			var k := Vector2(fposmod(float(row * 173 + 120), w - 80.0) + 40.0, y + 62.0)
			for r in [16.0, 11.0, 6.0]:
				draw_arc(k, r, 0, TAU, 32, Color(0.38, 0.18, 0.07, 0.45), 2.5, true)
		y += plank_h
		row += 1
	# Centre warm light + vignette edges.
	for i in 18:
		var t := float(i) / 17.0
		draw_circle(Vector2(w * 0.5, h * 0.43), lerpf(w * 0.72, w * 0.18, t), Color(1.0, 0.72, 0.32, 0.012))
	draw_rect(Rect2(0, 0, w, 54), Color(0.18, 0.07, 0.02, 0.20))
	draw_rect(Rect2(0, h - 64, w, 64), Color(0.18, 0.07, 0.02, 0.24))
	# Deterministic confetti.
	var cols := [Color(0.1, 0.75, 0.95), Color(1, 0.25, 0.55), Color(1, 0.78, 0.15), Color(0.35, 0.9, 0.35), Color(0.65, 0.35, 1)]
	for i in 90:
		var px := fposmod(float(i * 197 + 41), w)
		var py := fposmod(float(i * 149 + 67), h)
		var c: Color = cols[i % cols.size()]
		c.a = 0.72
		var a := float(i) * 0.73
		var d := Vector2(cos(a), sin(a)) * 7.0
		var n := Vector2(-d.y, d.x) * 0.38
		var p := Vector2(px, py)
		draw_colored_polygon(PackedVector2Array([p - d - n, p + d - n, p + d + n, p - d + n]), c)
	# Balloons at edges (never centre).
	_balloon(Vector2(w - 48, h * 0.30), Color(1, 0.48, 0.08), 42.0)
	_balloon(Vector2(34, h * 0.62), Color(0.25, 0.85, 0.25), 36.0)
	_balloon(Vector2(w - 30, h * 0.68), Color(0.92, 0.12, 0.20), 32.0)

func _balloon(c: Vector2, col: Color, r: float) -> void:
	draw_circle(c + Vector2(3, 5), r, Color(0, 0, 0, 0.18))
	draw_circle(c, r, col)
	draw_circle(c + Vector2(-r * 0.35, -r * 0.35), r * 0.22, Color(1, 1, 1, 0.45))
	var knot := c + Vector2(0, r + 4)
	draw_colored_polygon(PackedVector2Array([knot + Vector2(-7, 0), knot + Vector2(7, 0), knot + Vector2(0, 12)]), col.darkened(0.15))
	var pts := PackedVector2Array()
	for i in 17:
		var t := float(i) / 16.0
		pts.append(knot + Vector2(sin(t * 9.0) * 8.0, 12.0 + t * 86.0))
	draw_polyline(pts, Color(1, 1, 1, 0.55), 2.0, true)
