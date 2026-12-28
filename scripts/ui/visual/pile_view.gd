class_name EKPileView
extends Control
## Phase 2A (v1.29) honest pile rendering.
##
## One reusable component for both centre piles. Inputs are the
## REAL pile state only: actual count, the real top card (deck =
## face-down back) and, for the discard, up to four real previous
## cards. There are no dummy identities, no scattered full-card
## underlays and no random placement.
##
## Geometry / perspective (shared by deck and discard, every
## screen): the stack footprint is anchored at the bottom of the
## widget; the top face rises by height_px() along one fixed
## extrusion vector (slightly right as it drops to the base, so
## the bottom and right stock faces show). Height is linear in
## the real count, so it is monotonic and honest:
##   0-1 cards flat, 2 nearly flat, 15 clearly thicker,
##   30 substantial, 45 the sensible maximum.
## The deck is squared: aligned stock faces with subtle strata,
## never fanned or rotated copies. The discard shows at most the
## four previous real cards, each settled within a few px and
## ~2 degrees of the common stack centre. Exactly one contact
## shadow is drawn, growing with stack height; the top card view
## itself is shadowless so shadows never stack up.

enum Kind { DECK, DISCARD }

const MAX_PREVIOUS := 4
const REFERENCE_WIDTH := 214.0 # PILE_SIZE.x; all px scale from it
const PER_CARD_PX := 0.58 # stock thickness per real card
const MAX_HEIGHT_PX := 26.0 # reached at ~45 cards

var kind: int = Kind.DECK
var pile_count := 0
var top_card: Dictionary = {}
var previous_cards: Array = [] # real dicts, oldest first, <=4

var _card_size := Vector2(214, 300)
var _top_view: EKCardView
var _sig := ""


func _init(p_kind: int = Kind.DECK,
		p_card_size := Vector2(214, 300)) -> void:
	kind = p_kind
	_card_size = p_card_size
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_view = EKCardView.new({}, kind == Kind.DECK, _card_size)
	_top_view.name = "top"
	_top_view.disabled = true
	_top_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_view.set_flat_shadow(true) # PileView owns the one shadow
	add_child(_top_view)
	_apply_size()
	_layout_top()


## Widget footprint: card + room for the tallest stack to rise
## into + shadow margin. Layout stays stable as count changes;
## only the top face moves, which is the honest height signal.
func footprint_size() -> Vector2:
	var s := _scale()
	return _card_size + Vector2(18.0, MAX_HEIGHT_PX + 14.0) * s


func _scale() -> float:
	return clampf(_card_size.x / REFERENCE_WIDTH, 0.4, 1.6)


func _apply_size() -> void:
	custom_minimum_size = footprint_size()
	size = footprint_size()


func set_card_size(p_card_size: Vector2) -> void:
	if _card_size == p_card_size:
		return
	_card_size = p_card_size
	_top_view.set_card_size(_card_size)
	_apply_size()
	_layout_top()
	queue_redraw()


## Feed real state. `previous` is only meaningful for the
## discard: real cards below the top, oldest first. It is
## trimmed to the newest MAX_PREVIOUS, de-duplicated, and any
## entry equal to the top card is dropped, so a refresh can
## never show a stale or duplicated card.
func set_pile(count: int, top: Dictionary = {},
		previous: Array = []) -> void:
	count = maxi(0, count)
	var prev: Array = []
	if kind == Kind.DISCARD and count > 1:
		var seen := {}
		var top_id := int(top.get("id", -1))
		for c in previous:
			if not (c is Dictionary) or (c as Dictionary).is_empty():
				continue
			var cid := int((c as Dictionary).get("id", -1))
			if cid == top_id or seen.has(cid):
				continue
			seen[cid] = true
			prev.append((c as Dictionary).duplicate())
		while prev.size() > MAX_PREVIOUS:
			prev.pop_front()
		# Never claim more previous cards than the pile holds.
		while prev.size() > count - 1:
			prev.pop_front()
	var sig := "%d|%d|%d|" % [kind, count, int(top.get("id", -1))]
	for c in prev:
		sig += "%d," % int((c as Dictionary).get("id", -1))
	if sig == _sig:
		return
	_sig = sig
	pile_count = count
	top_card = top.duplicate()
	previous_cards = prev
	if pile_count <= 0:
		_top_view.visible = false
	else:
		_top_view.visible = true
		_top_view.set_card(top_card, kind == Kind.DECK)
	_layout_top()
	queue_redraw()


