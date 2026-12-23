class_name Plagues
extends RefCounted
## Plagues and diseases. Each one has a cure (a material or a technology);
## without it, the plague wins until it burns out by itself.
##   fever     - your people fall sick (don't work, some die); you too.
##               Cure: medicine (quina bark + herbs).
##   ants      - an anthill eats your stored fruit and your bushes.
##               Cure: burn the anthill.
##   termites  - a termite mound eats your wooden buildings.
##               Cure: burn the mound (stone doesn't get eaten).
##   bats      - vampire bats bite your animals and monkeys at night.
##               Cure: fires near where they sleep.
## (Infected wounds live in Player.)

signal started(kind: String)

const O := TileTypes.Obj
const FEVER_FIRST_DAY := 8
const FEVER_CHANCE := 0.03
const FEVER_DAYS := 12
const FEVER_DEATH := 0.12
const FEVER_RECOVER := 0.25
const FEVER_SPREAD := 0.1
const ANTS_FIRST_DAY := 6
const ANTS_CHANCE := 0.03
const TERMITES_FIRST_DAY := 10
const TERMITES_CHANCE := 0.02
const TERMITE_EVERY_DAYS := 2
const BATS_FIRST_DAY := 8
const BATS_CHANCE := 0.03
const BATS_DAYS := 10
const BAT_BITE := 0.15
const BAT_KILL := 0.3
const BAT_FIRE_RANGE := 5
const COOLDOWN_DAYS := 15
const VILLAGE_FEVER_CHANCE := 0.003
const WOODEN := [O.PALISADE, O.GATE, O.SHELTER, O.CORRAL, O.TRAP, O.TOTEM]

var world: World
var player: Player
var colony: Colony
var fauna: Fauna
var tribes: Tribes
var clock: GameClock
var research: Research
var rng := RandomNumberGenerator.new()
## kind -> state dictionary while active.
var active := {}
## kind -> day it may happen again.
var next_day := {}


func setup(w: World, p: Player, col: Colony, fa: Fauna, tr: Tribes, c: GameClock, r: Research, seed: int) -> void:
	world = w
	player = p
	colony = col
	fauna = fa
	tribes = tr
	clock = c
	research = r
	rng.seed = seed + 4242


func save_state() -> Dictionary:
	return {"active": active, "next_day": next_day, "rng": rng.state}


func load_state(d: Dictionary) -> void:
	active = d.get("active", {})
	next_day = d.get("next_day", {})
	if d.has("rng"):
		rng.state = d["rng"]


func sick_people() -> Array[Monkey]:
	var out: Array[Monkey] = []
	for m in colony.humans():
		if m.sick:
			out.append(m)
	return out


## One line per active plague, with what fixes it.
func report() -> Array[String]:
	var out: Array[String] = []
	if active.has("fever"):
		out.append("Fiebre: %d de tu gente enfermos%s. Se cura con medicina (quina + hierbas)." % [sick_people().size(),
			" y tú también" if player.sick else ""])
	if active.has("ants"):
		out.append("Hormigas: un hormiguero se come tu fruta y tus arbustos. Quémalo (2 madera).")
	if active.has("termites"):
		out.append("Termitas: un termitero se come tus construcciones de madera. Quémalo (2 madera). La piedra no se la comen.")
	if active.has("bats"):
		out.append("Vampiros: de noche muerden a tus animales y monos lejos del fuego. Pon fogatas donde duermen.")
	if player.infected:
		out.append("Tu herida está infectada: te quita salud. Cúrala con ungüento o medicina.")
	return out


func daily() -> void:
	var day := clock.day()
	_fever_day(day)
	_ants_day(day)
	_termites_day(day)
	if active.has("bats") and day >= int(active["bats"]["until"]):
		active.erase("bats")
		tribes.said.emit("Los vampiros se fueron a otra parte.")
	_maybe_start(day)
	_village_fevers()


## Bats bite at night (called every hour).
func hourly(hour: int) -> void:
	if hour == 2 and active.has("bats"):
		_bats_night()


# --- starting ----------------------------------------------------------------

func _can_start(kind: String, day: int, first: int) -> bool:
	return not active.has(kind) and day >= first and day >= int(next_day.get(kind, 0))


