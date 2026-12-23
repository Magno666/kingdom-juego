class_name Knowledge
extends RefCounted
## What each people knows (docs/MECANICAS.md §2, docs/CIVILIZACIONES.md):
## they climb the same ages you do, limited by what they have at hand. A
## people without tin doesn't reach bronze unless it trades, conquers or
## copies (from neighbors, or from you if you're allies or trade partners).

const R := WorldGen.R
const AGE_NAMES := ["de Piedra", "del Bronce", "del Hierro", "de la Pólvora", "del Vapor"]
## Points to climb from each age to the next.
const AGE_COST := [80.0, 140.0, 220.0, 320.0]
## Fighting power of each age: better weapons and armor.
const AGE_POWER := [1.0, 1.3, 1.7, 2.4, 3.2]
## The highest age they can reach on their own for now (the steam age comes later).
const MAX_AGE := 3
## What each age needs at hand (all of it): bronze is copper and tin, iron
## is iron ore, gunpowder is saltpeter and sulfur, steam is coal and iron.
const NEEDS := {
	1: ["copper", "tin"],
	2: ["iron"],
	3: ["saltpeter", "sulfur"],
	4: ["coal", "iron"],
}
const MATERIAL_NAME := {"copper": "cobre", "tin": "estaño", "iron": "hierro", "saltpeter": "salitre", "sulfur": "azufre", "coal": "carbón"}
## Deposits that give each material.
const DEPOSITS := {
	TileTypes.Obj.ORE_COPPER: "copper", TileTypes.Obj.ORE_TIN: "tin", TileTypes.Obj.ORE_IRON: "iron",
	TileTypes.Obj.SALTPETER: "saltpeter", TileTypes.Obj.SULFUR: "sulfur", TileTypes.Obj.COAL: "coal",
}
## What of your stock counts as each material when you trade with them.
const YOUR_STOCK := {
	"copper": ["copper_ore", "copper", "bronze"], "tin": ["tin_ore", "tin", "bronze"],
	"iron": ["iron_ore", "iron", "steel"], "saltpeter": ["saltpeter"], "sulfur": ["sulfur"], "coal": ["coal"],
}
## Imports: units of a material bought before they can work with it, how
## far caravans go between two peoples, and the daily chance a close one
## brings a unit. Farther, it goes from people to people.
const IMPORT_NEED := 5
const TRADE_RANGE := 220.0
const IMPORT_CHANCE := 0.35
## Each people a load passes through on its way takes a cut (counts as distance).
const HOP_CUT := 80.0
## Selling to them: every so many days, base price in their goods.
const SELL_EVERY_DAYS := 3
const PRICE_BASE := 2
const YOU := "_you"
## A settlement works the deposits this close to it.
const MATERIAL_RANGE := 40
## Deposits get mined out (by you too): look again every so many days.
const RESCAN_DAYS := 15
## Where they start (the rest start in the stone age).
## (The Dorados and the Oasis trade for their tin; the Stone Lords mine it.)
const START_AGE := {"piedra": 1, "dorados": 1, "oasis": 1, "falso_dios": 2, "islas": 2, "humo": 4}
const BASE_RATE := 0.4
const POP_PER_POINT := 250.0
const TRADER_BONUS := 1.3
const GOD_BONUS := 1.5
## Learning from a more advanced neighbor (or ally) each day.
const COPY_RATE := 0.5
const NEIGHBOR_RANGE := 140.0
const DISCOVERY := [
	"", "aprendieron a fundir bronce", "aprendieron a forjar hierro", "aprendieron a hacer pólvora",
	"tienen máquinas de vapor",
]

var t: Tribes
var ages := {}
var points := {}
## village index -> [materials near it], and the day it was looked at.
var _near := {}
## people key -> {material: units bought}
var stock := {}


func _init(tribes: Tribes) -> void:
	t = tribes


func save_state() -> Dictionary:
	return {"ages": ages, "points": points, "stock": stock}


func load_state(d: Dictionary) -> void:
	ages = d.get("ages", {})
	points = d.get("points", {})
	stock = d.get("stock", {})


func age_of(key: String) -> int:
	if not ages.has(key):
		ages[key] = START_AGE.get(key, 0)
	return int(ages[key])


