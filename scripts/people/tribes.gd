class_name Tribes
extends Node2D
## The first native people, the Hijos de la Selva (docs/CIVILIZACIONES.md):
## villages in a network, each with its own attitude toward you (-100..100),
## fear, status and memory. They watch you, raid you at night if they hate
## you and don't fear you, and can be won with gifts or broken with a
## procession (docs/MECANICAS.md §2).

signal said(text: String)
signal village_opened(v: int)
signal totem_opened(c: Vector2i)
signal emissary_arrived(pe: Person)
signal refugees_arrived(n: int, from: String)
signal conquered(v: int)

const PEOPLE := "Hijos de la Selva"
## The Hijos de la Selva villages (the ones near you).
const VILLAGES := 3
const NAMES := [
	"Aldea del Cerro Rojo", "Aldea del Agua Clara", "Aldea de los Árboles Altos",
	"Aldea del Humo Blanco", "Aldea de la Piedra Partida",
]
## Each people lives in its own region, with its own character.
const PEOPLES := {
	"selva": {
		"name": "Hijos de la Selva", "region": WorldGen.R.JUNGLE, "villages": 3, "pop": Vector2i(40, 60),
		"attitude": Vector2(-20.0, 0.0), "courage": 1.0, "raids": true, "trader": false,
		"names": NAMES, "tribute": {"fruit": 3, "meat": 1}, "gifts": ["fruit", "meat"],
		"paint": Color("c22b2b"), "skin": Color("a8784e"),
	},
	"ceniza": {
		"name": "Clanes de la Ceniza", "region": WorldGen.R.VOLCANIC, "villages": 3, "pop": Vector2i(30, 45),
		"attitude": Vector2(-45.0, -25.0), "courage": 1.4, "raids": true, "trader": false,
		"names": ["Clan de la Lava Dormida", "Clan del Humo Negro", "Clan de la Obsidiana"],
		"tribute": {"coal": 2, "obsidian": 1}, "gifts": ["pot_full", "fruit"],
		"paint": Color("2a2a2a"), "skin": Color("8a5a3a"),
	},
	"agua": {
		"name": "Hombres del Agua", "region": WorldGen.R.DELTA, "villages": 4, "pop": Vector2i(50, 80),
		"attitude": Vector2(0.0, 15.0), "courage": 0.7, "raids": false, "trader": true,
		"names": ["Pueblo de los Pilotes", "Gran Mercado del Delta", "Aldea de las Redes", "Aldea de las Canoas"],
		"tribute": {"salt": 2, "meat": 1}, "gifts": ["meat", "fruit"],
		"paint": Color("3f8fe0"), "skin": Color("9a6a44"),
	},
	"piedra": {
		"name": "Señores de la Piedra", "region": WorldGen.R.FAR_MOUNTAIN, "villages": 2, "pop": Vector2i(80, 120),
		"attitude": Vector2(-20.0, -5.0), "courage": 2.0, "raids": false, "trader": true,
		"names": ["Ciudadela de los Riscos", "Pueblo Minero del Estaño"],
		"tribute": {"tin_ore": 1, "copper_ore": 1}, "gifts": ["meat", "jerky"],
		"paint": Color("9aa8bd"), "skin": Color("b08a64"),
	},
	"dardos": {
		"name": "Dardos Negros", "region": WorldGen.R.RESIN_VALLEY, "u": Vector2(0.28, 0.6), "villages": 4,
		"pop": Vector2i(40, 70), "attitude": Vector2(-30.0, -10.0), "courage": 1.3, "raids": true, "trader": false,
		"poison": true, "names": ["Aldea del Vado Hondo", "Aldea de las Ranas", "Aldea de la Resina", "Fortín del Vado"],
		"tribute": {"hard_resin": 2, "fruit": 2}, "gifts": ["fruit", "meat"],
		"paint": Color("1a3a1a"), "skin": Color("8a6040"),
	},
	"jaguar": {
		"name": "Reino del Jaguar Negro", "region": WorldGen.R.RESIN_VALLEY, "u": Vector2(0.6, 0.92), "villages": 4,
		"kingdom": true, "pop": Vector2i(120, 200), "attitude": Vector2(-30.0, -10.0), "courage": 2.5,
		"raids": true, "raid_range": 90.0, "trader": false,
		"names": ["Ciudad-Templo del Jaguar Negro", "Pueblo de las Pirámides", "Pueblo de los Guerreros Jaguar", "Aldea del Cacao"],
		"tribute": {"meat": 2, "hide": 1}, "gifts": ["meat", "jaguar_pelt"],
		"paint": Color("1a1a1a"), "skin": Color("9a6a44"),
	},
	"cazadores": {
		"name": "Cazadores del Fin Verde", "region": WorldGen.R.COLD_FOREST, "villages": 4,
		"pop": Vector2i(15, 30), "attitude": Vector2(0.0, 20.0), "courage": 0.6, "raids": false, "trader": true,
		"names": ["Campamento del Lobo", "Campamento de la Niebla", "Campamento del Pino Viejo", "Campamento del Oso"],
		"tribute": {"hide": 2, "bone": 1}, "gifts": ["fruit", "jerky"],
		"paint": Color("d0dee6"), "skin": Color("c09a74"),
	},
	"dorados": {
		"name": "Reino de los Hombres Dorados", "region": WorldGen.R.PLAINS, "u": Vector2(0.45, 0.92), "villages": 5,
		"kingdom": true, "pop": Vector2i(150, 250), "attitude": Vector2(-10.0, 10.0), "courage": 3.0,
		"raids": false, "trader": true,
		"names": ["Ciudad Dorada", "Ciudad de las Torres", "Pueblo del Trigo", "Pueblo de los Escudos", "Fortaleza de la Frontera"],
		"tribute": {"bronze": 1, "copper": 1}, "gifts": ["meat", "hide"],
		"paint": Color("e8c43a"), "skin": Color("c49a70"),
	},
	"jinetes": {
		"name": "Jinetes del Viento", "region": WorldGen.R.PLAINS, "u": Vector2(0.1, 0.45), "villages": 4,
		"pop": Vector2i(60, 100), "attitude": Vector2(-40.0, -20.0), "courage": 2.2,
		"raids": true, "raid_range": 160.0, "riders": true, "trader": false,
		"names": ["Campamento del Khan", "Campamento del Viento Norte", "Campamento de las Yeguas", "Campamento del Polvo"],
		"tribute": {"meat": 2, "hide": 2}, "gifts": ["meat", "jerky"],
		"paint": Color("c46a2a"), "skin": Color("a8784e"),
	},
	"oasis": {
		"name": "Reino de los Oasis", "region": WorldGen.R.SALT_DESERT, "villages": 2,
		"kingdom": true, "pop": Vector2i(60, 120), "attitude": Vector2(0.0, 10.0), "courage": 1.5,
		"raids": false, "trader": true,
		"names": ["Ciudad de la Sal", "Oasis de las Palmas"],
		"tribute": {"salt": 3}, "gifts": ["fruit", "meat"],
		"paint": Color("f0ece0"), "skin": Color("b08060"),
	},
	"islas": {
		"name": "Reino de las Mil Islas", "region": WorldGen.R.SEA, "villages": 8,
		"kingdom": true, "pop": Vector2i(50, 90), "attitude": Vector2(-10.0, 10.0), "courage": 1.6,
		"raids": false, "trader": true,
		"names": ["Isla-Fortaleza del Almirante", "Puerto de las Perlas", "Puerto del Guano", "Isla de las Aves",
			"Puerto de los Balleneros", "Isla del Faro", "Aldea de los Pescadores", "Isla de la Niebla"],
		"tribute": {"saltpeter": 2, "salt": 2}, "gifts": ["meat", "fruit"],
		"trades": [["meat", 3, "saltpeter", 2], ["fruit", 6, "salt", 2]],
		"paint": Color("2a9aa8"), "skin": Color("a87850"),
	},
	"humo": {
		"name": "los Hijos del Humo", "region": WorldGen.R.JUNGLE, "villages": 3,
		"kingdom": true, "pop": Vector2i(150, 250), "attitude": Vector2(-35.0, -15.0), "courage": 2.5,
		"raids": true, "raid_range": 260.0, "trader": false,
		"names": ["Fuerte del Humo", "Puerto de Hierro", "Atalaya de los Cañones"],
		"tribute": {"iron": 2, "gunpowder": 1}, "gifts": ["meat", "hide"],
		"paint": Color("4a4a50"), "skin": Color("d8b898"),
	},
	"falso_dios": {
		"name": "el Falso Dios", "region": WorldGen.R.RED_LANDS, "villages": 6,
		"kingdom": true, "beasts": true, "pop": Vector2i(120, 180), "attitude": Vector2(-50.0, -30.0), "courage": 3.0,
		"raids": false, "trader": false,
		"names": ["El Trono Rojo", "Corral de las Bestias", "Pueblo de los Encadenados", "Atalaya de Sangre",
			"Aldea de los Domadores", "Fortín del Paso Rojo"],
		"tribute": {"meat": 3, "iron": 1}, "gifts": ["meat", "jaguar_pelt"],
		"paint": Color("b01818"), "skin": Color("a06848"),
	},
}
## Names for the minor peoples found while exploring.
const MINOR_NAMES := [
	"Los del Cerro Rojo", "La Gente del Lago Quieto", "Los Que Pintan Huesos", "Los Hombres Tortuga",
	"Los del Árbol Hueco", "Los Que Hablan con Murciélagos", "Los de la Piedra Que Canta", "La Gente de la Niebla",
	"Los Hijos del Trueno", "Los del Río Torcido", "Los Comedores de Raíces", "La Gente Sin Fuego",
	"Los Que Duermen de Día", "Los del Barro Blanco", "Los Guardianes del Paso",
]
## What each region's minor people can pay or trade.
const REGION_GOODS := {
	WorldGen.R.JUNGLE: "fruit", WorldGen.R.PLAINS: "meat", WorldGen.R.MOUNTAIN: "stone",
	WorldGen.R.VOLCANIC: "obsidian", WorldGen.R.DELTA: "salt", WorldGen.R.RESIN_VALLEY: "hard_resin",
	WorldGen.R.COLD_FOREST: "hide", WorldGen.R.CANYON: "kaolin",
}
const MINOR_PEOPLES := 12
## What each land lacks: settlements there ask for these (item, amount).
const SCARCE := {
	WorldGen.R.JUNGLE: [["salt", 3], ["stone", 6], ["hide", 3]],
	WorldGen.R.PLAINS: [["wood", 10], ["fruit", 8], ["salt", 3]],
	WorldGen.R.MOUNTAIN: [["fruit", 8], ["meat", 4], ["wood", 8]],
	WorldGen.R.FAR_MOUNTAIN: [["fruit", 8], ["meat", 4], ["jerky", 4]],
	WorldGen.R.VOLCANIC: [["pot_full", 1], ["fruit", 8], ["wood", 8]],
	WorldGen.R.SALT_DESERT: [["wood", 10], ["fruit", 8], ["meat", 4]],
	WorldGen.R.DELTA: [["stone", 6], ["hide", 3], ["meat", 4]],
	WorldGen.R.RESIN_VALLEY: [["salt", 3], ["stone", 6], ["rope", 3]],
	WorldGen.R.COLD_FOREST: [["fruit", 8], ["salt", 3], ["rope", 3]],
	WorldGen.R.CANYON: [["meat", 4], ["fruit", 8], ["wood", 8]],
	WorldGen.R.BAMBOO: [["salt", 3], ["meat", 4], ["stone", 6]],
	WorldGen.R.RED_LANDS: [["fruit", 8], ["wood", 8], ["salt", 3]],
}
const WANT_ATTITUDE := 25.0
const WANT_EVERY_DAYS := 6.0
const GIFT_AMOUNT := {"fruit": 5, "meat": 3, "jerky": 3, "pot_full": 1}
## The water-starved ash clans: a pot of water is worth a lot to them.
const LOVED_GIFT := {"ceniza": "pot_full"}
## What traders give for your goods: [give item, give n, get item, get n].
const TRADES := {
	"agua": [["fruit", 4, "salt", 2], ["meat", 2, "salt", 2], ["hide", 2, "rope", 2]],
	"piedra": [["meat", 4, "tin_ore", 1], ["jerky", 4, "copper_ore", 2], ["leather", 2, "tin_ore", 1]],
	"cazadores": [["fruit", 4, "hide", 2], ["meat", 2, "bone", 3]],
	"dorados": [["meat", 4, "bronze", 1], ["hide", 4, "copper", 1], ["jerky", 4, "tin", 1]],
	"oasis": [["meat", 3, "salt", 3], ["fruit", 3, "salt", 2]],
}
const RAID_RANGE := 70.0
## Raiders go to your camp; they only come after you if they see you.
const RAIDER_SIGHT := 12
const RAIDER_WAIT_MINUTES := 240.0
const MIRACLE_POWDER := 3
const MIRACLE_RANGE := 50.0
const CANNON_RANGE := 10
const CANNON_EVERY := 30.0
const CANNON_HIT := 0.5
const HUTS := Vector2i(4, 6)
const VISIBLE_VILLAGERS := 4