func _maybe_start(day: int) -> void:
	if not active.is_empty() and rng.randf() < 0.5:
		return
	var base := colony.base_cell()
	if _can_start("fever", day, FEVER_FIRST_DAY) and colony.humans().size() >= 3:
		var wet := _near_water(base)
		if rng.randf() < FEVER_CHANCE * (2.0 if wet else 1.0):
			start_fever()
			return
	if _can_start("ants", day, ANTS_FIRST_DAY) and player.inv.get("fruit", 0) >= 10 and rng.randf() < ANTS_CHANCE:
		if start_mound("ants"):
			return
	if _can_start("termites", day, TERMITES_FIRST_DAY) and _wooden_near(base).size() >= 5 and rng.randf() < TERMITES_CHANCE:
		if start_mound("termites"):
			return
	if _can_start("bats", day, BATS_FIRST_DAY) and _bat_targets().size() >= 3 and rng.randf() < BATS_CHANCE:
		start_bats()


func start_fever() -> void:
	active["fever"] = {"until": clock.day() + FEVER_DAYS}
	var people := colony.humans()
	people.shuffle()
	var n := mini(people.size(), rng.randi_range(1, 3))
	for k in n:
		people[k].sick = true
	if rng.randf() < 0.3:
		player.sick = true
	tribes.said.emit("¡Fiebre! %d de tu gente tiemblan y sudan%s. Los enfermos no trabajan y algunos pueden morir." % [n,
		"; tú también te sientes mal" if player.sick else ""])
	_started("fever")


## Ants or termites: a mound appears near your base.
func start_mound(kind: String) -> bool:
	var spot := _free_near(colony.base_cell(), 4, 10)
	if spot.x < 0:
		return false
	world.set_obj(spot, O.ANTHILL if kind == "ants" else O.TERMITE_MOUND)
	active[kind] = {"mound": spot, "day": clock.day()}
	if kind == "ants":
		tribes.said.emit("¡Hormigas! Un hormiguero salió cerca de tu base y se lleva tu fruta. Quémalo.")
	else:
		tribes.said.emit("¡Termitas! Un termitero salió cerca de tu base: se comerán tu madera. Quémalo.")
	_started(kind)
	return true


func start_bats() -> void:
	active["bats"] = {"until": clock.day() + BATS_DAYS}
	tribes.said.emit("¡Vampiros! Murciélagos que chupan sangre llegaron a la zona. De noche muerden a tus animales lejos del fuego.")
	_started("bats")


func _started(kind: String) -> void:
	next_day[kind] = clock.day() + COOLDOWN_DAYS
	started.emit(kind)


# --- each plague -------------------------------------------------------------

func _fever_day(day: int) -> void:
	if not active.has("fever"):
		return
	var spreading := day < int(active["fever"]["until"])
	var sick := sick_people()
	for m in sick:
		var r := rng.randf()
		if r < FEVER_DEATH:
			colony._kill(m, "Una persona murió de fiebre.")
		elif r < FEVER_DEATH + FEVER_RECOVER:
			m.sick = false
	if spreading and not sick.is_empty():
		for m in colony.humans():
			if not m.sick and rng.randf() < FEVER_SPREAD:
				m.sick = true
		if not player.sick and rng.randf() < FEVER_SPREAD * 0.5:
			player.sick = true
			tribes.said.emit("Te dio la fiebre.")
	if player.sick:
		if rng.randf() < FEVER_RECOVER:
			player.sick = false
			tribes.said.emit("Se te bajó la fiebre.")
	if sick_people().is_empty() and not player.sick and not spreading:
		active.erase("fever")
		tribes.said.emit("La fiebre se apagó.")
	elif not spreading and sick_people().is_empty() and not player.sick:
		active.erase("fever")


## Give medicine to the sick (you first). Returns how many were cured.
func cure_fever() -> int:
	var n := 0
	if player.sick and player.inv.get("medicine", 0) > 0:
		player.inv["medicine"] -= 1
		player.sick = false
		n += 1
	for m in sick_people():
		if player.inv.get("medicine", 0) <= 0:
			break
		player.inv["medicine"] -= 1
		m.sick = false
		n += 1
	if n > 0:
		tribes.said.emit("La medicina baja la fiebre: %d curados." % n)
	elif not sick_people().is_empty() or player.sick:
		tribes.said.emit("No tienes medicina. Investiga Medicina y busca quina.")
	return n


