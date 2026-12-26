class_name EKAI
extends RefCounted
## Bot AI for Exploding Cats (stage 4). Three difficulties, no cheating:
## decisions use only engine.view_for(player_id) (own hand, public discard,
## hand sizes, pending play, own See-the-Future peek) plus
## engine.legal_moves(player_id). Hidden hands / draw-pile order are never
## read. The only memory kept between calls is what the bot itself legally
## saw: its own peeked top cards (invalidated by draws, shuffles and other
## players' defuse inserts) and the kitten position it chose on its own
## defuse.
##
## API used by the UI:
##   EKAI.choose_action(engine, player_id, difficulty) -> Dictionary
##     A legal action Dictionary (apply it with engine.apply_action), or {}
##     when this player has nothing to do right now (not their turn, game
##     over, or a Nope window they choose not to Nope — the caller then
##     advances the engine clock). During a Nope window it returns the
##     play_nope action iff should_nope() is true.
##   EKAI.should_nope(engine, player_id, difficulty) -> bool
##     Poll every alive bot during the pending window; if one Nopes, poll
##     again (Nope-on-Nope). Repeated polls of the same pending state return
##     the same answer.
## difficulty: "easy" / "medium" / "hard" or 0 / 1 / 2 (both supported).
## An optional 4th argument rng_seed mixes extra entropy into tie-breaking;
## with the default 0 decisions are deterministic for a given game state
## (hence deterministic given the engine seed).

const DIFF_EASY := 0
const DIFF_MEDIUM := 1
const DIFF_HARD := 2

# Per-(engine, player) legal memory: peeked top cards etc. See _update_memory.
static var _memory: Dictionary = {}


static func normalize_difficulty(difficulty) -> int:
	if difficulty is int or difficulty is float:
		return clampi(int(difficulty), DIFF_EASY, DIFF_HARD)
	match String(difficulty).to_lower():
		"easy", "0":
			return DIFF_EASY
		"hard", "2":
			return DIFF_HARD
		_:
			return DIFF_MEDIUM


static func choose_action(engine, player_id: int, difficulty, rng_seed: int = 0) -> Dictionary:
	var ctx := _context(engine, player_id, difficulty, rng_seed)
	if ctx.is_empty() or ctx["moves"].is_empty():
		return {}
	var moves: Array = ctx["moves"]
	var first_type := String(moves[0].get("type", ""))
	if first_type == "play_nope":
		return moves[0] if should_nope(engine, player_id, difficulty, rng_seed) else {}
	if first_type == "close_future":
		return moves[0]
	if first_type == "choose_target":
		return _choose_target(ctx)
	if first_type == "give_card":
		return _choose_give(ctx)
	if first_type == "defuse":
		return _choose_defuse(ctx)
	if first_type == "defuse_timeout":
		return {} # v1.21: no Defuse — timer runs out, then explode
	# Main turn: play_card / play_cat_pair / draw_card.
	if ctx["diff"] == DIFF_EASY:
		return _easy_main(ctx)
	return _scored_main(ctx)


static func should_nope(engine, player_id: int, difficulty, rng_seed: int = 0) -> bool:
	var ctx := _context(engine, player_id, difficulty, rng_seed)
	if ctx.is_empty():
		return false
	var can := false
	for m in ctx["moves"]:
		if String(m.get("type", "")) == "play_nope":
			can = true
	if not can:
		return false
	# Same pending state -> same answer (UI may poll every frame).
	var pending: Dictionary = ctx["pending"]
	var cache_key := "%d|%d|%d|%d|%s" % [int(pending.get("card_id", -1)),
		int(pending.get("nope_count", 0)), int(pending.get("started_at_ms", 0)),
		ctx["diff"], str(bool(pending.get("is_noped", false)))]
	var mem: Dictionary = ctx["mem"]
	if String(mem.get("nope_cache_key", "")) == cache_key:
		return bool(mem.get("nope_cache_value", false))
	var decision := _decide_nope(ctx)
	mem["nope_cache_key"] = cache_key
	mem["nope_cache_value"] = decision
	return decision


# ------------------------------------------------------------------- context

