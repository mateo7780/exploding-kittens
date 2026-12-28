class_name EKKittenGauge
extends Control
## v1.39 small unified mechanical probability bomb.
##
## Exact approved artwork (EKBombVisual / bomb_small.png): brass
## spherical body, gears, collar.  The live dial is drawn over the
## painted housing: a mathematically perfect circle ring, gold
## English serif percent (e.g. 75%) and progress all share the one
## dial centre.  The ring shows the EXACT probability from main.gd
## _kitten_chance() = round(100 * remaining Exploding Kittens in
## the draw pile / total remaining draw-pile cards), 0 when empty.
## Colour bands on the displayed percent: green 0-19, amber 20-49,
## red 50-100, smoothly interpolated.  The braided fuse physically
## shortens and its flame travels toward the bomb as probability
## rises; gears turn, sparks/smoke stay subtle and capped.
## Pointer-events are ignored; layout is unchanged; gauge box 124x190.

var percent := 0
const depth_layers := 5
var show_caption := true:
	set(v):
		show_caption = v
		if _caption != null:
			_caption.visible = v
## Deprecated v1.38 separate countdown ring: the countdown now
## lives only on the large bomb.  Kept as a stored no-op so old
## callers cannot leak countdown into the probability display.
var countdown_fraction := -1.0
var _caption: Label
var _t := 0.0
var _display_fraction := 0.0 # smoothed ring/fuse value 0..1
var _display_color := EKBombVisual.risk_color(0.0)

const RISK_LOW_MAX := 19
const RISK_MEDIUM_MAX := 49
const MAX_SPARKS := 14
const MAX_SMOKE := 5


static func _sprite() -> Texture2D:
	return EKBombVisual.small_texture()


func _init(p_size := Vector2(124, 190)) -> void:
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
	set_percent(0, "")


## `fa_text` is accepted for call-site compatibility; the bomb
## itself always shows English serif numerals like "75%".
func set_percent(p: int, _fa_text: String = "") -> void:
	percent = clampi(p, 0, 100)
	queue_redraw()


func set_countdown_fraction(f: float) -> void:
	countdown_fraction = -1.0 if f < 0.0 else clampf(f, 0.0, 1.0)


func risk_state() -> String:
	if percent <= RISK_LOW_MAX:
		return "low"
	if percent <= RISK_MEDIUM_MAX:
		return "medium"
	return "high"


func risk_color() -> Color:
	return EKBombVisual.risk_color(float(percent))


func danger_color() -> Color:
	return risk_color()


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


func spark_count() -> int:
	match risk_state():
		"low":
			return 2 if percent == 0 else 4
		"medium":
			return 8
		_:
			return MAX_SPARKS


func smoke_count() -> int:
	return MAX_SMOKE if risk_state() == "high" else 0


func vibration_amplitude() -> float:
	match risk_state():
		"medium":
			return 0.5
		"high":
			return 1.4
	return 0.0


func _vibration_offset() -> Vector2:
	var amp := vibration_amplitude()
	if amp <= 0.0:
		return Vector2.ZERO
	if risk_state() == "high":
		amp *= 0.65 + 0.35 * sin(_t * 7.0)
	return Vector2(sin(_t * 43.0) * amp, cos(_t * 37.0) * amp * 0.6)


## --- Geometry contract (smoke-tested) ---------------------------
func body_radius() -> float:
	var top := 26.0 if show_caption else 0.0
	return minf(size.x * 0.50, (size.y - top) * 0.36)


func bomb_center() -> Vector2:
	var r := body_radius()
	return Vector2(size.x * 0.5, size.y - r - 7.0) + _vibration_offset()


func ring_radius() -> float:
	return EKBombVisual.dial_radius(body_radius()) * 0.94


func display_fraction() -> float:
	return _display_fraction


func display_text() -> String:
	return "%d%%" % percent


## Fuse fraction: full at 0%, burnt to 15% at 100%.
func fuse_fraction() -> float:
	return 1.0 - 0.85 * _display_fraction


func fuse_tip_position() -> Vector2:
	return EKBombVisual.fuse_tip(bomb_center(), body_radius(),
		fuse_fraction(), false)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	# Smooth ring/fuse/colour toward the exact percent; the text
	# itself always shows the exact integer immediately.
	var target := float(percent) / 100.0
	var k := 1.0 - exp(-6.0 * delta)
	_display_fraction = lerpf(_display_fraction, target, k)
	if absf(_display_fraction - target) < 0.0005:
		_display_fraction = target
	_display_color = _display_color.lerp(risk_color(), k)
	queue_redraw()


func _draw() -> void:
	var r := body_radius()
	if r < 12.0:
		return
	var centre := bomb_center()
	var heat := heat_level()
	# Risk glow behind the exact artwork.
	var glow_col := _display_color
	for i in range(6, 0, -1):
		draw_circle(centre + Vector2(0, r * 0.07),
			r * (1.02 + float(i) * 0.10),
			Color(glow_col, (0.020 + heat * 0.030)
				* (0.8 + 0.2 * sin(_t * (2.0 + heat * 5.0)))))
	# Contact shadow.
	draw_circle(centre + Vector2(3, r * 1.02), r * 0.72,
		Color(0, 0, 0, 0.30))
	# Fuse behind the collar, then the exact body (uniform scale).
	var tip := EKBombVisual.draw_fuse(self, centre, r,
		fuse_fraction(), false)
	var tex := _sprite()
	if tex != null:
		var rect: Rect2 = EKBombVisual.body_rect(false, centre, r)[0]
		var pulse := 1.0
		if risk_state() == "high":
			pulse = 0.96 + 0.07 * (0.5 + 0.5 * sin(_t * 7.0))
		elif risk_state() == "medium":
			pulse = 0.99 + 0.03 * (0.5 + 0.5 * sin(_t * 2.6))
		draw_texture_rect(tex, rect, false,
			Color(pulse, pulse * 0.99, pulse * 0.97))
	# Subtle living gears over the painted mechanism.
	EKBombVisual.draw_gear(self, centre + Vector2(-r * 0.66, r * 0.52),
		r * 0.19, _t * (0.25 + heat * 0.9), 0.30)
	EKBombVisual.draw_gear(self, centre + Vector2(r * 0.68, r * 0.44),
		r * 0.15, -_t * (0.35 + heat * 1.2), 0.28)
	# Central clock: ring + serif percent, one shared centre.
	EKBombVisual.draw_dial(self, centre, r, _display_fraction,
		_display_color, display_text(), _t, 0.75 + heat * 0.7, 0.84)
	# Flame, sparks, smoke at the travelling fuse tip (capped).
	var flame_strength := 0.45 + heat * 0.55
	EKBombVisual.draw_flame(self, tip, r, _t, flame_strength)
	EKBombVisual.draw_sparks(self, tip, r, _t, spark_count(),
		0.35 + heat * 0.65)
	EKBombVisual.draw_smoke(self, tip, r, _t, smoke_count(), 0.13)
