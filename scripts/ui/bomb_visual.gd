class_name EKBombVisual
extends RefCounted
## v1.39 unified mechanical bombs — shared drawing for the small
## probability bomb (kitten_gauge.gd) and the large countdown bomb
## (defuse_layer.gd).
##
## Artwork is Hosein's exact approved mechanical bomb
## (design-mockup/unified-bombs-polish + bomb-animation-v2 approved
## small/large layers), extracted by tools/make_v139_bomb_assets.py:
## brass spherical body, gears, engraved plates, collar.  Only the
## baked fuse/flame and baked dial numerals were erased, because the
## live fuse length, flame, perfect-circle ring and serif numerals
## must represent arbitrary exact values.  The texture is always
## drawn with a UNIFORM scale (never stretched), and ring, clock
## text and progress share one mathematically exact centre: the
## dial centre documented in the asset tool.
##
## Geometry contract (asserted in the UI smoke test):
##  - body is a circle of radius R around (centre + body offset)
##  - dial/ring/text centre == centre, ring radius == DIAL_RATIO*R
##    in both axes (draw_arc with a single radius)
##  - fuse tip travels along one fixed curve as its fraction falls

const DIAL_RATIO := 0.66 # ring radius / body radius
const GOLD := Color(0.98, 0.82, 0.45)
const GOLD_TEXT := Color(1.0, 0.87, 0.55)
const BRASS := Color(0.78, 0.58, 0.30)
const BRASS_DARK := Color(0.36, 0.24, 0.11)

# Asset geometry (tools/make_v139_bomb_assets.py): dial centre and
# body radius in texture pixels, per variant.
const SMALL_TEX := "res://assets/gauge/bomb_small.png"
const SMALL_DIAL_PX := Vector2(176, 190)
const SMALL_BODY_R_PX := 148.0
const LARGE_TEX := "res://assets/gauge/bomb_large.png"
const LARGE_DIAL_PX := Vector2(280, 300)
const LARGE_BODY_R_PX := 242.0
# Body centre sits this fraction of R below the dial centre in the
# approved artwork (dial is mounted slightly high on the sphere).
const BODY_OFFSET_RATIO := 0.07

static var _small: Texture2D = null
static var _large: Texture2D = null
static var _serif: Font = null
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if ResourceLoader.exists(SMALL_TEX):
		_small = load(SMALL_TEX) as Texture2D
	if ResourceLoader.exists(LARGE_TEX):
		_large = load(LARGE_TEX) as Texture2D
	if ResourceLoader.exists("res://assets/fonts/LiberationSerif-Bold.ttf"):
		_serif = load("res://assets/fonts/LiberationSerif-Bold.ttf") as Font


static func small_texture() -> Texture2D:
	_load()
	return _small


static func large_texture() -> Texture2D:
	_load()
	return _large


static func serif_font() -> Font:
	_load()
	return _serif


## Uniform-scale destination rect for a variant texture so the dial
## centre lands exactly on `centre` and the body radius is `r`.
## Returns [rect, scale]; rect.size / texture size is identical in
## x and y by construction.
static func body_rect(large: bool, centre: Vector2, r: float) -> Array:
	var tex := large_texture() if large else small_texture()
	if tex == null:
		return [Rect2(centre - Vector2(r, r), Vector2(r, r) * 2.0), 1.0]
	var dial_px := LARGE_DIAL_PX if large else SMALL_DIAL_PX
	var body_r_px := LARGE_BODY_R_PX if large else SMALL_BODY_R_PX
	var scale := r / body_r_px
	var rect := Rect2(centre - dial_px * scale, tex.get_size() * scale)
	return [rect, scale]


static func dial_radius(r: float) -> float:
	return r * DIAL_RATIO


## Fuse curve in units of body radius, relative to the dial centre.
## `steep` is the large bomb: its fuse rises through the narrow gap
## between deck and discard so the flame stays visible in the
## layered stage; the small bomb keeps the approved diagonal.
## Fraction 1 = full fuse, 0 = burnt down to the collar.
static func fuse_points(steep: bool) -> Array:
	if steep:
		# Tip stays in the narrow deck/discard gap (x ~ centre) so
		# the flame is visible between the piles, not behind them.
		return [Vector2(0.10, -1.02), Vector2(0.16, -1.32),
			Vector2(0.03, -1.62)]
	return [Vector2(0.02, -1.04), Vector2(0.30, -1.30),
		Vector2(0.58, -1.52)]