func age_name(key: String) -> String:
	return "Edad " + AGE_NAMES[age_of(key)]


func power(key: String) -> float:
	return AGE_POWER[age_of(key)]


## Your own age, from what you've researched.
func your_age() -> int:
	var r := t.research
	if r == null:
		return 0
	if r.has("steam_engine"):
		return 4
	if r.has("gunpowder"):
		return 3
	if r.has("iron"):
		return 2
	if r.has("bronze"):
		return 1
	return 0


## Peoples that still have settlements of their own.
func living_peoples() -> Array[String]:
	var out: Array[String] = []
	for vd in t.villages:
		var k: String = vd.get("people", "selva")
		if not (k in out) and not t.is_yours(t.villages.find(vd)) and vd["status"] != Tribes.DESTROYED:
			out.append(k)
	return out


## Materials a settlement has close at hand (deposits within reach).
func materials_near(v: int) -> Array:
	var day := t.clock.day()
	var cached: Dictionary = _near.get(v, {})
	if not cached.is_empty() and day - int(cached["day"]) < RESCAN_DAYS:
		return cached["list"]
	var out := []
	var c: Vector2i = t.villages[v]["center"]
	var w := t.world
	for y in range(maxi(0, c.y - MATERIAL_RANGE), mini(w.height, c.y + MATERIAL_RANGE + 1)):
		for x in range(maxi(0, c.x - MATERIAL_RANGE), mini(w.width, c.x + MATERIAL_RANGE + 1)):
			var o := w.obj_at(Vector2i(x, y))
			if DEPOSITS.has(o) and not (DEPOSITS[o] in out):
				out.append(DEPOSITS[o])
	# Spread the rescans over the days (not every village on the same day).
	_near[v] = {"day": day if not cached.is_empty() else day - v % RESCAN_DAYS, "list": out}
	return out


## What a people mines itself: the deposits near its own settlements.
func own_materials(key: String) -> Array:
	var out := []
	for i in t.villages.size():
		var vd: Dictionary = t.villages[i]
		if vd.get("people", "") == key and not t.is_yours(i) and vd["status"] != Tribes.DESTROYED:
			for m in materials_near(i):
				if not (m in out):
					out.append(m)
	return out


## What a people can work with: its own deposits, plus what it has bought
## enough of (imports arrive by caravan, little by little).
func materials(key: String) -> Array:
	var out := own_materials(key)
	var st: Dictionary = stock.get(key, {})
	for m in st.keys():
		if int(st[m]) >= IMPORT_NEED and not (m in out):
			out.append(m)
	return out


## Units of a material a people has bought.
func imported(key: String, m: String) -> int:
	return int(stock.get(key, {}).get(m, 0))


func _add_stock(key: String, m: String, n: int) -> void:
	if not stock.has(key):
		stock[key] = {}
	stock[key][m] = int(stock[key].get(m, 0)) + n


## Closest distance between two peoples' settlements (or from your base).
func distance(a: String, b: String) -> float:
	var best := INF
	var bc: Array = [t.colony.base_cell()] if b == YOU else _centers(b)
	for x in _centers(a):
		for y in bc:
			best = minf(best, Vector2(x).distance_to(Vector2(y)))
	return best


## Daily chance a caravan brings a unit along a trade route of this cost:
## close is easy; far, through many hands, slow (and dear) but possible.
static func import_chance(cost: float) -> float:
	if cost == INF:
		return 0.0
	var f := TRADE_RANGE / (TRADE_RANGE + cost)
	return IMPORT_CHANCE * f * f


## Two peoples willing to trade with each other: both traders, at peace,
## and close enough for caravans to go between them.
func _trade_link(a: String, b: String) -> float:
	if not t._people_def(a).get("trader", false) or not t._people_def(b).get("trader", false):
		return INF
	if t.powers.at_war(a, b):
		return INF
	var d := _dist(a, b)
	return d if d <= TRADE_RANGE else INF


var _dist_day := -1
var _dist_cache := {}


