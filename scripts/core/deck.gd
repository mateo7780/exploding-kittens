class_name EKDeck
extends RefCounted
## Deck construction, exactly per source OriginalDeck, with one documented
## deviation: cat cards are 5 variants x 4 copies (source bug dealt
## 4 variants x 5, so variant 4 never appeared). Total stays 20, base deck
## stays 45. Nope stays x4 as in the source deck.

## Base-deck composition: name -> [count, variant_count].
## Variants cycle 0..variant_count-1 (for cat_card that is 5 variants x 4).
const BASE_COMPOSITION := {
	EKCard.ATTACK: [4, 4],
	EKCard.SKIP: [4, 4],
	EKCard.SHUFFLE: [4, 4],
	EKCard.FAVOR: [4, 4],
	EKCard.NOPE: [4, 4],
	EKCard.SEE_THE_FUTURE: [5, 5],
	EKCard.CAT_CARD: [20, 5],
}

const BASE_DECK_SIZE := 45
const STARTING_HAND_FROM_DECK := 7
const DEFUSE_VARIANTS := 6
const KITTEN_VARIANTS := 4


static func extra_defuse_count(player_count: int) -> int:
	return mini(6 - player_count, 2)


static func kitten_count(player_count: int) -> int:
	return player_count - 1


## Builds the 45-card base deck. Returns {"cards": Array, "next_id": int}.
static func build_base_deck(first_id: int) -> Dictionary:
	var cards: Array = []
	var next_id := first_id
	for card_name in BASE_COMPOSITION.keys():
		var spec: Array = BASE_COMPOSITION[card_name]
		var count := int(spec[0])
		var variant_count := int(spec[1])
		for i in count:
			cards.append(EKCard.new(next_id, card_name, i % variant_count))
			next_id += 1
	return {"cards": cards, "next_id": next_id}


static func build_defuses(first_id: int, count: int, variant_offset: int = 0) -> Dictionary:
	var cards: Array = []
	var next_id := first_id
	for i in count:
		cards.append(EKCard.new(next_id, EKCard.DEFUSE, (variant_offset + i) % DEFUSE_VARIANTS))
		next_id += 1
	return {"cards": cards, "next_id": next_id}


static func build_kittens(first_id: int, count: int) -> Dictionary:
	var cards: Array = []
	var next_id := first_id
	for i in count:
		cards.append(EKCard.new(next_id, EKCard.EXPLODING_KITTEN, i % KITTEN_VARIANTS))
		next_id += 1
	return {"cards": cards, "next_id": next_id}


## In-place Fisher-Yates with the game's seeded RNG (deterministic in tests).
static func shuffle_cards(cards: Array, rng: RandomNumberGenerator) -> void:
	for i in range(cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = cards[i]
		cards[i] = cards[j]
		cards[j] = tmp