static func fuse_tip(centre: Vector2, r: float, fraction: float,
		steep: bool) -> Vector2:
	var pts := fuse_points(steep)
	var base: Vector2 = pts[0]
	var ctrl: Vector2 = pts[1]
	var tip: Vector2 = pts[2]
	var t := clampf(fraction, 0.0, 1.0)
	# Quadratic bezier from collar (t=0) to full tip (t=1): the
	# flame physically travels toward the bomb as fraction falls.
	var q := base.lerp(ctrl, t).lerp(ctrl.lerp(tip, t), t)
	return centre + q * r


## Risk colour, smooth within and across the exact bands:
## green 0-19, amber 20-49, red 50-100 (displayed percent).
static func risk_color(percent: float) -> Color:
	var green := Color(0.25, 0.78, 0.38)
	var amber := Color(0.98, 0.66, 0.14)
	var red := Color(0.96, 0.20, 0.10)
	if percent < 20.0:
		return green.lerp(amber, clampf(percent / 20.0, 0.0, 1.0) * 0.35)
	if percent < 50.0:
		return amber.lerp(red, (percent - 20.0) / 30.0 * 0.45)
	return red.lerp(Color(1.0, 0.32, 0.12),
		clampf((percent - 50.0) / 50.0, 0.0, 1.0))


static func _gear_points(c: Vector2, r: float, teeth: int,
		angle: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in teeth * 4:
		var a := angle + TAU * float(i) / float(teeth * 4)
		var rr := r if i % 4 in [1, 2] else r * 0.78
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	return pts


## One subtle rotating brass gear (mechanical life, capped cost).
static func draw_gear(ci: CanvasItem, c: Vector2, r: float,
		angle: float, alpha: float) -> void:
	if r < 4.0 or alpha <= 0.01:
		return
	ci.draw_colored_polygon(_gear_points(c + Vector2(1.5, 2.0), r, 9, angle),
		Color(0, 0, 0, alpha * 0.5))
	ci.draw_colored_polygon(_gear_points(c, r, 9, angle),
		Color(BRASS, alpha))
	ci.draw_circle(c, r * 0.42, Color(BRASS_DARK, alpha))
	ci.draw_circle(c, r * 0.20, Color(GOLD, alpha))
	for i in 4:
		var a := angle * 1.7 + TAU * float(i) / 4.0
		ci.draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.62,
			r * 0.10, Color(0.16, 0.10, 0.05, alpha))


## Braided fuse from the collar to the burning tip at `fraction`.
## The braid is drawn as alternating diagonal strands over a dark
## rope core, following the exact approved curve family.
static func draw_fuse(ci: CanvasItem, centre: Vector2, r: float,
		fraction: float, steep: bool, charred: float = 0.0) -> Vector2:
	var pts := fuse_points(steep)
	var base: Vector2 = centre + (pts[0] as Vector2) * r
	var ctrl: Vector2 = centre + (pts[1] as Vector2) * r
	var tip_full: Vector2 = centre + (pts[2] as Vector2) * r
	var t := clampf(fraction, 0.0, 1.0)
	var width := clampf(r * 0.075, 3.0, 13.0)
	var rope := Color(0.42, 0.28, 0.14).lerp(Color(0.10, 0.08, 0.07),
		clampf(charred, 0.0, 1.0))
	var strand := Color(0.72, 0.52, 0.28).lerp(Color(0.22, 0.18, 0.15),
		clampf(charred, 0.0, 1.0))
	var steps := 26
	var prev := base
	for i in range(1, steps + 1):
		var u := t * float(i) / float(steps)
		var q := base.lerp(ctrl, u).lerp(ctrl.lerp(tip_full, u), u)
		ci.draw_line(prev, q, Color(0, 0, 0, 0.35), width * 1.25, true)
		ci.draw_line(prev, q, rope, width, true)
		# Braid: short diagonal strands alternating across the core.
		if i % 2 == 0:
			var dir := (q - prev).normalized()
			var side := Vector2(-dir.y, dir.x)
			var mid := (prev + q) * 0.5
			ci.draw_line(mid - side * width * 0.55 - dir * width * 0.4,
				mid + side * width * 0.55 + dir * width * 0.4,
				strand, width * 0.34, true)
		prev = q
	return prev


