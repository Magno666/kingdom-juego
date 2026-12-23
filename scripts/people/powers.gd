class_name Powers
extends RefCounted
## The great powers live their own lives: peoples grow, rivals wage war and
## take each other's settlements, kingdoms swallow small peoples, and the
## strong send emissaries to demand tribute from you. You only hear about
## what happens far away if you know someone there.

## Rivalries that can turn into war (both directions).
const RIVALS := [
	["jinetes", "dorados"], ["jaguar", "dardos"], ["dorados", "piedra"], ["jaguar", "agua"],
	["falso_dios", "ceniza"], ["falso_dios", "oasis"], ["falso_dios", "jinetes"],
	["humo", "islas"], ["humo", "agua"], ["humo", "dorados"], ["islas", "agua"],
]
## Wars at the start of the game.
const START_WARS := [["jinetes", "dorados"], ["jaguar", "dardos"]]
## Kingdoms that conquer small peoples nearby.
const CONQUERORS := ["dorados", "jaguar", "falso_dios", "humo"]
## The Children of Smoke cross the sea when you reach the steam age (or by this day).
const SMOKE_DAY := 300
const SMOKE := "humo"
const CONQUER_RANGE := 150.0
const BATTLE_CHANCE := 0.25
const WAR_START_CHANCE := 0.02
const WAR_END_CHANCE := 0.03
const CONQUEST_CHANCE := 0.08
const TAKE_BELOW := 4
const GROWTH := 0.01
const MAX_GROWTH := 1.5
## What each power demands from you, and how often.
const DEMANDS := {
	"dorados": {"hide": 3, "meat": 3},
	"jaguar": {"meat": 5},
	"jinetes": {"meat": 4, "hide": 2},
	"falso_dios": {"meat": 8, "iron": 2},
	"humo": {"iron": 4, "gunpowder": 2},
}
## The False God: he grows every day and his reach with him.
const GOD := "falso_dios"
const GOD_CONQUEST_CHANCE := 0.15
const GOD_GROWTH := 2.5
const GOD_RANGE_START := 160.0
const GOD_RANGE_PER_DAY := 2.0
const RUMOR_DAY := 12
const SCOUT_DAY := 40
const REFUGEE_CHANCE := 0.4
const EMISSARY_EVERY_DAYS := 12.0
const EMISSARY_FIRST_DAY := 15
const EMISSARY_PATIENCE := 2880.0
const ANGRY_DAYS := 10.0
## An offended people sends one war party at a time, every few days.
const WAR_PARTY_EVERY_DAYS := 3.0

var t: Tribes
var wars: Array = []
var next_emissary := {}
var angry_until := {}
var next_party := {}
## What you know about the False God: 0 nothing, 1 rumors, 2 refugees, 3 his
## scouts found you.
var god_stage := 0
var smoke_arrived := false


func _init(tribes: Tribes) -> void:
	t = tribes


func start() -> void:
	wars = START_WARS.duplicate(true)


func save_state() -> Dictionary:
	return {"wars": wars, "next_emissary": next_emissary, "angry_until": angry_until, "god_stage": god_stage,
		"next_party": next_party, "smoke": smoke_arrived}


func load_state(d: Dictionary) -> void:
	wars = d.get("wars", [])
	next_emissary = d.get("next_emissary", {})
	angry_until = d.get("angry_until", {})
	god_stage = d.get("god_stage", 0)
	next_party = d.get("next_party", {})
	smoke_arrived = d.get("smoke", false)


func at_war(a: String, b: String) -> bool:
	for w in wars:
		if (w[0] == a and w[1] == b) or (w[0] == b and w[1] == a):
			return true
	return false


## A people is still furious because you refused or killed their emissary.
func is_angry(key: String) -> bool:
	return angry_until.get(key, 0.0) > t.clock.total_minutes


## May this offended people send a war party now? (one at a time)
func war_party_ready(key: String) -> bool:
	if t.diplomacy.is_ally(key):
		return false
	return t.clock.total_minutes >= next_party.get(key, 0.0)


func war_party_sent(key: String) -> void:
	next_party[key] = t.clock.total_minutes + WAR_PARTY_EVERY_DAYS * 1440.0


## Villages of a people that are still free (not yours).
func free_villages(key: String) -> Array[int]:
	var out: Array[int] = []
	for i in t.villages.size():
		if t.villages[i].get("people", "selva") == key and not _yours(i):
			out.append(i)
	return out


func daily() -> void:
	_grow()
	_diplomacy()
	for w in wars.duplicate():
		if t.rng.randf() < BATTLE_CHANCE:
			_battle(w[0], w[1])
	for key in CONQUERORS:
		if t.rng.randf() < (GOD_CONQUEST_CHANCE if key == GOD else CONQUEST_CHANCE):
			_conquest(key)
	_god()
	_smoke()
	_emissaries()


