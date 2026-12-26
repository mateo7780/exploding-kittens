class_name EKRulesValidator
extends RefCounted
## All legality checks and legal-move enumeration. The engine never mutates
## state for an action this validator rejects; UI/AI should offer exactly
## legal_moves() and still handle {ok=false, error=...} results.
##
## Action dictionaries:
##   {"type": "play_card",      "player_id": int, "card_id": int}
##   {"type": "play_cat_pair",  "player_id": int, "card_id": int, "second_card_id": int}
##   {"type": "play_nope",      "player_id": int, "card_id": int}
##   {"type": "draw_card",      "player_id": int}
##   {"type": "choose_target",  "player_id": int, "target_id": int}
##   {"type": "give_card",      "player_id": int, "card_id": int}
##   {"type": "close_future",   "player_id": int}
##   {"type": "defuse",         "player_id": int, "insert_index": int}
##   {"type": "defuse_timeout", "player_id": int}  (v1.7: 6s defuse timer
##        expired before the Defuse card was dragged to the centre;
##        the stage player explodes even though they hold a Defuse)
##   {"type": "resolve_pending"}  (system; only when the window expired)


static func ok() -> Dictionary:
	return {"ok": true, "error": ""}


static func fail(error: String) -> Dictionary:
	return {"ok": false, "error": error}


## Source canNope: needs a Nope in hand and a live pending window; cannot
## nope your own un-noped card; cannot nope immediately after your own
## Nope; may re-nope after someone else noped. Dead players cannot nope
## (their hand is in the discard anyway).
static func can_nope(state: EKGameState, player_id: int, now_ms: int) -> bool:
	var player := state.player_by_id(player_id)
	if player == null or not player.is_alive:
		return false
	if not player.has_card(EKCard.NOPE):
		return false
	if state.pending.is_empty():
		return false
	if not bool(state.pending.get("is_noped", false)) \
			and int(state.pending.get("played_by", -1)) == player_id:
		return false
	if int(state.pending.get("last_nope_by", -1)) == player_id:
		return false
	return now_ms <= int(state.pending.get("expires_at_ms", 0))


static func validate_action(state: EKGameState, action: Dictionary, now_ms: int) -> Dictionary:
	var type := String(action.get("type", ""))
	if state.phase != EKGameState.PHASE_PLAY:
		return fail("game_over")
	if type == "resolve_pending":
		if state.pending.is_empty():
			return fail("no_pending")
		if now_ms < int(state.pending.get("expires_at_ms", 0)):
			return fail("pending_not_expired")
		return ok()

	var player_id := int(action.get("player_id", -1))
	var player := state.player_by_id(player_id)
	if player == null:
		return fail("unknown_player")
	if not player.is_alive:
		return fail("player_eliminated")

	match type:
		"play_nope":
			var card := player.find_card(int(action.get("card_id", -1)))
			if card == null:
				return fail("card_not_in_hand")
			if card.card_name != EKCard.NOPE:
				return fail("not_a_nope")
			if state.pending.is_empty():
				return fail("no_pending")
			if now_ms > int(state.pending.get("expires_at_ms", 0)):
				return fail("pending_expired")
			if not can_nope(state, player_id, now_ms):
				return fail("cannot_nope_now")
			return ok()
		"play_card", "play_cat_pair", "draw_card":
			if not state.pending.is_empty():
				return fail("pending_window_open")
			if state.stage != EKGameState.STAGE_NONE:
				return fail("stage_in_progress")
			if player_id != state.current_player_id():
				return fail("not_current_player")
			if type == "draw_card":
				return ok()
			var card := player.find_card(int(action.get("card_id", -1)))
			if card == null:
				return fail("card_not_in_hand")
			if not card.playable_from_hand():
				return fail("card_not_playable_from_hand")
			if card.is_now_card():
				return fail("nope_needs_pending")
			if type == "play_card":
				if card.is_cat():
					return fail("cat_requires_pair")
				if card.card_name == EKCard.FAVOR \
						and state.valid_targets(player_id).is_empty():
					return fail("no_valid_target")
				return ok()
			# play_cat_pair
			if not card.is_cat():
				return fail("not_a_cat_card")
			var second := player.find_card(int(action.get("second_card_id", -1)))
			if second == null or second.id == card.id:
				return fail("second_card_not_in_hand")
			if not second.is_cat() or second.variant != card.variant:
				return fail("cat_pair_mismatch")
			if state.valid_targets(player_id).is_empty():
				return fail("no_valid_target")
			return ok()
		"choose_target":
			if state.stage != EKGameState.STAGE_CHOOSE_STEAL_TARGET \
					and state.stage != EKGameState.STAGE_CHOOSE_FAVOR_TARGET:
				return fail("no_target_choice_pending")
			if player_id != state.stage_player_id:
				return fail("not_stage_player")
			var target := state.player_by_id(int(action.get("target_id", -1)))
			if target == null or target.id == player_id or not target.is_alive \
					or target.hand_size() == 0:
				return fail("invalid_target")
			return ok()
		"give_card":
			if state.stage != EKGameState.STAGE_CHOOSE_CARD_TO_GIVE:
				return fail("no_give_pending")
			if player_id != state.stage_player_id:
				return fail("not_stage_player")
			if player.find_card(int(action.get("card_id", -1))) == null:
				return fail("card_not_in_hand")
			return ok()
		"close_future":
			if state.stage != EKGameState.STAGE_VIEWING_FUTURE:
				return fail("not_viewing_future")
			if player_id != state.stage_player_id:
				return fail("not_stage_player")
			return ok()
		"defuse":
			if state.stage != EKGameState.STAGE_DEFUSE:
				return fail("no_defuse_pending")
			if player_id != state.stage_player_id:
				return fail("not_stage_player")
			var idx := int(action.get("insert_index", -1))
			if idx < 0 or idx > state.draw_pile.size():
				return fail("invalid_insert_index")
			if not player.has_card(EKCard.DEFUSE) \
					or not player.has_card(EKCard.EXPLODING_KITTEN):
				return fail("missing_defuse_or_kitten")
			return ok()
		"defuse_timeout":
			if state.stage != EKGameState.STAGE_DEFUSE:
				return fail("no_defuse_pending")
			if player_id != state.stage_player_id:
				return fail("not_stage_player")
			if not player.has_card(EKCard.EXPLODING_KITTEN):
				return fail("missing_kitten")
			return ok()
	return fail("unknown_action")


