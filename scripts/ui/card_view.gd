class_name EKCardView
extends Button
## One card face: original artwork from assets/cards/ when available,
## otherwise a coloured procedural fallback (icon + Persian/English name).
## A Persian name strip is drawn over the bottom of the artwork.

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