## Status of each village toward you.
const UNKNOWN := "desconocido"
const CONTACT := "contacto"
const SUBMITTED := "sometidos y en paz"
const VASSAL := "vasallos"
const ANNEXED := "anexados"
const DEFEATED := "vencidos (decide qué hacer)"
const OCCUPIED := "ocupados"
const DESTROYED := "destruido"
const ANNEX_MIN_ATTITUDE := -20.0
const MIGRANTS_FIRST := Vector2i(3, 8)
const MIGRANTS_MORE := 3
const MIGRANTS_MORE_MAX := 10
const MIGRANT_COOLDOWN_DAYS := 5.0

const PRESSURE_RADIUS := 30
const RAID_ATTITUDE := -40.0
const RAID_FEAR_LIMIT := 60.0
const RAID_FIRST_DAY := 5
const RAID_COOLDOWN_DAYS := 4.0
const RAIDERS_MAX := 8
const BURN_MINUTES := 30.0
const BURN_WALL_MINUTES := 40.0
const ARROW_RANGE := 4
const ARROW_DAMAGE := 10.0
const ARROW_EVERY := 15.0
const ARROW_HIT := 0.5
const HIT_CHANCE := 0.5
const ROBUST_GUARD_RANGE := 2
const ROBUST_KILL_PER_TICK := 0.08
## Defenders go after warriors this close (archers stay out of reach).
const GUARD_ENGAGE := 6
## Your people on guard shoot back from this far (better with weapons).
const GUARD_SHOOT_RANGE := 4
const GUARD_SHOOT_PER_TICK := 0.03
## Small monkeys on guard: each is weak, but a band harasses raiders
## (bites, stones, shrieks) and can make them turn back.
const MONKEY_GUARD_RANGE := 3
## Your territory: this close to your bases, complexes and villages. When
## warriors come in, your adult people drop their work and defend it.
const TERRITORY_RADIUS := 14
const VILLAGE_TERRITORY := 18
## People who aren't guards fight worse (no training).
const CIVILIAN_SHOT := 0.5
const MONKEY_HARASS_PER_TICK := 0.01
const MONKEY_KILL_SHARE := 0.15
const GIFT_FRUIT := 5
const GIFT_MEAT := 3
const GIFT_ATTITUDE := 12.0
const FLAMMABLE := [
	TileTypes.Obj.SHELTER, TileTypes.Obj.PALISADE, TileTypes.Obj.GATE, TileTypes.Obj.TRAP,
	TileTypes.Obj.CORRAL, TileTypes.Obj.TOTEM, TileTypes.Obj.WATCHTOWER,
]

const LEVELS := [
	[-60.0, "te odian"], [-20.0, "hostiles"], [10.0, "desconfiados"], [40.0, "neutrales"],
	[75.0, "leales"], [90.0, "devotos"], [101.0, "fanáticos"],
]

var world: World
var player: Player
var fog: FogOfWar
var clock: GameClock
var colony: Colony
var fauna: Fauna
var research: Research
var rng := RandomNumberGenerator.new()
## Each: {name, center, huts: Array, population, warriors, attitude, fear,
##        status, next_raid, raiding, memory: Array, seen}
var villages: Array = []
## Minor peoples generated for this game (key -> definition like PEOPLES).
var extra_peoples := {}
var people: Array[Person] = []
var _said := {}
var _hour := -1
var _lod := Lod.new()
var _cannon_acc := 0.0
var _tower_acc := 0.0
## Your villages and bases put up watchtowers by themselves (your material).
var auto_towers := true
## Edicts: paved roads from your main base to each of your villages, and the
## Cradle (food every week to your villages so they grow).
var edict_roads := false
var edict_cradle := false
const ROAD_PER_DAY := 600
## The causeway is this many tiles wide, with a lamp on each side every
## ROAD_LAMP_EVERY steps and a watchtower by it every ROAD_TOWER_EVERY.
const ROAD_WIDTH := 10
const ROAD_LAMP_EVERY := 8
const ROAD_TOWER_EVERY := 45
## What the road crews clear out of the way (and what it gives).
const ROAD_CLEARS := {TileTypes.Obj.TREE: "wood", TileTypes.Obj.STUMP: "", TileTypes.Obj.BUSH: "",
	TileTypes.Obj.VINE: "", TileTypes.Obj.HERB: "", TileTypes.Obj.SAPLING: "", TileTypes.Obj.ROCK: "stone",
	TileTypes.Obj.FLINT: "flint"}
const CRADLE := {"jerky": 10, "salt": 5}
const CRADLE_DAYS := 7
## Edict: the best goes to the most devoted (the Cradle feeds them first,
## double; the lukewarm get nothing and envy pushes them to believe).
var edict_devotion := false
## Edict: the Ladder of Worship: you teach each village of yours by its faith,
## and the faithful work for you (loyal craft, devoted open their stores,
## fanatics send you young warriors).
var edict_ladder := false
const LOYAL := 40.0
const DEVOTED := 75.0
const FANATIC := 90.0
## Consecrated: past fanatics. They never rebel nor leave you, work for you
## twice as hard, but neglect themselves: unfed, they waste away.
const CONSECRATE_AT := 98.0
const CONSECRATE_DAYS := 7
const TOWER_RANGE := 7
const TOWER_HIT := 0.3
const TOWER_COVER := 18
const TOWERS_PER_DAY := 2
var _unreachable_targets := {}
var powers := Powers.new(self)
var conquest := Conquest.new(self)
var knowledge := Knowledge.new(self)
var diplomacy := Diplomacy.new(self)
var plagues: Plagues


func setup(w: World, p: Player, f: FogOfWar, c: GameClock, col: Colony, fa: Fauna, r: Research, seed: int, new_game: bool) -> void:
	world = w
	player = p
	fog = f
	clock = c
	colony = col
	fauna = fa
	research = r
	rng.seed = seed + 777
	if new_game:
		_spawn()
		powers.start()


func save_state() -> Dictionary:
	var list := []
	for pe in people:
		list.append(pe.to_dict())
	return {"villages": villages, "people": list, "said": _said, "rng": rng.state, "extra": extra_peoples,
		"powers": powers.save_state(), "knowledge": knowledge.save_state(), "diplomacy": diplomacy.save_state(),
		"errands": errands, "auto_towers": auto_towers, "edict_roads": edict_roads, "edict_cradle": edict_cradle,
		"edict_devotion": edict_devotion, "edict_ladder": edict_ladder}


func load_state(d: Dictionary) -> void:
	villages = d["villages"]
	_said = d["said"]
	extra_peoples = d.get("extra", {})
	errands = d.get("errands", [])
	auto_towers = d.get("auto_towers", true)
	edict_roads = d.get("edict_roads", false)
	edict_cradle = d.get("edict_cradle", false)
	edict_devotion = d.get("edict_devotion", false)
	edict_ladder = d.get("edict_ladder", false)
	powers.load_state(d.get("powers", {}))
	knowledge.load_state(d.get("knowledge", {}))
	diplomacy.load_state(d.get("diplomacy", {}))
	rng.state = d["rng"]
	for pd in d["people"]:
		var pe := _new_person(pd["cell"], pd["village"], pd["role"])
		pe.from_dict(pd)
	# Saves from before the Thousand Islands: their people settles now.
	if not villages.any(func(v: Dictionary) -> bool: return v.get("people", "") == "islas"):
		spawn_islands()


# --- queries --------------------------------------------------------------

## Settlements under your rule (whatever the arrangement).
func is_yours(v: int) -> bool:
	return villages[v]["status"] in [SUBMITTED, VASSAL, ANNEXED, DEFEATED, OCCUPIED]

static func level_name(attitude: float) -> String:
	for l in LEVELS:
		if attitude < l[0]:
			return l[1]
	return "fanáticos"


func village_at(c: Vector2i) -> int:
	for i in villages.size():
		for h in villages[i]["huts"]:
			if h == c:
				return i
	return -1


func person_at(p: Vector2, radius := 12.0) -> Person:
	var best: Person = null
	var best_d := radius
	for pe in people:
		if pe.visible and not pe.is_dead():
			var d := pe.position.distance_to(p)
			if d < best_d:
				best_d = d
				best = pe
	return best