## Every action this player may legally take right now. During the pending
## window that is only Nope plays; during a stage only the stage action
## (defuse enumerates every insert index 0..draw_pile.size()).
static func legal_moves(state: EKGameState, player_id: int, now_ms: int) -> Array:
	var moves: Array = []
	if state.phase != EKGameState.PHASE_PLAY:
		return moves
	var player := state.player_by_id(player_id)
	if player == null or not player.is_alive:
		return moves

	if not state.pending.is_empty():
		if can_nope(state, player_id, now_ms):
			for c in player.hand:
				if c.card_name == EKCard.NOPE:
					moves.append({"type": "play_nope", "player_id": player_id,
						"card_id": c.id})
		return moves

	if state.stage != EKGameState.STAGE_NONE:
		if player_id != state.stage_player_id:
			return moves
		match state.stage:
			EKGameState.STAGE_CHOOSE_STEAL_TARGET, EKGameState.STAGE_CHOOSE_FAVOR_TARGET:
				for t in state.valid_targets(player_id):
					moves.append({"type": "choose_target", "player_id": player_id,
						"target_id": t.id})
			EKGameState.STAGE_CHOOSE_CARD_TO_GIVE:
				for c in player.hand:
					moves.append({"type": "give_card", "player_id": player_id,
						"card_id": c.id})
			EKGameState.STAGE_VIEWING_FUTURE:
				moves.append({"type": "close_future", "player_id": player_id})
			EKGameState.STAGE_DEFUSE:
				if player.has_card(EKCard.DEFUSE):
					for i in state.draw_pile.size() + 1:
						moves.append({"type": "defuse",
							"player_id": player_id, "insert_index": i})
				# v1.21: timer expiry is the only move without a
				# Defuse; UI/AI drivers wait the full countdown
				# before applying it (suspense), never instantly.
				moves.append({"type": "defuse_timeout",
					"player_id": player_id})
		return moves

	if player_id != state.current_player_id():
		return moves
	var has_target := not state.valid_targets(player_id).is_empty()
	for c in player.hand:
		if not c.playable_from_hand() or c.is_now_card() or c.is_cat():
			continue
		if c.card_name == EKCard.FAVOR and not has_target:
			continue
		moves.append({"type": "play_card", "player_id": player_id, "card_id": c.id})
	if has_target:
		for variant in player.cat_pair_variants():
			var pair := player.cat_pair(variant)
			moves.append({"type": "play_cat_pair", "player_id": player_id,
				"card_id": pair[0].id, "second_card_id": pair[1].id,
				"variant": variant})
	moves.append({"type": "draw_card", "player_id": player_id})
	return moves
