class_name PlaceholderArt
extends RefCounted
## Placeholder pixel art drawn in code. To swap in real sprites, replace
## build_atlas()/build_player() with loaded textures that keep the same
## layout: a horizontal strip of 16x16 cells, one per index below.

const T := 16

const GRASS_A := 0
const GRASS_B := 1
const MUD := 2
const WATER := 3
const SAND := 4
const TREE := 5
const STUMP := 6
const ROCK := 7
const BUSH_FRUIT := 8
const BUSH_EMPTY := 9
const FIRE := 10
const SHELTER := 11
const TRAP := 12
const TRAP_BAITED := 13
const FLINT := 14
const CLAY_PIT := 15
const VINE := 16
const VINE_EMPTY := 17
const HERB := 18
const HERB_EMPTY := 19
const PALISADE := 20
const STONE_WALL := 21
const GATE_OPEN := 22
const GATE_CLOSED := 23
const MOAT := 24
const TOTEM := 25
const CORRAL := 26
const CORRAL_BAITED := 27
const HIVE := 28
const HIVE_EMPTY := 29
const HUT := 30
const ORE_COPPER := 31
const ORE_TIN := 32
const KILN := 33
const FURNACE := 34
const PLAIN := 35
const ASH := 36
const ROCKY := 37
const SNOW := 38
const SALT := 39
const DRYLAND := 40
const COLD := 41
const OBSIDIAN := 42
const COAL := 43
const SULFUR := 44
const RESIN_TREE := 45
const RESIN_TREE_EMPTY := 46
const SALT_CRUST := 47
const KAOLIN := 48
const ROAD := 49
const BOAT_RAFT := 50
const BOAT_CANOE := 51
const ORE_IRON := 52
const LIMESTONE := 53
const WATERWHEEL := 54
const MORTAR_WALL := 55
const QUARTZ := 56
const MAGNETITE := 57
const SALTPETER := 58
const CANNON := 59
const RED := 60
const SAPLING := 61
const QUINA_TREE := 62
const ANTHILL := 63
const TERMITE_MOUND := 64
const CAGE := 65
const CAGE_BAITED := 66
const STEAM_ENGINE := 67
const BOAT_SAIL := 68
const BOAT_STEAM := 69
const WATCHTOWER := 70
const LAMP := 71
## Causeway with a curb on the sides facing off the road: ROAD_EDGE + mask
## (1 north, 2 east, 4 south, 8 west), masks 1..15.
const ROAD_EDGE := 71  # + mask: tiles 72..86 (71 itself is the lamp)
const COUNT := 87

const CLEAR := Color(0, 0, 0, 0)


## The real art (tools/art/build_art.py, from the CC0 "Tiny" packs) when
## it's there; else the old code drawings.
const ATLAS_PATH := "res://assets/art/atlas.png"


static func build_atlas() -> Texture2D:
	if ResourceLoader.exists(ATLAS_PATH):
		return load(ATLAS_PATH)
	return build_code_atlas()


