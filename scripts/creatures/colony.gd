class_name Colony
extends Node2D
## Every monkey on the map, wild and tamed: wild troops, traps, taming,
## tasks, daily feeding, breeding and the census.
##
## Realism rules from the design doc: wild populations are finite (wild
## troops don't breed), taming is by hunger + imitation of tamed veterans,
## breeding needs an adult male and fed adult females, babies take time to
## become useful.

signal said(text: String)

const S := Monkey.State
const O := TileTypes.Obj
const NO_CELL := Vector2i(-1, -1)

const TROOPS := 5
const ROBUST_TROOPS := 2
const ROBUST_MIN := 10
const ROBUST_MAX := 16
const ALPHA_DAMAGE := 20.0
const ALPHA_REACH := 2
const CARRY_ROBUST := {"wood": 2, "stone": 2}
const CARRY_ROBUST_BASKET := {"wood": 4, "stone": 4}
const CHOP_MINUTES := 40.0
const CARRY_HUMAN := {"fruit": 4, "wood": 3, "stone": 3, "meat": 4}
const SAGE_RATE := 0.5
const HUNT_RANGE := 3
const HUNT_CHANCE := 0.4
const HUNT_MINUTES := 15.0
const HOUSING_PER_SHELTER := 4
const HOUSING_BASE := 4
const HUMAN_BIRTH_CHANCE := 0.08
const DESERT_ATTITUDE := -40.0
const DESERT_CHANCE := 0.15
const ESCAPE_HUMAN_HUNGRY_DAYS := 2
const MINE_MINUTES := 50.0
const TROOP_MIN := 5
const TROOP_MAX := 9
const SMELL_RADIUS := 12.0
const PLAYER_SCARE_RADIUS := 4
const TRAP_CAPACITY := 8
const TRAP_CAPACITY_ROPE := 12
## How much a monkey carries before going back to camp (with baskets / without).
const CARRY_BASKET := {"fruit": 6, "wood": 2}
const BAIT_FRUIT := 2
const TRIGGER_SHARE := 0.6
const TRIGGER_WAIT_MINUTES := 60.0
const WARY_DAYS := 3.0
const TAME_HOURS := 24.0
const TAME_HOURS_WITH_VETERANS := 12.0
const CAPTIVE_WEAK_HOURS := 72.0
const CAPTIVE_DEATH_HOURS := 96.0
const ESCAPE_AFTER_HUNGRY_DAYS := 3
const GESTATION_DAYS := 15
const CONCEPTION_CHANCE := 0.12
const STILLBIRTH_CHANCE := 0.08
const PICK_MINUTES := 20.0
const GATHER_WOOD_MINUTES := 80.0
const WORK_RADIUS := 30
const VISION := 3
## They follow you until you send them back to work (Al trabajo).
const ESCORT_MINUTES := 1.0e9
const TOTEM_TAME_FACTOR := 0.75
## Wild troops have young slowly (per day, if they have an adult pair).
const WILD_BIRTH_CHANCE := {"small": 0.04, "robust": 0.012}
const WILD_TROOP_CAP := {"small": 12, "robust": 18}
const FIBER_MINUTES := 20.0
const PLANT_MINUTES := 25.0
## The plan each planting task works: sowing fruit bushes, planting trees.
const PLANTING := {"sow": World.PLAN_PLANT, "reforest": World.PLAN_TREE}
## Artisans are slower than you, and their station must be near their base.
const ARTISAN_SLOWNESS := 1.5
const ARTISAN_STATION_RANGE := 8
## Tasks that bring back different things depending on the spot.
const MULTI := ["stone", "plants"]
## Medicinal plants and saps the small monkeys and your people gather.
const PLANT_SOURCES := [TileTypes.Obj.HERB, TileTypes.Obj.QUINA_TREE, TileTypes.Obj.RESIN_TREE]
## In the breeding complex, a paired female conceives this much more often.
## The breeding pen is a nursery (the owner's call, so keeping females
## there pays off): fed and paired they conceive 3x as often, pregnancies
## inside go 1.5x faster and the young raised inside grow 1.5x faster.
const COMPLEX_BREED_FACTOR := 3.0
const PEN_GESTATION := 1.5
const PEN_GROWTH := 1.5
## Miners weigh each mineral by how much of it you already have.
const STOCK_WEIGHT := 10.0

var world: World
var player: Player
var fog: FogOfWar
var clock: GameClock
var research: Research
var fauna: Fauna
var complexes: Complexes
var tribes: Tribes
var rng := RandomNumberGenerator.new()
var monkeys: Array[Monkey] = []
## id -> {home: Vector2i, wary_until: float, lured: Vector2i, seen: bool}
var troops := {}
## trap cell -> {first_arrival: float, troop: int}
var traps := {}
var vision_dirty := false

var _reserved := {}
var _day := 1
var _hour_acc := 0.0
var _said_once := {}
var _was_crowded := false
var _lod := Lod.new()
## Your main base (a shelter), fixed once chosen.
var main_base := Vector2i(-1, -1)
## What your artisans have to make: [{"recipe": id, "left": n}, ...]
var craft_orders: Array = []
## The bait you chose for the next trap you bait ("" = whatever you have).
var next_bait := ""
## Job spots that couldn't be reached: cell -> game minute until skipped.
var _unreachable := {}


func setup(w: World, p: Player, f: FogOfWar, c: GameClock, r: Research, seed: int, new_game: bool = true) -> void:
	world = w
	player = p
	fog = f
	clock = c
	research = r
	rng.seed = seed
	_day = clock.day()
	world.object_changed.connect(_on_object_changed)
	if new_game:
		_spawn_troops()
		_spawn_far_troops()


func save_state() -> Dictionary:
	var ms := []
	for m in monkeys:
		ms.append(m.to_dict())
	return {
		"monkeys": ms, "troops": troops, "traps": traps, "said": _said_once,
		"day": _day, "hour_acc": _hour_acc, "rng": rng.state, "main_base": main_base, "orders": craft_orders, "stock_target": stock_target, "auto_keep": auto_keep, "keep_removed": keep_removed, "recipes_seen": recipes_seen, "wild_far": true,
	}


func load_state(d: Dictionary) -> void:
	troops = d["troops"]
	traps = d["traps"]
	_said_once = d["said"]
	_day = d["day"]
	_hour_acc = d["hour_acc"]
	rng.state = d["rng"]
	main_base = d.get("main_base", NO_CELL)
	craft_orders = d.get("orders", [])
	stock_target = d.get("stock_target", {})
	auto_keep = d.get("auto_keep", true)
	keep_removed = d.get("keep_removed", {})
	recipes_seen = d.get("recipes_seen", {})
	for md in d["monkeys"]:
		var m := _new_monkey(md["cell"])
		m.from_dict(md)
		if m.target != NO_CELL and (m.state == S.GO_WORK or m.state == S.WORKING):
			_reserved[m.target] = m
	# Saves from before the wildlife was spread over the whole map.
	if not d.get("wild_far", false):
		_spawn_far_troops()
	vision_dirty = true


# --- public API -----------------------------------------------------------

func tamed_monkeys() -> Array[Monkey]:
	var out: Array[Monkey] = []
	for m in monkeys:
		if m.tamed:
			out.append(m)
	return out


func captives_in(trap: Vector2i) -> Array[Monkey]:
	var out: Array[Monkey] = []
	for m in monkeys:
		if m.state == S.CAPTIVE and m.trap == trap:
			out.append(m)
	return out


## How many do a task (at one base, or everywhere with NO_CELL).
## Jobs → "Contigo (ejército)": the ones following you, managed like a base.
const ARMY := Vector2i(-2, -2)
const ARMY_FOLLOW := "follow"


func followers(species := "") -> Array[Monkey]:
	var out: Array[Monkey] = []
	var now := clock.total_minutes
	for m in tamed_monkeys():
		if m.escort_until > now and m.anchor.x < 0 and (species == "" or m.species == species):
			out.append(m)
	return out


func task_count(task: String, base := NO_CELL, species := "") -> int:
	var n := 0
	if base == ARMY:
		for m in followers(species):
			if (task == ARMY_FOLLOW and not m.away) or (m.away and m.task == task):
				n += 1
		return n
	if task.begins_with("craft:"):
		var pick := task.substr(6)
		for m in monkeys:
			if m.tamed and m.task == "craft" and m.craft_pick == pick and (base == NO_CELL or base_of(m) == base) and (species == "" or m.species == species):
				n += 1
		return n
	for m in monkeys:
		if m.tamed and m.task == task and not m.helping and not m.away and (base == NO_CELL or base_of(m) == base) and (species == "" or m.species == species):
			n += 1
	return n


## Is there someone (at that base, of that kind) who can do this task?
func can_anyone(task: String, base := NO_CELL, species := "") -> bool:
	if base == ARMY:
		if task == ARMY_FOLLOW:
			return true
		for m in followers(species):
			if m.can_do(task):
				return true
		return false
	for m in tamed_monkeys():
		if (base == NO_CELL or base_of(m) == base) and (species == "" or m.species == species) and m.can_do("craft" if task.begins_with("craft:") else task):
			return true
	return false


## Your bases: the main one first, then the other shelters.
func bases() -> Array[Vector2i]:
	var out: Array[Vector2i] = [base_cell()]
	for s in world.shelters:
		if s != out[0]:
			out.append(s)
	return out


func base_name(b: Vector2i) -> String:
	if b == ARMY:
		return "Contigo (ejército)"
	if b == base_cell():
		return "Base principal"
	var i := world.shelters.find(b)
	return "Refugio %d" % (i + 1) if i >= 0 else "Base"


## Hours a captive needs; in a capture ground (trap inside it) less.
func tame_hours(sp: String = "small", trap := NO_CELL) -> float:
	var veterans := false
	for m in tamed_monkeys():
		if m.species == sp:
			veterans = true
	var spec: Dictionary = Monkey.SPECIES[sp]
	var h: float = spec["tame_hours_veterans"] if veterans else spec["tame_hours"]
	if not world.totems.is_empty():
		h *= TOTEM_TAME_FACTOR
	if player.inv.get("chains", 0) > 0:
		h *= 0.75
	if trap != NO_CELL:
		h /= world.zone_factor(trap, "capture")
	return h


func humans() -> Array[Monkey]:
	var out: Array[Monkey] = []
	for m in monkeys:
		if m.is_human():
			out.append(m)
	return out


func housing() -> int:
	return HOUSING_BASE + world.shelters.size() * HOUSING_PER_SHELTER


## People from an annexed village move to your camp.
func add_humans(n: int, from: Vector2i, village: int) -> Array[Monkey]:
	var out: Array[Monkey] = []
	for k in n:
		var m := _new_monkey(_climbable_near(from, from), "human")
		m.tamed = true
		m.state = S.IDLE
		m.origin = village
		m.sex = Monkey.Sex.MALE if k % 2 == 0 else Monkey.Sex.FEMALE
		m.age_days = rng.randf_range(55.0, 120.0) if k < n - 1 or n < 3 else rng.randf_range(5.0, 18.0)
		m.wait = rng.randf_range(0.0, 20.0)
		out.append(m)
	vision_dirty = true
	return out


## Whistle: every tamed adult comes to you and follows you for a while.
## only_free: just the ones with nothing to do (no job, or only helping).
func whistle(species := "", only_free := false) -> int:
	var n := 0
	var until := clock.total_minutes + ESCORT_MINUTES
	for m in tamed_monkeys():
		if m.is_infant() or Monkey.is_breeding(m.task) or (species != "" and m.species != species):
			continue
		if only_free and not is_free(m):
			continue
		if m.away:
			_drop_away_job(m)
		m.nursery = false
		_reserved.erase(m.target)
		m.target = NO_CELL
		m.escort_until = until
		if m.state != S.RETURN:
			m.state = S.IDLE
		n += 1
	return n


## Free: grown, no job of its own (helping with works counts as free) and
## not bound to a complex.
func is_free(m: Monkey) -> bool:
	return m.is_adult() and (m.task == "" or m.helping or m.away) and m.complex == "" and m.state != S.CAPTIVE


func free_count(species := "") -> int:
	var n := 0
	for m in tamed_monkeys():
		if is_free(m) and (species == "" or m.species == species) and m.escort_until <= clock.total_minutes:
			n += 1
	return n


## Who is following you now.
func escorting(species := "") -> int:
	var n := 0
	for m in tamed_monkeys():
		if m.escort_until > clock.total_minutes and (species == "" or m.species == species):
			n += 1
	return n


## Stop following you and go back to their jobs (or to their base).
func release_escort(species := "") -> int:
	var n := 0
	for m in tamed_monkeys():
		if m.escort_until > clock.total_minutes and (species == "" or m.species == species):
			m.escort_until = 0.0
			if m.away:
				_drop_away_job(m)
			m.path.clear()
			m.state = S.IDLE
			m.wait = 0.0
			n += 1
	return n


## Jobs your followers can do wherever you go.
const AWAY_JOBS := ["build", "fruit", "wood", "fiber", "stone", "plants", "hunt"]


## Plans near you that your army can put up (a boat by the shore...).
func plans_near_you() -> int:
	var n := 0
	for c: Vector2i in world.plans.keys():
		if maxi(absi(c.x - player.cell.x), absi(c.y - player.cell.y)) <= AWAY_RADIUS and player.plan_workable(c):
			n += 1
	return n


## A plan you left by you: up to 3 of the ones following you go build it.
func army_builds_here() -> int:
	var n := 0
	for m in followers():
		if n >= 3:
			break
		if m.is_adult() and not m.sick and m.can_do("build") and (m.task == "" or m.away or m.helping):
			_reserved.erase(m.target)
			m.target = NO_CELL
			m.task = "build"
			m.helping = false
			m.away = true
			m.state = S.IDLE
			m.wait = 0.0
			m.path.clear()
			n += 1
	return n
const AWAY_RADIUS := 40


## Your free followers work around you: they gather near where you are and
## bring it to you, and keep fighting by your side. Returns how many.
func work_here() -> int:
	var n := 0
	var now := clock.total_minutes
	var count := {}
	var plans_near := plans_near_you()
	for m in tamed_monkeys():
		if m.escort_until <= now or m.sick or not m.is_adult() or m.anchor.x >= 0:
			continue
		if not (m.task == "" or m.helping or m.away):
			continue
		# Each one does what it can; spread over the jobs (fewest first).
		var best := ""
		for job in AWAY_JOBS:
			if job == "build" and (plans_near == 0 or count.get("build", 0) >= 3):
				continue
			if m.can_do(job) and (best == "" or count.get(job, 0) < count.get(best, 0)):
				best = job
		if best == "":
			continue
		count[best] = count.get(best, 0) + 1
		_reserved.erase(m.target)
		m.target = NO_CELL
		m.task = best
		m.helping = false
		m.away = true
		m.state = S.IDLE
		m.wait = 0.0
		m.path.clear()
		n += 1
	return n


## How many followers could work around you.
func can_work_here() -> int:
	var n := 0
	var now := clock.total_minutes
	for m in tamed_monkeys():
		if m.escort_until > now and m.is_adult() and m.anchor.x < 0 and (m.task == "" or m.helping or m.away):
			for job in AWAY_JOBS:
				if m.can_do(job):
					n += 1
					break
	return n


## Followers working around you stay there working while you go on: one
## person (humans first) or all of them. Returns how many.
func leave_here(only_one: bool) -> int:
	var n := 0
	var now := clock.total_minutes
	var list := tamed_monkeys().filter(func(x: Monkey) -> bool: return x.away and x.anchor.x < 0 and x.escort_until > now)
	if only_one:
		list.sort_custom(func(a: Monkey, b: Monkey) -> bool: return a.is_human() and not b.is_human())
		list = list.slice(0, 1)
	for m in list:
		m.anchor = player.cell
		m.escort_until = 0.0
		n += 1
	return n


func working_here_count(left := false) -> int:
	var n := 0
	for m in tamed_monkeys():
		if m.away and (m.anchor.x >= 0) == left:
			n += 1
	return n


## Next job it can do around you (when nothing of this one is left near).
func _next_away_job(m: Monkey) -> void:
	var at := AWAY_JOBS.find(m.task)
	for k in range(1, AWAY_JOBS.size() + 1):
		var job: String = AWAY_JOBS[(at + k) % AWAY_JOBS.size()]
		if job == "build" and plans_near_you() == 0:
			continue
		if m.can_do(job):
			m.task = job
			return


