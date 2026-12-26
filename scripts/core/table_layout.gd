class_name EKTableLayout
extends RefCounted
## Table-mode seating geometry (pure logic, no scene tree).
##
## Seats are listed clockwise around the phone (direction +1 follows this
## order). Each seat: {"anchor": Vector2 (fraction of screen size),
## "rotation_deg": float} where rotation turns the profile card so its
## text reads upright for the player sitting at that side of the table
## (bottom seat 0, top seat 180, left seat +90, right seat -90).
## Layouts: 2 opposite, 3 triangle, 4 four sides, 5 around the edges.

const AVATARS := ["🐱", "🦊", "🐼", "🦁", "🐸"]
const COLORS := [
	Color(0.62, 0.22, 0.18), # burgundy
	Color(0.25, 0.42, 0.62), # slate blue
	Color(0.22, 0.50, 0.34), # deep green
	Color(0.78, 0.55, 0.22), # brass amber
	Color(0.45, 0.32, 0.55), # muted violet
]


static func seats(player_count: int) -> Array:
	match player_count:
		2:
			return [
				{"anchor": Vector2(0.50, 0.87), "rotation_deg": 0.0},
				{"anchor": Vector2(0.50, 0.13), "rotation_deg": 180.0},
			]
		3:
			return [
				{"anchor": Vector2(0.50, 0.87), "rotation_deg": 0.0},
				{"anchor": Vector2(0.20, 0.15), "rotation_deg": 140.0},
				{"anchor": Vector2(0.80, 0.15), "rotation_deg": -140.0},
			]
		4:
			return [
				{"anchor": Vector2(0.50, 0.88), "rotation_deg": 0.0},
				{"anchor": Vector2(0.14, 0.50), "rotation_deg": 90.0},
				{"anchor": Vector2(0.50, 0.12), "rotation_deg": 180.0},
				{"anchor": Vector2(0.86, 0.50), "rotation_deg": -90.0},
			]
		5:
			return [
				{"anchor": Vector2(0.50, 0.88), "rotation_deg": 0.0},
				{"anchor": Vector2(0.15, 0.66), "rotation_deg": 65.0},
				{"anchor": Vector2(0.22, 0.16), "rotation_deg": 140.0},
				{"anchor": Vector2(0.78, 0.16), "rotation_deg": -140.0},
				{"anchor": Vector2(0.85, 0.66), "rotation_deg": -65.0},
			]
	return []


static func avatar_for(player_id: int) -> String:
	return AVATARS[clampi(player_id, 0, AVATARS.size() - 1)]


static func color_for(player_id: int) -> Color:
	return COLORS[clampi(player_id, 0, COLORS.size() - 1)]


## Tap-to-swap seating adjustment: returns a new seat_order (player ids by
## seat index) with the two seats exchanged. Invalid indices = unchanged.
static func swap_seats(seat_order: Array, seat_a: int, seat_b: int) -> Array:
	var out := seat_order.duplicate()
	if seat_a < 0 or seat_b < 0 or seat_a >= out.size() \
			or seat_b >= out.size() or seat_a == seat_b:
		return out
	var tmp = out[seat_a]
	out[seat_a] = out[seat_b]
	out[seat_b] = tmp
	return out


## Free-drag seating (v1.3): players place their profile cards anywhere
## around the table; turn order is the clockwise order of the cards'
## angles around the table centre. positions: pid -> Vector2 (fraction
## of screen size). Screen coords have y down, so ascending atan2 angle
## walks clockwise visually (right -> bottom -> left -> top).
static func order_from_positions(positions: Dictionary,
		centre := Vector2(0.5, 0.5)) -> Array:
	var pids: Array = positions.keys()
	pids.sort_custom(func(a, b) -> bool:
		var pa: Vector2 = positions[a] - centre
		var pb: Vector2 = positions[b] - centre
		return atan2(pa.y, pa.x) < atan2(pb.y, pb.x))
	return pids


## Card rotation so its text reads upright for a player sitting at
## `pos` (fraction of screen size): bottom 0, left +90, top 180,
## right -90, continuous in between.
static func rotation_for_position(pos: Vector2,
		centre := Vector2(0.5, 0.5)) -> float:
	var d := pos - centre
	if d.length() < 0.001:
		return 0.0
	return rad_to_deg(atan2(d.y, d.x)) - 90.0


## Seat index a player sits at, or -1.
static func seat_of(seat_order: Array, player_id: int) -> int:
	for i in seat_order.size():
		if int(seat_order[i]) == player_id:
			return i
	return -1