## Your territory as [center, radius] pairs: bases, complexes, your villages.
func territory() -> Array:
	var out := []
	for b in colony.bases():
		if b.x >= 0:
			out.append([b, TERRITORY_RADIUS])
	if colony.complexes != null:
		for cx in colony.complexes.list:
			var r: Rect2i = cx["rect"]
			out.append([r.get_center(), maxi(r.size.x, r.size.y) / 2 + TERRITORY_RADIUS / 2])
	for v in villages.size():
		if is_yours(v):
			out.append([villages[v]["center"], VILLAGE_TERRITORY])
	return out


func in_territory(c: Vector2i, zone := []) -> bool:
	if zone.is_empty():
		zone = territory()
	for z in zone:
		var d: Vector2i = c - z[0]
		if d.x * d.x + d.y * d.y <= z[1] * z[1]:
			return true
	return false


func raiders() -> Array[Person]:
	var out: Array[Person] = []
	for pe in people:
		if pe.role == Person.Role.RAIDER and not pe.is_dead():
			out.append(pe)
	return out


## Your intimidation: what walks with you right now (procession).
func intimidation() -> int:
	var score := 0
	# Your people walking with you, armed and armored from your stock (the best
	# for you, the rest one each): steel and iron scare more than spears.
	var weapons: Array = conquest.armory()
	var armors: Array = conquest.armor_stock()
	for m in colony.tamed_monkeys():
		if m.is_adult() and m.distance_to_cell(player.cell) <= INTIMIDATION_RANGE:
			score += 15 if m.is_robust() else 4
			if m.is_human():
				if not weapons.is_empty():
					score += int(weapons.pop_front()[2]) / 2 + 1
				if not armors.is_empty():
					score += 4 if float(armors.pop_front()[1]) < 0.6 else 2
	for a in fauna.tamed_animals():
		if a.distance_to_cell(player.cell) <= INTIMIDATION_RANGE and not a.young and not a.in_moat:
			score += 20 if a.species == "jaguar" else 6
	if player.inv.get("leather_armor", 0) > 0:
		score += 10
	if player.inv.get("jaguar_pelt", 0) > 0:
		score += 15
	score += player.weapon_intimidation()
	if player.has_gun():
		score += 25
	if player.riding:
		score += 15
	if player.inv.get("iron_armor", 0) > 0 or player.inv.get("steel_armor", 0) > 0:
		score += 10
	if research.has("bow"):
		score += 5
	elif research.has("spear"):
		score += 3
	return score


const INTIMIDATION_RANGE := 8


func courage(v: int) -> int:
	var vd: Dictionary = villages[v]
	var c: int = int((vd["warriors"] * 2 + 10) * float(people_of(v)["courage"]))
	if vd["attitude"] < -60.0:
		c += 15
	return maxi(5, c - int(vd["fear"] * 0.5))


# --- player actions -------------------------------------------------------

func gift(v: int, item: String) -> void:
	var vd: Dictionary = villages[v]
	var n: int = GIFT_AMOUNT.get(item, 3)
	if player.inv.get(item, 0) < n:
		said.emit("No tienes suficiente para regalar (%d de %s)." % [n, Items.label(item).to_lower()])
		return
	player.inv[item] -= n
	_gift_effect(v, item)


func _gift_effect(v: int, item: String) -> void:
	var vd: Dictionary = villages[v]
	var loved: bool = LOVED_GIFT.get(vd.get("people", "selva"), "") == item
	vd["attitude"] = minf(100.0, vd["attitude"] + GIFT_ATTITUDE * (2.5 if loved else 1.0))
	if loved:
		said.emit("Beben el agua de tu vasija como si fuera sagrada. Para un pueblo sin agua dulce, eres un milagro.")
	_remember(v, "regalo")
	_meet(v)
	said.emit("%s acepta tu regalo. Ahora están: %s." % [vd["name"], level_name(vd["attitude"])])


func procession(v: int) -> void:
	var vd: Dictionary = villages[v]
	_meet(v)
	var mine := intimidation()
	var theirs := courage(v)
	if mine >= theirs:
		vd["status"] = SUBMITTED
		vd["fear"] = 100.0
		vd["attitude"] = maxf(vd["attitude"], -20.0)
		_remember(v, "procesión")
		said.emit("Los guerreros de %s ven a tus bestias y dejan caer sus arcos. Se arrodillan: te temen como a un dios." % vd["name"])
		for i in villages.size():
			if i != v and villages[i].get("people", "selva") == vd.get("people", "selva") \
					and villages[i]["status"] != SUBMITTED and villages[i]["status"] != VASSAL:
				villages[i]["fear"] = minf(100.0, villages[i]["fear"] + 30.0)
		said.emit("El rumor corre por las otras aldeas de los %s." % _pname(v))
	else:
		vd["attitude"] = maxf(-100.0, vd["attitude"] - 15.0)
		vd["fear"] = minf(100.0, vd["fear"] + 10.0)
		_remember(v, "provocación")
		said.emit("No los impresionas (tu fuerza %d contra su valor %d). Se burlan y te odian más. Vuelve con más bestias." % [mine, theirs])


## People of a submitted village come to live in your camp (and keep sending
## tribute from what's left of the village).
func annex(v: int, dest := Vector2i(-1, -1), to_army := false) -> void:
	var vd: Dictionary = villages[v]
	if vd["status"] != SUBMITTED and vd["status"] != VASSAL and vd["status"] != ANNEXED:
		return
	if vd["attitude"] < ANNEX_MIN_ATTITUDE:
		said.emit("%s no quiere dejar su tierra: te tienen miedo, pero no te quieren (%s). Gánatelos con regalos y paz." % [vd["name"], level_name(vd["attitude"])])
		return
	var now := clock.total_minutes
	if now < vd.get("next_migrants", 0.0):
		said.emit("Ya vinieron hace poco. Espera unos días para pedir más gente.")
		return
	var first: bool = vd["status"] != ANNEXED
	var n: int
	if first:
		n = clampi(vd["population"] / 8, MIGRANTS_FIRST.x, MIGRANTS_FIRST.y)
	else:
		n = mini(more_migrants(v), vd["population"] - 10)
	if n <= 0:
		said.emit("En %s ya no queda gente que pueda irse." % vd["name"])
		return
	vd["status"] = ANNEXED
	vd["population"] -= n
	vd["warriors"] = maxi(0, vd["warriors"] - n / 2)
	vd["next_migrants"] = now + MIGRANT_COOLDOWN_DAYS * 1440.0
	var came := colony.add_humans(n, vd["center"], v)
	for m in came:
		if to_army and m.is_adult():
			# They come to you and follow you: your army.
			m.escort_until = now + Colony.ESCORT_MINUTES
		elif dest.x >= 0 and dest != colony.base_cell():
			m.base = dest
	_remember(v, "anexión")
	if to_army:
		said.emit("%d personas de %s se unen a tu ejército y vienen a seguirte (los niños van a tu base)." % [n, vd["name"]])
	else:
		said.emit("%d personas de %s vienen a vivir a %s. Ponlas a trabajar en Trabajos." % [n, vd["name"], colony.base_name(dest if dest.x >= 0 else colony.base_cell())])
	_say_once("people_eat", "La gente come 2 al día (fruta, carne seca o carne). Si pasan hambre, se van.")


## How many more people a big settlement can send at once.
func more_migrants(v: int) -> int:
	return clampi(villages[v]["population"] / 10, MIGRANTS_MORE, MIGRANTS_MORE_MAX)


## What this settlement lacks right now: [item, amount] (or [] if nothing).
func want_of(v: int) -> Array:
	var vd: Dictionary = villages[v]
	if clock.total_minutes < vd.get("want_until", 0.0):
		return []
	if not vd.has("want"):
		var opts: Array = SCARCE.get(world.region_at(vd["center"]), SCARCE[WorldGen.R.JUNGLE])
		vd["want"] = opts[rng.randi() % opts.size()]
	return vd["want"]


## Give them what they lack: they like you a lot more than with a plain gift.
func give_want(v: int) -> void:
	var w := want_of(v)
	if w.is_empty():
		return
	var vd: Dictionary = villages[v]
	if player.inv.get(w[0], 0) < w[1]:
		said.emit("No tienes %d de %s." % [w[1], Items.label(w[0]).to_lower()])
		return
	player.inv[w[0]] -= w[1]
	_want_effect(v)


func _want_effect(v: int) -> void:
	var vd: Dictionary = villages[v]
	vd["attitude"] = minf(100.0, vd["attitude"] + WANT_ATTITUDE)
	vd.erase("want")
	vd["want_until"] = clock.total_minutes + WANT_EVERY_DAYS * 1440.0
	_meet(v)
	_remember(v, "ayuda")
	said.emit("En %s les hacía mucha falta. Ahora están: %s." % [vd["name"], level_name(vd["attitude"])])


## Traders swap goods with you (if they don't hate you).
func trade(v: int, k: int) -> void:
	var vd: Dictionary = villages[v]
	var offers: Array = trades_of(v)
	if k < 0 or k >= offers.size():
		return
	if vd["attitude"] < -20.0:
		said.emit("%s no quiere tratos contigo." % vd["name"])
		return
	var o: Array = offers[k]
	if player.inv.get(o[0], 0) < o[1]:
		said.emit("No tienes %d de %s." % [o[1], Items.label(o[0]).to_lower()])
		return
	player.inv[o[0]] -= o[1]
	player.add_item(o[2], o[3])
	vd["attitude"] = minf(100.0, vd["attitude"] + 3.0)
	_meet(v)
	said.emit("Trato hecho con %s: das %d de %s y recibes %d de %s." % [vd["name"], o[1], Items.label(o[0]).to_lower(), o[3], Items.label(o[2]).to_lower()])


# --- messengers: gifts and caravans without going there --------------------

## Your messengers walk (about this many steps an hour) with gifts and goods.
const MESSENGER_STEPS_PER_HOUR := 40.0
var errands: Array = []
## What a send-to-all couldn't cover (item -> amount), for its summary.
var errand_missing := {}


## Hours for a messenger from your main base to a village (half by road).
func errand_hours(v: int) -> float:
	var d: Vector2i = villages[v]["center"] - colony.base_cell()
	var h := float(maxi(absi(d.x), absi(d.y))) / MESSENGER_STEPS_PER_HOUR
	if villages[v].get("road", false):
		h /= World.ROAD_SPEED
	return maxf(1.0, h)