## Followers working around you go back to just following.
func stop_work_here() -> int:
	var n := 0
	for m in tamed_monkeys():
		if m.away and m.anchor.x < 0:
			_drop_away_job(m)
			n += 1
	return n


func _drop_away_job(m: Monkey) -> void:
	if m.carry > 0 and m.carry_kind != "":
		player.add_item(m.carry_kind, m.carry)
	m.carry = 0
	_reserved.erase(m.target)
	m.target = NO_CELL
	m.task = ""
	m.away = false
	m.anchor = NO_CELL
	m.state = S.IDLE
	m.wait = 0.0
	m.path.clear()


## What tapping a trap should do: "feed", "bait", or "" (with a message).
func trap_action(trap: Vector2i) -> String:
	if not captives_in(trap).is_empty():
		return "feed"
	if world.amount_at(trap) > 0:
		said.emit("La trampa ya tiene cebo. Aléjate y espera.")
		return ""
	if player.inv["fruit"] < BAIT_FRUIT and player.inv["honey"] < 1:
		said.emit("Necesitas %d frutas (para monos) o miel (para Robustos) como cebo." % BAIT_FRUIT)
		return ""
	return "bait"


## Honey if you have it (Robustos come for honey), otherwise fruit.
func bait_trap(trap: Vector2i) -> void:
	var t: Dictionary = traps.get(trap, {"first_arrival": -1.0, "troop": -1})
	var want := next_bait
	next_bait = ""
	if want == "fruit" and player.inv["fruit"] >= BAIT_FRUIT:
		player.inv["fruit"] -= BAIT_FRUIT
		t["bait"] = "fruit"
		world.set_amount(trap, BAIT_FRUIT)
		said.emit("Dejas fruta como cebo. Aléjate: los monos no se acercan si estás cerca.")
	elif want != "fruit" and player.inv["honey"] >= 1:
		player.inv["honey"] -= 1
		t["bait"] = "honey"
		world.set_amount(trap, 1)
		said.emit("Untas miel en la trampa. Los Robustos son glotones: vendrán. Aléjate.")
	elif player.inv["fruit"] >= BAIT_FRUIT:
		player.inv["fruit"] -= BAIT_FRUIT
		t["bait"] = "fruit"
		world.set_amount(trap, BAIT_FRUIT)
		said.emit("Dejas fruta como cebo. Aléjate: los monos no se acercan si estás cerca.")
	else:
		said.emit("No tienes cebo.")
		return
	traps[trap] = t


func feed_trap(trap: Vector2i) -> void:
	var caps := captives_in(trap)
	if caps.is_empty():
		said.emit("La trampa está vacía.")
		return
	var ready: Array[Monkey] = []
	var left := 1e9
	for m in caps:
		var need := tame_hours(m.species, trap)
		if m.hours_unfed >= need:
			ready.append(m)
		else:
			left = minf(left, need - m.hours_unfed)
	if ready.is_empty():
		said.emit("Todavía están furiosos. Necesitan %d horas más de encierro sin comida." % ceili(left))
		return
	var tamed := 0
	for m in ready:
		if player.inv["fruit"] <= 0:
			break
		player.inv["fruit"] -= 1
		_tame(m)
		tamed += 1
	if tamed == 0:
		said.emit("No tienes fruta para darles.")
		return
	said.emit("%d monos comen de tu mano y se someten." % tamed)
	_say_once("tasks", "Ponlos a trabajar en el panel de Monos (fruta o madera).")
	if tamed < caps.size():
		said.emit("Quedan %d en la trampa." % (caps.size() - tamed))


## What can smell a trap baited with this bait: a line for you.
func smell_report(trap: Vector2i, bait: String) -> String:
	var now := clock.total_minutes
	var near := 0
	var wary_days := 0.0
	var smell := SMELL_RADIUS * world.zone_factor(trap, "capture")
	for tid in troops.keys():
		var t: Dictionary = troops[tid]
		var robust: bool = t.get("species", "small") == "robust"
		if robust and bait != "honey":
			continue
		var d := Vector2(t["home"]).distance_to(Vector2(trap)) - (4.0 if robust else 0.0)
		if d > smell:
			continue
		if t["wary_until"] > now:
			wary_days = maxf(wary_days, (t["wary_until"] - now) / 1440.0)
		else:
			near += 1
	if near > 0:
		return "Hay %d grupo(s) que viven a menos de %d casillas: olerán el cebo cuando te alejes." % [near, int(smell)]
	if wary_days > 0.0:
		return "El grupo de por aquí desconfía (ya cayó en una trampa): no se acercará en %.1f días." % wary_days
	return "Ningún grupo vive a menos de %d casillas: ponla más cerca de donde andan (tras caer en una trampa, los grupos se mudan unas 12 casillas)." % int(smell)


## Wild troops grow slowly: a young one now and then if there's an adult pair.
func _wild_births() -> void:
	for tid in troops.keys():
		var members := _troop_members(tid)
		if members.is_empty():
			continue
		var sp: String = troops[tid].get("species", "small")
		var male := false
		var female := false
		for m in members:
			if m.is_adult():
				male = male or m.sex == Monkey.Sex.MALE
				female = female or m.sex == Monkey.Sex.FEMALE
		if not (male and female) or members.size() >= WILD_TROOP_CAP[sp]:
			continue
		if rng.randf() < WILD_BIRTH_CHANCE[sp]:
			var baby := _new_monkey(members[0].cell, sp)
			baby.troop = tid
			baby.age_days = 0.0
			baby.sex = Monkey.Sex.MALE if rng.randf() < 0.5 else Monkey.Sex.FEMALE
			baby.wait = rng.randf_range(0.0, 120.0)


## How the captives in a trap are doing, one line per group.
func trap_report(trap: Vector2i) -> Array[String]:
	var out: Array[String] = []
	for m in captives_in(trap):
		var need := tame_hours(m.species, trap)
		var what := "un Robusto" if m.is_robust() else "un mono"
		var s: String
		if m.hours_unfed >= CAPTIVE_WEAK_HOURS:
			s = "%s: ¡débil! Muere de hambre en %d h si no le das fruta." % [what, ceili(CAPTIVE_DEATH_HOURS - m.hours_unfed)]
		elif m.hours_unfed >= need:
			s = "%s: listo para domar (dale fruta)." % what
		else:
			s = "%s: todavía furioso, faltan %d h." % [what, ceili(need - m.hours_unfed)]
		out.append(s)
	return out


## Wild Robustos of a troop whose members you caught, near the trap.
func alpha_near(trap: Vector2i) -> bool:
	for m in monkeys:
		if m.alpha and not m.tamed and m.state == S.WANDER and m.distance_to_cell(trap) <= 8:
			return true
	return false


## Open the trap and let the captives go back to the forest.
func release_trap(trap: Vector2i) -> int:
	var caps := captives_in(trap)
	if caps.is_empty():
		return 0
	if _chebyshev(player.cell, trap) > 2:
		said.emit("Acércate a la trampa para abrir la compuerta.")
		return 0
	var tid := -1
	var best := 1e9
	for id in troops.keys():
		var d := Vector2(troops[id]["home"]).distance_to(Vector2(trap))
		if troops[id]["species"] == caps[0].species and d < best:
			best = d
			tid = id
	if tid < 0:
		tid = (troops.keys().max() + 1) if not troops.is_empty() else 0
		troops[tid] = {"home": _climbable_near(trap + Vector2i(10, 0), trap), "wary_until": clock.total_minutes + WARY_DAYS * 1440.0,
			"lured": NO_CELL, "seen": true, "species": caps[0].species}
	for m in caps:
		m.troop = tid
		m.hours_unfed = 0.0
		m.state = S.WANDER
		m.trap = NO_CELL
		m.wait = 0.0
		m.go(troops[tid]["home"])
	said.emit("Abres la compuerta: %d huyen a la selva sin mirar atrás." % caps.size())
	return caps.size()


func change_task(task: String, delta: int, base := NO_CELL, species := "") -> void:
	if base == ARMY:
		_change_army_task(task, delta, species)
		return
	if task.begins_with("craft:"):
		_change_craft_pick(task.substr(6), delta, base, species)
		return
	if delta > 0 and task == "hunt" and not research.has("spear"):
		said.emit("Tus cazadores necesitan lanzas: investiga Lanza.")
		return
	if delta > 0 and task.begins_with("breed") and (complexes == null or not complexes.has_type("primates")):
		said.emit("Primero marca un complejo de Crianza de primates (Construir → Complejos).")
		return
	if delta > 0:
		# Wood: Robustos chop faster, so they go first.
		# The ones at home first; the ones following you only if nobody else.
		var order := _home_first()
		if task == "wood":
			order.sort_custom(func(a: Monkey, b: Monkey) -> bool: return a.is_robust() and not b.is_robust())
		for m in order:
			if base != NO_CELL and base_of(m) != base:
				continue
			if species != "" and m.species != species:
				continue
			if m.helping and task == "build":
				# Already building on its own: now it's your builder.
				m.helping = false
				return
			if m.helping and m.can_do(task) and task != "build":
				# Helping by itself: your order comes first.
				_stop_helping(m)
			if m.can_do(task) and m.is_adult() and m.task == "" and (m.state == S.IDLE or m.state == S.RETURN):
				_to_base_job(m)
				m.task = task
				m.craft_pick = ""
				m.wait = 0.0
				if m.state == S.IDLE:
					_next_job(m)
				return
		if Monkey.is_breeding(task):
			said.emit("No hay %s %s adultos libres." % ["Robustos" if task.begins_with("breed_r") else "monos",
				"machos" if Monkey.is_male_breeding(task) else "hembras"])
		elif task == "fiber" or task == "plants":
			said.emit("No hay monos pequeños ni personas libres para eso.")
		elif task == "stone" or task == "build":
			said.emit("No hay Robustos ni personas adultas libres para minar o construir.")
		elif task == "fruit":
			said.emit("No hay monos pequeños ni personas libres para recolectar fruta.")
		elif task == "guard":
			said.emit("No hay monos pequeños ni personas libres para hacer guardia.")
		elif task == "craft":
			said.emit("Solo las personas pueden ser artesanas. Anexa una aldea para tener gente.")
		elif PLANTING.has(task):
			said.emit("No hay Robustos ni personas libres para eso.")
		elif task == "research" or task == "hunt":
			said.emit("Solo las personas hacen eso. Anexa una aldea sometida para que vengan a vivir contigo.")
		else:
			said.emit("No hay adultos libres.")
		return
	# Free workers go first; the ones bound to a complex last.
	var pool := tamed_monkeys()
	pool.sort_custom(func(a: Monkey, b: Monkey) -> bool: return a.complex == "" and b.complex != "")
	for m in pool:
		if m.task == task and not m.helping and not m.away and (base == NO_CELL or base_of(m) == base) and (species == "" or m.species == species):
			m.complex = ""
			if m.craft_recipe != "":
				# Unfinished work: the materials come back.
				for k in research.recipes[m.craft_recipe]["needs"].keys():
					player.add_item(k, int(research.recipes[m.craft_recipe]["needs"][k]))
				m.craft_recipe = ""
			m.task = ""
			_reserved.erase(m.target)
			m.target = NO_CELL
			if m.carry > 0:
				_go_base(m)
			else:
				m.state = S.IDLE
				m.path.clear()
			return


## Your army: "follow" + calls one free worker to you, - sends one home;
## a job + puts one who only follows to gather that around you, - back.
func _change_army_task(task: String, delta: int, species: String) -> void:
	if task == ARMY_FOLLOW:
		if delta > 0:
			for m in tamed_monkeys():
				if is_free(m) and (species == "" or m.species == species) and m.escort_until <= clock.total_minutes \
						and not m.is_infant() and not Monkey.is_breeding(m.task):
					if m.away:
						_drop_away_job(m)
					m.nursery = false
					_reserved.erase(m.target)
					m.target = NO_CELL
					m.escort_until = clock.total_minutes + ESCORT_MINUTES
					m.state = S.IDLE
					return
			said.emit("No hay libres que llamar.")
			return
		for m in followers(species):
			if not m.away:
				m.escort_until = 0.0
				m.state = S.IDLE
				m.wait = 0.0
				m.path.clear()
				return
		return
	if delta > 0:
		for m in followers(species):
			if not m.away and m.is_adult() and not m.sick and (m.task == "" or m.helping) and m.can_do(task):
				_reserved.erase(m.target)
				m.target = NO_CELL
				m.task = task
				m.helping = false
				m.away = true
				m.state = S.IDLE
				m.wait = 0.0
				m.path.clear()
				return
		# Everyone is busy: take one from the job with the most people.
		var per_job := {}
		for m in followers(species):
			if m.away and m.anchor.x < 0:
				per_job[m.task] = per_job.get(m.task, 0) + 1
		var pick: Monkey = null
		for m in followers(species):
			if m.away and m.anchor.x < 0 and m.task != task and not m.sick and m.can_do(task):
				if pick == null or per_job.get(m.task, 0) > per_job.get(pick.task, 0):
					pick = m
		if pick != null:
			_reserved.erase(pick.target)
			pick.target = NO_CELL
			pick.task = task
			pick.state = S.IDLE
			pick.wait = 0.0
			pick.path.clear()
			return
		said.emit("Nadie de tu ejército puede hacer eso.")
		return
	for m in followers(species):
		if m.away and m.task == task:
			_drop_away_job(m)
			return


func _tools_text() -> String:
	var t := tools_in_use()
	if t.is_empty():
		return ""
	var parts := []
	if t.has("iron"):
		parts.append("%d de hierro" % t["iron"])
	if t.has("copper"):
		parts.append("%d de cobre" % t["copper"])
	return " Herramientas en uso (leñadores y mineros): %s." % ", ".join(parts)


## Status of your army, for the Jobs window.
func army_status() -> String:
	var f := followers()
	if f.is_empty():
		return "Nadie te sigue. Toca + en 'Seguirte y pelear' para llamar a un libre, o Silbar."
	var kinds := {"human": 0, "robust": 0, "small": 0}
	var working := 0
	var sick := 0
	for m in f:
		kinds[m.species] += 1
		if m.away:
			working += 1
		if m.sick:
			sick += 1
	var left := working_here_count(true)
	return "Te siguen %d: %d personas, %d Robustos, %d monos. %d recolectan a tu alrededor (lo que juntan entra directo a tu inventario), %d solo te escoltan%s%s. Todos pelean a tu lado (las personas con las armas de tu almacén). Fuerza contigo: %d.%s" % [
		f.size(), kinds["human"], kinds["robust"], kinds["small"], working, f.size() - working,
		", %d enfermos" % sick if sick > 0 else "", "; %d trabajan donde los dejaste" % left if left > 0 else "",
		tribes.conquest.your_strength() if tribes != null else 0, _tools_text()]


## Your workers, the ones at home first and the ones following you after
## (keeping their order).
func _home_first() -> Array[Monkey]:
	var home: Array[Monkey] = []
	var out: Array[Monkey] = []
	var now := clock.total_minutes
	for m in tamed_monkeys():
		if m.escort_until > now:
			out.append(m)
		else:
			home.append(m)
	home.append_array(out)
	return home


## How many of your followers fit in each boat with you.
const BOAT_SEATS := {"raft": 2, "canoe": 4, "sail": 20, "steam": 40}
const BOARD_RANGE := 8


## You got on a boat: the followers close by get on with you, as many as fit
## (people first, then Robustos, then monkeys).
func board_boat(kind: String) -> void:
	var near := followers().filter(func(m: Monkey) -> bool: return m.distance_to_cell(player.cell) <= BOARD_RANGE and not m.aboard)
	near.sort_custom(func(a: Monkey, b: Monkey) -> bool:
		return ["human", "robust", "small"].find(a.species) < ["human", "robust", "small"].find(b.species))
	var seats: int = BOAT_SEATS.get(kind, 0)
	for k in player.fleet:
		seats += int(BOAT_SEATS.get(k, 0))
	var on := 0
	for m in near:
		if on >= seats:
			break
		if m.away:
			_drop_away_job(m)
		m.aboard = true
		m.visible = false
		m.path.clear()
		m.state = S.IDLE
		on += 1
	# Whoever didn't get on (no room, or too far) goes back to its base
	# instead of trying to follow you over the water.
	var home := 0
	for m in followers():
		if m.aboard:
			continue
		if m.away:
			_drop_away_job(m)
		m.escort_until = 0.0
		m.state = S.IDLE
		m.wait = 0.0
		m.path.clear()
		home += 1
	if on > 0 or home > 0:
		said.emit("Suben contigo %d%s." % [on, "; %d se quedan en tierra y regresan a su base (sílbales cuando vuelvas)" % home if home > 0 else ""])


