class_name EKGameEngine
extends RefCounted
## Pure-logic game engine: no UI, no networking, no scene tree. Drive it with
## apply_action() (or the convenience wrappers), read legal_moves() /
## view_for(), and consume events via the signal and/or drain_events().
##
## Pending/Nope window: playing a card discards it and opens a window of
## config.pending_window_ms (default 3000, as source). The engine owns no
## real timer — the caller advances its clock with advance_time()/tick_to()
## (UI: from _process; AI/headless: jump straight past expiry, or set
## pending_window_ms=0 / auto_resolve_pending=true to resolve immediately,
## which makes Nope impossible). play_nope() toggles cancellation and
## restarts the window, per source rules.
##
## Events are Dictionaries with at least {"type": String}. Private events
## carry "visible_to": Array[int] (absent = public).

signal event_emitted(event: Dictionary)

const DEFAULT_PENDING_WINDOW_MS := 3000

var state: EKGameState
var now_ms: int = 0
var _event_queue: Array = []


## config keys: pending_window_ms (int, default 3000),
## auto_resolve_pending (bool, default false),
## seat_order (Array[int] permutation of player ids = physical seats around
## the table; play follows seat order instead of a shuffled order, with a
## random starting seat), direction (+1/-1, default +1; no Reverse card).
## seed_value 0 = randomize; any other value = deterministic.
func setup(player_count: int, seed_value: int = 0, names: Array = [],
		config: Dictionary = {}) -> Dictionary:
	if player_count < 2 or player_count > 5:
		return {"ok": false, "error": "player_count_out_of_range"}
	var seat_order: Array = config.get("seat_order", [])
	if not seat_order.is_empty():
		var seen := {}
		for pid in seat_order:
			if int(pid) < 0 or int(pid) >= player_count or seen.has(int(pid)):
				return {"ok": false, "error": "invalid_seat_order"}
			seen[int(pid)] = true
		if seen.size() != player_count:
			return {"ok": false, "error": "invalid_seat_order"}
	state = EKGameState.new()
	state.config = {
		"pending_window_ms": int(config.get("pending_window_ms", DEFAULT_PENDING_WINDOW_MS)),
		"auto_resolve_pending": bool(config.get("auto_resolve_pending", false)),
		"seat_order": seat_order.duplicate(),
	}
	state.seed_value = seed_value
	if seed_value == 0:
		state.rng.randomize()
	else:
		state.rng.seed = seed_value
	now_ms = 0
	_event_queue.clear()

	for i in player_count:
		var nm := String(names[i]) if i < names.size() else ""
		state.players.append(EKPlayer.new(i, nm))

	# Base deck, shuffled, deal 7 each + 1 forced defuse (hand of 8).
	var built := EKDeck.build_base_deck(0)
	var base: Array = built["cards"]
	state.next_card_id = int(built["next_id"])
	EKDeck.shuffle_cards(base, state.rng)
	for p in state.players:
		for i in EKDeck.STARTING_HAND_FROM_DECK:
			p.add_card(base.pop_front())
	var defuses := EKDeck.build_defuses(state.next_card_id, player_count)
	state.next_card_id = int(defuses["next_id"])
	for i in player_count:
		state.players[i].add_card(defuses["cards"][i])

	# Post-deal: extra defuses + kittens into the remaining pile, reshuffle.
	var extra := EKDeck.build_defuses(state.next_card_id,
		EKDeck.extra_defuse_count(player_count), player_count)
	state.next_card_id = int(extra["next_id"])
	base.append_array(extra["cards"])
	var kittens := EKDeck.build_kittens(state.next_card_id,
		EKDeck.kitten_count(player_count))
	state.next_card_id = int(kittens["next_id"])
	base.append_array(kittens["cards"])
	EKDeck.shuffle_cards(base, state.rng)
	state.draw_pile = base

	state.direction = -1 if int(config.get("direction", 1)) < 0 else 1
	if seat_order.is_empty():
		# Play order shuffled once (source turnOrder.playOrder).
		state.play_order = []
		for i in player_count:
			state.play_order.append(i)
		EKDeck.shuffle_cards(state.play_order, state.rng)
		state.current_pos = 0
	else:
		# Table mode: play goes around the physical seats; random starter.
		state.play_order = seat_order.duplicate()
		state.current_pos = state.rng.randi_range(0, player_count - 1)
	state.turns_remaining = 1
	state.turn_number = 1
	state.phase = EKGameState.PHASE_PLAY

	_emit({"type": "game_started", "player_count": player_count,
		"play_order": state.play_order.duplicate(),
		"current_player_id": state.current_player_id(),
		"draw_pile_size": state.draw_pile.size()})
	_emit_turn_started()
	return {"ok": true, "error": ""}


