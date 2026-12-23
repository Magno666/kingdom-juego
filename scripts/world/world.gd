class_name World
extends Node2D
## Map state: ground, objects and their remaining amounts, plus rendering
## (two TileMapLayers) and pathfinding (AStarGrid2D).

signal object_changed(cell: Vector2i, obj: int)
signal plans_changed

const TILE := PlaceholderArt.T
const BUSH_FRUIT := 3
const BUSH_REGROW_MINUTES := 2.0 * 24.0 * 60.0
## Veins last a long time: a tile is ~100 m of ground, not a handful of
## pick blows. (Rock and plants keep their small amounts.)
const VEIN := 1000
const START_AMOUNT := {
	TileTypes.Obj.TREE: 4,
	TileTypes.Obj.ROCK: 5,
	TileTypes.Obj.BUSH: BUSH_FRUIT,
	TileTypes.Obj.FLINT: 3 * VEIN,
	TileTypes.Obj.CLAY: 6 * VEIN,
	TileTypes.Obj.VINE: 3,
	TileTypes.Obj.HERB: 2,
	TileTypes.Obj.HIVE: 2,
	TileTypes.Obj.ORE_COPPER: 4 * VEIN,
	TileTypes.Obj.ORE_TIN: 3 * VEIN,
	TileTypes.Obj.OBSIDIAN: 3 * VEIN,
	TileTypes.Obj.COAL: 5 * VEIN,
	TileTypes.Obj.SULFUR: 3 * VEIN,
	TileTypes.Obj.RESIN_TREE: 2,
	TileTypes.Obj.QUINA_TREE: 2,
	TileTypes.Obj.SALT_CRUST: 4 * VEIN,
	TileTypes.Obj.KAOLIN: 6 * VEIN,
	TileTypes.Obj.ORE_IRON: 5 * VEIN,
	TileTypes.Obj.LIMESTONE: 5 * VEIN,
	TileTypes.Obj.QUARTZ: 3 * VEIN,
	TileTypes.Obj.MAGNETITE: 3 * VEIN,
	TileTypes.Obj.SALTPETER: 4 * VEIN,
}
## Plants that are harvested whole and grow back.
const REGROW_MINUTES := {
	TileTypes.Obj.BUSH: BUSH_REGROW_MINUTES,
	TileTypes.Obj.VINE: 1.0 * 24.0 * 60.0,
	TileTypes.Obj.HERB: 3.0 * 24.0 * 60.0,
	TileTypes.Obj.HIVE: 4.0 * 24.0 * 60.0,
	TileTypes.Obj.RESIN_TREE: 3.0 * 24.0 * 60.0,
	TileTypes.Obj.QUINA_TREE: 4.0 * 24.0 * 60.0,
}
const PLANT_GROW_MINUTES := 3.0 * 24.0 * 60.0
## Felled trees sprout again from the stump; saplings you plant grow faster.
const STUMP_REGROW_MINUTES := 8.0 * 24.0 * 60.0
const SAPLING_GROW_MINUTES := 5.0 * 24.0 * 60.0
## Deposits that give one unit per action and then disappear.
const DEPLETES := [
	TileTypes.Obj.ROCK, TileTypes.Obj.FLINT, TileTypes.Obj.CLAY, TileTypes.Obj.ORE_COPPER, TileTypes.Obj.ORE_TIN,
	TileTypes.Obj.OBSIDIAN, TileTypes.Obj.COAL, TileTypes.Obj.SULFUR, TileTypes.Obj.SALT_CRUST, TileTypes.Obj.KAOLIN,
	TileTypes.Obj.ORE_IRON, TileTypes.Obj.LIMESTONE, TileTypes.Obj.QUARTZ, TileTypes.Obj.MAGNETITE, TileTypes.Obj.SALTPETER,
]

