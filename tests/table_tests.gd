extends SceneTree
## Table-mode / Nope-privacy / target-choice tests (v1.1 update).
## Run: godot --headless --path . --script tests/table_tests.gd

var _pass := 0
var _fail := 0

func _init() -> void:
	_test_layout()
	_test_seat_order_and_next()
	_test_nope_window_privacy()
	_test_favor_target_choice()
	_test_cat_target_choice()
	print("RESULT: %d passed, %d failed" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func check(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		print("FAIL: ", label)

func check_eq(got, want, label: String) -> void:
	check(got == want, "%s (got %s, want %s)" % [label, str(got), str(want)])

func rig(player_count: int, hands: Dictionary, draw: Array,
		config: Dictionary = {}) -> EKGameEngine:
	var e := EKGameEngine.new()
	e.setup(player_count, 4242, [], config)
	e.state.play_order = []
	for i in player_count:
		e.state.play_order.append(i)
	e.state.current_pos = 0
	e.state.turns_remaining = 1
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

func card_id(e: EKGameEngine, pid: int, card_name: String) -> int:
	var c := e.state.player_by_id(pid).find_first(card_name)
	return c.id if c != null else -1

func _test_layout() -> void:
	for n in [2, 3, 4, 5]:
		var seats := EKTableLayout.seats(n)
		check_eq(seats.size(), n, "layout %dp seat count" % n)
		for s in seats:
			var a: Vector2 = s["anchor"]
			check(a.x >= 0.0 and a.x <= 1.0 and a.y >= 0.0 and a.y <= 1.0,
				"layout %dp anchor in screen" % n)
	check_eq(EKTableLayout.seats(4)[0]["rotation_deg"], 0.0, "bottom seat upright")
	check_eq(EKTableLayout.seats(4)[2]["rotation_deg"], 180.0, "top seat rotated")
	check_eq(EKTableLayout.swap_seats([0, 1, 2, 3], 0, 2), [2, 1, 0, 3], "tap swap")
	check_eq(EKTableLayout.swap_seats([0, 1], 0, 9), [0, 1], "invalid swap unchanged")
	check_eq(EKTableLayout.seat_of([2, 0, 1], 1), 2, "seat_of")
	# v1.3 free-drag: order = clockwise angle around centre.
	var pos := {0: Vector2(0.5, 0.88), 1: Vector2(0.14, 0.5),
		2: Vector2(0.5, 0.12), 3: Vector2(0.86, 0.5)}
	check_eq(EKTableLayout.order_from_positions(pos), [2, 3, 0, 1],
		"clockwise order from positions")
	pos[0] = Vector2(0.62, 0.10) # drag bottom player to the top
	check_eq(EKTableLayout.order_from_positions(pos), [2, 0, 3, 1],
		"dragged seat changes order")
	check(absf(EKTableLayout.rotation_for_position(Vector2(0.5, 0.88))) < 1.0,
		"bottom card upright")
	check(absf(absf(EKTableLayout.rotation_for_position(Vector2(0.5, 0.12))) - 180.0) < 1.0,
		"top card rotated 180")

func _test_seat_order_and_next() -> void:
	var e := EKGameEngine.new()
	var r := e.setup(4, 99, [], {"seat_order": [2, 0, 3, 1]})
	check(r["ok"], "seat_order setup ok")
	check_eq(e.state.play_order, [2, 0, 3, 1], "play follows seats")
	check(e.state.current_player_id() in [2, 0, 3, 1], "random starter is seated")
	check(not EKGameEngine.new().setup(3, 1, [], {"seat_order": [0, 0, 1]})["ok"],
		"duplicate seats rejected")
	# next_player_id follows seat order and skips eliminated.
	var e2 := rig(4, {}, [["skip"]])
	e2.state.play_order = [2, 0, 3, 1]
	e2.state.current_pos = 0 # player 2
	check_eq(e2.state.next_player_id(), 0, "next follows seats")
	e2.state.player_by_id(0).is_alive = false
	check_eq(e2.state.next_player_id(), 3, "next skips eliminated")
	e2.state.direction = -1
	check_eq(e2.state.next_player_id(), 1, "reverse direction next")
	var v := e2.view_for(2)
	check_eq(v["next_player_id"], 1, "view exposes next player")
	check_eq(v["direction"], -1, "view exposes direction")

func _test_nope_window_privacy() -> void:
	# Window opens with identical fixed duration whether or not anyone
	# holds a Nope, and never resolves before it expires.
	for holder in [true, false]:
		var hands := {0: [["skip"]], 1: [["attack"]], 2: [["shuffle"]]}
		if holder:
			hands[1] = [["nope"]]
		var e := rig(3, hands, [["skip"]],
			{"pending_window_ms": 4000})
		var r := e.play_card(0, card_id(e, 0, "skip"))
		check(r["ok"], "play opens window holder=%s" % holder)
		check(e.pending_open(), "window open holder=%s" % holder)
		var p: Dictionary = e.state.pending
		check_eq(int(p["expires_at_ms"]) - int(p["started_at_ms"]), 4000,
			"fixed 4s window holder=%s" % holder)
		e.advance_time(3999)
		check(e.pending_open(), "no early close holder=%s" % holder)
		e.advance_time(1)
		check(not e.pending_open(), "resolves at expiry holder=%s" % holder)
	# Public view during window must not reveal other hands / Nope holders.
	var e2 := rig(3, {0: [["skip"]], 1: [["nope"]], 2: [["attack"]]},
		[["skip"]], {"pending_window_ms": 4000})
	e2.play_card(0, card_id(e2, 0, "skip"))
	var view := e2.view_for(2)
	for pv in view["players"]:
		if int(pv["id"]) != 2:
			check(not pv.has("hand") or pv["hand"].is_empty(),
				"other hand hidden pid=%s" % pv["id"])
	check(not view["pending"].has("nope_holders"), "pending names no holders")

func _test_favor_target_choice() -> void:
	var e := rig(4, {0: [["favor"]], 1: [["skip"]], 2: [["attack"]],
		3: [["shuffle"]]}, [["skip"]], {"pending_window_ms": 4000})
	e.play_card(0, card_id(e, 0, "favor"))
	e.resolve_pending_now()
	check_eq(e.state.stage, EKGameState.STAGE_CHOOSE_FAVOR_TARGET,
		"favor opens target choice in 4p")
	var targets: Array = []
	for m in e.legal_moves(0):
		if String(m.get("type", "")) == "choose_target":
			targets.append(int(m["target_id"]))
	targets.sort()
	check_eq(targets, [1, 2, 3], "favor offers all alive targets")
	check(e.choose_target(0, 2)["ok"], "choose favor target 2")
	check_eq(e.state.stage, EKGameState.STAGE_CHOOSE_CARD_TO_GIVE,
		"chosen target must give")
	check_eq(e.state.stage_player_id, 2, "giver is chosen target")
	check_eq(int(e.state.stage_data.get("requester_id", -1)), 0, "requester kept")

func _test_cat_target_choice() -> void:
	var e := rig(3, {0: [["cat_card", 1], ["cat_card", 1]],
		1: [["skip"], ["attack"]], 2: [["shuffle"], ["favor"]]},
		[["skip"]], {"pending_window_ms": 4000})
	var ids: Array = []
	for c in e.state.player_by_id(0).hand:
		ids.append(c.id)
	var r := e.play_cat_pair(0, ids[0], ids[1])
	check(r["ok"], "cat pair plays")
	e.resolve_pending_now()
	check_eq(e.state.stage, EKGameState.STAGE_CHOOSE_STEAL_TARGET,
		"cat pair opens target choice in 3p")
	var before := e.state.player_by_id(2).hand_size()
	check(e.choose_target(0, 2)["ok"], "choose steal target 2")
	check_eq(e.state.player_by_id(2).hand_size(), before - 1, "stole from chosen")
	check_eq(e.state.player_by_id(1).hand_size(), 2, "other target untouched")