static func build_code_atlas() -> ImageTexture:
	var img := Image.create(T * COUNT, T, false, Image.FORMAT_RGBA8)
	img.fill(CLEAR)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234

	_fill(img, GRASS_A, Color("3e7531"), Color("4b8a3a"), rng, 0.2)
	_speckle(img, GRASS_A, Color("335f28"), rng, 0.06)
	_fill(img, GRASS_B, Color("3e7531"), Color("4b8a3a"), rng, 0.2)
	for p in [Vector2i(3, 4), Vector2i(11, 9), Vector2i(6, 12)]:
		_px(img, GRASS_B, p.x, p.y, Color("e8d34a"))
	_fill(img, MUD, Color("6b5233"), Color("7d6140"), rng, 0.25)
	_fill(img, SAND, Color("c9b27a"), Color("d8c38c"), rng, 0.25)
	_fill(img, WATER, Color("2c5d9c"), Color("3a6fb0"), rng, 0.12)
	for p in [Vector2i(2, 3), Vector2i(9, 7), Vector2i(4, 12), Vector2i(11, 13)]:
		for k in 3:
			_px(img, WATER, p.x + k, p.y, Color("6c9fd8"))

	_draw_tree(img)
	_draw_stump(img)
	_draw_rock(img)
	_draw_bush(img, BUSH_FRUIT, true)
	_draw_bush(img, BUSH_EMPTY, false)
	_draw_fire(img)
	_draw_shelter(img)
	_draw_trap(img, TRAP, false)
	_draw_trap(img, TRAP_BAITED, true)
	_draw_flint(img)
	_draw_clay(img)
	_draw_vine(img, VINE, true)
	_draw_vine(img, VINE_EMPTY, false)
	_draw_herb(img, HERB, true)
	_draw_herb(img, HERB_EMPTY, false)
	_draw_palisade(img)
	_draw_stone_wall(img)
	_draw_gate(img, GATE_OPEN, true)
	_draw_gate(img, GATE_CLOSED, false)
	_fill(img, MOAT, Color("3b2a1a"), Color("2e2014"), rng, 0.3)
	_rect(img, MOAT, 0, 0, 16, 1, Color("5a4026"))
	_draw_totem(img)
	_draw_corral(img, CORRAL, false)
	_draw_corral(img, CORRAL_BAITED, true)
	_draw_cage(img, CAGE, false)
	# Steam engine: an iron boiler, a chimney and a flywheel.
	# Watchtower: stone base, wooden platform, a little roof and a flag.
	_rect(img, WATCHTOWER, 5, 6, 6, 9, Color("8a8478"))
	_rect(img, WATCHTOWER, 5, 6, 6, 1, Color("b0aa9c"))
	_rect(img, WATCHTOWER, 3, 4, 10, 2, Color("7a5230"))
	_rect(img, WATCHTOWER, 4, 1, 8, 3, Color("5a3a20"))
	_rect(img, WATCHTOWER, 12, 0, 1, 4, Color("3a2a1a"))
	_rect(img, WATCHTOWER, 13, 0, 2, 2, Color("c0392b"))
	_rect(img, WATCHTOWER, 7, 10, 2, 5, Color("3a2a1a"))
	# Road lamp: a stone post with an iron bowl and its fire.
	_rect(img, LAMP, 6, 13, 4, 2, Color("6e6a62"))
	_rect(img, LAMP, 7, 6, 2, 7, Color("8a8478"))
	_rect(img, LAMP, 7, 6, 1, 7, Color("a8a296"))
	_rect(img, LAMP, 5, 4, 6, 2, Color("3a3a3a"))
	_rect(img, LAMP, 6, 2, 4, 2, Color("e8862a"))
	_rect(img, LAMP, 7, 1, 2, 2, Color("ffd24a"))
	_px(img, LAMP, 8, 0, Color("fff2a0"))
	_rect(img, STEAM_ENGINE, 2, 7, 10, 7, Color("4a5058"))
	_rect(img, STEAM_ENGINE, 3, 8, 8, 1, Color("8a929a"))
	_rect(img, STEAM_ENGINE, 9, 1, 3, 7, Color("2e3238"))
	_disc(img, STEAM_ENGINE, 12.5, 11.5, 3.0, Color("6a7078"))
	_disc(img, STEAM_ENGINE, 12.5, 11.5, 1.2, Color("2e3238"))
	_px(img, STEAM_ENGINE, 10, 0, Color("d0d0d0"))
	# Sailing ship: a sealed hull, a mast and a white sail.
	for y in range(10, 14):
		var half := 7 - (y - 10)
		_rect(img, BOAT_SAIL, 8 - half, y, half * 2, 1, Color("6b3a1e"))
	_rect(img, BOAT_SAIL, 7, 1, 1, 10, Color("3a2010"))
	for y in range(2, 9):
		_rect(img, BOAT_SAIL, 8, y, (y - 1), 1, Color("f0ece0"))
	# Steamship: an iron hull and a smoking funnel.
	_rect(img, BOAT_STEAM, 1, 9, 14, 4, Color("3e444c"))
	_rect(img, BOAT_STEAM, 2, 13, 12, 1, Color("2a2e34"))
	_rect(img, BOAT_STEAM, 4, 6, 7, 3, Color("8a6238"))
	_rect(img, BOAT_STEAM, 9, 2, 2, 5, Color("b02a2a"))
	_px(img, BOAT_STEAM, 10, 1, Color("c8c8c8"))
	_px(img, BOAT_STEAM, 11, 0, Color("a8a8a8"))
	_draw_cage(img, CAGE_BAITED, true)
	_draw_hive(img, HIVE, true)
	_draw_hive(img, HIVE_EMPTY, false)
	_draw_hut(img)
	_draw_ore(img, ORE_COPPER, Color("6e6e6e"), [Color("3fae7a"), Color("d9823a")])
	_draw_ore(img, ORE_TIN, Color("4e4e56"), [Color("d0d6e0"), Color("9aa2b0")])
	_draw_kiln(img)
	_draw_furnace(img)
	_fill(img, PLAIN, Color("6f9a46"), Color("88b056"), rng, 0.22)
	_speckle(img, PLAIN, Color("c9b27a"), rng, 0.04)
	_fill(img, ASH, Color("3a3533"), Color("4a4340"), rng, 0.25)
	_speckle(img, ASH, Color("6b2a1a"), rng, 0.03)
	_fill(img, ROCKY, Color("7a7468"), Color("8c8578"), rng, 0.3)
	_speckle(img, ROCKY, Color("5e5a52"), rng, 0.08)
	_fill(img, SNOW, Color("e8eef2"), Color("ffffff"), rng, 0.3)
	_speckle(img, SNOW, Color("b8c6d0"), rng, 0.06)
	_fill(img, SALT, Color("e6e0d0"), Color("f4f0e6"), rng, 0.3)
	_speckle(img, SALT, Color("c9c0aa"), rng, 0.05)
	_rect(img, QUINA_TREE, 7, 9, 3, 6, Color("a0502a"))
	_disc(img, QUINA_TREE, 8.0, 6.0, 5.5, Color("2e6a2a"))
	_disc(img, QUINA_TREE, 6.0, 5.0, 2.0, Color("c04060"))
	_disc(img, QUINA_TREE, 10.5, 7.0, 1.6, Color("c04060"))
	_disc(img, ANTHILL, 8.0, 11.0, 5.5, Color("8a5a30"))
	_disc(img, ANTHILL, 8.0, 9.0, 3.5, Color("a06a3a"))
	for p in [Vector2i(4, 13), Vector2i(12, 12), Vector2i(7, 6), Vector2i(10, 14), Vector2i(3, 9)]:
		_px(img, ANTHILL, p.x, p.y, Color("1a1a1a"))
	_rect(img, TERMITE_MOUND, 5, 4, 6, 11, Color("b08a5a"))
	_rect(img, TERMITE_MOUND, 6, 1, 4, 4, Color("c49a64"))
	_rect(img, TERMITE_MOUND, 3, 10, 10, 5, Color("9a7448"))
	_px(img, TERMITE_MOUND, 7, 7, Color("3a2a1a"))
	_px(img, TERMITE_MOUND, 9, 11, Color("3a2a1a"))
	_rect(img, SAPLING, 7, 8, 2, 6, Color("6b4a2b"))
	_disc(img, SAPLING, 8.0, 7.0, 3.0, Color("4f9a3a"))
	_px(img, SAPLING, 7, 6, Color("7ac85a"))
	_fill(img, RED, Color("9a4a2e"), Color("a85a38"), rng, 0.3)
	_speckle(img, RED, Color("c8784a"), rng, 0.06)
	_fill(img, DRYLAND, Color("c9a87a"), Color("d8bc90"), rng, 0.25)
	_speckle(img, DRYLAND, Color("f0e6d0"), rng, 0.05)
	_fill(img, COLD, Color("2e5a3e"), Color("3a6a4a"), rng, 0.2)
	_speckle(img, COLD, Color("d0dee6"), rng, 0.03)
	for p in [Vector2(5, 10), Vector2(10, 11), Vector2(8, 7)]:
		_disc(img, OBSIDIAN, p.x, p.y, 2.4, Color("15121a"))
		_px(img, OBSIDIAN, int(p.x) - 1, int(p.y) - 1, Color("7a6a9a"))
	_draw_ore(img, COAL, Color("1e1c1c"), [Color("3a3a3a"), Color("2a2a2a")])
	_disc(img, SULFUR, 8.0, 11.0, 4.5, Color("5a5040"))
	for p in [Vector2i(6, 9), Vector2i(9, 10), Vector2i(8, 12), Vector2i(10, 8), Vector2i(5, 11)]:
		_rect(img, SULFUR, p.x, p.y, 2, 2, Color("e8d34a"))
	_draw_resin_tree(img, RESIN_TREE, true)
	_draw_resin_tree(img, RESIN_TREE_EMPTY, false)
	for p in [Vector2i(4, 9), Vector2i(9, 7), Vector2i(7, 12), Vector2i(11, 11)]:
		_rect(img, SALT_CRUST, p.x, p.y, 3, 2, Color("ffffff"))
		_px(img, SALT_CRUST, p.x, p.y + 2, Color("c9c0aa"))
	_disc(img, KAOLIN, 8.0, 9.5, 5.5, Color("e6e2d8"))
	_disc(img, KAOLIN, 8.0, 10.0, 3.5, Color("c9c4b6"))
	_draw_cobbles(img, ROAD, 0)
	for mask in range(1, 16):
		_draw_cobbles(img, ROAD_EDGE + mask, mask)
	for x in range(2, 14):
		var top := 6 if x % 3 != 0 else 7
		_rect(img, BOAT_RAFT, x, top, 1, 5, Color("8a6238") if x % 2 == 0 else Color("6b4a2b"))
	_rect(img, BOAT_RAFT, 2, 8, 12, 1, Color("c9b27a"))
	for y in range(6, 11):
		var half := 6 - absi(y - 8)
		_rect(img, BOAT_CANOE, 8 - half, y, half * 2, 1, Color("6b3a1e"))
	_rect(img, BOAT_CANOE, 4, 8, 8, 1, Color("3a2010"))
	_draw_ore(img, ORE_IRON, Color("5e4a44"), [Color("b0482e"), Color("8a3a28")])
	_draw_ore(img, LIMESTONE, Color("d8d2c0"), [Color("f0ece0"), Color("b8b2a0")])
	_disc(img, WATERWHEEL, 8.0, 8.0, 6.5, Color("6b4a2b"))
	_disc(img, WATERWHEEL, 8.0, 8.0, 4.5, Color(0, 0, 0, 0))
	for k in 8:
		var a := TAU * k / 8.0
		var p := Vector2(8, 8) + Vector2(cos(a), sin(a)) * 5.5
		_rect(img, WATERWHEEL, int(p.x), int(p.y), 2, 2, Color("8a6238"))
	_disc(img, WATERWHEEL, 8.0, 8.0, 1.5, Color("4e331c"))
	_rect(img, MORTAR_WALL, 0, 1, 16, 15, Color("8a8478"))
	for row in 4:
		var y := 1 + row * 4
		_rect(img, MORTAR_WALL, 0, y, 16, 1, Color("d8d2c0"))
		var off := 0 if row % 2 == 0 else 4
		for x in range(off, 16, 8):
			_rect(img, MORTAR_WALL, x, y, 1, 4, Color("d8d2c0"))
	_rect(img, MORTAR_WALL, 0, 0, 16, 1, Color("b0aa9a"))
	for p in [Vector2i(5, 7), Vector2i(9, 5), Vector2i(7, 9), Vector2i(11, 9)]:
		_rect(img, QUARTZ, p.x, p.y, 2, 5, Color("e8f0f8"))
		_px(img, QUARTZ, p.x, p.y, Color("ffffff"))
		_px(img, QUARTZ, p.x + 1, p.y + 4, Color("a8b8c8"))
	_draw_ore(img, MAGNETITE, Color("2e3036"), [Color("7a8a9a"), Color("4a5260")])
	_disc(img, SALTPETER, 8.0, 10.0, 5.0, Color("8a8070"))
	for p in [Vector2i(5, 9), Vector2i(8, 8), Vector2i(10, 11), Vector2i(7, 12)]:
		_rect(img, SALTPETER, p.x, p.y, 2, 1, Color("f8f8f0"))
	_rect(img, CANNON, 3, 10, 10, 3, Color("6b4a2b"))
	_disc(img, CANNON, 4.5, 13.0, 2.0, Color("4e331c"))
	_disc(img, CANNON, 11.5, 13.0, 2.0, Color("4e331c"))
	_rect(img, CANNON, 2, 6, 11, 4, Color("b8862e"))
	_rect(img, CANNON, 12, 6, 2, 4, Color("8a6420"))
	_rect(img, CANNON, 2, 6, 11, 1, Color("e0b050"))
	return ImageTexture.create_from_image(img)


