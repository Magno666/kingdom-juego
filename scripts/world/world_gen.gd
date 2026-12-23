class_name WorldGen
extends RefCounted
## Procedural continent with the run's fixed geography (docs/CIVILIZACIONES.md):
## jungle in the middle, icy mountains to the north (the only copper) with the
## far mountain to the north-west (the only tin), northern plains beyond,
## volcanic Black Stone Land to the west, the Living Salt Desert further west,
## the Great Caiman River flowing from the mountains to the delta and the
## Bitter Sea in the east, the Resin Valley south of the river and the cold
## Green End in the deep south. Each region only has its own resources.
## Shapes change every game; the order never does.

enum R {
	JUNGLE, PLAINS, MOUNTAIN, FAR_MOUNTAIN, VOLCANIC, SALT_DESERT,
	DELTA, SEA, RESIN_VALLEY, COLD_FOREST, CANYON, BAMBOO, RED_LANDS,
}

const REGION_NAMES := {
	R.JUNGLE: "la Selva", R.PLAINS: "las Llanuras del Norte", R.MOUNTAIN: "las Montañas Heladas",
	R.FAR_MOUNTAIN: "la Montaña Lejana", R.VOLCANIC: "la Tierra de la Piedra Negra",
	R.SALT_DESERT: "el Desierto de la Sal Viva", R.DELTA: "el Delta", R.SEA: "el Mar de Agua Amarga",
	R.RESIN_VALLEY: "el Valle de la Resina", R.COLD_FOREST: "el Fin Verde", R.CANYON: "el Cañón Blanco",
	R.BAMBOO: "el Valle de los Bambúes", R.RED_LANDS: "las Tierras Rojas",
}

const SPAWN_MIN_WATER_DIST := 10
const SPAWN_MAX_WATER_DIST := 26
const MIN_COPPER := 8
const MIN_TIN := 3

const G := TileTypes.Ground
const O := TileTypes.Obj

var w: int
var h: int
var rng := RandomNumberGenerator.new()
var ground := PackedByteArray()
var obj := PackedByteArray()
var amount := PackedInt32Array()
var region := PackedByteArray()
var spawn := Vector2i.ZERO
var _seed: int
var _warp_u := FastNoiseLite.new()
var _warp_v := FastNoiseLite.new()
var _elev := FastNoiseLite.new()
var _moist := FastNoiseLite.new()
var _stone := FastNoiseLite.new()
var _peaks := FastNoiseLite.new()
var _river := FastNoiseLite.new()


static func generate(width: int, height: int, seed: int) -> Dictionary:
	var gen := WorldGen.new(width, height, seed)
	gen.run()
	return {
		"ground": gen.ground, "obj": gen.obj, "amount": gen.amount,
		"spawn": gen.spawn, "region": gen.region,
	}


static func region_name(r: int) -> String:
	return REGION_NAMES.get(r, "tierras desconocidas")


func _init(width: int, height: int, seed: int) -> void:
	w = width
	h = height
	_seed = seed
	rng.seed = seed
	ground.resize(w * h)
	obj.resize(w * h)
	amount.resize(w * h)
	region.resize(w * h)
	var k := 0
	for n in [_warp_u, _warp_v, _elev, _moist, _stone, _peaks, _river]:
		n.seed = seed + k * 101
		k += 1
	# Region borders wiggle at the scale of the map.
	var s := 96.0 / float(maxi(w, 96))
	_warp_u.frequency = 0.024 * s
	_warp_v.frequency = 0.024 * s
	_elev.frequency = 0.035
	_elev.fractal_octaves = 3
	_moist.frequency = 0.06
	_stone.frequency = 0.09
	_peaks.frequency = 0.08
	_river.frequency = 0.03


func run() -> void:
	_regions()
	_rivers()
	_banks()
	_objects()
	_trails()
	spawn = _pick_spawn()
	_starter_clearing()
	_guarantee_ores()


func _i(c: Vector2i) -> int:
	return c.y * w + c.x


