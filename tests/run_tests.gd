extends SceneTree
## Headless core-engine tests.
## Run: godot --headless --path . --script tests/run_tests.gd
## Exit code 0 = all pass, 1 = failures (counts printed).

var _pass := 0
var _fail := 0
var _failures: Array = []


func _init() -> void:
	_test_setup_counts()
	_test_determinism()
	_test_draw_and_skip()
	_test_attack_and_stacking()
	_test_shuffle_and_future()
	_test_favor()
	_test_cat_pair()
	_test_nope_window()
	_test_defuse()
	_test_elimination_and_win()
	_test_illegal_moves()
	_test_view_hiding()
	_test_random_games()
	print("RESULT: %d passed, %d failed" % [_pass, _fail])
	for f in _failures:
		print("  FAIL: ", f)
	quit(0 if _fail == 0 else 1)


func check(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		_failures.append(label)
		print("FAIL: ", label)


func check_eq(got, want, label: String) -> void:
	check(got == want, "%s (got %s, want %s)" % [label, str(got), str(want)])


# ------------------------------------------------------------------- helpers

## Engine with rigged hands/draw pile. hands: {player_id: [[name, variant], ...]}
## draw: [[name, variant], ...] top first. Play order = identity.
func rig(player_count: int, hands: Dictionary, draw: Array,
		current_id: int = 0, turns_remaining: int = 1,
		config: Dictionary = {}) -> EKGameEngine:
	var e := EKGameEngine.new()
	e.setup(player_count, 12345, [], config)
	e.state.play_order = []
	for i in player_count:
		e.state.play_order.append(i)
	e.state.current_pos = current_id
	e.state.turns_remaining = turns_remaining
	e.state.discard_pile.clear()
	e.state.pending = {}
	e.state.stage = EKGameState.STAGE_NONE
	e.state.stage_player_id = -1
	for p in e.state.players:
		p.hand.clear()
		p.is_alive = true
	for pid in hands.keys():
		for spec in hands[pid]:
			e.state.player_by_id(int(pid)).add_card(
				e.make_card(String(spec[0]), int(spec[1]) if spec.size() > 1 else 0))
	e.state.draw_pile.clear()
	for spec in draw:
		e.state.draw_pile.append(
			e.make_card(String(spec[0]), int(spec[1]) if spec.size() > 1 else 0))
	e.drain_events()
	return e


func card_id(e: EKGameEngine, player_id: int, card_name: String) -> int:
	var c := e.state.player_by_id(player_id).find_first(card_name)
	return c.id if c != null else -1


func play_and_resolve(e: EKGameEngine, player_id: int, card_name: String) -> Dictionary:
	var r := e.play_card(player_id, card_id(e, player_id, card_name))
	if r["ok"] and e.pending_open():
		e.resolve_pending_now()
	return r


func count_in(cards: Array, card_name: String) -> int:
	var n := 0
	for c in cards:
		if c.card_name == card_name:
			n += 1
	return n


# --------------------------------------------------------------------- tests

func _test_setup_counts() -> void:
	var expected := {2: [34, 1, 2, 50], 3: [28, 2, 2, 52],
		4: [22, 3, 2, 54], 5: [15, 4, 1, 55]}
	for n in [2, 3, 4, 5]:
		var e := EKGameEngine.new()
		check(e.setup(n, 777)["ok"], "setup ok %dp" % n)
		var exp: Array = expected[n]
		check_eq(e.state.draw_pile.size(), exp[0], "%dp draw pile" % n)
		check_eq(count_in(e.state.draw_pile, "exploding_kitten"), exp[1],
			"%dp kittens in draw" % n)
		check_eq(count_in(e.state.draw_pile, "defuse"), exp[2],
			"%dp extra defuses" % n)
		check_eq(e.state.total_cards_in_game(), exp[3], "%dp total cards" % n)
		for p in e.state.players:
			check_eq(p.hand_size(), 8, "%dp hand size" % n)
			check_eq(p.count_of("defuse"), 1, "%dp one defuse in hand" % n)
			check_eq(p.count_of("exploding_kitten"), 0, "%dp no kitten in hand" % n)
		var order := e.state.play_order.duplicate()
		order.sort()
		var want_order: Array = []
		for i in n:
			want_order.append(i)
		check_eq(order, want_order, "%dp play order is permutation" % n)
	# Full composition incl. cat-variant deviation (5 variants x 4).
	var e := EKGameEngine.new()
	e.setup(5, 42)
	var all_cards: Array = []
	all_cards.append_array(e.state.draw_pile)
	for p in e.state.players:
		all_cards.append_array(p.hand)
	for spec in [["attack", 4], ["skip", 4], ["shuffle", 4], ["favor", 4],
			["nope", 4], ["see_the_future", 5], ["cat_card", 20],
			["defuse", 6], ["exploding_kitten", 4]]:
		check_eq(count_in(all_cards, spec[0]), spec[1], "composition %s" % spec[0])
	for v in 5:
		var n := 0
		for c in all_cards:
			if c.is_cat() and c.variant == v:
				n += 1
		check_eq(n, 4, "cat variant %d x4" % v)
	var ids := {}
	for c in all_cards:
		ids[c.id] = true
	check_eq(ids.size(), all_cards.size(), "card ids unique")
	check(not EKGameEngine.new().setup(1)["ok"], "1 player rejected")
	check(not EKGameEngine.new().setup(6)["ok"], "6 players rejected")


func _test_determinism() -> void:
	var a := EKGameEngine.new()
	a.setup(4, 999)
	var b := EKGameEngine.new()
	b.setup(4, 999)
	var da: Array = []
	for c in a.state.draw_pile:
		da.append(c.id)
	var db: Array = []
	for c in b.state.draw_pile:
		db.append(c.id)
	check_eq(da, db, "same seed same draw pile")
	check_eq(a.state.play_order, b.state.play_order, "same seed same play order")


func _test_draw_and_skip() -> void:
	var e := rig(2, {0: [["skip"]], 1: [["attack"]]},
		[["shuffle"], ["favor"], ["skip"]])
	var r := e.draw_card(0)
	check(r["ok"], "safe draw ok")
	check_eq(e.state.player_by_id(0).hand_size(), 2, "drawn card in hand")
	check_eq(e.state.current_player_id(), 1, "draw ends turn")
	check_eq(e.owed_turns(), 1, "owed 1 after normal pass")
	# Skip: ends turn without drawing.
	var pile_before := e.state.draw_pile.size()
	play_and_resolve(e, 1, "attack") # p1 attacks p0 -> p0 owes 2 (setup for below)
	check_eq(e.state.current_player_id(), 0, "attack passes to victim")
	check_eq(e.owed_turns(), 2, "victim owes 2")
	check_eq(e.state.draw_pile.size(), pile_before, "attack does not draw")
	# Skip under attack closes only one owed turn.
	play_and_resolve(e, 0, "skip")
	check_eq(e.state.current_player_id(), 0, "skip under attack: still same player")
	check_eq(e.owed_turns(), 1, "skip under attack: one owed left")
	check_eq(e.state.draw_pile.size(), pile_before, "skip does not draw")
	e.draw_card(0)
	check_eq(e.state.current_player_id(), 1, "second owed turn drawn, passes")
	check_eq(e.owed_turns(), 1, "owed resets to 1")


func _test_attack_and_stacking() -> void:
	# 2 -> 4 -> 6 stacking chain in a 3-player game.
	var e := rig(3, {0: [["attack"]], 1: [["attack"]], 2: [["attack"], ["skip"]]},
		[["shuffle"], ["shuffle"], ["shuffle"], ["shuffle"]])
	play_and_resolve(e, 0, "attack")
	check_eq(e.state.current_player_id(), 1, "attack: victim is next")
	check_eq(e.owed_turns(), 2, "attack: owes 2")
	play_and_resolve(e, 1, "attack")
	check_eq(e.state.current_player_id(), 2, "stack: next victim")
	check_eq(e.owed_turns(), 4, "stack: owes 4")
	play_and_resolve(e, 2, "attack")
	check_eq(e.state.current_player_id(), 0, "stack2: wraps to p0")
	check_eq(e.owed_turns(), 6, "stack2: owes 6")
	# Victim who first completes one owed turn, then attacks: remaining+2.
	var e2 := rig(3, {0: [["attack"]], 1: [["attack"]], 2: [["skip"]]},
		[["shuffle"], ["shuffle"], ["shuffle"]])
	play_and_resolve(e2, 0, "attack") # p1 owes 2
	e2.draw_card(1) # completes 1 of 2
	check_eq(e2.state.current_player_id(), 1, "still owes second turn")
	check_eq(e2.owed_turns(), 1, "one owed left")
	play_and_resolve(e2, 1, "attack") # remaining 1 + 2 = 3
	check_eq(e2.state.current_player_id(), 2, "late attack passes")
	check_eq(e2.owed_turns(), 3, "late attack: owes remaining+2 = 3")


func _test_shuffle_and_future() -> void:
	var draw: Array = []
	for i in 10:
		draw.append(["cat_card", i % 5])
	var e := rig(2, {0: [["shuffle"], ["see_the_future"]], 1: [["skip"]]},
		draw.duplicate())
	var ids_before: Array = []
	for c in e.state.draw_pile:
		ids_before.append(c.id)
	play_and_resolve(e, 0, "shuffle")
	var ids_after: Array = []
	for c in e.state.draw_pile:
		ids_after.append(c.id)
	ids_before.sort()
	ids_after.sort()
	check_eq(ids_after, ids_before, "shuffle keeps same cards")
	check_eq(e.state.current_player_id(), 0, "shuffle does not end turn")
	# See the future: top 3, private, order unchanged, close to continue.
	var top3: Array = []
	for i in 3:
		top3.append(e.state.draw_pile[i].id)
	play_and_resolve(e, 0, "see_the_future")
	check_eq(e.state.stage, EKGameState.STAGE_VIEWING_FUTURE, "future stage")
	var view0 := e.view_for(0)
	check(view0.has("future_cards"), "viewer sees future")
	var seen: Array = []
	for c in view0.get("future_cards", []):
		seen.append(int(c["id"]))
	check_eq(seen, top3, "future = top 3 in order")
	check(not e.view_for(1).has("future_cards"), "opponent cannot see future")
	check(not e.draw_card(0)["ok"], "cannot draw while viewing future")
	check(e.close_future(0)["ok"], "close future ok")
	check_eq(e.state.stage, EKGameState.STAGE_NONE, "stage cleared")
	var top3_after: Array = []
	for i in 3:
		top3_after.append(e.state.draw_pile[i].id)
	check_eq(top3_after, top3, "future does not reorder pile")
	# Fewer than 3 cards in pile.
	var e2 := rig(2, {0: [["see_the_future"]], 1: [["skip"]]},
		[["attack"], ["skip"]])
	play_and_resolve(e2, 0, "see_the_future")
	check_eq(e2.view_for(0)["future_cards"].size(), 2, "future with 2-card pile")


func _test_favor() -> void:
	# 2 players: single target auto-selected; target chooses the card.
	var e := rig(2, {0: [["favor"]], 1: [["attack"], ["defuse"], ["skip"]]},
		[["shuffle"]])
	play_and_resolve(e, 0, "favor")
	check_eq(e.state.stage, EKGameState.STAGE_CHOOSE_CARD_TO_GIVE,
		"favor auto-target -> give stage")
	check_eq(e.state.stage_player_id, 1, "giver is target")
	check(not e.give_card(0, card_id(e, 0, "favor"))["ok"],
		"requester cannot give")
	var chosen := card_id(e, 1, "defuse")
	check(e.give_card(1, chosen)["ok"], "giver gives chosen card")
	check(e.state.player_by_id(0).find_card(chosen) != null,
		"chosen card transferred")
	check_eq(e.state.stage, EKGameState.STAGE_NONE, "favor stage cleared")
	check_eq(e.state.current_player_id(), 0, "favor does not end turn")
	# 3 players: choose target first.
	var e2 := rig(3, {0: [["favor"]], 1: [["attack"]], 2: [["skip"], ["skip"]]},
		[["shuffle"]])
	play_and_resolve(e2, 0, "favor")
	check_eq(e2.state.stage, EKGameState.STAGE_CHOOSE_FAVOR_TARGET,
		"favor multi-target stage")
	check(not e2.choose_target(0, 0)["ok"], "cannot favor self")
	check(e2.choose_target(0, 2)["ok"], "choose favor target")
	check_eq(e2.state.stage_player_id, 2, "chosen target gives")
	e2.give_card(2, card_id(e2, 2, "skip"))
	check_eq(e2.state.player_by_id(0).hand_size(), 1, "favor card received")
	# No valid target: unplayable.
	var e3 := rig(2, {0: [["favor"]], 1: []}, [["shuffle"]])
	check(not e3.play_card(0, card_id(e3, 0, "favor"))["ok"],
		"favor with empty-handed target rejected")
	var types: Array = []
	for m in e3.legal_moves(0):
		types.append(m["type"])
	check(not types.has("play_card"), "favor absent from legal moves, no target")


func _test_cat_pair() -> void:
	var e := rig(2, {0: [["cat_card", 2], ["cat_card", 2], ["skip"]],
		1: [["attack"], ["defuse"]]}, [["shuffle"]])
	var pair := e.state.player_by_id(0).cat_pair(2)
	var r := e.play_cat_pair(0, pair[0].id, pair[1].id)
	check(r["ok"], "cat pair play ok")
	check_eq(e.state.player_by_id(0).hand_size(), 1,
		"both cats discarded immediately")
	e.resolve_pending_now() # auto-target (only opponent)
	check_eq(e.state.player_by_id(1).hand_size(), 1, "steal: target loses 1")
	check_eq(e.state.player_by_id(0).hand_size(), 2, "steal: thief gains 1")
	check_eq(count_in(e.state.discard_pile, "cat_card"), 2, "pair in discard")
	# Single cat / mismatched pair rejected.
	var e2 := rig(2, {0: [["cat_card", 1], ["cat_card", 3]], 1: [["skip"]]},
		[["shuffle"]])
	check(not e2.play_card(0, card_id(e2, 0, "cat_card"))["ok"],
		"single cat rejected")
	var cats := e2.state.player_by_id(0).hand
	check(not e2.play_cat_pair(0, cats[0].id, cats[1].id)["ok"],
		"mismatched cat pair rejected")
	check(not e2.play_cat_pair(0, cats[0].id, cats[0].id)["ok"],
		"same card twice rejected")
	# Multi-target: choose who to steal from.
	var e3 := rig(3, {0: [["cat_card", 0], ["cat_card", 0]],
		1: [["attack"]], 2: [["skip"], ["favor"]]}, [["shuffle"]])
	var pair3 := e3.state.player_by_id(0).cat_pair(0)
	e3.play_cat_pair(0, pair3[0].id, pair3[1].id)
	e3.resolve_pending_now()
	check_eq(e3.state.stage, EKGameState.STAGE_CHOOSE_STEAL_TARGET,
		"cat pair multi-target stage")
	check(e3.choose_target(0, 2)["ok"], "choose steal target")
	check_eq(e3.state.player_by_id(2).hand_size(), 1, "chosen target stolen from")
	check_eq(e3.state.player_by_id(1).hand_size(), 1, "other player untouched")


func _test_nope_window() -> void:
	# Nope cancels Skip: turn continues, cards stay in discard.
	var e := rig(2, {0: [["skip"], ["attack"]], 1: [["nope"], ["skip"]]},
		[["shuffle"], ["favor"]])
	e.play_card(0, card_id(e, 0, "skip"))
	check(e.pending_open(), "pending window open")
	check(not e.draw_card(0)["ok"], "draw blocked during pending")
	check(not e.play_card(0, card_id(e, 0, "attack"))["ok"],
		"other plays blocked during pending")
	check(not e.play_nope(0, card_id(e, 0, "attack"))["ok"],
		"non-nope as nope rejected")
	check(e.play_nope(1, card_id(e, 1, "nope"))["ok"], "opponent nopes skip")
	check(bool(e.state.pending["is_noped"]), "pending is noped")
	e.resolve_pending_now()
	check_eq(e.state.current_player_id(), 0, "noped skip: turn continues")
	check_eq(count_in(e.state.discard_pile, "skip"), 1, "noped card stays discarded")
	check_eq(count_in(e.state.discard_pile, "nope"), 1, "nope discarded")
	# Nope on nope restores; self-nope rules.
	var e2 := rig(3, {0: [["skip"], ["nope"], ["nope"]],
		1: [["nope"], ["nope"]], 2: [["skip"]]}, [["shuffle"], ["favor"]])
	e2.play_card(0, card_id(e2, 0, "skip"))
	check(not e2.play_nope(0, card_id(e2, 0, "nope"))["ok"],
		"cannot nope own un-noped card")
	e2.play_nope(1, card_id(e2, 1, "nope"))
	check(not e2.play_nope(1, card_id(e2, 1, "nope"))["ok"],
		"cannot nope right after own nope")
	check(e2.play_nope(0, card_id(e2, 0, "nope"))["ok"],
		"owner may re-nope after opponent noped")
	check(not bool(e2.state.pending["is_noped"]), "nope-on-nope restores")
	e2.resolve_pending_now()
	check_eq(e2.state.current_player_id(), 1, "restored skip ends turn")
	# Timer: expiry resolves; each nope restarts the window.
	var e3 := rig(2, {0: [["skip"]], 1: [["nope"], ["skip"]]},
		[["shuffle"], ["favor"]])
	e3.play_card(0, card_id(e3, 0, "skip"))
	e3.advance_time(2000)
	check(e3.pending_open(), "window still open at 2000ms")
	e3.play_nope(1, card_id(e3, 1, "nope")) # restarts: expires at 5000
	e3.advance_time(2000) # now 4000
	check(e3.pending_open(), "nope restarted window")
	e3.advance_time(1000) # now 5000 = expiry
	check(not e3.pending_open(), "window expires and resolves")
	check_eq(e3.state.current_player_id(), 0, "noped skip cancelled after expiry")
	check(not e3.play_nope(1, card_id(e3, 1, "skip"))["ok"],
		"nope with no pending rejected")
	# Un-noped expiry applies the effect.
	var e4 := rig(2, {0: [["skip"]], 1: [["attack"]]}, [["shuffle"]])
	e4.play_card(0, card_id(e4, 0, "skip"))
	e4.advance_time(3000)
	check_eq(e4.state.current_player_id(), 1, "expired window applies skip")
	# Noped cat pair: both cats lost, no steal.
	var e5 := rig(2, {0: [["cat_card", 1], ["cat_card", 1]],
		1: [["nope"], ["attack"]]}, [["shuffle"]])
	var pair := e5.state.player_by_id(0).cat_pair(1)
	e5.play_cat_pair(0, pair[0].id, pair[1].id)
	e5.play_nope(1, card_id(e5, 1, "nope"))
	e5.resolve_pending_now()
	check_eq(e5.state.player_by_id(1).hand_size(), 1, "noped pair: no steal")
	check_eq(count_in(e5.state.discard_pile, "cat_card"), 2,
		"noped pair: both cats lost")
	# auto_resolve_pending config resolves immediately.
	var e6 := rig(2, {0: [["skip"]], 1: [["nope"]]}, [["shuffle"]], 0, 1,
		{"auto_resolve_pending": true})
	e6.play_card(0, card_id(e6, 0, "skip"))
	check(not e6.pending_open(), "auto-resolve leaves no pending")
	check_eq(e6.state.current_player_id(), 1, "auto-resolved skip applied")


func _test_defuse() -> void:
	for insert_at in [0, 1, 3]:
		var e := rig(2, {0: [["defuse"], ["skip"]], 1: [["attack"]]},
			[["exploding_kitten"], ["shuffle"], ["favor"], ["attack"]])
		e.draw_card(0)
		check_eq(e.state.stage, EKGameState.STAGE_DEFUSE,
			"kitten+defuse -> defuse stage (insert %d)" % insert_at)
		check(e.state.player_by_id(0).has_card("exploding_kitten"),
			"kitten in hand during defuse")
		check(not e.defuse(0, -1)["ok"], "negative insert rejected")
		check(not e.defuse(0, 4)["ok"], "insert past end rejected")
		check(not e.defuse(1, 0)["ok"], "opponent cannot defuse for you")
		check(e.defuse(0, insert_at)["ok"], "defuse ok insert %d" % insert_at)
		check_eq(e.state.draw_pile[insert_at].card_name, "exploding_kitten",
			"kitten reinserted at %d" % insert_at)
		check_eq(count_in(e.state.discard_pile, "defuse"), 1, "defuse discarded")
		check_eq(e.state.current_player_id(), 1, "defuse ends turn")
	# Insert at very end (index == size) is legal.
	var e2 := rig(2, {0: [["defuse"]], 1: [["attack"]]},
		[["exploding_kitten"], ["shuffle"]])
	e2.draw_card(0)
	check(e2.defuse(0, 1)["ok"], "insert at end ok")
	check_eq(e2.state.draw_pile[1].card_name, "exploding_kitten",
		"kitten at bottom")
	# Empty pile after kitten draw: auto-defuse, no stage.
	var e3 := rig(2, {0: [["defuse"], ["skip"]], 1: [["attack"]]},
		[["exploding_kitten"]])
	e3.draw_card(0)
	check_eq(e3.state.stage, EKGameState.STAGE_NONE, "empty pile: no defuse stage")
	check_eq(e3.state.draw_pile.size(), 1, "kitten auto-reinserted")
	check_eq(e3.state.current_player_id(), 1, "auto-defuse ends turn")
	check(e3.state.player_by_id(0).is_alive, "auto-defuse survives")
	# v1.7 defuse timer expiry: explodes despite holding a Defuse.
	var e4 := rig(3, {0: [["defuse"], ["skip"]], 1: [["attack"]],
		2: [["favor"]]}, [["exploding_kitten"], ["shuffle"], ["skip"]])
	check(not e4.defuse_timeout(0)["ok"], "timeout rejected before kitten")
	e4.draw_card(0)
	check_eq(e4.state.stage, EKGameState.STAGE_DEFUSE, "timeout: defuse stage")
	check(not e4.defuse_timeout(1)["ok"], "timeout only for stage player")
	check(e4.defuse_timeout(0)["ok"], "defuse timeout ok")
	check(not e4.state.player_by_id(0).is_alive,
		"timeout eliminates despite defuse in hand")
	check_eq(count_in(e4.state.discard_pile, "defuse"), 1,
		"unused defuse discarded on timeout")
	check_eq(count_in(e4.state.discard_pile, "exploding_kitten"), 1,
		"kitten discarded on timeout")
	check_eq(e4.state.current_player_id(), 1, "turn passes after timeout")
	check_eq(e4.state.stage, EKGameState.STAGE_NONE, "stage cleared on timeout")


func _test_elimination_and_win() -> void:
	var e := rig(2, {0: [["skip"], ["attack"]], 1: [["favor"]]},
		[["exploding_kitten"], ["shuffle"]])
	e.draw_card(0)
	# v1.21: no defuse -> dynamite timer stage first, explode on expiry.
	check_eq(e.state.stage, EKGameState.STAGE_DEFUSE,
		"kitten without defuse -> timer stage")
	check(e.state.player_by_id(0).is_alive,
		"no-defuse player alive during countdown")
	check(e.defuse_timeout(0)["ok"], "no-defuse timeout ok")
	check(not e.state.player_by_id(0).is_alive, "kitten without defuse eliminates")
	check_eq(e.state.player_by_id(0).hand_size(), 0, "dead hand discarded")
	check_eq(count_in(e.state.discard_pile, "exploding_kitten"), 1,
		"kitten discarded with hand")
	check_eq(e.state.dead_players, [0], "dead list")
	check_eq(e.state.phase, EKGameState.PHASE_GAME_OVER, "game over at 1 alive")
	check_eq(e.state.winner_id, 1, "last alive wins")
	check(not e.draw_card(1)["ok"], "no actions after game over")
	check(e.legal_moves(1).is_empty(), "no legal moves after game over")
	# 3 players: elimination passes turn, game continues.
	var e2 := rig(3, {0: [["skip"]], 1: [["attack"]], 2: [["favor"]]},
		[["exploding_kitten"], ["shuffle"], ["skip"]])
	e2.draw_card(0)
	e2.defuse_timeout(0) # v1.21 countdown expiry
	check_eq(e2.state.phase, EKGameState.PHASE_PLAY, "3p game continues")
	check_eq(e2.state.current_player_id(), 1, "turn passes after elimination")
	# Eliminated while owing turns: owed turns vanish, next player normal.
	var e3 := rig(3, {0: [["attack"]], 1: [["skip"]], 2: [["favor"]]},
		[["exploding_kitten"], ["shuffle"], ["skip"], ["favor"]])
	play_and_resolve(e3, 0, "attack") # p1 owes 2, no defuse
	e3.draw_card(1)
	e3.defuse_timeout(1) # v1.21 countdown expiry
	check(not e3.state.player_by_id(1).is_alive, "attacked player eliminated")
	check_eq(e3.state.current_player_id(), 2, "turn passes to p2")
	check_eq(e3.owed_turns(), 1, "owed turns reset after elimination")


func _test_illegal_moves() -> void:
	var e := rig(2, {0: [["defuse"], ["nope"], ["skip"]], 1: [["attack"]]},
		[["shuffle"], ["favor"]])
	check(not e.play_card(0, card_id(e, 0, "defuse"))["ok"],
		"defuse not playable from hand")
	check(not e.play_card(0, card_id(e, 0, "nope"))["ok"],
		"nope not playable without pending")
	check(not e.play_card(1, card_id(e, 1, "attack"))["ok"],
		"non-current player cannot play")
	check(not e.draw_card(1)["ok"], "non-current player cannot draw")
	check(not e.play_card(0, 99999)["ok"], "card not in hand rejected")
	check(not e.apply_action({"type": "bogus", "player_id": 0})["ok"],
		"unknown action rejected")
	check_eq(e.state.player_by_id(0).hand_size(), 3,
		"illegal moves leave state unchanged")
	# Legal-move enumeration shape.
	var moves := e.legal_moves(0)
	var types: Array = []
	for m in moves:
		types.append(m["type"])
	check(types.has("draw_card"), "current player may draw")
	check(types.has("play_card"), "current player may play skip")
	check(e.legal_moves(1).is_empty(), "non-current has no moves")
	# Every enumerated move validates.
	for m in moves:
		check(EKRulesValidator.validate_action(e.state, m, e.now_ms)["ok"],
			"legal move validates: %s" % str(m))


func _test_view_hiding() -> void:
	var e := rig(2, {0: [["defuse"], ["skip"]], 1: [["attack"], ["nope"]]},
		[["exploding_kitten"], ["shuffle"], ["favor"]])
	var v1 := e.view_for(1)
	check(not v1["players"][0].has("hand"), "opponent hand hidden")
	check_eq(v1["players"][0]["hand_size"], 2, "opponent hand size public")
	check_eq(v1["draw_pile_size"], 3, "draw size public, contents hidden")
	e.draw_card(0) # kitten, defuse stage: kitten exposed to opponent
	var v1b := e.view_for(1)
	check_eq(v1b["players"][0]["exposed_cards"].size(), 1,
		"kitten in hand exposed during defuse")
	check_eq(v1b["players"][0]["exposed_cards"][0]["name"],
		"exploding_kitten", "exposed card is the kitten")


func _test_random_games() -> void:
	var games := 0
	for player_count in [2, 3, 4, 5]:
		for s in 10:
			games += 1
			_simulate(player_count, 1000 * player_count + s)
	check_eq(games, 40, "simulated 40 random games")


## Random legal-move game (incl. random Nopes) must finish with a winner
## and conserve cards.
func _sim_one_step(e: EKGameEngine, rng: RandomNumberGenerator) -> bool:
	if e.pending_open():
		var nope_moves: Array = []
		for p in e.state.players:
			for m in e.legal_moves(p.id):
				if m["type"] == "play_nope":
					nope_moves.append(m)
		if not nope_moves.is_empty() and rng.randf() < 0.4:
			return e.apply_action(nope_moves[rng.randi_range(0,
				nope_moves.size() - 1)])["ok"]
		return e.resolve_pending_now()["ok"]
	var actor := e.acting_player_id()
	if actor < 0:
		return false
	var moves := e.legal_moves(actor)
	if moves.is_empty():
		return false
	var draw_moves: Array = []
	for m in moves:
		if m["type"] == "draw_card":
			draw_moves.append(m)
	var chosen: Dictionary
	if not draw_moves.is_empty() and rng.randf() < 0.45:
		chosen = draw_moves[0]
	else:
		chosen = moves[rng.randi_range(0, moves.size() - 1)]
	return e.apply_action(chosen)["ok"]


func _simulate(player_count: int, seed_value: int) -> void:
	var e := EKGameEngine.new()
	e.setup(player_count, seed_value)
	var total := e.state.total_cards_in_game()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 7
	var steps := 0
	var all_ok := true
	while e.state.phase == EKGameState.PHASE_PLAY and steps < 20000:
		if not _sim_one_step(e, rng):
			all_ok = false
			break
		steps += 1
	check(all_ok, "sim %dp seed %d: every step legal" % [player_count, seed_value])
	check_eq(e.state.phase, EKGameState.PHASE_GAME_OVER,
		"sim %dp seed %d finished in %d steps" % [player_count, seed_value, steps])
	check(e.state.winner_id >= 0
		and e.state.player_by_id(e.state.winner_id).is_alive,
		"sim %dp seed %d winner alive" % [player_count, seed_value])
	check_eq(e.state.alive_count(), 1, "sim %dp seed %d one survivor"
		% [player_count, seed_value])
	check_eq(e.state.total_cards_in_game(), total,
		"sim %dp seed %d cards conserved" % [player_count, seed_value])
