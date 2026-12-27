class_name EKCardView
extends Button
## One card face: premium artwork from assets/cards/ (English-only
## printed text) when available, otherwise a coloured procedural
## fallback with the English name + rule summary. No Persian text
## is ever drawn on the card; cat-card variants carry a small
## English character chip so matching pairs stay identifiable.

var card: Dictionary = {}
var face_down := false
## v1.29 Phase 2A: pile thickness/shadow live in EKPileView
## (scripts/ui/visual/pile_view.gd), not here. A card view is a
## single honest card face. When it is a pile's top card,
## set_flat_shadow(true) removes its own drop shadow so the
## pile's single contact shadow is the only one.
var _flat_shadow := false
var _selected := false
## v1.30 Phase 2B: elevation 0 resting .. 1 lifted, quantised
## so dragging never rebuilds styleboxes per frame.
var _elevation := 0.0
var _playable := true
var _tex_rect: TextureRect
var _chip: Label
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
	_tex_rect.offset_left = 0
	_tex_rect.offset_top = 0
	_tex_rect.offset_right = 0
	_tex_rect.offset_bottom = 0
	_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex_rect)

	_fallback_box = VBoxContainer.new()
	_fallback_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fallback_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_fallback_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fallback_box)

	_chip = Label.new()
	_chip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_chip.position = Vector2(6, 6)
	_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip.add_theme_font_size_override("font_size", 15)
	_chip.add_theme_color_override("font_color", Color.WHITE)
	add_child(_chip)

	_refresh_face()


func set_card(p_card: Dictionary, p_face_down := false) -> void:
	if card == p_card and face_down == p_face_down:
		return
	card = p_card
	face_down = p_face_down
	_refresh_face()


func set_flat_shadow(value: bool) -> void:
	if _flat_shadow == value:
		return
	_flat_shadow = value
	_refresh_style()


func set_selected(value: bool) -> void:
	if _selected == value:
		return # v1.24 cached views: no style rebuild when unchanged
	_selected = value
	_refresh_style()


func elevation() -> float:
	return _elevation


## v1.30: focused/selected/dragged/flight cards lift through
## the shared EKShadow model; quantised to 0.05 steps.
func set_elevation(value: float) -> void:
	var q := snappedf(clampf(value, 0.0, 1.0), 0.05)
	if is_equal_approx(q, _elevation):
		return
	_elevation = q
	_refresh_style()


func set_playable(value: bool) -> void:
	if _playable == value:
		return
	_playable = value
	_refresh_style()


## v1.24: fan card size changes with hand size (50 cards = ~97px
## wide). Keep the variant chip readable at small sizes.
func set_card_size(card_size: Vector2) -> void:
	custom_minimum_size = card_size
	size = card_size
	if _chip != null:
		var fs := int(clampf(card_size.x * 0.085, 10.0, 16.0))
		_chip.add_theme_font_size_override("font_size", fs)
		_chip.reset_size()


func _refresh_face() -> void:
	var tex: Texture2D = null
	if face_down:
		tex = EKCardCatalog.back_texture()
	elif not card.is_empty():
		tex = EKCardCatalog.texture_for(card)
	# Variant chip (cat cards only): English character name on a
	# coloured brass-edged plaque; everything else needs no overlay
	# because the artwork itself carries title + rules in English.
	var chip_text := "" if face_down else EKCardCatalog.variant_en(card)
	_chip.text = chip_text
	_chip.visible = chip_text != ""
	if _chip.visible:
		var chip_bg := StyleBoxFlat.new()
		chip_bg.bg_color = EKCardCatalog.color_of(card).darkened(0.25)
		chip_bg.border_color = Color(0.85, 0.68, 0.38, 0.95)
		chip_bg.set_border_width_all(2)
		chip_bg.set_corner_radius_all(8)
		chip_bg.content_margin_left = 8
		chip_bg.content_margin_right = 8
		chip_bg.content_margin_top = 2
		chip_bg.content_margin_bottom = 2
		_chip.add_theme_stylebox_override("normal", chip_bg)
		_chip.reset_size()
	_tex_rect.texture = tex
	_tex_rect.visible = tex != null
	_fallback_box.visible = tex == null
	if tex == null:
		for child in _fallback_box.get_children():
			child.queue_free()
		var en := Label.new()
		en.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		en.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		en.add_theme_font_size_override("font_size", 17)
		en.add_theme_color_override("font_color", Color.WHITE)
		var desc := Label.new()
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
		if face_down:
			en.text = "EXPLODING CATS"
		elif not card.is_empty():
			var info := EKCardCatalog.info(String(card.get("name", "")))
			en.text = String(info["en"]).to_upper()
			desc.text = String(info.get("desc_en", ""))
		_fallback_box.add_child(en)
		_fallback_box.add_child(desc)
	_refresh_style()


func _refresh_style() -> void:
	var base := Color(0.05, 0.13, 0.09, 0.38) # v1.18 empty slot: felt-dark, brass edge
	if face_down or not card.is_empty():
		base = Color(0.03, 0.14, 0.10) # emerald under the artwork
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = base
		sb.anti_aliasing = true
		sb.corner_radius_top_left = 12
		sb.corner_radius_top_right = 12
		sb.corner_radius_bottom_left = 12
		sb.corner_radius_bottom_right = 12
		# Physical card: soft drop shadow + thicker bottom edge.
		# Pile top cards are flat: EKPileView draws the one
		# contact shadow, so shadows never double up.
		if _flat_shadow:
			sb.shadow_size = 0
		else:
			# v1.30 unified light: resting contact shadow,
			# stronger/softer as the card lifts. Selected
			# keeps its gold border; the old gold glow
			# shadow is gone (excessive glow, wrong light).
			var elev := maxf(_elevation, 0.45 if _selected else 0.0)
			EKShadow.apply(sb, elev, 1.15 if _selected else 1.0)
		if _selected:
			sb.border_color = Color(1.0, 0.82, 0.25)
			sb.set_border_width_all(5)
		elif _playable:
			sb.border_color = Color(0.72, 0.57, 0.31, 0.95) # antique brass
			sb.set_border_width_all(2)
		else:
			sb.border_color = Color(0, 0, 0, 0.5)
			sb.set_border_width_all(2)
		add_theme_stylebox_override(state, sb)
	modulate = Color(1.12, 1.12, 1.12) if _selected else (
		Color.WHITE if _playable else Color(0.62, 0.62, 0.68))
