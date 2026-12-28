class_name EKDefuseLayer
extends Control
## v1.35 layered defuse stage (Hosein approved mockup).
##
## Visual background layer ONLY: mouse_filter is IGNORE and main.gd
## inserts this below the game panel, so the bomb, glow, countdown
## arc and dotted drag path can never block dragging DEFUSE onto
## the discard pile. Fixed UI/piles/hand/buttons all render and
## receive touches above it.
##
## The bomb is the exact approved modern-bomb artwork
## (assets/gauge/bomb.png, same sprite as EKKittenGauge). Only the
## dial face inside its painted housing is overlaid so needle,
## zones and percent stay exact: percent is supplied by main.gd
## from _kitten_chance() = round(100 * remaining Exploding
## Kittens / total remaining draw-pile cards), 0 on empty pile.
## The countdown arc is a separate element concentric with the
## bomb body; its badge sits at 12 o'clock.

var center := Vector2.ZERO
var radius := 170.0
var fraction := 1.0 # defuse time remaining 0..1
var seconds_text := "۶"
var percent := 0
var percent_text := "٪۰"
var has_defuse := true
var drag_start := Vector2.INF # top-centre of the DEFUSE card
var discard_rect := Rect2() # original discard pile rect
var arrow_tip := Vector2.INF # golden arrow below discard caption
var font: Font
var _t := 0.0
var _enter := 0.0

const COL_LOW := Color(0.24, 0.72, 0.36)
const COL_MEDIUM := Color(0.95, 0.66, 0.16)
const COL_HIGH := Color(0.88, 0.20, 0.12)
const GOLD := Color(0.98, 0.80, 0.34)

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
		p_seconds: String, p_percent: int, p_percent_text: String,
		p_has_defuse: bool, p_drag_start: Vector2,
		p_discard: Rect2, p_arrow: Vector2) -> void:
	center = p_center
	radius = p_radius
	fraction = clampf(p_fraction, 0.0, 1.0)
	seconds_text = p_seconds
	percent = clampi(p_percent, 0, 100)
	percent_text = p_percent_text
	has_defuse = p_has_defuse
	drag_start = p_drag_start
	discard_rect = p_discard
	arrow_tip = p_arrow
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
	return center + Vector2(-radius * 0.50, -radius * 1.12)


