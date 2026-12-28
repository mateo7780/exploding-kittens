class_name EKDefuseLayer
extends Control
## v1.39 large unified mechanical countdown bomb.
##
## Visual background layer ONLY: mouse_filter is IGNORE and main.gd
## inserts this below the game panel, so the bomb can never block
## dragging DEFUSE onto the discard pile.  Cards, hand and HUD keep
## their full size and render/touch above it; layout never moves.
##
## Exact approved artwork (EKBombVisual / bomb_large.png), drawn
## with a uniform scale only: the body is a true sphere.  The
## countdown ring is a mathematically perfect circle and ring,
## central gold English serif numerals (07..00) and progress share
## the one dial centre.  `fraction` is the real time remaining of
## the 7-second defuse timer (main.gd DEFUSE_TIMER_SEC), which only
## starts after this screen is visible and the player is ready;
## the braided fuse physically shortens and its flame travels
## toward the collar in sync.  Entrance is a cinematic bounce with
## sparks during the ready beat; the final stretch vibrates with
## stronger sparks/light; defusing stops the clock, extinguishes
## the flame, turns the ring safe-green and exits without ever
## exploding; expiry hands over to the FX explosion + smoke
## aftermath.  Particle counts are capped for low-end phones.

var center := Vector2.ZERO
var radius := 150.0 # body radius; dial ring radius = 0.66 * this
var fraction := 1.0 # real defuse time remaining 0..1 (7s timer)
var seconds_text := "07"
var discard_rect := Rect2()
var font: Font # compatibility; numerals use the serif bomb font
var mode := "idle" # idle | counting | defused | exploded
var _t := 0.0
var _enter := 1.0 # entrance progress 0..1 (ready beat)
var _mode_t := 0.0
var _frozen_fraction := 1.0
var _frozen_text := "07"

const GOLD := Color(0.98, 0.80, 0.34)
const MAX_SPARKS := 22
const MAX_SMOKE := 6
const FINAL_FRACTION := 1.5 / 7.0 # final 1.5s of the real timer
const DEFUSED_EXIT_SEC := 0.95
const EXPLODED_AFTERMATH_SEC := 1.25


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false


func set_state(p_center: Vector2, p_radius: float, p_fraction: float,
		p_seconds: String, p_discard: Rect2) -> void:
	center = p_center
	radius = p_radius
	if mode == "counting":
		fraction = clampf(p_fraction, 0.0, 1.0)
		seconds_text = p_seconds
	discard_rect = p_discard
	queue_redraw()


## Bomb/screen becomes visible: cinematic entrance during the
## ready beat, full fuse, clock held at 07 until the timer starts.
func restart_entrance() -> void:
	mode = "counting"
	_enter = 0.0
	_mode_t = 0.0
	fraction = 1.0
	seconds_text = "07"
	visible = true
	queue_redraw()


## Distinct safe ending: clock stops where it is, flame goes out,
## ring turns green, bomb exits.  Never explodes.
func play_defused() -> void:
	if mode != "counting":
		return
	mode = "defused"
	_mode_t = 0.0
	_frozen_fraction = fraction
	_frozen_text = seconds_text
	visible = true
	queue_redraw()


## Timer reached zero: body is gone (FX layer plays the cinematic
## explosion at this centre), smoke aftermath remains briefly.
func play_exploded() -> void:
	if mode == "exploded":
		return
	mode = "exploded"
	_mode_t = 0.0
	_frozen_fraction = 0.0
	_frozen_text = "00"
	visible = true
	queue_redraw()


func is_animating_exit() -> bool:
	return mode in ["defused", "exploded"]


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_enter = minf(1.0, _enter + delta / 0.55)
	if mode in ["defused", "exploded"]:
		_mode_t += delta
		var limit := DEFUSED_EXIT_SEC if mode == "defused" \
			else EXPLODED_AFTERMATH_SEC
		if _mode_t >= limit:
			mode = "idle"
			visible = false
			return
	queue_redraw()


## --- Geometry contract (smoke-tested) ---------------------------
func bomb_center() -> Vector2:
	return center


func ring_radius() -> float:
	return EKBombVisual.dial_radius(radius) * 0.94


func fuse_fraction() -> float:
	var f := _frozen_fraction if mode in ["defused", "exploded"] \
		else fraction
	return 0.04 + 0.96 * clampf(f, 0.0, 1.0)


func fuse_tip() -> Vector2:
	return EKBombVisual.fuse_tip(center, radius, fuse_fraction(), true)


func display_text() -> String:
	return _frozen_text if mode in ["defused", "exploded"] \
		else seconds_text


func _entrance_scale() -> float:
	# Cinematic bounce: overshoot then settle, layout untouched.
	var u := clampf(_enter, 0.0, 1.0)
	var back := 1.0 + 2.2 * pow(u - 1.0, 3.0) + 1.2 * pow(u - 1.0, 2.0)
	return lerpf(0.80, 1.0, clampf(back, 0.0, 1.08))


func _ring_color() -> Color:
	if mode == "defused":
		return Color(0.30, 0.92, 0.45)
	var urgency := 1.0 - fraction
	return Color(0.98, 0.62, 0.12).lerp(Color(0.96, 0.16, 0.08),
		clampf(urgency * 1.25, 0.0, 1.0))


