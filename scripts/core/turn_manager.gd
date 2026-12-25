class_name EKTurnManager
extends RefCounted
## Turn advancement, replicating the source counter mechanics exactly:
## turns_remaining starts at 1; at end of turn it is decremented; while it
## stays > 1 the same player takes another turn; otherwise play passes to
## the next alive player and the counter resets to 1. Attack adds +3 and
## forces the next player (the end-of-turn decrement makes it net +2), so
## the victim owes 2 turns, stacking 4, 6, 8 when they attack back.
## Each function returns a description the engine turns into events.


static func owed_turns(state: EKGameState) -> int:
	## Turns the current player must still take, including the current one.
	return maxi(1, state.turns_remaining - 1)


## Normal end of one turn (safe draw, Skip, Defuse).
static func end_one_turn(state: EKGameState) -> Dictionary:
	state.turns_remaining -= 1
	if state.turns_remaining > 1:
		# Same player owes another turn.
		state.turn_number += 1
		return {"moved": false, "next_player_id": state.current_player_id(),
			"owed_turns": owed_turns(state)}
	if state.turns_remaining <= 0:
		state.turns_remaining = 1
	return _pass_to_next(state, false)


## Attack resolution: +3, then forced pass (decrement applied in _pass).
static func end_turn_with_attack(state: EKGameState) -> Dictionary:
	state.turns_remaining += 3
	return _pass_to_next(state)


## Current player eliminated: turn passes, owed turns die with them.
## (Source endTurn could keep a dead player current while the counter was
## > 1; the extract specifies the turn passes, so we force the pass and
## reset the counter — a guard, not a rules change for living players.)
static func end_turn_eliminated(state: EKGameState) -> Dictionary:
	state.turns_remaining = 1
	return _pass_to_next(state, false)


static func _pass_to_next(state: EKGameState, apply_decrement: bool = true) -> Dictionary:
	if apply_decrement:
		state.turns_remaining -= 1
		if state.turns_remaining <= 0:
			state.turns_remaining = 1
	var next_pos := state.next_alive_pos(state.current_pos + state.direction)
	if next_pos >= 0:
		state.current_pos = next_pos
	state.turn_number += 1
	return {"moved": true, "next_player_id": state.current_player_id(),
		"owed_turns": owed_turns(state)}
