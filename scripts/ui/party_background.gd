class_name EKPartyBackground
extends Control
## v1.30 Phase 2B premium rounded-rectangle table (no oval):
## dark muted emerald matte
## leather playing surface (subtle low-noise grain, no felt
## speckle, no plastic sheen, no visible repeat), dark walnut
## frame with restrained grain, restrained brass accents.
## One warm upper-left light (EKShadow): cast shadow falls
## lower-right, light pool sits upper-left of centre, centre
## stays calm so cards are focal. Playful identity kept via
## the faint engraved cat. Procedural + deterministic, drawn
## once per resize; no textures, no per-frame cost.

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 97:
		var a := TAU * float(i) / 96.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

## v1.30 premium rounded-rectangle table outline. Subtle
## perspective: the top edge is a touch narrower than the
## bottom (far edge), corners generous and matching across
## frame / brass trim / leather layers.
func _table_pts(c: Vector2, half: Vector2, radius: float,
		top_scale := 0.965) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [
		[Vector2(1, -1), -90.0], [Vector2(1, 1), 0.0],
		[Vector2(-1, 1), 90.0], [Vector2(-1, -1), 180.0]]
	for corner in corners:
		var sign_v: Vector2 = corner[0]
		var a0 := deg_to_rad(float(corner[1]))
		var cc := c + Vector2(sign_v.x * (half.x - radius),
			sign_v.y * (half.y - radius))
		if sign_v.y < 0.0:
			cc.x = c.x + (cc.x - c.x) * top_scale
		for i in 13:
			var a := a0 + (PI * 0.5) * float(i) / 12.0
			var pt := cc + Vector2(cos(a), sin(a)) * radius
			if sign_v.y < 0.0:
				pt.x = c.x + (pt.x - c.x) * top_scale
			pts.append(pt)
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
		var base := Color(0.13, 0.075, 0.038).lerp(
			Color(0.18, 0.105, 0.055), tone)
		draw_rect(Rect2(0, y, w, plank_h), base)
		# Warm light wash, brighter toward the top of each plank.
		draw_rect(Rect2(0, y, w, plank_h * 0.35),
			Color(1.0, 0.78, 0.48, 0.05))
		draw_rect(Rect2(0, y + plank_h * 0.8, w, plank_h * 0.2),
			Color(0, 0, 0, 0.16))
		# Grain: many wavy darker/lighter streaks.
		for g in 5: # v1.30 restrained walnut grain
			var gy := y + 10.0 + float(g) * (plank_h - 20.0) / 4.0 \
				+ (_hash(row * 31 + g) - 0.5) * 6.0
			var pts := PackedVector2Array()
			for i in 33:
				var x := w * float(i) / 32.0
				pts.append(Vector2(x, gy + sin(x * 0.011
					+ float(row * 5 + g * 2)) * 3.5
					+ sin(x * 0.045 + float(g)) * 1.2))
			var dark := g % 3 != 0
			draw_polyline(pts, Color(0.06, 0.03, 0.014, 0.20) if dark
				else Color(0.38, 0.24, 0.12, 0.16),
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
	# --- premium rounded-rectangle table (v1.30, no oval) ---
	# Portrait proportions, balanced central space; geometry is
	# background only — seats/piles/hand positions unchanged.
	var c := Vector2(w * 0.5, h * 0.47)
	var half := Vector2(w * 0.485, h * 0.435)
	var rad := minf(w, h) * 0.16 # generous corners
	# Cast shadow on the floor, lower-right (EKShadow light).
	for i in 5:
		var t := float(i) / 4.0
		draw_colored_polygon(_table_pts(
			c + Vector2(5.0 + t * 9.0, 12.0 + t * 15.0),
			half * (1.0 + t * 0.012), rad),
			Color(0.03, 0.02, 0.01, 0.15 - t * 0.026))
	# Walnut frame: layered depth, lit upper-left, dark base.
	draw_colored_polygon(_table_pts(c, half, rad),
		Color(0.135, 0.076, 0.039))
	draw_colored_polygon(_table_pts(c + Vector2(-2, -5),
		half - Vector2(7, 7), rad - 6),
		Color(0.205, 0.118, 0.061))
	draw_colored_polygon(_table_pts(c + Vector2(-2, -7),
		half - Vector2(15, 15), rad - 12),
		Color(0.25, 0.146, 0.076))
	# Restrained walnut grain following the frame.
	for g in 3:
		var inset := 10.0 + float(g) * 9.0
		draw_polyline(_table_pts(c + Vector2(-1, -4),
			half - Vector2(inset, inset), rad - inset * 0.7),
			Color(0.10, 0.055, 0.026, 0.20), 1.3, true)
	# Frame edge light (upper-left) + shade (lower-right).
	draw_polyline(_table_pts(c, half - Vector2(2, 2), rad - 2),
		Color(0.45, 0.30, 0.16, 0.35), 2.0, true)
	# Inner walnut bevel stepping down to the leather.
	var bev_half := half - Vector2(34, 34)
	draw_colored_polygon(_table_pts(c + Vector2(0, -2), bev_half,
		rad - 26), Color(0.185, 0.107, 0.056))
	draw_colored_polygon(_table_pts(c + Vector2(-1, -4),
		bev_half - Vector2(6, 6), rad - 30),
		Color(0.225, 0.132, 0.070))
	# Thin brass trim between frame and leather.
	var trim_half := half - Vector2(46, 46)
	draw_polyline(_table_pts(c, trim_half, rad - 36),
		Color(0.70, 0.55, 0.29, 0.85), 2.2, true)
	draw_polyline(_table_pts(c + Vector2(0, 2.5), trim_half,
		rad - 36), Color(0.30, 0.21, 0.10, 0.55), 1.2, true)
	# Restrained brass rivets along the frame corners/sides.
	for i in 16:
		var t := float(i) / 16.0
		var per := _table_pts(c, half - Vector2(23, 23), rad - 18)
		var p := per[int(t * float(per.size() - 1))]
		draw_circle(p + Vector2(1.0, 1.6), 4.0, Color(0, 0, 0, 0.38))
		draw_circle(p, 3.8, Color(0.58, 0.44, 0.23))
		draw_circle(p + Vector2(-1.1, -1.3), 1.9,
			Color(0.95, 0.80, 0.48))
	# --- dark muted emerald matte leather top ---
	var top_half := half - Vector2(52, 52)
	var top_rad := rad - 40
	draw_colored_polygon(_table_pts(c, top_half, top_rad),
		Color(0.035, 0.165, 0.115))
	# Warm pool of light from the upper-left; centre calm.
	for i in 22:
		var t := float(i) / 21.0
		draw_colored_polygon(_table_pts(
			c + Vector2(-top_half.x * 0.20 * t, -top_half.y * 0.16 * t),
			top_half * lerpf(0.99, 0.30, t),
			maxf(top_rad * lerpf(1.0, 0.4, t), 18.0)),
			Color(0.42, 0.72, 0.52, 0.011))
	# Matte leather grain: short low-contrast creases, low
	# noise, no repeat/speckle/sheen.
	for i in 520:
		var px := _hash(i * 3 + 11) * 2.0 - 1.0
		var py := _hash(i * 5 + 23) * 2.0 - 1.0
		var p := c + Vector2(px * top_half.x * 0.94,
			py * top_half.y * 0.94)
		var ang := _hash(i * 7 + 5) * TAU
		var len := 5.0 + _hash(i * 11 + 7) * 9.0
		var dir := Vector2(cos(ang), sin(ang))
		var light := _hash(i * 13 + 3) > 0.5
		draw_line(p - dir * len * 0.5, p + dir * len * 0.5,
			Color(0.30, 0.55, 0.40, 0.05) if light
			else Color(0.0, 0.045, 0.028, 0.09), 1.3, true)
	# One subtle stitched seam inside the leather edge.
	var seam_pts := _table_pts(c, top_half - Vector2(14, 14),
		top_rad - 12)
	for i in range(0, seam_pts.size() - 1, 2):
		draw_line(seam_pts[i] + Vector2(0.8, 1.2),
			seam_pts[i + 1] + Vector2(0.8, 1.2),
			Color(0, 0, 0, 0.30), 2.2, true)
		draw_line(seam_pts[i], seam_pts[i + 1],
			Color(0.82, 0.70, 0.50, 0.34), 1.7, true)
	# Inner shadow where leather meets frame, deeper lower-right.
	for i in 5:
		var t := float(i) / 4.0
		draw_polyline(_table_pts(c + Vector2(2.0 + t * 2.0, 3.0 + t * 3.0),
			top_half - Vector2(3.0 + t * 7.0, 3.0 + t * 7.0),
			top_rad - 3.0 - t * 6.0),
			Color(0, 0, 0, 0.14 - t * 0.022), 3.5, true)
	# Engraved cat emblem, faint — playful identity, calm centre.
	var ec := c + Vector2(0, top_half.y * 0.10)
	var er := top_half.x * 0.42
	var ink := Color(0.82, 0.68, 0.40, 0.08)
	draw_arc(ec, er, 0, TAU, 64, ink, 3.0, true)
	for sgn in [-1.0, 1.0]:
		var ear := ec + Vector2(sgn * er * 0.62, -er * 0.72)
		draw_polyline(PackedVector2Array([ear + Vector2(-er * 0.28, er * 0.28), ear + Vector2(sgn * er * 0.06, -er * 0.48), ear + Vector2(er * 0.30, er * 0.22)]), ink, 3.0, true)
		draw_arc(ec + Vector2(sgn * er * 0.34, -er * 0.08), er * 0.11, 0, TAU, 24, ink, 3.0, true)
	draw_arc(ec + Vector2(0, er * 0.28), er * 0.22, 0.15 * PI, 0.85 * PI, 24, ink, 3.0, true)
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
