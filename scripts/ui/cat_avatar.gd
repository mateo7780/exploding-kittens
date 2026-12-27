class_name EKCatAvatar
extends Control
## v1.17 elegant brass-framed cat characters, muted/serious:
## 0 taco, 1 watermelon, 2 rainbow, 3 potato, 4 beard.
## v1.19 five more original silhouettes: 5 pirate, 6 astronaut,
## 7 crown, 8 ninja, 9 wizard. Distinct outline, readable small.
const AVATAR_COUNT := 10

var character := 0
var ring_color := Color.WHITE
var highlighted := false
var dimmed := false
var muted := false # v1.20 non-current players slightly dimmer

func _init(p_character := 0, p_size := Vector2(112, 112)) -> void:
	character = p_character
	custom_minimum_size = p_size
	size = p_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_state(p_character: int, p_ring: Color, p_highlighted: bool, p_dimmed := false, p_muted := false) -> void:
	character = p_character
	ring_color = p_ring
	highlighted = p_highlighted
	dimmed = p_dimmed
	muted = p_muted
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 4.0
	if r < 18.0:
		return
	var alpha := 0.45 if dimmed else (0.70 if muted else 1.0)
	if highlighted:
		# v1.20 gold halo: layered glow so current player is unmistakable.
		for i in 4:
			draw_circle(c, r + 12.0 - float(i) * 3.0,
				Color(1, 0.76, 0.16, (0.10 + float(i) * 0.09) * alpha))
	draw_circle(c + Vector2(2.5, 5), r, Color(0.05, 0.03, 0.015, 0.30 * alpha)) # v1.30 EKShadow light
	var bg: Color = [Color(0.45, 0.26, 0.12), Color(0.10, 0.32, 0.20), Color(0.13, 0.20, 0.30), Color(0.32, 0.22, 0.14), Color(0.28, 0.18, 0.34), Color(0.16, 0.14, 0.18), Color(0.12, 0.24, 0.34), Color(0.36, 0.24, 0.10), Color(0.14, 0.16, 0.20), Color(0.22, 0.16, 0.38)][character % AVATAR_COUNT]
	bg.a = alpha
	draw_circle(c, r, bg)
	# Inner scene disc clipped visually by drawing character inside ring.
	draw_circle(c, r - 7.0, Color(0.16, 0.11, 0.07, alpha))
	match character % AVATAR_COUNT:
		0: _taco(c, r, alpha)
		1: _melon(c, r, alpha)
		2: _rainbow(c, r, alpha)
		3: _potato(c, r, alpha)
		4: _beard(c, r, alpha)
		5: _pirate(c, r, alpha)
		6: _astronaut(c, r, alpha)
		7: _crown(c, r, alpha)
		8: _ninja(c, r, alpha)
		9: _wizard(c, r, alpha)
	# v1.28 brass frame: dark base ring, lit top bevel, shaded
	# bottom, tiny rivets; gold halo ring when it is their turn.
	draw_arc(c, r - 1.0, 0, TAU, 64, Color(0.30, 0.21, 0.09, alpha),
		11.0 if highlighted else 7.0, true)
	draw_arc(c, r - 2.0, 0, TAU, 64, Color(1.0, 0.80, 0.22, alpha) if highlighted else Color(0.78, 0.62, 0.32, alpha), 10.0 if highlighted else 5.0, true)
	draw_arc(c, r - 2.0, PI * 1.02, PI * 1.98, 40,
		Color(1.0, 0.92, 0.62, 0.75 * alpha), 3.0, true)
	draw_arc(c, r - 2.0, PI * 0.08, PI * 0.92, 40,
		Color(0.25, 0.16, 0.06, 0.65 * alpha), 3.0, true)
	for ri in 8:
		var ra := TAU * float(ri) / 8.0 + PI / 8.0
		var rp := c + Vector2(cos(ra), sin(ra)) * (r - 2.0)
		draw_circle(rp, 2.0, Color(0.55, 0.41, 0.20, alpha))
		draw_circle(rp + Vector2(-0.6, -0.7), 0.9,
			Color(1.0, 0.92, 0.66, alpha))
	draw_arc(c, r - 7.0, 0, TAU, 64, Color(ring_color, alpha), 3.0, true)
	draw_arc(c, r - 8.0, PI * 1.05, PI * 1.55, 24, Color(1, 1, 1, 0.55 * alpha), 4.0, true)

func _eyes(c: Vector2, r: float, alpha: float, sleepy := false) -> void:
	for s in [-1.0, 1.0]:
		var e := c + Vector2(s * r * 0.30, -r * 0.10)
		draw_circle(e, r * 0.17, Color(1, 1, 1, alpha))
		if sleepy:
			draw_arc(e, r * 0.12, 0.15 * PI, 0.85 * PI, 16, Color(0.12, 0.08, 0.05, alpha), 3.5, true)
		else:
			draw_circle(e + Vector2(s * r * 0.04, 0), r * 0.075, Color(0.08, 0.06, 0.05, alpha))
			draw_circle(e + Vector2(s * r * 0.07, -r * 0.04), r * 0.028, Color(1, 1, 1, alpha))

