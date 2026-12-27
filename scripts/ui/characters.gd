class_name EKCharacters
extends RefCounted
## v1.31 Phase 3: the five approved characters (Fuse, Luna, Miso,
## Bramble, Zora) — single source of truth for identity mapping,
## names and artwork paths. Artwork itself is unchanged approved
## art; only the sizes each UI context needs are shipped:
## avatar_128 (seats/slots), avatar_256 (large identity: profile cards), portrait_600x800 (picker, winner). All PNGs are
## transparent; import keeps mipmaps + alpha border fixing so the
## busts scale sharply on mobile with no stretch (square avatars,
## 3:4 portraits, always drawn aspect-kept).
##
## Identity mapping: character index == seat default, so a fresh
## 5-player game seats Fuse/Luna/Miso/Bramble/Zora distinctly.
## Migration: pre-v1.31 saves/configs used ten procedural avatars
## (0..9); migrate() folds them modulo 5 (5->Fuse ... 9->Zora), so
## any old value lands on a valid character and nothing crashes.

const COUNT := 5
const IDS := ["fuse", "luna", "miso", "bramble", "zora"]
const NAMES_EN := ["Fuse", "Luna", "Miso", "Bramble", "Zora"]
const NAMES_FA := ["فیوز", "لونا", "میسو", "برامبل", "زورا"]
# Inner disc tint behind each bust (dark, muted, table-matched).
const DISC_COLORS := [
	Color(0.23, 0.13, 0.06), # Fuse warm ember brown
	Color(0.10, 0.09, 0.20), # Luna deep violet night
	Color(0.05, 0.20, 0.19), # Miso teal scarf shade
	Color(0.16, 0.12, 0.07), # Bramble bark brown
	Color(0.10, 0.16, 0.22), # Zora slate blue
]

static var _cache: Dictionary = {}


static func migrate(old_avatar: int) -> int:
	# Safe for any stored value, including negatives / old 5..9.
	return ((old_avatar % COUNT) + COUNT) % COUNT


static func id_of(character: int) -> String:
	return IDS[migrate(character)]


static func name_fa(character: int) -> String:
	return NAMES_FA[migrate(character)]


static func name_en(character: int) -> String:
	return NAMES_EN[migrate(character)]


static func disc_color(character: int) -> Color:
	return DISC_COLORS[migrate(character)]


static func avatar_path(character: int, large: bool) -> String:
	return "res://assets/characters/%s/avatar_%s.png" % [
		id_of(character), "256" if large else "128"]


static func portrait_path(character: int) -> String:
	return "res://assets/characters/%s/portrait_600x800.png" % id_of(character)


static func _texture(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var tex := load(path) as Texture2D
	if tex != null:
		_cache[path] = tex
	return tex


## Resolution by UI context: >=90px on screen gets the 256 bust
## (profile/seating cards), smaller seats/slots the 128.
static func avatar_texture(character: int, display_px: float) -> Texture2D:
	return _texture(avatar_path(character, display_px >= 90.0))


static func portrait_texture(character: int) -> Texture2D:
	return _texture(portrait_path(character))
