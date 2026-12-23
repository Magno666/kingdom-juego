class_name ItemIcons
extends RefCounted
## Little 16x16 icons for every item, drawn in code (placeholders until
## real sprites). Each item is a shape + its colors.

const S := 16

## item -> [shape, main color, second color]
const LOOK := {
	"wood": ["log", "8a5a30", "c89a5a"], "stone": ["rock", "8a8a8a", "b0b0b0"], "fruit": ["fruit", "d8402a", "4f9a3a"],
	"meat": ["meat", "c0443a", "f0e0d0"], "jerky": ["meat", "7a3a24", "c08060"], "seeds": ["seeds", "c8a860", "8a6a30"],
	"honey": ["pot", "e8a820", "8a5a20"], "wax": ["block", "f0e0a0", "c8b070"], "flint": ["shard", "4a4a52", "8a8a9a"],
	"clay": ["blob", "b06a40", "d08a5a"], "fiber": ["fiber", "9ab040", "6a8a20"], "herbs": ["leaf", "4f9a3a", "8ac860"],
	"rope": ["rope", "c8a060", "8a6a30"], "hide": ["hide", "a87a50", "7a5434"], "leather": ["hide", "7a4a24", "5a3418"],
	"bone": ["bone", "f0ead8", "b8b0a0"], "jaguar_pelt": ["hide", "e0a030", "3a2a10"], "leather_armor": ["armor", "7a4a24", "a87a50"],
	"pot_full": ["pot", "3a7ad0", "b06a40"], "pot_empty": ["pot", "b06a40", "7a4a24"], "salve": ["pot", "6ac080", "f0f0f0"],
	"copper_ore": ["ore", "6a6a6a", "d07a40"], "tin_ore": ["ore", "6a6a6a", "d0d8e0"], "charcoal": ["rock", "2a2a2a", "4a4a4a"],
	"copper": ["ingot", "d07a40", "f0a070"], "tin": ["ingot", "c0c8d0", "f0f4f8"], "bronze": ["ingot", "b8862e", "e0b050"],
	"copper_tools": ["tool", "d07a40", "8a5a30"], "bronze_weapons": ["weapon", "b8862e", "8a5a30"],
	"obsidian": ["shard", "1a1a24", "6a5a8a"], "coal": ["rock", "1a1a1a", "3a3a3a"], "sulfur": ["powder", "e8d830", "b0a020"],
	"hard_resin": ["drop", "d8902a", "f0c060"], "salt": ["powder", "f4f4f0", "c8c8c0"], "kaolin": ["blob", "f0eee6", "c8c4b8"],
	"obsidian_spear": ["weapon", "1a1a24", "8a5a30"], "iron_ore": ["ore", "6a6a6a", "a0503a"],
	"limestone": ["rock", "d8d0b8", "f0ead8"], "lime": ["powder", "f8f8f0", "d8d8d0"], "iron": ["ingot", "6a7078", "a0a8b0"],
	"steel": ["ingot", "a8b8c8", "e0e8f0"], "iron_tools": ["tool", "8a929a", "8a5a30"], "iron_weapons": ["weapon", "8a929a", "8a5a30"],
	"iron_armor": ["armor", "6a7078", "a0a8b0"], "chains": ["chain", "8a929a", "5a6068"],
	"steel_weapons": ["weapon", "c8d8e8", "5a3418"], "steel_armor": ["armor", "a8b8c8", "e0e8f0"],
	"quartz": ["crystal", "e8f0f8", "a8b8c8"], "magnetite": ["ore", "2e3036", "7a8a9a"], "saltpeter": ["powder", "e8e4d8", "a89880"],
	"glass": ["crystal", "a8e0f0", "e8f8ff"], "spyglass": ["tube", "b8862e", "a8e0f0"], "compass": ["compass", "b8862e", "d02020"],
	"gunpowder": ["powder", "2a2a2a", "5a5a5a"], "arquebus": ["gun", "6a7078", "6b4a2b"],
	"spear": ["weapon", "8a8a9a", "8a5a30"], "bow": ["bow", "8a5a30", "e0d8c0"],
	"rifle": ["gun", "4a4e56", "3a2a18"], "machine_gun": ["gun", "2e3238", "6a7078"],
	"quina": ["log", "a0502a", "d08050"], "medicine": ["pot", "e8e0f0", "6a9ad0"],
}

