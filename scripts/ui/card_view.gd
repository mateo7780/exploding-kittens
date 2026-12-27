class_name EKCardView
extends Button
## One card face: original artwork from assets/cards/ when available,
## otherwise a coloured procedural fallback (icon + Persian/English name).
## A Persian name strip is drawn over the bottom of the artwork.

var card: Dictionary = {}
var face_down := false
## v1.22 centre-pile stack depth: 0 = single flat card (fan hand),
## 1..8 = layered card-stock edges + soft shadow below/right of
## the top card. v1.28 hyper-real piles: the actual previous cards
## of the pile are drawn underneath, each offset and slightly
## rotated with paper edge and shadow, so the discard reads as
## real cards piling up. The top card's original image and shape
## are untouched.
var depth_layers := 0
var pile_underlays: Array = [] # [{card, face_down, offset, rot, shade}]
var _underlay_sig := ""
var _selected := false
var _playable := true
var _tex_rect: TextureRect
var _strip: Label
var _fallback_box: VBoxContainer


func _init(p_card: Dictionary = {}, p_face_down := false,
		card_size := Vector2(104, 146)) -> void:
	card = p_card
	face_down = p_face_down
	custom_minimum_size = card_size
	clip_contents = true
	focus_mode = Control.FOCUS_NONE

	_tex_rect = TextureRect.new()
	_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tex_rect.offset_left = 2
	_tex_rect.offset_top = 2
	_tex_rect.offset_right = -2
	_tex_rect.offset_bottom = -2
	_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex_rect)

	_fallback_box = VBoxContainer.new()
	_fallback_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fallback_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_fallback_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fallback_box)

	_strip = Label.new()
	_strip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.offset_top = -30
	_strip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_strip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_theme_font_size_override("font_size", 17)
	_strip.add_theme_color_override("font_color", Color.WHITE)
	var strip_bg := StyleBoxFlat.new()
	strip_bg.bg_color = Color(0.07, 0.04, 0.02, 0.72)
	strip_bg.border_width_top = 2
	strip_bg.border_color = Color(0.85, 0.68, 0.38, 0.85)
	strip_bg.corner_radius_bottom_left = 12
	strip_bg.corner_radius_bottom_right = 12
	_strip.add_theme_stylebox_override("normal", strip_bg)
	_strip.add_theme_color_override("font_shadow_color",
		Color(0, 0, 0, 0.8))
	_strip.add_theme_constant_override("shadow_offset_x", 1)
	_strip.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_strip)

	_refresh_face()


func set_card(p_card: Dictionary, p_face_down := false) -> void:
	if card == p_card and face_down == p_face_down:
		return
	card = p_card
	face_down = p_face_down
	_refresh_face()


func set_pile_depth(layers: int) -> void:
	layers = clampi(layers, 0, 8)
	if depth_layers == layers:
		return
	depth_layers = layers
	# Stack edges draw outside the card rect; never clip them.
	clip_contents = depth_layers == 0 and pile_underlays.is_empty()
	queue_redraw()


## v1.28: previous cards of this pile, oldest first. Each entry:
## {card: Dictionary, face_down: bool, offset: Vector2,
##  rot: float (degrees), shade: float 0..1}.
func set_pile_underlays(list: Array) -> void:
	var sig := ""
	for u in list:
		sig += "%d:%s:%.0f,%.0f:%.1f;" % [
			int((u.get("card", {}) as Dictionary).get("id", -1)),
			str(bool(u.get("face_down", false))),
			(u["offset"] as Vector2).x, (u["offset"] as Vector2).y,
			float(u.get("rot", 0.0))]
	if sig == _underlay_sig:
		return
	_underlay_sig = sig
	pile_underlays = list.duplicate()
	clip_contents = depth_layers == 0 and pile_underlays.is_empty()
	queue_redraw()