const PLAN_MOAT := -1
const PLAN_PLANT := -2
const PLAN_ROAD := -3
const PLAN_TREE := -4
## Clear the ground: uproot trees, vines and bushes (and keep what they give).
const PLAN_CLEAR := -5
## What clearing removes before building, and what it gives.
const CLEARABLE := {
	TileTypes.Obj.TREE: "wood", TileTypes.Obj.VINE: "fiber", TileTypes.Obj.BUSH: "fruit",
	TileTypes.Obj.HERB: "herbs", TileTypes.Obj.SAPLING: "", TileTypes.Obj.STUMP: "wood",
	TileTypes.Obj.RESIN_TREE: "hard_resin", TileTypes.Obj.QUINA_TREE: "quina",
}
## Felled trees that give wood besides what they carry.
const CLEAR_WOOD := {TileTypes.Obj.RESIN_TREE: 3, TileTypes.Obj.QUINA_TREE: 3}
## Felling and uprooting one tile.
const CLEAR_MINUTES := 60.0
## Complex types that make things grow faster inside them (tended).
## Fields and woodlots: tended, things grow this much faster. Workshops:
## tools at hand, so crafting is faster. Capture grounds: bait trails make
## traps, corrals and cages smell from farther.
## Bases: resting inside is faster. Capture grounds also tame faster.
const ZONE_BONUS := {"crops": 1.5, "wood": 1.5, "workshop": 1.5, "capture": 1.5, "base": 1.5}
## How far from a workshop still counts as working in it.
const WORKSHOP_REACH := 3
const BOATS := [TileTypes.Obj.BOAT_RAFT, TileTypes.Obj.BOAT_CANOE, TileTypes.Obj.BOAT_SAIL, TileTypes.Obj.BOAT_STEAM]
## Things built on the water by the shore.
const ON_WATER := [TileTypes.Obj.BOAT_RAFT, TileTypes.Obj.BOAT_CANOE, TileTypes.Obj.WATERWHEEL, TileTypes.Obj.BOAT_SAIL, TileTypes.Obj.BOAT_STEAM]
## Walking on a road is this much faster.
const ROAD_SPEED := 1.6
const WALLS := [TileTypes.Obj.PALISADE, TileTypes.Obj.STONE_WALL, TileTypes.Obj.MORTAR_WALL]
const G := TileTypes.Ground
const O := TileTypes.Obj

var width := 0
var height := 0
var spawn := Vector2i.ZERO
var fires: Array[Vector2i] = []
var shelters: Array[Vector2i] = []
var totems: Array[Vector2i] = []
## Your watchtowers: they see far, always, and shoot at warriors near them.
var towers: Array[Vector2i] = []
## Furnaces and charcoal kilns (each should have a person by it).
var stations: Array[Vector2i] = []

var _ground := PackedByteArray()
var _region := PackedByteArray()
var _obj := PackedByteArray()
var _amount := PackedInt32Array()
var _regrow := {}
## Planned constructions: cell -> kind (an Obj, or PLAN_MOAT).
var plans := {}
## Gates: cell -> open (true/false). Closed gates stop every animal.
var gate_open := {}
## Tiles of moat you dug (they may be full of water).
var moats := {}
var _astar := AStarGrid2D.new()
## Monkeys move through the canopy: trees and bushes don't block them.
var _climb := AStarGrid2D.new()
## Your own creatures: closed gates open for them (and close behind).
var _climb_ally := AStarGrid2D.new()
## Boats move on water.
var _water := AStarGrid2D.new()
var _ground_layer: TileMapLayer
var _obj_layer: TileMapLayer
## Islands in the Bitter Sea: [center, radius] (the Thousand Islands).
var islands: Array = []
## Your marked complexes (fields and woodlots make plants grow faster).
var complexes: Complexes


func generate(w: int, h: int, seed: int) -> void:
	var data := WorldGen.generate(w, h, seed)
	width = w
	height = h
	_ground = data["ground"]
	_obj = data["obj"]
	_amount = data["amount"]
	spawn = data["spawn"]
	_region = data["region"]
	_build()
	add_islands()


func save_state() -> Dictionary:
	return {
		"width": width, "height": height, "spawn": spawn, "region": _region,
		"ground": _ground, "obj": _obj, "amount": _amount, "regrow": _regrow,
		"plans": plans, "gates": gate_open, "moats": moats, "islands": islands, "veins": VEIN,
	}


