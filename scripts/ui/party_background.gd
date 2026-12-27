class_name EKPartyBackground
extends Control
## v1.28 graphics polish: walnut planks with grain and knots, warm
## top light, stitched leather rim with brass rivets, deep green
## felt with fibre speckle and inner shadow, vignette. Mature and
## physical (Hearthstone-style diegetic table), never childish.
## Original procedural art only; deterministic (no per-frame cost).

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 97:
		var a := TAU * float(i) / 96.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

func _hash(n: int) -> float:
	# Deterministic 0..1 from an integer (stable felt/wood texture).
	var x := sin(float(n) * 127.1 + 311.7) * 43758.5453
	return x - floor(x)

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	# --- walnut floor: planks, grain, knots, plank shadow gaps ---
	draw_rect(Rect2(0, 0, w, h), Color(0.09, 0.045, 0.022))
	var plank_h := 118.0
	var y := 0.0
	var row := 0
	while y < h:
		var tone := _hash(row * 7 + 1)
		var base := Color(0.17, 0.095, 0.045).lerp(
			Color(0.24, 0.14, 0.07), tone)
		draw_rect(Rect2(0, y, w, plank_h), base)
		# Warm light wash, brighter toward the top of each plank.
		draw_rect(Rect2(0, y, w, plank_h * 0.35),
			Color(1.0, 0.78, 0.48, 0.05))
		draw_rect(Rect2(0, y + plank_h * 0.8, w, plank_h * 0.2),
			Color(0, 0, 0, 0.16))
		# Grain: many wavy darker/lighter streaks.
		for g in 9:
			var gy := y + 8.0 + float(g) * (plank_h - 16.0) / 8.0 \
				+ (_hash(row * 31 + g) - 0.5) * 6.0
			var pts := PackedVector2Array()
			for i in 33:
				var x := w * float(i) / 32.0
				pts.append(Vector2(x, gy + sin(x * 0.011
					+ float(row * 5 + g * 2)) * 3.5
					+ sin(x * 0.045 + float(g)) * 1.2))
			var dark := g % 3 != 0
			draw_polyline(pts, Color(0.06, 0.03, 0.014, 0.34) if dark
				else Color(0.42, 0.26, 0.13, 0.30),
				1.6 if dark else 2.4, true)
		# Occasional knot with growth rings.
		if _hash(row * 13 + 4) > 0.45:
			var kx := w * (0.12 + 0.76 * _hash(row * 17 + 2))
			var ky := y + plank_h * (0.3 + 0.4 * _hash(row * 19 + 3))
			for ring in 4:
				var rr := 16.0 - float(ring) * 3.6
				draw_arc(Vector2(kx, ky), rr, 0, TAU, 28,
					Color(0.07, 0.035, 0.016, 0.5), 1.8, true)
			draw_circle(Vector2(kx, ky), 3.2, Color(0.05, 0.025, 0.01, 0.8))
		# Plank gap + top highlight line.
		draw_rect(Rect2(0, y + plank_h - 3, w, 3),
			Color(0.03, 0.015, 0.006, 0.9))
		draw_line(Vector2(0, y + 1), Vector2(w, y + 1),
			Color(1.0, 0.82, 0.55, 0.10), 1.5, true)
		# Butt joints, staggered per row.
		var jx := w * fmod(0.23 + float(row) * 0.37, 1.0)
		draw_line(Vector2(jx, y + 2), Vector2(jx, y + plank_h - 3),
			Color(0.03, 0.015, 0.006, 0.65), 2.5, true)
		y += plank_h
		row += 1
	# --- table body ---
	var c := Vector2(w * 0.5, h * 0.47)
	var rx := w * 0.545
	var ry := h * 0.455
	# Soft cast shadow on the floor (layered, offset down).
	for i in 5:
		var t := float(i) / 4.0
		draw_colored_polygon(_ellipse(c + Vector2(0, 14.0 + t * 16.0),
			rx * (1.0 + t * 0.02), ry * (1.0 + t * 0.02)),
			Color(0, 0, 0, 0.16 - t * 0.03))
	# Walnut rim with vertical light gradient (lit top, dark base).
	draw_colored_polygon(_ellipse(c, rx, ry), Color(0.20, 0.105, 0.05))
	draw_colored_polygon(_ellipse(c + Vector2(0, -ry * 0.012),
		rx * 0.985, ry * 0.99), Color(0.30, 0.17, 0.085))
	draw_colored_polygon(_ellipse(c + Vector2(0, -ry * 0.02),
		rx * 0.965, ry * 0.978), Color(0.36, 0.21, 0.105))
	# Rim wood grain arcs following the oval.
	for g in 5:
		var gr := 0.975 - float(g) * 0.008
		draw_polyline(_ellipse(c, rx * gr, ry * (gr + 0.004)),
			Color(0.12, 0.06, 0.028, 0.35), 1.6, true)
	# Leather band.
	draw_colored_polygon(_ellipse(c, rx * 0.945, ry * 0.958),
		Color(0.23, 0.115, 0.065))
	draw_colored_polygon(_ellipse(c + Vector2(0, -ry * 0.008),
		rx * 0.932, ry * 0.95), Color(0.29, 0.15, 0.085))
	# Leather creases: short radial strokes.
	for i in 90:
		var a := TAU * float(i) / 90.0
		var p1 := c + Vector2(cos(a) * rx * 0.918, sin(a) * ry * 0.936)
		var p2 := c + Vector2(cos(a) * rx * 0.94, sin(a) * ry * 0.955)
		draw_line(p1, p2, Color(0.10, 0.05, 0.025, 0.28), 1.4, true)
	# Stitching: two dashed cream seams around the leather.
	for seam in [0.905, 0.938]:
		var dashes := 110
		for i in dashes:
			var a0 := TAU * float(i) / float(dashes)
			var a1 := a0 + TAU / float(dashes) * 0.55
			var p1 := c + Vector2(cos(a0) * rx * seam,
				sin(a0) * ry * (seam + 0.016))
			var p2 := c + Vector2(cos(a1) * rx * seam,
				sin(a1) * ry * (seam + 0.016))
			draw_line(p1 + Vector2(0, 1.2), p2 + Vector2(0, 1.2),
				Color(0, 0, 0, 0.35), 2.6, true)
			draw_line(p1, p2, Color(0.88, 0.76, 0.55, 0.55), 2.0, true)
	# Brass rivets with highlight + shadow, evenly spaced.
	for i in 36:
		var a := TAU * float(i) / 36.0 + 0.04
		var p := c + Vector2(cos(a) * rx * 0.922, sin(a) * ry * 0.942)
		draw_circle(p + Vector2(1.2, 1.8), 5.2, Color(0, 0, 0, 0.45))
		draw_circle(p, 5.0, Color(0.62, 0.47, 0.24))
		draw_circle(p + Vector2(-1.4, -1.6), 2.6,
			Color(0.95, 0.80, 0.48))
		draw_circle(p + Vector2(-2.0, -2.4), 1.1,
			Color(1.0, 0.95, 0.78))
	# Brass pinstripe between leather and felt.
	draw_polyline(_ellipse(c, rx * 0.898, ry * 0.918),
		Color(0.78, 0.62, 0.32, 0.95), 3.0, true)
	draw_polyline(_ellipse(c, rx * 0.892, ry * 0.912),
		Color(0.35, 0.25, 0.11, 0.8), 1.6, true)
	# --- deep green felt ---
	draw_colored_polygon(_ellipse(c, rx * 0.888, ry * 0.908),
		Color(0.04, 0.21, 0.145))
	# Warm pool of light from above (centre brighter).
	for i in 26:
		var t := float(i) / 25.0
		draw_colored_polygon(_ellipse(c + Vector2(0, -ry * 0.05 * t),
			rx * lerpf(0.88, 0.16, t), ry * lerpf(0.90, 0.18, t)),
			Color(0.45, 0.80, 0.58, 0.014))
	# Felt fibre speckle (deterministic, clipped by ellipse test).
	for i in 900:
		var px := _hash(i * 3 + 11) * 2.0 - 1.0
		var py := _hash(i * 5 + 23) * 2.0 - 1.0
		if px * px + py * py > 0.96:
			continue
		var p := c + Vector2(px * rx * 0.875, py * ry * 0.895)
		var light := _hash(i * 7 + 5) > 0.5
		draw_circle(p, 1.15, Color(0.55, 0.85, 0.65, 0.10) if light
			else Color(0.0, 0.05, 0.03, 0.16))
	# Inner shadow where felt meets the rim (depth).
	for i in 6:
		var t := float(i) / 5.0
		draw_polyline(_ellipse(c, rx * lerpf(0.888, 0.862, t),
			ry * lerpf(0.908, 0.884, t)),
			Color(0, 0, 0, 0.16 - t * 0.024), 4.0, true)
	# Engraved cat emblem, faint in the felt.
	var ec := c + Vector2(0, ry * 0.06)
	var ink := Color(0.85, 0.70, 0.40, 0.12)
	draw_arc(ec, rx * 0.30, 0, TAU, 64, ink, 3.0, true)
	for s in [-1.0, 1.0]:
		var ear := ec + Vector2(s * rx * 0.20, -ry * 0.13)
		draw_polyline(PackedVector2Array([ear + Vector2(-rx * 0.09, ry * 0.05), ear + Vector2(s * rx * 0.02, -ry * 0.09), ear + Vector2(rx * 0.10, ry * 0.04)]), ink, 3.0, true)
		draw_arc(ec + Vector2(s * rx * 0.11, -ry * 0.015), rx * 0.035, 0, TAU, 24, ink, 3.0, true)
	draw_arc(ec + Vector2(0, ry * 0.055), rx * 0.07, 0.15 * PI, 0.85 * PI, 24, ink, 3.0, true)
	# --- vignette + top light falloff ---
	for i in 14:
		var t := float(i) / 13.0
		var inset := lerpf(0.0, 150.0, t)
		var alpha := 0.028
		draw_rect(Rect2(0, 0, w, inset + 12.0), Color(0, 0, 0, alpha * 0.4))
		draw_rect(Rect2(0, h - inset - 12.0, w, inset + 12.0),
			Color(0, 0, 0, alpha))
		draw_rect(Rect2(0, 0, inset * 0.7 + 8.0, h), Color(0, 0, 0, alpha * 0.8))
		draw_rect(Rect2(w - inset * 0.7 - 8.0, 0, inset * 0.7 + 8.0, h),
			Color(0, 0, 0, alpha * 0.8))
	# Warm glow spilling from the top centre.
	for i in 10:
		var t := float(i) / 9.0
		draw_circle(Vector2(w * 0.5, -h * 0.18),
			lerpf(w * 0.95, w * 0.30, t),
			Color(1.0, 0.76, 0.42, 0.016))