## Builds everything a decision may legally use. {} if engine is unusable.
static func _context(engine, player_id: int, difficulty, rng_seed: int) -> Dictionary:
	if engine == null or engine.state == null:
		return {}
	var view: Dictionary = engine.view_for(player_id)
	var moves: Array = engine.legal_moves(player_id)
	var diff := normalize_difficulty(difficulty)
	var mem := _update_memory(engine, player_id, view)

	var hand: Array = []
	var counts := {}
	var cat_counts := {}
	var name_by_id := {}
	var by_id := {}
	var alive_count := 0
	for pv in view["players"]:
		by_id[int(pv["id"])] = pv
		if bool(pv["is_alive"]):
			alive_count += 1
		if int(pv["id"]) == player_id:
			hand = pv.get("hand", [])
	for c in hand:
		var nm := String(c["name"])
		counts[nm] = int(counts.get(nm, 0)) + 1
		name_by_id[int(c["id"])] = nm
		if nm == EKCard.CAT_CARD:
			var v := int(c["variant"])
			cat_counts[v] = int(cat_counts.get(v, 0)) + 1

	var discard_counts := {}
	for c in view["discard_pile"]:
		var nm := String(c["name"])
		discard_counts[nm] = int(discard_counts.get(nm, 0)) + 1

	# Kittens still in the draw pile, from public information only: total is
	# player_count-1; subtract discarded kittens (eliminations) and any
	# kitten publicly held right now (own hand / exposed during a defuse).
	var player_count: int = view["players"].size()
	var kittens_pile := player_count - 1 - int(discard_counts.get(EKCard.EXPLODING_KITTEN, 0))
	kittens_pile -= int(counts.get(EKCard.EXPLODING_KITTEN, 0))
	for pv in view["players"]:
		if int(pv["id"]) != player_id:
			kittens_pile -= pv.get("exposed_cards", []).size()
	kittens_pile = maxi(0, kittens_pile)

	var pile := int(view["draw_pile_size"])
	var known: Array = mem.get("known", [])
	var known_kittens := 0
	var known_slots := 0
	for i in mini(known.size(), pile):
		if String(known[i]) != "":
			known_slots += 1
			if String(known[i]) == EKCard.EXPLODING_KITTEN:
				known_kittens += 1

	var ctx := {
		"view": view, "moves": moves, "diff": diff, "mem": mem,
		"player_id": player_id, "hand": hand, "counts": counts,
		"cat_counts": cat_counts, "name_by_id": name_by_id, "by_id": by_id,
		"alive_count": alive_count, "player_count": player_count,
		"current_id": int(view["current_player_id"]),
		"owed": int(view["owed_turns"]), "pile": pile,
		"discard_counts": discard_counts, "kittens_pile": kittens_pile,
		"known": known, "known_kittens": known_kittens,
		"known_slots": known_slots,
		"stage": String(view["stage"]), "pending": view["pending"],
		"turn_number": int(view["turn_number"]),
		"defuse_count": int(counts.get(EKCard.DEFUSE, 0)),
		"nope_count": int(counts.get(EKCard.NOPE, 0)),
		"escape_count": int(counts.get(EKCard.SKIP, 0)) + int(counts.get(EKCard.ATTACK, 0)),
	}
	ctx["p_avg"] = float(kittens_pile) / float(maxi(1, pile))
	ctx["rng"] = _make_rng(ctx, rng_seed)
	return ctx


static func _make_rng(ctx: Dictionary, rng_seed: int) -> RandomNumberGenerator:
	# Deterministic per game state: repeated calls on the same state agree,
	# different states (and engine seeds, via the cards dealt) diverge.
	var ids: Array = []
	for c in ctx["hand"]:
		ids.append(int(c["id"]))
	var key := "%d|%d|%d|%d|%d|%d|%s|%d|%d|%d" % [ctx["player_id"],
		ctx["turn_number"], ctx["pile"], ctx["view"]["discard_pile"].size(),
		ctx["owed"], ctx["diff"], str(ids), rng_seed,
		int(ctx["pending"].get("card_id", -1)),
		int(ctx["pending"].get("nope_count", 0))]
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	return rng


## Maintains the bot's legal memory of the top of the pile.
## known[i] = card name at pile index i, "" = unknown. Set from the bot's
## own See-the-Future view; shifted by draws; cleared by any shuffle or
## another player's defuse insert (position secret). The bot's own defuse
## insert is remembered exactly (it chose the index).
static func _update_memory(engine, player_id: int, view: Dictionary) -> Dictionary:
	var key := "%d:%d" % [engine.get_instance_id(), player_id]
	if _memory.size() > 128 and not _memory.has(key):
		_memory.clear()
	var mem: Dictionary = _memory.get(key, {})
	var pile := int(view["draw_pile_size"])
	var discard: Array = view["discard_pile"]
	var turn := int(view["turn_number"])
	# New game on a reused engine: forget everything.
	if mem.is_empty() or turn < int(mem.get("turn", 0)) \
			or discard.size() < int(mem.get("discard_size", 0)):
		mem = {"known": [], "pile": pile, "discard_size": discard.size(),
			"turn": turn, "own_insert": -1}
		_memory[key] = mem
		return mem

	if view.has("future_cards"):
		var known: Array = []
		for c in view["future_cards"]:
			known.append(String(c["name"]))
		mem["known"] = known
	else:
		var known: Array = mem.get("known", [])
		var invalidated := false
		var own_insert := int(mem.get("own_insert", -1))
		for i in range(int(mem.get("discard_size", 0)), discard.size()):
			var nm := String(discard[i]["name"])
			if nm == EKCard.SHUFFLE:
				invalidated = true # conservative even if it was Noped
			elif nm == EKCard.DEFUSE:
				if own_insert >= 0:
					known = _insert_known(known, own_insert)
					own_insert = -1
				else:
					invalidated = true # secret insert by someone else
		mem["own_insert"] = own_insert
		var delta := int(mem.get("pile", pile)) - pile
		if invalidated or delta < 0:
			known = []
		elif delta > 0:
			# Cards drawn from the top since we last looked.
			known = known.slice(mini(delta, known.size()))
		mem["known"] = known
	mem["pile"] = pile
	mem["discard_size"] = discard.size()
	mem["turn"] = turn
	_memory[key] = mem
	return mem


