class_name Diplomacy
extends RefCounted
## Treaties with whole peoples (docs/MECANICAS.md §10-11): trade pacts,
## alliances, peace, spies. Deals are kept or broken: breaking one lowers
## you with everyone who hears of it. Allies can turn on you.

const TRADE := "comercio"
const ALLIANCE := "alianza"
## Average attitude a people needs to accept.
const TRADE_MIN := 10.0
const ALLIANCE_MIN := 40.0
## A trade partner sends one of its goods every so many days.
const TRADE_EVERY_DAYS := 2
## Breaking a deal: that people, and everyone else who hears of it.
const BREAK_THEM := 35.0
const BREAK_OTHERS := 8.0
## An ally fights next to you against its enemies with this share of its warriors.
const ALLY_HELP := 0.3
## Daily chance an unhappy (or bribed) ally turns on you.
const BETRAY_CHANCE := 0.04
const BETRAY_BELOW := 20.0
## Being allied with someone's enemy sours them a little every day.
const ENEMY_OF_ALLY := 0.5
## A people that loves you offers an alliance now and then.
const OFFER_CHANCE := 0.05
const OFFER_MIN := 30.0
## Spies: days away, chance of being caught (more if they hate you).
const SPY_DAYS := 3
const SPY_CAUGHT := 0.15
const SPY_CAUGHT_MONKEY := 0.05
## What a human spy steals from a people that knows more (research minutes).
const SPY_STEAL_MINUTES := 240.0
const PEACE_PRICE := {"meat": 5, "hide": 2}

var t: Tribes
## people key -> TRADE or ALLIANCE
var pacts := {}
## people key -> day they offered you an alliance
var offers := {}
## Spies away: [{key, back_day, kind, monkey: Dictionary}]
var spies: Array = []
## people key -> last spy report (lines) and its day
var reports := {}


func _init(tribes: Tribes) -> void:
	t = tribes


func save_state() -> Dictionary:
	return {"pacts": pacts, "offers": offers, "spies": spies, "reports": reports}


func load_state(d: Dictionary) -> void:
	pacts = d.get("pacts", {})
	offers = d.get("offers", {})
	spies = d.get("spies", [])
	reports = d.get("reports", {})


func pact(key: String) -> String:
	return pacts.get(key, "")


func is_ally(key: String) -> bool:
	return pacts.get(key, "") == ALLIANCE


## Allies and trade partners learn from you (and you from them).
func shares_with(key: String) -> bool:
	return pacts.has(key)


func attitude(key: String) -> float:
	var free := t.powers.free_villages(key)
	if free.is_empty():
		return 0.0
	var s := 0.0
	for i in free:
		s += float(t.villages[i]["attitude"])
	return s / free.size()


func known(key: String) -> bool:
	for vd in t.villages:
		if vd.get("people", "") == key and vd["status"] != Tribes.UNKNOWN:
			return true
	return false


# --- your actions -------------------------------------------------------------

func can_trade(key: String) -> String:
	if pacts.has(key):
		return "ya tienes un pacto"
	if t.powers.is_angry(key):
		return "están ofendidos contigo"
	if attitude(key) < TRADE_MIN:
		return "no te tienen confianza (necesitas actitud %d)" % int(TRADE_MIN)
	return ""


func can_ally(key: String) -> String:
	if is_ally(key):
		return "ya son tus aliados"
	if key == Powers.GOD:
		return "el Falso Dios no tiene aliados, solo esclavos"
	if t.powers.is_angry(key):
		return "están ofendidos contigo"
	var need := ALLIANCE_MIN - (15.0 if offers.has(key) else 0.0)
	if attitude(key) < need:
		return "no te quieren lo bastante (necesitas actitud %d)" % int(need)
	return ""


func make_trade(key: String) -> void:
	if can_trade(key) != "":
		return
	pacts[key] = TRADE
	t.said.emit("Pacto de comercio con %s: te mandarán de lo suyo y aprenderán de ti (y tú de ellos)." % _n(key))


func make_alliance(key: String) -> void:
	if can_ally(key) != "":
		return
	pacts[key] = ALLIANCE
	offers.erase(key)
	for i in t.powers.free_villages(key):
		t.villages[i]["attitude"] = minf(100.0, t.villages[i]["attitude"] + 10.0)
	var enemies := _enemies_of(key)
	t.said.emit("¡Alianza con %s! No te atacarán, pelearán contigo contra sus enemigos%s y compartirán lo que saben." % [_n(key),
		" (%s)" % ", ".join(enemies.map(func(e: String) -> String: return _n(e))) if not enemies.is_empty() else ""])
	if not enemies.is_empty():
		t.said.emit("Sus enemigos ya lo saben: ahora te ven con malos ojos.")