func load_state(d: Dictionary) -> void:
	width = d["width"]
	height = d["height"]
	spawn = d["spawn"]
	_ground = d["ground"]
	_obj = d["obj"]
	_amount = d["amount"]
	_regrow = d["regrow"]
	_region = d.get("region", PackedByteArray())
	if _region.size() != width * height:
		_region.resize(width * height)
	plans = d.get("plans", {})
	gate_open = d.get("gates", {})
	moats = d.get("moats", {})
	_build()
	# Saves from before long veins: refilled once (see refill_veins).
	needs_vein_refill = int(d.get("veins", 1)) < VEIN
	# Saves from before the Thousand Islands get their islands now.
	if d.has("islands"):
		islands = d["islands"]
	else:
		add_islands()


var needs_vein_refill := false


## Every mineral deposit of the world back to full: the ones left get the new
## size, and the ones you emptied come back where the ground is still free
## (the world is made from the same seed, so they're where they always were).
func refill_veins(seed: int) -> int:
	var orig: PackedByteArray = WorldGen.generate(width, height, seed)["obj"]
	var back := 0
	for i in _obj.size():
		var o0: int = orig[i]
		var now: int = _obj[i]
		if now in DEPLETES and now != O.ROCK:
			_amount[i] = maxi(_amount[i], START_AMOUNT.get(now, 1))
		elif o0 in DEPLETES and o0 != O.ROCK and now == O.NONE:
			var c := Vector2i(i % width, i / width)
			if plans.has(c):
				continue
			set_obj(c, o0)
			back += 1
	needs_vein_refill = false
	return back


func _build() -> void:
	fires.clear()
	shelters.clear()
	totems.clear()
	towers.clear()
	stations.clear()
	for y in height:
		for x in width:
			var o := _obj[y * width + x]
			if o == O.FIRE:
				fires.append(Vector2i(x, y))
			elif o == O.SHELTER:
				shelters.append(Vector2i(x, y))
			elif o == O.TOTEM:
				totems.append(Vector2i(x, y))
			elif o == O.WATCHTOWER:
				towers.append(Vector2i(x, y))
			elif o == O.FURNACE or o == O.KILN:
				stations.append(Vector2i(x, y))
	var w := width
	var h := height
	var tileset := _make_tileset()
	_ground_layer = TileMapLayer.new()
	_ground_layer.tile_set = tileset
	add_child(_ground_layer)
	_obj_layer = TileMapLayer.new()
	_obj_layer.tile_set = tileset
	add_child(_obj_layer)

	_astar.region = Rect2i(0, 0, w, h)
	_astar.cell_size = Vector2.ONE
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	_climb.region = _astar.region
	_climb.cell_size = Vector2.ONE
	_climb.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_climb.update()
	_climb_ally.region = _astar.region
	_climb_ally.cell_size = Vector2.ONE
	_climb_ally.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_climb_ally.update()
	_water.region = _astar.region
	_water.cell_size = Vector2.ONE
	_water.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_water.update()
	for y in h:
		for x in w:
			var c := Vector2i(x, y)
			_paint(c)
			_update_solid(c)


func _make_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	var src := TileSetAtlasSource.new()
	src.texture = PlaceholderArt.build_atlas()
	src.texture_region_size = Vector2i(TILE, TILE)
	for i in PlaceholderArt.COUNT:
		src.create_tile(Vector2i(i, 0))
	ts.add_source(src, 0)
	return ts


# --- queries --------------------------------------------------------------

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func region_at(c: Vector2i) -> int:
	return _region[_i(c)] if in_bounds(c) and _region.size() > 0 else 0


func ground_at(c: Vector2i) -> int:
	return _ground[_i(c)] if in_bounds(c) else G.WATER


func obj_at(c: Vector2i) -> int:
	return _obj[_i(c)] if in_bounds(c) else O.NONE


func amount_at(c: Vector2i) -> int:
	return _amount[_i(c)] if in_bounds(c) else 0


func is_walkable(c: Vector2i) -> bool:
	if not in_bounds(c):
		return false
	var g := _ground[_i(c)]
	if g == G.WATER or g == G.MOAT or g == G.SNOW:
		return false
	var o := _obj[_i(c)]
	return o == O.NONE or o == O.STUMP or o == O.GATE or o == O.SAPLING