func _face(c: Vector2, r: float, alpha: float, sleepy := false) -> void:
	_eyes(c, r, alpha, sleepy)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-r*0.09, r*0.10), c + Vector2(r*0.09, r*0.10), c + Vector2(0, r*0.20)]), Color(0.95, 0.35, 0.45, alpha))
	draw_arc(c + Vector2(-r*0.13, r*0.18), r*0.14, 0.1*PI, 0.85*PI, 16, Color(0.15,0.08,0.05,alpha), 3.0, true)
	draw_arc(c + Vector2(r*0.13, r*0.18), r*0.14, 0.15*PI, 0.9*PI, 16, Color(0.15,0.08,0.05,alpha), 3.0, true)
	for s in [-1.0, 1.0]:
		for i in 3:
			var y := c.y + r * (0.08 + float(i) * 0.10)
			draw_line(Vector2(c.x + s*r*0.42, y), Vector2(c.x + s*r*0.72, y - r*0.06 + float(i)*r*0.05), Color(0.2,0.12,0.08,0.65*alpha), 2.0, true)

func _ears(c: Vector2, r: float, col: Color, alpha: float) -> void:
	for s in [-1.0, 1.0]:
		var base := c + Vector2(s*r*0.48, -r*0.42)
		draw_colored_polygon(PackedVector2Array([base+Vector2(-r*0.22,r*0.18), base+Vector2(s*r*0.05,-r*0.34), base+Vector2(r*0.24,r*0.14)]), Color(col, alpha))
		draw_colored_polygon(PackedVector2Array([base+Vector2(-r*0.10,r*0.08), base+Vector2(s*r*0.03,-r*0.18), base+Vector2(r*0.12,r*0.06)]), Color(1,0.62,0.68,alpha))

func _taco(c: Vector2, r: float, alpha: float) -> void:
	_ears(c, r, Color(0.72,0.45,0.20), alpha)
	# Taco shell arc + lettuce/tomato.
	draw_circle(c + Vector2(0, r*0.10), r*0.66, Color(0.78,0.55,0.28,alpha))
	draw_rect(Rect2(c.x-r*0.66, c.y-r*0.56, r*1.32, r*0.66), Color(0.88,0.78,0.60,alpha))
	for i in 7:
		var x := c.x - r*0.55 + float(i)*r*0.18
		draw_circle(Vector2(x, c.y-r*0.08 + (r*0.05 if i%2 else 0.0)), r*0.14, Color(0.30,0.55,0.28,alpha))
	for i in 4:
		draw_circle(c + Vector2(-r*0.42+float(i)*r*0.28, r*0.02), r*0.09, Color(0.65,0.20,0.16,alpha))
	draw_circle(c + Vector2(0,r*0.28), r*0.48, Color(0.82,0.62,0.38,alpha))
	_face(c + Vector2(0,r*0.18), r*0.82, alpha)
	draw_arc(c+Vector2(0,r*0.10), r*0.66, 0, PI, 40, Color(0.75,0.42,0.10,alpha), 5.0, true)

func _melon(c: Vector2, r: float, alpha: float) -> void:
	_ears(c, r, Color(0.16,0.62,0.34), alpha)
	draw_circle(c, r*0.68, Color(0.14,0.42,0.26,alpha))
	draw_circle(c, r*0.58, Color(0.72,0.38,0.42,alpha))
	for i in 9:
		var a := float(i) * TAU / 9.0
		var p := c + Vector2(cos(a), sin(a)) * r * 0.43
		draw_circle(p, r*0.045, Color(0.12,0.08,0.08,alpha))
	_face(c, r*0.9, alpha)

func _rainbow(c: Vector2, r: float, alpha: float) -> void:
	_ears(c, r, Color(0.96,0.96,0.98), alpha)
	draw_circle(c, r*0.66, Color(0.86,0.86,0.88,alpha))
	_face(c + Vector2(0,-r*0.08), r*0.9, alpha)
	var cols := [Color(0.62,0.22,0.18), Color(0.72,0.45,0.20), Color(0.78,0.62,0.28), Color(0.25,0.50,0.32), Color(0.28,0.42,0.58), Color(0.45,0.32,0.55)]
	for i in cols.size():
		var col: Color = cols[i]
		col.a = alpha
		var pts := PackedVector2Array()
		for j in 13:
			var t := float(j)/12.0
			pts.append(c + Vector2(lerpf(-r*0.18, -r*0.72, t), r*0.28 + t*r*0.38 + sin(t*PI)*r*0.10 + float(i)*r*0.055))
		draw_polyline(pts, col, r*0.075, true)

