class_name EKFXLayer
extends Control
## v1.39 cinematic FX, capped for low-end phones (POCO M4).
## Explosion is multi-stage: white-hot flash -> expanding layered
## fireball -> radial sparks + tumbling brass fragments -> shock
## rings -> smoke aftermath.  Defuse is visually distinct: a calm
## green safe ring and gentle sparks, never a fireball.
## Mouse-transparent; sits above the table for the blast only.

const MAX_PARTICLES := 110
const MAX_BURSTS := 5

var _bursts: Array = []
var _flash := 0.0
var _flash_color := Color(1, 0.75, 0.35)
var shake_amount := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 900
	z_as_relative = false


func burst(pos: Vector2, kind: String) -> void:
	var sparks := 36
	var fragments := 0
	var smoke := 0
	var cols := [Color(1, 0.75, 0.2), Color(1, 0.4, 0.12),
		Color(1, 0.9, 0.55)]
	var speed := 340.0
	var life := 0.9
	if kind == "explosion":
		sparks = 64
		fragments = 18
		smoke = 16
		speed = 620.0
		life = 1.65
		_flash = 0.85
		_flash_color = Color(1.0, 0.82, 0.45)
		shake_amount = 16.0
	elif kind == "defuse":
		sparks = 34
		cols = [Color(0.35, 0.95, 0.45), Color(0.65, 1, 0.75),
			Color(1, 0.9, 0.4)]
		speed = 260.0
		life = 1.0
		_flash = 0.16
		_flash_color = Color(0.55, 1, 0.65)
	elif kind == "kitten":
		sparks = 48
		smoke = 6
		speed = 420.0
		life = 1.1
		_flash = 0.32
		_flash_color = Color(1, 0.45, 0.25)
		shake_amount = 8.0
	elif kind == "nope":
		sparks = 38
		cols = [Color(1, 0.15, 0.25), Color(1, 0.5, 0.55),
			Color(1, 1, 1)]
		speed = 320.0
	elif kind == "draw":
		sparks = 22
		cols = [Color(1, 0.9, 0.5), Color(1, 1, 1),
			Color(0.55, 0.85, 1)]
		speed = 210.0
		life = 0.65
	elif kind == "entrance":
		sparks = 26
		speed = 300.0
		life = 0.7
	var parts: Array = []
	for i in sparks:
		var a := TAU * float(i) / float(maxi(1, sparks)) \
			+ randf_range(-0.14, 0.14)
		var sp := speed * randf_range(0.30, 1.0)
		parts.append({"type": "spark", "p": pos,
			"v": Vector2(cos(a), sin(a)) * sp + Vector2(0, -60),
			"r": randf_range(2.5, 6.5), "c": cols[i % cols.size()],
			"rot": a, "vr": 0.0})
	for i in fragments:
		var a := TAU * float(i) / float(maxi(1, fragments)) \
			+ randf_range(-0.2, 0.2)
		var sp := speed * randf_range(0.35, 0.8)
		parts.append({"type": "fragment", "p": pos,
			"v": Vector2(cos(a), sin(a)) * sp + Vector2(0, -140),
			"r": randf_range(5.0, 13.0),
			"c": Color(0.55, 0.38, 0.18) if i % 3 else Color(0.22, 0.16, 0.10),
			"rot": randf_range(0.0, TAU), "vr": randf_range(-9.0, 9.0)})
	for i in smoke:
		var a := TAU * float(i) / float(maxi(1, smoke)) \
			+ randf_range(-0.3, 0.3)
		parts.append({"type": "smoke",
			"p": pos + Vector2(cos(a), sin(a)) * randf_range(6.0, 42.0),
			"v": Vector2(cos(a), sin(a)) * randf_range(24.0, 90.0)
				+ Vector2(0, -55),
			"r": randf_range(14.0, 30.0), "c": Color(0.30, 0.27, 0.25),
			"rot": 0.0, "vr": 0.0})
	# Hard particle cap across all live bursts (low-end budget).
	while particle_count() + parts.size() > MAX_PARTICLES \
			and not _bursts.is_empty():
		_bursts.pop_front()
	_bursts.append({"pos": pos, "t": 0.0, "life": life,
		"kind": kind, "parts": parts})
	if _bursts.size() > MAX_BURSTS:
		_bursts.pop_front()
	queue_redraw()


func active_count() -> int:
	return _bursts.size()


func particle_count() -> int:
	var n := 0
	for b in _bursts:
		n += (b["parts"] as Array).size()
	return n


