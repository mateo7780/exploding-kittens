class_name EKKittenGauge
extends Control
## Unified dynamite + probability gauge — DESIGN FIDELITY build
## (post-v1.32, unreleased, approval-gated; no version change).
##
## The object itself is the EXACT approved artwork cropped from
## design-mockup/probability-risk-states/ (confirmed by Hosein):
## three red striped paper sticks, metallic binding with engraved
## brass paw medallion, braided rope fuse, mounted brass gauge,
## countdown ring behind the bundle, risk glow/sparks/smoke —
## one sprite per risk state in assets/gauge/risk_{low,medium,
## high}.png, emerald background keyed to transparency. Nothing
## of the object is redrawn or reinvented.
##
## The only functional overlay is the dial FACE inside the exact
## painted housing: the concept's baked needle/percent (8/32/78)
## cannot represent arbitrary values, so exact risk zones, needle
## and the displayed number are drawn over the baked face. The
## defuse countdown remains a separate plain-brass tick ring
## (set_countdown_fraction) with no probability zones.
##
## Probability is exact and unchanged: percent comes from
## main.gd _kitten_chance() =
## round(100 * remaining Exploding Kittens in draw pile /
## total remaining draw-pile cards), 0 when the pile is empty.
##
## Risk presentation is VISUAL ONLY, thresholds on the displayed
## integer percent:
##   LOW    0-19   green, stable, tiny calm ember, no vibration.
##   MEDIUM 20-49  amber, subtle vibration, stronger sparks.
##   HIGH   50-100 red, pulsating vibration/light, intense
##                 sparks and smoke (baked into the exact sprite).
## Dial zones are exact proportions green 0-20, amber 20-50,
## red 50-100. No warning sound: existing audio is an optional
## UI click, off by default, and this gauge adds none.

var percent := 0
const depth_layers := 5
## Point (in this control's local coords) the dotted line runs to —
## the draw-deck top. Vector2.ZERO disables the connector.
var connector_to := Vector2.ZERO
var show_caption := true:
	set(v):
		show_caption = v
		if _caption != null:
			_caption.visible = v
## Separate countdown ring: -1 hidden, else 0..1 fraction remaining.
var countdown_fraction := -1.0
var _label: Label
var _caption: Label
var _t := 0.0
var _label_base := Vector2.ZERO

const RISK_LOW_MAX := 19
const RISK_MEDIUM_MAX := 49
const COL_LOW := Color(0.24, 0.62, 0.34)
const COL_MEDIUM := Color(0.90, 0.62, 0.16)
const COL_HIGH := Color(0.82, 0.18, 0.12)
const BRASS_L := Color(0.94, 0.79, 0.50)
const BRASS_D := Color(0.45, 0.33, 0.16)

static var _sprites: Dictionary = {}


static func _sprite(state: String) -> Texture2D:
	if _sprites.has(state):
		return _sprites[state]
	var tex: Texture2D = null
	var path := "res://assets/gauge/risk_%s.png" % state
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_sprites[state] = tex
	return tex


func _init(p_size := Vector2(196, 236)) -> void:
	custom_minimum_size = p_size
	size = p_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption = Label.new()
	_caption.text = "شانس گربه"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.text_direction = Control.TEXT_DIRECTION_RTL
	_caption.add_theme_font_size_override("font_size", 19)
	_caption.add_theme_color_override("font_color", Color(0.92, 0.78, 0.50))
	_caption.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	_caption.add_theme_constant_override("shadow_offset_x", 1)
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	_caption.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_caption.offset_top = 0
	_caption.offset_bottom = 26
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.z_index = 10
	add_child(_caption)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.text_direction = Control.TEXT_DIRECTION_RTL
	_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.z_index = 10
	add_child(_label)
	set_percent(0, "٪۰")


func set_percent(p: int, fa_text: String) -> void:
	percent = clampi(p, 0, 100)
	if _label != null:
		_label.text = fa_text
	queue_redraw()


## Separate plain-brass countdown ring (defuse timer). Visual only;
## -1 hides it. Never affects percent, needle or risk state.
func set_countdown_fraction(f: float) -> void:
	var v := -1.0 if f < 0.0 else clampf(f, 0.0, 1.0)
	if is_equal_approx(v, countdown_fraction):
		return
	countdown_fraction = v
	queue_redraw()