## Honest stack height in px for the current count/size.
func height_px() -> float:
	return height_for_count(pile_count, _card_size.x)


static func height_for_count(count: int, card_width: float) -> float:
	if count <= 1:
		return 0.0
	var s := clampf(card_width / REFERENCE_WIDTH, 0.4, 1.6)
	return minf(float(count - 1) * PER_CARD_PX, MAX_HEIGHT_PX) * s


func previous_ids() -> Array:
	var out: Array = []
	for c in previous_cards:
		out.append(int((c as Dictionary).get("id", -1)))
	return out


func top_card_id() -> int:
	return int(top_card.get("id", -1)) if pile_count > 0 else -1


## One shadow, proportional to height: bigger/softer/darker as
## the stack rises. Exposed for tests.
func shadow_grow_px() -> float:
	return float(EKShadow.params(shadow_elevation())["grow"]) * _scale()


func shadow_alpha() -> float:
	return float(EKShadow.params(shadow_elevation())["alpha"])


## v1.30 Phase 2B: pile shadow elevation derives from the
## honest Phase 2A stack height through the shared model.
func shadow_elevation() -> float:
	return EKShadow.elevation_for_height(height_px())


## Deterministic settle for a real previous discard card:
## within +-5px / +-2.2deg of the common centre (scaled).
## Same card id always settles the same way; nothing random.
func settle_for(card_id: int) -> Dictionary:
	var s := _scale()
	var h1 := fmod(sin(float(card_id) * 12.9898) * 43758.5453, 1.0)
	var h2 := fmod(sin(float(card_id) * 78.233) * 12543.123, 1.0)
	var h3 := fmod(sin(float(card_id) * 39.425) * 9876.543, 1.0)
	if h1 < 0.0: h1 += 1.0
	if h2 < 0.0: h2 += 1.0
	if h3 < 0.0: h3 += 1.0
	return {
		"offset": Vector2((h1 - 0.5) * 10.0, (h2 - 0.5) * 8.0) * s,
		"rot": (h3 - 0.5) * 4.4,
	}


## Base (footprint) rect: bottom-anchored inside the widget.
func _base_rect() -> Rect2:
	var s := _scale()
	var origin := Vector2(7.0 * s,
		size.y - 9.0 * s - _card_size.y)
	return Rect2(origin, _card_size)


## Top face rect: base raised along the shared extrusion vector.
func _top_rect() -> Rect2:
	var h := height_px()
	var base := _base_rect()
	return Rect2(base.position + Vector2(-h * 0.35, -h), _card_size)


func top_global_rect() -> Rect2:
	var r := _top_rect()
	return Rect2(global_position + r.position, r.size)


func _layout_top() -> void:
	if _top_view == null:
		return
	var r := _top_rect()
	_top_view.position = r.position
	_top_view.size = r.size
	_top_view.pivot_offset = r.size * 0.5


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_top()
		queue_redraw()


