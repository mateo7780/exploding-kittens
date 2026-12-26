extends SceneTree
## Headless AI tests (stage 4): unit scenarios + bot-vs-bot full games.
## Run: godot --headless --path . --script tests/ai_tests.gd
## Exit code 0 = all pass, 1 = failures (counts printed).

var _pass := 0
var _fail := 0
var _failures: Array = []


func _init() -> void:
	_test_known_kitten_escape()
	_test_give_least_valuable()
	_test_defuse_insert()
	_test_nope_decisions()
	_test_no_cheating_permutation()
	_test_determinism()
	_test_bot_games()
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


# ------------------------------------------------------------------- helpers

## Engine with rigged hands/draw pile (same style as core tests).
## hands: {player_id: [[name, variant], ...]}; draw top first.
func rig(player_count: int, hands: Dictionary, draw: Array,
		current_id: int = 0, turns_remaining: int = 1) -> EKGameEngine:
	var e := EKGameEngine.new()
	e.setup(player_count, 12345)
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


func move_name(e: EKGameEngine, player_id: int, move: Dictionary) -> String:
	if String(move.get("type", "")) != "play_card":
		return String(move.get("type", ""))
	var c := e.state.player_by_id(player_id).find_card(int(move.get("card_id", -1)))
	return c.card_name if c != null else "?"


func is_legal(e: EKGameEngine, player_id: int, move: Dictionary) -> bool:
	for m in e.legal_moves(player_id):
		if String(m["type"]) != String(move.get("type", "")):
			continue
		var same := true
		for k in ["card_id", "second_card_id", "target_id", "insert_index"]:
			if m.has(k) and int(m[k]) != int(move.get(k, -999)):
				same = false
		if same:
			return true
	return false


# ---------------------------------------------------------------- unit tests

func _test_known_kitten_escape() -> void:
	for difficulty in ["hard", "medium", 2, 1]:
		var e := rig(3, {
			0: [[EKCard.SEE_THE_FUTURE], [EKCard.SKIP], [EKCard.DEFUSE]],
			1: [[EKCard.CAT_CARD, 0]],
			2: [[EKCard.CAT_CARD, 1]],
		}, [[EKCard.EXPLODING_KITTEN], [EKCard.CAT_CARD, 2],
			[EKCard.CAT_CARD, 3], [EKCard.CAT_CARD, 4]])
		var move := EKAI.choose_action(e, 0, difficulty)
		check(is_legal(e, 0, move), "known-kitten %s: first move legal" % str(difficulty))
		check(move_name(e, 0, move) == EKCard.SEE_THE_FUTURE,
			"known-kitten %s: peeks risky pile (got %s)" % [str(difficulty), move_name(e, 0, move)])
		e.apply_action(move)
		e.advance_time(10000)
		check(e.state.stage == EKGameState.STAGE_VIEWING_FUTURE,
			"known-kitten %s: future stage" % str(difficulty))
		var close := EKAI.choose_action(e, 0, difficulty)
		check(String(close.get("type", "")) == "close_future",
			"known-kitten %s: closes future" % str(difficulty))
		e.apply_action(close)
		var escape := EKAI.choose_action(e, 0, difficulty)
		check(move_name(e, 0, escape) == EKCard.SKIP,
			"known-kitten %s: skips known kitten (got %s)" % [str(difficulty), move_name(e, 0, escape)])


func _test_give_least_valuable() -> void:
	for difficulty in ["hard", "medium"]:
		var e := rig(2, {
			0: [[EKCard.FAVOR]],
			1: [[EKCard.DEFUSE], [EKCard.NOPE], [EKCard.CAT_CARD, 0]],
		}, [[EKCard.CAT_CARD, 1], [EKCard.CAT_CARD, 2]])
		e.play_card(0, card_id(e, 0, EKCard.FAVOR))
		e.advance_time(10000) # single target auto-selected -> give stage
		check(e.state.stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE,
			"give %s: give stage" % difficulty)
		var move := EKAI.choose_action(e, 1, difficulty)
		check(int(move.get("card_id", -1)) == card_id(e, 1, EKCard.CAT_CARD),
			"give %s: gives cat, keeps defuse/nope" % difficulty)


