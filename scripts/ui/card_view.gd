class_name EKCardView
extends Button
## One card face: original artwork from assets/cards/ when available,
## otherwise a coloured procedural fallback (icon + Persian/English name).
## A Persian name strip is drawn over the bottom of the artwork.

var card: Dictionary = {}
var face_down := false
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


func set_selected(value: bool) -> void:
	_selected = value
	_refresh_style()


func set_playable(value: bool) -> void:
	_playable = value
	_refresh_style()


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