## Your villages, nearest to your main base first.
func your_villages() -> Array:
	var base := colony.base_cell()
	var out := []
	for i in villages.size():
		if is_yours(i) or villages[i]["status"] == OCCUPIED:
			out.append(i)
	out.sort_custom(func(a: int, b: int) -> bool:
		return (villages[a]["center"] - base).length_squared() < (villages[b]["center"] - base).length_squared())
	return out


## Edict of the roads: each day your people build a stone causeway ten tiles
## wide from your main base toward your villages, nearest first (1 stone per
## tile), clearing trees and rocks, with lamps along both sides and a
## watchtower every stretch.
func pave_roads() -> int:
	if not edict_roads:
		return 0
	var budget := [ROAD_PER_DAY]
	var from := _walkable_near(colony.base_cell() + Vector2i(1, 1))
	var towers_up := 0
	for v in your_villages():
		var vd: Dictionary = villages[v]
		if vd.get("road_w", false):
			continue
		var to := _walkable_near(vd["center"] + Vector2i(2, 2))
		var path := world.find_path(from, to)
		if path.is_empty():
			continue
		var done := true
		for i in path.size():
			var c: Vector2i = path[i]
			if not _pave_across(c, budget):
				done = false
				break
			var nxt: Vector2i = path[mini(i + 1, path.size() - 1)]
			var dir := (nxt - c).clamp(Vector2i(-1, -1), Vector2i(1, 1))
			if dir == Vector2i.ZERO:
				dir = Vector2i(1, 0)
			var perp := Vector2i(-dir.y, dir.x)
			if i % ROAD_LAMP_EVERY == 0:
				_road_lamp(c, perp, 4)
				_road_lamp(c, perp, -5)
			if i % ROAD_TOWER_EVERY == ROAD_TOWER_EVERY / 2 and _road_tower(c, perp):
				towers_up += 1
		if budget[0] <= 0 and not done:
			break
		if done:
			vd["road_w"] = true
			if not vd.get("road", false):
				vd["road"] = true
				said.emit("La calzada de piedra ya llega a %s: tus mensajeros y caravanas van al doble de rápido, y tu gente camina más rápido por ella." % vd["name"])
			else:
				said.emit("La gran calzada a %s está terminada: diez de ancho, empedrada, con lámparas y torres." % vd["name"])
		elif player.inv.get("stone", 0) < 1:
			_say_once("road_nostone%d" % clock.day(), "Tus calzadas se detienen: no hay piedra (1 por casilla).")
			break
	if towers_up > 0:
		colony.vision_dirty = true
	return ROAD_PER_DAY - budget[0]


## Paves the strip across the road at this step. False when the day's work
## or the stone ran out before finishing it.
func _pave_across(c: Vector2i, budget: Array) -> bool:
	var lo := -ROAD_WIDTH / 2
	for dy in range(lo, lo + ROAD_WIDTH):
		for dx in range(lo, lo + ROAD_WIDTH):
			var t := c + Vector2i(dx, dy)
			if not world.in_bounds(t) or world.ground_at(t) == TileTypes.Ground.ROAD:
				continue
			var g := world.ground_at(t)
			if g == TileTypes.Ground.WATER or g == TileTypes.Ground.MOAT or g == TileTypes.Ground.SNOW:
				continue
			var o := world.obj_at(t)
			if o != TileTypes.Obj.NONE and not ROAD_CLEARS.has(o):
				continue  # Buildings, walls, deposits: the road goes around.
			if world.plans.has(t) or _in_complex(t):
				continue  # Your plans and your orchards, fields and pens stay.
			if budget[0] <= 0 or player.inv.get("stone", 0) < 1:
				return false
			if o != TileTypes.Obj.NONE:
				var gives: String = ROAD_CLEARS[o]
				if gives != "":
					player.add_item(gives, maxi(1, world.amount_at(t)) if gives == "wood" else 1)
				world.set_obj(t, TileTypes.Obj.NONE)
			player.inv["stone"] -= 1
			world.set_ground(t, TileTypes.Ground.ROAD)
			budget[0] -= 1
	return true


func _in_complex(c: Vector2i) -> bool:
	if colony.complexes == null:
		return false
	for cx in colony.complexes.list:
		if (cx["rect"] as Rect2i).has_point(c):
			return true
	return false


## A lamp on the edge of the causeway (none if one is already close).
func _road_lamp(c: Vector2i, perp: Vector2i, side: int) -> void:
	var at := c + perp * side
	if world.ground_at(at) != TileTypes.Ground.ROAD or world.obj_at(at) != TileTypes.Obj.NONE:
		return
	for k in range(1, 4):
		if not world.is_walkable(at - perp * signi(side) * k):
			return  # A narrow pass: keep it open.
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			if world.obj_at(at + Vector2i(dx, dy)) == TileTypes.Obj.LAMP:
				return
	world.set_obj(at, TileTypes.Obj.LAMP)


## A watchtower beside the causeway, when none watches this stretch.
func _road_tower(c: Vector2i, perp: Vector2i) -> bool:
	for t in world.towers:
		if maxi(absi(t.x - c.x), absi(t.y - c.y)) <= ROAD_TOWER_EVERY / 2:
			return false
	var cost: Dictionary = Player.BUILD_COST[TileTypes.Obj.WATCHTOWER]
	if not player.can_pay(cost):
		_say_once("roadtower_nomat%d" % clock.day(), "Tus calzadas quieren torres cada tramo, pero faltan materiales: %s cada una." % Items.cost_text(cost))
		return false
	for side in [6, -7, 7, -8]:
		var at: Vector2i = c + perp * side
		if world.can_build_at(at) and not world.plans.has(at) and not _in_complex(at):
			player._pay(cost)
			world.set_obj(at, TileTypes.Obj.WATCHTOWER)
			return true
	return false


## The Ladder of Worship, every day, for each village of yours by its faith.
func ladder() -> void:
	if not edict_ladder:
		return
	var made := {}
	var warriors := 0
	for v in your_villages():
		var vd: Dictionary = villages[v]
		var att: float = vd["attitude"]
		var holy: bool = vd.get("consecrated", false)
		var work := 2 if holy else 1
		if att >= LOYAL:
			# Loyal: you taught them your crafts; they make the basics for you.
			for k in {"rope": 2, "jerky": 2, "leather": 1}.keys():
				var tech: String = {"rope": "cordage", "jerky": "smoking", "leather": "tanning"}[k]
				if research.has(tech):
					var n: int = {"rope": 2, "jerky": 2, "leather": 1}[k] * work
					player.add_item(k, n)
					made[k] = made.get(k, 0) + n
		if att >= DEVOTED:
			# Devoted: they open their stores to you: what they make is yours.
			var tribute: Dictionary = people_of(v)["tribute"]
			for item in tribute.keys():
				var n2: int = int(tribute[item]) * 2 * work
				player.add_item(item, n2)
				made[item] = made.get(item, 0) + n2
			for item in {"stone": 5, "wood": 5}.keys():
				player.add_item(item, 5 * work)
				made[item] = made.get(item, 0) + 5 * work
		if att >= FANATIC and clock.day() % 7 == 0 and vd["population"] > 20:
			# Fanatics: every week one of their young joins your Iron Guard.
			var came := colony.add_humans(1, vd["center"], v)
			for m in came:
				m.age_days = maxf(m.age_days, 60.0)
				m.escort_until = clock.total_minutes + Colony.ESCORT_MINUTES
			vd["population"] -= 1
			warriors += 1
	if clock.day() % 7 == 0 and not made.is_empty():
		var parts := []
		for k in made.keys():
			parts.append("%d %s" % [made[k], Items.label(k).to_lower()])
		said.emit("La Escalera de la Adoración: tus aldeas fieles te dieron hoy %s." % ", ".join(parts))
	if warriors > 0:
		said.emit("%d jóvenes fanáticos de tus aldeas llegan a unirse a tu Guardia de Hierro: ya te siguen." % warriors)


## Fanatics who stay at the top for a week consecrate themselves to you.
func consecration() -> void:
	for v in your_villages():
		var vd: Dictionary = villages[v]
		if vd.get("consecrated", false):
			# They never stop loving you... and never stop to look after
			# themselves: unfed by your Cradle for two weeks, they waste away.
			vd["attitude"] = maxf(vd["attitude"], FANATIC)
			if clock.day() - int(vd.get("fed_day", clock.day())) > 14 and clock.day() % 7 == 0:
				var lost := maxi(1, vd["population"] * 3 / 100)
				vd["population"] = maxi(5, vd["population"] - lost)
				said.emit("En %s, consagrados a ti, trabajan sin comer y mueren bendiciendo tu nombre (%d menos). Aliméntalos con el Edicto de la Cuna." % [vd["name"], lost])
			continue
		if vd["attitude"] >= CONSECRATE_AT:
			vd["holy_days"] = int(vd.get("holy_days", 0)) + 1
			if vd["holy_days"] >= CONSECRATE_DAYS:
				vd["consecrated"] = true
				vd["fed_day"] = clock.day()
				said.emit("Una noche de tormenta, en %s untan su sangre en el tótem de tu rostro. Ya no te adoran: te pertenecen. Son tus Consagrados: nunca se rebelarán ni te dejarán, y trabajan por dos... pero no se cuidan a sí mismos." % vd["name"])
				# The free villages nearby: some want that faith, some flee from it.
				for i in villages.size():
					if is_yours(i) or villages[i]["status"] == UNKNOWN or villages[i]["status"] == DESTROYED:
						continue
					if (villages[i]["center"] - vd["center"]).length() <= 60.0:
						villages[i]["fear"] = minf(100.0, villages[i]["fear"] + 10.0)
						villages[i]["attitude"] = clampf(villages[i]["attitude"] + (5.0 if rng.randf() < 0.5 else -5.0), -100.0, 100.0)
		else:
			vd["holy_days"] = 0


func faith_name(v: int) -> String:
	return "consagrados" if villages[v].get("consecrated", false) else level_name(villages[v]["attitude"])


func roads_done() -> int:
	var n := 0
	for v in your_villages():
		if villages[v].get("road", false):
			n += 1
	return n


