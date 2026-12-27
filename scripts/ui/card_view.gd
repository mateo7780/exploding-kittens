class_name EKCardView
extends Button
## One card face: original artwork from assets/cards/ when available,
## otherwise a coloured procedural fallback (icon + Persian/English name).
## A Persian name strip is drawn over the bottom of the artwork.

var card: Dictionary = {}
var face_down := false
## v1.22 centre-pile stack depth: 0 = single flat card (fan hand),
## 1..3 = layered card edges + soft shadow peeking out below/right
## of the top card, so the pile reads as a physical stack. The top
## card's original image and shape are untouched.
var depth_layers := 0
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
	strip_bg.bg_color = Color(0, 0, 0, 0.55)
	_strip.add_theme_stylebox_override("normal", strip_bg)
	add_child(_strip)

	_refresh_face()


func set_card(p_card: Dictionary, p_face_down := false) -> void:
	if card == p_card and face_down == p_face_down:
		return
	card = p_card
	face_down = p_face_down
	_refresh_face()


func set_pile_depth(layers: int) -> void:
	layers = clampi(layers, 0, 3)
	if depth_layers == layers:
		return
	depth_layers = layers
	# Stack edges draw outside the card rect; never clip them.
	clip_contents = depth_layers == 0
	queue_redraw()


func _draw() -> void:
	if depth_layers <= 0:
		return
	# Only the bands OUTSIDE the top card's rect are drawn, so the
	# original artwork/shape can never be covered: soft contact
	# shadow first, then stepped cream card-stock edges with dark
	# separator lines, deepest layer first.
	var shadow_col := Color(0, 0, 0, 0.36)
	draw_rect(Rect2(8, size.y, size.x + 2, 16), shadow_col)
	draw_rect(Rect2(size.x, 14, 10, size.y + 2), shadow_col)
	draw_circle(Vector2(size.x + 5, size.y + 8), 8.0, shadow_col)
	for i in range(depth_layers, 0, -1):
		var off := Vector2(float(i) * 3.5, float(i) * 4.5)
		var stock := Color(0.90, 0.85, 0.74).darkened(0.09 * float(i))
		# Bottom edge band + right edge band of this layer.
		draw_rect(Rect2(off.x, size.y, size.x, off.y), stock)
		draw_rect(Rect2(size.x, off.y, off.x, size.y), stock)
		draw_circle(Vector2(size.x + off.x * 0.5, size.y + off.y * 0.5),
			maxf(off.x, off.y) * 0.55, stock)
		# Dark separator line at the layer's outer rim.
		draw_line(Vector2(off.x, size.y + off.y),
			Vector2(size.x + off.x, size.y + off.y),
			Color(0.25, 0.18, 0.10, 0.9), 1.6, true)
		draw_line(Vector2(size.x + off.x, off.y),
			Vector2(size.x + off.x, size.y + off.y),
			Color(0.25, 0.18, 0.10, 0.9), 1.6, true)
	# Thin light catch on the top card's lower/right rim.
	draw_line(Vector2(6, size.y - 1.0), Vector2(size.x - 6, size.y - 1.0),
		Color(1, 1, 1, 0.28), 2.0, true)
	draw_line(Vector2(size.x - 1.0, 6), Vector2(size.x - 1.0, size.y - 6),
		Color(1, 1, 1, 0.18), 2.0, true)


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
		sb.corner_radius_top_left = 10
		sb.corner_radius_top_right = 10
		sb.corner_radius_bottom_left = 10
		sb.corner_radius_bottom_right = 10
		if _selected:
			sb.border_color = Color(1.0, 0.82, 0.25)
			sb.set_border_width_all(5)
			sb.shadow_color = Color(1.0, 0.82, 0.25, 0.6)
			sb.shadow_size = 8
		elif _playable:
			sb.border_color = Color(1, 1, 1, 0.75)
			sb.set_border_width_all(2)
		else:
			sb.border_color = Color(0, 0, 0, 0.5)
			sb.set_border_width_all(2)
		add_theme_stylebox_override(state, sb)
	modulate = Color(1.12, 1.12, 1.12) if _selected else (
		Color.WHITE if _playable else Color(0.62, 0.62, 0.68))