static func build_player() -> ImageTexture:
	var img := Image.create(T, T, false, Image.FORMAT_RGBA8)
	img.fill(CLEAR)
	var skin := Color("e0b48a")
	var hair := Color("3b2a1a")
	var tunic := Color("8b5a2b")
	var legs := Color("4a3220")
	_rect(img, 0, 6, 2, 4, 2, hair)
	_rect(img, 0, 6, 3, 4, 3, skin)
	_rect(img, 0, 6, 3, 4, 1, hair)
	_px(img, 0, 7, 4, Color("1a1a1a"))
	_px(img, 0, 9, 4, Color("1a1a1a"))
	_rect(img, 0, 5, 6, 6, 5, tunic)
	_rect(img, 0, 4, 7, 1, 3, skin)
	_rect(img, 0, 11, 7, 1, 3, skin)
	_rect(img, 0, 6, 11, 1, 3, legs)
	_rect(img, 0, 9, 11, 1, 3, legs)
	return ImageTexture.create_from_image(img)


static func _draw_tree(img: Image) -> void:
	_disc(img, TREE, 8.5, 12.5, 5.5, Color(0, 0, 0, 0.25))
	_rect(img, TREE, 7, 10, 2, 5, Color("5a3a1e"))
	_disc(img, TREE, 8.0, 7.0, 6.5, Color("1f4d1f"))
	_disc(img, TREE, 7.0, 6.0, 4.5, Color("2e6b2a"))
	for p in [Vector2i(5, 4), Vector2i(6, 3), Vector2i(4, 6), Vector2i(8, 4)]:
		_px(img, TREE, p.x, p.y, Color("4a8c3a"))