static func _insert_known(known: Array, index: int) -> Array:
	var out: Array = []
	var last := maxi(index, known.size())
	for pos in last + 1:
		if pos < index:
			out.append(String(known[pos]) if pos < known.size() else "")
		elif pos == index:
			out.append(EKCard.EXPLODING_KITTEN)
		else:
			out.append(String(known[pos - 1]) if pos - 1 < known.size() else "")
	while not out.is_empty() and String(out[out.size() - 1]) == "":
		out.pop_back()
	return out


static func _known_at(ctx: Dictionary, index: int) -> String:
	var known: Array = ctx["known"]
	return String(known[index]) if index < known.size() else ""


## Probability pile[index] is a kitten, given peek memory + public counts.
static func _p_kitten_at(ctx: Dictionary, index: int) -> float:
	if index >= ctx["pile"]:
		return 0.0
	var known := _known_at(ctx, index)
	if known == EKCard.EXPLODING_KITTEN:
		return 1.0
	if known != "":
		return 0.0
	var unknown_kittens: int = maxi(0, ctx["kittens_pile"] - ctx["known_kittens"])
	var unknown_slots: int = maxi(1, ctx["pile"] - ctx["known_slots"])
	return clampf(float(unknown_kittens) / float(unknown_slots), 0.0, 1.0)


## Next alive player after `from_id` in play order (public information).
static func _next_alive(ctx: Dictionary, from_id: int) -> int:
	var order: Array = ctx["view"]["play_order"]
	var pos := order.find(from_id)
	if pos < 0:
		return -1
	for step in range(1, order.size() + 1):
		var pid := int(order[(pos + step) % order.size()])
		if pid != from_id and bool(ctx["by_id"][pid]["is_alive"]):
			return pid
	return -1


static func _hand_size(ctx: Dictionary, player_id: int) -> int:
	return int(ctx["by_id"].get(player_id, {}).get("hand_size", 0))


# ---------------------------------------------------------------- card values

## Rough strategic value of holding a card (used for give/steal estimates).
static func _card_value(card_name: String) -> float:
	match card_name:
		EKCard.DEFUSE: return 120.0
		EKCard.NOPE: return 55.0
		EKCard.ATTACK: return 42.0
		EKCard.SKIP: return 38.0
		EKCard.FAVOR: return 30.0
		EKCard.SEE_THE_FUTURE: return 24.0
		EKCard.SHUFFLE: return 20.0
		EKCard.CAT_CARD: return 14.0
		_: return 0.0


## Value of one specific card in hand, accounting for pairs/duplicates:
## breaking a cat pair costs extra, a spare copy costs less.
static func _marginal_value(ctx: Dictionary, card: Dictionary) -> float:
	var nm := String(card["name"])
	var value := _card_value(nm)
	var count := int(ctx["counts"].get(nm, 1))
	if nm == EKCard.CAT_CARD:
		var same := int(ctx["cat_counts"].get(int(card["variant"]), 1))
		if same == 2:
			value = 30.0 # half of a working pair
		elif same >= 3:
			value = 11.0 # spare
	elif count >= 3:
		value *= 0.6
	elif count == 2:
		value *= 0.78
	if nm == EKCard.DEFUSE and count >= 2:
		value = 82.0
	# Escape cards are worth more when the pile is dangerous.
	if (nm == EKCard.SKIP or nm == EKCard.ATTACK) and ctx["p_avg"] > 0.15:
		value += 12.0
	return value