## You landed: everyone on board gets off around you.
func land_boat(land: Vector2i) -> void:
	var n := 0
	for m in tamed_monkeys():
		if not m.aboard:
			continue
		m.aboard = false
		m.cell = _climbable_near(land + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1)), land)
		m.position = Vector2(m.cell) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
		m.visible = true
		m.state = S.IDLE
		m.wait = 0.0
		m.next_try = 0.0
		n += 1
	if n > 0:
		said.emit("Bajan contigo %d de tu ejército." % n)
		vision_dirty = true


## A follower with no way to reach you (a river, the sea, a sierra between
## you) gives up and goes back to its base, instead of searching forever.
const LOST_FOLLOWER_RANGE := 90


func _lost_follower(m: Monkey, force := false) -> void:
	if not force and m.distance_to_cell(player.cell) <= LOST_FOLLOWER_RANGE:
		m.next_try = clock.total_minutes + 30.0
		return
	if m.away:
		_drop_away_job(m)
	m.escort_until = 0.0
	m.state = S.IDLE
	m.wait = 0.0
	m.path.clear()
	m.next_try = clock.total_minutes + 60.0
	_say_once("lost_follower%d" % clock.day(), "Alguien que te seguía se quedó atrás sin camino hasta ti (agua, sierra o muros) y regresó a su base.")


## Your watchtowers mark your lands: workers gather anywhere they watch, and
## what they gather there goes straight to your stock (no walk back home).
const TOWER_LANDS := 25
const TOWER_JOBS := ["fruit", "wood", "fiber", "stone", "plants", "hunt"]


func in_tower_lands(c: Vector2i) -> bool:
	for t in world.towers:
		if maxi(absi(t.x - c.x), absi(t.y - c.y)) <= TOWER_LANDS:
			return true
	return false


func _job_by_towers(m: Monkey) -> Vector2i:
	if world.towers.is_empty():
		return NO_CELL
	var order: Array = world.towers.duplicate()
	order.sort_custom(func(a: Vector2i, b2: Vector2i) -> bool:
		return (a - m.cell).length_squared() < (b2 - m.cell).length_squared())
	for k in mini(order.size(), 4):
		var c := _nearest_job(m, order[k], TOWER_LANDS, Rect2i(), [], true)
		if c != NO_CELL:
			return c
	return NO_CELL


## Every furnace and charcoal kiln always has a person by it, so whatever
## needs it gets made when it's short: a free person (or an artisan with no
## station) goes to stay by each one that has nobody.
func staff_stations() -> int:
	var placed := 0
	var now := clock.total_minutes
	for s in world.stations:
		var staffed := false
		for m in tamed_monkeys():
			if m.task == "craft" and m.station == s:
				staffed = true
				break
		if staffed:
			continue
		var kind := "horno" if world.obj_at(s) == O.FURNACE else "carbonera"
		# An artisan already working right by it (and tending no other) takes it.
		var near: Monkey = null
		for m in tamed_monkeys():
			if m.task == "craft" and m.station.x < 0 and _chebyshev(home_of(m), s) <= ARTISAN_STATION_RANGE:
				near = m
				break
		if near != null:
			near.station = s
			placed += 1
			continue
		var free: Monkey = null
		var army: Monkey = null
		for m in _home_first():
			if not m.is_human() or not m.is_adult() or m.sick or m.nursery:
				continue
			if m.escort_until > now:
				# Your army: someone only escorting first, then a gatherer around you.
				if m.anchor.x < 0 and (m.task == "" or m.helping or m.away) and (army == null \
						or (m.task == "") != (army.task == "") and m.task == "" \
						or (m.task == "") == (army.task == "") and m.distance_to_cell(s) < army.distance_to_cell(s)):
					army = m
			elif (m.task == "" or m.helping) and (free == null or m.distance_to_cell(s) < free.distance_to_cell(s)):
				free = m
		var soldier := free == null and army != null
		var best: Monkey = free if free != null else army
		if best == null:
			_say_once("station_nobody%d" % clock.day(), "Tienes un horno o carbonera sin nadie que lo trabaje y no hay personas libres ni en tu ejército. Libera a alguien en Trabajos.")
			break
		if best.helping:
			_stop_helping(best)
		if soldier:
			_drop_away_job(best)
		_to_base_job(best)
		best.task = "craft"
		best.craft_pick = ""
		best.craft_recipe = ""
		best.work_left = 1e9
		best.station = s
		best.state = S.IDLE
		best.wait = 0.0
		placed += 1
		if soldier:
			said.emit("Uno de tus soldados deja el ejército y se va a quedar junto a tu %s en (%d, %d) para tenerlo siempre trabajando." % [kind, s.x, s.y])
		else:
			said.emit("Una persona se queda junto a tu %s en (%d, %d) para tenerlo siempre trabajando." % [kind, s.x, s.y])
	return placed


## Given a job at its base from Jobs: it stops following you and works there.
func _to_base_job(m: Monkey) -> void:
	m.away = false
	m.anchor = NO_CELL
	m.escort_until = 0.0
	m.path.clear()


## Jobs → one artisan more (or less) making just that, up to its target.
func _change_craft_pick(recipe: String, delta: int, base: Vector2i, species: String) -> void:
	if delta > 0:
		var order := _home_first()
		for m in order:
			if (base != NO_CELL and base_of(m) != base) or (species != "" and m.species != species):
				continue
			if not (m.can_do("craft") and m.is_adult()) or m.state == S.CAPTIVE:
				continue
			if m.helping:
				_stop_helping(m)
			if m.task == "" and (m.state == S.IDLE or m.state == S.RETURN):
				_to_base_job(m)
				m.task = "craft"
				m.craft_pick = recipe
				m.craft_recipe = ""
				m.work_left = 1e9
				m.wait = 0.0
				if m.state == S.IDLE:
					_next_job(m)
				return
		said.emit("No hay personas libres%s para fabricar. Anexa aldeas para tener más gente." % ("" if base == NO_CELL else " en esa base"))
		return
	for m in tamed_monkeys():
		if m.task == "craft" and m.craft_pick == recipe and (base == NO_CELL or base_of(m) == base) and (species == "" or m.species == species):
			if m.craft_recipe != "":
				for k in research.recipes[m.craft_recipe]["needs"].keys():
					player.add_item(k, int(research.recipes[m.craft_recipe]["needs"][k]))
				m.craft_recipe = ""
			m.task = ""
			m.craft_pick = ""
			m.state = S.IDLE
			m.path.clear()
			return


## The colony's drop-off point: first shelter, else first fire, else you.
func base_cell() -> Vector2i:
	if main_base != NO_CELL:
		var o := world.obj_at(main_base)
		if o == O.SHELTER:
			return main_base
		if o == O.FIRE and world.shelters.is_empty():
			return main_base
	if not world.shelters.is_empty():
		# The main base is fixed once chosen (the shelter list is rebuilt from
		# the map on load, in map order). First shelter: the one nearest to your
		# camp fire, or to where you woke up.
		var from := main_base if main_base != NO_CELL else world.spawn
		var best: Vector2i = world.shelters[0]
		for s in world.shelters:
			if (s - from).length_squared() < (best - from).length_squared():
				best = s
		main_base = best
		return main_base
	if not world.fires.is_empty():
		# Only fires: your camp is the first fire you made (kept), or the one
		# nearest to where you woke up for older saves.
		var bestf: Vector2i = world.fires[0]
		for f in world.fires:
			if (f - world.spawn).length_squared() < (bestf - world.spawn).length_squared():
				bestf = f
		main_base = bestf
		return main_base
	if complexes != null and complexes.has_type("base"):
		var r: Rect2i = complexes.first_of("base")["rect"]
		return r.get_center()
	return player.cell


func set_main_base(shelter: Vector2i) -> void:
	if world.obj_at(shelter) == O.SHELTER:
		main_base = shelter
		said.emit("Esta es ahora tu base principal.")


## Make a fire your camp (while you have no shelter), or a shelter your base.
func set_camp(c: Vector2i) -> void:
	var o := world.obj_at(c)
	if o == O.SHELTER or (o == O.FIRE and world.shelters.is_empty()):
		main_base = c
		said.emit("Aquí está ahora tu campamento.")


## Where a worker lives: the shelter you sent it to, or the main base.
## The shelter a worker belongs to (for the jobs window, per-base counts and
## moving people between bases). Complex workers belong to the base nearest
## to their complex; home_of() is where they actually stay and drop things.
func base_of(m: Monkey) -> Vector2i:
	var r := complex_rect(m)
	if r.has_area():
		var best := base_cell()
		var c := r.get_center()
		for b in bases():
			if (b - c).length_squared() < (best - c).length_squared():
				best = b
		return best
	if m.base.x >= 0 and world.obj_at(m.base) == O.SHELTER:
		return m.base
	return base_cell()


func home_of(m: Monkey) -> Vector2i:
	if m.away and not (m.task in AWAY_JOBS):
		# Given a base job (or none) after working with you: back to its base.
		m.away = false
		m.anchor = NO_CELL
		if m.task != "":
			m.escort_until = 0.0
	if m.away:
		if m.anchor.x >= 0:
			return m.anchor
		if m.escort_until > clock.total_minutes:
			return player.cell
		m.away = false
		m.task = ""
	if m.task == "craft" and m.station.x >= 0:
		var so := world.obj_at(m.station)
		if so == O.FURNACE or so == O.KILN:
			return m.station
		m.station = NO_CELL
	if m.complex != "":
		var r := complex_rect(m)
		if r.has_area():
			return r.get_center()
	if m.base.x >= 0 and world.obj_at(m.base) == O.SHELTER:
		return m.base
	return base_cell()


## Workers that live at a shelter (the main base is the first shelter).
func at_base(shelter: Vector2i) -> Array[Monkey]:
	var out: Array[Monkey] = []
	for m in tamed_monkeys():
		if base_of(m) == shelter:
			out.append(m)
	return out


## Send one adult of a species (one that doesn't live there yet) to live
## and work at a shelter. They keep their task. Returns true if one went.
func send_to_base(shelter: Vector2i, species: String) -> bool:
	if world.obj_at(shelter) != O.SHELTER:
		return false
	var best: Monkey = null
	for m in tamed_monkeys():
		if m.species != species or not m.is_adult() or base_of(m) == shelter or m.state == S.CAPTIVE:
			continue
		# Only the free ones: breeders, complex workers and anyone with a job stay.
		if (m.task != "" and not m.helping) or m.complex != "":
			continue
		if best == null or m.distance_to_cell(shelter) < best.distance_to_cell(shelter):
			best = m
	if best == null:
		said.emit("No tienes %s adultos libres en otras bases. Los que crían o tienen trabajo no se mueven: quítales la tarea primero." % {"small": "monos", "robust": "Robustos", "human": "personas"}[species])
		return false
	if best.helping:
		_stop_helping(best)
	best.base = shelter
	best.nursery = false
	best.escort_until = 0.0
	_reserved.erase(best.target)
	best.target = NO_CELL
	if best.carry > 0:
		_deposit(best)
	best.state = S.IDLE
	best.wait = 0.0
	if not best.go(_climbable_near(shelter, shelter)):
		said.emit("No encuentran camino hasta esa base.")
	return true


## Breeding complexes full? (Only applies once you mark one.)
func crowded() -> bool:
	if complexes == null or not complexes.has_type("primates"):
		return false
	return task_count("breed_f") + task_count("breed_rf") > complexes.primate_pairs()


func vision_sources() -> Array:
	var out := []
	for m in monkeys:
		if m.tamed:
			out.append([m.cell, VISION])
	return out


func census_text() -> String:
	var males := 0
	var females := 0
	var pregnant := 0
	var juveniles := 0
	var infants := 0
	var born := 0
	var free := 0
	var rob := {"males": 0, "females": 0, "pregnant": 0, "young": 0, "born": 0}
	for m in tamed_monkeys():
		if m.is_human():
			continue
		if m.is_robust():
			if not m.is_adult():
				rob["young"] += 1
			elif m.sex == Monkey.Sex.MALE:
				rob["males"] += 1
			else:
				rob["females"] += 1
				if m.pregnant_days >= 0:
					rob["pregnant"] += 1
			if m.born_here:
				rob["born"] += 1
			if (m.task == "" or m.helping) and m.is_adult():
				free += 1
			continue
		if m.is_infant():
			infants += 1
		elif not m.is_adult():
			juveniles += 1
		elif m.sex == Monkey.Sex.MALE:
			males += 1
		else:
			females += 1
			if m.pregnant_days >= 0:
				pregnant += 1
		if m.born_here:
			born += 1
		if (m.task == "" or m.helping) and m.is_adult():
			free += 1
	var captives := 0
	for m in monkeys:
		if m.state == S.CAPTIVE:
			captives += 1
	var seen := 0
	for t in troops.values():
		if t["seen"]:
			seen += 1
	var people := humans()
	var kids := 0
	var men := 0
	var women := 0
	var expecting := 0
	for m in people:
		if not m.is_adult():
			kids += 1
		elif m.sex == Monkey.Sex.MALE:
			men += 1
		else:
			women += 1
			if m.pregnant_days >= 0:
				expecting += 1
	var small_n: int = tamed_monkeys().size() - rob["males"] - rob["females"] - rob["young"] - people.size()
	var lines: Array[String] = [
		"CENSO — Día %d" % clock.day(),
		"",
		"Gente: %d" % people.size(),
		"  Hombres adultos: %d" % men,
		"  Mujeres adultas: %d (embarazadas: %d)" % [women, expecting],
		"  Niños: %d" % kids,
		"  Vivienda para: %d" % housing(),
		"  Sabios %d · cazadores %d · guardias %d" % [task_count("research"), task_count("hunt"), task_count("guard")],
		"",
		"Robustos: %d" % (rob["males"] + rob["females"] + rob["young"]),
		"  Machos adultos: %d" % rob["males"],
		"  Hembras adultas: %d (preñadas: %d)" % [rob["females"], rob["pregnant"]],
		"  Crías: %d" % rob["young"],
		"  Nacidos en tu campamento: %d" % rob["born"],
		"",
		"Monos pequeños: %d" % small_n,
		"  Machos adultos: %d" % males,
		"  Hembras adultas: %d (preñadas: %d)" % [females, pregnant],
		"  Juveniles: %d" % juveniles,
		"  Crías: %d" % infants,
		"  Nacidos en tu campamento: %d" % born,
		"",
		"Trabajo:",
		"  Recolectando fruta: %d" % task_count("fruit"),
		"  Juntando madera: %d" % task_count("wood"),
		"  Picando piedra: %d" % task_count("stone"),
		"  Construyendo: %d" % task_count("build"),
		"  Adultos libres: %d" % free,
		"",
		"Cautivos en trampas: %d" % captives,
		"Tropas salvajes avistadas: %d" % seen,
		"",
		"Comida: %d fruta (mono 1, Robusto 2 al día)" % player.inv["fruit"],
	]
	if fauna != null:
		lines.append_array(fauna.census_lines())
		if not fauna.pen_species.is_empty():
			var sp: Array[String] = []
			for k in Fauna.PEN_SPECIES:
				if fauna.pen_has(k, false) and fauna.pen_has(k, true):
					sp.append(Fauna.SPECIES_PLURAL[k])
				elif fauna.pen_any(k):
					sp.append("%s %s" % [Fauna.SPECIES_PLURAL[k], "hembras" if fauna.pen_has(k, true) else "machos"])
			lines.append("")
			lines.append("En el complejo de bestias: %s (crían 3× más seguido, gestan y crecen 1.5× más rápido)" % ", ".join(sp))
		var boas := fauna.moat_boas().size()
		if boas > 0:
			lines.append("Boas en tu foso: %d" % boas)
	if complexes != null and complexes.has_type("primates"):
		lines.append("Complejo de crianza: caben %d parejas; mandaste %d hembras y %d machos%s" % [complexes.primate_pairs(),
			task_count("breed_f") + task_count("breed_rf"), task_count("breed_m") + task_count("breed_rm"),
			"  (no caben todas: agrándalo)" if crowded() else ""])
	return "\n".join(lines)


# --- simulation -----------------------------------------------------------