static func _draw_stump(img: Image) -> void:
	_disc(img, STUMP, 8.0, 10.0, 3.5, Color("6b4a2b"))
	_disc(img, STUMP, 8.0, 10.0, 2.0, Color("8a6238"))
	_px(img, STUMP, 7, 9, Color("6b4a2b"))


static func _draw_rock(img: Image) -> void:
	_disc(img, ROCK, 8.5, 11.0, 5.0, Color(0, 0, 0, 0.25))
	_disc(img, ROCK, 8.0, 10.0, 5.0, Color("6e6e6e"))
	_disc(img, ROCK, 7.0, 9.0, 3.5, Color("8a8a8a"))
	_px(img, ROCK, 6, 7, Color("b0b0b0"))
	_px(img, ROCK, 5, 8, Color("a3a3a3"))


static func _draw_bush(img: Image, cell: int, fruit: bool) -> void:
	_disc(img, cell, 8.0, 10.0, 5.5, Color("2b6a2b"))
	_disc(img, cell, 7.0, 9.0, 3.5, Color("3b8a35"))
	if fruit:
		for p in [Vector2i(5, 8), Vector2i(10, 8), Vector2i(8, 12), Vector2i(11, 11), Vector2i(6, 11)]:
			_px(img, cell, p.x, p.y, Color("e23b3b"))
			_px(img, cell, p.x, p.y - 1, Color("ff8a7a"))