## Opportunity cost of spending a card now instead of saving it.
static func _saved_value(ctx: Dictionary, card_name: String) -> float:
	var base: float = float({
		EKCard.ATTACK: 38.0, EKCard.SKIP: 30.0, EKCard.FAVOR: 21.0,
		EKCard.SEE_THE_FUTURE: 18.0, EKCard.SHUFFLE: 16.0,
	}.get(card_name, 20.0))
	if int(ctx["counts"].get(card_name, 1)) >= 2:
		base *= 0.75
	if ctx["alive_count"] == 2 and ctx["pile"] <= 10 \
			and (card_name == EKCard.ATTACK or card_name == EKCard.SKIP):
		base += 8.0 # endgame timing matters
	if ctx["diff"] == DIFF_MEDIUM:
		base *= 0.88 # medium spends a little more freely
	return float(base)


## What drawing a kitten costs me right now: death, or a Defuse.
static func _loss_if_kitten(ctx: Dictionary) -> float:
	if ctx["defuse_count"] >= 2:
		return 65.0
	if ctx["defuse_count"] == 1:
		return 95.0
	return 320.0 if ctx["alive_count"] == 2 else 260.0


static func _draw_gain(ctx: Dictionary) -> float:
	var gain := 11.0 # an average drawn card
	var top := _known_at(ctx, 0)
	if top != "" and top != EKCard.EXPLODING_KITTEN:
		gain += _card_value(top) * 0.35 # known good card on top
	return gain


## Expected value of the best target for favor (is_favor) or cat-pair steal,
## plus who it is. Medium simply targets the biggest hand (task heuristic);
## hard weighs forced-card value (small hands), leader depletion and
## weakening the next player.
static func _best_target(ctx: Dictionary, is_favor: bool) -> Dictionary:
	var best := {"target_id": -1, "gain": 0.0, "score": -1e9}
	var next_id := _next_alive(ctx, ctx["player_id"])
	for pv in ctx["view"]["players"]:
		var pid := int(pv["id"])
		if pid == ctx["player_id"] or not bool(pv["is_alive"]):
			continue
		var hs := int(pv["hand_size"])
		if hs <= 0:
			continue
		var gain: float
		var score: float
		if is_favor:
			# Target chooses what to give: small hand = forced good card.
			gain = 30.0 if hs == 1 else (20.0 if hs == 2 else 13.0)
		else:
			# Random steal: small hand = high chance of Defuse/Nope.
			gain = 38.0 if hs == 1 else (32.0 if hs == 2 else 24.0)
		if ctx["diff"] == DIFF_MEDIUM:
			score = float(hs) * 10.0 + (3.0 if pid == next_id else 0.0)
		else:
			score = gain + float(hs) * 1.1 + (4.0 if pid == next_id else 0.0)
		if score > best["score"]:
			best = {"target_id": pid, "gain": gain, "score": score}
	return best


# ------------------------------------------------------------------ main turn

## Medium/hard: score every legal main-turn move, take the best (medium adds
## noise, hard is near-deterministic). Non-turn-ending plays (favor, cat
## pair, see-the-future) are scored as net gain + value of the best
## continuation, so a profitable steal is played before escaping/drawing.
static func _scored_main(ctx: Dictionary) -> Dictionary:
	var rng: RandomNumberGenerator = ctx["rng"]
	var p0 := _p_kitten_at(ctx, 0)
	var loss := _loss_if_kitten(ctx)
	var draw_score := _draw_gain(ctx) - p0 * loss
	if ctx["pile"] == 0:
		draw_score = -1000.0 # empty-pile draw eliminates (source guard)
	if ctx["diff"] == DIFF_HARD:
		draw_score += _draw_sequence_adjustment(ctx, loss)

	var scores := {} # move index -> score
	var escape_best := -1e9
	var by_name := {}
	for i in ctx["moves"].size():
		var m: Dictionary = ctx["moves"][i]
		if String(m["type"]) == "play_card":
			by_name[ctx["name_by_id"].get(int(m["card_id"]), "")] = i
	if by_name.has(EKCard.SKIP):
		scores[by_name[EKCard.SKIP]] = _skip_score(ctx, p0, loss)
		escape_best = maxf(escape_best, scores[by_name[EKCard.SKIP]])
	if by_name.has(EKCard.ATTACK):
		scores[by_name[EKCard.ATTACK]] = _attack_score(ctx)
		escape_best = maxf(escape_best, scores[by_name[EKCard.ATTACK]])
	if by_name.has(EKCard.SHUFFLE):
		scores[by_name[EKCard.SHUFFLE]] = _shuffle_score(ctx, loss)
		escape_best = maxf(escape_best, scores[by_name[EKCard.SHUFFLE]])
	var continuation := maxf(draw_score, escape_best)

	for i in ctx["moves"].size():
		var m: Dictionary = ctx["moves"][i]
		match String(m["type"]):
			"draw_card":
				scores[i] = draw_score
			"play_cat_pair":
				scores[i] = continuation + _cat_pair_net(ctx, m)
			"play_card":
				var nm := String(ctx["name_by_id"].get(int(m["card_id"]), ""))
				if nm == EKCard.FAVOR:
					scores[i] = continuation + _favor_net(ctx)
				elif nm == EKCard.SEE_THE_FUTURE:
					scores[i] = _see_future_score(ctx, p0, draw_score,
						escape_best, continuation)
				elif not scores.has(i):
					scores[i] = continuation - _saved_value(ctx, nm)

	var noise := 7.0 if ctx["diff"] == DIFF_MEDIUM else 0.75
	var best_i := -1
	var best_score := -1e18
	for i in scores.keys():
		var s := float(scores[i]) + rng.randf_range(-noise, noise)
		if s > best_score:
			best_score = s
			best_i = int(i)
	return ctx["moves"][best_i]