func _dist(a: String, b: String) -> float:
	if _dist_day != t.clock.day():
		_dist_day = t.clock.day()
		_dist_cache.clear()
	var k := a + "|" + b if a < b else b + "|" + a
	if not _dist_cache.has(k):
		_dist_cache[k] = distance(a, b)
	return _dist_cache[k]


## The cheapest trade route that brings a material to a people: from those
## who mine it, from people to people, each willing to trade with the next.
## Every hand it passes through adds a cut. {cost, path: [miner, ..., key]}.
func route(key: String, m: String) -> Dictionary:
	var peoples := living_peoples()
	var cost := {}
	var prev := {}
	var open: Array[String] = []
	for k in peoples:
		if k != key and m in own_materials(k) and t._people_def(k).get("trader", false):
			cost[k] = 0.0
			open.append(k)
	var done := {}
	while not open.is_empty():
		var cur: String = open[0]
		for k in open:
			if cost[k] < cost[cur]:
				cur = k
		open.erase(cur)
		if done.has(cur):
			continue
		done[cur] = true
		if cur == key:
			break
		for nxt in peoples:
			if done.has(nxt) or nxt == cur:
				continue
			var link := _trade_link(cur, nxt)
			if link == INF:
				continue
			# A middleman (not the miner) takes its cut.
			var c: float = cost[cur] + link + (HOP_CUT if prev.has(cur) else 0.0)
			if c < float(cost.get(nxt, INF)):
				cost[nxt] = c
				prev[nxt] = cur
				if not (nxt in open):
					open.append(nxt)
	if not cost.has(key):
		return {"cost": INF, "path": []}
	var path: Array[String] = [key]
	var at := key
	while prev.has(at):
		at = prev[at]
		path.push_front(at)
	return {"cost": cost[key], "path": path}


## How rare a material is: the share of living peoples that don't mine it.
func rarity(m: String) -> float:
	var all := living_peoples()
	if all.is_empty():
		return 0.0
	var lack := 0
	for k in all:
		if not (m in own_materials(k)):
			lack += 1
	return float(lack) / all.size()


## Daily trade in what they need for their next age. Traders buy from the
## nearest trading people at peace that mines it; anyone with a pact with
## you buys from your stock and pays more the rarer and farther it is.
func _trade_day() -> void:
	var day := t.clock.day()
	for key in living_peoples():
		var age := age_of(key)
		if age >= MAX_AGE:
			continue
		var own := own_materials(key)
		var trader: bool = t._people_def(key).get("trader", false)
		var with_you: bool = t.diplomacy != null and t.diplomacy.shares_with(key)
		for m in NEEDS.get(age + 1, []):
			if m in own or imported(key, m) >= IMPORT_NEED:
				continue
			if trader and t.rng.randf() < import_chance(route(key, m)["cost"]):
				_add_stock(key, m, 1)
			if with_you and day % SELL_EVERY_DAYS == 0:
				_sell(key, m)


## A caravan buys one unit of a material from your stock and pays in its goods.
func _sell(key: String, m: String) -> void:
	for item in YOUR_STOCK[m]:
		if t.player.inv.get(item, 0) <= 0:
			continue
		var goods: Array = t._people_def(key).get("tribute", {}).keys()
		if goods.is_empty():
			return
		var d := distance(key, YOU)
		var price := maxi(1, roundi(PRICE_BASE * (1.0 + d / 100.0) * (1.0 + rarity(m) * 2.0)))
		t.player.inv[item] -= 1
		var pay: String = goods[t.rng.randi() % goods.size()]
		t.player.add_item(pay, price)
		_add_stock(key, m, 1)
		t.said.emit("Una caravana de %s te compra 1 %s y paga %d %s%s." % [t._people_def(key)["name"], Items.label(item).to_lower(), price,
			Items.label(pay).to_lower(), _why_dear(rarity(m), d)])
		return


## Can they make what this age needs?
func can_reach(key: String, age: int) -> bool:
	return lacking(key, age).is_empty()


func lacking(key: String, age: int) -> Array:
	var have := materials(key)
	var out := []
	for m in NEEDS.get(age, []):
		if not (m in have):
			out.append(m)
	return out


