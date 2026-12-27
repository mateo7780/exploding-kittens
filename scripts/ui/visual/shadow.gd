class_name EKShadow
extends RefCounted
## Phase 2B (v1.30) unified lighting + shadow model.
##
## One soft, warm light from the upper-left for the whole game:
## every shadow falls toward the lower-right along LIGHT_DIR,
## highlights stay restrained, and elevation (0 = resting on the
## table, 1 = fully lifted) is the single input that drives
## offset, softness, opacity and spread. Cards, piles, avatars,
## nameplates, buttons and panels all derive from this model, so
## the table reads as one physical surface under studio light
## instead of unrelated UI elements. It complements the approved
## future direction (emerald leather, walnut, brass) without
## implementing those materials here.
##
## Performance: no blur shaders, no textures, no per-frame
## geometry. StyleBox shadows are Godot's built-in; the contact
## shadow reuses two cached StyleBoxFlat layers. Callers quantise
## elevation (see EKCardView.set_elevation) so styleboxes are not
## rebuilt per frame while dragging.

## Shadow travel direction: light upper-left -> shadow lower-right.
const LIGHT_DIR := Vector2(0.42, 1.0)
## Warm shadow tint (never pure neutral black on a warm table).
const SHADOW_RGB := Color(0.05, 0.03, 0.015)

# Configurable instance parameters (defaults = resting card).
var offset_scale := 1.0
var opacity := 1.0 # multiplier on the model alpha
var softness := 1.0 # multiplier on shadow size / grow
var spread := 1.0 # multiplier on contact-shadow footprint
var elevation := 0.0 # 0 resting .. 1 fully lifted
var contact := 1.0 # contact-shadow intensity multiplier


func _init(p_elevation := 0.0, p_contact := 1.0) -> void:
	elevation = clampf(p_elevation, 0.0, 1.0)
	contact = p_contact


## The shared model. Returns offset/alpha/size for an elevation.
## Monotonic: higher elevation = further, softer, slightly
## lighter shadow (light wraps under a lifted card), while the
## contact core stays darkest at rest.
static func params(p_elevation: float) -> Dictionary:
	var e := clampf(p_elevation, 0.0, 1.0)
	return {
		"offset": LIGHT_DIR * (2.5 + e * 9.0),
		"alpha": lerpf(0.34, 0.26, e),
		"size": int(round(lerpf(6.0, 18.0, e))),
		"grow": lerpf(3.0, 14.0, e),
	}


static func shadow_color(p_elevation: float,
		alpha_mult := 1.0) -> Color:
	var p := params(p_elevation)
	return Color(SHADOW_RGB,
		clampf(float(p["alpha"]) * alpha_mult, 0.0, 0.85))


## Apply the model to a StyleBoxFlat (cards, buttons, panels,
## nameplates, ribbons). One call, one shadow, same light.
static func apply(sb: StyleBoxFlat, p_elevation: float,
		alpha_mult := 1.0) -> void:
	var p := params(p_elevation)
	sb.shadow_color = shadow_color(p_elevation, alpha_mult)
	sb.shadow_size = int(p["size"])
	var off: Vector2 = p["offset"]
	sb.shadow_offset = Vector2(round(off.x), round(off.y))


func apply_to(sb: StyleBoxFlat) -> void:
	var p := params(elevation)
	sb.shadow_color = Color(SHADOW_RGB,
		clampf(float(p["alpha"]) * opacity * contact, 0.0, 0.85))
	sb.shadow_size = int(round(float(p["size"]) * softness))
	var off: Vector2 = p["offset"]
	sb.shadow_offset = Vector2(round(off.x * offset_scale),
		round(off.y * offset_scale))


# Cached contact layers: allocated once, recoloured per draw.
static var _contact_outer: StyleBoxFlat
static var _contact_core: StyleBoxFlat


## Soft contact shadow under a rect footprint (piles). Two
## cached layers: a wide faint penumbra + a tighter darker core
## hugging the base, both shifted lower-right by the light.
## `height_px` is the real stack height (Phase 2A honesty kept):
## taller stack = larger, softer shadow.
static func draw_contact(canvas: CanvasItem, rect: Rect2,
		radius: float, p_elevation: float,
		contact_mult := 1.0) -> void:
	if _contact_outer == null:
		_contact_outer = StyleBoxFlat.new()
		_contact_outer.anti_aliasing = true
		_contact_core = StyleBoxFlat.new()
		_contact_core.anti_aliasing = true
	var p := params(p_elevation)
	var grow := float(p["grow"])
	var off: Vector2 = p["offset"]
	_contact_outer.bg_color = Color(SHADOW_RGB,
		clampf(0.13 * contact_mult, 0.0, 0.85))
	_contact_outer.set_corner_radius_all(int(radius + grow * 0.5))
	canvas.draw_style_box(_contact_outer, Rect2(
		rect.position + off * 0.7 - Vector2(grow * 0.5, grow * 0.18),
		rect.size + Vector2(grow, grow * 0.55)))
	_contact_core.bg_color = Color(SHADOW_RGB,
		clampf(float(p["alpha"]) * 0.72 * contact_mult, 0.0, 0.85))
	_contact_core.set_corner_radius_all(int(radius))
	canvas.draw_style_box(_contact_core, Rect2(
		rect.position + off * 0.45 - Vector2(grow * 0.18, 0.0),
		rect.size + Vector2(grow * 0.36, grow * 0.28)))


## Elevation for a pile from its honest height (26px = max).
static func elevation_for_height(height_px: float) -> float:
	return clampf(height_px / 26.0, 0.0, 1.0) * 0.55