func _draw() -> void:
	if depth_layers <= 0 and pile_underlays.is_empty():
		return
	var centre := size * 0.5
	# Soft contact shadow: layered rounded slabs, offset down-right,
	# so the pile sits ON the felt instead of floating over it.
	for i in 5:
		var t := float(i) / 4.0
		var grow := lerpf(16.0, 2.0, t)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0.10 + t * 0.16)
		sb.set_corner_radius_all(14)
		draw_style_box(sb, Rect2(Vector2(-grow * 0.4, 6.0 + grow * 0.55),
			size + Vector2(grow, grow * 0.7)))
	# v1.28 hyper-real underlay cards: the real previous cards of
	# the pile, oldest first, each with paper edge, its own shadow
	# and a slight deterministic offset/rotation. Only the parts
	# peeking out from under the top card are visible; the top
	# card's original artwork/shape is never covered (children
	# draw after _draw).
	for u in pile_underlays:
		var off: Vector2 = u["offset"]
		var shade := float(u.get("shade", 0.85))
		draw_set_transform(centre + off + Vector2(3, 6),
			deg_to_rad(float(u.get("rot", 0.0))), Vector2.ONE)
		var sh := StyleBoxFlat.new()
		sh.bg_color = Color(0, 0, 0, 0.30)
		sh.set_corner_radius_all(12)
		draw_style_box(sh, Rect2(-centre, size))
		draw_set_transform(centre + off,
			deg_to_rad(float(u.get("rot", 0.0))), Vector2.ONE)
		# Paper stock edge (cream, slightly darker than the face).
		var paper := StyleBoxFlat.new()
		paper.bg_color = Color(0.93, 0.89, 0.79).darkened(1.0 - shade)
		paper.set_corner_radius_all(12)
		paper.set_border_width_all(2)
		paper.border_color = Color(0.45, 0.36, 0.24, 0.85)
		draw_style_box(paper, Rect2(-centre, size))
		var tex: Texture2D = null
		if bool(u.get("face_down", false)):
			tex = EKCardCatalog.back_texture()
		elif not (u.get("card", {}) as Dictionary).is_empty():
			tex = EKCardCatalog.texture_for(u["card"])
		if tex != null:
			draw_texture_rect(tex,
				Rect2(-centre + Vector2(3, 3), size - Vector2(6, 6)),
				false, Color(shade, shade, shade * 0.98))
		# Shade the buried part so layers separate visually.
		draw_rect(Rect2(-centre, size), Color(0.05, 0.03, 0.01, 0.16))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Card-stock thickness: stepped cream edges below/right, each
	# layer a hair offset, dark separator + paper-fibre flecks.
	for i in range(depth_layers, 0, -1):
		var off := Vector2(float(i) * 2.1, float(i) * 2.7)
		var stock := Color(0.92, 0.87, 0.75).darkened(0.045 * float(i))
		draw_rect(Rect2(off.x, size.y, size.x, off.y), stock)
		draw_rect(Rect2(size.x, off.y, off.x, size.y), stock)
		draw_circle(Vector2(size.x + off.x * 0.5, size.y + off.y * 0.5),
			maxf(off.x, off.y) * 0.55, stock)
		draw_line(Vector2(off.x, size.y + off.y),
			Vector2(size.x + off.x, size.y + off.y),
			Color(0.30, 0.22, 0.12, 0.9), 1.4, true)
		draw_line(Vector2(size.x + off.x, off.y),
			Vector2(size.x + off.x, size.y + off.y),
			Color(0.30, 0.22, 0.12, 0.9), 1.4, true)
		# Fibre flecks on the exposed stock edge.
		for f in 7:
			var fx := size.x * (0.08 + 0.84 * fmod(
				sin(float(i * 13 + f * 7)) * 43758.5, 1.0))
			draw_line(Vector2(fx, size.y + off.y - 1.6),
				Vector2(fx + 5.0, size.y + off.y - 1.6),
				Color(0.55, 0.45, 0.30, 0.55), 1.1, true)
	# Light catch on the top card's lower/right rim + top edge.
	draw_line(Vector2(6, size.y - 1.0), Vector2(size.x - 6, size.y - 1.0),
		Color(1, 1, 1, 0.30), 2.0, true)
	draw_line(Vector2(size.x - 1.0, 6), Vector2(size.x - 1.0, size.y - 6),
		Color(1, 1, 1, 0.20), 2.0, true)
	draw_line(Vector2(6, 1.0), Vector2(size.x - 6, 1.0),
		Color(1, 0.95, 0.85, 0.35), 2.0, true)