## Layered flickering flame + glow at the fuse tip.  `strength`
## 0..1 (0 = extinguished), `t` seconds for flicker phase.
static func draw_flame(ci: CanvasItem, tip: Vector2, r: float,
		t: float, strength: float) -> void:
	if strength <= 0.02:
		return
	var flick := 0.86 + 0.14 * sin(t * 23.0) + 0.08 * sin(t * 41.0 + 1.7)
	var h := r * 0.34 * flick * strength
	var w := r * 0.15 * (0.9 + 0.1 * sin(t * 31.0)) * strength
	var lean := sin(t * 9.0) * r * 0.03
	# Glow.
	for i in range(4, 0, -1):
		ci.draw_circle(tip + Vector2(0, -h * 0.35),
			w * (1.1 + float(i) * 0.85),
			Color(1.0, 0.55, 0.12, 0.05 * strength))
	var layers := [
		[1.0, Color(0.98, 0.42, 0.05, 0.92)],
		[0.68, Color(1.0, 0.66, 0.10, 0.95)],
		[0.40, Color(1.0, 0.88, 0.38, 0.98)],
		[0.18, Color(1.0, 0.98, 0.85, 1.0)],
	]
	for layer in layers:
		var s := float(layer[0])
		var col: Color = layer[1]
		col.a *= strength
		var pts := PackedVector2Array([
			tip + Vector2(-w * s, 0),
			tip + Vector2(-w * 0.72 * s, -h * 0.42 * s),
			tip + Vector2(lean * s, -h * s),
			tip + Vector2(w * 0.78 * s, -h * 0.40 * s),
			tip + Vector2(w * s, 0),
			tip + Vector2(0, h * 0.10 * s),
		])
		ci.draw_colored_polygon(pts, col)
	ci.draw_circle(tip, clampf(r * 0.035, 1.5, 5.0),
		Color(1.0, 0.80, 0.35, strength))


## Deterministic capped sparks around a point (no RNG state, no
## per-frame allocation beyond the draw calls).  `count` is the cap.
static func draw_sparks(ci: CanvasItem, origin: Vector2, r: float,
		t: float, count: int, intensity: float) -> void:
	if count <= 0 or intensity <= 0.02:
		return
	for i in count:
		var seed := float(i) * 0.6180339887
		var ph := fmod(t * (0.55 + intensity * 0.9) + seed, 1.0)
		var ang := -PI * 0.5 + sin(seed * 39.0) * 1.15
		var dist := ph * r * (0.35 + intensity * 0.75) \
			* (0.55 + 0.45 * fmod(seed * 7.0, 1.0))
		var p := origin + Vector2(cos(ang), sin(ang)) * dist \
			+ Vector2(sin(t * 3.0 + seed * 20.0) * r * 0.03,
				-ph * r * 0.22 + ph * ph * r * 0.30)
		var a := (1.0 - ph) * 0.95 * intensity
		var rad := clampf(r * 0.022 * (1.0 - ph * 0.7), 0.7, 3.2)
		ci.draw_line(p, p - Vector2(cos(ang), sin(ang)) * rad * 3.0,
			Color(1.0, 0.72, 0.20, a), rad * 0.9, true)
		ci.draw_circle(p, rad, Color(1.0, 0.86, 0.40, a))


## Soft rising smoke wisps (capped, deterministic).
static func draw_smoke(ci: CanvasItem, origin: Vector2, r: float,
		t: float, count: int, alpha: float) -> void:
	if count <= 0 or alpha <= 0.01:
		return
	for i in count:
		var ph := fmod(t * 0.22 + float(i) * 0.37, 1.0)
		var p := origin + Vector2(
			sin(float(i) * 1.9 + t * 0.8) * r * 0.10 + ph * r * 0.16,
			-r * 0.10 - ph * r * 0.85)
		ci.draw_circle(p, r * (0.07 + ph * 0.16),
			Color(0.72, 0.70, 0.66, (1.0 - ph) * alpha))