## Hard only: known cards beyond the top change the value of drawing now —
## passing a known kitten to the next player is good; drawing safe cards
## while a known kitten waits inside my own owed turns is not free.
static func _draw_sequence_adjustment(ctx: Dictionary, loss: float) -> float:
	var owed: int = ctx["owed"]
	var adj := 0.0
	if _known_at(ctx, owed) == EKCard.EXPLODING_KITTEN:
		adj += 42.0 # after my owed draws, next player faces the kitten
	for pos in range(1, owed):
		if _known_at(ctx, pos) == EKCard.EXPLODING_KITTEN:
			# Still my problem next owed turn; an escape card then helps.
			adj -= loss * (0.35 if ctx["escape_count"] > 0 else 0.75)
	return adj


static func _skip_score(ctx: Dictionary, p0: float, loss: float) -> float:
	var score := -_saved_value(ctx, EKCard.SKIP)
	if ctx["owed"] > 1:
		# Skip closes one owed turn; the same top card still faces me.
		score -= p0 * loss * 0.8
	elif _known_at(ctx, 0) == EKCard.EXPLODING_KITTEN:
		score += 34.0 # kitten passes to the next player
		if ctx["diff"] == DIFF_HARD:
			var next_id := _next_alive(ctx, ctx["player_id"])
			if _hand_size(ctx, next_id) <= 3:
				score += 14.0 # few cards: likely no escape/defuse
			elif _hand_size(ctx, next_id) >= 8:
				score -= 8.0
	return score


static func _attack_score(ctx: Dictionary) -> float:
	var victim := _next_alive(ctx, ctx["player_id"])
	var victim_owed := mini(8, int(ctx["owed"]) + 2)
	var harm := minf(130.0, float(victim_owed) * ctx["p_avg"] * 48.0)
	for pos in victim_owed:
		if _known_at(ctx, pos) == EKCard.EXPLODING_KITTEN:
			harm += 65.0 if pos == 0 else 38.0
			break
	if ctx["diff"] == DIFF_HARD:
		var hs := _hand_size(ctx, victim)
		if hs <= 3:
			harm *= 1.25
		elif hs >= 8:
			harm *= 0.8
		if ctx["alive_count"] == 2:
			harm *= 1.15 # zero-sum endgame
	return harm - _saved_value(ctx, EKCard.ATTACK)


static func _shuffle_score(ctx: Dictionary, loss: float) -> float:
	if ctx["pile"] <= 1:
		return -80.0
	# Shuffle, then draw from a pile with average kitten probability.
	var score: float = _draw_gain(ctx) - float(ctx["p_avg"]) * loss \
		- _saved_value(ctx, EKCard.SHUFFLE)
	if ctx["diff"] == DIFF_HARD and ctx["escape_count"] > 0:
		score += 4.0 # after shuffling I may still escape instead of drawing
	return score


static func _favor_net(ctx: Dictionary) -> float:
	var target := _best_target(ctx, true)
	var gain := float(target["gain"])
	var net := gain * 1.6 - _saved_value(ctx, EKCard.FAVOR) # gain + deny
	if ctx["hand"].size() <= 3:
		net += 8.0 # need cards / a Defuse
	if ctx["defuse_count"] == 0 and ctx["p_avg"] > 0.12:
		net += 6.0 # fishing for a Defuse before a risky draw
	if ctx["diff"] == DIFF_HARD and ctx["alive_count"] > 2:
		net *= 0.9 # someone may Nope it
	return net