## Edict of the Cradle: every week your villages get jerky and salt; fed,
## they grow three times faster and love you a little more.
func cradle() -> int:
	if not edict_cradle:
		return 0
	var fed := 0
	var order := your_villages()
	if edict_devotion:
		# The most devoted first; the lukewarm (below neutral) get nothing and
		# envy the ones who eat.
		order.sort_custom(func(a: int, b: int) -> bool: return villages[a]["attitude"] > villages[b]["attitude"])
	for v in order:
		var vd: Dictionary = villages[v]
		if edict_devotion and vd["attitude"] < 10.0:
			vd["attitude"] = minf(100.0, vd["attitude"] + 1.0)
			continue
		var ration := CRADLE.duplicate()
		if edict_devotion and vd["attitude"] >= FANATIC:
			for k in ration.keys():
				ration[k] = int(ration[k]) * 2
		var pay := _cradle_pay(ration)
		if pay.is_empty():
			_say_once("cradle_short%d" % clock.day(), "No alcanzó la comida del Edicto de la Cuna para todas tus aldeas (%s, o 2 de fruta por cada carne seca, cada una)." % Items.cost_text(CRADLE))
			break
		player._pay(pay)
		vd["cradle_until"] = clock.total_minutes + CRADLE_DAYS * 1440.0
		vd["fed_day"] = clock.day()
		vd["attitude"] = minf(100.0, vd["attitude"] + (3.0 if edict_devotion and vd["attitude"] >= DEVOTED else 2.0))
		fed += 1
	if fed > 0:
		said.emit("Edicto de la Cuna: %d aldeas reciben comida y sal esta semana. Ninguna madre de tu reino pasa hambre." % fed)
	return fed


## What a Cradle ration really costs from your stores: jerky first, then
## salted meat, then fruit (2 for each jerky missing). {} = not enough.
const CRADLE_FRUIT_PER_JERKY := 2


func _cradle_pay(ration: Dictionary) -> Dictionary:
	var pay := ration.duplicate()
	var food := int(pay.get("jerky", 0))
	pay.erase("jerky")
	for k in ["jerky", "salt_meat"]:
		var n := mini(food, int(player.inv.get(k, 0)))
		if n > 0:
			pay[k] = n
			food -= n
	if food > 0:
		pay["fruit"] = food * CRADLE_FRUIT_PER_JERKY
	return pay if player.can_pay(pay) else {}


func errands_to(v: int) -> int:
	var n := 0
	for e in errands:
		if int(e["v"]) == v:
			n += 1
	return n


## Send something to a village with a messenger (one of your people).
## kind: "gift" (arg = item), "want", "trade" (arg = offer index).
## quiet: sent to many at once; no message for each (see errand_missing).
func send_errand(v: int, kind: String, arg = null, quiet := false) -> bool:
	var vd: Dictionary = villages[v]
	if world.region_at(vd["center"]) == WorldGen.R.SEA and not research.has("navigation"):
		if not quiet:
			said.emit("%s está al otro lado del mar: tus mensajeros necesitan barco (investiga Navegación)." % vd["name"])
		return false
	if colony.humans().filter(func(m: Monkey) -> bool: return m.is_adult()).is_empty():
		said.emit("No tienes personas que hagan de mensajeros. Anexa aldeas para tener gente.")
		return false
	var cost := {}
	match kind:
		"gift":
			cost = {arg: GIFT_AMOUNT.get(arg, 3)}
		"want":
			var w := want_of(v)
			if w.is_empty():
				return false
			cost = {w[0]: w[1]}
		"trade":
			var offers: Array = trades_of(v)
			if int(arg) < 0 or int(arg) >= offers.size():
				return false
			if vd["attitude"] < -20.0:
				said.emit("%s no quiere tratos contigo." % vd["name"])
				return false
			cost = {offers[int(arg)][0]: offers[int(arg)][1]}
	for k in cost.keys():
		if player.inv.get(k, 0) < int(cost[k]):
			if quiet:
				errand_missing[k] = errand_missing.get(k, 0) + int(cost[k])
			else:
				said.emit("No tienes %d de %s." % [int(cost[k]), Items.label(k).to_lower()])
			return false
	for k in cost.keys():
		player.inv[k] -= int(cost[k])
	var h := errand_hours(v)
	var now := clock.total_minutes
	errands.append({"v": v, "kind": kind, "arg": arg, "arrive": now + h * 60.0, "back": now + h * 120.0, "delivered": false})
	if not quiet:
		said.emit("Tu mensajero sale hacia %s: llega en unas %d horas%s." % [vd["name"], ceili(h), " y vuelve con lo del trato" if kind == "trade" else ""])
	return true


func _errands_tick(now: float) -> void:
	for e in errands.duplicate():
		var v := int(e["v"])
		if not e["delivered"] and now >= float(e["arrive"]):
			e["delivered"] = true
			match String(e["kind"]):
				"gift":
					_gift_effect(v, String(e["arg"]))
				"want":
					_want_effect(v)
				"trade":
					var offers: Array = trades_of(v)
					var k := int(e["arg"])
					if villages[v]["attitude"] < -20.0 or k >= offers.size():
						e["refused"] = true
						said.emit("En %s no quisieron el trato: tu mensajero vuelve con tus cosas." % villages[v]["name"])
					else:
						villages[v]["attitude"] = minf(100.0, villages[v]["attitude"] + 3.0)
						_meet(v)
			if String(e["kind"]) != "trade":
				errands.erase(e)
		elif e["delivered"] and now >= float(e["back"]):
			errands.erase(e)
			var offers2: Array = trades_of(v)
			var k2 := int(e["arg"])
			if k2 < offers2.size():
				var o: Array = offers2[k2]
				if e.get("refused", false):
					player.add_item(o[0], o[1])
				else:
					player.add_item(o[2], o[3])
					said.emit("Volvió tu mensajero de %s con %d de %s." % [villages[v]["name"], o[3], Items.label(o[2]).to_lower()])


func set_vassal(v: int, vassal: bool) -> void:
	var vd: Dictionary = villages[v]
	if vd["status"] != SUBMITTED and vd["status"] != VASSAL:
		return
	vd["status"] = VASSAL if vassal else SUBMITTED
	said.emit("%s %s." % [vd["name"], "te pagará tributo cada día (fruta y carne)" if vassal else "queda sometida y en paz, sin tributo"])


# --- simulation -----------------------------------------------------------

func advance(minutes: float) -> void:
	var now := clock.total_minutes
	var hour := int(clock.hour_f())
	if hour != _hour:
		_hour = hour
		_hourly(hour, now)
	var far_minutes := _lod.step(people, player.cell, minutes,
		func(pe: Person) -> bool: return pe.role != Person.Role.VILLAGER)
	_people_tick(_lod.near, minutes, now)
	if far_minutes > 0.0:
		_people_tick(_lod.far, far_minutes, now)
	_robust_guards(minutes)
	_cannons(minutes)
	_towers(minutes)


func _people_tick(list: Array, minutes: float, now: float) -> void:
	for pe in list:
		if not is_instance_valid(pe) or pe.is_dead():
			continue
		pe.walk(minutes)
		_think(pe, minutes, now)
		if pe.visible:
			pe.queue_redraw()


func update_visibility() -> void:
	for pe in people:
		pe.visible = pe.state != Person.State.SLEEP and fog.state_at(pe.cell) == FogOfWar.VISIBLE
		if pe.visible:
			_meet(pe.village)
			if pe.role == Person.Role.SCOUT:
				_say_once("scout_seen%d" % clock.day(), "Un explorador de los %s te vigila desde los árboles." % _pname(pe.village))
	for i in villages.size():
		if not villages[i]["seen"]:
			for h in villages[i]["huts"]:
				if fog.state_at(h) != FogOfWar.UNSEEN:
					villages[i]["seen"] = true
					_meet(i)
					said.emit("Ves chozas: %s, de los %s. Tócalas para visitarlos." % [villages[i]["name"], _pname(i)])
					break


func daily() -> void:
	build_towers()
	pave_roads()
	if clock.day() % CRADLE_DAYS == 0:
		cradle()
	ladder()
	consecration()
	var base := colony.base_cell()
	var buildings := _your_buildings()
	for i in villages.size():
		var vd: Dictionary = villages[i]
		vd["fear"] = maxf(0.0, vd["fear"] - 2.0)
		match vd["status"]:
			DESTROYED, OCCUPIED, DEFEATED:
				continue
			ANNEXED:
				var tribute_a: Dictionary = people_of(i)["tribute"]
				for item in tribute_a.keys():
					player.add_item(item, maxi(1, tribute_a[item] / 2))
				vd["attitude"] = minf(100.0, vd["attitude"] + 0.5)
				vd["fear"] = maxf(vd["fear"], 40.0)
				continue
			VASSAL:
				var tribute: Dictionary = people_of(i)["tribute"]
				for item in tribute.keys():
					player.add_item(item, tribute[item])
				vd["attitude"] = maxf(-100.0, vd["attitude"] - 1.0)
				vd["fear"] = maxf(vd["fear"], 50.0)
				continue
			SUBMITTED:
				vd["attitude"] = minf(100.0, vd["attitude"] + 1.0)
				vd["fear"] = maxf(vd["fear"], 40.0)
				continue
		var center: Vector2i = vd["center"]
		if Vector2(base).distance_to(Vector2(center)) <= PRESSURE_RADIUS:
			var near := 0
			for b in buildings:
				if Vector2(b).distance_to(Vector2(center)) <= PRESSURE_RADIUS:
					near += 1
			vd["attitude"] = maxf(-100.0, vd["attitude"] - 2.0 - near / 5.0)
		if vd["attitude"] < -30.0 and vd["status"] != UNKNOWN:
			_say_once("hostile%d" % i, "En %s hablan de ti como de un demonio que quema la selva." % vd["name"])
	powers.daily()
	conquest.daily()
	knowledge.daily()
	diplomacy.daily()
	colony._purge_said(_said)
	for c in _unreachable_targets.keys():
		if _unreachable_targets[c] <= clock.total_minutes:
			_unreachable_targets.erase(c)


func _hourly(hour: int, now: float) -> void:
	_errands_tick(now)
	for i in villages.size():
		var vd: Dictionary = villages[i]
		if vd["status"] == DESTROYED:
			continue
		if hour == 16 and (vd["status"] == UNKNOWN or vd["status"] == CONTACT) and clock.day() >= int(vd.get("next_scout", 0)):
			vd["next_scout"] = clock.day() + 4
			_send_scout(i)
		if hour == 22 and _wants_raid(i, now):
			_raid(i, now)
	if hour == 5:
		for pe in raiders():
			_retreat(pe)
	# Villagers sleep at night.
	for pe in people:
		if pe.role == Person.Role.VILLAGER:
			if hour >= 21 or hour < 6:
				pe.state = Person.State.SLEEP
				pe.path.clear()
				_move(pe, pe.home)
			elif pe.state == Person.State.SLEEP:
				pe.state = Person.State.WANDER