func _in(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h


# --- regions and ground ---------------------------------------------------

func _region_at(x: int, y: int) -> int:
	var u := float(x) / w + _warp_u.get_noise_2d(x, y) * 0.035
	var v := float(y) / h + _warp_v.get_noise_2d(x, y) * 0.035
	if u > 0.92:
		return R.SEA
	if u < 0.1:
		return R.SALT_DESERT
	if v > 0.22 and v < 0.32:
		return R.FAR_MOUNTAIN if u < 0.3 else R.MOUNTAIN
	if v <= 0.22:
		return R.PLAINS
	# Far to the southwest, past the volcanic land: the False God's realm.
	if u < 0.32 and v > 0.68:
		return R.RED_LANDS
	if u < 0.3:
		return R.VOLCANIC
	if v > 0.84:
		return R.COLD_FOREST
	if v > 0.66:
		return R.RESIN_VALLEY
	if u > 0.8 and v > 0.5:
		return R.DELTA
	if u > 0.62 and u < 0.72 and v > 0.33 and v < 0.42:
		return R.CANYON
	if u > 0.42 and u < 0.52 and v > 0.32 and v < 0.37:
		return R.BAMBOO
	return R.JUNGLE


func _regions() -> void:
	for y in h:
		for x in w:
			var i := y * w + x
			var r := _region_at(x, y)
			region[i] = r
			var g := G.GRASS
			match r:
				R.SEA:
					g = G.WATER
				R.SALT_DESERT:
					g = G.SALT
				R.MOUNTAIN, R.FAR_MOUNTAIN:
					g = G.SNOW if _peaks.get_noise_2d(x, y) > 0.38 else G.ROCKY
				R.PLAINS:
					g = G.PLAIN
				R.VOLCANIC:
					g = G.ASH
				R.COLD_FOREST:
					g = G.COLD
				R.CANYON:
					g = G.DRYLAND
				R.RED_LANDS:
					g = G.RED if _elev.get_noise_2d(x, y) > -0.4 else G.WATER
				R.DELTA:
					g = G.WATER if _elev.get_noise_2d(x, y) > 0.22 else G.MUD
				_:
					if _elev.get_noise_2d(x, y) < -0.48:
						g = G.WATER
			ground[i] = g


## The Great Caiman River: born in the mountains, south through the jungle,
## then east to the delta and the sea. Plus a few tributaries.
func _rivers() -> void:
	var main_start := Vector2(w * 0.42, h * 0.3)
	var bend := Vector2(w * 0.46, h * 0.62)
	var mouth := Vector2(w * 0.95, h * 0.62)
	var width := maxf(2.0, w / 160.0)
	_carve(main_start, bend, width, 0.0)
	_carve(bend, mouth, width + 0.5, 1.0)
	var trib_u := [0.58, 0.72, 0.34]
	for k in 3:
		var u: float = trib_u[k]
		var start := Vector2(w * u, h * 0.3)
		var end := Vector2(w * (u * 0.5 + 0.23), h * 0.62) if k != 2 else bend
		_carve(start, end, maxf(1.0, width * 0.6), 2.0 + k)
	# Delta channels fan out to the sea.
	for k in 4:
		var start := Vector2(w * 0.8, h * 0.62)
		var end := Vector2(w * 0.95, h * (0.52 + k * 0.06))
		_carve(start, end, maxf(1.0, width * 0.5), 6.0 + k)


func _carve(a: Vector2, b: Vector2, width: float, salt: float) -> void:
	var steps := int(a.distance_to(b))
	var side := (b - a).normalized().orthogonal()
	var amp := w / 40.0
	var r := int(ceil(width))
	for t in steps + 1:
		var f := float(t) / maxf(1.0, steps)
		var p := a.lerp(b, f) + side * _river.get_noise_2d(t * 1.0, salt * 100.0) * amp * sin(f * PI)
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dx * dx + dy * dy > width * width:
					continue
				var c := Vector2i(int(p.x) + dx, int(p.y) + dy)
				if _in(c) and ground[_i(c)] != G.SNOW:
					ground[_i(c)] = G.WATER


## Mud and sand along the water, from a short BFS out of the water.
func _banks() -> void:
	var dist := PackedByteArray()
	dist.resize(w * h)
	dist.fill(255)
	var queue := PackedInt32Array()
	for i in w * h:
		if ground[i] == G.WATER:
			dist[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var d := dist[i]
		if d >= 2:
			continue
		var x := i % w
		var y := i / w
		if x > 0 and dist[i - 1] == 255:
			dist[i - 1] = d + 1
			queue.append(i - 1)
		if x < w - 1 and dist[i + 1] == 255:
			dist[i + 1] = d + 1
			queue.append(i + 1)
		if y > 0 and dist[i - w] == 255:
			dist[i - w] = d + 1
			queue.append(i - w)
		if y < h - 1 and dist[i + w] == 255:
			dist[i + w] = d + 1
			queue.append(i + w)
	for i in w * h:
		var g := ground[i]
		if g == G.WATER or g == G.SNOW or g == G.SALT:
			continue
		var r := region[i]
		if r == R.VOLCANIC or r == R.CANYON:
			continue
		if dist[i] == 1:
			ground[i] = G.SAND if rng.randf() < 0.35 else G.MUD
		elif dist[i] == 2 and rng.randf() < 0.5:
			ground[i] = G.MUD


# --- objects: each region only has its own -------------------------------

func _objects() -> void:
	for y in h:
		for x in w:
			var i := y * w + x
			var g := ground[i]
			if g == G.WATER or g == G.SNOW:
				continue
			var r := region[i]
			var roll := rng.randf()
			if g == G.SAND and roll < 0.05:
				_place(i, O.FLINT)
				continue
			if g == G.MUD and roll < 0.06:
				_place(i, O.CLAY)
				continue
			match r:
				R.JUNGLE, R.RESIN_VALLEY, R.BAMBOO:
					_jungle(i, x, y, g, roll, r == R.BAMBOO)
					if r == R.RESIN_VALLEY and obj[i] == O.TREE and rng.randf() < 0.3:
						_place(i, O.RESIN_TREE)
					# Quina (fever bark): a rare tree of the humid valleys. A hash, not
					# the RNG, so the rest of the map stays the same.
					if (r == R.BAMBOO or r == R.RESIN_VALLEY) and obj[i] == O.TREE and absi((x * 73856093) ^ (y * 19349663)) % 100 < 3:
						_place(i, O.QUINA_TREE)
				R.PLAINS:
					if roll < 0.03:
						_place(i, O.TREE)
					elif roll < 0.05:
						_place(i, O.BUSH)
					elif roll < 0.06:
						_place(i, O.ROCK)
				R.MOUNTAIN:
					if roll < 0.025 and _stone.get_noise_2d(x, y) > 0.1:
						_place(i, O.ORE_COPPER)
					elif roll < 0.045 and _stone.get_noise_2d(x, y) < -0.1:
						_place(i, O.ORE_IRON)
					elif roll < 0.07:
						_place(i, O.LIMESTONE)
					elif roll < 0.24:
						_place(i, O.ROCK)
					elif roll < 0.26:
						_place(i, O.TREE)
				R.FAR_MOUNTAIN:
					if roll < 0.004:
						_place(i, O.ORE_TIN)
					elif roll < 0.012:
						_place(i, O.ORE_COPPER)
					elif roll < 0.27:
						_place(i, O.ROCK)
				R.VOLCANIC:
					if roll < 0.006:
						_place(i, O.QUARTZ)
					elif roll < 0.011:
						_place(i, O.MAGNETITE)
					elif roll < 0.02:
						_place(i, O.OBSIDIAN)
					elif roll < 0.045 and _stone.get_noise_2d(x, y) > 0.0:
						_place(i, O.COAL)
					elif roll < 0.053:
						_place(i, O.SULFUR)
					elif roll < 0.1:
						_place(i, O.ROCK)
				R.SALT_DESERT:
					if roll < 0.03:
						_place(i, O.SALT_CRUST)
				R.CANYON:
					if roll < 0.02:
						_place(i, O.SALTPETER)
					elif roll < 0.04:
						_place(i, O.LIMESTONE)
					elif roll < 0.1:
						_place(i, O.ROCK)
					elif roll < 0.15:
						_place(i, O.KAOLIN)
				R.DELTA:
					if roll < 0.08:
						_place(i, O.TREE)
					elif roll < 0.11:
						_place(i, O.BUSH)
				R.RED_LANDS:
					# Red savanna: scattered dry trees, rocks and thorn bushes.
					if roll < 0.05:
						_place(i, O.TREE)
					elif roll < 0.08:
						_place(i, O.ROCK)
					elif roll < 0.095:
						_place(i, O.BUSH)
					elif roll < 0.1:
						_place(i, O.ORE_IRON)
				R.COLD_FOREST:
					if roll < 0.45:
						_place(i, O.TREE)
					elif roll < 0.47:
						_place(i, O.ROCK)


func _jungle(i: int, x: int, y: int, g: int, roll: float, bamboo: bool) -> void:
	if g == G.SAND:
		return
	var forest := _moist.get_noise_2d(x, y) + rng.randf_range(-0.3, 0.3)
	if g == G.MUD:
		forest -= 0.25
	if bamboo:
		forest += 0.4
	if _stone.get_noise_2d(x, y) > 0.5 and roll < 0.3:
		_place(i, O.ROCK)
	elif forest > 0.05:
		_place(i, O.TREE)
	elif forest > 0.0 and roll < 0.12:
		_place(i, O.VINE)
	elif forest > -0.05 and roll < 0.012 and not bamboo:
		_place(i, O.HIVE)
	elif roll < 0.035:
		_place(i, O.BUSH)
	elif roll < 0.045:
		_place(i, O.HERB)


func _place(i: int, o: int) -> void:
	obj[i] = o
	amount[i] = World.START_AMOUNT.get(o, 0)


## Animal trails keep the land walkable: long ones from the middle toward
## the mountains, the river and the edges, plus many short ones.
func _trails() -> void:
	var dirs := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	var center := Vector2i(w / 2, int(h * 0.45))
	for k in 8:
		_walk_trail(center, dirs[k % 4], w * 3 / 4, dirs)
	var count := maxi(7, w * h / 1400)
	for t in count:
		var c := Vector2i(rng.randi_range(0, w - 1), rng.randi_range(0, h - 1))
		_walk_trail(c, dirs[rng.randi() % 4], 160, dirs)


func _walk_trail(c: Vector2i, main: Vector2i, length: int, dirs: Array) -> void:
	var dir := main
	for s in length:
		if rng.randf() < 0.3:
			dir = main if rng.randf() < 0.6 else dirs[rng.randi() % 4]
		var n := c + dir
		if not _in(n):
			return
		c = n
		var i := _i(c)
		if ground[i] != G.WATER and ground[i] != G.SNOW and obj[i] != O.ORE_COPPER and obj[i] != O.ORE_TIN:
			obj[i] = O.NONE
			amount[i] = 0


func _walkable(c: Vector2i) -> bool:
	if not _in(c):
		return false
	var g := ground[_i(c)]
	return g != G.WATER and g != G.SNOW and obj[_i(c)] == O.NONE


func _water_near(c: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var n := c + Vector2i(dx, dy)
			if _in(n) and ground[_i(n)] == G.WATER:
				return true
	return false


## Walking distance to water, inside a window (cheap on a giant map).
func _water_distance(win: Rect2i) -> Dictionary:
	var dist := {}
	var queue: Array[Vector2i] = []
	for y in range(win.position.y, win.end.y):
		for x in range(win.position.x, win.end.x):
			var c := Vector2i(x, y)
			if _walkable(c) and _water_near(c):
				dist[c] = 0
				queue.append(c)
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if win.has_point(n) and _walkable(n) and not dist.has(n):
				dist[n] = dist[c] + 1
				queue.append(n)
	return dist


## You wake up in the jungle, a walk away from water.
func _pick_spawn() -> Vector2i:
	var cx := w / 2
	var cy := int(h * 0.45)
	var half := mini(70, w / 2 - 2)
	var win := Rect2i(cx - half, cy - half, half * 2, half * 2).intersection(Rect2i(2, 2, w - 4, h - 4))
	var dist := _water_distance(win)
	var candidates: Array[Vector2i] = []
	var best := Vector2i(cx, cy)
	var best_d := -1
	var margin := mini(8, w / 12)
	for c in dist.keys():
		if c.x < margin or c.y < margin or c.x >= w - margin or c.y >= h - margin:
			continue
		if region[_i(c)] != R.JUNGLE:
			continue
		var d: int = dist[c]
		if d >= SPAWN_MIN_WATER_DIST and d <= SPAWN_MAX_WATER_DIST:
			candidates.append(c)
		if d > best_d:
			best_d = d
			best = c
	if candidates.is_empty():
		return best
	return candidates[rng.randi() % candidates.size()]


func _starter_clearing() -> void:
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var c := spawn + Vector2i(dx, dy)
			if _in(c) and dx * dx + dy * dy <= 10 and ground[_i(c)] != G.WATER:
				obj[_i(c)] = O.NONE
				amount[_i(c)] = 0
	var placed: Array[Vector2i] = []
	for item in [[Vector2i(2, -2), O.BUSH], [Vector2i(-3, 1), O.BUSH], [Vector2i(1, 3), O.ROCK], [Vector2i(-2, -2), O.VINE]]:
		var c: Vector2i = spawn + item[0]
		if _walkable(c):
			_place(_i(c), item[1])
			placed.append(c)
	var win := Rect2i(spawn - Vector2i(40, 40), Vector2i(80, 80)).intersection(Rect2i(0, 0, w, h))
	if not _water_distance(win).has(spawn):
		for c in placed:
			obj[_i(c)] = O.NONE
			amount[_i(c)] = 0


## Copper only in the mountains, tin only in the far mountain: make sure
## there is a fair amount of each, never near where you wake up.
func _guarantee_ores() -> void:
	for spec in [[O.ORE_COPPER, [R.MOUNTAIN], MIN_COPPER], [O.ORE_TIN, [R.FAR_MOUNTAIN], MIN_TIN]]:
		var have := 0
		var rocks: Array[int] = []
		for i in w * h:
			if obj[i] == spec[0]:
				have += 1
			elif obj[i] == O.ROCK and region[i] in spec[1]:
				rocks.append(i)
		while have < spec[2] and not rocks.is_empty():
			_place(rocks.pop_at(rng.randi() % rocks.size()), spec[0])
			have += 1