func is_climbable(c: Vector2i) -> bool:
	if not in_bounds(c):
		return false
	var g := _ground[_i(c)]
	if g == G.WATER or g == G.MOAT or g == G.SNOW:
		return false
	var o := _obj[_i(c)]
	if o == O.GATE:
		return gate_open.get(c, true)
	return o != O.ROCK and o != O.FIRE and o != O.SHELTER and o != O.TOTEM and o != O.HUT \
		and o != O.ORE_COPPER and o != O.ORE_TIN and o != O.KILN and o != O.FURNACE and o != O.COAL \
		and o != O.ORE_IRON and o != O.LIMESTONE and o != O.MAGNETITE and o != O.CANNON and o != O.STEAM_ENGINE \
		and o != O.WATCHTOWER and o != O.LAMP \
		and not (o in WALLS)


func can_build_at(c: Vector2i) -> bool:
	return is_walkable(c) and _obj[_i(c)] != O.GATE


## Adds plans along cells; returns how many were accepted.
## With clear = true, cells with trees, vines or bushes are accepted too:
## whoever builds there fells and uproots them first.
func add_plans(cells: Array[Vector2i], kind: int, clear := false) -> int:
	var n := 0
	for c in cells:
		if plans.has(c) and not (kind != PLAN_CLEAR and plans[c] == PLAN_CLEAR):
			continue
		if can_build_at(c) and kind != PLAN_CLEAR:
			plans[c] = kind
			n += 1
		elif clear and in_bounds(c) and CLEARABLE.has(obj_at(c)):
			plans[c] = kind
			n += 1
	plans_changed.emit()
	return n


## A plan that first needs the ground cleared.
func needs_clearing(c: Vector2i) -> bool:
	if not plans.has(c):
		return false
	var o := obj_at(c)
	if plans[c] == PLAN_CLEAR:
		return CLEARABLE.has(o)
	return CLEARABLE.has(o) and o != O.STUMP and o != O.SAPLING


## Fells and uproots what's on a planned tile; the plan stays (a clearing
## plan is done). Returns {item: amount} of what it gave.
func clear_for_plan(c: Vector2i) -> Dictionary:
	var o := obj_at(c)
	var kind: int = plans.get(c, PLAN_CLEAR)
	var item: String = CLEARABLE.get(o, "")
	var amt := amount_at(c)
	if o == O.STUMP:
		amt = 1
	set_obj(c, O.NONE)
	if kind != PLAN_CLEAR:
		plans[c] = kind
	plans_changed.emit()
	var got := {item: amt} if item != "" and amt > 0 else {}
	if CLEAR_WOOD.has(o):
		got["wood"] = got.get("wood", 0) + int(CLEAR_WOOD[o])
	return got


const ISLANDS := 10


## The Thousand Islands: green islets scattered over the Bitter Sea, well
## off the coast (only a seagoing ship gets there). Always the same ones.
func add_islands() -> void:
	islands.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + width * 7 + height
	var x0 := int(width * 0.945)
	var x1 := width - 6
	for k in ISLANDS:
		var placed := false
		for tries in 40:
			var r := 6 if k == 0 else rng.randi_range(3, 5)
			var c := Vector2i(rng.randi_range(x0 + r, maxi(x0 + r, x1 - r)),
				int(height * (0.06 + 0.88 * (k + rng.randf()) / ISLANDS)))
			if not _open_sea(c, r + 3):
				continue
			var ok := true
			for o in islands:
				if Vector2(o[0]).distance_to(Vector2(c)) < float(o[1] + r + 4):
					ok = false
			if not ok:
				continue
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var n := c + Vector2i(dx, dy)
					var d := Vector2(dx, dy).length() + rng.randf_range(-0.5, 0.5)
					if d > r or not in_bounds(n):
						continue
					_ground[_i(n)] = G.SAND if d > r - 1.2 else G.GRASS
					var roll := rng.randf()
					_obj[_i(n)] = O.TREE if roll < 0.18 and d < r - 1.5 else (O.BUSH if roll < 0.24 and d < r - 1.0 else O.NONE)
					_amount[_i(n)] = START_AMOUNT.get(_obj[_i(n)], 0)
					_paint(n)
					_update_solid(n)
			islands.append([c, r])
			placed = true
			break
		if not placed:
			continue