func _wants_raid(i: int, now: float) -> bool:
	var vd: Dictionary = villages[i]
	if is_yours(i) or vd["status"] == DESTROYED or vd["raiding"]:
		return false
	if clock.day() < RAID_FIRST_DAY or now < vd["next_raid"]:
		return false
	var reach: float = people_of(i).get("raid_range", RAID_RANGE)
	# Allies and trade partners don't raid you.
	if diplomacy.pacts.has(vd.get("people", "selva")):
		return false
	var angry := powers.is_angry(vd.get("people", "selva"))
	if angry:
		# Offended powers send war parties from anywhere (one at a time).
		return vd["warriors"] >= 3 and vd["fear"] < RAID_FEAR_LIMIT and powers.war_party_ready(vd.get("people", "selva"))
	if not people_of(i)["raids"] or Vector2(vd["center"]).distance_to(Vector2(colony.base_cell())) > reach:
		return false
	return vd["attitude"] <= RAID_ATTITUDE and vd["fear"] < RAID_FEAR_LIMIT and vd["warriors"] >= 3


func _raid(i: int, now: float) -> void:
	var vd: Dictionary = villages[i]
	vd["raiding"] = true
	vd["next_raid"] = now + RAID_COOLDOWN_DAYS * 1440.0
	if powers.is_angry(vd.get("people", "selva")):
		powers.war_party_sent(vd.get("people", "selva"))
	var n := mini(RAIDERS_MAX, maxi(3, vd["warriors"] / 5))
	var base := colony.base_cell()
	var from: Vector2i = vd["center"]
	if Vector2(from).distance_to(Vector2(base)) > 60.0:
		# A war party from far away: they march for days and appear nearby.
		var dir := Vector2(from - base).normalized()
		from = base + Vector2i((dir * 30.0).round())
	for k in n:
		var pe := _new_person(_walkable_near(from), i, Person.Role.RAIDER)
		pe.state = Person.State.RAID
		pe.timer = RAIDER_WAIT_MINUTES
		pe.speed = 1.8 if people_of(i).get("riders", false) else 0.9
		pe.mounted = people_of(i).get("riders", false)
	if people_of(i).get("beasts", false):
		# The False God's war parties bring his tamed jaguars: they hunt you
		# if you're near, otherwise they prowl your camp.
		for k in 2:
			fauna.war_beast(_walkable_near(from), player, colony.base_cell())
		said.emit("¡Entre los guerreros vienen jaguares que obedecen a un silbido!")
	said.emit("De noche se escuchan tambores... ¡%d guerreros de %s vienen con antorchas!" % [n, vd["name"]])


func _send_scout(i: int) -> void:
	var vd: Dictionary = villages[i]
	for pe in people:
		if pe.village == i and pe.role == Person.Role.SCOUT and not pe.is_dead():
			return
	var base := colony.base_cell()
	if Vector2(base).distance_to(Vector2(vd["center"])) > 45.0:
		return
	var pe := _new_person(_walkable_near(vd["center"]), i, Person.Role.SCOUT)
	var dir := Vector2(vd["center"] - base).normalized()
	pe.target = _walkable_near(base + Vector2i((dir * 8.0).round()))
	pe.state = Person.State.SCOUT
	pe.timer = 120.0
	pe.go(pe.target)


func _think(pe: Person, minutes: float, now: float) -> void:
	match pe.state:
		Person.State.WANDER:
			pe.timer -= minutes
			if pe.timer <= 0.0 and pe.path.is_empty():
				pe.timer = rng.randf_range(30.0, 90.0)
				var c: Vector2i = villages[pe.village]["center"]
				pe.go_line(c + Vector2i(rng.randi_range(-5, 5), rng.randi_range(-5, 5)))
		Person.State.SCOUT:
			if pe.path.is_empty():
				pe.timer -= minutes
				if pe.distance_to_cell(player.cell) <= 8 and not pe.visible:
					_say_once("bird%d" % clock.day(), "Escuchas un ave extraña entre los árboles... no suena como un ave.")
				if pe.timer <= 0.0:
					_retreat(pe)
		Person.State.RAID:
			_raid_step(pe, minutes, now)
		Person.State.BURN:
			_shoot(pe, now)
			pe.timer -= minutes
			if world.obj_at(pe.target) == TileTypes.Obj.NONE or not (world.obj_at(pe.target) in FLAMMABLE):
				pe.state = Person.State.RAID
			elif pe.timer <= 0.0:
				var what := _thing_name(world.obj_at(pe.target))
				world.set_obj(pe.target, TileTypes.Obj.NONE)
				said.emit("¡Los guerreros queman tu %s!" % what)
				pe.state = Person.State.RAID
		Person.State.RETREAT:
			if pe.path.is_empty():
				_despawn(pe)
		Person.State.ENVOY:
			powers.envoy_step(pe, minutes)


## A raider goes for your wooden buildings (burns them), shooting you if in range.
func _raid_step(pe: Person, minutes: float, now: float) -> void:
	_shoot(pe, now)
	# A closed gate stopped them: burn it to get in.
	if pe.blocked_at.x >= 0:
		var g := pe.blocked_at
		pe.blocked_at = Vector2i(-1, -1)
		if world.obj_at(g) == TileTypes.Obj.GATE and pe.distance_to_cell(g) <= 1:
			pe.target = g
			pe.state = Person.State.BURN
			pe.timer = BURN_WALL_MINUTES
			return
	var t := _nearest_flammable(pe)
	var sees_you := player.state != Player.State.DEAD and pe.distance_to_cell(player.cell) <= RAIDER_SIGHT
	if t.x < 0 or (sees_you and pe.distance_to_cell(player.cell) < pe.distance_to_cell(t)):
		if sees_you:
			# Archers: close in to bow range and shoot from there.
			if pe.distance_to_cell(player.cell) <= ARROW_RANGE - 1:
				pe.path.clear()
			elif (pe.path.is_empty() or pe.target != player.cell) and now >= pe.next_try:
				pe.target = player.cell
				if not pe.go(_walkable_near(player.cell)):
					pe.next_try = now + 30.0
				if pe.path.size() > ARROW_RANGE - 1:
					pe.path.resize(pe.path.size() - (ARROW_RANGE - 1))
			return
		# Nothing to burn and nobody in sight: they look around your camp,
		# and after a while they give up.
		var camp := colony.base_cell()
		if pe.distance_to_cell(camp) > 4:
			if pe.path.is_empty() or pe.target != camp:
				pe.target = camp
				if not pe.go(_walkable_near(camp)):
					_retreat(pe)
			return
		pe.timer -= minutes
		if pe.timer <= 0.0:
			_say_once("raid_gave_up%d" % clock.day(), "Los guerreros de %s no encontraron a nadie en tu campamento y se van." % villages[pe.village]["name"])
			_retreat(pe)
		elif pe.path.is_empty():
			pe.go_line(camp + Vector2i(rng.randi_range(-4, 4), rng.randi_range(-4, 4)))
		return
	if pe.distance_to_cell(t) <= 1:
		pe.target = t
		pe.state = Person.State.BURN
		pe.timer = BURN_WALL_MINUTES if t in world.gate_open or world.obj_at(t) in World.WALLS else BURN_MINUTES
		pe.path.clear()
		return
	if pe.path.is_empty() or pe.target != t:
		pe.target = t
		var spot := Vector2i(-1, -1)
		for n in world.neighbors8(t):
			if world.is_walkable(n) and not world.find_path(pe.cell, n).is_empty():
				spot = n
				break
		if spot.x < 0 or not pe.go(spot):
			# That building can't be reached: try another one.
			_unreachable_targets[t] = clock.total_minutes + 1440.0


func _shoot(pe: Person, now: float) -> void:
	if player.state == Player.State.DEAD or now < pe.next_shot:
		return
	if pe.distance_to_cell(player.cell) <= ARROW_RANGE:
		pe.next_shot = now + ARROW_EVERY
		# Resting inside your shelter, arrows can't reach you (they must burn it first).
		if player.state == Player.State.RESTING and world.near(player.cell, TileTypes.Obj.SHELTER, 1):
			return
		if rng.randf() < ARROW_HIT:
			var key: String = villages[pe.village].get("people", "selva")
			var age := knowledge.age_of(key)
			# Bronze and iron points hurt more; a people with gunpowder shoots arquebuses.
			var dmg := ARROW_DAMAGE * knowledge.power(key)
			if age >= 3:
				player.hurt(dmg, "¡Un arcabuzazo de los %s! El humo y el plomo te tumban." % _pname(pe.village))
			elif people_of(pe.village).get("poison", false):
				player.hurt(dmg * 1.6, "¡Un dardo envenenado de los %s! Te arde la sangre." % _pname(pe.village))
			else:
				player.hurt(dmg, "¡Una flecha de los %s te alcanza!" % _pname(pe.village))
		else:
			_say_once("miss%d" % clock.day(), "Una flecha pasa silbando junto a tu cabeza.")


## The fire miracle: powder bursts from your totem's mouth. Everyone within
## sight is terrified; the ash clans, who worship fire, adore you.
func fire_miracle(at: Vector2i) -> void:
	if player.inv.get("gunpowder", 0) < MIRACLE_POWDER:
		said.emit("Necesitas %d de pólvora para el milagro." % MIRACLE_POWDER)
		return
	player.inv["gunpowder"] -= MIRACLE_POWDER
	var n := 0
	for i in villages.size():
		var vd: Dictionary = villages[i]
		if Vector2(vd["center"]).distance_to(Vector2(at)) > MIRACLE_RANGE:
			continue
		n += 1
		vd["fear"] = minf(100.0, vd["fear"] + 40.0)
		if vd.get("people", "") == "ceniza":
			vd["attitude"] = minf(100.0, vd["attitude"] + 30.0)
		_remember(i, "milagro")
	said.emit("¡BOOM! Fuego azul brota de la boca de tu tótem. %s" % (
		"%d pueblos lo vieron y tiemblan." % n if n > 0 else "No hay pueblos cerca que lo vean."))


## Cannons fire on raiders within range (spending your powder).
func _cannons(minutes: float) -> void:
	_cannon_acc += minutes
	if _cannon_acc < CANNON_EVERY:
		return
	_cannon_acc = 0.0
	var r := raiders()
	if r.is_empty():
		return
	var base := colony.base_cell()
	for y in range(maxi(0, base.y - 20), mini(world.height, base.y + 21)):
		for x in range(maxi(0, base.x - 20), mini(world.width, base.x + 21)):
			var c := Vector2i(x, y)
			if world.obj_at(c) != TileTypes.Obj.CANNON or player.inv.get("gunpowder", 0) <= 0:
				continue
			for pe in r:
				if not pe.is_dead() and pe.distance_to_cell(c) <= CANNON_RANGE:
					player.inv["gunpowder"] -= 1
					if rng.randf() < CANNON_HIT:
						_kill(pe, "¡TRUENO! Tu cañón destroza a un guerrero de %s." % villages[pe.village]["name"])
					else:
						said.emit("¡TRUENO! El cañón falla, pero los guerreros tiemblan.")
					for other in raiders():
						if rng.randf() < 0.3:
							_retreat(other)
					break


