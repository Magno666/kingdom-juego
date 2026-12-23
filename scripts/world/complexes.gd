class_name Complexes
extends Node2D
## Named zones you mark on the map (docs/MECANICAS.md §3), like the Alfa,
## Beta, Gamma... of the owner's run. Each has a type; primate-breeding
## complexes have room for a number of monkeys.

const TILE := PlaceholderArt.T
const MAX_SIDE := 30
## Tiles of breeding complex per monkey.
const TILES_PER_MONKEY := 2
## Room inside a breeding complex (inside its fence) for one breeding pair.
const TILES_PER_PAIR := 6
## Types that are pens for breeding (fenced with a palisade and a gate).
const PENS := ["primates", "beasts"]

const NAMES := [
	"Alfa", "Beta", "Gamma", "Delta", "Épsilon", "Zeta", "Eta", "Theta", "Iota", "Kappa",
	"Lambda", "Mu", "Nu", "Xi", "Ómicron", "Pi", "Rho", "Sigma", "Tau", "Ípsilon",
	"Fi", "Ji", "Psi", "Omega",
]
const TYPES := {
	"base": {"name": "Base", "color": Color("f2d24b"),
		"info": "Descansas 1.5× más rápido adentro (junto a tu fogata o refugio, mejor aún). Si no tienes refugio ni fogata, tu gente trae aquí lo que junta."},
	"primates": {"name": "Crianza de primates", "color": Color("c98a4a"),
		"info": "Monos y Robustos que mandes a criar: 3× más preñeces, gestan y crecen 1.5× más rápido."},
	"beasts": {"name": "Crianza de bestias", "color": Color("e2632b"),
		"info": "Jabalíes, caballos y jaguares (también salvajes de la jaula-trampa): 3× más preñeces, gestan y crecen 1.5× más rápido."},
	"crops": {"name": "Cultivos", "color": Color("8fd16a"),
		"info": "Tus sembradores lo desmontan y siembran solos en hileras con pasillos. Crece y da fruta 1.5× más rápido y no le llegan las plagas."},
	"wood": {"name": "Madera", "color": Color("a0703a"),
		"info": "Arbolitos y tocones adentro se vuelven árboles 1.5× más rápido: madera que no se acaba."},
	"capture": {"name": "Captura", "color": Color("d16a8f"),
		"info": "Trampas, corrales y jaulas adentro se huelen 1.5× más lejos (rastros de cebo) y los cautivos se doman 1.5× más rápido."},
	"workshop": {"name": "Taller", "color": Color("9aa8bd"),
		"info": "Fabricar adentro o junto a él (tú o tus artesanos con base ahí) es 1.5× más rápido."},
}

## Each: {name: String, type: String, rect: Rect2i}
var list: Array = []
var _next_name := 0


func add(rect: Rect2i, type: String) -> Dictionary:
	var name: String = NAMES[_next_name % NAMES.size()]
	if _next_name >= NAMES.size():
		name += " %d" % (_next_name / NAMES.size() + 1)
	_next_name += 1
	var c := {"name": name, "type": type, "rect": rect}
	list.append(c)
	queue_redraw()
	return c


func remove(name: String) -> void:
	for c in list:
		if c["name"] == name:
			list.erase(c)
			break
	queue_redraw()


func has_type(type: String) -> bool:
	for c in list:
		if c["type"] == type:
			return true
	return false


func named(n: String) -> Dictionary:
	for c in list:
		if c["name"] == n:
			return c
	return {}


## The complex whose name tag is at a point (world pixels), or {}.
func label_at(p: Vector2) -> Dictionary:
	var font := ThemeDB.fallback_font
	for c in list:
		var r: Rect2i = c["rect"]
		var label := "%s · %s" % [c["name"], TYPES[c["type"]]["name"]]
		var size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8) + Vector2(4, 2)
		var tag := Rect2(Vector2(r.position) * TILE + Vector2(3, 3), size).grow(4.0)
		if tag.has_point(p):
			return c
	return {}


## Every complex of a type.
func all_of(type: String) -> Array:
	return list.filter(func(c: Dictionary) -> bool: return c["type"] == type)


## The complex of a type that contains a cell (with an optional margin).
func of_type_at(type: String, c: Vector2i, margin := 0) -> Dictionary:
	for cx in list:
		if cx["type"] == type and (cx["rect"] as Rect2i).grow(margin).has_point(c):
			return cx
	return {}


## The complex of a type nearest to a cell.
func nearest_of(type: String, c: Vector2i) -> Dictionary:
	var best := {}
	var bd := 1 << 30
	for cx in list:
		if cx["type"] != type:
			continue
		var d := ((cx["rect"] as Rect2i).get_center() - c).length_squared()
		if d < bd:
			bd = d
			best = cx
	return best


func first_of(type: String) -> Dictionary:
	for c in list:
		if c["type"] == type:
			return c
	return {}


