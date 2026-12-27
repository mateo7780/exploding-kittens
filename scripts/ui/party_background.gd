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
## natural paw impressions pressed into the leather as if a cat
## walked across it (Phase 4; the old engraved cat emblem
## painting is gone). Procedural + deterministic, drawn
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

## One natural paw impression pressed into soft leather.
## Irregular lobed pads (never perfect ellipses), each toe with
## its own depth, soft layered indentation: displaced-leather
## bulge catching the upper-left light outside the print, a
## shadowed upper-left inner wall, and a faint lit lower-right
## inner wall. `pressure` 0..1 varies depth/size per step;
## faint steps barely dent the grain.
func _pad_pts(centre: Vector2, rx: float, ry: float, angle: float,
		seed_i: int, lobe: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 28:
		var a := TAU * float(i) / 28.0
		# Organic wobble: two low-frequency lobes + tiny hash noise,
		# deterministic per pad so prints never look stamped.
		var wob := 1.0 + lobe * sin(a * 3.0 + float(seed_i) * 1.7) \
			+ lobe * 0.6 * sin(a * 5.0 - float(seed_i) * 0.9) \
			+ (_hash(seed_i * 41 + i) - 0.5) * 0.05
		# Slightly flattened heel side, fuller front.
		var squash := 1.0 - 0.10 * maxf(sin(a), 0.0)
		pts.append(centre + Vector2(cos(a) * rx * wob,
			sin(a) * ry * wob * squash).rotated(angle))
	return pts

func _draw_pad(centre: Vector2, rx: float, ry: float, angle: float,
		seed_i: int, depth: float) -> void:
	# Displaced leather bulge around the dent: lit toward the
	# upper-left light, shaded opposite, both very faint.
	draw_colored_polygon(_pad_pts(centre + Vector2(-2.2, -2.6),
		rx * 1.22, ry * 1.22, angle, seed_i, 0.05),
		Color(0.42, 0.72, 0.54, 0.06 * depth))
	draw_colored_polygon(_pad_pts(centre + Vector2(2.4, 2.8),
		rx * 1.20, ry * 1.20, angle, seed_i, 0.05),
		Color(0.0, 0.04, 0.026, 0.07 * depth))
	# Soft indentation gradient: wide faint skirt to darker core.
	for layer in 4:
		var t := float(layer) / 3.0
		var sc := lerpf(1.10, 0.72, t)
		draw_colored_polygon(_pad_pts(centre, rx * sc, ry * sc,
			angle, seed_i, 0.07),
			Color(0.0, 0.05, 0.033, (0.04 + 0.06 * t) * depth))
	# Inner walls: shadow upper-left, faint warm catch lower-right.
	draw_colored_polygon(_pad_pts(centre + Vector2(-rx * 0.16, -ry * 0.18),
		rx * 0.62, ry * 0.62, angle, seed_i + 7, 0.06),
		Color(0.0, 0.035, 0.024, 0.085 * depth))
	draw_colored_polygon(_pad_pts(centre + Vector2(rx * 0.20, ry * 0.24),
		rx * 0.55, ry * 0.55, angle, seed_i + 13, 0.06),
		Color(0.50, 0.80, 0.60, 0.05 * depth))
	# Compressed grain creases hugging the dent.
	for k in 5:
		var a := angle + float(k) * TAU / 5.0 \
			+ (_hash(seed_i * 53 + k) - 0.5) * 0.7
		var dir := Vector2(cos(a), sin(a))
		var r0 := Vector2(dir.x * rx, dir.y * ry).length() * 1.12
		var p0 := centre + dir * r0
		var p1 := centre + dir.rotated(0.35) * r0 * 1.28
		draw_line(p0, p1, Color(0.0, 0.04, 0.027, 0.10 * depth),
			1.4, true)

func _draw_paw(centre: Vector2, radius: float, angle: float,
		pressure: float, seed_i: int) -> void:
	# Main pad: three merged lobes, asymmetric; toes in a shallow
	# arc, outer toes smaller and set back, each pressed to a
	# different depth. Toe splay widens slightly with pressure.
	var spread := lerpf(0.92, 1.08, pressure)
	var toes := [
		[Vector2(-0.80, -0.16), 0.24, 0.32, -0.35],
		[Vector2(-0.30, -0.55), 0.27, 0.37, -0.12],
		[Vector2(0.24, -0.60), 0.28, 0.38, 0.10],
		[Vector2(0.74, -0.30), 0.23, 0.31, 0.34],
	]
	for ti in toes.size():
		var toe: Array = toes[ti]
		var local: Vector2 = toe[0]
		local.x *= spread
		var jitter := Vector2(_hash(seed_i * 61 + ti * 3) - 0.5,
			_hash(seed_i * 67 + ti * 5) - 0.5) * radius * 0.10
		var tc := centre + (local * radius).rotated(angle) + jitter
		var tdepth := pressure * (0.65 + 0.5 * _hash(seed_i * 71 + ti))
		_draw_pad(tc, radius * float(toe[1]), radius * float(toe[2]),
			angle + float(toe[3]), seed_i * 4 + ti, tdepth)
	# Main pad lobes: centre lobe deepest, side lobes shallower.
	var lobes := [
		[Vector2(-0.34, 0.42), 0.34, 0.30, 0.75],
		[Vector2(0.34, 0.40), 0.33, 0.29, 0.70],
		[Vector2(0.0, 0.30), 0.46, 0.40, 1.0],
	]
	for li in lobes.size():
		var lobe: Array = lobes[li]
		var local: Vector2 = lobe[0]
		var lc := centre + (local * radius).rotated(angle)
		_draw_pad(lc, radius * float(lobe[1]), radius * float(lobe[2]),
			angle, seed_i * 4 + 20 + li, pressure * float(lobe[3]))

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
	# Natural paw trails: a cat walked across the leather, so
	# prints follow two wandering paths with alternating left /
	# right steps offset from the path, irregular stride, slowly
	# turning heading, and per-step size/pressure variation.
	# Paths hug the calmer margins so the centre piles stay focal.
	# Each entry: [x, y] in leather half-extents, pressure.
	var trails := [
		[[-0.86, 0.78, 0.55], [-0.68, 0.60, 0.85], [-0.74, 0.38, 0.7],
			[-0.58, 0.20, 1.0], [-0.66, -0.02, 0.6], [-0.50, -0.20, 0.9],
			[-0.58, -0.44, 0.75], [-0.42, -0.62, 0.5], [-0.48, -0.84, 0.35]],
		[[0.84, -0.80, 0.35], [0.66, -0.63, 0.7], [0.80, -0.40, 0.5],
			[0.60, -0.24, 0.9], [0.73, -0.03, 0.6], [0.57, 0.15, 0.85],
			[0.66, 0.40, 0.45], [0.50, 0.58, 0.75], [0.58, 0.82, 0.28]],
		[[-0.30, 0.88, 0.45], [-0.10, 0.74, 0.8], [0.08, 0.86, 0.6],
			[0.26, 0.72, 0.35]],
	]
	var step_i := 0
	for trail in trails:
		for si in trail.size():
			var step: Array = trail[si]
			var pos := c + Vector2(float(step[0]) * top_half.x,
				float(step[1]) * top_half.y)
			# Heading from neighbours: the paw points along travel,
			# with a small natural toe-out that alternates by foot.
			var prev: Array = trail[maxi(si - 1, 0)]
			var next: Array = trail[mini(si + 1, trail.size() - 1)]
			var heading := Vector2(
				(float(next[0]) - float(prev[0])) * top_half.x,
				(float(next[1]) - float(prev[1])) * top_half.y)
			var side := 1.0 if si % 2 == 0 else -1.0
			var ang := heading.angle() + PI * 0.5 \
				+ side * (0.10 + 0.12 * _hash(step_i * 37 + 3))
			# Alternate feet sit either side of the path line.
			pos += heading.normalized().orthogonal() * side \
				* (7.0 + 7.0 * _hash(step_i * 43 + 5))
			pos += Vector2(_hash(step_i * 47 + 7) - 0.5,
				_hash(step_i * 59 + 9) - 0.5) * 14.0
			var pressure := float(step[2])
			var radius := (30.0 + 9.0 * pressure) \
				* (0.92 + 0.16 * _hash(step_i * 83 + 1))
			_draw_paw(pos, radius, ang, pressure, step_i + 1)
			step_i += 1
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