func advance(minutes: float) -> void:
	var now := clock.total_minutes
	# Your own monkeys and people always update; far wild troops less often.
	var far_minutes := _lod.step(monkeys, player.cell, minutes,
		func(m: Monkey) -> bool: return m.tamed or m.state != S.WANDER)
	_monkeys_tick(_lod.near, minutes, now)
	if far_minutes > 0.0:
		_monkeys_tick(_lod.far, far_minutes, now)
	_check_traps(now)
	_hour_acc += minutes
	if _hour_acc >= 60.0:
		_hour_acc -= 60.0
		_hourly(now)
	if clock.day() != _day:
		_day = clock.day()
		_daily()
	update_visibility()


func _monkeys_tick(list: Array, minutes: float, now: float) -> void:
	for m in list:
		if not is_instance_valid(m) or m.state == S.DEAD:
			continue
		if m.aboard and player.boat == "":
			land_boat(player.cell)
		if m.aboard:
			# Sailing with you: it goes where the boat goes.
			m.cell = player.cell
			m.position = player.position
			m.path.clear()
			continue
		m.walk(minutes)
		if m.tamed and m.sick:
			# Sick with fever: lies down and doesn't work.
			m.path.clear()
			continue
		if m.away and not (m.task in AWAY_JOBS):
			home_of(m)  # heals a stale "working with you" with no job of that kind
		if m.tamed and m.escort_until > now and m.state != S.CAPTIVE and not m.away:
			if m.distance_to_cell(player.cell) > 2 and m.path.is_empty() and now >= m.next_try:
				if not m.go(_climbable_near(player.cell + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1)), player.cell)):
					m.next_try = now + 30.0
					if m.distance_to_cell(player.cell) > LOST_FOLLOWER_RANGE:
						_lost_follower(m)
			m.refresh_look()
			continue
		if fauna != null and _flee_predator(m):
			continue
		_think(m, minutes, now)
		if m.visible:
			m.refresh_look()


func update_visibility() -> void:
	for m in monkeys:
		var shown := (m.tamed and not m.aboard) or m.state == S.CAPTIVE or fog.state_at(m.cell) == FogOfWar.VISIBLE
		m.visible = shown
		if shown and not m.tamed and m.troop >= 0 and troops.has(m.troop):
			if not troops[m.troop]["seen"]:
				troops[m.troop]["seen"] = true
			_say_once("wild", "Ves monos en los árboles. Haz una trampa (8 madera), ponle fruta de cebo y aléjate.")


func _think(m: Monkey, minutes: float, now: float) -> void:
	match m.state:
		S.WANDER:
			if m.alpha and m.is_robust() and _alpha_defends(m, now):
				return
			if m.path.is_empty():
				m.wait -= minutes
				if m.wait <= 0.0 and troops.has(m.troop):
					m.wait = rng.randf_range(60.0, 180.0)
					var home: Vector2i = troops[m.troop]["home"]
					if m.distance_to_cell(home) > 12:
						m.go(home)
					else:
						m.go_line(home + Vector2i(rng.randi_range(-5, 5), rng.randi_range(-5, 5)))
		S.TO_BAIT:
			if world.obj_at(m.trap) != O.TRAP or world.amount_at(m.trap) <= 0:
				_back_to_wild(m)
			elif _player_near(m.trap):
				m.path.clear()
			elif m.path.is_empty():
				if m.cell == m.trap:
					m.state = S.AT_BAIT
					var t: Dictionary = traps[m.trap]
					if t["first_arrival"] < 0.0:
						t["first_arrival"] = now
				elif not m.go(m.trap):
					_back_to_wild(m)
		S.CAPTIVE:
			m.hours_unfed += minutes / 60.0
			if m.hours_unfed >= CAPTIVE_DEATH_HOURS:
				_kill(m, "Un mono murió de hambre en la trampa.")
			elif m.hours_unfed >= CAPTIVE_WEAK_HOURS:
				_say_once("weak%s" % m.trap, "Los monos de la trampa se están debilitando. ¡Dales fruta!")
		S.IDLE:
			m.wait -= minutes
			if m.wait > 0.0:
				return
			if m.task != "":
				m.nursery = false
			if m.task == "" and not m.nursery and m.tamed and m.is_adult() and m.can_do("build") and _works_waiting():
				# Nothing to do and works pending: they lend a hand.
				m.task = "build"
				m.helping = true
			if m.task != "":
				_next_job(m)
			elif m.escort_until > now and not m.away:
				pass  # following you: never wander back to the shelter
			elif m.path.is_empty():
				m.wait = rng.randf_range(40.0, 120.0)
				var pen := _pen_of(m)
				if (not m.is_adult() or m.nursery) and not m.is_human() and pen.size.x > 0:
					# The young stay in the nursery pen until they're grown.
					var spot := pen.position + Vector2i(rng.randi_range(0, pen.size.x - 1), rng.randi_range(0, pen.size.y - 1))
					if pen.has_point(m.cell):
						m.go_line(spot)
					elif m.can_stand(spot):
						m.go(spot)
					return
				var cr := complex_rect(m)
				if cr.has_area():
					# Bound to a complex: they wait inside it.
					var spot := cr.position + Vector2i(rng.randi_range(0, cr.size.x - 1), rng.randi_range(0, cr.size.y - 1))
					if not cr.has_point(m.cell):
						m.go(_climbable_near(spot, cr.get_center()))
					else:
						m.go_line(spot)
					return
				var b := home_of(m)
				var spot := NO_CELL if m.away else _idle_spot(m, b)
				if spot == NO_CELL:
					if m.distance_to_cell(b) > (4 if m.away else 6):
						_go_near(m, b)
					else:
						m.go_line(b + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)))
				elif m.distance_to_cell(spot) > 2:
					# Each waits at its own spot around the shelter, out of the way.
					if not m.go(spot) and m.distance_to_cell(b) > 6:
						_go_near(m, b)
				else:
					m.go_line(spot + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1)))
		S.GO_WORK:
			if not _target_valid(m):
				_drop_job(m)
			elif m.path.is_empty():
				if m.task == "hunt" and m.hunt_ref != null and m.distance_to_cell(m.hunt_ref.cell) > HUNT_RANGE:
					m.target = m.hunt_ref.cell
					if not _go_work(m, m.target):
						_drop_job(m)
				elif m.distance_to_cell(m.target) <= (0 if _stand_on(m) else (HUNT_RANGE if m.task == "hunt" else 1)):
					m.state = S.WORKING
					m.work_left = _work_minutes(m)
				elif not _go_work(m, m.target):
					_drop_job(m)
		S.WORKING:
			if not _target_valid(m):
				_drop_job(m)
				return
			m.work_left -= minutes
			if m.task == "craft":
				_artisan_tick(m, minutes)
			elif m.work_left <= 0.0 and (m.task == "build" or PLANTING.has(m.task)):
				player.apply_plan(m.target)
				_reserved.erase(m.target)
				m.target = NO_CELL
				_next_job(m)
			elif m.task == "research":
				_research_tick(m, minutes)
			elif m.task == "guard":
				pass
			elif Monkey.is_breeding(m.task):
				# They live in the complex, moving around now and then.
				if m.work_left <= 0.0:
					_next_job(m)
			elif m.task == "hunt":
				if m.work_left <= 0.0:
					_hunt_attempt(m)
			elif m.work_left <= 0.0:
				var kind := _item_at(m.target) if m.task in MULTI else _carry_kind(m.task)
				if m.carry > 0 and m.carry_kind != kind:
					# Different mineral: drop off what they carry first.
					_reserved.erase(m.target)
					m.target = NO_CELL
					if not _go_base(m):
						m.state = S.IDLE
						m.wait = 30.0
					return
				m.carry_kind = kind
				var got := world.take(m.target)
				m.carry += got
				# Your fruit pickers keep a seed now and then, like you do.
				if m.task == "fruit" and got > 0 and rng.randf() < Player.SEED_CHANCE:
					player.add_item("seeds", 1)
				if m.carry < _capacity(m) and got > 0 and _target_valid(m):
					# Still more here (a tree, a vein): keep at it, no need to look around.
					m.work_left = _work_minutes(m)
					return
				_reserved.erase(m.target)
				m.target = NO_CELL
				if m.carry < _capacity(m):
					_next_job(m)
				elif not _go_base(m):
					m.state = S.IDLE
					m.wait = 30.0
		S.RETURN:
			if m.path.is_empty():
				# Right by the shelter (its ring may be full of fires and walls).
				if _chebyshev(m.cell, home_of(m)) <= 2:
					_deposit(m)
					m.state = S.IDLE
					m.wait = 0.0
				elif now < m.next_try:
					pass
				elif not _go_base(m) or (m.path.is_empty() and _chebyshev(m.cell, home_of(m)) > 2):
					# No way home right now: wait a while before looking again
					# (a failed search crosses the whole map; never every frame).
					m.next_try = now + 30.0
					m.state = S.IDLE
					m.wait = 30.0


## Wild troops don't settle inside your complexes: one whose home is in
## (or right by) a complex moves out, away from its middle.
func _troops_out_of_complexes() -> void:
	if complexes == null:
		return
	for tid in troops.keys():
		var t: Dictionary = troops[tid]
		var h: Vector2i = t["home"]
		for cx in complexes.list:
			var r: Rect2i = (cx["rect"] as Rect2i).grow(4)
			if not r.has_point(h):
				continue
			var away := Vector2(h - r.get_center())
			if away.length() < 0.5:
				away = Vector2.RIGHT
			var reach := float(maxi(r.size.x, r.size.y)) / 2.0 + 10.0
			var out := _climbable_near(r.get_center() + Vector2i((away.normalized() * reach).round()), h)
			if r.has_point(out):
				continue
			t["home"] = out
			break
		# Any of them shut in by your fence climbs over it and leaves.
		for m in _troop_members(tid):
			if m.state != S.WANDER:
				continue
			for cx in complexes.list:
				var cr: Rect2i = cx["rect"]
				if not cr.grow(1).has_point(m.cell):
					continue
				m.wait = 0.0
				if not m.go(t["home"]):
					_hop_out(m, cr)
					m.go(t["home"])
				break


## A wild monkey jumps the fence of a complex: out to the nearest side.
func _hop_out(m: Monkey, r: Rect2i) -> void:
	var c := m.cell
	var opts := [
		[c.x - r.position.x, Vector2i(r.position.x - 2, c.y)],
		[r.end.x - 1 - c.x, Vector2i(r.end.x + 1, c.y)],
		[c.y - r.position.y, Vector2i(c.x, r.position.y - 2)],
		[r.end.y - 1 - c.y, Vector2i(c.x, r.end.y + 1)],
	]
	opts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for o in opts:
		var spot := _climbable_near(o[1], NO_CELL)
		if spot != NO_CELL and not r.grow(1).has_point(spot):
			m.cell = spot
			m.path.clear()
			m.position = Vector2(spot) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
			return


## Take a trap apart: you get back the bait and most of the wood.
func dismantle_trap(c: Vector2i) -> bool:
	if world.obj_at(c) != O.TRAP:
		return false
	if not captives_in(c).is_empty():
		said.emit("Hay monos atrapados: dales fruta o libéralos antes de desarmarla.")
		return false
	var bait := world.amount_at(c)
	var kind: String = traps.get(c, {}).get("bait", "fruit")
	if bait > 0:
		player.add_item(kind, bait)
	for m in monkeys:
		if m.trap == c and (m.state == S.TO_BAIT or m.state == S.AT_BAIT):
			_back_to_wild(m)
	for tid in troops.keys():
		if troops[tid]["lured"] == c:
			troops[tid]["lured"] = NO_CELL
	traps.erase(c)
	world.set_obj(c, O.NONE)
	player.add_item("wood", 6)
	said.emit("Desarmas la trampa: recuperas 6 de madera%s." % ((" y %d de %s del cebo" % [bait, "fruta" if kind == "fruit" else "miel"]) if bait > 0 else ""))
	return true


## Monkeys run from a jaguar nearby: wild ones scatter, tamed ones go home.
func _flee_predator(m: Monkey) -> bool:
	if m.state == S.CAPTIVE or m.state == S.TO_BAIT or m.state == S.AT_BAIT:
		return false
	if in_pen(m):
		return false
	var j := fauna.predator_near(m.cell, 4)
	if j == null:
		return false
	if not m.path.is_empty() and m.wait > 0.0:
		return true
	var dir := Vector2(m.cell - j.cell)
	if dir.length() < 0.5:
		dir = Vector2.RIGHT
	var away_from := _climbable_near(m.cell + Vector2i((dir.normalized() * 6.0).round()), m.cell)
	if m.tamed:
		_reserved.erase(m.target)
		m.target = NO_CELL
		# With you (following or working around you), "home" is far away or
		# is you: run a few steps from the beast instead of all the way back.
		var with_you := m.away or m.escort_until > clock.total_minutes
		if with_you or not _go_base(m) or m.path.is_empty():
			if not m.go_line(away_from):
				m.go(away_from)
			m.state = S.IDLE
	else:
		m.go(away_from)
		m.state = S.WANDER
	m.wait = 30.0
	# Nowhere to run: don't freeze here forever, let it go on with its life.
	return not m.path.is_empty()


func _hourly(now: float) -> void:
	_troops_out_of_complexes()
	staff_stations()
	for m in tamed_monkeys():
		if m.task != "craft" and m.craft_pick != "":
			m.craft_pick = ""
	_assign_tools()
	var added := sync_keep()
	if added > 0 and task_count("craft") > 0:
		_say_once("auto_keep%d" % clock.day(), "Aprendiste a hacer cosas nuevas: tus artesanos las mantendrán en %d cada una (Fabricar → Quitar 'siempre' si no quieres alguna)." % KEEP_STOCK)
	# Troops that lost their way to a trap forget about it.
	for tid in troops.keys():
		var t: Dictionary = troops[tid]
		if t["lured"] == NO_CELL:
			continue
		var still := false
		for m in _troop_members(tid):
			if m.state == S.TO_BAIT or m.state == S.AT_BAIT:
				still = true
		if not still:
			if traps.has(t["lured"]):
				traps[t["lured"]]["troop"] = -1
			t["lured"] = NO_CELL
	# Baited traps attract the nearest troop that can smell the fruit.
	for trap in traps.keys():
		var tr: Dictionary = traps[trap]
		if tr["troop"] >= 0 or world.amount_at(trap) <= 0 or not captives_in(trap).is_empty():
			continue
		if _player_near(trap):
			continue
		var bait: String = tr.get("bait", "fruit")
		var best := -1
		var best_d := SMELL_RADIUS * world.zone_factor(trap, "capture") + 1.0
		for tid in troops.keys():
			var t: Dictionary = troops[tid]
			if t["wary_until"] > now or t["lured"] != NO_CELL:
				continue
			var robust: bool = t.get("species", "small") == "robust"
			if robust and bait != "honey":
				continue
			var d := Vector2(t["home"]).distance_to(Vector2(trap))
			# Robustos smell honey from farther and come first.
			if robust:
				d -= 4.0
			if d < best_d:
				best_d = d
				best = tid
		if best < 0:
			continue
		tr["troop"] = best
		troops[best]["lured"] = trap
		for m in _troop_members(best):
			m.state = S.TO_BAIT
			m.trap = trap
			m.path.clear()


func _check_traps(now: float) -> void:
	for trap in traps.keys():
		var tr: Dictionary = traps[trap]
		if tr["first_arrival"] < 0.0 or tr["troop"] < 0:
			continue
		var heading := 0
		var inside: Array[Monkey] = []
		for m in _troop_members(tr["troop"]):
			if m.trap != trap:
				continue
			if m.state == S.AT_BAIT:
				inside.append(m)
				heading += 1
			elif m.state == S.TO_BAIT:
				heading += 1
		if inside.is_empty():
			continue
		if inside.size() >= ceili(heading * TRIGGER_SHARE) or now - tr["first_arrival"] >= TRIGGER_WAIT_MINUTES:
			_spring(trap, inside, tr["troop"])


