class_name EKGameState
extends RefCounted
## Complete game state. Pure data; the engine mutates it, the validator reads
## it, UI/AI read it through view_for() (hidden-information safe).

const PHASE_PLAY := "play"
const PHASE_GAME_OVER := "game_over"

const STAGE_NONE := ""
const STAGE_VIEWING_FUTURE := "viewing_future"
const STAGE_CHOOSE_STEAL_TARGET := "choose_player_to_steal_from"
const STAGE_CHOOSE_FAVOR_TARGET := "choose_player_to_request_from"
const STAGE_CHOOSE_CARD_TO_GIVE := "choose_card_to_give"
const STAGE_DEFUSE := "defuse_exploding_kitten"

var players: Array = [] # Array[EKPlayer], indexed by player id
var play_order: Array = [] # Array[int] player ids, shuffled at setup
var current_pos: int = 0 # index into play_order
var draw_pile: Array = [] # Array[EKCard]; index 0 is the top
var discard_pile: Array = [] # Array[EKCard]; last element is the top
var dead_players: Array = [] # Array[int] in elimination order
var winner_id: int = -1
var phase: String = PHASE_PLAY

## Interactive sub-state (source "stages"). stage_player_id is who must act.
var stage: String = STAGE_NONE
var stage_player_id: int = -1
var stage_data: Dictionary = {}

## Pending card play inside the Nope window; {} when none.
## Keys: card_id, card_name, variant, extra_card_ids, played_by, is_noped,
## nope_count, last_nope_by, started_at_ms, expires_at_ms.
var pending: Dictionary = {}

## Source counter model: starts at 1; end-of-turn decrements it; the same
## player continues while it stays > 1 after the decrement; otherwise play
## passes and it resets to 1. Attack adds +3 before forcing the next player.
## Turns the current player still owes (incl. current) = max(1, counter - 1).
var turns_remaining: int = 1
var turn_number: int = 1
## Direction of play around play_order: +1 = forward (clockwise around the
## table seats), -1 = reversed. No Reverse card exists in the base game;
## this variable exists so a future Reverse flips arrow/next-player and
## turn passing without a rewrite.
var direction: int = 1

var rng := RandomNumberGenerator.new()
var seed_value: int = 0
var next_card_id: int = 0
var config: Dictionary = {}


func player_count() -> int:
	return players.size()


func player_by_id(player_id: int) -> EKPlayer:
	if player_id < 0 or player_id >= players.size():
		return null
	return players[player_id]


func current_player() -> EKPlayer:
	if play_order.is_empty():
		return null
	return player_by_id(int(play_order[current_pos]))


func current_player_id() -> int:
	var p := current_player()
	return p.id if p != null else -1


func alive_players() -> Array:
	var out: Array = []
	for p in players:
		if p.is_alive:
			out.append(p)
	return out


func alive_count() -> int:
	return alive_players().size()


## Position in play_order of the next alive player at/after from_pos
## (wrapping), or -1 if none is alive.
func next_alive_pos(from_pos: int, step: int = 0) -> int:
	var n := play_order.size()
	if n == 0:
		return -1
	var dir := direction if step == 0 else (1 if step > 0 else -1)
	for i in n:
		var pos := ((from_pos + dir * i) % n + n) % n
		if player_by_id(int(play_order[pos])).is_alive:
			return pos
	return -1


## Player who plays after the current player's owed turns are exhausted:
## next alive player in the current direction, skipping eliminated seats.
func next_player_id() -> int:
	if play_order.is_empty() or alive_count() < 2:
		return -1
	var pos := next_alive_pos(current_pos + direction)
	if pos < 0:
		return -1
	var pid := int(play_order[pos])
	return pid if pid != current_player_id() else -1


## Player who played before the current one: previous alive player
## against the current direction, skipping eliminated seats.
## v1.12: the turn arrow starts here and points at the current player.
func previous_player_id() -> int:
	if play_order.is_empty() or alive_count() < 2:
		return -1
	var pos := next_alive_pos(current_pos - direction, -direction)
	if pos < 0:
		return -1
	var pid := int(play_order[pos])
	return pid if pid != current_player_id() else -1


## Valid Favor / cat-pair targets for a player: other, alive, >= 1 card
## (source validateTarget / getValidCardActionTargets).
func valid_targets(for_player_id: int) -> Array:
	var out: Array = []
	for p in players:
		if p.id != for_player_id and p.is_alive and p.hand_size() > 0:
			out.append(p)
	return out


func total_cards_in_game() -> int:
	var n := draw_pile.size() + discard_pile.size()
	for p in players:
		n += p.hand_size()
	return n


## Hidden-information-safe view for one player (source playerView rules):
## own hand full; opponents = hand size + any exploding kitten they hold;
## discard public; draw pile hidden except top 3 for the future viewer.
func view_for(viewer_id: int) -> Dictionary:
	var player_views: Array = []
	for p in players:
		var pv := {
			"id": p.id,
			"display_name": p.display_name,
			"is_alive": p.is_alive,
			"hand_size": p.hand_size(),
			"is_current": p.id == current_player_id(),
		}
		if p.id == viewer_id:
			var cards: Array = []
			for c in p.sorted_hand():
				cards.append(c.to_dict())
			pv["hand"] = cards
		else:
			var exposed: Array = []
			for c in p.hand:
				if c.card_name == EKCard.EXPLODING_KITTEN:
					exposed.append(c.to_dict())
			pv["exposed_cards"] = exposed
		player_views.append(pv)

	var discard_cards: Array = []
	for c in discard_pile:
		discard_cards.append(c.to_dict())

	var view := {
		"phase": phase,
		"winner_id": winner_id,
		"viewer_id": viewer_id,
		"current_player_id": current_player_id(),
		"next_player_id": next_player_id(),
		"direction": direction,
		"play_order": play_order.duplicate(),
		"turn_number": turn_number,
		"turns_remaining": turns_remaining,
		"owed_turns": maxi(1, turns_remaining - 1),
		"stage": stage,
		"stage_player_id": stage_player_id,
		"pending": pending.duplicate(true),
		"players": player_views,
		"draw_pile_size": draw_pile.size(),
		"discard_pile": discard_cards,
		"dead_players": dead_players.duplicate(),
	}
	if stage == STAGE_VIEWING_FUTURE and stage_player_id == viewer_id:
		view["future_cards"] = stage_data.get("cards", []).duplicate(true)
	return view


## Full-fidelity serialization (tests/debug/save). NOT hidden-info safe.
func to_dict() -> Dictionary:
	var ps: Array = []
	for p in players:
		ps.append(p.to_dict())
	var draw: Array = []
	for c in draw_pile:
		draw.append(c.to_dict())
	var discard: Array = []
	for c in discard_pile:
		discard.append(c.to_dict())
	return {
		"phase": phase, "winner_id": winner_id, "players": ps,
		"play_order": play_order.duplicate(), "current_pos": current_pos,
		"draw_pile": draw, "discard_pile": discard,
		"dead_players": dead_players.duplicate(),
		"stage": stage, "stage_player_id": stage_player_id,
		"stage_data": stage_data.duplicate(true), "pending": pending.duplicate(true),
		"turns_remaining": turns_remaining, "turn_number": turn_number,
		"direction": direction,
		"seed": seed_value, "next_card_id": next_card_id,
	}