func set_selected(value: bool) -> void:
	if _selected == value:
		return # v1.24 cached views: no style rebuild when unchanged
	_selected = value
	_refresh_style()


func set_playable(value: bool) -> void:
	if _playable == value:
		return
	_playable = value
	_refresh_style()


## v1.24: fan card size changes with hand size (50 cards = ~97px
## wide). Keep the Persian name strip readable at small sizes
## instead of clipping; original artwork/shape untouched.
func set_card_size(card_size: Vector2) -> void:
	custom_minimum_size = card_size
	size = card_size
	if _strip != null:
		var fs := int(clampf(card_size.x * 0.17, 11.0, 17.0))
		_strip.add_theme_font_size_override("font_size", fs)
		_strip.offset_top = -clampf(card_size.y * 0.16, 20.0, 30.0)


func _refresh_face() -> void:
	var tex: Texture2D = null
	if face_down:
		tex = EKCardCatalog.back_texture()
		_strip.text = "دستهٔ کشیدن"
	elif not card.is_empty():
		tex = EKCardCatalog.texture_for(card)
		_strip.text = EKCardCatalog.fa_name(card)
	else:
		_strip.text = "" # v1.18 clean empty slot, caption below names it
	_tex_rect.texture = tex
	_tex_rect.visible = tex != null
	_fallback_box.visible = tex == null
	if tex == null:
		for child in _fallback_box.get_children():
			child.queue_free()
		var icon := Label.new()
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.add_theme_font_size_override("font_size", 44)
		var en := Label.new()
		en.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		en.add_theme_font_size_override("font_size", 15)
		en.add_theme_color_override("font_color", Color.WHITE)
		if face_down:
			icon.text = "🐱"
			en.text = "Exploding Cats"
		elif card.is_empty():
			icon.text = ""
			en.text = ""
		else:
			var info := EKCardCatalog.info(String(card.get("name", "")))
			icon.text = String(info["icon"])
			en.text = String(info["en"])
		_fallback_box.add_child(icon)
		_fallback_box.add_child(en)
	_refresh_style()


func _refresh_style() -> void:
	var base := Color(0.05, 0.13, 0.09, 0.38) # v1.18 empty slot: felt-dark, brass edge
	if face_down:
		base = Color(0.55, 0.12, 0.12)
	elif not card.is_empty():
		base = EKCardCatalog.color_of(card)
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = base
		sb.anti_aliasing = true
		sb.corner_radius_top_left = 12
		sb.corner_radius_top_right = 12
		sb.corner_radius_bottom_left = 12
		sb.corner_radius_bottom_right = 12
		# v1.28 physical card: soft drop shadow, thicker bottom
		# edge (paper thickness), warm top light on the rim.
		sb.shadow_color = Color(0, 0, 0, 0.42)
		sb.shadow_size = 9
		sb.shadow_offset = Vector2(2, 5)
		if _selected:
			sb.border_color = Color(1.0, 0.82, 0.25)
			sb.set_border_width_all(5)
			sb.shadow_color = Color(1.0, 0.82, 0.25, 0.65)
			sb.shadow_size = 14
		elif _playable:
			sb.border_color = Color(0.96, 0.92, 0.82, 0.9)
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 4
		else:
			sb.border_color = Color(0, 0, 0, 0.5)
			sb.set_border_width_all(2)
		add_theme_stylebox_override(state, sb)
	modulate = Color(1.12, 1.12, 1.12) if _selected else (
		Color.WHITE if _playable else Color(0.62, 0.62, 0.68))
