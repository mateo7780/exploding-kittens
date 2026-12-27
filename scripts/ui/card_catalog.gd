class_name EKCardCatalog
extends RefCounted
## Persian UI labels / colours / artwork lookup for card faces.
##
## Phase 4 premium cards: one original design per card type in
## assets/cards/{name}/0.png plus back/0.png, matching the approved
## concept (emerald + antique brass frames, five approved cats).
## Printed card text is English only (title + exact rule summary in
## "desc_en"); menus/UI stay Persian ("fa"/"desc" are UI-only).
## Cat-card variants share the group artwork; the variant identity
## is the character chip EKCardView draws (English name + colour),
## so matching pairs stay readable in the hand.

const INFO := {
	"exploding_kitten": {
		"fa": "گربهٔ انفجاری", "en": "Exploding Kitten", "icon": "💥",
		"color": Color(0.85, 0.16, 0.16),
		"desc": "اگر بکشیش و «خنثی» نداشته باشی، حذف می‌شوی!",
		"desc_en": "If you draw this, show it. Defuse it or you are eliminated.",
	},
	"defuse": {
		"fa": "خنثی", "en": "Defuse", "icon": "🧯",
		"color": Color(0.16, 0.62, 0.35),
		"desc": "فقط هنگام کشیدن گربهٔ انفجاری: آن را خنثی می‌کند و گربه را مخفیانه هر جای دسته برمی‌گردانی.",
		"desc_en": "Play only when you draw an Exploding Kitten. Secretly put it back anywhere in the draw pile.",
	},
	"attack": {
		"fa": "حمله", "en": "Attack", "icon": "⚔️",
		"color": Color(0.90, 0.45, 0.10),
		"desc": "نوبتت بدون کشیدن تمام می‌شود؛ بازیکن بعدی باید ۲ نوبت بازی کند. حمله‌ها روی هم انباشته می‌شوند.",
		"desc_en": "End your turn without drawing. The next player takes 2 turns. Attacks stack.",
	},
	"skip": {
		"fa": "رد کردن", "en": "Skip", "icon": "⏭️",
		"color": Color(0.15, 0.45, 0.85),
		"desc": "نوبتت بدون کشیدن تمام می‌شود. زیر حمله، فقط ۱ نوبت از بدهی‌ات کم می‌شود.",
		"desc_en": "End 1 of your turns without drawing.",
	},
	"favor": {
		"fa": "لطف", "en": "Favor", "icon": "🙏",
		"color": Color(0.55, 0.30, 0.75),
		"desc": "یک بازیکن دیگر مجبور می‌شود یک کارت به انتخاب خودش به تو بدهد.",
		"desc_en": "Choose a player. They choose 1 card from their hand to give you.",
	},
	"shuffle": {
		"fa": "بر زدن", "en": "Shuffle", "icon": "🔀",
		"color": Color(0.10, 0.60, 0.65),
		"desc": "دستهٔ کشیدن بر زده می‌شود.",
		"desc_en": "Shuffle the draw pile.",
	},
	"see_the_future": {
		"fa": "دیدن آینده", "en": "See the Future", "icon": "🔮",
		"color": Color(0.20, 0.25, 0.70),
		"desc": "۳ کارت روی دسته را خصوصی می‌بینی؛ ترتیبشان عوض نمی‌شود.",
		"desc_en": "Privately look at the top 3 cards of the draw pile.",
	},
	"cat_card": {
		"fa": "کارت گربه", "en": "Cat Card", "icon": "🐱",
		"color": Color(0.85, 0.65, 0.15),
		"desc": "به‌تنهایی بی‌اثر است. جفت هم‌گونه بازی کن تا یک کارت تصادفی از یک بازیکن بدزدی.",
		"desc_en": "Powerless alone. Play a matching pair to steal 1 random card from a player.",
	},
	"nope": {
		"fa": "نه!", "en": "Nope", "icon": "🚫",
		"color": Color(0.75, 0.10, 0.35),
		"desc": "خارج از نوبت، در پنجرهٔ واکنش: اثر کارت در حال بازی را خنثی می‌کند. «نه» روی «نه» اثر را برمی‌گرداند.",
		"desc_en": "Stop any action except an Exploding Kitten or Defuse. A Nope can stop another Nope.",
	},
}

## Cat-card variants (pair = same variant) are the five approved
## characters. "en" is printed on the card chip; "fa" is UI-only.
const CAT_VARIANTS := [
	{"fa": "فیوز", "en": "FUSE", "color": Color(0.90, 0.45, 0.10)},
	{"fa": "لونا", "en": "LUNA", "color": Color(0.45, 0.30, 0.85)},
	{"fa": "میسو", "en": "MISO", "color": Color(0.10, 0.65, 0.60)},
	{"fa": "برامبل", "en": "BRAMBLE", "color": Color(0.55, 0.38, 0.20)},
	{"fa": "زورا", "en": "ZORA", "color": Color(0.20, 0.50, 0.90)},
]

static var _texture_cache: Dictionary = {}


static func info(card_name: String) -> Dictionary:
	return INFO.get(card_name, {
		"fa": card_name, "en": card_name, "icon": "🃏",
		"color": Color(0.4, 0.4, 0.45), "desc": "",
	})


static func fa_name(card: Dictionary) -> String:
	var card_name := String(card.get("name", ""))
	if card_name == "cat_card":
		var v := clampi(int(card.get("variant", 0)), 0, CAT_VARIANTS.size() - 1)
		return String(CAT_VARIANTS[v]["fa"])
	return String(info(card_name)["fa"])


static func color_of(card: Dictionary) -> Color:
	var card_name := String(card.get("name", ""))
	if card_name == "cat_card":
		var v := clampi(int(card.get("variant", 0)), 0, CAT_VARIANTS.size() - 1)
		return CAT_VARIANTS[v]["color"]
	return info(card_name)["color"]


static func texture_for(card: Dictionary) -> Texture2D:
	# One premium design per type; variant identity is the chip.
	var card_name := String(card.get("name", ""))
	return _load_texture("res://assets/cards/%s/0.png" % card_name)


static func variant_en(card: Dictionary) -> String:
	if String(card.get("name", "")) != "cat_card":
		return ""
	var v := clampi(int(card.get("variant", 0)), 0, CAT_VARIANTS.size() - 1)
	return String(CAT_VARIANTS[v]["en"])


static func back_texture() -> Texture2D:
	return _load_texture("res://assets/cards/back/0.png")


static func _load_texture(path: String) -> Texture2D:
	if _texture_cache.has(path):
		return _texture_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			tex = res
	_texture_cache[path] = tex
	return tex