## The central clock face shared by both bombs: dark domed dial,
## tick marks, glowing perfect-circle progress ring and gold serif
## text, ALL centred on `centre` with ring radius DIAL_RATIO*r.
## `fraction` is the exact value shown by the ring (probability or
## time remaining); `ring_color` its exact band colour.
static func draw_dial(ci: CanvasItem, centre: Vector2, r: float,
		fraction: float, ring_color: Color, text: String,
		t: float, glow: float, font_size_ratio: float) -> void:
	var dr := dial_radius(r)
	if dr < 8.0:
		return
	var frac := clampf(fraction, 0.0, 1.0)
	# Domed dark face with warm centre light (approved dial).
	var steps := 18
	for i in range(steps, 0, -1):
		var u := float(i) / float(steps)
		var col := Color(0.05, 0.03, 0.02).lerp(
			Color(0.40, 0.17, 0.05), (1.0 - u) * 0.9)
		ci.draw_circle(centre + Vector2(-dr * 0.10, -dr * 0.12) * (1.0 - u),
			dr * u, col)
	# Inner warm glow behind the numerals.
	for i in range(5, 0, -1):
		ci.draw_circle(centre, dr * (0.30 + float(i) * 0.11),
			Color(ring_color, 0.085 * glow))
	# Tick marks inside the ring (12 major, minor between).
	for i in 60:
		var a := -PI * 0.5 + TAU * float(i) / 60.0
		var major := i % 5 == 0
		var inner := dr * (0.80 if major else 0.845)
		ci.draw_line(centre + Vector2(cos(a), sin(a)) * inner,
			centre + Vector2(cos(a), sin(a)) * dr * 0.885,
			Color(GOLD, 0.85 if major else 0.38),
			clampf(dr * (0.030 if major else 0.016), 1.0, 4.0), true)
	# Ring track + exact progress arc: one radius, one centre.
	var ring_r := dr * 0.94
	var ring_w := clampf(dr * 0.115, 3.0, 14.0)
	ci.draw_arc(centre, ring_r, 0, TAU, 96,
		Color(0.16, 0.09, 0.04, 0.95), ring_w * 1.35, true)
	ci.draw_arc(centre, ring_r, 0, TAU, 96,
		Color(ring_color.darkened(0.62), 0.85), ring_w, true)
	if frac > 0.001:
		# Halo, body and bright core of the glowing arc.
		ci.draw_arc(centre, ring_r, -PI * 0.5,
			-PI * 0.5 + TAU * frac, 96,
			Color(ring_color, 0.22 * glow), ring_w * 2.6, true)
		ci.draw_arc(centre, ring_r, -PI * 0.5,
			-PI * 0.5 + TAU * frac, 96, ring_color, ring_w, true)
		ci.draw_arc(centre, ring_r, -PI * 0.5,
			-PI * 0.5 + TAU * frac, 96,
			Color(1.0, 0.95, 0.80, 0.55 * glow), ring_w * 0.38, true)
		# Burning head at the arc's leading edge.
		var head_a := -PI * 0.5 + TAU * frac
		var head := centre + Vector2(cos(head_a), sin(head_a)) * ring_r
		ci.draw_circle(head, ring_w * 0.95,
			Color(ring_color, 0.35 * glow))
		ci.draw_circle(head, ring_w * 0.45,
			Color(1.0, 0.96, 0.84, 0.95))
	# Brass rim over the artwork housing edge + glass sheen.
	ci.draw_arc(centre, dr * 1.005, 0, TAU, 96,
		Color(BRASS, 0.95), clampf(dr * 0.045, 1.5, 6.0), true)
	ci.draw_arc(centre, dr * 0.97, PI * 1.04, PI * 1.52, 32,
		Color(1.0, 0.92, 0.72, 0.20), dr * 0.07, true)
	# Gold English serif numerals, optically centred on `centre`.
	var font := serif_font()
	if font != null and text != "":
		var fs := int(dr * font_size_ratio)
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, fs).x
		if tw > dr * 1.52: # e.g. 100% must stay inside the dial
			fs = maxi(10, int(float(fs) * dr * 1.52 / tw))
			tw = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
				-1, fs).x
		var ascent := font.get_ascent(fs)
		var descent := font.get_descent(fs)
		var baseline := centre.y + (ascent - descent) * 0.5
		# Engraved shadow, then warm gold face.
		ci.draw_string(font, Vector2(centre.x - tw * 0.5 + 1.5,
			baseline + 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0, 0, 0, 0.75))
		ci.draw_string(font, Vector2(centre.x - tw * 0.5, baseline),
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD_TEXT)