func _test_defuse_insert() -> void:
	# Hard, 2 players, opponent has 1 card: kitten goes straight on top.
	var e := rig(2, {
		0: [[EKCard.DEFUSE], [EKCard.EXPLODING_KITTEN]],
		1: [[EKCard.CAT_CARD, 0]],
	}, [[EKCard.CAT_CARD, 1], [EKCard.CAT_CARD, 2], [EKCard.CAT_CARD, 3],
		[EKCard.CAT_CARD, 4], [EKCard.CAT_CARD, 0], [EKCard.CAT_CARD, 1]])
	e.state.stage = EKGameState.STAGE_DEFUSE
	e.state.stage_player_id = 0
	var hard := EKAI.choose_action(e, 0, "hard")
	check(is_legal(e, 0, hard), "defuse hard: legal")
	check(int(hard.get("insert_index", -1)) == 0,
		"defuse hard: on top vs small hand (got %d)" % int(hard.get("insert_index", -1)))
	# Medium/easy: legal, and medium must not feed it back to itself (index 1
	# in a 2-player game with 1 owed turn comes back to the defuser).
	for difficulty in ["medium", "easy", 0, 1]:
		var e2 := rig(2, {
			0: [[EKCard.DEFUSE], [EKCard.EXPLODING_KITTEN]],
			1: [[EKCard.CAT_CARD, 0], [EKCard.CAT_CARD, 1], [EKCard.SKIP]],
		}, [[EKCard.CAT_CARD, 1], [EKCard.CAT_CARD, 2], [EKCard.CAT_CARD, 3],
			[EKCard.CAT_CARD, 4], [EKCard.CAT_CARD, 0], [EKCard.CAT_CARD, 1]])
		e2.state.stage = EKGameState.STAGE_DEFUSE
		e2.state.stage_player_id = 0
		var move := EKAI.choose_action(e2, 0, difficulty)
		check(is_legal(e2, 0, move), "defuse %s: legal" % str(difficulty))
		if str(difficulty) == "medium" or (difficulty is int and difficulty == 1):
			check(int(move.get("insert_index", -1)) != 1,
				"defuse medium: not back to self (got %d)" % int(move.get("insert_index", -1)))


func _test_nope_decisions() -> void:
	# Hard Nopes an Attack that makes it draw twice from a 50%-kitten pile.
	var e := rig(2, {
		0: [[EKCard.NOPE], [EKCard.CAT_CARD, 0]],
		1: [[EKCard.ATTACK], [EKCard.CAT_CARD, 1]],
	}, [[EKCard.EXPLODING_KITTEN], [EKCard.CAT_CARD, 2]], 1)
	e.play_card(1, card_id(e, 1, EKCard.ATTACK))
	check(EKAI.should_nope(e, 0, "hard"), "nope hard: nopes harmful attack")
	check(String(EKAI.choose_action(e, 0, "hard").get("type", "")) == "play_nope",
		"nope hard: choose_action returns play_nope")
	check(EKAI.should_nope(e, 0, "hard"), "nope hard: repeated poll stable")
	# Hard does not waste Nope on See the Future with a big safe pile.
	var e2 := rig(2, {
		0: [[EKCard.NOPE], [EKCard.DEFUSE]],
		1: [[EKCard.SEE_THE_FUTURE], [EKCard.CAT_CARD, 1]],
	}, [[EKCard.CAT_CARD, 0], [EKCard.CAT_CARD, 1], [EKCard.CAT_CARD, 2],
		[EKCard.CAT_CARD, 3], [EKCard.CAT_CARD, 4], [EKCard.CAT_CARD, 0],
		[EKCard.CAT_CARD, 1], [EKCard.CAT_CARD, 2], [EKCard.CAT_CARD, 3],
		[EKCard.CAT_CARD, 4], [EKCard.CAT_CARD, 0], [EKCard.CAT_CARD, 1],
		[EKCard.CAT_CARD, 2], [EKCard.CAT_CARD, 3], [EKCard.CAT_CARD, 4],
		[EKCard.CAT_CARD, 0], [EKCard.CAT_CARD, 1], [EKCard.CAT_CARD, 2],
		[EKCard.CAT_CARD, 3], [EKCard.CAT_CARD, 4]], 1)
	e2.play_card(1, card_id(e2, 1, EKCard.SEE_THE_FUTURE))
	check(not EKAI.should_nope(e2, 0, "hard"), "nope hard: saves nope vs see-future")
	check(EKAI.choose_action(e2, 0, "hard").is_empty(),
		"nope hard: choose_action {} when passing the window")
	# Hard re-Nopes its own Noped Attack when the pile is a certain kitten.
	var e3 := rig(2, {
		0: [[EKCard.ATTACK], [EKCard.NOPE]],
		1: [[EKCard.NOPE], [EKCard.CAT_CARD, 1]],
	}, [[EKCard.EXPLODING_KITTEN]])
	e3.play_card(0, card_id(e3, 0, EKCard.ATTACK))
	e3.play_nope(1, card_id(e3, 1, EKCard.NOPE))
	check(EKAI.should_nope(e3, 0, "hard"), "nope hard: re-nopes own noped attack")


