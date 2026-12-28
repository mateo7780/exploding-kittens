class_name EKDefuseLayer
extends Control
## v1.37 layered defuse stage (Hosein strict rules).
##
## Visual background layer ONLY: mouse_filter is IGNORE and main.gd
## inserts this below the game panel, so the bomb, glow, countdown
## arc and dotted drag path can never block dragging DEFUSE onto
## the discard pile. Fixed UI/piles/hand/buttons all render and
## receive touches above it.
##
## v1.37: the large bomb shows ONLY the dark metallic body, the
## short braided fuse, the outer countdown progress arc and the
## seconds badge at 12 o'clock. The painted inner gauge of the
## sprite (dial, needle, zones, percent, EXPLOSION CHANCE text)
## is covered by option A's large raised brass paw medallion, so
## no gauge/percent is ever visible in the large state. No dotted
## drag path: the player finds DEFUSE and the discard themselves.
## The countdown arc is concentric with the bomb body.

var center := Vector2.ZERO
var radius := 170.0
var fraction := 1.0 # defuse time remaining 0..1
var seconds_text := "۱۰"
var discard_rect := Rect2() # original discard pile rect
var font: Font
var _t := 0.0
var _enter := 0.0

const GOLD := Color(0.98, 0.80, 0.34)
const MEDALLION_PAW_SCALE := 0.72 # paw width / plate diameter

static var _tex: Texture2D = null
static var _loaded := false


static func _sprite() -> Texture2D:
	if not _loaded:
		_loaded = true
		if ResourceLoader.exists("res://assets/gauge/bomb.png"):
			_tex = load("res://assets/gauge/bomb.png") as Texture2D
	return _tex


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false


func set_state(p_center: Vector2, p_radius: float, p_fraction: float,
		p_seconds: String, p_discard: Rect2) -> void:
	center = p_center
	radius = p_radius
	fraction = clampf(p_fraction, 0.0, 1.0)
	seconds_text = p_seconds
	discard_rect = p_discard
	queue_redraw()


func restart_entrance() -> void:
	_enter = 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_enter = minf(1.0, _enter + delta / 0.38)
	queue_redraw()


## Sprite rect: body centre (0.50, 0.69 of the 489x781 crop) sits
## exactly on `center`; body diameter ~0.98 of sprite width.
func sprite_rect() -> Rect2:
	# Body crop of the exact sprite (fuse redrawn short below so
	# it clears the badge/labels, as in the approved mockup):
	# region y 235..781, body centre at 0.557 of region height.
	var w := radius * 1.72
	var h := w * 546.0 / 489.0
	return Rect2(center - Vector2(w * 0.5, h * 0.557), Vector2(w, h))


func badge_center() -> Vector2:
	return center + Vector2(0, -radius)


func fuse_tip() -> Vector2:
	return center + Vector2(-radius * 0.66, -radius * 0.96)


func _ellipse_points(c: Vector2, rx: float, ry: float,
		angle: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 40:
		var a := TAU * float(i) / 40.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(angle))
	return pts


func _draw_raised_ellipse(c: Vector2, rx: float, ry: float,
		angle: float) -> void:
	# Option A relief: contact shadow, dark bevel, layered antique
	# brass with the shared upper-left light and a bright rim.
	draw_colored_polygon(_ellipse_points(c + Vector2(3, 6), rx, ry, angle),
		Color(0, 0, 0, 0.48))
	draw_colored_polygon(_ellipse_points(c, rx * 1.045, ry * 1.045, angle),
		Color(0.16, 0.09, 0.04))
	for i in range(12, 0, -1):
		var t := float(i) / 12.0
		var off := Vector2(-rx * 0.10, -ry * 0.12) * (1.0 - t)
		var col := Color(0.34, 0.20, 0.08).lerp(
			Color(0.83, 0.60, 0.30), 1.0 - t)
		draw_colored_polygon(_ellipse_points(c + off, rx * t, ry * t, angle), col)
	draw_polyline(_ellipse_points(c, rx, ry, angle),
		Color(0.95, 0.74, 0.40, 0.55), 2.0, true)
	draw_arc(c + Vector2(-rx * 0.08, -ry * 0.10), rx * 0.72,
		PI * 1.05, PI * 1.52, 24, Color(1, 0.9, 0.68, 0.28), 3.0, true)


func _pad_points(c: Vector2, w: float, h: float) -> PackedVector2Array:
	# Broad three-lobed main pad from approved option A.
	var raw := [
		Vector2(-0.46, 0.28), Vector2(-0.48, 0.02), Vector2(-0.34, -0.20),
		Vector2(-0.14, -0.34), Vector2(0.02, -0.27), Vector2(0.18, -0.36),
		Vector2(0.36, -0.20), Vector2(0.48, 0.03), Vector2(0.45, 0.28),
		Vector2(0.27, 0.42), Vector2(0.0, 0.36), Vector2(-0.27, 0.42)]
	var pts := PackedVector2Array()
	for q in raw:
		pts.append(c + Vector2(q.x * w, q.y * h))
	return pts