## The archers on your watchtowers shoot at warriors that come close.
func _towers(minutes: float) -> void:
	_tower_acc += minutes
	if _tower_acc < CANNON_EVERY or world.towers.is_empty():
		return
	_tower_acc = 0.0
	var r := raiders()
	if r.is_empty():
		return
	var hit := TOWER_HIT + (0.15 if research.has("bow") else 0.0)
	for c in world.towers:
		for pe in r:
			if pe.is_dead() or pe.distance_to_cell(c) > TOWER_RANGE:
				continue
			if rng.randf() < hit:
				_kill(pe, "Los arqueros de tu torre de vigilancia abaten a un guerrero de %s." % villages[pe.village]["name"])
			elif pe.state != Person.State.RETREAT and rng.randf() < 0.3:
				_retreat(pe)
				_say_once("tower_scare%d" % clock.day(), "Las flechas de tu torre hacen retroceder a los guerreros.")
			break


## Where your watchtowers should go: by every village of yours and every
## base, and halfway between them when they're far apart. Each day your
## villages put up a couple (with your stone, wood and rope).
func build_towers() -> int:
	if not auto_towers:
		return 0
	var places: Array[Vector2i] = colony.bases().duplicate()
	for i in villages.size():
		if is_yours(i) or villages[i]["status"] == OCCUPIED:
			places.append(villages[i]["center"])
	var want: Array[Vector2i] = []
	for p in places:
		want.append(p)
		var nearest := Vector2i(-1, -1)
		var nd := 1 << 30
		for q in places:
			var d := maxi(absi(q.x - p.x), absi(q.y - p.y))
			if q != p and d < nd:
				nd = d
				nearest = q
		if nearest.x >= 0 and nd > TOWER_COVER * 2:
			want.append((p + nearest) / 2)
	var built := 0
	var cost: Dictionary = Player.BUILD_COST[TileTypes.Obj.WATCHTOWER]
	for w in want:
		if built >= TOWERS_PER_DAY:
			break
		var covered := false
		for t in world.towers:
			if maxi(absi(t.x - w.x), absi(t.y - w.y)) <= TOWER_COVER:
				covered = true
				break
		if covered:
			continue
		if not player.can_pay(cost):
			_say_once("towers_nomat%d" % clock.day(), "Tus aldeas quieren levantar torres de vigilancia, pero faltan materiales: %s cada una." % Items.cost_text(cost))
			return built
		var spot := _tower_spot(w)
		if spot.x < 0:
			continue
		player._pay(cost)
		world.set_obj(spot, TileTypes.Obj.WATCHTOWER)
		built += 1
	if built > 0:
		colony.vision_dirty = true
		said.emit("Tu gente levantó %d torre(s) de vigilancia. Ya tienes %d cuidando tus tierras." % [built, world.towers.size()])
	return built


func _tower_spot(c: Vector2i) -> Vector2i:
	for r in range(2, 9):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q := c + Vector2i(dx, dy)
				if world.in_bounds(q) and world.can_build_at(q) and not world.plans.has(q):
					return q
	return Vector2i(-1, -1)


## Your tamed adult Robustos (and people on guard) fight raiders next to them.
## Tamed jaguars and the boas in your moat do too.
func _robust_guards(minutes: float) -> void:
	var r := raiders()
	if r.is_empty():
		return
	for a in fauna.tamed_animals():
		var reach := 3 if a.species == "jaguar" and not a.young else (1 if a.in_moat else -1)
		if reach < 0:
			continue
		for pe in r:
			if not pe.is_dead() and a.distance_to_cell(pe.cell) <= reach:
				if rng.randf() < (0.1 if a.species == "jaguar" else 0.05) * minutes:
					var who := "Tu jaguar despedaza" if a.species == "jaguar" else "Una boa de tu foso arrastra al agua"
					_kill(pe, "¡%s a un guerrero de %s!" % [who, villages[pe.village]["name"]])
				break
	r = raiders()
	if r.is_empty():
		return
	var now := clock.total_minutes
	var zone := territory()
	var inside: Array[Person] = []
	for pe in r:
		if in_territory(pe.cell, zone):
			inside.append(pe)
	if not inside.is_empty() and not _said.has("territory_%d" % clock.day()):
		_said["territory_%d" % clock.day()] = true
		said.emit("¡Guerreros de %s entran a tu territorio! Tu gente deja el trabajo y sale a defenderlo." % villages[inside[0].village]["name"])
	for m in colony.tamed_monkeys():
		if not m.is_adult() or m.sick:
			continue
		var escort := m.escort_until > now
		var home := not inside.is_empty() and in_territory(m.cell, zone)
		if not m.is_robust() and not m.is_human():
			# Small monkeys mob warriors when on guard or walking with you, and
			# all of them (breeders and complex workers too) when warriors
			# come into your territory, even if you're far away.
			if m.task == "guard" or escort:
				_monkey_guard(m, r, minutes)
			elif home and not _monkey_guard(m, r, minutes) and m.path.is_empty() and now >= m.next_try:
				var near: Person = null
				var nd := TERRITORY_RADIUS * 3
				for pe in inside:
					if not pe.is_dead() and m.distance_to_cell(pe.cell) < nd:
						nd = m.distance_to_cell(pe.cell)
						near = pe
				if near != null:
					# Drop the job for now; they go back to it after the fight.
					colony._reserved.erase(m.target)
					m.target = Colony.NO_CELL
					m.state = Monkey.State.IDLE
					m.wait = 30.0
					if not m.go(near.cell):
						m.next_try = now + 30.0
			continue
		# Robustos always; your people when on guard, walking with you, or
		# when warriors are inside your territory.
		if not (m.is_robust() or m.task == "guard" or escort or home):
			continue
		var target: Person = null
		var best := GUARD_ENGAGE + 1
		for pe in r:
			if pe.is_dead():
				continue
			var d := m.distance_to_cell(pe.cell)
			if d < best:
				best = d
				target = pe
		# Defending home: they go after any warrior inside the territory.
		if target == null and home:
			best = TERRITORY_RADIUS * 3
			for pe in inside:
				if not pe.is_dead() and m.distance_to_cell(pe.cell) < best:
					best = m.distance_to_cell(pe.cell)
					target = pe
		if target == null:
			continue
		if best <= ROBUST_GUARD_RANGE:
			if rng.randf() < ROBUST_KILL_PER_TICK * minutes:
				var who := "Un Robusto aplasta" if m.is_robust() else "Uno de tus guardias abate"
				_kill(target, "¡%s a un guerrero de %s!" % [who, villages[target.village]["name"]])
		elif m.is_human() and best <= GUARD_SHOOT_RANGE and rng.randf() < (GUARD_SHOOT_PER_TICK + player.weapon_bonus() * 0.1) * minutes * (3.0 if player.inv.get("machine_gun", 0) > 0 else 1.0) * (1.0 if m.task == "guard" else CIVILIAN_SHOT):
			_kill(target, "¡%s derriba de un flechazo a un guerrero de %s!" % ["Un guardia tuyo" if m.task == "guard" else "Uno de los tuyos", villages[target.village]["name"]])
		elif m.path.is_empty() and now >= m.next_try:
			# Go after the warrior.
			if not m.go(target.cell):
				m.next_try = now + 30.0


## A small guard monkey near a raider: harass. Several together can drive
## a warrior off, and now and then bring one down.
func _monkey_guard(m: Monkey, r: Array[Person], minutes: float) -> bool:
	for pe in r:
		if pe.is_dead() or m.distance_to_cell(pe.cell) > MONKEY_GUARD_RANGE:
			continue
		if not _said.has("monkey_alarm_%d" % clock.day()):
			_said["monkey_alarm_%d" % clock.day()] = true
			said.emit("¡Tus monos chillan y avientan piedras a los guerreros!")
		if rng.randf() < MONKEY_HARASS_PER_TICK * minutes:
			if rng.randf() < MONKEY_KILL_SHARE:
				_kill(pe, "¡Una banda de tus monos tumba a un guerrero de %s!" % villages[pe.village]["name"])
			elif pe.state != Person.State.RETREAT:
				_retreat(pe)
				said.emit("Un guerrero huye de tus monos.")
		return true
	return false


## Your spear or bow against a person (raider or scout).
func strike(pe: Person) -> void:
	if pe == null or not is_instance_valid(pe) or pe.is_dead():
		return
	var chance := minf(0.95, HIT_CHANCE + (0.1 if research.has("bow") else 0.0) + player.shot_bonus())
	if rng.randf() < chance:
		var v := pe.village
		if pe.role == Person.Role.EMISSARY:
			powers.emissary_killed(pe)
			_kill(pe, "Matas al emisario de %s. Cuando se sepa, su pueblo entero querrá tu sangre." % _pname(v))
			return
		_kill(pe, "¡Abatiste a un guerrero de %s!" % villages[v]["name"])
	else:
		said.emit("¡Fallas! El guerrero se cubre entre los árboles.")
		pe.next_shot = 0.0


## What a fallen warrior had on him (realistic: his weapon, maybe a hide).
func _loot(pe: Person) -> void:
	if pe.role == Person.Role.VILLAGER:
		return
	var got := []
	var r := rng.randf()
	var kingdom: bool = people_of(pe.village).get("kingdom", false)
	if kingdom and r < 0.3:
		got.append("bronze_weapons")
	elif r < 0.45:
		got.append("spear")
	elif r < 0.75:
		got.append("bow")
	if rng.randf() < 0.3:
		got.append("hide")
	for item in got:
		player.add_item(item, 1)
	if not got.is_empty():
		said.emit("Le quitas: %s." % ", ".join(got.map(func(i: String) -> String: return Items.label(i).to_lower())))


func _kill(pe: Person, text: String) -> void:
	if pe.is_dead():
		return
	var v := pe.village
	var vd: Dictionary = villages[v]
	_loot(pe)
	pe.state = Person.State.DEAD
	people.erase(pe)
	pe.queue_free()
	vd["warriors"] = maxi(0, vd["warriors"] - 1)
	vd["population"] = maxi(0, vd["population"] - 1)
	vd["fear"] = minf(100.0, vd["fear"] + 12.0)
	vd["attitude"] = maxf(-100.0, vd["attitude"] - 5.0)
	_remember(v, "muerte")
	said.emit(text)
	var left := 0
	for x in raiders():
		if x.village == v:
			left += 1
	if left == 0:
		# Nobody left of that war party: the village can raid again later.
		vd["raiding"] = false
	if vd["raiding"] and left <= 1:
		for x in raiders():
			if x.village == v:
				_retreat(x)
		if left <= 1:
			said.emit("Los guerreros de %s huyen a la selva." % vd["name"])


