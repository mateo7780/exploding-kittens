class_name EKTurnArrow
extends Control
## Animated chevrons showing turn direction.
##
## v1.11 (Hosein: «فلشه که دقیق نیست»): segment mode draws the
## chevrons along a gentle curve from the current player's seat edge
## straight to the next player's seat edge, ending in an arrowhead
## whose tip touches the next seat — never a floating arc around the
## table centre that only roughly suggests the direction. Arc mode is
## kept for compatibility but the game uses segments everywhere.
## Mouse-transparent, purely decorative.

var centre := Vector2.ZERO
var radius := 200.0
var angle_from := 0.0
var angle_to := 0.0
var direction := 1
var chevron_color := Color(0.45, 0.85, 1.0)
# v1.11 segment mode endpoints (global/screen coords of this control,
# which is full-rect) and the quadratic control point between them.
var segment_mode := false
var seg_from := Vector2.ZERO
var seg_to := Vector2.ZERO
var seg_control := Vector2.ZERO
var _phase := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func set_arc(p_centre: Vector2, p_radius: float, p_from: float,
		p_to: float, p_direction: int) -> void:
	segment_mode = false
	centre = p_centre
	radius = p_radius
	angle_from = p_from
	angle_to = p_to
	direction = 1 if p_direction >= 0 else -1
	queue_redraw()


## v1.11: exact seat-to-seat arrow. `from`/`to` are already shortened
## to the seat edges by the caller; the curve bows slightly toward
## `bow_toward` (the table centre) so it reads as going around the
## table, but the tip lands exactly on `to`.
func set_segment(from: Vector2, to: Vector2, bow_toward: Vector2) -> void:
	segment_mode = true
	seg_from = from
	seg_to = to
	var mid := (from + to) * 0.5
	seg_control = mid.lerp(bow_toward, 0.16)
	queue_redraw()


func _seg_point(t: float) -> Vector2:
	var a := seg_from.lerp(seg_control, t)
	var b := seg_control.lerp(seg_to, t)
	return a.lerp(b, t)


func _seg_tangent(t: float) -> Vector2:
	var d := (seg_control - seg_from) * (1.0 - t) \
		+ (seg_to - seg_control) * t
	return d.normalized() if d.length() > 0.001 else Vector2.RIGHT


## Signed sweep from angle_from to angle_to following direction,
## always in (0, TAU] * direction.
func sweep() -> float:
	var s := fposmod((angle_to - angle_from) * float(direction), TAU)
	if s < 0.01:
		s = TAU
	return s * float(direction)


func _process(delta: float) -> void:
	if visible:
		_phase = fposmod(_phase + delta * 0.45, 1.0)
		queue_redraw()


func _draw_chevron(pos: Vector2, tangent: Vector2, size: float,
		col: Color, width: float) -> void:
	var normal := Vector2(-tangent.y, tangent.x)
	var tip := pos + tangent * size
	var back_a := pos - tangent * size * 0.7 + normal * size * 0.75
	var back_b := pos - tangent * size * 0.7 - normal * size * 0.75
	draw_line(back_a, tip, col, width, true)
	draw_line(back_b, tip, col, width, true)


func _draw() -> void:
	if segment_mode:
		if seg_from.distance_to(seg_to) < 40.0:
			return
		# Faint guide curve seat -> seat.
		var points := PackedVector2Array()
		var steps := 40
		for i in steps + 1:
			points.append(_seg_point(float(i) / float(steps)))
		draw_polyline(points, Color(chevron_color, 0.22), 5.0, true)
		# Travelling chevrons, brighter toward the next player.
		var count := 5
		for i in count:
			var t := 0.06 + 0.82 * fposmod(
				float(i) / float(count) + _phase, 1.0)
			var alpha := 0.35 + 0.65 * t
			_draw_chevron(_seg_point(t), _seg_tangent(t), 17.0,
				Color(chevron_color, alpha), 7.0)
		# Fixed arrowhead: tip exactly on the next seat edge.
		var tangent := _seg_tangent(1.0)
		var normal := Vector2(-tangent.y, tangent.x)
		var tip := seg_to
		var base := seg_to - tangent * 34.0
		draw_colored_polygon(PackedVector2Array([
			tip, base + normal * 17.0, base - normal * 17.0]),
			Color(chevron_color, 0.95))
		# Small dot where it leaves the current seat.
		draw_circle(seg_from, 7.0, Color(chevron_color, 0.8))
		return
	if radius < 30.0:
		return
	var total := sweep()
	var points := PackedVector2Array()
	var steps := 48
	for i in steps + 1:
		var a := angle_from + total * float(i) / float(steps)
		points.append(centre + Vector2(cos(a), sin(a)) * radius)
	draw_polyline(points, Color(chevron_color, 0.18), 5.0, true)
	var count := 5
	for i in count:
		var t := fposmod(float(i) / float(count) + _phase, 1.0)
		var a := angle_from + total * t
		var pos := centre + Vector2(cos(a), sin(a)) * radius
		var tangent := Vector2(-sin(a), cos(a)) * float(direction)
		var alpha := 0.35 + 0.65 * t
		_draw_chevron(pos, tangent, 17.0,
			Color(chevron_color, alpha), 7.0)