func _test_no_cheating_permutation() -> void:
	# Identical view for player 0, different hidden cards: same decision.
	var hands := {
		0: [[EKCard.SKIP], [EKCard.FAVOR], [EKCard.CAT_CARD, 0],
			[EKCard.CAT_CARD, 0], [EKCard.DEFUSE]],
		1: [[EKCard.DEFUSE], [EKCard.NOPE], [EKCard.ATTACK]],
	}
	var draw := [[EKCard.EXPLODING_KITTEN], [EKCard.CAT_CARD, 1],
		[EKCard.CAT_CARD, 2], [EKCard.CAT_CARD, 3], [EKCard.CAT_CARD, 4],
		[EKCard.CAT_CARD, 0], [EKCard.CAT_CARD, 1], [EKCard.CAT_CARD, 2]]
	var a := rig(2, hands, draw)
	var b := rig(2, hands, draw)
	# Permute only hidden information in b (same ids, same hand/pile sizes).
	var opp := b.state.player_by_id(1)
	opp.hand[0].card_name = EKCard.CAT_CARD
	opp.hand[1].card_name = EKCard.CAT_CARD
	opp.hand[2].card_name = EKCard.SHUFFLE
	b.state.draw_pile[0].card_name = EKCard.CAT_CARD
	b.state.draw_pile[7].card_name = EKCard.EXPLODING_KITTEN
	var move_a := EKAI.choose_action(a, 0, "hard")
	var move_b := EKAI.choose_action(b, 0, "hard")
	check(String(move_a.get("type", "")) == String(move_b.get("type", ""))
		and int(move_a.get("card_id", -1)) == int(move_b.get("card_id", -1)),
		"no-cheat: hidden permutation does not change decision (%s vs %s)"
		% [str(move_a), str(move_b)])


func _test_determinism() -> void:
	var r1 := _run_game(["hard", "medium"], 424242)
	var r2 := _run_game(["hard", "medium"], 424242)
	check(r1["winner"] == r2["winner"] and r1["steps"] == r2["steps"],
		"determinism: same seed, same game (%s vs %s)" % [str(r1), str(r2)])


# ---------------------------------------------------------------- bot games