## The empire from across the sea: steamships, rifles, steel cannons... and
## a sickness nobody here has seen.
func _smoke() -> void:
	if smoke_arrived or not (t.research.has("steam_engine") or t.clock.day() >= SMOKE_DAY):
		return
	smoke_arrived = true
	var ports := t.spawn_coast(SMOKE)
	for i in ports:
		t.villages[i]["status"] = Tribes.CONTACT
	t.said.emit("Humo negro en el mar del este: barcos de hierro sin velas. Los Hijos del Humo desembarcan y levantan %d fuertes en la costa. Tienen vapor, fusiles y cañones de acero." % ports.size())
	if t.plagues != null:
		t.plagues.start_fever()
		t.said.emit("Con ellos llegó una fiebre que nadie conocía.")


## How you come to know the False God: rumors, then refugees, then his scouts.
func _god() -> void:
	var day := t.clock.day()
	if god_stage == 0 and day >= RUMOR_DAY and _known_villages() >= 2:
		god_stage = 1
		t.said.emit("Rumores: muy lejos al suroeste, más allá de la Tierra de la Piedra Negra, hay un dios que manda a las bestias.")
	if god_stage == 2 and not free_villages(GOD).is_empty() and (day >= SCOUT_DAY or free_villages(GOD).size() >= 12):
		god_stage = 3
		var base := t.colony.base_cell()
		var pe := t._new_person(t._walkable_near(base + Vector2i(-16, 14)), free_villages(GOD)[0], Person.Role.SCOUT)
		pe.target = t._walkable_near(base + Vector2i(-7, 6))
		pe.state = Person.State.SCOUT
		pe.timer = 180.0
		pe.go(pe.target)
		t.fauna.war_beast(t._walkable_near(pe.cell + Vector2i(1, 1)), pe).state = Animal.State.WANDER
		t.said.emit("Un hombre con la cara pintada de rojo vigila tu campamento desde lejos. Un jaguar camina a su lado como un perro.")


## The False God's reach has grown to this point.
func _god_reaches(c: Vector2i) -> bool:
	for i in free_villages(GOD):
		if Vector2(t.villages[i]["center"]).distance_to(Vector2(c)) <= _conquest_range(GOD):
			return true
	return false


func _conquest_range(key: String) -> float:
	if key == GOD:
		return GOD_RANGE_START + t.clock.day() * GOD_RANGE_PER_DAY
	return CONQUER_RANGE


func _known_villages() -> int:
	var n := 0
	for v in t.villages:
		if v["status"] != Tribes.UNKNOWN:
			n += 1
	return n


# --- growth and wars --------------------------------------------------------

func _grow() -> void:
	for i in t.villages.size():
		var vd: Dictionary = t.villages[i]
		var god: bool = vd.get("people", "") == GOD
		if not vd.has("max_pop"):
			vd["max_pop"] = int(vd["population"] * (GOD_GROWTH if god else MAX_GROWTH))
		# Fed by your Edict of the Cradle: they grow three times faster, past
		# what the land alone would give them.
		var fed: bool = vd.get("cradle_until", 0.0) > t.clock.total_minutes
		var top: int = int(vd["max_pop"] * (1.5 if fed else 1.0))
		if vd["population"] < top and vd["population"] > 0:
			if fed:
				vd["population"] += maxi(1, int(vd["population"] * GROWTH * 3.0))
			else:
				vd["population"] += maxi(1, int(vd["population"] * GROWTH)) if t.rng.randf() < 0.5 else 0
		# The False God breeds beasts and drills everyone: his warriors recover fast.
		var cap: int = vd["population"] / (2 if god else 3)
		if vd["warriors"] < cap:
			vd["warriors"] = mini(cap, vd["warriors"] + (3 if god else 1))


func _diplomacy() -> void:
	for w in wars.duplicate():
		if t.rng.randf() < WAR_END_CHANCE:
			wars.erase(w)
			_news([w[0], w[1]], "Noticias: %s y %s hicieron la paz." % [_n(w[0]), _n(w[1])])
	for r in RIVALS:
		if not at_war(r[0], r[1]) and t.rng.randf() < WAR_START_CHANCE \
				and not free_villages(r[0]).is_empty() and not free_villages(r[1]).is_empty():
			wars.append([r[0], r[1]])
			_news([r[0], r[1]], "Noticias: ¡%s le declaran la guerra a %s!" % [_n(r[0]), _n(r[1])])


## The closest pair of free villages of two peoples fights.
func _battle(a: String, b: String) -> void:
	var va := free_villages(a)
	var vb := free_villages(b)
	if va.is_empty() or vb.is_empty():
		wars.erase([a, b])
		return
	var best := [-1, -1]
	var best_d := INF
	for i in va:
		for j in vb:
			var d := Vector2(t.villages[i]["center"]).distance_to(Vector2(t.villages[j]["center"]))
			if d < best_d:
				best_d = d
				best = [i, j]
	if t.rng.randf() < 0.5:
		best.reverse()
	fight(best[0], best[1])