# ------------------------------------------------------------------- queries

func legal_moves(player_id: int) -> Array:
	if state == null:
		return []
	return EKRulesValidator.legal_moves(state, player_id, now_ms)


func view_for(player_id: int) -> Dictionary:
	if state == null:
		return {}
	return state.view_for(player_id)


func owed_turns() -> int:
	if state == null:
		return 0
	return EKTurnManager.owed_turns(state)


func pending_open() -> bool:
	return state != null and not state.pending.is_empty()


func pending_expired() -> bool:
	return pending_open() and now_ms >= int(state.pending.get("expires_at_ms", 0))


## Who must act next: stage player, else current player; -1 when the pending
## window is open (anyone may Nope / caller resolves) or game over.
func acting_player_id() -> int:
	if state == null or state.phase != EKGameState.PHASE_PLAY or pending_open():
		return -1
	if state.stage != EKGameState.STAGE_NONE:
		return state.stage_player_id
	return state.current_player_id()


func drain_events() -> Array:
	var out := _event_queue.duplicate()
	_event_queue.clear()
	return out


# --------------------------------------------------------------------- clock

## Advance the engine clock; resolves the pending play if its window expired.
func advance_time(delta_ms: int) -> Dictionary:
	now_ms += maxi(0, delta_ms)
	if pending_expired():
		return _resolve_pending()
	return {"ok": true, "error": ""}


func tick_to(p_now_ms: int) -> Dictionary:
	return advance_time(p_now_ms - now_ms)


## v1.25: guarantee at least min_remaining_ms of reaction time.
## Used when a Nope claim expires without a Nope: the window
## resumes for everyone else instead of force-resolving.
func extend_pending_window(min_remaining_ms: int) -> void:
	if not pending_open():
		return
	var floor_ms := now_ms + maxi(0, min_remaining_ms)
	if int(state.pending.get("expires_at_ms", 0)) < floor_ms:
		state.pending["expires_at_ms"] = floor_ms


# ------------------------------------------------------------------- actions

func apply_action(action: Dictionary) -> Dictionary:
	if state == null:
		return {"ok": false, "error": "not_setup", "events": []}
	var verdict := EKRulesValidator.validate_action(state, action, now_ms)
	if not verdict["ok"]:
		return {"ok": false, "error": verdict["error"], "events": []}
	var before := _event_queue.size()
	match String(action.get("type", "")):
		"play_card":
			_play_card(int(action["player_id"]), int(action["card_id"]), -1)
		"play_cat_pair":
			_play_card(int(action["player_id"]), int(action["card_id"]),
				int(action["second_card_id"]))
		"play_nope":
			_play_nope(int(action["player_id"]), int(action["card_id"]))
		"draw_card":
			_draw_card(int(action["player_id"]))
		"choose_target":
			_choose_target(int(action["player_id"]), int(action["target_id"]))
		"give_card":
			_give_card(int(action["player_id"]), int(action["card_id"]))
		"close_future":
			_clear_stage()
			_emit({"type": "future_closed", "player_id": int(action["player_id"])})
		"defuse":
			_defuse(int(action["player_id"]), int(action["insert_index"]))
		"defuse_timeout":
			_defuse_timeout(int(action["player_id"]))
		"resolve_pending":
			_resolve_pending()
	return {"ok": true, "error": "", "events": _event_queue.slice(before)}


func play_card(player_id: int, card_id: int) -> Dictionary:
	return apply_action({"type": "play_card", "player_id": player_id, "card_id": card_id})


func play_cat_pair(player_id: int, card_id: int, second_card_id: int) -> Dictionary:
	return apply_action({"type": "play_cat_pair", "player_id": player_id,
		"card_id": card_id, "second_card_id": second_card_id})