static func _draw_fire(img: Image) -> void:
	for p in [Vector2(4, 12), Vector2(8, 14), Vector2(12, 12), Vector2(5, 9), Vector2(11, 9)]:
		_disc(img, FIRE, p.x, p.y, 1.6, Color("7a7a7a"))
	_rect(img, FIRE, 5, 11, 6, 1, Color("5a3a1e"))
	_disc(img, FIRE, 8.0, 9.0, 3.2, Color("e2632b"))
	_disc(img, FIRE, 8.0, 10.0, 1.8, Color("f6c945"))
	_px(img, FIRE, 8, 5, Color("e2632b"))
	_px(img, FIRE, 7, 6, Color("f39a3a"))


static func _draw_totem(img: Image) -> void:
	_disc(img, TOTEM, 8.5, 14.5, 4.0, Color(0, 0, 0, 0.25))
	_rect(img, TOTEM, 5, 1, 6, 15, Color("6b4a2b"))
	_rect(img, TOTEM, 5, 1, 1, 15, Color("4e331c"))
	_rect(img, TOTEM, 6, 4, 1, 1, Color("f2d24b"))
	_rect(img, TOTEM, 9, 4, 1, 1, Color("f2d24b"))
	_rect(img, TOTEM, 7, 7, 2, 1, Color("2a1a0e"))
	_rect(img, TOTEM, 6, 9, 4, 1, Color("c22b2b"))
	_rect(img, TOTEM, 4, 0, 8, 1, Color("e2632b"))
	_px(img, TOTEM, 3, 1, Color("3f8fe0"))
	_px(img, TOTEM, 12, 1, Color("3f8fe0"))