func _draw_raised_pad(c: Vector2, w: float, h: float) -> void:
	draw_colored_polygon(_pad_points(c + Vector2(3, 6), w, h),
		Color(0, 0, 0, 0.48))
	draw_colored_polygon(_pad_points(c, w * 1.045, h * 1.045),
		Color(0.16, 0.09, 0.04))
	for i in range(12, 0, -1):
		var t := float(i) / 12.0
		var off := Vector2(-w * 0.035, -h * 0.045) * (1.0 - t)
		var col := Color(0.34, 0.20, 0.08).lerp(
			Color(0.84, 0.61, 0.31), 1.0 - t)
		draw_colored_polygon(_pad_points(c + off, w * t, h * t), col)
	draw_polyline(_pad_points(c, w, h),
		Color(0.95, 0.74, 0.40, 0.5), 2.0, true)


func _draw() -> void:
	if radius < 40.0:
		return
	# Entrance: short cinematic pop, layout never moves.
	var pop := 0.86 + 0.14 * (1.0 - pow(1.0 - _enter, 3.0))
	var urgency := 1.0 - fraction
	var pulse := 0.5 + 0.5 * sin(_t * (4.0 + urgency * 7.0))
	var vib := Vector2(sin(_t * 39.0), cos(_t * 33.0)) \
		* (0.4 + urgency * 1.8) * (0.5 + 0.5 * pulse)
	var c := center + vib
	var r := radius * pop
	# Soft radial darkness + danger glow behind everything in
	# this layer (below the cards, so nothing is dimmed/blurred).
	for i in range(7, 0, -1):
		draw_circle(c, r * (1.10 + float(i) * 0.16),
			Color(0.02, 0.01, 0.01, 0.028))
	var glow_col := Color(1.0, 0.32, 0.10)
	for i in range(9, 0, -1):
		var gr := r * (1.02 + float(i) * 0.085)
		var a := (0.016 + urgency * 0.020) * (0.75 + 0.45 * pulse)
		draw_circle(c, gr, Color(glow_col, a))
	# Golden highlight around the original discard pile (this layer
	# is below the piles, so only the outline outside it shows).
	if discard_rect.size.x > 10.0:
		var hl := discard_rect.grow(9.0 + 2.0 * pulse)
		draw_rect(hl, Color(GOLD, 0.95), false, 5.0, true)
		draw_rect(hl.grow(6.0), Color(GOLD, 0.28), false, 8.0, true)
	# Countdown progress arc, concentric with the bomb body.
	# Depletes clockwise from 12 o'clock, orange -> red.
	var arc_col := Color(1.0, 0.52, 0.12).lerp(
		Color(0.92, 0.14, 0.08), urgency)
	draw_arc(c, r, 0, TAU, 96, Color(0.25, 0.12, 0.06, 0.55),
		13.0, true)
	if fraction > 0.001:
		draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * fraction, 96,
			Color(arc_col, 0.30 + 0.25 * pulse), 24.0, true)
		draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * fraction, 96,
			arc_col, 12.0, true)
	# Exact approved bomb sprite.
	var tex := _sprite()
	var rect := sprite_rect()
	rect.size *= pop
	rect.position = c - Vector2(rect.size.x * 0.5, rect.size.y * 0.557)
	if tex != null:
		var mod := Color(1.0 + urgency * 0.05 * pulse, 1.0, 0.98)
		draw_texture_rect_region(tex, rect,
			Rect2(0, 235, 489, 546), mod)
	# Short braided fuse from the collar, curving left with clear
	# space from the badge and discard label (approved mockup).
	var collar := c + Vector2(r * 0.10, -r * 0.92)
	var tip0 := c + Vector2(-r * 0.66, -r * 0.96)
	var ctrl := c + Vector2(-r * 0.34, -r * 1.24)
	var prev := collar
	for i in range(1, 25):
		var t := float(i) / 24.0
		var q := collar.lerp(ctrl, t).lerp(ctrl.lerp(tip0, t), t)
		draw_line(prev, q, Color(0.30, 0.18, 0.09), 7.0, true)
		draw_line(prev + Vector2(1.5, -1.5), q + Vector2(1.5, -1.5),
			Color(0.62, 0.42, 0.22), 2.6, true)
		prev = q
	draw_circle(tip0, 6.0 + 3.0 * pulse, Color(1.0, 0.55, 0.14))
	draw_circle(tip0, 3.0, Color(1.0, 0.88, 0.45))
	# Sparks + smoke at the fuse tip, stronger as time runs out.
	var tip := c + Vector2(-r * 0.66, -r * 0.96)
	for i in 14:
		var ph := fmod(_t * (0.7 + urgency) + float(i) * 0.37, 1.0)
		var ang := -PI * 0.5 + sin(float(i) * 2.7) * 0.9
		var dist := ph * (26.0 + urgency * 46.0)
		var sp := tip + Vector2(cos(ang), sin(ang)) * dist \
			+ Vector2(sin(_t * 3.0 + float(i)) * 4.0, -ph * 22.0)
		draw_circle(sp, 3.4 * (1.0 - ph) + 0.8,
			Color(1.0, 0.72, 0.22, (1.0 - ph) * 0.9))
	for i in 5:
		var ph2 := fmod(_t * 0.32 + float(i) * 0.23, 1.0)
		var sm := tip + Vector2(sin(float(i) * 1.9 + _t) * 9.0,
			-14.0 - ph2 * 58.0)
		draw_circle(sm, 6.0 + ph2 * 13.0,
			Color(0.75, 0.72, 0.68, (1.0 - ph2) * 0.16))
	# v1.37 option A: recessed dark plate over the sprite's
	# painted gauge housing, filled by a large raised antique-
	# brass paw medallion — no dial, needle, zones, percent
	# or text. Double engraved rings and rivets frame it.
	var plate_c := rect.position + Vector2(rect.size.x * 0.507,
		rect.size.y * 0.440)
	var plate_r := rect.size.x * 0.348
	if plate_r > 20.0:
		# Contact shadow where the plate meets the body.
		draw_circle(plate_c + Vector2(3.0, 5.0), plate_r,
			Color(0, 0, 0, 0.35))
		# Domed metal: concentric shading, light upper-left.
		var steps := 26
		for i in range(steps, 0, -1):
			var t := float(i) / float(steps)
			var off := Vector2(-plate_r * 0.16, -plate_r * 0.18) \
				* (1.0 - t)
			var col := Color(0.13, 0.09, 0.06).lerp(
				Color(0.46, 0.33, 0.20), 1.0 - t)
			draw_circle(plate_c + off, plate_r * t, col)
		# Brushed-metal speckle (deterministic, no per-frame RNG).
		for i in 90:
			var a := float(i) * 2.39996
			var rr := plate_r * 0.94 * sqrt(fmod(float(i) * 0.61803, 1.0))
			var sp := plate_c + Vector2(cos(a), sin(a)) * rr
			draw_circle(sp, 1.4, Color(0.85, 0.68, 0.42, 0.10))
		# Seam rings + rivets around the plate edge.
		draw_arc(plate_c, plate_r - 2.0, 0, TAU, 72,
			Color(0.08, 0.05, 0.03, 0.9), 4.0, true)
		draw_arc(plate_c, plate_r * 0.86, 0, TAU, 72,
			Color(0.10, 0.07, 0.04, 0.55), 2.5, true)
		for i in 10:
			var a2 := TAU * float(i) / 10.0 + 0.31
			var rp := plate_c + Vector2(cos(a2), sin(a2)) \
				* plate_r * 0.93
			draw_circle(rp + Vector2(1.0, 1.5), plate_r * 0.035,
				Color(0, 0, 0, 0.45))
			draw_circle(rp, plate_r * 0.035, Color(0.55, 0.40, 0.22))
			draw_circle(rp + Vector2(-plate_r * 0.012,
				-plate_r * 0.012), plate_r * 0.014,
				Color(0.92, 0.78, 0.50, 0.9))
		# Recessed inner field + double brass rings (option A).
		draw_circle(plate_c, plate_r * 0.82, Color(0.10, 0.07, 0.045))
		draw_arc(plate_c, plate_r * 0.82, 0, TAU, 80,
			Color(0.72, 0.50, 0.24, 0.95), 4.0, true)
		draw_arc(plate_c, plate_r * 0.765, 0, TAU, 80,
			Color(0.45, 0.30, 0.15, 0.9), 2.5, true)
		# Large raised brass paw: four oval toes over a broad pad,
		# occupying most of the formerly empty centre.
		var toe_specs := [
			[Vector2(-0.43, -0.08), 0.16, 0.24, -0.30],
			[Vector2(-0.16, -0.34), 0.175, 0.28, -0.10],
			[Vector2(0.16, -0.34), 0.175, 0.28, 0.10],
			[Vector2(0.43, -0.08), 0.16, 0.24, 0.30]]
		for spec in toe_specs:
			_draw_raised_ellipse(plate_c + spec[0] * plate_r,
				plate_r * float(spec[1]), plate_r * float(spec[2]),
				float(spec[3]))
		_draw_raised_pad(plate_c + Vector2(0, plate_r * 0.34),
			plate_r * MEDALLION_PAW_SCALE, plate_r * 0.62)
		# Soft upper-left sheen, same light as the table.
		draw_arc(plate_c, plate_r * 0.97, PI * 1.02, PI * 1.58, 40,
			Color(1.0, 0.90, 0.70, 0.16), plate_r * 0.10, true)
	# Seconds badge exactly at 12 o'clock of the ring.
	var badge := c + Vector2(0, -r)
	var badge_r := clampf(r * 0.22, 30.0, 42.0)
	draw_circle(badge + Vector2(0, 4), badge_r, Color(0, 0, 0, 0.35))
	draw_circle(badge, badge_r, Color(0.30, 0.07, 0.05))
	draw_arc(badge, badge_r - 1.5, 0, TAU, 48,
		Color(1.0, 0.62, 0.20), 3.5, true)
	if font != null:
		draw_string(font,
			badge + Vector2(-badge_r, badge_r * 0.42),
			seconds_text, HORIZONTAL_ALIGNMENT_CENTER,
			badge_r * 2.0, int(badge_r * 1.15), Color.WHITE)