func _potato(c: Vector2, r: float, alpha: float) -> void:
	_ears(c, r, Color(0.62,0.42,0.24), alpha)
	draw_circle(c, r*0.68, Color(0.60,0.44,0.28,alpha))
	for i in 14:
		var a := float(i)*2.4
		var p := c + Vector2(cos(a), sin(a))*r*(0.35+0.025*float(i%5))
		draw_circle(p, r*0.055, Color(0.48,0.30,0.16,0.65*alpha))
	# Sprout.
	draw_line(c+Vector2(0,-r*0.62), c+Vector2(r*0.08,-r*0.82), Color(0.25,0.65,0.25,alpha), 4.0, true)
	draw_circle(c+Vector2(r*0.20,-r*0.82), r*0.14, Color(0.30,0.55,0.30,alpha))
	_face(c, r*0.9, alpha, true)

func _beard(c: Vector2, r: float, alpha: float) -> void:
	_ears(c, r, Color(0.45,0.45,0.52), alpha)
	draw_circle(c+Vector2(0,-r*0.08), r*0.62, Color(0.72,0.72,0.76,alpha))
	_face(c+Vector2(0,-r*0.16), r*0.88, alpha)
	# Big proud beard.
	var pts := PackedVector2Array()
	for i in 17:
		var t := float(i)/16.0
		var x := lerpf(-r*0.58, r*0.58, t)
		var y := c.y + r*0.18 + sin(t*PI)*r*0.58 + (r*0.08 if i%2 else 0.0)
		pts.append(Vector2(c.x+x, y))
	pts.append(c+Vector2(r*0.45,r*0.05))
	pts.append(c+Vector2(-r*0.45,r*0.05))
	draw_colored_polygon(pts, Color(0.36,0.25,0.15,alpha))
	for i in 6:
		var x := c.x - r*0.42 + float(i)*r*0.17
		draw_line(Vector2(x,c.y+r*0.22), Vector2(x+r*0.05,c.y+r*0.62), Color(0.25,0.16,0.09,0.6*alpha), 3.0, true)


func _base_cat(c: Vector2, r: float, alpha: float, fur: Color) -> void:
	_ears(c, r, fur, alpha)
	draw_circle(c, r * 0.66, Color(fur, alpha))
	draw_circle(c + Vector2(0, r * 0.22), r * 0.38, Color(0.92, 0.84, 0.72, alpha))
	_face(c, r * 0.9, alpha)

func _pirate(c: Vector2, r: float, alpha: float) -> void:
	_base_cat(c, r, alpha, Color(0.55, 0.38, 0.24))
	# Wide dark hat silhouette + brass badge.
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-r*0.78, -r*0.34), c + Vector2(-r*0.42, -r*0.78),
		c + Vector2(r*0.42, -r*0.78), c + Vector2(r*0.78, -r*0.34),
		c + Vector2(r*0.48, -r*0.22), c + Vector2(-r*0.48, -r*0.22)]),
		Color(0.13, 0.10, 0.10, alpha))
	draw_circle(c + Vector2(0, -r*0.52), r*0.16, Color(0.85, 0.68, 0.30, alpha))
	draw_circle(c + Vector2(-r*0.05, -r*0.55), r*0.035, Color(0.12,0.08,0.05,alpha))
	draw_circle(c + Vector2(r*0.05, -r*0.55), r*0.035, Color(0.12,0.08,0.05,alpha))
	# Eye patch + strap.
	draw_line(c + Vector2(-r*0.55, -r*0.28), c + Vector2(r*0.45, r*0.02), Color(0.10,0.08,0.07,alpha), 5.0, true)
	draw_circle(c + Vector2(r*0.28, -r*0.10), r*0.20, Color(0.10,0.08,0.07,alpha))
	# Gold earring.
	draw_arc(c + Vector2(-r*0.62, r*0.28), r*0.13, 0, TAU, 24, Color(0.90,0.70,0.28,alpha), 4.0, true)

func _astronaut(c: Vector2, r: float, alpha: float) -> void:
	_base_cat(c, r, alpha, Color(0.78, 0.62, 0.44))
	# Glass helmet ring + highlights + side pack silhouette.
	draw_arc(c, r*0.82, 0, TAU, 64, Color(0.78,0.84,0.88,alpha), 9.0, true)
	draw_arc(c, r*0.82, PI*1.08, PI*1.48, 24, Color(1,1,1,0.85*alpha), 6.0, true)
	draw_rect(Rect2(c.x-r*0.88, c.y-r*0.18, r*0.20, r*0.52), Color(0.62,0.66,0.70,alpha))
	draw_rect(Rect2(c.x+r*0.68, c.y-r*0.18, r*0.20, r*0.52), Color(0.62,0.66,0.70,alpha))
	draw_circle(c + Vector2(r*0.58, -r*0.58), r*0.09, Color(0.70,0.24,0.20,alpha))
	draw_line(c + Vector2(r*0.48, -r*0.42), c + Vector2(r*0.58, -r*0.52), Color(0.75,0.78,0.80,alpha), 4.0, true)
	# Chest lights.
	for i in 3:
		draw_circle(c + Vector2(-r*0.22 + float(i)*r*0.22, r*0.62), r*0.07,
			[Color(0.30,0.65,0.40,alpha), Color(0.85,0.68,0.30,alpha), Color(0.35,0.55,0.80,alpha)][i])