func _open_sea(c: Vector2i, r: int) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var n := c + Vector2i(dx, dy)
			if not in_bounds(n) or _ground[_i(n)] != G.WATER or region_at(n) != WorldGen.R.SEA:
				return false
	return true


## Power for furnaces: a waterwheel on the river, or a steam engine anywhere.
func powered(c: Vector2i, r: int) -> bool:
	return near(c, O.WATERWHEEL, r) or near(c, O.STEAM_ENGINE, r)


## Inside one of your complexes of this type.
func in_zone(c: Vector2i, zone: String) -> bool:
	if complexes == null:
		return false
	for cx in complexes.list:
		if cx["type"] == zone and (cx["rect"] as Rect2i).has_point(c):
			return true
	return false


## Speed bonus of a complex type at a cell (1.0 if none).
func zone_factor(c: Vector2i, zone: String) -> float:
	if complexes == null:
		return 1.0
	for cx in complexes.list:
		if cx["type"] == zone and (cx["rect"] as Rect2i).grow(WORKSHOP_REACH if zone == "workshop" else 0).has_point(c):
			return float(ZONE_BONUS[zone])
	return 1.0


## How long something takes to grow here: faster inside a field or woodlot.
func grow_time(c: Vector2i, minutes: float, zone: String) -> float:
	return minutes / zone_factor(c, zone)


func remove_plan(c: Vector2i) -> void:
	plans.erase(c)
	plans_changed.emit()


func clear_plans() -> void:
	plans.clear()
	plans_changed.emit()


## Sows a seed: a fruit bush that bears fruit after a few days.
func plant(c: Vector2i) -> void:
	set_obj(c, O.BUSH, 0)
	_regrow[c] = grow_time(c, PLANT_GROW_MINUTES, "crops")


## Reforest: a sapling that becomes a tree in a few days.
func plant_tree(c: Vector2i) -> void:
	set_obj(c, O.SAPLING)
	_regrow[c] = grow_time(c, SAPLING_GROW_MINUTES, "wood")


## Moat tiles that hold water (where boas can live).
func wet_moats() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in moats.keys():
		if ground_at(c) == G.WATER:
			out.append(c)
	return out


func set_gate(c: Vector2i, open: bool) -> void:
	gate_open[c] = open
	_paint(c)
	_update_solid(c)
	object_changed.emit(c, O.GATE)


## Digs a moat tile; it fills with water if it touches water (and spreads
## the water to dry moat next to it).
func dig_moat(c: Vector2i) -> void:
	_obj[_i(c)] = O.NONE
	_ground[_i(c)] = G.MOAT
	moats[c] = true
	_paint(c)
	_update_solid(c)
	for n in [c + Vector2i.LEFT, c + Vector2i.RIGHT, c + Vector2i.UP, c + Vector2i.DOWN]:
		if ground_at(n) == G.WATER:
			_flood(c)
			break
	object_changed.emit(c, O.NONE)


func _flood(start: Vector2i) -> void:
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		if not in_bounds(c) or _ground[_i(c)] != G.MOAT:
			continue
		_ground[_i(c)] = G.WATER
		_paint(c)
		_update_solid(c)
		for n in [c + Vector2i.LEFT, c + Vector2i.RIGHT, c + Vector2i.UP, c + Vector2i.DOWN]:
			queue.append(n)


## Straight line of cells with no diagonal gaps (so walls really close).
static func line_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [a]
	var c := a
	while c != b:
		var dx := b.x - c.x
		var dy := b.y - c.y
		if absi(dx) >= absi(dy):
			c.x += signi(dx)
		else:
			c.y += signi(dy)
		out.append(c)
	return out


func near(c: Vector2i, o: int, r: int) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if obj_at(c + Vector2i(dx, dy)) == o:
				return true
	return false