func play_nope(player_id: int, card_id: int) -> Dictionary:
	return apply_action({"type": "play_nope", "player_id": player_id, "card_id": card_id})


func draw_card(player_id: int) -> Dictionary:
	return apply_action({"type": "draw_card", "player_id": player_id})


func choose_target(player_id: int, target_id: int) -> Dictionary:
	return apply_action({"type": "choose_target", "player_id": player_id,
		"target_id": target_id})


func give_card(player_id: int, card_id: int) -> Dictionary:
	return apply_action({"type": "give_card", "player_id": player_id, "card_id": card_id})


func close_future(player_id: int) -> Dictionary:
	return apply_action({"type": "close_future", "player_id": player_id})


func defuse(player_id: int, insert_index: int) -> Dictionary:
	return apply_action({"type": "defuse", "player_id": player_id,
		"insert_index": insert_index})


## v1.7 defuse timer: the threatened player failed to drag their Defuse
## card to the centre within the countdown, so they explode with the
## Defuse still in hand (whole hand, kitten included, is discarded).
func defuse_timeout(player_id: int) -> Dictionary:
	return apply_action({"type": "defuse_timeout", "player_id": player_id})


## Force-resolve the pending play now (headless/AI shortcut; ignores expiry).
func resolve_pending_now() -> Dictionary:
	if not pending_open():
		return {"ok": false, "error": "no_pending", "events": []}
	var before := _event_queue.size()
	_resolve_pending()
	return {"ok": true, "error": "", "events": _event_queue.slice(before)}


## Test/debug helper: mint a card with a fresh unique id.
func make_card(card_name: String, variant: int = 0) -> EKCard:
	if state == null:
		return EKCard.new(0, card_name, variant)
	var c := EKCard.new(state.next_card_id, card_name, variant)
	state.next_card_id += 1
	return c


# ------------------------------------------------------------------ internal

func _emit(event: Dictionary) -> void:
	_event_queue.append(event)
	event_emitted.emit(event)


func _emit_turn_started() -> void:
	_emit({"type": "turn_started", "player_id": state.current_player_id(),
		"turn_number": state.turn_number, "owed_turns": owed_turns()})


func _clear_stage() -> void:
	state.stage = EKGameState.STAGE_NONE
	state.stage_player_id = -1
	state.stage_data = {}


func _set_stage(stage: String, player_id: int, data: Dictionary = {}) -> void:
	state.stage = stage
	state.stage_player_id = player_id
	state.stage_data = data
	_emit({"type": "stage_changed", "stage": stage, "player_id": player_id})


func _play_card(player_id: int, card_id: int, second_card_id: int) -> void:
	var player := state.player_by_id(player_id)
	var card := player.remove_card(card_id)
	state.discard_pile.append(card)
	var extra_ids: Array = []
	if second_card_id >= 0:
		# Cat pair cost is consumed immediately, before the Nope window.
		var second := player.remove_card(second_card_id)
		state.discard_pile.append(second)
		extra_ids.append(second.id)
	var window := int(state.config.get("pending_window_ms", DEFAULT_PENDING_WINDOW_MS))
	state.pending = {
		"card_id": card.id, "card_name": card.card_name, "variant": card.variant,
		"extra_card_ids": extra_ids, "played_by": player_id,
		"is_noped": false, "nope_count": 0, "last_nope_by": -1,
		"started_at_ms": now_ms, "expires_at_ms": now_ms + window,
	}
	_emit({"type": "card_played", "player_id": player_id, "card": card.to_dict(),
		"extra_card_ids": extra_ids.duplicate()})
	_emit({"type": "pending_started", "player_id": player_id,
		"card_name": card.card_name, "expires_at_ms": now_ms + window,
		"window_ms": window})
	if bool(state.config.get("auto_resolve_pending", false)) or window <= 0:
		_resolve_pending()