static func _draw_corral(img: Image, cell: int, baited: bool) -> void:
	var wood := Color("8a6238")
	_rect(img, cell, 1, 4, 14, 1, wood)
	_rect(img, cell, 1, 9, 14, 1, wood)
	_rect(img, cell, 1, 14, 14, 1, wood)
	for x in [1, 7, 14]:
		_rect(img, cell, x, 3, 1, 13, Color("5e3e22"))
	if baited:
		for p in [Vector2i(4, 11), Vector2i(10, 12), Vector2i(8, 6)]:
			_px(img, cell, p.x, p.y, Color("e23b3b"))
			_px(img, cell, p.x + 1, p.y, Color("c22b2b"))


## A cage trap for jaguars: a box of thick poles with a drop door.
static func _draw_cage(img: Image, cell: int, baited: bool) -> void:
	var wood := Color("6e4a28")
	var dark := Color("3e2814")
	_rect(img, cell, 1, 4, 14, 11, Color(0, 0, 0, 0.2))
	_rect(img, cell, 1, 3, 14, 2, dark)
	_rect(img, cell, 1, 13, 14, 2, dark)
	for x in [1, 4, 7, 10, 13]:
		_rect(img, cell, x, 3, 2, 12, wood)
	_rect(img, cell, 14, 2, 1, 3, Color("c8c0a8"))
	if baited:
		_rect(img, cell, 6, 9, 3, 2, Color("b8343a"))
		_px(img, cell, 8, 9, Color("e8d8c8"))


static func _draw_hive(img: Image, cell: int, full: bool) -> void:
	_disc(img, cell, 8.5, 12.5, 5.5, Color(0, 0, 0, 0.25))
	_rect(img, cell, 7, 10, 2, 5, Color("5a3a1e"))
	_disc(img, cell, 8.0, 7.0, 6.5, Color("1f4d1f"))
	_disc(img, cell, 7.0, 6.0, 4.5, Color("2e6b2a"))
	var comb := Color("e8b43a") if full else Color("8a7a5a")
	_disc(img, cell, 10.0, 9.0, 2.6, comb)
	_px(img, cell, 10, 9, Color("6b4a1e"))
	if full:
		for p in [Vector2i(13, 6), Vector2i(12, 12), Vector2i(4, 9)]:
			_px(img, cell, p.x, p.y, Color("1a1a1a"))


static func _draw_ore(img: Image, cell: int, base: Color, glints: Array) -> void:
	_disc(img, cell, 8.5, 11.0, 5.5, Color(0, 0, 0, 0.25))
	_disc(img, cell, 8.0, 10.0, 5.5, base)
	_disc(img, cell, 7.0, 9.0, 3.8, base.lightened(0.15))
	var k := 0
	for p in [Vector2i(5, 8), Vector2i(10, 9), Vector2i(8, 12), Vector2i(11, 12), Vector2i(6, 11), Vector2i(9, 7)]:
		_px(img, cell, p.x, p.y, glints[k % glints.size()])
		k += 1


static func _draw_resin_tree(img: Image, cell: int, full: bool) -> void:
	_disc(img, cell, 8.5, 12.5, 5.5, Color(0, 0, 0, 0.25))
	_rect(img, cell, 7, 9, 2, 6, Color("6b3a1e"))
	_disc(img, cell, 8.0, 6.5, 6.0, Color("2a5a22"))
	_disc(img, cell, 7.0, 5.5, 4.0, Color("3a7030"))
	if full:
		_rect(img, cell, 8, 10, 1, 2, Color("e8a030"))
		_px(img, cell, 7, 12, Color("f0b840"))


static func _draw_kiln(img: Image) -> void:
	_disc(img, KILN, 8.5, 12.5, 6.0, Color(0, 0, 0, 0.25))
	_disc(img, KILN, 8.0, 9.0, 6.0, Color("9a5a36"))
	_disc(img, KILN, 8.0, 8.0, 4.0, Color("b06a40"))
	_rect(img, KILN, 6, 11, 4, 3, Color("2a1a0e"))
	_rect(img, KILN, 7, 2, 2, 2, Color("6e6e6e"))


static func _draw_furnace(img: Image) -> void:
	_disc(img, FURNACE, 8.5, 13.5, 6.0, Color(0, 0, 0, 0.25))
	_rect(img, FURNACE, 4, 5, 8, 10, Color("8a4a2a"))
	_rect(img, FURNACE, 6, 0, 4, 5, Color("6e3a20"))
	_rect(img, FURNACE, 6, 10, 4, 3, Color("f39a3a"))
	_rect(img, FURNACE, 7, 11, 2, 1, Color("f6c945"))
	for y in [7, 9, 13]:
		_rect(img, FURNACE, 4, y, 8, 1, Color("6e3a20"))