## Breeding pairs that fit: the inside of the fence, TILES_PER_PAIR each.
static func pairs_in(r: Rect2i) -> int:
	return maxi(0, (r.size.x - 2) * (r.size.y - 2)) / TILES_PER_PAIR


func primate_pairs() -> int:
	var n := 0
	for c in list:
		if c["type"] == "primates":
			n += pairs_in(c["rect"])
	return n


## The fence around a pen and its gates: one in the middle of each side.
static func fence(r: Rect2i) -> Dictionary:
	var cells: Array[Vector2i] = []
	for x in range(r.position.x, r.end.x):
		cells.append(Vector2i(x, r.position.y))
		cells.append(Vector2i(x, r.end.y - 1))
	for y in range(r.position.y + 1, r.end.y - 1):
		cells.append(Vector2i(r.position.x, y))
		cells.append(Vector2i(r.end.x - 1, y))
	var mx := r.position.x + r.size.x / 2
	var my := r.position.y + r.size.y / 2
	var gates: Array[Vector2i] = [Vector2i(mx, r.position.y), Vector2i(mx, r.end.y - 1),
		Vector2i(r.position.x, my), Vector2i(r.end.x - 1, my)]
	for g in gates:
		cells.erase(g)
	return {"walls": cells, "gates": gates}


## How often a long row is cut by a crossing path.
const FIELD_CROSS_EVERY := 11


## A field laid out to fit its size: rows run along the long side; a big
## field has a path all around and crossing paths every few plants; a narrow
## strip is just planted lines with a path line between them.
static func field_layout(r: Rect2i) -> Dictionary:
	var rows: Array[Vector2i] = []
	var aisles: Array[Vector2i] = []
	var along_x := r.size.x >= r.size.y
	var length := r.size.x if along_x else r.size.y
	var short := r.size.y if along_x else r.size.x
	var ring := short >= 5
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			var i := (x - r.position.x) if along_x else (y - r.position.y)
			var j := (y - r.position.y) if along_x else (x - r.position.x)
			var plant: bool
			if short == 1:
				plant = true
			elif ring:
				var edge := i == 0 or i == length - 1 or j == 0 or j == short - 1
				var cross := length > FIELD_CROSS_EVERY + 2 and i % FIELD_CROSS_EVERY == 0
				plant = not edge and not cross and j % 2 == 1
			else:
				plant = j % 2 == 0
			if plant:
				rows.append(c)
			else:
				aisles.append(c)
	return {"rows": rows, "aisles": aisles}


## Inside the fence of a pen.
static func inside(r: Rect2i) -> Rect2i:
	return r.grow(-1) if r.size.x > 2 and r.size.y > 2 else r


func primate_capacity() -> int:
	var n := 0
	for c in list:
		if c["type"] == "primates":
			var r: Rect2i = c["rect"]
			n += r.get_area() / TILES_PER_MONKEY
	return n


static func rect_from(a: Vector2i, b: Vector2i) -> Rect2i:
	var p := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var q := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	return Rect2i(p, q - p + Vector2i.ONE)


static func describe(c: Dictionary) -> String:
	var r: Rect2i = c["rect"]
	var s := "%s · %s (%d×%d)" % [c["name"], TYPES[c["type"]]["name"], r.size.x, r.size.y]
	if c["type"] in PENS:
		s += ", caben %d parejas" % pairs_in(r)
	return s


func save_state() -> Dictionary:
	return {"list": list, "next": _next_name}


func load_state(d: Dictionary) -> void:
	list = d["list"]
	_next_name = d["next"]
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for c in list:
		var r: Rect2i = c["rect"]
		var col: Color = TYPES[c["type"]]["color"]
		var px := Rect2(Vector2(r.position) * TILE, Vector2(r.size) * TILE)
		# A tinted floor and a thick double border, so it reads over trees and vines.
		draw_rect(px, Color(col, 0.16))
		draw_rect(px.grow(-1.0), Color(0, 0, 0, 0.55), false, 3.0)
		draw_rect(px.grow(-1.0), Color(col, 0.95), false, 1.5)
		var arm := minf(10.0, minf(px.size.x, px.size.y) * 0.4)
		for corner in [px.position, Vector2(px.end.x, px.position.y), Vector2(px.position.x, px.end.y), px.end]:
			var dx := arm if corner.x == px.position.x else -arm
			var dy := arm if corner.y == px.position.y else -arm
			draw_line(corner, corner + Vector2(dx, 0), Color.WHITE, 2.5)
			draw_line(corner, corner + Vector2(0, dy), Color.WHITE, 2.5)
		var label := "%s · %s" % [c["name"], TYPES[c["type"]]["name"]]
		var size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8)
		var at := px.position + Vector2(3, 3)
		draw_rect(Rect2(at, size + Vector2(4, 2)), Color(0, 0, 0, 0.7))
		draw_string(font, at + Vector2(2, size.y - 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col.lightened(0.3))