func missing(key: String) -> String:
	var next := age_of(key) + 1
	if next > MAX_AGE:
		return ""
	var names: Array[String] = []
	for m in lacking(key, next):
		names.append(MATERIAL_NAME[m])
	return " ni ".join(names)


## Daily: every people learns a little; more people learn faster; traders
## and those next to someone who knows more, faster still.
func daily() -> void:
	_trade_day()
	for key in living_peoples():
		var age := age_of(key)
		if age >= MAX_AGE:
			continue
		var pop := 0
		for i in t.villages.size():
			if t.villages[i].get("people", "") == key and not t.is_yours(i):
				pop += int(t.villages[i]["population"])
		var def := t._people_def(key)
		var rate := BASE_RATE + float(pop) / POP_PER_POINT
		if def.get("trader", false):
			rate *= TRADER_BONUS
		if key == Powers.GOD:
			rate *= GOD_BONUS
		rate += COPY_RATE * _ahead_near(key, age)
		if t.diplomacy != null and t.diplomacy.shares_with(key) and your_age() > age:
			rate += COPY_RATE * 2.0
		var cost: float = AGE_COST[age]
		var p: float = minf(cost, float(points.get(key, 0.0)) + rate)
		points[key] = p
		if p >= cost and can_reach(key, age + 1):
			# What they bought for it gets used up.
			for m in NEEDS.get(age + 1, []):
				if not (m in own_materials(key)) and stock.has(key):
					stock[key][m] = maxi(0, imported(key, m) - IMPORT_NEED)
			ages[key] = age + 1
			points[key] = 0.0
			t.powers._news([key], "Noticias: %s %s. Ahora viven en la %s." % [t._people_def(key)["name"], DISCOVERY[age + 1], "Edad " + AGE_NAMES[age + 1]])


## How many neighbor peoples know more than this one.
func _ahead_near(key: String, age: int) -> int:
	var mine := _centers(key)
	var n := 0
	for other in living_peoples():
		if other == key or age_of(other) <= age:
			continue
		var close := false
		for a in mine:
			for b in _centers(other):
				if Vector2(a).distance_to(Vector2(b)) <= NEIGHBOR_RANGE:
					close = true
					break
			if close:
				break
		if close:
			n += 1
	return n


func _centers(key: String) -> Array:
	var out := []
	for i in t.villages.size():
		if t.villages[i].get("people", "") == key and not t.is_yours(i):
			out.append(t.villages[i]["center"])
	return out


static func _why_dear(rare: float, d: float) -> String:
	if rare > 0.5 and d > 100.0:
		return " (es raro y vienen de lejos)"
	if rare > 0.5:
		return " (casi nadie lo tiene)"
	if d > 100.0:
		return " (vienen de lejos)"
	return ""


func _buying(key: String) -> String:
	var parts: Array[String] = []
	for m in NEEDS.get(age_of(key) + 1, []):
		var n := imported(key, m)
		if n > 0 and n < IMPORT_NEED:
			parts.append("%s %d de %d" % [MATERIAL_NAME[m], n, IMPORT_NEED])
	var via := ""
	for m in NEEDS.get(age_of(key) + 1, []):
		var r := route(key, m)
		if r["path"].size() > 2:
			var names: Array[String] = []
			for k in r["path"].slice(0, r["path"].size() - 1):
				names.append(t._people_def(k)["name"])
			via = "; llega de mano en mano: %s" % " → ".join(names)
			break
	if parts.is_empty():
		return via if via != "" else " y nadie se lo vende"
	return ": lo compran por caravana (%s)%s" % [", ".join(parts), via]


## A line for the village window or a spy report.
func describe(key: String) -> String:
	var age := age_of(key)
	var s := "Saben: %s" % age_name(key)
	if age < MAX_AGE:
		var lack := missing(key)
		var pct := int(100.0 * float(points.get(key, 0.0)) / AGE_COST[age])
		s += " (avanzan: %d%% hacia la %s%s)" % [pct, "Edad " + AGE_NAMES[age + 1],
			"; no tienen %s cerca%s" % [lack, _buying(key)] if lack != "" else ""]
	var yours := your_age()
	if age > yours:
		s += ". Saben más que tú."
	elif age < yours:
		s += ". Tú sabes más."
	return s