func _spring(trap: Vector2i, inside: Array[Monkey], tid: int) -> void:
	var cap := TRAP_CAPACITY_ROPE if research != null and research.has("cordage") else TRAP_CAPACITY
	var caught: Array[Monkey] = []
	var room := cap
	for m in inside:
		var wgt: int = m.spec()["weight"]
		if wgt <= room:
			caught.append(m)
			room -= wgt
	for m in caught:
		m.state = S.CAPTIVE
		m.troop = -1
		m.hours_unfed = 0.0
		m.path.clear()
	world.set_amount(trap, 0)
	traps[trap] = {"first_arrival": -1.0, "troop": -1}
	var t: Dictionary = troops[tid]
	t["lured"] = NO_CELL
	t["wary_until"] = clock.total_minutes + WARY_DAYS * 1440.0
	var away := Vector2(t["home"] - trap)
	if away.length() < 1.0:
		away = Vector2.RIGHT.rotated(rng.randf() * TAU)
	t["home"] = _climbable_near(Vector2i(Vector2(t["home"]) + away.normalized() * 12.0), t["home"])
	var rest := _troop_members(tid)
	for m in rest:
		m.state = S.WANDER
		m.trap = NO_CELL
		m.path.clear()
		m.wait = 0.0
	if rest.is_empty():
		troops.erase(tid)
	var robust_n := 0
	for m in caught:
		if m.is_robust():
			robust_n += 1
	if robust_n > 0:
		said.emit("¡Cae la compuerta! Atrapaste %d Robustos. Golpean los barrotes con furia." % robust_n)
		_say_once("robust_tame", "Los Robustos tardan más en quebrarse: 2 días sin comer (1 si ya tienes Robustos domados).")
	else:
		said.emit("¡Cae la compuerta! Atrapaste %d monos." % caught.size())
	if rest.size() > 0:
		var who := "El otro huye" if rest.size() == 1 else "Los otros %d huyen" % rest.size()
		said.emit("%s chillando. Esa tropa desconfiará unos días." % who)
	_say_once("tame_hint", "Déjalos sin comer: con hambre se someten. Luego tócalos para darles fruta.")


func _daily() -> void:
	_artisans_report()
	var grown := 0
	for m in monkeys:
		# Young raised in the pen grow faster.
		var was_young := m.tamed and not m.is_adult()
		m.age_days += PEN_GROWTH if (was_young and _in_pen_rect(m.cell)) else 1.0
		if was_young and m.is_adult() and m.task == "" and m.is_robust():
			# A grown Robusto: the females stay to breed, the males join your army.
			if m.sex == Monkey.Sex.FEMALE and complexes != null and complexes.has_type("primates"):
				m.task = "breed_rf"
				m.nursery = false
				_say_once("robust_grown_f%d" % clock.day(), "Una Robusta creció y se queda en el complejo de crianza para preñarse.")
			elif m.sex == Monkey.Sex.MALE:
				m.nursery = false
				m.escort_until = clock.total_minutes + ESCORT_MINUTES
				m.state = S.IDLE
				m.path.clear()
				_say_once("robust_grown_m%d" % clock.day(), "Un Robusto creció y se une a tu ejército: viene a seguirte.")
			continue
		if was_young and m.is_adult() and m.task == "" and not m.is_human() and _in_pen_rect(m.cell):
			# Grown up in the breeding complex: it stays there until you
			# give it a job, whistle it or send it to a base.
			m.nursery = true
			grown += 1
	if grown > 0:
		said.emit("%d %s en el complejo de crianza y se %s ahí. Dales trabajo, sílbales o mándalos a una base para sacarlos." % [grown,
			"cría creció" if grown == 1 else "crías crecieron", "queda" if grown == 1 else "quedan"])
	var hungry := 0
	var ate := 0
	for m in tamed_monkeys():
		if m.is_infant():
			continue
		var need: int = m.spec()["eats"]
		if m.is_human():
			# People also eat jerky and meat (cooked at the fire).
			for food in ["fruit", "jerky", "meat"]:
				var take := mini(need, player.inv[food])
				player.inv[food] -= take
				need -= take
			if need <= 0:
				m.hungry_days = 0
			else:
				m.hungry_days += 1
				hungry += 1
			continue
		if player.inv["fruit"] >= need:
			player.inv["fruit"] -= need
			m.hungry_days = 0
			ate += need
		else:
			m.hungry_days += 1
			hungry += 1
	if hungry > 0:
		said.emit("No hubo fruta para %d monos." % hungry)
	var endure := ESCAPE_AFTER_HUNGRY_DAYS + (1 if not world.totems.is_empty() else 0)
	var starving := 0
	for m in humans():
		if m.hungry_days >= 1:
			starving += 1
	if starving > 0:
		said.emit("Tu gente pasa hambre (%d sin comer). Si no hay comida, se irán." % starving)
	for m in humans():
		if m.hungry_days >= ESCAPE_HUMAN_HUNGRY_DAYS:
			_kill(m, "Una persona hambrienta abandonó tu campamento y volvió a su aldea.")
			break
	_desertion()
	_human_growth()
	for c in _unreachable.keys():
		if _unreachable[c] <= clock.total_minutes:
			_unreachable.erase(c)
	_purge_said(_said_once)
	_wild_births()
	for m in tamed_monkeys():
		if m.is_human():
			continue
		if m.hungry_days >= endure:
			_kill(m, "Un mono hambriento escapó a la selva.")

	var full := crowded()
	var breeders := {}
	for m in tamed_monkeys():
		if m.is_adult() and m.sex == Monkey.Sex.MALE:
			breeders[m.species] = true
	if full and not _was_crowded:
		said.emit("En tu complejo de crianza caben %d parejas: las demás hembras no crían ahí. Agrándalo o marca otro." % complexes.primate_pairs())
	_was_crowded = full
	# Each pair that fits in the breeding complex breeds faster.
	var slots := {}
	if complexes != null:
		for cx in complexes.all_of("primates"):
			slots[cx["name"]] = Complexes.pairs_in(cx["rect"])
	for f in tamed_monkeys():
		if not f.is_adult() or f.sex != Monkey.Sex.FEMALE:
			continue
		if f.pregnant_days >= 0:
			# 1.5x in the pen: an extra day off every other day.
			f.pregnant_days -= 2 if (in_pen(f) and clock.day() % 2 == 0) else 1
			if f.pregnant_days <= 0:
				f.pregnant_days = -1
				_birth(f)
		elif f.is_human():
			continue
		elif breeders.has(f.species) and f.hungry_days == 0 and rng.randf() < CONCEPTION_CHANCE * _paired_factor(f, slots):
			f.pregnant_days = int(f.spec()["gestation"])
			said.emit("Una hembra Robusta está preñada." if f.is_robust() else "Una de tus monas está preñada.")


## People grow with food, roof and safety (no explicit details).
func _human_growth() -> void:
	var people := humans()
	var men := 0
	var women := 0
	for m in people:
		if m.is_adult() and m.hungry_days == 0:
			if m.sex == Monkey.Sex.MALE:
				men += 1
			else:
				women += 1
	if men > 0 and women > 0 and people.size() < housing() and rng.randf() < HUMAN_BIRTH_CHANCE * mini(men, women):
		var mom: Monkey = people[rng.randi() % people.size()]
		var baby := _new_monkey(mom.cell, "human")
		baby.tamed = true
		baby.born_here = true
		baby.age_days = 0.0
		baby.state = S.IDLE
		baby.origin = mom.origin
		baby.sex = Monkey.Sex.MALE if rng.randf() < 0.5 else Monkey.Sex.FEMALE
		said.emit("Nació un niño en tu campamento. Crecerá hablando tu idioma.")
	elif people.size() >= housing() and men > 0 and women > 0:
		_say_once("housing%d" % (clock.day() / 5), "Tu gente vive apretada (%d de %d lugares). Construye más refugios para que crezca." % [people.size(), housing()])


## People whose home village hates you may slip away.
func _desertion() -> void:
	if tribes == null:
		return
	for m in humans():
		if m.origin < 0 or m.origin >= tribes.villages.size():
			continue
		if tribes.villages[m.origin]["attitude"] < DESERT_ATTITUDE and rng.randf() < DESERT_CHANCE:
			tribes.villages[m.origin]["population"] += 1
			_kill(m, "Alguien de %s desertó de noche: su aldea te odia." % tribes.villages[m.origin]["name"])
			return


## A female you sent to breed, with a male of her kind also sent, inside the
## breeding complex, conceives more often.
func _breed_factor(f: Monkey) -> float:
	if not Monkey.is_female_breeding(f.task) or complexes == null:
		return 1.0
	# Each pen on its own: the male has to be in the same pen as her.
	var cx: Dictionary = complexes.of_type_at("primates", f.cell, 1)
	if cx.is_empty():
		return 1.0
	for m in tamed_monkeys():
		if Monkey.is_male_breeding(m.task) and m.species == f.species and m.is_adult() and (cx["rect"] as Rect2i).grow(1).has_point(m.cell):
			return COMPLEX_BREED_FACTOR
	return 1.0


## A breeder inside its pen: the palisade keeps it safe, it stays put.
func in_pen(m: Monkey) -> bool:
	if not m.tamed or complexes == null:
		return false
	if not Monkey.is_breeding(m.task) and m.is_adult() and not m.nursery:
		return false
	return _in_pen_rect(m.cell)


func _in_pen_rect(c: Vector2i) -> bool:
	if complexes == null:
		return false
	for cx in complexes.list:
		if cx["type"] == "primates" and (cx["rect"] as Rect2i).has_point(c):
			return true
	return false


## The breeding pen a monkey belongs to: the one it's in, or the nearest
## to its base (a pen next to each shelter serves that shelter's breeders).
func _pen_of(m: Monkey) -> Rect2i:
	if complexes == null:
		return Rect2i()
	var cx: Dictionary = complexes.of_type_at("primates", m.cell)
	if cx.is_empty():
		cx = complexes.nearest_of("primates", home_of(m) if m.tamed else m.cell)
	return Complexes.inside(cx["rect"]) if not cx.is_empty() else Rect2i()


## The complex bonus while there's room for her pair (uses one slot).
func _paired_factor(f: Monkey, slots: Dictionary) -> float:
	var factor := _breed_factor(f)
	if factor <= 1.0:
		return 1.0
	var pen: String = complexes.of_type_at("primates", f.cell, 1).get("name", "")
	if slots.get(pen, 0) <= 0:
		return 1.0
	slots[pen] -= 1
	return factor


## People pairs in the breeding complex? (Humans grow by their own rules.)
func breeding_text() -> String:
	var m := task_count("breed_m") + task_count("breed_rm")
	var f := task_count("breed_f") + task_count("breed_rf")
	return "En el complejo de crianza: %d machos, %d hembras." % [m, f]


func _breeding_females() -> int:
	var n := 0
	for m in tamed_monkeys():
		if m.is_adult() and m.sex == Monkey.Sex.FEMALE and m.pregnant_days < 0:
			n += 1
	return n


func _birth(mother: Monkey) -> void:
	if rng.randf() < STILLBIRTH_CHANCE:
		said.emit("Una cría nació muerta.")
		return
	var baby := _new_monkey(mother.cell, mother.species)
	baby.tamed = true
	baby.born_here = true
	baby.age_days = 0.0
	baby.sex = Monkey.Sex.MALE if rng.randf() < 0.5 else Monkey.Sex.FEMALE
	baby.state = S.IDLE
	if baby.is_robust():
		said.emit("¡Nació un Robusto (%s) en tu campamento! Tardará en crecer, pero será fuerte." % baby.sex_text())
	else:
		said.emit("¡Nació una cría (%s)! Nunca conocerá la selva libre." % baby.sex_text())


# --- helpers --------------------------------------------------------------

func _spawn_troops() -> void:
	var tid := 0
	var tries := 0
	while tid < TROOPS and tries < 4000:
		tries += 1
		var c := Vector2i(rng.randi_range(2, world.width - 3), rng.randi_range(2, world.height - 3))
		if world.obj_at(c) != O.TREE:
			continue
		var d := Vector2(c).distance_to(Vector2(world.spawn))
		if d < 12.0 or d > 40.0:
			continue
		var apart := true
		for t in troops.values():
			if Vector2(t["home"]).distance_to(Vector2(c)) < 10.0:
				apart = false
		if not apart or world.find_climb_path(world.spawn, c).is_empty():
			continue
		troops[tid] = {"home": c, "wary_until": -1.0, "lured": NO_CELL, "seen": false, "species": "small"}
		var n := rng.randi_range(TROOP_MIN, TROOP_MAX)
		for k in n:
			var m := _new_monkey(c)
			m.troop = tid
			if k == 0:
				m.sex = Monkey.Sex.MALE
			elif k == 1:
				m.sex = Monkey.Sex.FEMALE
			else:
				m.sex = Monkey.Sex.MALE if rng.randf() < 0.5 else Monkey.Sex.FEMALE
			var r := rng.randf()
			if k < 2 or r < 0.7:
				m.age_days = rng.randf_range(Monkey.ADULT_AT, 120.0)
			elif r < 0.9:
				m.age_days = rng.randf_range(Monkey.JUVENILE_AT, Monkey.ADULT_AT)
			else:
				m.age_days = rng.randf_range(0.0, Monkey.JUVENILE_AT)
			m.wait = rng.randf_range(0.0, 120.0)
		tid += 1
	_spawn_robust_troops(tid)


## Far troops: the near ones are the start of the game; these fill the rest
## of the continent. Small monkeys in every jungle and humid valley; more
## Robustos in the Fin Verde (the caves of the giant apes) and the Resin
## Valley. Finite like the rest.
const FAR_SMALL_TROOPS := 26
## Robustos stay scarce (the owner's rule): one small band in the caves of the Fin Verde.
const FAR_ROBUST_TROOPS := {WorldGen.R.COLD_FOREST: 1}
const FAR_ROBUST_SIZE := Vector2i(5, 7)


func _spawn_far_troops() -> void:
	var homes: Array[Vector2i] = []
	for t in troops.values():
		homes.append(t["home"])
	var small_regions := [WorldGen.R.JUNGLE, WorldGen.R.RESIN_VALLEY, WorldGen.R.BAMBOO]
	_scatter_troops(FAR_SMALL_TROOPS, "small", small_regions, homes)
	for reg in FAR_ROBUST_TROOPS.keys():
		_scatter_troops(FAR_ROBUST_TROOPS[reg], "robust", [reg], homes)


func _scatter_troops(count: int, sp: String, regions: Array, homes: Array[Vector2i]) -> void:
	var made := 0
	var tries := 0
	while made < count and tries < 20000:
		tries += 1
		var c := Vector2i(rng.randi_range(2, world.width - 3), rng.randi_range(2, world.height - 3))
		if world.obj_at(c) != O.TREE or not (world.region_at(c) in regions):
			continue
		if Vector2(c).distance_to(Vector2(world.spawn)) < 45.0:
			continue
		var apart := true
		for h in homes:
			if Vector2(h).distance_to(Vector2(c)) < 22.0:
				apart = false
				break
		if not apart:
			continue
		homes.append(c)
		var tid: int = (troops.keys().max() + 1) if not troops.is_empty() else 0
		troops[tid] = {"home": c, "wary_until": -1.0, "lured": NO_CELL, "seen": false, "species": sp}
		var n := rng.randi_range(TROOP_MIN, TROOP_MAX) if sp == "small" else rng.randi_range(FAR_ROBUST_SIZE.x, FAR_ROBUST_SIZE.y)
		for k in n:
			var m := _new_monkey(c, sp)
			m.troop = tid
			m.alpha = sp == "robust" and k == 0
			m.sex = Monkey.Sex.MALE if k == 0 or (k > 1 and rng.randf() < 0.5) else Monkey.Sex.FEMALE
			m.age_days = rng.randf_range(float(m.spec()["adult_at"]), float(m.spec()["adult_at"]) * 4.0) if k < 2 or rng.randf() < 0.7 \
				else rng.randf_range(1.0, float(m.spec()["adult_at"]))
			m.wait = rng.randf_range(0.0, 120.0)
		made += 1


## Robustos are scarce: two troops deep in the forest, each with an alpha.
func _spawn_robust_troops(first_id: int) -> void:
	var tid := first_id
	var tries := 0
	while tid < first_id + ROBUST_TROOPS and tries < 4000:
		tries += 1
		var c := Vector2i(rng.randi_range(2, world.width - 3), rng.randi_range(2, world.height - 3))
		if world.obj_at(c) != O.TREE:
			continue
		var d := Vector2(c).distance_to(Vector2(world.spawn))
		if d < 22.0 or d > 48.0:
			continue
		var apart := true
		for t in troops.values():
			if Vector2(t["home"]).distance_to(Vector2(c)) < 12.0:
				apart = false
		if not apart or world.find_climb_path(world.spawn, c).is_empty():
			continue
		troops[tid] = {"home": c, "wary_until": -1.0, "lured": NO_CELL, "seen": false, "species": "robust"}
		var n := rng.randi_range(ROBUST_MIN, ROBUST_MAX)
		for k in n:
			var m := _new_monkey(c, "robust")
			m.troop = tid
			m.alpha = k == 0
			m.sex = Monkey.Sex.MALE if k == 0 or (k > 1 and rng.randf() < 0.45) else Monkey.Sex.FEMALE
			var r := rng.randf()
			if k < 2 or r < 0.75:
				m.age_days = rng.randf_range(60.0, 200.0)
			else:
				m.age_days = rng.randf_range(5.0, 55.0)
			m.wait = rng.randf_range(0.0, 120.0)
		tid += 1