static func _cat_pair_net(ctx: Dictionary, move: Dictionary) -> float:
	var target := _best_target(ctx, false)
	var gain := float(target["gain"])
	# Saving the pair is valuable early; spend it in the endgame, with a
	# spare pair, or when fishing for a Defuse.
	var pair_cost := 42.0
	if ctx["alive_count"] == 2 or ctx["pile"] <= 8:
		pair_cost = 30.0
	var variant := int(move.get("variant", -1))
	if int(ctx["cat_counts"].get(variant, 0)) >= 3:
		pair_cost -= 10.0
	var net := gain * 1.7 - pair_cost # steal + deny - pair
	if ctx["defuse_count"] == 0 and ctx["p_avg"] > 0.12:
		net += 8.0
	if ctx["hand"].size() <= 3:
		net += 5.0
	if ctx["diff"] == DIFF_HARD and ctx["alive_count"] > 2:
		net *= 0.9
	return net


static func _see_future_score(ctx: Dictionary, p0: float, draw_score: float,
		escape_best: float, continuation: float) -> float:
	# Already know the top 3: peeking again is a waste.
	if _known_at(ctx, 0) != "" and _known_at(ctx, 1) != "" \
			and _known_at(ctx, 2) != "":
		return continuation - _saved_value(ctx, EKCard.SEE_THE_FUTURE)
	if ctx["diff"] == DIFF_MEDIUM:
		# Heuristic: peek when the pile is small or risky, then act on it.
		var urge := 0.0
		if ctx["pile"] <= 12:
			urge += 10.0
		if p0 >= 0.12:
			urge += 12.0
		if ctx["owed"] > 1:
			urge += 5.0
		return continuation + urge - _saved_value(ctx, EKCard.SEE_THE_FUTURE)
	# Hard: value of information = expected best action after peeking.
	var if_kitten := maxf(escape_best, -_loss_if_kitten(ctx))
	var if_safe := _draw_gain(ctx)
	var expected := p0 * if_kitten + (1.0 - p0) * if_safe
	var extra := 5.0 if ctx["pile"] <= 9 else 2.0 # positions 1-2 help later
	return expected + extra - _saved_value(ctx, EKCard.SEE_THE_FUTURE)


## Easy: mostly random legal play with slight preferences and real mistakes —
## draws early into danger, wastes Shuffle/See-the-Future, sometimes ignores
## a known kitten on top.
static func _easy_main(ctx: Dictionary) -> Dictionary:
	var rng: RandomNumberGenerator = ctx["rng"]
	var moves: Array = ctx["moves"]
	var plays: Array = []
	var draw_move: Dictionary = {}
	for m in moves:
		if String(m["type"]) == "draw_card":
			draw_move = m
		else:
			plays.append(m)
	if plays.is_empty():
		return draw_move
	# Known kitten on top: usually (not always) escape.
	if _known_at(ctx, 0) == EKCard.EXPLODING_KITTEN and rng.randf() < 0.72:
		var escapes: Array = []
		for m in plays:
			var nm := String(ctx["name_by_id"].get(int(m.get("card_id", -1)), ""))
			if nm in [EKCard.SKIP, EKCard.ATTACK, EKCard.SHUFFLE]:
				escapes.append(m)
		if not escapes.is_empty():
			return escapes[rng.randi_range(0, escapes.size() - 1)]
	var roll := rng.randf()
	if roll < 0.52:
		return draw_move # often just draws, even when playing was better
	# Slight preference for favor / see-the-future / cat pair over escapes.
	var weighted: Array = []
	for m in plays:
		var nm := String(ctx["name_by_id"].get(int(m.get("card_id", -1)), ""))
		var w := 2 if nm in [EKCard.FAVOR, EKCard.SEE_THE_FUTURE] \
			or String(m["type"]) == "play_cat_pair" else 1
		for i in w:
			weighted.append(m)
	return weighted[rng.randi_range(0, weighted.size() - 1)]


# ------------------------------------------------------------- stage choices

static func _choose_target(ctx: Dictionary) -> Dictionary:
	var moves: Array = ctx["moves"]
	if ctx["diff"] == DIFF_EASY:
		return moves[ctx["rng"].randi_range(0, moves.size() - 1)]
	var is_favor: bool = ctx["stage"] == EKGameState.STAGE_CHOOSE_FAVOR_TARGET
	var wanted := int(_best_target(ctx, is_favor)["target_id"])
	for m in moves:
		if int(m["target_id"]) == wanted:
			return m
	return moves[0]