func _crown(c: Vector2, r: float, alpha: float) -> void:
	_base_cat(c, r, alpha, Color(0.72, 0.52, 0.34))
	# Tall crown silhouette with gems.
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-r*0.58, -r*0.38), c + Vector2(-r*0.58, -r*0.82),
		c + Vector2(-r*0.28, -r*0.52), c + Vector2(0, -r*0.92),
		c + Vector2(r*0.28, -r*0.52), c + Vector2(r*0.58, -r*0.82),
		c + Vector2(r*0.58, -r*0.38)]), Color(0.82,0.62,0.24,alpha))
	draw_rect(Rect2(c.x-r*0.58, c.y-r*0.44, r*1.16, r*0.16), Color(0.68,0.48,0.18,alpha))
	for i in 3:
		draw_circle(c + Vector2(-r*0.34 + float(i)*r*0.34, -r*0.36), r*0.08,
			[Color(0.62,0.20,0.24,alpha), Color(0.24,0.48,0.62,alpha), Color(0.28,0.58,0.36,alpha)][i])
	# Regal cape collar.
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-r*0.62, r*0.78), c + Vector2(-r*0.30, r*0.42),
		c + Vector2(r*0.30, r*0.42), c + Vector2(r*0.62, r*0.78)]),
		Color(0.42,0.16,0.22,alpha))

func _ninja(c: Vector2, r: float, alpha: float) -> void:
	_ears(c, r, Color(0.16,0.17,0.22), alpha)
	draw_circle(c, r*0.68, Color(0.16,0.17,0.22,alpha))
	# Pale eye slit only: unmistakable mask silhouette.
	draw_rect(Rect2(c.x-r*0.58, c.y-r*0.28, r*1.16, r*0.34), Color(0.84,0.70,0.52,alpha))
	_eyes(c + Vector2(0, r*0.02), r*0.92, alpha)
	# Headband + tails.
	draw_rect(Rect2(c.x-r*0.68, c.y-r*0.52, r*1.36, r*0.24), Color(0.55,0.18,0.20,alpha))
	draw_circle(c + Vector2(0, -r*0.40), r*0.13, Color(0.85,0.80,0.72,alpha))
	draw_line(c + Vector2(r*0.62, -r*0.42), c + Vector2(r*0.88, -r*0.10), Color(0.55,0.18,0.20,alpha), 8.0, true)
	draw_line(c + Vector2(r*0.62, -r*0.34), c + Vector2(r*0.82, r*0.08), Color(0.45,0.14,0.16,alpha), 7.0, true)
	# Small nose/mouth hint below mask.
	draw_arc(c + Vector2(0, r*0.30), r*0.16, 0.15*PI, 0.85*PI, 16, Color(0.72,0.76,0.82,0.8*alpha), 3.0, true)

func _wizard(c: Vector2, r: float, alpha: float) -> void:
	_base_cat(c, r, alpha, Color(0.58, 0.50, 0.66))
	# Tall pointed hat, bent tip, stars.
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-r*0.62, -r*0.30), c + Vector2(-r*0.18, -r*0.72),
		c + Vector2(r*0.28, -r*1.00), c + Vector2(r*0.18, -r*0.58),
		c + Vector2(r*0.62, -r*0.30)]), Color(0.26,0.20,0.48,alpha))
	draw_rect(Rect2(c.x-r*0.74, c.y-r*0.38, r*1.48, r*0.18), Color(0.20,0.15,0.38,alpha))
	for p in [Vector2(-r*0.18,-r*0.58), Vector2(r*0.12,-r*0.74), Vector2(r*0.02,-r*0.44)]:
		draw_circle(c + p, r*0.055, Color(0.92,0.78,0.36,alpha))
	# Silver beard.
	var pts := PackedVector2Array()
	for i in 13:
		var t := float(i) / 12.0
		pts.append(c + Vector2(lerpf(-r*0.48, r*0.48, t), r*0.30 + sin(t*PI)*r*0.52))
	pts.append(c + Vector2(r*0.34, r*0.18))
	pts.append(c + Vector2(-r*0.34, r*0.18))
	draw_colored_polygon(pts, Color(0.78,0.80,0.86,alpha))