## One full bot-vs-bot game. Returns {winner, steps, illegal, conserved}.
func _run_game(difficulties: Array, seed_value: int) -> Dictionary:
	var e := EKGameEngine.new()
	e.setup(difficulties.size(), seed_value)
	var total := e.state.total_cards_in_game()
	var illegal := 0
	var steps := 0
	while e.state.phase == EKGameState.PHASE_PLAY and steps < 10000:
		steps += 1
		if e.pending_open():
			var acted := false
			# Poll in play order starting after the player who played.
			var order: Array = e.state.play_order
			var start := order.find(int(e.state.pending.get("played_by", 0)))
			for k in range(1, order.size() + 1):
				var pid := int(order[(start + k) % order.size()])
				if not e.state.player_by_id(pid).is_alive:
					continue
				if EKAI.should_nope(e, pid, difficulties[pid]):
					var move := EKAI.choose_action(e, pid, difficulties[pid])
					if not is_legal(e, pid, move) \
							or not bool(e.apply_action(move)["ok"]):
						illegal += 1
					acted = true
					break
			if not acted:
				e.advance_time(10000)
			continue
		var actor := e.acting_player_id()
		if actor < 0:
			illegal += 1
			break
		var move := EKAI.choose_action(e, actor, difficulties[actor])
		if move.is_empty() and e.state.stage == EKGameState.STAGE_DEFUSE:
			move = {"type": "defuse_timeout", "player_id": actor}
		if move.is_empty() or not is_legal(e, actor, move) \
				or not bool(e.apply_action(move)["ok"]):
			illegal += 1
			break
	return {
		"winner": e.state.winner_id, "steps": steps, "illegal": illegal,
		"conserved": e.state.total_cards_in_game() == total,
		"finished": e.state.phase == EKGameState.PHASE_GAME_OVER,
		"sole_survivor": e.state.alive_count() == 1
			and e.state.winner_id >= 0
			and e.state.player_by_id(e.state.winner_id).is_alive,
	}


func _run_series(label: String, difficulties: Array, games: int,
		seed_base: int, alternate: bool = false) -> Dictionary:
	var wins := {}
	var illegal_total := 0
	for g in games:
		var diffs := difficulties.duplicate()
		if alternate and g % 2 == 1:
			diffs.reverse()
		var r := _run_game(diffs, seed_base + g * 7919)
		illegal_total += int(r["illegal"])
		check(bool(r["finished"]), "%s game %d finished (%d steps)" % [label, g, r["steps"]])
		check(bool(r["sole_survivor"]), "%s game %d one winner" % [label, g])
		check(int(r["illegal"]) == 0, "%s game %d zero illegal" % [label, g])
		check(bool(r["conserved"]), "%s game %d cards conserved" % [label, g])
		if int(r["winner"]) >= 0:
			var key := str(diffs[int(r["winner"])])
			wins[key] = int(wins.get(key, 0)) + 1
	print("%s: %d games, wins %s, illegal %d" % [label, games, str(wins), illegal_total])
	return wins


func _test_bot_games() -> void:
	var total_games := 0
	# Head-to-head (seats alternated): difficulty sanity / win rates.
	var he := _run_series("hard-vs-easy 2p", ["hard", "easy"], 80, 100000, true)
	total_games += 80
	var me := _run_series("medium-vs-easy 2p", ["medium", "easy"], 40, 200000, true)
	total_games += 40
	var hm := _run_series("hard-vs-medium 2p", ["hard", "medium"], 40, 300000, true)
	total_games += 40
	# Mixed tables, 2-5 players, string and int difficulty forms.
	_run_series("mixed 3p", ["easy", "medium", "hard"], 15, 400000)
	_run_series("mixed 4p", [0, 1, 2, 1], 10, 500000)
	_run_series("mixed 5p", ["hard", "easy", "medium", "easy", "hard"], 10, 600000)
	_run_series("all-easy 3p", ["easy", "easy", "easy"], 5, 700000)
	_run_series("all-hard 4p", ["hard", "hard", "hard", "hard"], 5, 800000)
	_run_series("all-medium 5p", [1, 1, 1, 1, 1], 5, 900000)
	total_games += 50
	print("TOTAL bot games: %d" % total_games)
	print("WIN RATES: hard vs easy %d-%d (%.1f%%), medium vs easy %d-%d (%.1f%%), hard vs medium %d-%d (%.1f%%)" % [
		int(he.get("hard", 0)), int(he.get("easy", 0)),
		100.0 * float(he.get("hard", 0)) / 80.0,
		int(me.get("medium", 0)), int(me.get("easy", 0)),
		100.0 * float(me.get("medium", 0)) / 40.0,
		int(hm.get("hard", 0)), int(hm.get("medium", 0)),
		100.0 * float(hm.get("hard", 0)) / 40.0])
	check(total_games >= 30, "at least 30 bot games")