func _risk_color() -> Color:
	if percent <= 19:
		return COL_LOW
	if percent <= 49:
		return COL_MEDIUM
	return COL_HIGH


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
	# Soft radial danger glow behind everything in this layer.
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
	# Dotted drag path: DEFUSE top edge -> beside the bomb ->
	# golden arrow under the discard caption. Never over the face.
	if has_defuse and drag_start != Vector2.INF \
			and arrow_tip != Vector2.INF:
		var s := drag_start
		var e := arrow_tip
		var side_x := maxf(c.x + r * 1.08, e.x + 92.0)
		var p1 := Vector2(side_x, s.y - 90.0)
		var p2 := Vector2(side_x, e.y + 150.0)
		var steps := 46
		for i in range(steps + 1):
			if i % 2 == 1:
				continue
			var t := float(i) / float(steps)
			var q := s.lerp(p1, t).lerp(p1.lerp(p2, t), t) \
				.lerp(p1.lerp(p2, t).lerp(p2.lerp(e, t), t), t)
			var dot_r := 4.6 + 1.6 * sin(t * PI)
			draw_circle(q, dot_r, Color(1.0, 0.82, 0.28, 0.92))
		# Golden target arrow, tip at arrow_tip, pointing down.
		var aw := 30.0
		var ah := 38.0
		var arrow := PackedVector2Array([
			e + Vector2(-aw * 0.32, -ah), e + Vector2(aw * 0.32, -ah),
			e + Vector2(aw * 0.32, -ah * 0.42),
			e + Vector2(aw * 0.5, -ah * 0.42), e,
			e + Vector2(-aw * 0.5, -ah * 0.42),
			e + Vector2(-aw * 0.32, -ah * 0.42)])
		draw_colored_polygon(arrow, Color(1.0, 0.78, 0.24))
		draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2],
			arrow[3], arrow[4], arrow[5], arrow[6], arrow[0]]),
			Color(0.55, 0.36, 0.10), 2.5, true)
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
	var tip0 := c + Vector2(-r * 0.50, -r * 1.12)
	var ctrl := c + Vector2(-r * 0.16, -r * 1.30)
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
	var tip := c + Vector2(-r * 0.50, -r * 1.12)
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
	# Inner gauge face inside the painted housing: exact zones,
	# needle and percent, brighter/readable at hero size.
	var dial_c := rect.position + Vector2(rect.size.x * 0.507,
		rect.size.y * 0.440)
	var dial_r := rect.size.x * 0.295
	if dial_r > 20.0:
		draw_circle(dial_c, dial_r, Color(0.16, 0.11, 0.07))
		var start := PI * 0.78
		var sweep := PI * 1.44
		var zones := [[0.0, 0.20, COL_LOW], [0.20, 0.50, COL_MEDIUM],
			[0.50, 1.0, COL_HIGH]]
		for z in zones:
			var active := (percent <= 19 and float(z[0]) == 0.0) or \
				(percent >= 20 and percent <= 49
					and float(z[0]) == 0.20) or \
				(percent >= 50 and float(z[0]) == 0.50)
			var zc: Color = z[2]
			if not active:
				zc = zc.darkened(0.30)
			draw_arc(dial_c, dial_r * 0.80,
				start + sweep * float(z[0]) + 0.012,
				start + sweep * float(z[1]) - 0.012, 40, zc,
				dial_r * 0.26, true)
		for i in 11:
			var a := start + sweep * float(i) / 10.0
			draw_line(dial_c + Vector2(cos(a), sin(a)) * dial_r * 0.63,
				dial_c + Vector2(cos(a), sin(a)) * dial_r * 0.72,
				Color(0.96, 0.88, 0.68, 0.95),
				maxf(1.6, dial_r * 0.05), true)
		var na := start + sweep * float(percent) / 100.0
		var dir := Vector2(cos(na), sin(na))
		var side := Vector2(-sin(na), cos(na))
		var needle := PackedVector2Array([
			dial_c + dir * dial_r * 0.72,
			dial_c + side * dial_r * 0.10,
			dial_c - dir * dial_r * 0.28 + side * dial_r * 0.06,
			dial_c - dir * dial_r * 0.28 - side * dial_r * 0.06,
			dial_c - side * dial_r * 0.10])
		var nshadow := PackedVector2Array()
		for p in needle:
			nshadow.append(p + Vector2(2.0, 2.5))
		draw_colored_polygon(nshadow, Color(0, 0, 0, 0.40))
		draw_colored_polygon(needle, Color(0.96, 0.76, 0.40))
		draw_circle(dial_c, dial_r * 0.18, Color(0.82, 0.63, 0.34))
		draw_circle(dial_c + Vector2(-dial_r * 0.06, -dial_r * 0.07),
			dial_r * 0.08, Color(1.0, 0.94, 0.70, 0.95))
		draw_circle(dial_c, dial_r * 0.07, Color(0.36, 0.25, 0.11))
		# Convex glass highlight.
		draw_arc(dial_c, dial_r - 2.0, PI * 1.04, PI * 1.62, 32,
			Color(1, 1, 1, 0.20), dial_r * 0.15, true)
		if font != null:
			var pct_size := int(dial_r * 0.50)
			draw_string(font,
				dial_c + Vector2(-dial_r, dial_r * 0.72),
				percent_text, HORIZONTAL_ALIGNMENT_CENTER,
				dial_r * 2.0, pct_size, Color(0.99, 0.95, 0.85))
			draw_string(font,
				dial_c + Vector2(-dial_r, dial_r * 0.98),
				"EXPLOSION CHANCE", HORIZONTAL_ALIGNMENT_CENTER,
				dial_r * 2.0, maxi(8, int(dial_r * 0.13)),
				Color(0.92, 0.82, 0.58))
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