func _play_nope(player_id: int, card_id: int) -> void:
	var player := state.player_by_id(player_id)
	var card := player.remove_card(card_id)
	state.discard_pile.append(card)
	var window := int(state.pending["expires_at_ms"]) - int(state.pending["started_at_ms"])
	state.pending["is_noped"] = not bool(state.pending["is_noped"])
	state.pending["nope_count"] = int(state.pending["nope_count"]) + 1
	state.pending["last_nope_by"] = player_id
	state.pending["started_at_ms"] = now_ms
	state.pending["expires_at_ms"] = now_ms + window
	_emit({"type": "nope_played", "player_id": player_id, "card": card.to_dict(),
		"is_noped": state.pending["is_noped"],
		"nope_count": state.pending["nope_count"],
		"expires_at_ms": state.pending["expires_at_ms"]})


func _resolve_pending() -> Dictionary:
	if not pending_open():
		return {"ok": false, "error": "no_pending"}
	var pending := state.pending.duplicate()
	state.pending = {}
	var played_by := int(pending["played_by"])
	var card_name := String(pending["card_name"])
	if bool(pending["is_noped"]):
		# Cards stay in discard; the player's turn simply continues.
		_emit({"type": "pending_cancelled", "player_id": played_by,
			"card_name": card_name, "nope_count": int(pending["nope_count"])})
		return {"ok": true, "error": ""}
	_emit({"type": "pending_resolved", "player_id": played_by,
		"card_name": card_name, "nope_count": int(pending["nope_count"])})
	_apply_effect(played_by, card_name)
	return {"ok": true, "error": ""}


func _apply_effect(player_id: int, card_name: String) -> void:
	match card_name:
		EKCard.ATTACK:
			var r := EKTurnManager.end_turn_with_attack(state)
			_emit({"type": "attack", "player_id": player_id,
				"target_id": r["next_player_id"], "owed_turns": r["owed_turns"]})
			_emit_turn_started()
		EKCard.SKIP:
			var r := EKTurnManager.end_one_turn(state)
			_emit({"type": "skip", "player_id": player_id,
				"next_player_id": r["next_player_id"], "owed_turns": r["owed_turns"]})
			_emit_turn_started()
		EKCard.SHUFFLE:
			EKDeck.shuffle_cards(state.draw_pile, state.rng)
			_emit({"type": "shuffled", "player_id": player_id,
				"draw_pile_size": state.draw_pile.size()})
		EKCard.SEE_THE_FUTURE:
			var top: Array = []
			for i in mini(3, state.draw_pile.size()):
				top.append(state.draw_pile[i].to_dict())
			_set_stage(EKGameState.STAGE_VIEWING_FUTURE, player_id, {"cards": top})
			_emit({"type": "future_viewed", "player_id": player_id, "cards": top,
				"visible_to": [player_id]})
		EKCard.FAVOR:
			_begin_target_choice(player_id, EKGameState.STAGE_CHOOSE_FAVOR_TARGET)
		EKCard.CAT_CARD:
			_begin_target_choice(player_id, EKGameState.STAGE_CHOOSE_STEAL_TARGET)


## Favor/cat-pair target selection: 1 valid target auto-selects, >1 opens a
## choose-target stage, 0 (targets vanished during the Nope window) fizzles.
func _begin_target_choice(player_id: int, stage: String) -> void:
	var targets := state.valid_targets(player_id)
	if targets.is_empty():
		_emit({"type": "effect_fizzled", "player_id": player_id,
			"reason": "no_valid_target"})
		return
	if targets.size() == 1:
		_apply_target(player_id, targets[0].id, stage)
	else:
		_set_stage(stage, player_id, {})


func _choose_target(player_id: int, target_id: int) -> void:
	var stage := state.stage
	_clear_stage()
	_emit({"type": "target_chosen", "player_id": player_id, "target_id": target_id})
	_apply_target(player_id, target_id, stage)


func _apply_target(player_id: int, target_id: int, stage: String) -> void:
	if stage == EKGameState.STAGE_CHOOSE_FAVOR_TARGET:
		# Target chooses which card to give (source chooseCardToGive).
		_set_stage(EKGameState.STAGE_CHOOSE_CARD_TO_GIVE, target_id,
			{"requester_id": player_id})
		_emit({"type": "favor_requested", "player_id": player_id,
			"target_id": target_id})
	else:
		_steal_random(player_id, target_id)