func _new_monkey(c: Vector2i, sp: String = "small") -> Monkey:
	var m := Monkey.new()
	m.z_index = 4
	add_child(m)
	_lod.dirty()
	m.setup(world, c, rng, sp)
	m.cell_changed.connect(_on_monkey_moved)
	monkeys.append(m)
	return m


func _troop_members(tid: int) -> Array[Monkey]:
	var out: Array[Monkey] = []
	for m in monkeys:
		if m.troop == tid and not m.tamed and m.state != S.CAPTIVE and m.state != S.DEAD:
			out.append(m)
	return out


func _tame(m: Monkey) -> void:
	m.tamed = true
	m.state = S.IDLE
	m.trap = NO_CELL
	m.troop = -1
	m.hours_unfed = 0.0
	m.hungry_days = 0
	m.wait = 0.0
	vision_dirty = true


## Messages said "once per day" use keys with the day in them; forget the
## old ones so the save doesn't grow forever.
func _purge_said(d: Dictionary) -> void:
	var today := clock.day()
	var re := RegEx.new()
	re.compile("^(sage_idle|artisan_idle|artisan_done|hunt_ok|bird|miss|raid_gave_up|monkey_alarm_|scout_seen|weak)(\\d+)")
	for k in d.keys():
		var r := re.search(str(k))
		if r != null and int(r.get_string(2)) < today - 1 and not str(k).begins_with("sage_idle") and not str(k).begins_with("artisan_idle"):
			d.erase(k)


## A freed captive joins the nearest troop of its kind (or a new one).
func _rejoin_troop(m: Monkey, near: Vector2i) -> void:
	var tid := -1
	var best := 1e9
	for id in troops.keys():
		var d := Vector2(troops[id]["home"]).distance_to(Vector2(near))
		if troops[id]["species"] == m.species and d < best:
			best = d
			tid = id
	if tid < 0:
		tid = (troops.keys().max() + 1) if not troops.is_empty() else 0
		troops[tid] = {"home": _climbable_near(near + Vector2i(10, 0), near), "wary_until": clock.total_minutes + WARY_DAYS * 1440.0,
			"lured": NO_CELL, "seen": true, "species": m.species}
	m.troop = tid
	m.hours_unfed = 0.0
	m.state = S.WANDER
	m.trap = NO_CELL
	m.wait = 0.0


func _back_to_wild(m: Monkey) -> void:
	m.state = S.WANDER
	m.trap = NO_CELL
	m.path.clear()


func _kill(m: Monkey, text: String) -> void:
	m.state = S.DEAD
	_reserved.erase(m.target)
	monkeys.erase(m)
	m.queue_free()
	vision_dirty = true
	if text != "":
		said.emit(text)


func _target_valid(m: Monkey) -> bool:
	match m.task:
		"research", "guard", "craft", "capture", "breed_m", "breed_f", "breed_rm", "breed_rf":
			return true
		"sow", "reforest":
			return world.plans.has(m.target) and _planting_plan(m.task, m.target) and player.plan_workable(m.target) \
				and player.can_pay(player.plan_cost(m.target))
		"fiber":
			return world.obj_at(m.target) == O.VINE and world.amount_at(m.target) > 0
		"plants":
			return world.obj_at(m.target) in PLANT_SOURCES and world.amount_at(m.target) > 0
		"hunt":
			return m.hunt_ref != null and is_instance_valid(m.hunt_ref) and not m.hunt_ref.is_dead() \
				and not m.hunt_ref.tamed and m.hunt_ref.state != Animal.State.CAPTIVE
		"fruit":
			return world.obj_at(m.target) == O.BUSH and world.amount_at(m.target) > 0
		"stone":
			# Your miners dig everything you know how to dig, each up to its target.
			return player.can_extract(world.obj_at(m.target)) and not mined_full(_item_at(m.target))
		"build":
			return player.plan_workable(m.target) and player.can_pay(player.plan_cost(m.target))
	return world.obj_at(m.target) == O.TREE


func _carry_kind(task: String) -> String:
	return {"fruit": "fruit", "wood": "wood", "stone": "stone", "hunt": "meat", "fiber": "fiber", "plants": "herbs"}.get(task, "")


## What a miner gets from a deposit.
func _item_at(c: Vector2i) -> String:
	var o := world.obj_at(c)
	if o == O.ROCK:
		return "stone"
	return Player.COLLECT[o][0] if Player.COLLECT.has(o) else "stone"


## Planting plans a worker with this task takes: sowers also clear the
## paths of your fields.
func _planting_plan(task: String, c: Vector2i) -> bool:
	var k: int = world.plans.get(c, 0)
	if k == PLANTING[task]:
		return true
	return task == "sow" and k == World.PLAN_CLEAR and world.in_zone(c, "crops")


var _fields_planned_at := -1e9


## Your sowers lay out each field on their own: straight rows to plant and
## paths between them kept clear (trees, vines and stray bushes come out).
func _plan_fields() -> void:
	if complexes == null or clock.total_minutes - _fields_planned_at < 60.0:
		return
	_fields_planned_at = clock.total_minutes
	for cx in complexes.list:
		if cx["type"] != "crops":
			continue
		var lay := Complexes.field_layout(cx["rect"])
		var plant: Array[Vector2i] = []
		for c: Vector2i in lay["rows"]:
			if world.obj_at(c) != O.BUSH and not world.plans.has(c):
				plant.append(c)
		var clear: Array[Vector2i] = []
		for c: Vector2i in lay["aisles"]:
			if World.CLEARABLE.has(world.obj_at(c)) and not world.plans.has(c):
				clear.append(c)
		if not plant.is_empty():
			world.add_plans(plant, World.PLAN_PLANT, true)
		if not clear.is_empty():
			world.add_plans(clear, World.PLAN_CLEAR, true)


## Order your artisans to make a recipe n times.
func order_craft(recipe: String, n: int) -> void:
	for o in craft_orders:
		if o["recipe"] == recipe and not o.has("keep"):
			o["left"] += n
			return
	craft_orders.append({"recipe": recipe, "left": n})


## Why an artisan at home can't start this recipe ("" = it can).
func craft_block(recipe: String, home: Vector2i) -> String:
	var r: Dictionary = research.recipes[recipe]
	var near: String = r.get("near", "fire" if r["near_fire"] else "")
	if near != "" and not world.near(home, Player.NEAR[near], ARTISAN_STATION_RANGE):
		return "falta %s junto a su base" % Player.NEAR_NAME[near]
	if r.get("water_power", false) and not world.powered(home, Player.WATER_POWER_RANGE + ARTISAN_STATION_RANGE):
		return "falta rueda hidráulica o máquina de vapor cerca"
	var lack: Array[String] = []
	for k in r["needs"].keys():
		if int(player.inv.get(k, 0)) < int(r["needs"][k]):
			lack.append("%s (necesita %d, tienes %d)" % [Items.label(k).to_lower(), int(r["needs"][k]), int(player.inv.get(k, 0))])
	if not lack.is_empty():
		return "falta " + ", ".join(lack)
	return ""


## What can be made right now at this base to get an item that's missing
## for a recipe (iron for iron tools, steel → iron...), two steps deep.
func _supply_recipe(recipe: String, home: Vector2i, depth := 2) -> String:
	if depth <= 0:
		return ""
	var r: Dictionary = research.recipes[recipe]
	var known := research.available_recipes()
	for k in r["needs"].keys():
		if int(player.inv.get(k, 0)) >= int(r["needs"][k]):
			continue
		for rid in known:
			if rid == recipe or not research.recipes[rid]["gives"].has(k):
				continue
			if craft_block(rid, home) == "":
				return rid
			var deeper := _supply_recipe(rid, home, depth - 1)
			if deeper != "":
				return deeper
	return ""


## Who is crafting what right now, one line per artisan.
func artisans_lines() -> Array[String]:
	var out: Array[String] = []
	for m in tamed_monkeys():
		if m.task != "craft":
			continue
		var what := "esperando encargo o material"
		if m.craft_pick != "" and research.recipes.has(m.craft_pick):
			var full := _stock_of(m.craft_pick) >= target_of(m.craft_pick) and not unlimited(m.craft_pick)
			var why := craft_block(m.craft_pick, home_of(m))
			what = "fabrica %s %s; %s" % [research.recipes[m.craft_pick]["name"].to_lower(),
				"sin límite" if unlimited(m.craft_pick) else "hasta tener %d" % target_of(m.craft_pick),
				"ya los tienes" if full else ("va a empezar" if why == "" else why)]
		if m.craft_recipe != "" and research.recipes.has(m.craft_recipe):
			var helping := m.craft_pick != "" and m.craft_recipe != m.craft_pick and what.contains("; ") and not what.ends_with("va a empezar")
			what = "haciendo %s (le faltan %d min)%s" % [research.recipes[m.craft_recipe]["name"].to_lower(), int(maxf(m.work_left, 0.0)),
				"; ayuda mientras lo suyo (%s) %s" % [research.recipes[m.craft_pick]["name"].to_lower(), what.get_slice("; ", 1)] if helping else ""]
		out.append("%s en %s: %s" % ["Artesana" if m.sex == Monkey.Sex.FEMALE else "Artesano", base_name(home_of(m)), what])
	return out


## A standing order: your artisans keep that many in stock, always (until
## you take it off). Again on the same recipe takes it off.
const KEEP_STOCK := 500
const KEEP_STEPS := [500, 1000, 2000, 5000]
## Per recipe: how many to keep (default 500).
var stock_target := {}


func target_of(recipe: String) -> int:
	return int(stock_target.get(recipe, KEEP_STOCK))


## Primary materials (metals, charcoal, lime, glass, food) have no limit: your
## artisans keep making them after the target, just with less hurry than
## what's short. The finished goods (rope, tools, weapons...) stop at it.
const PRIMARY := ["iron", "steel", "copper", "tin", "bronze", "charcoal", "lime", "glass", "jerky"]


func unlimited(recipe: String) -> bool:
	if not research.recipes.has(recipe):
		return false
	return (research.recipes[recipe]["gives"].keys()[0] as String) in PRIMARY


## Next target for a recipe: 500 → 1000 → 2000 → 5000 → 500.
func raise_target(recipe: String) -> int:
	var i := KEEP_STEPS.find(target_of(recipe))
	stock_target[recipe] = KEEP_STEPS[(i + 1) % KEEP_STEPS.size()]
	for o in craft_orders:
		if o["recipe"] == recipe and o.has("keep"):
			o["keep"] = stock_target[recipe]
	return int(stock_target[recipe])


## How many you have plus what's being made of it right now.
func _stock_of(recipe: String) -> int:
	var r: Dictionary = research.recipes[recipe]
	var item: String = r["gives"].keys()[0]
	var n := int(player.inv.get(item, 0))
	for a in tamed_monkeys():
		if a.task == "craft" and a.craft_recipe == recipe:
			n += int(r["gives"][item])
	return n


func toggle_keep(recipe: String) -> bool:
	for o in craft_orders:
		if o["recipe"] == recipe and o.has("keep"):
			craft_orders.erase(o)
			keep_removed[recipe] = true
			return false
	keep_removed.erase(recipe)
	craft_orders.append({"recipe": recipe, "left": 0, "keep": target_of(recipe)})
	return true


## Everything you learn to make is kept at its target (500) by your artisans,
## unless you took it off by hand. Same for what your miners dig.
var auto_keep := true
var keep_removed := {}
## Recipes you already knew (so only really new ones call an artisan).
var recipes_seen := {}


func sync_keep() -> int:
	if research == null:
		return 0
	_new_crafts()
	if not auto_keep:
		return 0
	var added := 0
	for rid in research.available_recipes():
		if not keeps(rid) and not keep_removed.has(rid):
			craft_orders.append({"recipe": rid, "left": 0, "keep": target_of(rid)})
			added += 1
	return added


## A new craft unlocked: one person from your army goes to its base and
## starts making it (up to its target). The first time, what you already
## knew is just noted.
func _new_crafts() -> void:
	var first := recipes_seen.is_empty()
	for rid in research.available_recipes():
		if recipes_seen.has(rid):
			continue
		recipes_seen[rid] = true
		if first:
			continue
		var who: Monkey = null
		for m in followers("human"):
			if m.is_adult() and not m.sick and (m.task == "" or m.away or m.helping):
				who = m
				if not m.away:
					break  # one just escorting you before one gathering
		if who == null:
			said.emit("Aprendiste a hacer %s, pero nadie de tu ejército puede ponerse a fabricarlo (necesitas personas que te sigan)." % research.recipes[rid]["name"].to_lower())
			continue
		if who.away:
			_drop_away_job(who)
		if who.helping:
			_stop_helping(who)
		_to_base_job(who)
		who.task = "craft"
		who.craft_pick = rid
		who.craft_recipe = ""
		who.work_left = 1e9
		who.next_try = 0.0
		who.state = S.IDLE
		who.wait = 0.0
		said.emit("Aprendiste a hacer %s: una persona de tu ejército se va a %s a fabricarlo (hasta %d)." % [research.recipes[rid]["name"].to_lower(), base_name(home_of(who)), target_of(rid)])


## Miners leave a kind of rock alone once you have its target.
func mined_full(_item: String) -> bool:
	# What comes out of the ground is primary: no limit.
	return false


func keeps(recipe: String) -> bool:
	for o in craft_orders:
		if o["recipe"] == recipe and o.has("keep"):
			return true
	return false


## An artisan works on the first order it has material and a station for.
func _artisan_tick(m: Monkey, minutes: float) -> void:
	if m.craft_recipe != "" and m.work_left >= 1e7 and research.recipes.has(m.craft_recipe):
		# A piece with no time left on the clock (reassigned mid-piece): redo it.
		m.work_left = float(research.recipes[m.craft_recipe]["minutes"]) * ARTISAN_SLOWNESS
	if m.craft_recipe == "":
		# Looking for what to make: not every frame (many standing orders).
		if clock.total_minutes < m.next_try:
			return
		m.next_try = clock.total_minutes + 10.0
		var home := home_of(m)
		# Set from Jobs to one thing: that, up to its target. Else your orders:
		# one-off orders first, then whatever you're shortest of.
		var list: Array = craft_orders
		if m.craft_pick != "" and research.recipes.has(m.craft_pick):
			list = [{"recipe": m.craft_pick, "left": 0, "keep": target_of(m.craft_pick)}]
			# Short of a material it can make here (iron for iron tools)? Make that first.
			if _stock_of(m.craft_pick) < target_of(m.craft_pick) and craft_block(m.craft_pick, home) != "":
				var sup := _supply_recipe(m.craft_pick, home)
				if sup != "":
					list = [{"recipe": sup, "left": 0, "keep": target_of(sup) + 1000000}]
		var pick := _pick_order(list, home)
		if pick.is_empty() and list != craft_orders:
			# Its own thing is full or has no material: it helps with whatever
			# else you're short of meanwhile (and goes back to it next piece).
			if _stock_of(m.craft_pick) < target_of(m.craft_pick):
				_waiting_today[research.recipes[m.craft_pick]["name"].to_lower()] = true
			pick = _pick_order(craft_orders, home)
		if not pick.is_empty():
			var o := pick
			var r: Dictionary = research.recipes[o["recipe"]]
			player._pay(r["needs"])
			m.craft_recipe = o["recipe"]
			# In a workshop (at their base or next to it) they work faster.
			m.work_left = float(r["minutes"]) * ARTISAN_SLOWNESS / world.zone_factor(home, "workshop")
			if world.near(home, O.STEAM_ENGINE, Player.WATER_POWER_RANGE + ARTISAN_STATION_RANGE):
				m.work_left *= 0.5
			if research.has("electricity"):
				m.work_left /= 1.5
			if not o.has("keep"):
				o["left"] -= 1
				if o["left"] <= 0:
					craft_orders.erase(o)
		if m.craft_recipe == "" and m.craft_pick != "" and research.recipes.has(m.craft_pick):
			m.work_left = 1e9
			return
		if m.craft_recipe == "":
			_say_once("artisan_idle%d" % (clock.day() / 5), "Tus artesanos esperan: encárgales cosas en Fabricar (Encargar ×5 o Mantener), o en Trabajos pon a cada quien a fabricar una cosa. Necesitan tu material y su fogata, carbonera u horno cerca de su base.")
			m.work_left = 1e9
		return
	if m.work_left <= 0.0:
		var r: Dictionary = research.recipes[m.craft_recipe]
		for k in r["gives"].keys():
			player.add_item(k, int(r["gives"][k]))
		var nm: String = r["name"].to_lower()
		_made_today[nm] = _made_today.get(nm, 0) + 1
		m.craft_recipe = ""
		m.work_left = 1e9