func _process(delta: float) -> void:
	if _bursts.is_empty() and _flash <= 0.0 and shake_amount <= 0.1:
		return
	_flash = maxf(0.0, _flash - delta * 2.6)
	shake_amount = maxf(0.0, shake_amount - delta * 30.0)
	for b in _bursts:
		b["t"] = float(b["t"]) + delta
		for part in b["parts"]:
			var v: Vector2 = part["v"]
			match String(part["type"]):
				"smoke":
					v += Vector2(0, -95.0 * delta)
					v *= pow(0.35, delta)
				"fragment":
					v += Vector2(0, 780.0 * delta)
					v *= pow(0.55, delta)
					part["rot"] = float(part["rot"]) \
						+ float(part["vr"]) * delta
				_:
					v += Vector2(0, 430.0 * delta)
					v *= pow(0.16, delta)
			part["v"] = v
			part["p"] = (part["p"] as Vector2) + v * delta
	_bursts = _bursts.filter(
		func(b): return float(b["t"]) < float(b["life"]))
	queue_redraw()


func _draw() -> void:
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size),
			Color(_flash_color, _flash * 0.50))
	for b in _bursts:
		var t := float(b["t"]) / float(b["life"])
		var pos: Vector2 = b["pos"]
		var kind := String(b["kind"])
		if kind == "explosion":
			_draw_fireball(pos, float(b["t"]))
		# Shock / safe rings.
		var ring_col := Color(0.40, 0.95, 0.50) if kind == "defuse" \
			else Color(1, 0.82, 0.35)
		draw_arc(pos, 24.0 + t * 210.0, 0, TAU, 64,
			Color(ring_col, (1.0 - t) * 0.75),
			7.0 * (1.0 - t) + 1.5, true)
		draw_arc(pos, 12.0 + t * 135.0, 0, TAU, 56,
			Color(1, 1, 1, (1.0 - t) * 0.50), 3.5, true)
		for part in b["parts"]:
			var p: Vector2 = part["p"]
			var col: Color = part["c"]
			match String(part["type"]):
				"smoke":
					var grow := 1.0 + t * 2.6
					draw_circle(p, float(part["r"]) * grow,
						Color(col, (1.0 - t) * 0.36))
					draw_circle(p + Vector2(6, -8),
						float(part["r"]) * grow * 0.62,
						Color(0.42, 0.39, 0.36, (1.0 - t) * 0.26))
				"fragment":
					var rr := float(part["r"])
					var rot := float(part["rot"])
					var pts := PackedVector2Array()
					for k in 5:
						var a := rot + TAU * float(k) / 5.0
						var rad := rr * (0.65 + 0.35 * sin(float(k) * 2.4))
						pts.append(p + Vector2(cos(a), sin(a)) * rad)
					col.a = 1.0 - t * t
					draw_colored_polygon(pts, col)
					draw_circle(p, rr * 0.28,
						Color(0.95, 0.72, 0.34, col.a * 0.8))
				_:
					col.a = 1.0 - t
					var v: Vector2 = part["v"]
					if v.length() > 1.0:
						draw_line(p, p - v.normalized()
							* float(part["r"]) * 2.6, col,
							float(part["r"]) * 0.72, true)
					draw_circle(p, float(part["r"]) * (1.0 - t * 0.5), col)


## Stage 2 of the explosion: layered fireball that blooms fast,
## then cools and thins into the smoke aftermath.
func _draw_fireball(pos: Vector2, elapsed: float) -> void:
	if elapsed > 0.85:
		return
	var u := clampf(elapsed / 0.85, 0.0, 1.0)
	var bloom := 1.0 - pow(1.0 - clampf(elapsed / 0.38, 0.0, 1.0), 3.0)
	var base_r := 26.0 + bloom * 150.0
	var fade := 1.0 - clampf((elapsed - 0.38) / 0.47, 0.0, 1.0)
	var layers := [
		[1.00, Color(0.85, 0.22, 0.04)],
		[0.78, Color(0.98, 0.45, 0.07)],
		[0.55, Color(1.0, 0.68, 0.14)],
		[0.34, Color(1.0, 0.88, 0.42)],
		[0.18, Color(1.0, 0.98, 0.86)],
	]
	for layer in layers:
		var s := float(layer[0])
		var col: Color = layer[1]
		# Irregular lobes so it reads as fire, not a disc.
		for k in 7:
			var a := TAU * float(k) / 7.0 + u * 0.7
			var lobe := pos + Vector2(cos(a), sin(a)) * base_r * s * 0.34
			draw_circle(lobe, base_r * s * 0.72,
				Color(col, 0.30 * fade))
		draw_circle(pos, base_r * s, Color(col, 0.42 * fade))