func neighbors8(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var n := c + Vector2i(dx, dy)
			if (dx != 0 or dy != 0) and in_bounds(n):
				out.append(n)
	return out


## Path including the start cell; empty if unreachable.
## A search with no way through crosses the whole 512² map (seconds on a
## phone). Remember recent failures between the same areas for a little
## while; any change to the ground forgets them.
const NO_PATH_MS := 20000
var _no_path := {}


func _no_path_key(grid: int, from: Vector2i, to: Vector2i) -> int:
	# The exact start and the exact goal: a river can split any area.
	return grid + (from.x << 2) + (from.y << 12) + (to.x << 22) + (to.y << 32)


func _search(grid: int, g: AStarGrid2D, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var key := _no_path_key(grid, from, to)
	var now := Time.get_ticks_msec()
	if _no_path.get(key, 0) > now:
		return []
	var p := g.get_id_path(from, to)
	# Only a real "no way through" is remembered: asking for a solid cell
	# (water, a wall) fails at once and says nothing about the cells around it.
	if p.is_empty() and not g.is_point_solid(from) and not g.is_point_solid(to):
		_no_path[key] = now + NO_PATH_MS
	return p


func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not in_bounds(from) or not in_bounds(to):
		return []
	return _search(0, _astar, from, to)


func find_climb_path(from: Vector2i, to: Vector2i, ally := false) -> Array[Vector2i]:
	if not in_bounds(from) or not in_bounds(to):
		return []
	return _search(2 if ally else 1, _climb_ally if ally else _climb, from, to)


## Passable for a creature: yours go through closed gates, others don't.
func is_passable(c: Vector2i, ally: bool) -> bool:
	if ally and in_bounds(c) and _obj[_i(c)] == O.GATE:
		return true
	return is_climbable(c)


# --- mutation -------------------------------------------------------------

func set_obj(c: Vector2i, o: int, amt: int = -1) -> void:
	var i := _i(c)
	if _obj[i] == O.FIRE:
		fires.erase(c)
	if _obj[i] == O.SHELTER:
		shelters.erase(c)
	if _obj[i] == O.GATE:
		gate_open.erase(c)
	if _obj[i] == O.TOTEM:
		totems.erase(c)
	if _obj[i] == O.WATCHTOWER:
		towers.erase(c)
	if _obj[i] == O.FURNACE or _obj[i] == O.KILN:
		stations.erase(c)
	_obj[i] = o
	_amount[i] = START_AMOUNT.get(o, 0) if amt < 0 else amt
	if o == O.FIRE:
		fires.append(c)
	if o == O.WATCHTOWER:
		towers.append(c)
	if o == O.FURNACE or o == O.KILN:
		stations.append(c)
	if o == O.SHELTER:
		shelters.append(c)
	if o == O.GATE:
		# New gates start closed: yours pass, outsiders don't.
		gate_open[c] = false
	if o == O.TOTEM:
		totems.append(c)
	plans.erase(c)
	_regrow.erase(c)
	_paint(c)
	_update_solid(c)
	object_changed.emit(c, o)


## Sets the stored amount (e.g. bait in a trap) and repaints.
func set_amount(c: Vector2i, amt: int) -> void:
	_amount[_i(c)] = amt
	_paint(c)


## Takes one unit from a tree or deposit, or the whole harvest of a plant
## (which then grows back). Returns the amount gained.
func take(c: Vector2i) -> int:
	var i := _i(c)
	var o := _obj[i]
	if o == O.TREE:
		_amount[i] -= 1
		if _amount[i] <= 0:
			set_obj(c, O.STUMP)
			_regrow[c] = grow_time(c, STUMP_REGROW_MINUTES, "wood")
		return 1
	if o in DEPLETES:
		_amount[i] -= 1
		if _amount[i] <= 0:
			set_obj(c, O.NONE)
		return 1
	if REGROW_MINUTES.has(o):
		var got := _amount[i]
		if got > 0:
			_amount[i] = 0
			_regrow[c] = grow_time(c, REGROW_MINUTES[o], "crops") if o == O.BUSH else REGROW_MINUTES[o]
			_paint(c)
		return got
	return 0


func advance(minutes: float) -> void:
	for c in _regrow.keys():
		_regrow[c] -= minutes
		if _regrow[c] <= 0.0:
			_regrow.erase(c)
			var o := obj_at(c)
			if (o == O.STUMP or o == O.SAPLING) and plans.has(c):
				pass  # You're building or clearing here: it doesn't grow back.
			elif o == O.STUMP or o == O.SAPLING:
				set_obj(c, O.TREE)
			elif REGROW_MINUTES.has(o):
				_amount[_i(c)] = START_AMOUNT[o]
				_paint(c)


# --- internals ------------------------------------------------------------

func _i(c: Vector2i) -> int:
	return c.y * width + c.x


func _update_solid(c: Vector2i) -> void:
	# A cell that closes can't open a way: remembered failures still hold.
	if (_astar.is_point_solid(c) and is_walkable(c)) or (_climb.is_point_solid(c) and is_climbable(c)) \
			or (_climb_ally.is_point_solid(c) and is_passable(c, true)) or (_water.is_point_solid(c) and is_navigable(c)):
		_no_path.clear()
	_astar.set_point_solid(c, not is_walkable(c))
	_climb.set_point_solid(c, not is_climbable(c))
	_climb_ally.set_point_solid(c, not is_passable(c, true))
	_water.set_point_solid(c, not is_navigable(c))


## Water a boat can move on (river, lakes, delta, sea, flooded moat).
func is_navigable(c: Vector2i) -> bool:
	return in_bounds(c) and _ground[_i(c)] == G.WATER and _obj[_i(c)] != O.WATERWHEEL


func find_water_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not in_bounds(from) or not in_bounds(to):
		return []
	return _water.get_id_path(from, to)


## A water tile on the shore (with land next to it) where a boat can be built.
func can_launch_at(c: Vector2i) -> bool:
	if not is_navigable(c) or _obj[_i(c)] != O.NONE:
		return false
	for n in neighbors8(c):
		if is_walkable(n):
			return true
	return false


func set_ground(c: Vector2i, g: int) -> void:
	var was := _ground[_i(c)]
	_ground[_i(c)] = g
	_paint(c)
	if (was == G.ROAD) != (g == G.ROAD):
		# The causeway's curbs next to it change.
		for n in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			if in_bounds(c + n) and _ground[_i(c + n)] == G.ROAD:
				_paint(c + n)
	_update_solid(c)


func _paint(c: Vector2i) -> void:
	var g := _ground[_i(c)]
	var g_tile := PlaceholderArt.GRASS_A
	match g:
		G.GRASS:
			g_tile = PlaceholderArt.GRASS_B if (c.x * 7 + c.y * 13) % 9 == 0 else PlaceholderArt.GRASS_A
		G.MUD:
			g_tile = PlaceholderArt.MUD
		G.WATER:
			g_tile = PlaceholderArt.WATER
		G.SAND:
			g_tile = PlaceholderArt.SAND
		G.MOAT:
			g_tile = PlaceholderArt.MOAT
		G.PLAIN:
			g_tile = PlaceholderArt.PLAIN
		G.ASH:
			g_tile = PlaceholderArt.ASH
		G.ROCKY:
			g_tile = PlaceholderArt.ROCKY
		G.SNOW:
			g_tile = PlaceholderArt.SNOW
		G.SALT:
			g_tile = PlaceholderArt.SALT
		G.DRYLAND:
			g_tile = PlaceholderArt.DRYLAND
		G.COLD:
			g_tile = PlaceholderArt.COLD
		G.ROAD:
			var mask := 0
			for k in 4:
				var n: Vector2i = c + [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][k]
				if in_bounds(n) and _ground[_i(n)] != G.ROAD:
					mask |= 1 << k
			g_tile = PlaceholderArt.ROAD if mask == 0 else PlaceholderArt.ROAD_EDGE + mask
		G.RED:
			g_tile = PlaceholderArt.RED
	_ground_layer.set_cell(c, 0, Vector2i(g_tile, 0))

	var o_tile := -1
	match _obj[_i(c)]:
		O.TREE:
			o_tile = PlaceholderArt.TREE
		O.STUMP:
			o_tile = PlaceholderArt.STUMP
		O.SAPLING:
			o_tile = PlaceholderArt.SAPLING
		O.QUINA_TREE:
			o_tile = PlaceholderArt.QUINA_TREE
		O.ANTHILL:
			o_tile = PlaceholderArt.ANTHILL
		O.TERMITE_MOUND:
			o_tile = PlaceholderArt.TERMITE_MOUND
		O.ROCK:
			o_tile = PlaceholderArt.ROCK
		O.BUSH:
			o_tile = PlaceholderArt.BUSH_FRUIT if _amount[_i(c)] > 0 else PlaceholderArt.BUSH_EMPTY
		O.FIRE:
			o_tile = PlaceholderArt.FIRE
		O.SHELTER:
			o_tile = PlaceholderArt.SHELTER
		O.TRAP:
			o_tile = PlaceholderArt.TRAP_BAITED if _amount[_i(c)] > 0 else PlaceholderArt.TRAP
		O.FLINT:
			o_tile = PlaceholderArt.FLINT
		O.CLAY:
			o_tile = PlaceholderArt.CLAY_PIT
		O.VINE:
			o_tile = PlaceholderArt.VINE if _amount[_i(c)] > 0 else PlaceholderArt.VINE_EMPTY
		O.HERB:
			o_tile = PlaceholderArt.HERB if _amount[_i(c)] > 0 else PlaceholderArt.HERB_EMPTY
		O.PALISADE:
			o_tile = PlaceholderArt.PALISADE
		O.STONE_WALL:
			o_tile = PlaceholderArt.STONE_WALL
		O.GATE:
			o_tile = PlaceholderArt.GATE_OPEN if gate_open.get(c, true) else PlaceholderArt.GATE_CLOSED
		O.TOTEM:
			o_tile = PlaceholderArt.TOTEM
		O.CORRAL:
			o_tile = PlaceholderArt.CORRAL_BAITED if _amount[_i(c)] > 0 else PlaceholderArt.CORRAL
		O.CAGE:
			o_tile = PlaceholderArt.CAGE_BAITED if _amount[_i(c)] > 0 else PlaceholderArt.CAGE
		O.HIVE:
			o_tile = PlaceholderArt.HIVE if _amount[_i(c)] > 0 else PlaceholderArt.HIVE_EMPTY
		O.HUT:
			o_tile = PlaceholderArt.HUT
		O.ORE_COPPER:
			o_tile = PlaceholderArt.ORE_COPPER
		O.ORE_TIN:
			o_tile = PlaceholderArt.ORE_TIN
		O.KILN:
			o_tile = PlaceholderArt.KILN
		O.FURNACE:
			o_tile = PlaceholderArt.FURNACE
		O.OBSIDIAN:
			o_tile = PlaceholderArt.OBSIDIAN
		O.COAL:
			o_tile = PlaceholderArt.COAL
		O.SULFUR:
			o_tile = PlaceholderArt.SULFUR
		O.RESIN_TREE:
			o_tile = PlaceholderArt.RESIN_TREE if _amount[_i(c)] > 0 else PlaceholderArt.RESIN_TREE_EMPTY
		O.SALT_CRUST:
			o_tile = PlaceholderArt.SALT_CRUST
		O.KAOLIN:
			o_tile = PlaceholderArt.KAOLIN
		O.BOAT_RAFT:
			o_tile = PlaceholderArt.BOAT_RAFT
		O.BOAT_CANOE:
			o_tile = PlaceholderArt.BOAT_CANOE
		O.ORE_IRON:
			o_tile = PlaceholderArt.ORE_IRON
		O.LIMESTONE:
			o_tile = PlaceholderArt.LIMESTONE
		O.WATERWHEEL:
			o_tile = PlaceholderArt.WATERWHEEL
		O.STEAM_ENGINE:
			o_tile = PlaceholderArt.STEAM_ENGINE
		O.WATCHTOWER:
			o_tile = PlaceholderArt.WATCHTOWER
		O.LAMP:
			o_tile = PlaceholderArt.LAMP
		O.BOAT_SAIL:
			o_tile = PlaceholderArt.BOAT_SAIL
		O.BOAT_STEAM:
			o_tile = PlaceholderArt.BOAT_STEAM
		O.MORTAR_WALL:
			o_tile = PlaceholderArt.MORTAR_WALL
		O.QUARTZ:
			o_tile = PlaceholderArt.QUARTZ
		O.MAGNETITE:
			o_tile = PlaceholderArt.MAGNETITE
		O.SALTPETER:
			o_tile = PlaceholderArt.SALTPETER
		O.CANNON:
			o_tile = PlaceholderArt.CANNON
	if o_tile < 0:
		_obj_layer.erase_cell(c)
	else:
		_obj_layer.set_cell(c, 0, Vector2i(o_tile, 0))
