class_name EKCard
extends RefCounted
## One physical card. Identity mirrors the source model ICard{id, name, index}:
## `variant` is the artwork/variant index and, for cat cards, defines pairs.

const EXPLODING_KITTEN := "exploding_kitten"
const DEFUSE := "defuse"
const ATTACK := "attack"
const SKIP := "skip"
const FAVOR := "favor"
const SHUFFLE := "shuffle"
const SEE_THE_FUTURE := "see_the_future"
const CAT_CARD := "cat_card"
const NOPE := "nope"

const ALL_NAMES: Array[String] = [
	EXPLODING_KITTEN, ATTACK, SKIP, FAVOR, SHUFFLE,
	SEE_THE_FUTURE, CAT_CARD, NOPE, DEFUSE,
]

## Hand sort order from the source card types.
const SORT_ORDER := {
	EXPLODING_KITTEN: 0,
	ATTACK: 1,
	SKIP: 2,
	FAVOR: 3,
	SHUFFLE: 4,
	SEE_THE_FUTURE: 5,
	CAT_CARD: 6,
	NOPE: 99,
	DEFUSE: 100,
}

var id: int = -1
var card_name: String = ""
var variant: int = 0


func _init(p_id: int = -1, p_name: String = "", p_variant: int = 0) -> void:
	id = p_id
	card_name = p_name
	variant = p_variant


func is_cat() -> bool:
	return card_name == CAT_CARD


## Now-cards (only Nope) may be played out of turn during the pending window.
func is_now_card() -> bool:
	return card_name == NOPE


## Defuse and Exploding Kitten can never be played from hand (source:
## canBePlayed() == false). Cat cards need the pair action, Nope needs a
## pending window; the validator enforces those contexts.
func playable_from_hand() -> bool:
	return card_name != DEFUSE and card_name != EXPLODING_KITTEN


func sort_order() -> int:
	return int(SORT_ORDER.get(card_name, 50))


func to_dict() -> Dictionary:
	return {"id": id, "name": card_name, "variant": variant}


static func from_dict(d: Dictionary) -> EKCard:
	return EKCard.new(int(d.get("id", -1)), String(d.get("name", "")), int(d.get("variant", 0)))


func _to_string() -> String:
	return "%s#%d(v%d)" % [card_name, id, variant]