static func _draw_hut(img: Image) -> void:
	_disc(img, HUT, 8.5, 13.5, 6.0, Color(0, 0, 0, 0.25))
	_rect(img, HUT, 3, 8, 10, 7, Color("8a6238"))
	for y in range(1, 9):
		var half := int(y * 0.85) + 1
		for x in range(8 - half, 8 + half):
			_px(img, HUT, x, y, Color("c9b27a") if (x + y) % 2 == 0 else Color("a8935f"))
	_rect(img, HUT, 7, 11, 2, 4, Color("2a1a0e"))


static func _draw_palisade(img: Image) -> void:
	for x in [1, 4, 7, 10, 13]:
		_rect(img, PALISADE, x, 3, 3, 13, Color("7a5230"))
		_rect(img, PALISADE, x, 3, 1, 13, Color("5e3e22"))
		_px(img, PALISADE, x + 1, 1, Color("7a5230"))
		_px(img, PALISADE, x + 1, 2, Color("7a5230"))
	_rect(img, PALISADE, 0, 7, 16, 1, Color("4e331c"))


static func _draw_stone_wall(img: Image) -> void:
	_rect(img, STONE_WALL, 0, 2, 16, 14, Color("6e6e6e"))
	for row in 4:
		var y := 2 + row * 4
		_rect(img, STONE_WALL, 0, y, 16, 1, Color("4a4a4a"))
		var off := 0 if row % 2 == 0 else 4
		for x in range(off, 16, 8):
			_rect(img, STONE_WALL, x, y, 1, 4, Color("4a4a4a"))
	_rect(img, STONE_WALL, 0, 2, 16, 1, Color("9a9a9a"))


static func _draw_gate(img: Image, cell: int, open: bool) -> void:
	_rect(img, cell, 0, 2, 3, 14, Color("5e3e22"))
	_rect(img, cell, 13, 2, 3, 14, Color("5e3e22"))
	_rect(img, cell, 0, 1, 16, 2, Color("4e331c"))
	if open:
		_rect(img, cell, 3, 2, 10, 2, Color("8a6238"))
	else:
		for x in [3, 6, 9, 11]:
			_rect(img, cell, x, 3, 2, 13, Color("8a6238"))
		_rect(img, cell, 3, 8, 10, 1, Color("4e331c"))


static func _draw_flint(img: Image) -> void:
	for p in [Vector2(5, 10), Vector2(10, 11), Vector2(8, 7)]:
		_disc(img, FLINT, p.x, p.y, 2.2, Color("3d4552"))
		_px(img, FLINT, int(p.x) - 1, int(p.y) - 1, Color("9aa8bd"))
		_px(img, FLINT, int(p.x), int(p.y) - 1, Color("c7d3e6"))


static func _draw_clay(img: Image) -> void:
	_disc(img, CLAY_PIT, 8.0, 9.5, 5.5, Color("a0512e"))
	_disc(img, CLAY_PIT, 8.0, 10.0, 3.5, Color("7a3a1f"))
	_px(img, CLAY_PIT, 6, 7, Color("c46a3e"))
	_px(img, CLAY_PIT, 10, 8, Color("c46a3e"))


static func _draw_vine(img: Image, cell: int, full: bool) -> void:
	var stem := Color("4a6b22") if full else Color("6b5a32")
	for k in 3:
		for y in range(2, 15):
			var x := 4 + k * 4 + int(sin(y * 0.9 + k) * 1.5)
			_px(img, cell, x, y, stem)
	if full:
		for p in [Vector2i(4, 4), Vector2i(9, 6), Vector2i(12, 10), Vector2i(6, 12), Vector2i(10, 3)]:
			_rect(img, cell, p.x, p.y, 2, 2, Color("5f9a2e"))


static func _draw_herb(img: Image, cell: int, full: bool) -> void:
	_rect(img, cell, 7, 8, 1, 6, Color("3f6b2a"))
	_rect(img, cell, 5, 10, 1, 4, Color("3f6b2a"))
	_rect(img, cell, 10, 9, 1, 5, Color("3f6b2a"))
	if full:
		for p in [Vector2i(6, 7), Vector2i(8, 6), Vector2i(4, 9), Vector2i(10, 8), Vector2i(11, 7)]:
			_rect(img, cell, p.x, p.y, 2, 2, Color("8fd16a"))
		for p in [Vector2i(7, 5), Vector2i(11, 6), Vector2i(4, 8)]:
			_px(img, cell, p.x, p.y, Color("f2f2f2"))