func _ants_day(_day: int) -> void:
	if not active.has("ants"):
		return
	if world.obj_at(active["ants"]["mound"]) != O.ANTHILL:
		active.erase("ants")
		return
	var lost := maxi(2, int(player.inv.get("fruit", 0) * 0.25))
	lost = mini(lost, player.inv.get("fruit", 0))
	player.inv["fruit"] -= lost
	var base := colony.base_cell()
	var eaten := 0
	for y in range(base.y - 15, base.y + 16):
		for x in range(base.x - 15, base.x + 16):
			var c := Vector2i(x, y)
			# Your tended fields are kept clean of ants.
			if eaten < 3 and world.obj_at(c) == O.BUSH and world.amount_at(c) > 0 and not world.in_zone(c, "crops"):
				world.take(c)
				eaten += 1
	if lost > 0 or eaten > 0:
		tribes.said.emit("Las hormigas se llevaron %d de fruta y pelaron %d arbustos." % [lost, eaten])


func _termites_day(day: int) -> void:
	if not active.has("termites"):
		return
	var mound: Vector2i = active["termites"]["mound"]
	if world.obj_at(mound) != O.TERMITE_MOUND:
		active.erase("termites")
		return
	if (day - int(active["termites"]["day"])) % TERMITE_EVERY_DAYS != 0:
		return
	var wood := _wooden_near(mound)
	if wood.is_empty():
		return
	var c: Vector2i = wood[rng.randi() % wood.size()]
	var what := tribes._thing_name(world.obj_at(c))
	world.set_obj(c, O.NONE)
	tribes.said.emit("Las termitas se comieron tu %s." % what)


## A mound was burned (by you).
func burned(c: Vector2i) -> void:
	for kind in ["ants", "termites"]:
		if active.has(kind) and active[kind]["mound"] == c:
			active.erase(kind)
			tribes.said.emit("Se acabaron las %s." % ("hormigas" if kind == "ants" else "termitas"))


func _bats_night() -> void:
	var bitten := 0
	var dead := 0
	for t in _bat_targets():
		if world.near(t.cell, O.FIRE, BAT_FIRE_RANGE):
			continue
		if rng.randf() >= BAT_BITE:
			continue
		bitten += 1
		if rng.randf() < BAT_KILL:
			dead += 1
			if t is Monkey:
				colony._kill(t, "")
			else:
				fauna._kill(t)
	if bitten > 0:
		tribes.said.emit("Los vampiros mordieron a %d de tus animales esta noche%s. Lejos del fuego no están a salvo." % [bitten,
			"; %d murieron" % dead if dead > 0 else ""])


## Other peoples get sick too.
func _village_fevers() -> void:
	for i in tribes.villages.size():
		var vd: Dictionary = tribes.villages[i]
		if vd["status"] == Tribes.DESTROYED or vd["population"] < 10:
			continue
		if rng.randf() < VILLAGE_FEVER_CHANCE:
			var lost := int(vd["population"] * rng.randf_range(0.1, 0.25))
			vd["population"] -= lost
			vd["warriors"] = maxi(0, vd["warriors"] - lost / 3)
			if vd["status"] != Tribes.UNKNOWN:
				tribes.said.emit("Noticias: una fiebre azota %s. Murieron %d." % [vd["name"], lost])


# --- helpers -----------------------------------------------------------------

func _bat_targets() -> Array:
	var out := []
	for m in colony.tamed_monkeys():
		if not m.is_human():
			out.append(m)
	for a in fauna.tamed_animals():
		if not a.in_moat and not a.ridden:
			out.append(a)
	return out


func _wooden_near(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(c.y - 20, c.y + 21):
		for x in range(c.x - 20, c.x + 21):
			var p := Vector2i(x, y)
			if world.obj_at(p) in WOODEN and not world.in_zone(p, "crops"):
				out.append(p)
	return out


func _near_water(c: Vector2i) -> bool:
	for y in range(c.y - 8, c.y + 9):
		for x in range(c.x - 8, c.x + 9):
			if world.ground_at(Vector2i(x, y)) == TileTypes.Ground.WATER:
				return true
	return false


func _free_near(c: Vector2i, rmin: int, rmax: int) -> Vector2i:
	for k in 40:
		var p := c + Vector2i(rng.randi_range(-rmax, rmax), rng.randi_range(-rmax, rmax))
		if maxi(absi(p.x - c.x), absi(p.y - c.y)) < rmin:
			continue
		# Mounds don't come up in your fields (you weed them out).
		if world.can_build_at(p) and world.obj_at(p) == O.NONE and not world.in_zone(p, "crops"):
			return p
	return Vector2i(-1, -1)