func _draw() -> void:
	if radius < 40.0 or mode == "idle":
		return
	var urgency := 1.0 - fraction
	var final := mode == "counting" and fraction <= FINAL_FRACTION
	var pulse := 0.5 + 0.5 * sin(_t * (4.0 + urgency * 8.0))
	# Vibration: none early, growing through the final stretch.
	var vib_amp := 0.0
	if mode == "counting":
		vib_amp = clampf((urgency - 0.55) / 0.45, 0.0, 1.0) * 2.6
		if final:
			vib_amp = 2.6 + 1.8 * pulse
	var vib := Vector2(sin(_t * 41.0), cos(_t * 35.0)) * vib_amp
	var scale := _entrance_scale()
	if mode == "defused":
		# Safe exit: settle, then shrink away below the cards.
		var u := clampf((_mode_t - 0.38) / 0.52, 0.0, 1.0)
		scale *= 1.0 - 0.30 * u * u
	var c := center + vib
	var r := radius * scale
	# Soft radial darkness + danger/safe glow behind the bomb only.
	for i in range(7, 0, -1):
		draw_circle(c, r * (1.08 + float(i) * 0.17),
			Color(0.02, 0.01, 0.01, 0.028))
	var glow_col := Color(0.25, 0.90, 0.42) if mode == "defused" \
		else Color(1.0, 0.34, 0.10)
	var glow_a := 0.05 if mode == "defused" \
		else 0.016 + urgency * 0.026 + (0.02 * pulse if final else 0.0)
	for i in range(9, 0, -1):
		draw_circle(c, r * (1.0 + float(i) * 0.09),
			Color(glow_col, glow_a * (0.75 + 0.45 * pulse)))
	# Golden highlight around the discard pile (below the piles).
	if discard_rect.size.x > 10.0 and mode == "counting":
		var hl := discard_rect.grow(9.0 + 2.0 * pulse)
		draw_rect(hl, Color(GOLD, 0.95), false, 5.0, true)
		draw_rect(hl.grow(6.0), Color(GOLD, 0.28), false, 8.0, true)
	if mode == "exploded":
		# Smoke aftermath + drifting embers where the bomb was.
		var u := clampf(_mode_t / EXPLODED_AFTERMATH_SEC, 0.0, 1.0)
		for i in 9:
			var seed := float(i) * 0.6180339887
			var ang := seed * TAU
			var dist := r * (0.25 + u * 0.85) * (0.5 + fmod(seed * 5.0, 1.0))
			var p := c + Vector2(cos(ang), sin(ang) * 0.8) * dist \
				+ Vector2(0, -u * r * 0.55)
			draw_circle(p, r * (0.16 + u * 0.30),
				Color(0.30, 0.27, 0.25, (1.0 - u) * 0.34))
		EKBombVisual.draw_sparks(self, c, r, _t, 16, 1.0 - u)
		EKBombVisual.draw_smoke(self, c, r, _t, MAX_SMOKE,
			0.20 * (1.0 - u))
		return
	# Fuse (behind collar) with the flame travelling in sync with
	# the real 7s timer; extinguished promptly when defused.
	var flame := 1.0
	if mode == "defused":
		flame = clampf(1.0 - _mode_t / 0.25, 0.0, 1.0)
	var charred := 0.55 if mode == "defused" else urgency * 0.35
	var tip := EKBombVisual.draw_fuse(self, c, r, fuse_fraction(),
		true, charred)
	# Exact approved body, uniform scale only.
	var tex := EKBombVisual.large_texture()
	if tex != null:
		var rect: Rect2 = EKBombVisual.body_rect(true, c, r)[0]
		var mod := Color(1.0 + urgency * 0.05 * pulse, 1.0, 0.98)
		if mode == "defused":
			mod = Color(0.92, 1.02, 0.94)
		draw_texture_rect(tex, rect, false, mod)
	# Living gears, faster as time runs out, stopped when safe.
	var gear_speed := 0.0 if mode == "defused" \
		else 0.35 + urgency * 2.4
	EKBombVisual.draw_gear(self, c + Vector2(-r * 0.68, r * 0.50),
		r * 0.20, _t * gear_speed, 0.34)
	EKBombVisual.draw_gear(self, c + Vector2(r * 0.70, r * 0.42),
		r * 0.16, -_t * gear_speed * 1.35, 0.32)
	EKBombVisual.draw_gear(self, c + Vector2(-r * 0.60, -r * 0.58),
		r * 0.13, -_t * gear_speed * 0.8, 0.26)
	# Central clock: perfect-circle ring + serif 07..00, shared
	# centre, exact fraction of the real timer.
	var shown_fraction := _frozen_fraction if mode == "defused" \
		else fraction
	EKBombVisual.draw_dial(self, c, r, shown_fraction, _ring_color(),
		display_text(), _t,
		1.15 if final else 0.85 + urgency * 0.45, 1.02)
	# Flame, capped sparks and smoke.  Entrance burst decays over
	# the ready beat; final stretch throws the most sparks.
	var entrance_sparks := int(round((1.0 - _enter) * 14.0)) \
		if mode == "counting" else 0
	var spark_n := 0
	if mode == "counting":
		spark_n = mini(MAX_SPARKS,
			6 + int(round(urgency * 10.0)) + entrance_sparks)
	EKBombVisual.draw_flame(self, tip, r, _t, flame)
	EKBombVisual.draw_sparks(self, tip, r, _t, spark_n,
		0.45 + urgency * 0.75)
	var smoke_n := MAX_SMOKE if (final or mode == "defused") else 3
	EKBombVisual.draw_smoke(self, tip, r, _t, smoke_n,
		0.16 if mode == "defused" else 0.10 + urgency * 0.06)
	if mode == "defused":
		# Safe confirmation ring expanding from the dial.
		var u := clampf(_mode_t / 0.7, 0.0, 1.0)
		draw_arc(c, r * (0.70 + u * 0.55), 0, TAU, 72,
			Color(0.35, 0.95, 0.48, (1.0 - u) * 0.8), 5.0, true)