## The order to work on: one-off orders first, then whatever you're shortest
## of (finished goods stop at their target), among what can be made here.
func _pick_order(list: Array, home: Vector2i) -> Dictionary:
	var pick: Dictionary = {}
	var best := INF
	for o in list:
		var ratio := -1.0
		if o.has("keep"):
			var have := _stock_of(o["recipe"])
			if have >= int(o["keep"]) and not unlimited(o["recipe"]):
				continue
			ratio = float(have) / float(o["keep"])
		if ratio >= best:
			continue
		if craft_block(o["recipe"], home) != "":
			continue
		pick = o
		best = ratio
		if ratio < 0.0:
			break
	return pick


## What your artisans made and what they waited for: one line a day each
## (it was one message per product).
var _made_today := {}
var _waiting_today := {}


func _artisans_report() -> void:
	if not _made_today.is_empty():
		var parts := []
		for k in _made_today.keys():
			parts.append("%s ×%d" % [k, _made_today[k]] if _made_today[k] > 1 else k)
		said.emit("Ayer tus artesanos hicieron: %s." % ", ".join(parts))
	if not _waiting_today.is_empty():
		said.emit("Artesanos esperando material o su fogata, carbonera u horno cerca: %s." % ", ".join(_waiting_today.keys()))
	_made_today.clear()
	_waiting_today.clear()


## Sages push forward whatever you last started researching.
func _research_tick(m: Monkey, minutes: float) -> void:
	var t := research.current
	if t == "" or not research.is_idea(t) or not research.paid.has(t):
		if not research.ideas().is_empty():
			_say_once("sage_idle%d" % (clock.day() / 5), "Tus sabios esperan junto al fuego: empieza una investigación (o ponla en cola) para que la sigan.")
		return
	research.add_progress(t, minutes * SAGE_RATE * (1.5 if research.has("electricity") else 1.0))


func _hunt_attempt(m: Monkey) -> void:
	var a := m.hunt_ref
	m.hunt_ref = null
	if a == null or not is_instance_valid(a) or a.is_dead():
		_next_job(m)
		return
	var chance := HUNT_CHANCE + (0.1 if research.has("bronze") else 0.0)
	if m.distance_to_cell(a.cell) <= HUNT_RANGE + 1 and rng.randf() < chance:
		var meat := fauna.worker_kill(a)
		m.carry_kind = "meat"
		m.carry += meat
		_say_once("hunt_ok%d" % clock.day(), "Tus cazadores traen carne.")
		_go_base(m)
	else:
		_next_job(m)


## Tools in your stock go to your people who chop and mine, one set each
## (iron first, then copper): they work as much faster as you do with them.
var _tools := {}


func _assign_tools() -> void:
	_tools.clear()
	var iron := int(player.inv.get("iron_tools", 0))
	var copper := int(player.inv.get("copper_tools", 0))
	for m in tamed_monkeys():
		if not m.is_human() or not (m.task == "wood" or m.task == "stone"):
			continue
		if iron > 0:
			_tools[m] = "iron"
			iron -= 1
		elif copper > 0:
			_tools[m] = "copper"
			copper -= 1
		else:
			break


func tools_in_use() -> Dictionary:
	var out := {}
	for m in _tools.keys():
		if is_instance_valid(m):
			out[_tools[m]] = out.get(_tools[m], 0) + 1
	return out


func _tool_factor(m: Monkey) -> float:
	match _tools.get(m, ""):
		"iron":
			return 0.25 if m.task == "wood" else 0.35
		"copper":
			return Player.COPPER_CHOP_FACTOR if m.task == "wood" else Player.COPPER_MINE_FACTOR
	return 1.0


func _work_minutes(m: Monkey) -> float:
	if m.task == "wood" or m.task == "stone":
		return _base_work_minutes(m) * _tool_factor(m)
	return _base_work_minutes(m)


func _base_work_minutes(m: Monkey) -> float:
	match m.task:
		"research", "guard", "capture":
			return 1e9
		"craft":
			# Interrupted in the middle of a piece: keep what's left of it.
			if m.craft_recipe != "" and m.work_left >= 1e8 and research.recipes.has(m.craft_recipe):
				# A piece started but its time got lost: start the piece over.
				return float(research.recipes[m.craft_recipe]["minutes"]) * ARTISAN_SLOWNESS
			return m.work_left if m.craft_recipe != "" and m.work_left < 1e8 else 1e9
		"sow", "reforest":
			return player.plan_minutes(m.target)
		"breed_m", "breed_f", "breed_rm", "breed_rf":
			return rng.randf_range(90.0, 240.0)
		"fiber":
			return FIBER_MINUTES
		"plants":
			return PLANT_MINUTES
		"hunt":
			return HUNT_MINUTES
		"fruit":
			return PICK_MINUTES
		"stone":
			return MINE_MINUTES * (0.5 if research != null and research.has("dynamite") else 1.0)
		"build":
			return player.plan_minutes(m.target)
	return GATHER_WOOD_MINUTES if m.climbs() else CHOP_MINUTES


## Small monkeys climb into trees and bushes; the others work from beside.
func _stand_on(m: Monkey) -> bool:
	return m.climbs() and (m.task == "fruit" or m.task == "wood")


func _go_work(m: Monkey, target: Vector2i) -> bool:
	if _stand_on(m):
		return m.go(target)
	if m.task == "hunt":
		return m.go(_climbable_near(target, target))
	if m.distance_to_cell(target) <= 1:
		m.path.clear()
		return true
	# The free cells around it, nearest to the worker first; a failed search
	# crosses the map, so two tries at most (if one side is shut, they all are).
	var sides: Array[Vector2i] = []
	for n in world.neighbors8(target):
		if m.can_stand(n):
			sides.append(n)
	sides.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - m.cell).length_squared() < (b - m.cell).length_squared())
	for n in sides.slice(0, 2):
		if m.go(n):
			return true
	return false


## The alpha of a wild Robusto troop hits you if you get too close.
func _alpha_defends(m: Monkey, now: float) -> bool:
	if player.state == Player.State.DEAD or m.distance_to_cell(player.cell) > ALPHA_REACH:
		return false
	var t: Dictionary = troops.get(m.troop, {})
	if t.get("next_attack", -1.0) > now:
		return false
	t["next_attack"] = now + 720.0
	player.hurt(ALPHA_DAMAGE, "¡El macho alfa de los Robustos te golpea en el pecho! Defiende a su grupo.")
	return true


func _drop_job(m: Monkey) -> void:
	_reserved.erase(m.target)
	m.target = NO_CELL
	m.state = S.IDLE
	m.wait = 30.0


## Nearest known, unreserved bush with fruit (or tree) around the base.
func _capacity(m: Monkey) -> int:
	var basket := research != null and research.has("basketry")
	# Carts: with the wheel and a tamed boar to pull them, wood and stone triple.
	if research != null and research.has("wheel") and (m.task == "wood" or m.task == "stone") and _has_draft_animal():
		# A horse pulls a bigger cart than a boar.
		return _base_capacity(m, basket) * (4 if _has_horse() else 3)
	return _base_capacity(m, basket)


func _has_horse() -> bool:
	if fauna == null or research == null or not research.has("horses"):
		return false
	for a in fauna.tamed_animals():
		if a.species == "horse" and not a.young and not a.ridden:
			return true
	return false


func _has_draft_animal() -> bool:
	if _has_horse():
		return true
	if fauna == null:
		return false
	for a in fauna.tamed_animals():
		if a.species == "boar" and not a.young:
			return true
	return false


func _base_capacity(m: Monkey, basket: bool) -> int:
	if m.is_human():
		return CARRY_HUMAN.get(m.task, 1) * (2 if basket else 1)
	if m.is_robust():
		return (CARRY_ROBUST_BASKET if basket else CARRY_ROBUST).get(m.task, 1)
	if basket:
		return CARRY_BASKET.get(m.task, 1)
	return 1


func _next_job(m: Monkey) -> void:
	if m.away and m.carry > 0:
		_deposit(m)
	if m.away and m.anchor.x < 0 and m.distance_to_cell(player.cell) > AWAY_RADIUS:
		# You went off (over the water, far away): catch up first; with no
		# way to you, back to its base instead of searching around you.
		if clock.total_minutes < m.next_try:
			return
		if not _go_near(m, player.cell):
			_lost_follower(m, true)
		else:
			m.state = S.IDLE
		return
	if m.carry > 0 and (m.carry >= _capacity(m) or (not (m.task in MULTI) and m.carry_kind != _carry_kind(m.task))):
		_go_base(m)
		return
	if Monkey.is_breeding(m.task):
		var r := _pen_of(m)
		if not r.has_area():
			m.task = ""
			m.state = S.IDLE
			return
		var spot := r.position + Vector2i(rng.randi_range(0, r.size.x - 1), rng.randi_range(0, r.size.y - 1))
		if not m.can_stand(spot):
			spot = r.get_center()
		if _go_work(m, spot):
			m.target = spot
			m.state = S.GO_WORK
		else:
			m.state = S.IDLE
			m.wait = 60.0
		return
	var b := home_of(m)
	var candidates: Array = []
	if m.task == "research" or m.task == "guard" or m.task == "craft" or m.task == "capture":
		if _go_work(m, b):
			m.target = b
			m.state = S.GO_WORK
		else:
			m.state = S.IDLE
			m.wait = 60.0
		return
	if m.task == "hunt":
		var prey: Animal = null
		var pd := 1 << 30
		for a in fauna.animals:
			if (a.species == "boar" or a.species == "deer") and not a.tamed and a.state != Animal.State.CAPTIVE and not a.young \
					and fog.state_at(a.cell) != FogOfWar.UNSEEN:
				var d := (a.cell - b).length_squared()
				if d < pd and d <= WORK_RADIUS * WORK_RADIUS:
					pd = d
					prey = a
		if prey == null or not _go_work(m, prey.cell):
			m.state = S.IDLE
			m.wait = 90.0
			if m.away:
				_next_away_job(m)
				m.wait = 10.0
				return
			_say_once("nohunt", "Tus cazadores no encuentran jabalíes conocidos cerca. Explora.")
			return
		m.hunt_ref = prey
		m.target = prey.cell
		m.state = S.GO_WORK
		return
	if m.task == "build":
		candidates = world.plans.keys()
	elif PLANTING.has(m.task):
		if m.task == "sow":
			_plan_fields()
		for c in world.plans.keys():
			if _planting_plan(m.task, c):
				candidates.append(c)
		if m.task == "sow" and not candidates.is_empty() and player.inv.get("seeds", 0) <= 0:
			_say_once("noseeds%d" % clock.day(), "Tus sembradores no tienen semillas. Cuando tú recoges fruta a veces guardas una semilla.")
	# Bound to a complex: only inside it. Otherwise nearest to home first
	# (from the shelter outward), then farther across what you've explored.
	var cr := complex_rect(m)
	if cr.has_area():
		cr = cr.grow(1)
	var planned := m.task == "build" or PLANTING.has(m.task)
	var now_m := clock.total_minutes
	# Works and fields go on from where they are (row by row); gathering
	# starts at the shelter and moves outward.
	var best := NO_CELL
	if not planned and not cr.has_area() and not m.away:
		# A complex for this job by their base comes first (an orchard for
		# fruit, a woodlot for wood), then whatever is nearest to the base.
		best = _job_in_base_complex(m, b)
	if best == NO_CELL:
		best = _nearest_job(m, m.cell if planned else b, AWAY_RADIUS if m.away else WORK_RADIUS, cr, candidates, not planned)
	if best == NO_CELL and not planned and not m.away and not cr.has_area() and m.task in TOWER_JOBS:
		# Nothing near the base: out into the lands your watchtowers watch,
		# nearest tower first.
		best = _job_by_towers(m)
	if best != NO_CELL and not _go_work(m, best):
		# Can't get there (across water, walled in): skip it for a day; a
		# plan behind others being cleared opens up sooner.
		_unreachable[best] = now_m + (180.0 if planned else 1440.0)
		if not planned:
			# Things right around it are most likely shut in the same way
			# (a fenced orchard, an islet): skip those too, without looking.
			var kind := world.obj_at(best)
			for dy in range(-3, 4):
				for dx in range(-3, 4):
					var nb := best + Vector2i(dx, dy)
					if world.obj_at(nb) == kind:
						_unreachable[nb] = now_m + 1440.0
		best = NO_CELL
		if m.away:
			# Working with you but can't get to the jobs: maybe it can't get
			# to you at all (you're over the water). Check, and go home if so.
			var fails: int = m.get_meta("away_fails", 0) + 1
			m.set_meta("away_fails", fails)
			if fails >= 3:
				m.set_meta("away_fails", 0)
				if not _go_near(m, player.cell):
					_lost_follower(m, true)
				return
	elif best != NO_CELL and m.away:
		m.set_meta("away_fails", 0)
	if best == NO_CELL:
		if m.carry > 0 and _go_base(m):
			return
		m.state = S.IDLE
		m.wait = 60.0
		if m.away:
			# Nothing of this around: on to the next thing it can do.
			_next_away_job(m)
			m.wait = 10.0
		# They wait by their shelter (or inside their complex), where you can see them.
		_wait_at_home(m)
		if m.helping:
			# Nothing left they can do: back to being free, quietly.
			m.helping = false
			m.task = ""
			m.wait = 120.0
			return
		var what: String = {"fruit": "arbustos con fruta", "wood": "árboles", "stone": "rocas ni minerales que sepan sacar",
			"fiber": "lianas con fibra", "plants": "hierbas, quina ni resina (la quina y la resina crecen en los valles húmedos)",
			"build": "planos con material suficiente", "sow": "planos de siembra (Construir → Sembrar)",
			"reforest": "planos de reforestación (Construir → Reforestar)"}.get(m.task, "trabajo")
		var who: String = "Tus Robustos" if m.is_robust() else ("Tu gente" if m.is_human() else "Tus monos")
		if m.task == "build":
			if not world.plans.is_empty():
				_say_once("nobuild%d" % clock.day(), "%s no %s construir: %s" % [who, "puede" if m.is_human() else "pueden", plans_report()])
			else:
				_say_once("nojob_build", "%s no %s planos. Planea muros, cercas o desmontes (Construir)." % [who, "tiene" if m.is_human() else "tienen"])
		else:
			_say_once("nojob_%s_%d" % [m.task, clock.day() / 5], "%s no %s %s a %d casillas de su base. Esperan ahí. Marca un complejo para eso junto a la base o mándalos a otra base." % [
				who, "encuentra" if m.is_human() else "encuentran", what, WORK_RADIUS])
		return
	_reserved[best] = m
	m.target = best
	m.state = S.GO_WORK


## No job: walk back to wait by home instead of standing where they ran out.
func _wait_at_home(m: Monkey) -> void:
	var cr := complex_rect(m)
	if cr.has_area():
		if not cr.has_point(m.cell) and m.path.is_empty():
			m.go(_climbable_near(cr.get_center(), cr.get_center()))
		return
	var h := home_of(m)
	if m.away:
		if m.distance_to_cell(h) > 4 and m.path.is_empty() and clock.total_minutes >= m.next_try:
			if not _go_near(m, h):
				_lost_follower(m)
		return
	# Spread out around the shelter (3 to 7 steps), each at its own spot,
	# instead of piling up by the door.
	var now := clock.total_minutes
	if not m.path.is_empty() or now < m.next_try:
		return
	var spot := _idle_spot(m, h)
	if spot == NO_CELL:
		if m.distance_to_cell(h) > 6:
			_go_near(m, h)
	elif m.distance_to_cell(spot) > 2 and not m.go(spot):
		if m.distance_to_cell(h) > 6:
			_go_near(m, h)
		m.next_try = now + 60.0


