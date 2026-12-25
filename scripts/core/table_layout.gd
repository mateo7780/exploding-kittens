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
	Color(0.85, 0.30, 0.25), # red
	Color(0.20, 0.55, 0.90), # blue
	Color(0.25, 0.70, 0.40), # green
	Color(0.95, 0.65, 0.15), # orange
	Color(0.65, 0.35, 0.85), # purple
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


## Seat index a player sits at, or -1.
static func seat_of(seat_order: Array, player_id: int) -> int:
	for i in seat_order.size():
		if int(seat_order[i]) == player_id:
			return i
	return -1