static var _cache := {}


const SHEET := "res://assets/art/icons.png"
static var _sheet: Texture2D = null


static func get_icon(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	# The Tiny-style icon (tools/art/build_art.py) when there is one.
	var i := IconIds.IDS.find(id)
	if i >= 0:
		if _sheet == null and ResourceLoader.exists(SHEET):
			_sheet = load(SHEET)
		if _sheet != null:
			var at := AtlasTexture.new()
			at.atlas = _sheet
			at.region = Rect2(i * S, 0, S, S)
			_cache[id] = at
			return at
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var look: Array = LOOK.get(id, ["block", "9a9a9a", "c0c0c0"])
	_draw(img, look[0], Color(look[1]), Color(look[2]))
	var tex := ImageTexture.create_from_image(img)
	_cache[id] = tex
	return tex


static func _draw(img: Image, shape: String, a: Color, b: Color) -> void:
	var dark := a.darkened(0.45)
	match shape:
		"log":
			_rect(img, 1, 5, 14, 6, a)
			_rect(img, 1, 5, 14, 1, b)
			_disc(img, 13.5, 8.0, 2.8, b)
			_disc(img, 13.5, 8.0, 1.2, dark)
		"rock":
			_disc(img, 8.0, 9.0, 6.0, a)
			_disc(img, 6.5, 7.5, 2.5, b)
		"fruit":
			_disc(img, 8.0, 9.5, 5.5, a)
			_disc(img, 6.0, 8.0, 1.5, a.lightened(0.4))
			_rect(img, 8, 2, 1, 3, Color("5a3a1a"))
			_rect(img, 9, 2, 3, 2, b)
		"meat":
			_disc(img, 7.0, 8.0, 5.5, a)
			_disc(img, 7.0, 8.0, 2.5, a.lightened(0.25))
			_rect(img, 11, 10, 4, 2, b)
			_disc(img, 14.5, 10.5, 1.5, b)
		"seeds":
			for p in [Vector2(5, 6), Vector2(10, 5), Vector2(7, 10), Vector2(11, 10), Vector2(4, 11)]:
				_disc(img, p.x, p.y, 1.8, a)
				_disc(img, p.x - 0.5, p.y - 0.5, 0.8, b.lightened(0.3))
		"pot":
			_disc(img, 8.0, 10.0, 5.5, b)
			_rect(img, 5, 2, 6, 4, b)
			_rect(img, 4, 2, 8, 1, b.darkened(0.3))
			_disc(img, 8.0, 10.0, 3.0, a)
		"block":
			_rect(img, 3, 4, 10, 9, a)
			_rect(img, 3, 4, 10, 2, b)
		"shard":
			for y in range(2, 15):
				var half := int((15 - y) * 0.45)
				_rect(img, 8 - half, y, half * 2 + 1, 1, a)
			_rect(img, 7, 4, 1, 8, b)
		"blob":
			_disc(img, 8.0, 10.0, 5.5, a)
			_disc(img, 9.0, 6.0, 3.5, a)
			_disc(img, 6.0, 8.5, 2.0, b)
		"fiber":
			for x in [4, 7, 10, 12]:
				_rect(img, x, 2, 1, 12, a if x % 2 == 0 else b)
			_rect(img, 3, 9, 11, 2, Color("8a6a30"))
		"leaf":
			_disc(img, 8.0, 8.0, 5.0, a)
			_rect(img, 4, 12, 9, 1, b.darkened(0.3))
			_rect(img, 7, 4, 1, 9, b)
		"rope":
			_disc(img, 8.0, 8.0, 6.0, a)
			_disc(img, 8.0, 8.0, 3.5, Color(0, 0, 0, 0))
			_disc(img, 8.0, 8.0, 4.5, b)
			_disc(img, 8.0, 8.0, 2.5, Color(0, 0, 0, 0))
		"hide":
			_rect(img, 3, 3, 10, 10, a)
			_rect(img, 1, 2, 3, 3, a)
			_rect(img, 12, 2, 3, 3, a)
			_rect(img, 1, 11, 3, 3, a)
			_rect(img, 12, 11, 3, 3, a)
			_disc(img, 6.0, 7.0, 1.2, b)
			_disc(img, 10.0, 10.0, 1.2, b)
		"bone":
			_rect(img, 4, 7, 8, 2, a)
			for p in [Vector2(3, 6), Vector2(3, 10), Vector2(13, 6), Vector2(13, 10)]:
				_disc(img, p.x, p.y, 1.8, a)
		"armor":
			_rect(img, 3, 3, 10, 10, a)
			_rect(img, 1, 3, 3, 4, a)
			_rect(img, 12, 3, 3, 4, a)
			_rect(img, 6, 3, 4, 2, Color(0, 0, 0, 0))
			_rect(img, 3, 8, 10, 1, b)
		"ore":
			_disc(img, 8.0, 9.0, 6.0, a)
			for p in [Vector2(6, 7), Vector2(10, 9), Vector2(7, 11), Vector2(10, 6)]:
				_disc(img, p.x, p.y, 1.3, b)
		"ingot":
			for y in range(6, 12):
				var inset := 12 - y
				_rect(img, 2 + inset / 2, y, 12 - inset, 1, a)
			_rect(img, 5, 6, 7, 1, b)
		"tool":
			_rect(img, 7, 4, 2, 11, b)
			_rect(img, 3, 2, 10, 3, a)
		"weapon":
			_rect(img, 7, 1, 2, 10, a)
			_rect(img, 4, 10, 8, 2, dark)
			_rect(img, 7, 12, 2, 3, b)
		"powder":
			for y in range(8, 15):
				var half := (y - 7)
				_rect(img, 8 - half, y, half * 2, 1, a)
			_disc(img, 8.0, 8.0, 1.5, b)
		"drop":
			_disc(img, 8.0, 10.0, 4.5, a)
			for y in range(3, 8):
				_rect(img, 8 - (y - 3) / 2, y, (y - 3) + 1, 1, a)
			_disc(img, 6.5, 9.5, 1.2, b)
		"bow":
			for y in range(2, 15):
				var x := 5 + int(4.0 * sin(PI * (y - 2) / 12.0))
				img.set_pixel(x, y, a)
				img.set_pixel(x + 1, y, a)
			_rect(img, 5, 2, 1, 13, b)
		"chain":
			for k in 3:
				_disc(img, 4.0 + k * 4.0, 8.0, 2.6, a)
				_disc(img, 4.0 + k * 4.0, 8.0, 1.2, Color(0, 0, 0, 0))
		"crystal":
			for y in range(2, 15):
				var half := 4 - absi(y - 8) / 2
				_rect(img, 8 - half, y, half * 2, 1, a)
			_rect(img, 7, 3, 1, 10, b)
		"tube":
			_rect(img, 2, 6, 12, 4, a)
			_rect(img, 12, 5, 3, 6, a.darkened(0.2))
			_rect(img, 1, 7, 2, 2, b)
		"compass":
			_disc(img, 8.0, 8.0, 6.5, a)
			_disc(img, 8.0, 8.0, 5.0, Color("f0ead8"))
			_rect(img, 8, 3, 1, 5, b)
			_rect(img, 8, 8, 1, 5, Color("3a3a3a"))
		"gun":
			_rect(img, 1, 6, 12, 2, a)
			_rect(img, 9, 8, 6, 3, b)
			_rect(img, 12, 10, 3, 4, b)
		_:
			_rect(img, 3, 3, 10, 10, a)


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(maxi(0, y), mini(S, y + h)):
		for xx in range(maxi(0, x), mini(S, x + w)):
			img.set_pixel(xx, yy, c)


static func _disc(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	for yy in S:
		for xx in S:
			if Vector2(xx + 0.5, yy + 0.5).distance_to(Vector2(cx, cy)) <= r:
				img.set_pixel(xx, yy, c)