## A free spot 3 to 7 steps from the shelter, out of the way: not on plans,
## works or other things, and not right where others wait.
func _idle_spot(m: Monkey, h: Vector2i) -> Vector2i:
	var seed_n := absi(hash(m.get_instance_id()))
	for i in 16:
		var ang := float((seed_n + i * 7) % 16) / 16.0 * TAU
		var r := 3 + (seed_n / 16 + i) % 5
		var c := h + Vector2i(roundi(cos(ang) * r), roundi(sin(ang) * r))
		if _chebyshev(c, h) < 3 or not world.in_bounds(c) or not m.can_stand(c):
			continue
		if world.plans.has(c) or (world.obj_at(c) != O.NONE and not m.uses_canopy()):
			continue
		return c
	return NO_CELL


## Walk to c or, when c itself is solid (the shelter, a fire), to a spot
## around it. The shelter blocks, so going "to" it found no path and free
## workers stayed wherever they were.
func _go_near(m: Monkey, c: Vector2i) -> bool:
	var fails := 0
	if m.can_stand(c):
		if m.go(c):
			return true
		fails += 1
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if world.in_bounds(n) and m.can_stand(n):
					if m.go(n):
						return true
					# No way to one spot there: the others won't have one either.
					fails += 1
					if fails >= 3:
						return _get_unstuck(m)
	return _get_unstuck(m)


## A worker with no way home: standing on a wall built under it, or boxed in
## by trees (people don't go through trees like monkeys do). It steps off to
## the side that has a way out, or fells a tree next to it (you get the wood).
func _get_unstuck(m: Monkey) -> bool:
	var home := home_of(m)
	# With you (home is you, and you may be across the water): never fell a
	# way through the forest to you, that search is heavy.
	if m.away or m.escort_until > clock.total_minutes:
		return false
	var was := m.cell
	if not m.can_stand(m.cell):
		for n in world.neighbors8(m.cell):
			if m.can_stand(n):
				m.cell = n
				if m.go(home) or _go_ring(m, home):
					return true
				m.cell = was
	if m.uses_canopy():
		return false
	return _cut_way_home(m, home)


## People walk on the ground: a field gate opening onto thick forest leaves
## them with no way home. They find the shortest way and fell the first tree
## in it (one each time they try, about an hour), until the way is open.
func _cut_way_home(m: Monkey, home: Vector2i) -> bool:
	var area := Rect2i(m.cell, Vector2i.ONE).expand(home).grow(10).intersection(Rect2i(1, 1, world.width - 2, world.height - 2))
	if area.size.x * area.size.y > 12000:
		return false
	var dist := {m.cell: 0}
	var prev := {}
	var frontier: Array = [[0, m.cell]]
	var goal := NO_CELL
	while not frontier.is_empty():
		var bi := 0
		for i in frontier.size():
			if frontier[i][0] < frontier[bi][0]:
				bi = i
		var cur: Array = frontier[bi]
		frontier.remove_at(bi)
		var c: Vector2i = cur[1]
		if cur[0] > dist[c]:
			continue
		if _chebyshev(c, home) <= 2 and m.can_stand(c):
			goal = c
			break
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if not area.has_point(n):
				continue
			var step := 1 if m.can_stand(n) else (8 if _fellable(n) else -1)
			if step < 0:
				continue
			var nd: int = cur[0] + step
			if nd < dist.get(n, 1 << 30):
				dist[n] = nd
				prev[n] = c
				frontier.append([nd, n])
	if goal == NO_CELL or goal == m.cell:
		return false
	var way: Array[Vector2i] = []
	var at := goal
	while at != m.cell:
		way.push_front(at)
		at = prev[at]
	for i in way.size():
		if not m.can_stand(way[i]):
			var o := world.obj_at(way[i])
			world.set_obj(way[i], O.NONE)
			if o == O.TREE or o == O.RESIN_TREE or o == O.QUINA_TREE:
				player.add_item("wood", 3)
			_say_once("cutway%d" % clock.day(), "Tu gente no tenía camino a la base entre los árboles y abre una brecha talando (la madera es tuya).")
			return m.go(way[i])
	return m.go(goal)


func _fellable(c: Vector2i) -> bool:
	var o := world.obj_at(c)
	return o == O.TREE or o == O.STUMP or o == O.BUSH or o == O.VINE or o == O.RESIN_TREE or o == O.QUINA_TREE


func _go_ring(m: Monkey, c: Vector2i) -> bool:
	for n in world.neighbors8(c):
		if m.can_stand(n) and m.go(n):
			return true
	return false


## The nearest valid job to home (b), within radius; inside rect r if it has
## area. scan = look over the map around home (gathering) instead of the
## candidate list (plans). Only where you've looked, except for plans.
func _nearest_job(m: Monkey, b: Vector2i, radius: int, r: Rect2i, candidates: Array, scan: bool) -> Vector2i:
	var now_m := clock.total_minutes
	var best := NO_CELL
	var best_d := 1 << 30
	if scan:
		# Every job out there is on some thing (a tree, a rock...): empty
		# ground is skipped, and the search goes out in rings from the base
		# and stops once nothing farther can beat what it found.
		var bounds := Rect2i(0, 0, world.width, world.height)
		if r.has_area():
			var area := r.intersection(bounds)
			for y in range(area.position.y, area.end.y):
				for x in range(area.position.x, area.end.x):
					var c := Vector2i(x, y)
					var d := _job_score(m, c, b, now_m, best_d)
					if d >= 0 and d < best_d:
						best_d = d
						best = c
			return best
		for k in range(0, radius + 1):
			if k * k >= best_d:
				break
			for dy in range(-k, k + 1):
				var edge := absi(dy) == k
				var dx := -k
				while dx <= k:
					var c := b + Vector2i(dx, dy)
					dx = dx + 1 if edge else (dx + 2 * k if dx == -k else k + 1)
					if not bounds.has_point(c):
						continue
					var d := (c - b).length_squared()
					if d > radius * radius:
						continue
					var sc := _job_score(m, c, b, now_m, best_d)
					if sc >= 0 and sc < best_d:
						best_d = sc
						best = c
		return best
	for c: Vector2i in candidates:
		if r.has_area() and not r.has_point(c):
			continue
		var d := _job_score(m, c, b, now_m, best_d, false)
		if d >= 0 and d < best_d:
			best_d = d
			best = c
	return best


## How good a job here is (distance, weighted by stock for miners and
## gatherers); -1 if it isn't one or can't beat best_d.
func _job_score(m: Monkey, c: Vector2i, b: Vector2i, now_m: float, best_d: int, scan := true) -> int:
	if scan and (world.obj_at(c) == O.NONE or fog.state_at(c) == FogOfWar.UNSEEN):
		return -1
	if _reserved.has(c) or _unreachable.get(c, 0.0) > now_m:
		return -1
	var d := (c - b).length_squared()
	if d >= best_d:
		return -1
	var old := m.target
	m.target = c
	var ok := _target_valid(m)
	m.target = old
	if not ok:
		return -1
	if m.task in MULTI:
		# Miners and gatherers go for what you have least of (distance breaks ties).
		var f := 1.0 + float(player.inv.get(_item_at(c), 0)) / STOCK_WEIGHT
		d = int(d * f * f)
	return d


## Which complex suits each gathering job.
const TASK_COMPLEX := {"fruit": "crops", "plants": "crops", "wood": "wood", "fiber": "wood"}


## A job inside a complex of the right type near the base (nearest complex first).
func _job_in_base_complex(m: Monkey, b: Vector2i) -> Vector2i:
	if complexes == null or not TASK_COMPLEX.has(m.task):
		return NO_CELL
	var near := []
	for cx in complexes.all_of(TASK_COMPLEX[m.task]):
		var r: Rect2i = cx["rect"]
		var d := (r.get_center() - b).length_squared()
		if d <= WORK_RADIUS * WORK_RADIUS:
			near.append([d, r])
	near.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for e in near:
		var c := _nearest_job(m, b, WORK_RADIUS, (e[1] as Rect2i).grow(1), [], true)
		if c != NO_CELL:
			return c
	return NO_CELL


## The complex a worker is bound to (Rect2i() if none, or if it was removed).
func complex_rect(m: Monkey) -> Rect2i:
	if m.complex == "" or complexes == null:
		return Rect2i()
	var cx: Dictionary = complexes.named(m.complex)
	# Removed, or changed to a type where that job doesn't belong: free again.
	if cx.is_empty() or not (m.task in COMPLEX_TASKS.get(cx["type"], [])):
		m.complex = ""
		return Rect2i()
	return cx["rect"]


## Jobs that can be given to workers bound to each type of complex.
const COMPLEX_TASKS := {
	"crops": ["fruit", "sow", "plants"],
	"wood": ["wood", "reforest", "fiber"],
	"workshop": ["craft", "research"],
	"capture": ["hunt", "guard"],
	"base": ["fruit", "wood", "fiber", "plants", "stone", "build", "guard", "research", "craft"],
	"primates": ["guard"],
	"beasts": ["guard"],
}


## How many doing a job are bound to a complex (for the jobs window).
func bound_count(task: String, base := NO_CELL, species := "") -> int:
	var n := 0
	for m in tamed_monkeys():
		if m.complex != "" and m.task == task and (base == NO_CELL or base_of(m) == base) and (species == "" or m.species == species):
			n += 1
	return n


func complex_workers(name: String, task: String) -> int:
	var n := 0
	for m in tamed_monkeys():
		if m.complex == name and m.task == task:
			n += 1
	return n


## From the complex menu: one more (or one less) worker who lives in that
## complex and only does that job there. Takes a free adult first, then one
## already doing that job elsewhere.
func assign_complex(name: String, task: String, delta: int) -> bool:
	var cx: Dictionary = complexes.named(name) if complexes != null else {}
	if cx.is_empty():
		return false
	if delta < 0:
		for m in tamed_monkeys():
			if m.complex == name and m.task == task:
				m.complex = ""
				m.task = ""
				_reserved.erase(m.target)
				m.target = NO_CELL
				m.state = S.IDLE
				m.path.clear()
				m.wait = 0.0
				return true
		return false
	if task == "hunt" and not research.has("spear"):
		said.emit("Tus cazadores necesitan lanzas: investiga Lanza.")
		return false
	var c: Vector2i = (cx["rect"] as Rect2i).get_center()
	var pick: Monkey = null
	var pick_d := 1 << 30
	for pass_n in 2:
		for m in tamed_monkeys():
			if not m.is_adult() or not m.can_do(task) or m.complex != "" or m.state == S.CAPTIVE or m.sick:
				continue
			var free := m.task == "" or m.helping
			if (pass_n == 0 and not free) or (pass_n == 1 and m.task != task):
				continue
			var d := (m.cell - c).length_squared()
			if d < pick_d:
				pick_d = d
				pick = m
		if pick != null:
			break
	if pick == null:
		said.emit("No hay nadie libre que sepa hacer eso. Quita a alguien de otro trabajo (Trabajos) o espera a que crezcan.")
		return false
	if pick.helping:
		_stop_helping(pick)
	_reserved.erase(pick.target)
	pick.target = NO_CELL
	pick.complex = name
	pick.task = task
	pick.helping = false
	pick.wait = 0.0
	pick.path.clear()
	if pick.carry > 0:
		_go_base(pick)
	else:
		pick.state = S.IDLE
		_next_job(pick)
	return true


## Some plan that can be worked now with what's in stock (cheap: stops at
## the first; checked at most every 30 game minutes).
var _works_at := -1e9
var _works_cache := false
func _works_waiting() -> bool:
	if world.plans.is_empty():
		return false
	if clock.total_minutes - _works_at < 30.0:
		return _works_cache
	_works_at = clock.total_minutes
	_works_cache = false
	var now_m := clock.total_minutes
	for c: Vector2i in world.plans.keys():
		if _reserved.has(c) or _unreachable.get(c, 0.0) > now_m:
			continue
		if player.plan_workable(c) and player.can_pay(player.plan_cost(c)):
			_works_cache = true
			break
	return _works_cache


func _stop_helping(m: Monkey) -> void:
	m.helping = false
	m.task = ""
	_reserved.erase(m.target)
	m.target = NO_CELL
	m.work_left = 0.0
	if m.carry > 0:
		_go_base(m)
	else:
		m.state = S.IDLE
		m.wait = 0.0
		m.path.clear()


## Why the plans aren't moving: missing material, can't get there, or
## nobody assigned. Pass a rect to look only at the plans inside it.
func plans_report(r := Rect2i()) -> String:
	var total := 0
	var ready := 0
	var blocked := 0
	var cut_off := 0
	var missing := {}
	var now_m := clock.total_minutes
	for c: Vector2i in world.plans.keys():
		if r.has_area() and not r.grow(1).has_point(c):
			continue
		total += 1
		if not player.plan_workable(c):
			blocked += 1
			continue
		var cost: Dictionary = player.plan_cost(c)
		if not player.can_pay(cost):
			for k in cost.keys():
				missing[k] = missing.get(k, 0) + int(cost[k])
			continue
		if _unreachable.get(c, 0.0) > now_m:
			cut_off += 1
			continue
		ready += 1
	if total == 0:
		return "no hay nada pendiente."
	var parts: Array[String] = ["%d casillas pendientes" % total]
	if not missing.is_empty():
		var need: Array[String] = []
		for k in missing.keys():
			need.append("%d de %s (tienes %d)" % [missing[k], Items.label(k).to_lower(), player.inv.get(k, 0)])
		parts.append("falta material: " + ", ".join(need))
	if cut_off > 0:
		parts.append("%d donde no pueden llegar (agua, muros o selva cerrada; lo reintentan en unas horas)" % cut_off)
	if blocked > 0:
		parts.append("%d donde ya no se puede construir (algo quedó encima)" % blocked)
	if ready > 0:
		var builders := task_count("build")
		parts.append("%d listas para trabajar; constructores: %d%s" % [ready, builders,
			" (asigna gente a Construir)" if builders == 0 else ""])
	return "; ".join(parts) + "."


func _go_base(m: Monkey) -> bool:
	if m.away or (in_tower_lands(m.cell) and m.distance_to_cell(home_of(m)) > WORK_RADIUS):
		# Working with you (or where you left it): what it gathers goes
		# straight to your stock, no walking back and forth.
		_deposit(m)
		m.state = S.IDLE
		m.wait = 0.0
		m.path.clear()
		return true
	var b := home_of(m)
	m.state = S.RETURN
	if _chebyshev(m.cell, b) <= 1:
		m.path.clear()
		return true
	if m.can_stand(b) and m.go(b):
		return true
	for n in world.neighbors8(b):
		if m.can_stand(n) and m.go(n):
			return true
	if _get_unstuck(m):
		m.state = S.RETURN
		return true
	return false


func _deposit(m: Monkey) -> void:
	if m.carry > 0 and m.carry_kind != "":
		player.add_item(m.carry_kind, m.carry)
	m.carry = 0


func _player_near(c: Vector2i) -> bool:
	return _chebyshev(player.cell, c) <= PLAYER_SCARE_RADIUS


func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func _climbable_near(c: Vector2i, fallback: Vector2i) -> Vector2i:
	c = Vector2i(clampi(c.x, 1, world.width - 2), clampi(c.y, 1, world.height - 2))
	for r in 6:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if world.is_climbable(n):
					return n
	return fallback


func _say_once(key: String, text: String) -> void:
	if not _said_once.has(key):
		_said_once[key] = true
		said.emit(text)


func _on_monkey_moved(m: Monkey) -> void:
	if m.tamed:
		vision_dirty = true


func _on_object_changed(c: Vector2i, o: int) -> void:
	if o == O.TRAP:
		traps[c] = {"first_arrival": -1.0, "troop": -1}
	elif traps.has(c):
		traps.erase(c)
		# The trap is gone (burned, eaten): whoever was in it or coming to it
		# goes back to the forest.
		var freed := 0
		for m in monkeys:
			if m.trap == c and (m.state == S.CAPTIVE or m.state == S.TO_BAIT or m.state == S.AT_BAIT):
				if m.state == S.CAPTIVE:
					freed += 1
					_rejoin_troop(m, c)
				else:
					_back_to_wild(m)
		for tid in troops.keys():
			if troops[tid]["lured"] == c:
				troops[tid]["lured"] = NO_CELL
		if freed > 0:
			said.emit("Tu trampa se destruyó: %d cautivos escaparon a la selva." % freed)