## You break a deal: they hate it, and everyone who hears trusts you less.
func break_pact(key: String) -> void:
	if not pacts.has(key):
		return
	var was: String = pacts[key]
	pacts.erase(key)
	for i in t.powers.free_villages(key):
		t.villages[i]["attitude"] = maxf(-100.0, t.villages[i]["attitude"] - BREAK_THEM)
		t._remember(i, "traición")
	for other in t.knowledge.living_peoples():
		if other != key and known(other):
			for i in t.powers.free_villages(other):
				t.villages[i]["attitude"] = maxf(-100.0, t.villages[i]["attitude"] - BREAK_OTHERS)
	t.said.emit("Rompes %s con %s. Se corre la voz: tu palabra vale menos para todos." % ["la alianza" if was == ALLIANCE else "el pacto de comercio", _n(key)])


## Pay for peace with an offended people.
func can_buy_peace(key: String) -> bool:
	if not t.powers.is_angry(key):
		return false
	for item in PEACE_PRICE.keys():
		if t.player.inv.get(item, 0) < PEACE_PRICE[item]:
			return false
	return true


func buy_peace(key: String) -> void:
	if not can_buy_peace(key):
		return
	for item in PEACE_PRICE.keys():
		t.player.inv[item] -= PEACE_PRICE[item]
	t.powers.angry_until.erase(key)
	for i in t.powers.free_villages(key):
		t.villages[i]["attitude"] = minf(100.0, t.villages[i]["attitude"] + 15.0)
		t.villages[i]["next_raid"] = t.clock.total_minutes + 4.0 * 1440.0
	t.said.emit("%s acepta tu pago. Hay paz... por ahora." % _n(key))


## Someone who can go spying: a free adult person, or a small monkey.
func spy_candidate(kind: String) -> Monkey:
	for m in t.colony.tamed_monkeys():
		if m.is_adult() and not Monkey.is_breeding(m.task) and m.state != Monkey.State.CAPTIVE \
				and ((kind == "human" and m.is_human()) or (kind == "small" and m.species == "small")):
			if m.task == "" or kind == "small":
				return m
	return null


## Send a spy: a person brings a full report (and may steal what they know);
## a monkey only brings signs ("many", "danger"), but is rarely caught.
func send_spy(key: String, kind: String) -> bool:
	var m := spy_candidate(kind)
	if m == null:
		t.said.emit("No tienes %s libre para mandar a espiar." % ("una persona sin tarea" if kind == "human" else "un mono"))
		return false
	var md := m.to_dict()
	t.colony._kill(m, "")
	spies.append({"key": key, "back": t.clock.day() + SPY_DAYS, "kind": kind, "monkey": md})
	t.said.emit("Tu %s sale hacia la tierra de %s. Volverá en %d días... si no lo atrapan." % [
		"espía" if kind == "human" else "mono espía", _n(key), SPY_DAYS])
	return true


func spies_to(key: String) -> int:
	return spies.filter(func(s: Dictionary) -> bool: return s["key"] == key).size()


# --- daily ----------------------------------------------------------------------

func daily() -> void:
	var day := t.clock.day()
	for key in pacts.keys():
		if t.powers.free_villages(key).is_empty():
			pacts.erase(key)
			continue
		# Trade: goods come by caravan; both sides warm up.
		if day % TRADE_EVERY_DAYS == 0:
			var goods: Array = t._people_def(key).get("tribute", {}).keys()
			if not goods.is_empty():
				var item: String = goods[t.rng.randi() % goods.size()]
				t.player.add_item(item, 1)
				t.said.emit("Llega una caravana de %s: 1 %s." % [_n(key), Items.label(item).to_lower()])
		for i in t.powers.free_villages(key):
			t.villages[i]["attitude"] = minf(100.0, t.villages[i]["attitude"] + 0.3)
		if is_ally(key):
			# Their enemies see you with them.
			for e in _enemies_of(key):
				for i in t.powers.free_villages(e):
					t.villages[i]["attitude"] = maxf(-100.0, t.villages[i]["attitude"] - ENEMY_OF_ALLY)
			_maybe_betray(key)
	_offers(day)
	_spies_back(day)


## An ally that stopped liking you, or that fears the False God more than
## it trusts you, turns on you.
func _maybe_betray(key: String) -> void:
	var unhappy := attitude(key) < BETRAY_BELOW
	var god_fear := t.powers.god_stage >= 3 and _near_god(key) and t.conquest.your_strength() < _warriors(Powers.GOD) / 4
	if not (unhappy or god_fear) or t.rng.randf() >= BETRAY_CHANCE:
		return
	pacts.erase(key)
	for i in t.powers.free_villages(key):
		t.villages[i]["attitude"] = maxf(-100.0, t.villages[i]["attitude"] - 30.0)
	t.powers._offend(key, 10.0, "traición")
	t.said.emit("¡Traición! %s rompieron la alianza%s. Sus guerreros vendrán." % [_n(key),
		": el Falso Dios les dio más miedo que tú" if god_fear else ""])


