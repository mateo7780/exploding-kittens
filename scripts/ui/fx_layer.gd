class_name EKFXLayer
extends Control
## v1.16 polished lightweight FX: flash, particles, smoke, rings.
## Capped particle counts for POCO M4; mouse-transparent.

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
	var count := 42
	var cols := [Color(1,0.75,0.2), Color(1,0.4,0.12), Color(1,0.9,0.55)]
	var speed := 360.0
	var life := 0.9
	if kind == "explosion":
		count = 90
		speed = 560.0
		life = 1.25
		_flash = 0.55
		_flash_color = Color(1, 0.72, 0.30)
		shake_amount = 14.0
	elif kind == "defuse":
		count = 54
		cols = [Color(0.35,0.95,0.45), Color(0.65,1,0.75), Color(1,0.9,0.4)]
		speed = 300.0
		_flash = 0.22
		_flash_color = Color(0.55, 1, 0.65)
	elif kind == "kitten":
		count = 60
		speed = 420.0
		_flash = 0.35
		_flash_color = Color(1, 0.45, 0.25)
		shake_amount = 8.0
	elif kind == "nope":
		count = 44
		cols = [Color(1,0.15,0.25), Color(1,0.5,0.55), Color(1,1,1)]
		speed = 340.0
	elif kind == "draw":
		count = 26
		cols = [Color(1,0.9,0.5), Color(1,1,1), Color(0.55,0.85,1)]
		speed = 220.0
		life = 0.65
	var parts: Array = []
	for i in count:
		var a := TAU * float(i) / float(count) + randf_range(-0.12, 0.12)
		var sp := speed * randf_range(0.35, 1.0)
		parts.append({"p": pos, "v": Vector2(cos(a), sin(a)) * sp + Vector2(0, -70),
			"r": randf_range(3.0, 8.0), "c": cols[i % cols.size()],
			"smoke": kind == "explosion" and i % 3 == 0})
	_bursts.append({"pos": pos, "t": 0.0, "life": life, "kind": kind, "parts": parts})
	if _bursts.size() > 5:
		_bursts.pop_front()
	queue_redraw()

func active_count() -> int:
	return _bursts.size()

func _process(delta: float) -> void:
	if _bursts.is_empty() and _flash <= 0.0 and shake_amount <= 0.1:
		return
	_flash = maxf(0.0, _flash - delta * 1.8)
	shake_amount = maxf(0.0, shake_amount - delta * 34.0)
	for b in _bursts:
		b["t"] = float(b["t"]) + delta
		for part in b["parts"]:
			part["v"] = (part["v"] as Vector2) + Vector2(0, 520.0 * delta if not bool(part["smoke"]) else -120.0 * delta)
			part["v"] = (part["v"] as Vector2) * pow(0.18, delta)
			part["p"] = (part["p"] as Vector2) + (part["v"] as Vector2) * delta
	_bursts = _bursts.filter(func(b): return float(b["t"]) < float(b["life"]))
	queue_redraw()

func _draw() -> void:
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(_flash_color, _flash * 0.55))
	for b in _bursts:
		var t := float(b["t"]) / float(b["life"])
		var pos: Vector2 = b["pos"]
		# Expanding shock ring.
		draw_arc(pos, 24.0 + t * 190.0, 0, TAU, 56, Color(1, 0.82, 0.35, (1.0 - t) * 0.75), 7.0 * (1.0 - t) + 1.5, true)
		draw_arc(pos, 12.0 + t * 120.0, 0, TAU, 48, Color(1, 1, 1, (1.0 - t) * 0.55), 3.5, true)
		for part in b["parts"]:
			var col: Color = part["c"]
			if bool(part["smoke"]):
				col = Color(0.28, 0.25, 0.24, (1.0 - t) * 0.42)
				draw_circle(part["p"], float(part["r"]) * (1.0 + t * 3.2), col)
			else:
				col.a = 1.0 - t
				var p: Vector2 = part["p"]
				var v: Vector2 = part["v"]
				draw_line(p, p - v.normalized() * float(part["r"]) * 2.4, col, float(part["r"]) * 0.75, true)
				draw_circle(p, float(part["r"]) * (1.0 - t * 0.55), col)