func _retreat(pe: Person) -> void:
	pe.state = Person.State.RETREAT
	pe.speed = 1.0
	if not pe.go(_walkable_near(villages[pe.village]["center"])):
		_despawn(pe)


func _despawn(pe: Person) -> void:
	var v := pe.village
	if pe.is_dead():
		return
	# Out of the game right away: lists that still hold it this tick skip it.
	pe.state = Person.State.DEAD
	people.erase(pe)
	pe.queue_free()
	if pe.role == Person.Role.RAIDER:
		var any := false
		for x in raiders():
			if x.village == v:
				any = true
		if not any:
			villages[v]["raiding"] = false


# --- helpers --------------------------------------------------------------

func _nearest_flammable(pe: Person) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	var base := colony.base_cell()
	for y in range(maxi(0, base.y - 20), mini(world.height, base.y + 21)):
		for x in range(maxi(0, base.x - 20), mini(world.width, base.x + 21)):
			var c := Vector2i(x, y)
			if world.obj_at(c) in FLAMMABLE and _unreachable_targets.get(c, 0.0) <= clock.total_minutes:
				var d := (c - pe.cell).length_squared()
				if d < best_d:
					best_d = d
					best = c
	return best


func _your_buildings() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var base := colony.base_cell()
	for y in range(maxi(0, base.y - 25), mini(world.height, base.y + 26)):
		for x in range(maxi(0, base.x - 25), mini(world.width, base.x + 26)):
			var o := world.obj_at(Vector2i(x, y))
			if o in FLAMMABLE or o == TileTypes.Obj.FIRE or o == TileTypes.Obj.STONE_WALL:
				out.append(Vector2i(x, y))
	return out


func _thing_name(o: int) -> String:
	return {
		TileTypes.Obj.SHELTER: "refugio", TileTypes.Obj.PALISADE: "empalizada", TileTypes.Obj.GATE: "puerta",
		TileTypes.Obj.TRAP: "trampa", TileTypes.Obj.CORRAL: "corral", TileTypes.Obj.TOTEM: "tótem",
	}.get(o, "construcción")


func _meet(v: int) -> void:
	if villages[v]["status"] == UNKNOWN:
		villages[v]["status"] = CONTACT


func _remember(v: int, what: String) -> void:
	var mem: Array = villages[v]["memory"]
	mem.append([clock.day(), what])
	if mem.size() > 20:
		mem.pop_front()


func _spawn() -> void:
	# The Hijos de la Selva first (indices 0..2 stay the villages near you).
	for key in ["selva", "ceniza", "agua", "piedra", "dardos", "jaguar", "cazadores", "dorados", "jinetes", "oasis", "falso_dios"]:
		_spawn_people(key)
	_make_minor_peoples()
	spawn_islands()


## A dozen small peoples scattered over the continent, different every game.
func _make_minor_peoples() -> void:
	var names := MINOR_NAMES.duplicate()
	var regions := REGION_GOODS.keys()
	for k in MINOR_PEOPLES:
		if names.is_empty():
			break
		var name: String = names.pop_at(rng.randi() % names.size())
		var reg: int = regions[rng.randi() % regions.size()]
		var att := rng.randf_range(-40.0, 20.0)
		var goods: String = REGION_GOODS[reg]
		var key := "menor_%d" % k
		var trader := rng.randf() < 0.35
		extra_peoples[key] = {
			"name": name, "region": reg, "villages": rng.randi_range(1, 3), "pop": Vector2i(15, 40),
			"attitude": Vector2(att - 10.0, att + 10.0), "courage": rng.randf_range(0.6, 1.4),
			"raids": att < -15.0, "trader": trader, "minor": true,
			"names": [name], "tribute": {goods: 2}, "gifts": ["fruit", "meat"],
			"trades": [["fruit", 4, goods, 2]] if trader else [],
			"paint": Color.from_hsv(rng.randf(), 0.6, 0.8), "skin": Color("a8784e"),
		}
		_spawn_people(key)


func _people_def(key: String) -> Dictionary:
	return PEOPLES[key] if PEOPLES.has(key) else extra_peoples.get(key, PEOPLES["selva"])


func _spawn_people(key: String) -> void:
	var pd := _people_def(key)
	var want: int = pd["villages"]
	var near_you := key == "selva"
	var centers: Array[Vector2i] = []
	var tries := 0
	while centers.size() < want and tries < 9000:
		tries += 1
		# If the map is tight, relax distances little by little.
		var relax := float(tries / 3000)
		var c := Vector2i(rng.randi_range(6, world.width - 7), rng.randi_range(6, world.height - 7))
		var d := Vector2(c).distance_to(Vector2(world.spawn))
		if near_you:
			if d < 18.0 - relax * 4.0 or d > 38.0 + relax * 8.0:
				continue
		elif world.region_at(c) != pd["region"] or d < 25.0:
			continue
		if pd.has("u"):
			var ur: Vector2 = pd["u"]
			var u := float(c.x) / world.width
			if u < ur.x or u > ur.y:
				continue
		var ok := true
		for o in centers:
			if Vector2(o).distance_to(Vector2(c)) < 13.0 - relax * 2.0:
				ok = false
		for v in villages:
			if Vector2(v["center"]).distance_to(Vector2(c)) < 12.0:
				ok = false
		if not ok or not world.is_climbable(c) or world.find_climb_path(world.spawn, c).is_empty():
			continue
		var water := 0
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				if world.ground_at(c + Vector2i(dx, dy)) == TileTypes.Ground.WATER:
					water += 1
		if water > 6 + int(relax) * 4 + (10 if key == "agua" else 0):
			continue
		centers.append(c)
	_found(key, centers)


## The Thousand Islands: one settlement per island (the biggest is the capital).
func spawn_islands() -> void:
	var centers: Array[Vector2i] = []
	for isl in world.islands:
		if centers.size() < int(PEOPLES["islas"]["villages"]):
			centers.append(isl[0])
	_found("islas", centers)


## The Children of Smoke land on the east coast and build fortified ports.
func spawn_coast(key: String) -> Array[int]:
	var pd := _people_def(key)
	var centers: Array[Vector2i] = []
	var tries := 0
	while centers.size() < int(pd["villages"]) and tries < 6000:
		tries += 1
		var c := Vector2i(rng.randi_range(int(world.width * 0.84), int(world.width * 0.93)), rng.randi_range(20, world.height - 20))
		if world.region_at(c) == WorldGen.R.SEA or not world.is_climbable(c):
			continue
		var sea := false
		for dx in range(1, 12):
			if world.region_at(c + Vector2i(dx, 0)) == WorldGen.R.SEA:
				sea = true
				break
		if not sea:
			continue
		var ok := true
		for o in centers:
			if Vector2(o).distance_to(Vector2(c)) < 30.0:
				ok = false
		for v in villages:
			if Vector2(v["center"]).distance_to(Vector2(c)) < 14.0:
				ok = false
		if ok and not world.find_climb_path(world.spawn, c).is_empty():
			centers.append(c)
	var first := villages.size()
	_found(key, centers)
	var out: Array[int] = []
	for i in range(first, villages.size()):
		out.append(i)
	return out


func _found(key: String, centers: Array[Vector2i]) -> void:
	var pd := _people_def(key)
	var names: Array = pd["names"]
	for k in centers.size():
		var c := centers[k]
		# Clear the village ground and set the huts in a ring.
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var n := c + Vector2i(dx, dy)
				if world.in_bounds(n) and world.ground_at(n) != TileTypes.Ground.WATER and world.obj_at(n) != TileTypes.Obj.NONE:
					world.set_obj(n, TileTypes.Obj.NONE)
		var city: bool = pd.get("kingdom", false) and k == 0
		var huts: Array[Vector2i] = []
		var n_huts := rng.randi_range(HUTS.x, HUTS.y) + (5 if city else 0)
		for j in n_huts:
			var ang := TAU * j / n_huts + rng.randf_range(-0.2, 0.2)
			var h := c + Vector2i((Vector2(cos(ang), sin(ang)) * (3.0 if city else 2.6)).round())
			if world.in_bounds(h) and world.ground_at(h) != TileTypes.Ground.WATER and not huts.has(h):
				world.set_obj(h, TileTypes.Obj.HUT)
				huts.append(h)
		var pr: Vector2i = pd["pop"]
		var pop := rng.randi_range(pr.x, pr.y)
		if city:
			pop = int(pop * 2.5)
		var ar: Vector2 = pd["attitude"]
		var idx := villages.size()
		villages.append({
			"name": names[k % names.size()] if k < names.size() else "%s %d" % [names[0], k + 1],
			"people": key, "center": c, "huts": huts, "size": "ciudad" if city else ("pueblo" if pop > 80 else "aldea"),
			"population": pop, "warriors": pop / 3,
			"attitude": rng.randf_range(ar.x, ar.y), "fear": 0.0,
			"status": UNKNOWN, "next_raid": 0.0, "raiding": false, "memory": [], "seen": false,
		})
		for j in VISIBLE_VILLAGERS:
			_new_person(_walkable_near(c + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))), idx, Person.Role.VILLAGER)


## The people (dictionary in PEOPLES or a minor people) a village belongs to.
func people_of(v: int) -> Dictionary:
	return _people_def(villages[v].get("people", "selva"))


func trades_of(v: int) -> Array:
	var key: String = villages[v].get("people", "selva")
	if TRADES.has(key):
		return TRADES[key]
	return people_of(v).get("trades", [])


func _pname(v: int) -> String:
	return people_of(v)["name"]


func _new_person(c: Vector2i, v: int, role: int) -> Person:
	var pe := Person.new()
	pe.z_index = 4
	add_child(pe)
	pe.setup(world, c, rng, v, role)
	_lod.dirty()
	if v >= 0 and v < villages.size():
		pe.set_colors(people_of(v)["skin"], people_of(v)["paint"])
	people.append(pe)
	return pe


func _move(pe: Person, c: Vector2i) -> void:
	pe.cell = c
	pe.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5


func _walkable_near(c: Vector2i) -> Vector2i:
	c = Vector2i(clampi(c.x, 0, world.width - 1), clampi(c.y, 0, world.height - 1))
	for r in 6:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if world.is_walkable(n):
					return n
	return c


func _say_once(key: String, text: String) -> void:
	if not _said.has(key):
		_said[key] = true
		said.emit(text)