func _draw() -> void:
	var s := _scale()
	var base := _base_rect()
	if pile_count <= 0:
		# Empty slot: flat felt-dark outline, no height, no shadow.
		var slot := StyleBoxFlat.new()
		slot.bg_color = Color(0.05, 0.13, 0.09, 0.38)
		slot.set_corner_radius_all(int(12.0 * s))
		slot.set_border_width_all(maxi(1, int(2.0 * s)))
		slot.border_color = Color(0.85, 0.68, 0.38, 0.55)
		draw_style_box(slot, base)
		return
	var top := _top_rect()
	var h := height_px()
	# v1.30: the single contact shadow, shared EKShadow model,
	# lower-right of the base, growing with real stack height.
	EKShadow.draw_contact(self, Rect2(
		base.position + Vector2(0, 4.0 * s), base.size),
		16.0 * s, shadow_elevation())
	if h > 0.4:
		_draw_stock_faces(top, base, h, s)
	# Real previous discard cards, oldest first, compact around
	# the common centre. No per-card shadow.
	if kind == Kind.DISCARD and not previous_cards.is_empty():
		var n := previous_cards.size()
		for i in n:
			var card: Dictionary = previous_cards[i]
			var settle := settle_for(int(card.get("id", -1)))
			# Older cards sit deeper (nearer the base), newer
			# ones nearer the top face.
			var depth_t := float(i + 1) / float(n + 1)
			var centre := base.get_center().lerp(
				top.get_center(), depth_t) \
				+ (settle["offset"] as Vector2)
			var shade := lerpf(0.72, 0.92, depth_t)
			draw_set_transform(centre,
				deg_to_rad(float(settle["rot"])), Vector2.ONE)
			var paper := StyleBoxFlat.new()
			paper.bg_color = Color(0.93, 0.89, 0.79).darkened(
				1.0 - shade)
			paper.set_corner_radius_all(int(12.0 * s))
			paper.set_border_width_all(maxi(1, int(2.0 * s)))
			paper.border_color = Color(0.45, 0.36, 0.24, 0.85)
			draw_style_box(paper, Rect2(-_card_size * 0.5, _card_size))
			var tex := EKCardCatalog.texture_for(card)
			if tex != null:
				# v1.34: full-bleed 5:7 art, no inset distortion.
				draw_texture_rect(tex,
					Rect2(-_card_size * 0.5, _card_size),
					false, Color(shade, shade, shade * 0.98))
			draw_rect(Rect2(-_card_size * 0.5, _card_size),
				Color(0.05, 0.03, 0.01, 0.14))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Squared stock: bottom + right faces between top face and
## base, with subtle strata lines (one per ~5 real cards).
## Aligned edges only — this is a squared deck, not a fan.
func _draw_stock_faces(top: Rect2, base: Rect2, h: float,
		s: float) -> void:
	var tl := top.position
	var tr := top.position + Vector2(top.size.x, 0)
	var bl := top.position + Vector2(0, top.size.y)
	var br := top.position + top.size
	var b_bl := base.position + Vector2(0, base.size.y)
	var b_br := base.position + base.size
	var b_tr := base.position + Vector2(base.size.x, 0)
	# Right face (slightly darker: light comes from upper-left).
	draw_colored_polygon(PackedVector2Array([tr, b_tr, b_br, br]),
		Color(0.80, 0.74, 0.62))
	# Bottom face.
	draw_colored_polygon(PackedVector2Array([bl, br, b_br, b_bl]),
		Color(0.88, 0.82, 0.69))
	# Strata: thin separator lines across both faces.
	var strata := clampi(int(round(float(pile_count) / 5.0)), 1, 9)
	for i in range(1, strata + 1):
		var t := float(i) / float(strata + 1)
		var off := (base.position - top.position) * t
		var line_col := Color(0.42, 0.34, 0.22, 0.45)
		draw_line(bl + off, br + off, line_col, maxf(1.0, s), true)
		draw_line(tr + off, br + off, line_col, maxf(1.0, s), true)
	# Edge definition: base outline + corner seam.
	var edge := Color(0.35, 0.27, 0.16, 0.9)
	draw_line(b_bl, b_br, edge, maxf(1.2, 1.4 * s), true)
	draw_line(b_tr, b_br, edge, maxf(1.2, 1.4 * s), true)
	draw_line(br, b_br, edge, maxf(1.0, 1.2 * s), true)
	# Warm light catch along the top face's lower/right rim.
	draw_line(bl + Vector2(6 * s, -1), br + Vector2(-6 * s, -1),
		Color(1, 1, 1, 0.25), maxf(1.0, 1.6 * s), true)
	draw_line(tr + Vector2(-1, 6 * s), br + Vector2(-1, -6 * s),
		Color(1, 1, 1, 0.16), maxf(1.0, 1.6 * s), true)