func _offers(day: int) -> void:
	for key in t.knowledge.living_peoples():
		if pacts.has(key) or offers.has(key) or key == Powers.GOD or not known(key) or t.powers.is_angry(key):
			continue
		if attitude(key) >= OFFER_MIN and t.rng.randf() < OFFER_CHANCE:
			offers[key] = day
			t.said.emit("Un mensajero de %s: te ofrecen una alianza. Visita una de sus aldeas para aceptarla." % _n(key))


func _spies_back(day: int) -> void:
	for s in spies.duplicate():
		if day < int(s["back"]):
			continue
		spies.erase(s)
		var key: String = s["key"]
		var human: bool = s["kind"] == "human"
		var caught := (SPY_CAUGHT if human else SPY_CAUGHT_MONKEY) + maxf(0.0, -attitude(key)) / 400.0
		if t.rng.randf() < caught:
			for i in t.powers.free_villages(key):
				t.villages[i]["attitude"] = maxf(-100.0, t.villages[i]["attitude"] - 15.0)
			t.said.emit("Tu %s no volvió: %s lo atraparon. Ahora desconfían de ti." % ["espía" if human else "mono espía", _n(key)])
			continue
		var c := t._walkable_near(t.colony.base_cell())
		var m := t.colony._new_monkey(c, s["monkey"].get("species", "small"))
		m.from_dict(s["monkey"])
		m.cell = c
		m.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
		m.path.clear()
		m.state = Monkey.State.IDLE
		m.task = ""
		t.colony.vision_dirty = true
		var lines := report(key, human)
		reports[key] = {"day": day, "lines": lines}
		t.said.emit("Volvió tu %s de la tierra de %s. %s" % ["espía" if human else "mono espía", _n(key), lines[0]])
		if human and t.knowledge.age_of(key) > t.knowledge.your_age() and t.research.current != "":
			t.research.add_progress(t.research.current, SPY_STEAL_MINUTES)
			t.said.emit("Además vio cómo trabajan: avanzas en %s." % t.research.tech_name(t.research.current))


## What a spy saw. A monkey only brings signs.
func report(key: String, human: bool) -> Array[String]:
	var out: Array[String] = []
	var w := _warriors(key)
	if not human:
		out.append("Por cómo chilla: %s." % ("muchísimos guerreros, peligro" if w > 150 else ("muchos guerreros" if w > 50 else "pocos guerreros")))
		return out
	out.append("Son %d guerreros en %d asentamientos." % [w, t.powers.free_villages(key).size()])
	out.append(t.knowledge.describe(key))
	var wars: Array[String] = []
	for wr in t.powers.wars:
		if key in wr:
			wars.append(_n(wr[1] if wr[0] == key else wr[0]))
	out.append("En guerra con: %s." % (", ".join(wars) if not wars.is_empty() else "nadie"))
	var plans := "Planean atacarte." if t.powers.is_angry(key) or attitude(key) <= Tribes.RAID_ATTITUDE else "No planean atacarte por ahora."
	if is_ally(key) and attitude(key) < BETRAY_BELOW + 10.0:
		plans = "Hablan de romper la alianza contigo."
	out.append(plans)
	return out


# --- help in battle -----------------------------------------------------------

## Warriors your allies bring against a settlement of their enemies.
func help_against(v: int) -> int:
	var target: String = t.villages[v].get("people", "")
	var s := 0.0
	for key in pacts.keys():
		if is_ally(key) and (t.powers.at_war(key, target) or target == Powers.GOD):
			s += _warriors(key) * ALLY_HELP * t.knowledge.power(key)
	return int(s)


func _warriors(key: String) -> int:
	var n := 0
	for i in t.powers.free_villages(key):
		n += int(t.villages[i]["warriors"])
	return n


func _enemies_of(key: String) -> Array[String]:
	var out: Array[String] = []
	for wr in t.powers.wars:
		if key in wr:
			out.append(wr[1] if wr[0] == key else wr[0])
	return out


func _near_god(key: String) -> bool:
	for i in t.powers.free_villages(key):
		if t.powers._god_reaches(t.villages[i]["center"]):
			return true
	return false


func _n(key: String) -> String:
	return t._people_def(key)["name"]


## The lines for a people in the village window.
func describe(key: String) -> Array[String]:
	var out: Array[String] = []
	var p := pact(key)
	out.append("Trato con %s: %s. Actitud media: %d." % [_n(key), p if p != "" else "ninguno", int(attitude(key))])
	if offers.has(key) and p == "":
		out.append("Te ofrecieron una alianza.")
	if reports.has(key):
		var r: Dictionary = reports[key]
		out.append("Informe de tu espía (día %d%s):" % [r["day"], ", ya viejo" if t.clock.day() - int(r["day"]) > 5 else ""])
		for l in r["lines"]:
			out.append("  " + l)
	if spies_to(key) > 0:
		out.append("Tienes %d espía(s) allá." % spies_to(key))
	return out