## "low" 0-19, "medium" 20-49, "high" 50-100 (displayed percent).
func risk_state() -> String:
	if percent <= RISK_LOW_MAX:
		return "low"
	if percent <= RISK_MEDIUM_MAX:
		return "medium"
	return "high"


func risk_color() -> Color:
	match risk_state():
		"medium":
			return COL_MEDIUM
		"high":
			return COL_HIGH
	return COL_LOW


func danger_color() -> Color:
	return risk_color()


## 0 = cold, 1 = red-hot; stepped by risk state.
func heat_level() -> float:
	if percent <= 0:
		return 0.0
	match risk_state():
		"low":
			return 0.14 + 0.14 * float(percent) / 19.0
		"medium":
			return 0.42 + 0.26 * float(percent - 20) / 29.0
		_:
			return 0.76 + 0.24 * float(percent - 50) / 50.0


## Baked into the exact sprites; counts describe the state.
func spark_count() -> int:
	match risk_state():
		"low":
			return 2 if percent == 0 else 4
		"medium":
			return 11
		_:
			return 22


func smoke_count() -> int:
	return 7 if risk_state() == "high" else 0


## Object vibration in px: none low, subtle medium, pulsating high.
func vibration_amplitude() -> float:
	match risk_state():
		"medium":
			return 0.7
		"high":
			return 1.9
	return 0.0


func _vibration_offset() -> Vector2:
	var amp := vibration_amplitude()
	if amp <= 0.0:
		return Vector2.ZERO
	if risk_state() == "high":
		amp *= 0.65 + 0.35 * sin(_t * 7.0)
	return Vector2(sin(_t * 43.0) * amp, cos(_t * 37.0) * amp * 0.6)


## Exact sprite fitted into the control (caption keeps its strip).
func _sprite_rect() -> Rect2:
	var tex := _sprite(risk_state())
	var top := 22.0 if show_caption else 0.0
	var avail := Rect2(0, top, size.x, size.y - top)
	if tex == null:
		return avail
	var ts := tex.get_size()
	var scale := minf(avail.size.x / ts.x, avail.size.y / ts.y)
	var fitted := ts * scale
	return Rect2(avail.position + (avail.size - fitted) * 0.5, fitted)


## Dial centre/radius inside the exact crop (measured on the
## approved board): centre (0.50, 0.56), face radius 0.30 of width.
func _dial_geometry() -> Array:
	var r := _sprite_rect()
	var centre := r.position + Vector2(r.size.x * 0.50, r.size.y * 0.56)
	return [centre, r.size.x * 0.315]


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	# Percent number sits in the dial, riding the vibration.
	if _label != null:
		var geo := _dial_geometry()
		var centre: Vector2 = geo[0]
		var dial_r: float = geo[1]
		var off := _vibration_offset()
		_label_base = centre + Vector2(0, dial_r * 0.58)
		_label.add_theme_font_size_override("font_size",
			maxi(12, int(dial_r * 0.66)))
		_label.position = _label_base + off - Vector2(dial_r, dial_r * 0.34)
		_label.size = Vector2(dial_r * 2.0, dial_r * 0.68)
	queue_redraw()


