class_name EKTurnArrow
extends Control
## Animated circular chevrons showing turn direction: chevrons travel
## along an arc from the current player toward the next player, instead
## of a repeated text banner saying whose turn it is.
## Set centre/radius/angles (radians, screen coords) + direction
## (+1 clockwise visually, -1 counter-clockwise), then it animates
## itself in _process. Mouse-transparent, purely decorative.

var centre := Vector2.ZERO
var radius := 200.0
var angle_from := 0.0
var angle_to := 0.0
var direction := 1
var chevron_color := Color(0.45, 0.85, 1.0)
var _phase := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func set_arc(p_centre: Vector2, p_radius: float, p_from: float,
		p_to: float, p_direction: int) -> void:
	centre = p_centre
	radius = p_radius
	angle_from = p_from
	angle_to = p_to
	direction = 1 if p_direction >= 0 else -1
	queue_redraw()


## Signed sweep from angle_from to angle_to following direction,
## always in (0, TAU] * direction. A full circle when from == to
## (2-player game: current and next are the two seats, sweep is the
## half circle between them, handled by the caller angles).
func sweep() -> float:
	var s := fposmod((angle_to - angle_from) * float(direction), TAU)
	if s < 0.01:
		s = TAU
	return s * float(direction)


func _process(delta: float) -> void:
	if visible:
		_phase = fposmod(_phase + delta * 0.45, 1.0)
		queue_redraw()


func _draw() -> void:
	if radius < 30.0:
		return
	var total := sweep()
	# Faint guide arc.
	var points := PackedVector2Array()
	var steps := 48
	for i in steps + 1:
		var a := angle_from + total * float(i) / float(steps)
		points.append(centre + Vector2(cos(a), sin(a)) * radius)
	draw_polyline(points, Color(chevron_color, 0.18), 5.0, true)
	# Travelling chevrons, brighter toward the next player.
	var count := 5
	for i in count:
		var t := fposmod(float(i) / float(count) + _phase, 1.0)
		var a := angle_from + total * t
		var pos := centre + Vector2(cos(a), sin(a)) * radius
		# Tangent in the direction of travel.
		var tangent := Vector2(-sin(a), cos(a)) * float(direction)
		var normal := Vector2(cos(a), sin(a))
		var size := 17.0
		var alpha := 0.35 + 0.65 * t
		var col := Color(chevron_color, alpha)
		var tip := pos + tangent * size
		var back_a := pos - tangent * size * 0.7 + normal * size * 0.75
		var back_b := pos - tangent * size * 0.7 - normal * size * 0.75
		draw_line(back_a, tip, col, 7.0, true)
		draw_line(back_b, tip, col, 7.0, true)
