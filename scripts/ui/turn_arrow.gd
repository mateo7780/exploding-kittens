class_name EKTurnArrow
extends Control
## v1.16 official-style bold chevrons between avatars; v1.15 path (Hosein: «فلش ها زاغارت هست» /
## «کلا فلش همه بازیکن ها رو به هم وصل کنه و شیک و مینیمالیست باشه»).
##
## One elegant closed path connects every seat around the table:
## a hairline, low-alpha curve through all seat points with a small
## dot at each seat. Only the live segment (previous -> current,
## «نوبت رسید به این») is lit: a soft gold stroke, one clean
## arrowhead touching the current seat and a single travelling
## light dot. No repeated chevrons, no straight ruler line.
## Segment mode (game view top panels) uses the same language.
## Mouse-transparent, purely decorative.

var centre := Vector2.ZERO
var radius := 200.0
var angle_from := 0.0
var angle_to := 0.0
var direction := 1
var chevron_color := Color(0.96, 0.78, 0.36) # warm gold accent
var segment_mode := false
var seg_from := Vector2.ZERO
var seg_to := Vector2.ZERO
var seg_control := Vector2.ZERO
# v1.15 path mode: ordered seat points (turn order around table).
var path_points: Array[Vector2] = []
var path_highlight_from := -1 # index into path_points
var path_highlight_to := -1
var _phase := 0.0
const FIXED_ARROW_COUNT := 8 # v1.19 fixed rim positions, never seat-driven


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func set_arc(p_centre: Vector2, p_radius: float, p_from: float,
		p_to: float, p_direction: int) -> void:
	segment_mode = false
	path_points.clear()
	centre = p_centre
	radius = p_radius
	angle_from = p_from
	angle_to = p_to
	direction = 1 if p_direction >= 0 else -1
	queue_redraw()


## Exact seat-to-seat segment (game view), bowed slightly.
func set_segment(from: Vector2, to: Vector2, bow_toward: Vector2) -> void:
	segment_mode = true
	path_points.clear()
	seg_from = from
	seg_to = to
	var mid := (from + to) * 0.5
	seg_control = mid.lerp(bow_toward, 0.16)
	queue_redraw()


## v1.15: closed minimal path through every seat in turn order.
## `hi_from`/`hi_to` are indices into `points` for the lit segment.
func set_path(points: Array, hi_from: int, hi_to: int) -> void:
	segment_mode = false
	path_points.clear()
	for p in points:
		path_points.append(p as Vector2)
	path_highlight_from = hi_from
	path_highlight_to = hi_to
	queue_redraw()


func _seg_point(t: float) -> Vector2:
	var a := seg_from.lerp(seg_control, t)
	var b := seg_control.lerp(seg_to, t)
	return a.lerp(b, t)


func _seg_tangent(t: float) -> Vector2:
	var d := (seg_control - seg_from) * (1.0 - t) \
		+ (seg_to - seg_control) * t
	return d.normalized() if d.length() > 0.001 else Vector2.RIGHT


## Catmull-Rom point on the closed seat loop, t in [0,1).
func _path_point(t: float) -> Vector2:
	var n := path_points.size()
	if n == 0:
		return Vector2.ZERO
	if n == 1:
		return path_points[0]
	var scaled := fposmod(t, 1.0) * float(n)
	var i := int(floor(scaled)) % n
	var u: float = scaled - floor(scaled)
	var p0 := path_points[(i - 1 + n) % n]
	var p1 := path_points[i]
	var p2 := path_points[(i + 1) % n]
	var p3 := path_points[(i + 2) % n]
	var u2: float = u * u
	var u3: float = u2 * u
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3)


func sweep() -> float:
	var s := fposmod((angle_to - angle_from) * float(direction), TAU)
	if s < 0.01:
		s = TAU
	return s * float(direction)


func _process(delta: float) -> void:
	if visible:
		_phase = fposmod(_phase + delta * 0.22, 1.0)
		queue_redraw()


