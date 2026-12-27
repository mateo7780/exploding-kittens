class_name EKCatAvatar
extends Control
## v1.31 Phase 3: approved character busts (Fuse/Luna/Miso/Bramble/
## Zora, see EKCharacters) inside the established brass frame.
## Replaces the v1.17/v1.19 procedural cats; frame, gold turn halo,
## seat ring colour, dimmed/muted states and unified-light shadow
## are preserved exactly, so layout/touch/animation are untouched.
## Texture resolution follows display size (128 seats, 256 large
## identity); mipmapped linear filtering, aspect always kept.
const AVATAR_COUNT := EKCharacters.COUNT

var character := 0
var ring_color := Color.WHITE
var highlighted := false
var dimmed := false
var muted := false # v1.20 non-current players slightly dimmer

func _init(p_character := 0, p_size := Vector2(112, 112)) -> void:
	character = EKCharacters.migrate(p_character)
	custom_minimum_size = p_size
	size = p_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func set_state(p_character: int, p_ring: Color, p_highlighted: bool, p_dimmed := false, p_muted := false) -> void:
	character = EKCharacters.migrate(p_character)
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
	var bg: Color = EKCharacters.disc_color(character)
	bg.a = alpha
	draw_circle(c, r, bg)
	# Inner scene disc, then the transparent bust aspect-kept inside
	# the ring; the brass frame drawn after trims the square corners.
	draw_circle(c, r - 7.0, Color(bg.darkened(0.35), alpha))
	var tex := EKCharacters.avatar_texture(character, minf(size.x, size.y))
	if tex != null:
		var d := (r - 5.0) * 2.0
		draw_texture_rect(tex, Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d)),
			false, Color(1, 1, 1, alpha))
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