func _draw() -> void:
	var cx := size.x * 0.5
	# Dotted connector to the draw deck — dots only, NO arrowhead.
	if connector_to != Vector2.ZERO:
		var from := Vector2(cx, size.y - 6.0)
		var dist := from.distance_to(connector_to)
		var steps := maxi(2, int(dist / 15.0))
		for i in range(1, steps):
			var p := from.lerp(connector_to, float(i) / float(steps))
			draw_circle(p, 3.2, Color(0.85, 0.70, 0.42, 0.75))
	var off := _vibration_offset()
	var rect := _sprite_rect()
	rect.position += off
	# Separate countdown ring behind the exact object: plain brass
	# ticks, no risk zones, lit arc = defuse time remaining.
	if countdown_fraction >= 0.0:
		var ring_c := rect.get_center() + Vector2(0, rect.size.y * 0.06)
		var ring_r := rect.size.x * 0.62
		draw_arc(ring_c, ring_r, 0, TAU, 72, Color(BRASS_D, 0.55), 4.0, true)
		for i in 24:
			var a := float(i) / 24.0 * TAU
			var lit := float(i) / 24.0 <= countdown_fraction
			draw_line(ring_c + Vector2(cos(a), sin(a)) * (ring_r - 5.0),
				ring_c + Vector2(cos(a), sin(a)) * (ring_r + 5.0),
				BRASS_L if lit else Color(BRASS_D, 0.6), 2.6, true)
		if countdown_fraction > 0.0:
			draw_arc(ring_c, ring_r, -PI * 0.5,
				-PI * 0.5 + TAU * countdown_fraction, 72,
				Color(0.98, 0.85, 0.50), 4.0, true)
	# Exact approved dynamite/gauge sprite for this risk state.
	# High state light pulsates via modulate only (pixels unchanged).
	var tex := _sprite(risk_state())
	if tex != null:
		var mod := Color.WHITE
		if risk_state() == "high":
			var pulse := 0.94 + 0.10 * (0.5 + 0.5 * sin(_t * 7.0))
			mod = Color(pulse, pulse * 0.97, pulse * 0.94)
		elif risk_state() == "medium":
			var pulse := 0.98 + 0.04 * (0.5 + 0.5 * sin(_t * 2.6))
			mod = Color(pulse, pulse, pulse * 0.98)
		draw_texture_rect(tex, rect, false, mod)
	# Functional dial face inside the exact painted housing:
	# covers the baked needle/percent with exact zones/needle.
	var geo := _dial_geometry()
	var dial_c: Vector2 = geo[0] + off
	var dial_r: float = geo[1]
	if dial_r < 8.0:
		return
	draw_circle(dial_c, dial_r, Color(0.13, 0.10, 0.07))
	draw_arc(dial_c, dial_r - 1.5, PI * 1.02, PI * 1.68, 32,
		Color(1, 1, 1, 0.16), dial_r * 0.16, true) # convex glass
	var start := PI * 0.78
	var sweep := PI * 1.44
	var zones := [[0.0, 0.20, COL_LOW], [0.20, 0.50, COL_MEDIUM],
		[0.50, 1.0, COL_HIGH]]
	for z in zones:
		var active := (risk_state() == "low" and float(z[0]) == 0.0) or \
			(risk_state() == "medium" and float(z[0]) == 0.20) or \
			(risk_state() == "high" and float(z[0]) == 0.50)
		var zc: Color = z[2]
		if not active:
			zc = zc.darkened(0.38)
		draw_arc(dial_c, dial_r * 0.80, start + sweep * float(z[0]) + 0.012,
			start + sweep * float(z[1]) - 0.012, 36, zc,
			dial_r * 0.24, true)
	for i in 11:
		var a := start + sweep * float(i) / 10.0
		draw_line(dial_c + Vector2(cos(a), sin(a)) * dial_r * 0.64,
			dial_c + Vector2(cos(a), sin(a)) * dial_r * 0.72,
			Color(0.92, 0.84, 0.64, 0.9), maxf(1.2, dial_r * 0.045), true)
	# Exact brass needle + hub.
	var na := start + sweep * float(percent) / 100.0
	var dir := Vector2(cos(na), sin(na))
	var side := Vector2(-sin(na), cos(na))
	var tip := dial_c + dir * dial_r * 0.72
	var tail := dial_c - dir * dial_r * 0.30
	var needle := PackedVector2Array([tip,
		dial_c + side * dial_r * 0.11, tail + side * dial_r * 0.07,
		tail - side * dial_r * 0.07, dial_c - side * dial_r * 0.11])
	var shadow := PackedVector2Array()
	for p in needle:
		shadow.append(p + Vector2(1.5, 2.0))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.38))
	draw_colored_polygon(needle, Color(0.90, 0.70, 0.36))
	draw_circle(dial_c, dial_r * 0.19, Color(0.78, 0.60, 0.32))
	draw_circle(dial_c + Vector2(-dial_r * 0.06, -dial_r * 0.07),
		dial_r * 0.08, Color(1.0, 0.92, 0.66, 0.9))
	draw_circle(dial_c, dial_r * 0.07, Color(0.38, 0.27, 0.12))