func _draw_arrowhead(tip: Vector2, tangent: Vector2, size: float,
		col: Color) -> void:
	var normal := Vector2(-tangent.y, tangent.x)
	var base := tip - tangent * size
	draw_colored_polygon(PackedVector2Array([
		tip, base + normal * size * 0.42, base - normal * size * 0.42]),
		col)


func _draw_chevrons(mid: Vector2, tangent: Vector2, col: Color, scale := 1.0) -> void:
	# Two bold official-style chevrons: thick strokes, dark outline.
	var n := Vector2(-tangent.y, tangent.x)
	var pulse := 1.0 + 0.06 * sin(_phase * TAU)
	for k in 2:
		var c := mid + tangent * (float(k) - 0.5) * 36.0 * scale
		var tip := c + tangent * 22.0 * scale * pulse
		var back := c - tangent * 16.0 * scale
		var a1 := back + n * 27.0 * scale
		var a2 := back - n * 27.0 * scale
		draw_line(a1, tip, Color(0.25, 0.10, 0.03, 0.92), 22.0 * scale, true)
		draw_line(tip, a2, Color(0.25, 0.10, 0.03, 0.92), 22.0 * scale, true)
		draw_line(a1, tip, col, 13.0 * scale, true)
		draw_line(tip, a2, col, 13.0 * scale, true)

## v1.19: fixed rim arrow positions for a viewport. Independent of
## seat positions/player count, so moving seats never moves arrows
## and 2-player arrows cannot overlap (fixed 45-degree spacing).
static func fixed_arrow_positions(view: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var centre := view * 0.5
	var rx := view.x * 0.455
	var ry := view.y * 0.465
	for i in FIXED_ARROW_COUNT:
		var ang := -PI * 0.5 + float(i) * TAU / float(FIXED_ARROW_COUNT)
		out.append(centre + Vector2(cos(ang) * rx, sin(ang) * ry))
	return out

## Direction sign from turn-order polygon (screen coords: positive
## shoelace = clockwise). Only direction is read from seats; arrow
## positions stay fixed.
func turn_direction_sign() -> int:
	var area := 0.0
	var n := path_points.size()
	for i in n:
		var a := path_points[i]
		var b := path_points[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	return 1 if area >= 0.0 else -1

## Sequential blink brightness for fixed arrow i: a soft pulse
## travels around the rim in turn direction.
func blink_brightness(i: int) -> float:
	var travel := fposmod(_phase * 2.0 - float(turn_direction_sign() * i) / float(FIXED_ARROW_COUNT), 1.0)
	var pulse := pow(maxf(0.0, 1.0 - travel * 3.0), 2.0)
	return 0.22 + 0.78 * pulse

func _draw() -> void:
	# v1.19 (Hosein): arrows fixed around table rim, few/subtle,
	# direction by sequential blinking. Seat movement does not move
	# them; 2-player fixed spacing prevents overlap.
	if path_points.size() < 2:
		return
	var view := size
	if view.x < 100.0:
		view = Vector2(720, 1280)
	var positions := fixed_arrow_positions(view)
	var rx := view.x * 0.455
	var ry := view.y * 0.465
	var sign := float(turn_direction_sign())
	for i in positions.size():
		var rim := positions[i]
		var ang := -PI * 0.5 + float(i) * TAU / float(FIXED_ARROW_COUNT)
		var tangent := Vector2(-sin(ang) * ry, cos(ang) * rx).normalized() * sign
		var bright := blink_brightness(i)
		var col := Color(1.0, 0.80, 0.30, 0.16 + 0.50 * bright)
		var normal := Vector2(-tangent.y, tangent.x)
		var tip := rim + tangent * 13.0
		var back := rim - tangent * 9.0
		draw_line(back + normal * 14.0, tip, col, 5.0, true)
		draw_line(tip, back - normal * 14.0, col, 5.0, true)