## Kingdoms swallow the small free peoples near them.
func _conquest(key: String) -> void:
	var mine := free_villages(key)
	if mine.is_empty():
		return
	var target := -1
	var from := -1
	var best_d := _conquest_range(key)
	for j in t.villages.size():
		var vd: Dictionary = t.villages[j]
		if _yours(j) or vd.get("people", "") == key:
			continue
		# Kingdoms take small peoples; the False God takes anyone.
		if key != GOD and not t.people_of(j).get("minor", false):
			continue
		for i in mine:
			var d := Vector2(t.villages[i]["center"]).distance_to(Vector2(vd["center"]))
			if d < best_d:
				best_d = d
				target = j
				from = i
	if target >= 0:
		fight(from, target)


## Village i attacks village j. Losses on both sides; if the defenders are
## crushed (and it isn't a capital city), the attacker takes the settlement.
func fight(i: int, j: int) -> void:
	var a: Dictionary = t.villages[i]
	var d: Dictionary = t.villages[j]
	# What they know counts: bronze beats stone, gunpowder beats everything.
	var sa := float(a["warriors"]) * float(t.people_of(i)["courage"]) * t.knowledge.power(a.get("people", "selva")) * t.rng.randf_range(0.6, 1.4)
	var sd := float(d["warriors"]) * float(t.people_of(j)["courage"]) * t.knowledge.power(d.get("people", "selva")) * t.rng.randf_range(0.6, 1.4) * 1.2
	var win := sa > sd
	var loser: Dictionary = d if win else a
	var winner: Dictionary = a if win else d
	var lost := maxi(1, int(loser["warriors"] * t.rng.randf_range(0.25, 0.45)))
	var lost_w := maxi(0, int(winner["warriors"] * t.rng.randf_range(0.05, 0.15)))
	loser["warriors"] = maxi(0, loser["warriors"] - lost)
	loser["population"] = maxi(0, loser["population"] - lost)
	winner["warriors"] = maxi(0, winner["warriors"] - lost_w)
	winner["population"] = maxi(0, winner["population"] - lost_w)
	var ka: String = a.get("people", "selva")
	var kd: String = d.get("people", "selva")
	if not win:
		_news([ka, kd], "Noticias: %s atacaron %s y fueron rechazados (%d muertos)." % [_n(ka), d["name"], lost])
		return
	if (d["warriors"] < TAKE_BELOW or sa > sd * 3.0) and d.get("size", "aldea") != "ciudad":
		take(j, ka)
		if ka == GOD:
			_god_took(j, kd)
		else:
			_news([ka, kd], "Noticias: %s tomaron %s. Ahora es suya." % [_n(ka), d["name"]])
	else:
		_news([ka, kd], "Noticias: %s arrasaron los campos de %s (%d muertos)." % [_n(ka), d["name"], lost])


## A settlement changes hands: its people now belong to the conqueror.
func take(j: int, key: String) -> void:
	var vd: Dictionary = t.villages[j]
	if not vd.has("origin"):
		vd["origin"] = vd.get("people", "selva")
	vd["people"] = key
	vd["warriors"] = maxi(vd["warriors"], 5)
	vd["max_pop"] = int(vd["population"] * (GOD_GROWTH if key == GOD else MAX_GROWTH))
	var pd := t.people_of(j)
	for pe in t.people:
		if pe.village == j:
			pe.set_colors(pd["skin"], pd["paint"])


## When the False God takes a settlement, some flee... and some reach you.
func _god_took(j: int, from_key: String) -> void:
	var vd: Dictionary = t.villages[j]
	vd["beasts"] = true
	if god_stage >= 1:
		_news([from_key, GOD], "Noticias: las bestias del Falso Dios arrasaron %s." % vd["name"])
	if god_stage >= 1 and t.rng.randf() < REFUGEE_CHANCE:
		var n := t.rng.randi_range(2, 5)
		vd["population"] = maxi(0, vd["population"] - n)
		god_stage = maxi(god_stage, 2)
		t.refugees_arrived.emit(n, vd["name"])


## You decide whether refugees stay: they become your people.
func accept_refugees(n: int) -> void:
	t.colony.add_humans(n, t._walkable_near(t.colony.base_cell()), -1)
	t.said.emit("%d refugiados se quedan contigo. Cuentan que el Falso Dios es un hombre como tú, que llegó solo, y ahora las bestias le obedecen." % n)


# --- emissaries --------------------------------------------------------------