## Favor give: hand over the least valuable card (easy sometimes fumbles).
static func _choose_give(ctx: Dictionary) -> Dictionary:
	var moves: Array = ctx["moves"]
	var rng: RandomNumberGenerator = ctx["rng"]
	if ctx["diff"] == DIFF_EASY and rng.randf() < 0.45:
		return moves[rng.randi_range(0, moves.size() - 1)]
	var by_card_id := {}
	for c in ctx["hand"]:
		by_card_id[int(c["id"])] = c
	var noise := 5.0 if ctx["diff"] == DIFF_MEDIUM else 0.5
	var best: Dictionary = moves[0]
	var best_value := 1e18
	for m in moves:
		var card: Dictionary = by_card_id.get(int(m["card_id"]), {})
		var value := _marginal_value(ctx, card) + rng.randf_range(0.0, noise)
		if value < best_value:
			best_value = value
			best = m
	return best


## Defuse insert index. Who draws pile[i] next, assuming one draw per turn:
## I still owe (owed-1) draws after defusing, then play cycles through the
## alive players. Never feed the kitten back to myself if avoidable.
static func _choose_defuse(ctx: Dictionary) -> Dictionary:
	var moves: Array = ctx["moves"] # one per index 0..pile
	var rng: RandomNumberGenerator = ctx["rng"]
	var pile: int = ctx["pile"]
	var index := 0
	if ctx["diff"] == DIFF_EASY:
		index = rng.randi_range(0, mini(pile, 6)) if rng.randf() < 0.6 \
			else rng.randi_range(0, pile)
	elif ctx["diff"] == DIFF_MEDIUM:
		index = _medium_insert(ctx)
	else:
		index = _hard_insert(ctx)
	index = clampi(index, 0, pile)
	# Remember where I put it (legal: I chose it). Applied to peek memory
	# when the defuse card lands in the discard.
	ctx["mem"]["own_insert"] = index
	for m in moves:
		if int(m["insert_index"]) == index:
			return m
	return moves[0]


static func _drawer_offset(ctx: Dictionary, index: int) -> int:
	## 0 = next player draws it, alive_count-1 = it comes back to me,
	## -1 = I draw it during my remaining owed turns.
	var owed_after: int = ctx["owed"] - 1
	if index < owed_after:
		return -1
	return (index - owed_after) % maxi(1, ctx["alive_count"])


static func _medium_insert(ctx: Dictionary) -> int:
	var rng: RandomNumberGenerator = ctx["rng"]
	var pile: int = ctx["pile"]
	var owed_after: int = ctx["owed"] - 1
	var index: int
	if ctx["alive_count"] == 2:
		# On top for the opponent, or deep enough to survive the cycle.
		index = 0 if rng.randf() < 0.45 else rng.randi_range(2, maxi(2, mini(pile, 5)))
		index += owed_after
	else:
		# A couple of cards deep: not the obvious top, still hits someone soon.
		index = owed_after + rng.randi_range(1, maxi(1, ctx["alive_count"] - 1))
	index = clampi(index, 0, pile)
	# Nudge off a spot that feeds it back to me.
	var guard := 0
	while _drawer_offset(ctx, index) == ctx["alive_count"] - 1 and guard < pile + 1:
		index = (index + 1) % (pile + 1)
		guard += 1
	return index


static func _hard_insert(ctx: Dictionary) -> int:
	var rng: RandomNumberGenerator = ctx["rng"]
	var pile: int = ctx["pile"]
	var next_id := _next_alive(ctx, ctx["player_id"])
	var next_hand := _hand_size(ctx, next_id)
	var best_index := 0
	var best_score := -1e18
	for index in pile + 1:
		var offset := _drawer_offset(ctx, index)
		var score := 0.0
		if offset == -1 or offset == ctx["alive_count"] - 1:
			# It comes back to me (I know, so I can escape then — still bad).
			score -= 75.0 if ctx["defuse_count"] >= 2 else 140.0
		elif offset == 0:
			score += 72.0 # next player draws it
		else:
			score += 46.0 # another opponent draws it
		score -= float(index) * 2.2 # depth: shuffles/peeks may spoil it
		if index == ctx["owed"] - 1 and offset == 0:
			# Immediately on top: predictable. Great vs a small hand,
			# likely escaped/shuffled by a big hand.
			if next_hand <= 3:
				score += 16.0
			elif next_hand >= 7:
				score -= 26.0
		if index == ctx["owed"] and offset != -1:
			score += 10.0 # one safe card first: sneaky
		if _known_at(ctx, index) == EKCard.EXPLODING_KITTEN:
			score -= 18.0 # don't stack it on a kitten already waiting there
		if ctx["alive_count"] == 2 and pile <= 4:
			score -= float(index) * 2.0 # endgame: sooner is deadlier
		score += rng.randf_range(0.0, 1.5)
		if score > best_score:
			best_score = score
			best_index = index
	return best_index


# ---------------------------------------------------------------------- Nope

