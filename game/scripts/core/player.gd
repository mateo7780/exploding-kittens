class_name EKPlayer
extends RefCounted
## A player and their hand. Pure data + hand queries; rules live in the
## validator/engine.

var id: int = -1
var display_name: String = ""
var hand: Array = [] # Array[EKCard]
var is_alive: bool = true


func _init(p_id: int = -1, p_name: String = "") -> void:
	id = p_id
	display_name = p_name if p_name != "" else "Player %d" % (p_id + 1)


func hand_size() -> int:
	return hand.size()


func has_card(card_name: String) -> bool:
	return count_of(card_name) > 0


func count_of(card_name: String) -> int:
	var n := 0
	for c in hand:
		if c.card_name == card_name:
			n += 1
	return n


func find_card(card_id: int) -> EKCard:
	for c in hand:
		if c.id == card_id:
			return c
	return null


func find_first(card_name: String) -> EKCard:
	for c in hand:
		if c.card_name == card_name:
			return c
	return null


## Removes and returns the card, or null if not held.
func remove_card(card_id: int) -> EKCard:
	for i in hand.size():
		if hand[i].id == card_id:
			var c: EKCard = hand[i]
			hand.remove_at(i)
			return c
	return null


func add_card(card: EKCard) -> void:
	hand.append(card)


## Cat variants of which this player holds at least a pair.
func cat_pair_variants() -> Array:
	var counts := {}
	for c in hand:
		if c.is_cat():
			counts[c.variant] = int(counts.get(c.variant, 0)) + 1
	var out: Array = []
	for v in counts.keys():
		if int(counts[v]) >= 2:
			out.append(int(v))
	out.sort()
	return out


## First two held cat cards of a variant (the pair that would be played).
func cat_pair(variant: int) -> Array:
	var out: Array = []
	for c in hand:
		if c.is_cat() and c.variant == variant:
			out.append(c)
			if out.size() == 2:
				break
	return out


## Hand sorted for display, source order (kitten first, defuse last).
func sorted_hand() -> Array:
	var out := hand.duplicate()
	out.sort_custom(func(a: EKCard, b: EKCard) -> bool:
		if a.sort_order() != b.sort_order():
			return a.sort_order() < b.sort_order()
		if a.card_name != b.card_name:
			return a.card_name < b.card_name
		return a.variant < b.variant)
	return out


func to_dict() -> Dictionary:
	var cards: Array = []
	for c in hand:
		cards.append(c.to_dict())
	return {"id": id, "display_name": display_name, "is_alive": is_alive, "hand": cards}
