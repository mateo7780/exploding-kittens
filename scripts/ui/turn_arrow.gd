class_name EKTurnArrow
extends Control
## v1.15 senior-design turn path (Hosein: «فلش ها زاغارت هست» /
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


func _draw_lit_curve(points: PackedVector2Array, tip: Vector2,
		tangent: Vector2) -> void:
	# Soft halo, then a crisp core. One travelling light dot.
	draw_polyline(points, Color(chevron_color, 0.16), 11.0, true)
	draw_polyline(points, Color(chevron_color, 0.92), 3.5, true)
	var idx := clampi(int(_phase * float(points.size() - 1)),
		0, points.size() - 1)
	draw_circle(points[idx], 6.0, Color(1.0, 0.92, 0.70, 0.95))
	_draw_arrowhead(tip, tangent, 26.0, Color(chevron_color, 0.98))


func _draw() -> void:
	if path_points.size() >= 2:
		var n := path_points.size()
		# Hairline closed loop through every seat.
		var loop := PackedVector2Array()
		var steps := n * 28
		for i in steps + 1:
			loop.append(_path_point(float(i) / float(steps)))
		draw_polyline(loop, Color(1.0, 0.97, 0.90, 0.16), 2.5, true)
		for p in path_points:
			draw_circle(p, 4.5, Color(1.0, 0.97, 0.90, 0.35))
		# Lit live segment along the loop (short way in turn order:
		# from hi_from forward to hi_to following path order).
		if path_highlight_from >= 0 and path_highlight_to >= 0 \
				and path_highlight_from != path_highlight_to:
			var span := fposmod(float(path_highlight_to
				- path_highlight_from), float(n))
			if span < 0.5:
				span = 1.0
			var lit := PackedVector2Array()
			var lsteps := 36
			for i in lsteps + 1:
				var t := (float(path_highlight_from)
					+ span * float(i) / float(lsteps)) / float(n)
				lit.append(_path_point(t))
			var tip := path_points[path_highlight_to]
			var before := _path_point(
				(float(path_highlight_to) - 0.04) / float(n))
			var tangent := (tip - before).normalized()
			# Stop the stroke just short of the seat card.
			lit[lit.size() - 1] = tip - tangent * 14.0
			_draw_lit_curve(lit, tip - tangent * 8.0, tangent)
		return
	if segment_mode:
		if seg_from.distance_to(seg_to) < 40.0:
			return
		var points := PackedVector2Array()
		var steps := 40
		for i in steps + 1:
			points.append(_seg_point(float(i) / float(steps)))
		draw_circle(seg_from, 4.5, Color(1.0, 0.97, 0.90, 0.4))
		_draw_lit_curve(points, seg_to, _seg_tangent(1.0))
		return
	if radius < 30.0:
		return
	var total := sweep()
	var points := PackedVector2Array()
	var steps := 48
	for i in steps + 1:
		var a := angle_from + total * float(i) / float(steps)
		points.append(centre + Vector2(cos(a), sin(a)) * radius)
	draw_polyline(points, Color(chevron_color, 0.35), 3.0, true)