static func _draw_trap(img: Image, cell: int, baited: bool) -> void:
	var wood := Color("7a5230")
	var dark := Color("4e331c")
	_rect(img, cell, 2, 3, 12, 1, dark)
	_rect(img, cell, 2, 14, 12, 1, dark)
	for x in [2, 5, 8, 11, 13]:
		_rect(img, cell, x, 3, 1, 12, wood)
	_rect(img, cell, 2, 2, 12, 1, wood)
	if baited:
		for p in [Vector2i(6, 11), Vector2i(9, 12), Vector2i(7, 9)]:
			_px(img, cell, p.x, p.y, Color("e23b3b"))
			_px(img, cell, p.x + 1, p.y, Color("c22b2b"))


static func _draw_shelter(img: Image) -> void:
	for y in range(3, 15):
		var half := int((y - 3) * 0.55) + 1
		for x in range(8 - half, 8 + half):
			var c := Color("7a5230") if (x + y) % 3 != 0 else Color("5e3e22")
			_px(img, SHELTER, x, y, c)
	for x in range(4, 12):
		_px(img, SHELTER, x, 3 + abs(x - 8) / 2, Color("3b8a35"))
	_rect(img, SHELTER, 7, 11, 2, 4, Color("2a1a0e"))


# --- pixel helpers --------------------------------------------------------

static func _px(img: Image, cell: int, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= T or y >= T:
		return
	img.set_pixel(cell * T + x, y, c)


static func _rect(img: Image, cell: int, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_px(img, cell, xx, yy, c)


## Big cut stones, staggered, with dark joints; a raised curb on the sides
## in the mask (1 north, 2 east, 4 south, 8 west).
static func _draw_cobbles(img: Image, cell: int, mask: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var joint := Color("4a453e")
	var stones := [Color("a39d91"), Color("958f83"), Color("aea89b"), Color("8b857a"), Color("9c968a")]
	for y in T:
		for x in T:
			_px(img, cell, x, y, joint)
	var rows := [[0, 5], [5, 5], [10, 6]]
	for r in rows.size():
		var y0: int = rows[r][0]
		var h: int = rows[r][1]
		var x := -3 if r % 2 == 1 else 0
		while x < T:
			var w := 5 + rng.randi() % 3
			var shade: Color = stones[rng.randi() % stones.size()]
			for yy in range(y0, y0 + h - 1):
				for xx in range(x, x + w - 1):
					if xx < 0 or xx >= T:
						continue
					var corner := (xx == x or xx == x + w - 2) and (yy == y0 or yy == y0 + h - 2)
					if corner:
						continue
					var c := shade
					if yy == y0 or xx == x:
						c = shade.lightened(0.12)
					elif yy == y0 + h - 2:
						c = shade.darkened(0.12)
					_px(img, cell, xx, yy, c)
			x += w
	var curb := Color("c9c3b4")
	var curb_dark := Color("6b655b")
	if mask & 1:
		_rect(img, cell, 0, 0, T, 2, curb)
		_rect(img, cell, 0, 2, T, 1, curb_dark)
	if mask & 4:
		_rect(img, cell, 0, T - 2, T, 2, curb)
		_rect(img, cell, 0, T - 3, T, 1, curb_dark)
	if mask & 8:
		_rect(img, cell, 0, 0, 2, T, curb)
		_rect(img, cell, 2, 0, 1, T, curb_dark)
	if mask & 2:
		_rect(img, cell, T - 2, 0, 2, T, curb)
		_rect(img, cell, T - 3, 0, 1, T, curb_dark)


static func _fill(img: Image, cell: int, base: Color, speck: Color, rng: RandomNumberGenerator, density: float) -> void:
	for y in T:
		for x in T:
			_px(img, cell, x, y, speck if rng.randf() < density else base)


static func _speckle(img: Image, cell: int, c: Color, rng: RandomNumberGenerator, density: float) -> void:
	for y in T:
		for x in T:
			if rng.randf() < density:
				_px(img, cell, x, y, c)


static func _disc(img: Image, cell: int, cx: float, cy: float, r: float, c: Color) -> void:
	for y in T:
		for x in T:
			var dx := x + 0.5 - cx
			var dy := y + 0.5 - cy
			if dx * dx + dy * dy <= r * r:
				_px(img, cell, x, y, c)