func _steal_random(player_id: int, target_id: int) -> void:
	var target := state.player_by_id(target_id)
	var idx := state.rng.randi_range(0, target.hand_size() - 1)
	var card: EKCard = target.hand[idx]
	target.remove_card(card.id)
	state.player_by_id(player_id).add_card(card)
	_emit({"type": "card_stolen", "player_id": player_id, "target_id": target_id,
		"card": card.to_dict(), "visible_to": [player_id, target_id]})


func _give_card(giver_id: int, card_id: int) -> void:
	var requester_id := int(state.stage_data.get("requester_id", -1))
	var card := state.player_by_id(giver_id).remove_card(card_id)
	state.player_by_id(requester_id).add_card(card)
	_clear_stage()
	_emit({"type": "card_given", "player_id": giver_id,
		"requester_id": requester_id, "card": card.to_dict(),
		"visible_to": [giver_id, requester_id]})


func _draw_card(player_id: int) -> void:
	var player := state.player_by_id(player_id)
	if state.draw_pile.is_empty():
		# Guard (source draw()): normally unreachable, kittens end it first.
		_emit({"type": "draw_from_empty_pile", "player_id": player_id})
		_eliminate(player)
		return
	var card: EKCard = state.draw_pile.pop_front()
	player.add_card(card)
	if card.card_name != EKCard.EXPLODING_KITTEN:
		_emit({"type": "card_drawn", "player_id": player_id, "card": card.to_dict(),
			"visible_to": [player_id]})
		var r := EKTurnManager.end_one_turn(state)
		_emit({"type": "turn_ended", "player_id": player_id,
			"next_player_id": r["next_player_id"], "owed_turns": r["owed_turns"]})
		_emit_turn_started()
		return
	# Exploding kitten: publicly shown.
	_emit({"type": "kitten_drawn", "player_id": player_id, "card": card.to_dict()})
	if player.has_card(EKCard.DEFUSE) and state.draw_pile.is_empty():
		# Source edge case: auto-reinsert on top, no prompt, turn ends.
		_do_defuse(player, 0)
	else:
		# v1.21 (Hosein): the dynamite timer ALWAYS runs the full
		# countdown, even with no Defuse in hand — explosion only
		# when it expires (defuse_timeout), for suspense.
		_set_stage(EKGameState.STAGE_DEFUSE, player_id,
			{"has_defuse": player.has_card(EKCard.DEFUSE)})


func _defuse(player_id: int, insert_index: int) -> void:
	_do_defuse(state.player_by_id(player_id), insert_index)


func _defuse_timeout(player_id: int) -> void:
	_emit({"type": "defuse_timeout", "player_id": player_id})
	_eliminate(state.player_by_id(player_id))


func _do_defuse(player: EKPlayer, insert_index: int) -> void:
	var defuse_card := player.find_first(EKCard.DEFUSE)
	var kitten := player.find_first(EKCard.EXPLODING_KITTEN)
	player.remove_card(defuse_card.id)
	state.discard_pile.append(defuse_card)
	player.remove_card(kitten.id)
	state.draw_pile.insert(insert_index, kitten)
	_clear_stage()
	# Insert position is secret: not in the public event.
	_emit({"type": "defused", "player_id": player.id})
	var r := EKTurnManager.end_one_turn(state)
	_emit({"type": "turn_ended", "player_id": player.id,
		"next_player_id": r["next_player_id"], "owed_turns": r["owed_turns"]})
	_emit_turn_started()


func _eliminate(player: EKPlayer) -> void:
	player.is_alive = false
	state.dead_players.append(player.id)
	var discarded: Array = []
	for c in player.hand:
		discarded.append(c.to_dict())
		state.discard_pile.append(c)
	player.hand.clear()
	if state.stage_player_id == player.id:
		_clear_stage()
	_emit({"type": "eliminated", "player_id": player.id, "discarded": discarded})
	if state.alive_count() == 1:
		state.winner_id = state.alive_players()[0].id
		state.phase = EKGameState.PHASE_GAME_OVER
		_clear_stage()
		state.pending = {}
		_emit({"type": "game_over", "winner_id": state.winner_id})
	elif state.current_player_id() == player.id:
		var r := EKTurnManager.end_turn_eliminated(state)
		_emit({"type": "turn_ended", "player_id": player.id,
			"next_player_id": r["next_player_id"], "owed_turns": r["owed_turns"]})
		_emit_turn_started()