## Value to me of the pending effect resolving (positive = good for me).
## Noping toggles the outcome, so: not-noped -> nope value is -effect;
## already noped -> nope value is +effect (restoring it).
static func _pending_effect_value(ctx: Dictionary) -> float:
	var pending: Dictionary = ctx["pending"]
	var played_by := int(pending.get("played_by", -1))
	var card_name := String(pending.get("card_name", ""))
	var mine: bool = played_by == int(ctx["player_id"])
	var loss := _loss_if_kitten(ctx)
	var known_top_kitten := _known_at(ctx, 0) == EKCard.EXPLODING_KITTEN
	match card_name:
		EKCard.ATTACK:
			var victim := _next_alive(ctx, played_by)
			var victim_owed := mini(8, int(ctx["owed"]) + 2)
			var harm := minf(140.0, float(victim_owed) * float(ctx["p_avg"]) * 50.0)
			if known_top_kitten:
				harm += 70.0
			if victim == ctx["player_id"]:
				return -harm * clampf(loss / 260.0, 0.35, 1.25)
			return harm * 0.75 # hurting a rival helps me
		EKCard.SKIP:
			if mine:
				return 26.0 + (55.0 if known_top_kitten else float(ctx["p_avg"]) * loss * 0.5)
			var value: float = -14.0 - float(ctx["p_avg"]) * 40.0 # they dodge a draw
			if known_top_kitten:
				# Kitten passes to whoever follows the skipper.
				value = -72.0 if _next_alive(ctx, played_by) == ctx["player_id"] else 18.0
			return value
		EKCard.FAVOR, EKCard.CAT_CARD:
			var is_favor := card_name == EKCard.FAVOR
			if mine:
				return float(_best_target(ctx, is_favor)["gain"]) * 1.6
			# Target is chosen after resolution; estimate being targeted.
			var prob := 1.0 / float(maxi(1, ctx["alive_count"] - 1))
			if ctx["diff"] == DIFF_HARD:
				var avg_hand := 0.0
				for pv in ctx["view"]["players"]:
					if bool(pv["is_alive"]) and int(pv["id"]) != played_by:
						avg_hand += float(pv["hand_size"])
				avg_hand /= float(maxi(1, ctx["alive_count"] - 1))
				if avg_hand > 0.0:
					prob = clampf(prob * float(ctx["hand"].size()) / avg_hand, 0.05, 1.0)
				if ctx["defuse_count"] > 0 and ctx["hand"].size() <= 3:
					prob = minf(1.0, prob * 1.6) # juicy target
			var my_loss: float
			if is_favor:
				my_loss = 1e9
				for c in ctx["hand"]:
					my_loss = minf(my_loss, _marginal_value(ctx, c))
				if my_loss > 1e8:
					my_loss = 0.0
			else:
				var total := 0.0
				for c in ctx["hand"]:
					total += _marginal_value(ctx, c)
				my_loss = total / float(maxi(1, ctx["hand"].size()))
			return -prob * my_loss - 9.0 # they also gain a card
		EKCard.SHUFFLE:
			if mine:
				return 30.0 if known_top_kitten else 6.0
			if known_top_kitten:
				return -58.0 # they shuffle away a kitten I know is on top
			if _known_at(ctx, 0) != "" \
					and _known_at(ctx, 1) == EKCard.EXPLODING_KITTEN \
					and _next_alive(ctx, played_by) == ctx["player_id"]:
				return 42.0 # shuffle saves me from the kitten behind the top
			return -4.0
		EKCard.SEE_THE_FUTURE:
			return 16.0 if mine else -9.0
		_:
			return 0.0


static func _decide_nope(ctx: Dictionary) -> bool:
	var rng: RandomNumberGenerator = ctx["rng"]
	var pending: Dictionary = ctx["pending"]
	var effect := _pending_effect_value(ctx)
	var toggle_value := effect if bool(pending.get("is_noped", false)) else -effect
	if ctx["diff"] == DIFF_EASY:
		# Random, wasteful Nopes included; a bit likelier when truly harmed.
		var chance := 0.26
		if toggle_value > 45.0:
			chance = 0.55
		elif toggle_value < -20.0:
			chance = 0.10
		return rng.randf() < chance
	# Cost of spending the Nope: cheaper with a spare, pricier early.
	var cost := 38.0
	if ctx["nope_count"] >= 2:
		cost = 26.0
	if ctx["alive_count"] == 2 and ctx["pile"] <= 8:
		cost -= 7.0 # use it or lose it
	if ctx["pile"] >= 20:
		cost += 6.0
	if ctx["diff"] == DIFF_MEDIUM:
		cost -= 5.0
		toggle_value += rng.randf_range(-15.0, 15.0) # sometimes, sometimes not
	else:
		toggle_value += rng.randf_range(-1.0, 1.0)
	return toggle_value > cost