func _emissaries() -> void:
	var day := t.clock.day()
	if day < EMISSARY_FIRST_DAY or not pending().is_empty():
		return
	for key in DEMANDS.keys():
		if day < next_emissary.get(key, 0.0) or is_angry(key) or t.diplomacy.pacts.has(key):
			continue
		var met := -1
		var warriors := 0
		var love := 0.0
		var free := free_villages(key)
		for i in free:
			warriors += t.villages[i]["warriors"]
			love += t.villages[i]["attitude"]
			# The False God only sends for you once his scouts found you.
			if (key != GOD and t.villages[i]["status"] != Tribes.UNKNOWN) or (key == GOD and god_stage >= 3):
				met = i
		if met < 0 or free.is_empty():
			continue
		# The strong ask; the weak or the friendly don't.
		if warriors < t.intimidation() * 2 or love / free.size() > 40.0:
			continue
		next_emissary[key] = day + EMISSARY_EVERY_DAYS
		send_emissary(met)
		return


func send_emissary(v: int) -> Person:
	var base := t.colony.base_cell()
	var dir := Vector2(t.villages[v]["center"] - base).normalized()
	var pe := t._new_person(t._walkable_near(base + Vector2i((dir * 18.0).round())), v, Person.Role.EMISSARY)
	pe.state = Person.State.ENVOY
	pe.timer = EMISSARY_PATIENCE
	pe.speed = 1.0
	t.said.emit("Un emisario de %s se acerca con un estandarte. Quiere hablar contigo." % _n(t.villages[v]["people"]))
	return pe


## The emissary waiting for your answer, or null.
func pending() -> Array:
	for pe in t.people:
		if pe.role == Person.Role.EMISSARY and not pe.is_dead():
			return [pe]
	return []


func demand_of(pe: Person) -> Dictionary:
	return DEMANDS.get(t.villages[pe.village]["people"], {"meat": 3})


func can_pay(pe: Person) -> bool:
	var dem := demand_of(pe)
	for item in dem.keys():
		if t.player.inv.get(item, 0) < dem[item]:
			return false
	return true


## You pay: they leave pleased and won't bother you for a while.
func pay(pe: Person) -> void:
	if not can_pay(pe):
		return
	var dem := demand_of(pe)
	for item in dem.keys():
		t.player.inv[item] -= dem[item]
	var key: String = t.villages[pe.village]["people"]
	for i in free_villages(key):
		t.villages[i]["attitude"] = minf(100.0, t.villages[i]["attitude"] + 10.0)
		t._remember(i, "tributo")
	t.said.emit("Pagas. El emisario de %s se inclina apenas y se va." % _n(key))
	t._despawn(pe)


## You refuse: their whole people is offended and will come for you.
func refuse(pe: Person) -> void:
	var key: String = t.villages[pe.village]["people"]
	_offend(key, 25.0, "negativa")
	t.said.emit("El emisario de %s escupe al suelo: «Lo lamentarás». Sus guerreros vendrán." % _n(key))
	t._despawn(pe)


## Killing an emissary: an outrage for that people.
func emissary_killed(pe: Person) -> void:
	_offend(t.villages[pe.village]["people"], 45.0, "emisario muerto")


func _offend(key: String, by: float, what: String) -> void:
	angry_until[key] = t.clock.total_minutes + ANGRY_DAYS * 1440.0
	for i in free_villages(key):
		t.villages[i]["attitude"] = maxf(-100.0, t.villages[i]["attitude"] - by)
		t.villages[i]["next_raid"] = 0.0
		t._remember(i, what)


## Called every tick for an emissary: walks to you and waits.
func envoy_step(pe: Person, minutes: float) -> void:
	pe.timer -= minutes
	if pe.timer <= 0.0:
		t.said.emit("El emisario se cansa de esperar tu respuesta y se va. Lo tomarán como un no.")
		refuse(pe)
		return
	if pe.distance_to_cell(t.player.cell) > 2:
		if pe.path.is_empty() and t.clock.total_minutes >= pe.next_try:
			if not pe.go(t._walkable_near(t.player.cell)):
				# No way on foot to where you are: asking around, it finds you
				# anyway (no searching the whole map every hour).
				var c: Vector2i = t._walkable_near(t.player.cell + Vector2i(2, 0))
				pe.cell = c
				pe.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
				pe.path.clear()
	elif not pe.target.x == -2:
		pe.target = Vector2i(-2, -2)
		pe.path.clear()
		t.emissary_arrived.emit(pe)


# --- helpers ----------------------------------------------------------------

func _yours(i: int) -> bool:
	return t.is_yours(i) or t.villages[i]["status"] == Tribes.DESTROYED


func _n(key: String) -> String:
	return t._people_def(key)["name"]


## News reach you only if you know someone of those peoples.
func _news(keys: Array, text: String) -> void:
	for i in t.villages.size():
		if t.villages[i].get("people", "") in keys and t.villages[i]["status"] != Tribes.UNKNOWN:
			t.said.emit(text)
			return
