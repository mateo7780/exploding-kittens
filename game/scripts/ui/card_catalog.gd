class_name EKCardCatalog
extends RefCounted
## Persian labels / colours / artwork lookup for card faces.
##
## Artwork: copied by Hosein's instruction from the cloned source repo
## (source/public/assets/cards/) into assets/cards/{name}/{variant}.png
## (+ back/0.jpg). Those images are scans of the official printed cards;
## the source repo's MIT licence covers its code and does not necessarily
## cover that artwork (see ../REPORT_FA.md section 8). This is a private,
## offline build. If an image is missing/corrupt we fall back to a simple
## coloured procedural card face.

const INFO := {
	"exploding_kitten": {
		"fa": "گربهٔ انفجاری", "en": "Exploding Kitten", "icon": "💥",
		"color": Color(0.85, 0.16, 0.16),
		"desc": "اگر بکشیش و «خنثی» نداشته باشی، حذف می‌شوی!",
	},
	"defuse": {
		"fa": "خنثی", "en": "Defuse", "icon": "🧯",
		"color": Color(0.16, 0.62, 0.35),
		"desc": "فقط هنگام کشیدن گربهٔ انفجاری: آن را خنثی می‌کند و گربه را مخفیانه هر جای دسته برمی‌گردانی.",
	},
	"attack": {
		"fa": "حمله", "en": "Attack", "icon": "⚔️",
		"color": Color(0.90, 0.45, 0.10),
		"desc": "نوبتت بدون کشیدن تمام می‌شود؛ بازیکن بعدی باید ۲ نوبت بازی کند. حمله‌ها روی هم انباشته می‌شوند.",
	},
	"skip": {
		"fa": "رد کردن", "en": "Skip", "icon": "⏭️",
		"color": Color(0.15, 0.45, 0.85),
		"desc": "نوبتت بدون کشیدن تمام می‌شود. زیر حمله، فقط ۱ نوبت از بدهی‌ات کم می‌شود.",
	},
	"favor": {
		"fa": "لطف", "en": "Favor", "icon": "🙏",
		"color": Color(0.55, 0.30, 0.75),
		"desc": "یک بازیکن دیگر مجبور می‌شود یک کارت به انتخاب خودش به تو بدهد.",
	},
	"shuffle": {
		"fa": "بر زدن", "en": "Shuffle", "icon": "🔀",
		"color": Color(0.10, 0.60, 0.65),
		"desc": "دستهٔ کشیدن بر زده می‌شود.",
	},
	"see_the_future": {
		"fa": "دیدن آینده", "en": "See the Future", "icon": "🔮",
		"color": Color(0.20, 0.25, 0.70),
		"desc": "۳ کارت روی دسته را خصوصی می‌بینی؛ ترتیبشان عوض نمی‌شود.",
	},
	"cat_card": {
		"fa": "کارت گربه", "en": "Cat Card", "icon": "🐱",
		"color": Color(0.85, 0.65, 0.15),
		"desc": "به‌تنهایی بی‌اثر است. جفت هم‌گونه بازی کن تا یک کارت تصادفی از یک بازیکن بدزدی.",
	},
	"nope": {
		"fa": "نه!", "en": "Nope", "icon": "🚫",
		"color": Color(0.75, 0.10, 0.35),
		"desc": "خارج از نوبت، در پنجرهٔ واکنش: اثر کارت در حال بازی را خنثی می‌کند. «نه» روی «نه» اثر را برمی‌گرداند.",
	},
}

## Original-ish Persian names for the 5 cat variants (pair = same variant).
const CAT_VARIANTS := [
	{"fa": "گربهٔ ریش‌دار", "color": Color(0.60, 0.40, 0.25)}, # 0 beard cat
	{"fa": "گربهٔ هندوانه‌ای", "color": Color(0.25, 0.70, 0.35)}, # 1 cattermelon
	{"fa": "گربهٔ سیب‌زمینی", "color": Color(0.70, 0.55, 0.35)}, # 2 hairy potato
	{"fa": "گربهٔ رنگین‌کمانی", "color": Color(0.75, 0.35, 0.80)}, # 3 rainbow
	{"fa": "گربهٔ تاکویی", "color": Color(0.85, 0.65, 0.15)}, # 4 tacocat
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
	var card_name := String(card.get("name", ""))
	var variant := int(card.get("variant", 0))
	var tex := _load_texture("res://assets/cards/%s/%d.png" % [card_name, variant])
	if tex == null and variant != 0:
		tex = _load_texture("res://assets/cards/%s/0.png" % card_name)
	return tex


static func back_texture() -> Texture2D:
	return _load_texture("res://assets/cards/back/0.jpg")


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
