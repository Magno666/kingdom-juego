class_name Conquest
extends RefCounted
## Taking settlements by force. Your army is what walks with you (Robustos,
## people, jaguars, boars) plus your own weapons. If you win, YOU choose what
## happens to the settlement: occupy, submit, make vassals, sack, destroy
## or free it (if someone took it from its own people).

const ARMY_RANGE := 8
const STRENGTH := {"robust": 10, "human": 3, "jaguar": 8, "boar": 2, "horse": 4, "small": 1}
const MOUNTED := 10
const CITY_DEFENSE := 1.5
const SACK_DAYS := 5
const REBEL_ATTITUDE := -70.0
const REBEL_FEAR := 30.0

var t: Tribes


func _init(tribes: Tribes) -> void:
	t = tribes


## Your stock of weapons for your people (you keep the best one for you).
func armory() -> Array:
	var out := []
	var mine_taken := false
	for wpn in Player.WEAPONS:
		var n: int = t.player.inv.get(wpn[0], 0)
		if n > 0 and not mine_taken:
			n -= 1
			mine_taken = true
		for k in n:
			out.append(wpn)
	return out


## Armor left in your stock for your people (your best one is yours):
## [id, how much of a hit gets through], best first.
func armor_stock() -> Array:
	var out := []
	var mine_taken := false
	for arm in Player.ARMORS:
		var n: int = t.player.inv.get(arm[0], 0)
		if n > 0 and not mine_taken:
			n -= 1
			mine_taken = true
		for k in n:
			out.append(arm)
	return out


func armory_text() -> String:
	var counts := {}
	for wpn in armory():
		counts[wpn[0]] = counts.get(wpn[0], 0) + 1
	if counts.is_empty():
		return "Tu gente pelea sin armas: fabrica más armas (la mejor es para ti, las demás para ellos)."
	var parts := []
	for k in counts.keys():
		parts.append("%d %s" % [counts[k], Items.label(k).to_lower()])
	return "Armas para tu gente: %s (una por persona)." % ", ".join(parts)


## Everything that would fight with you now: [Monkey or Animal, strength].
func army() -> Array:
	var out := []
	var weapons := armory()
	var armors := armor_stock()
	for m in t.colony.tamed_monkeys():
		if m.is_adult() and m.distance_to_cell(t.player.cell) <= ARMY_RANGE:
			if m.is_robust():
				out.append([m, STRENGTH["robust"]])
			elif m.species == "small" and (m.task == "guard" or m.escort_until > t.clock.total_minutes):
				# Small guard monkeys: weak alone, but they count in a band.
				out.append([m, STRENGTH["small"]])
			elif m.is_human():
				# Each person takes the best weapon left in your stock.
				var bonus := 0
				if not weapons.is_empty():
					bonus = int(float(weapons.pop_front()[1]) * 40.0)
				# And the best armor left: what gets through is less.
				if not armors.is_empty():
					bonus += int((1.0 - float(armors.pop_front()[1])) * 20.0)
				out.append([m, STRENGTH["human"] + bonus])
	for a in t.fauna.tamed_animals():
		if not a.young and not a.in_moat and STRENGTH.has(a.species) and a.distance_to_cell(t.player.cell) <= ARMY_RANGE:
			out.append([a, STRENGTH[a.species]])
	return out


func your_strength() -> int:
	var s := 5 + int(t.player.weapon_bonus() * 40.0)
	if t.player.has_gun():
		s += 30 if t.player.inv.get("rifle", 0) > 0 else 15
	if t.player.inv.get("machine_gun", 0) > 0 and t.player.inv.get("gunpowder", 0) > 0:
		s += 40
	if t.player.armor_factor() < 1.0:
		s += 5
	if t.player.riding:
		s += MOUNTED
	for u in army():
		s += u[1]
	return s


func their_strength(v: int) -> int:
	var vd: Dictionary = t.villages[v]
	var s: float = float(vd["warriors"]) * float(t.people_of(v)["courage"]) * t.knowledge.power(vd.get("people", "selva")) * (1.0 - float(vd["fear"]) / 200.0)
	if vd.get("size", "aldea") == "ciudad":
		s *= CITY_DEFENSE
	return maxi(1, int(s))


## Attack a settlement with whatever is with you. Returns true if you won.
func assault(v: int) -> bool:
	var vd: Dictionary = t.villages[v]
	if t.is_yours(v) or vd["status"] == Tribes.DESTROYED:
		return false
	t._meet(v)
	# Your allies at war with them fight next to you.
	var help := t.diplomacy.help_against(v)
	if help > 0:
		t.said.emit("Tus aliados llegan con %d de fuerza." % help)
	var mine := float(your_strength() + help) * t.rng.randf_range(0.8, 1.2)
	var theirs := float(their_strength(v)) * t.rng.randf_range(0.7, 1.3)
	var win := mine > theirs
	var f: float
	if win:
		f = clampf(theirs / mine * 0.35 * t.rng.randf_range(0.5, 1.5), 0.05, 0.9)
	else:
		f = t.rng.randf_range(0.3, 0.6)
	var dead := _losses(f)
	t.player.hurt(minf(40.0, 60.0 * f), "Recibes heridas en la batalla.")
	var key: String = vd.get("people", "selva")
	if not win:
		var lost := maxi(1, int(vd["warriors"] * t.rng.randf_range(0.1, 0.3)))
		vd["warriors"] = maxi(0, vd["warriors"] - lost)
		vd["population"] = maxi(0, vd["population"] - lost)
		vd["attitude"] = maxf(-100.0, vd["attitude"] - 30.0)
		t._remember(v, "ataque")
		t.said.emit("¡%s resiste! Tu fuerza (%d) no bastó contra la suya (%d). Pierdes %d y te retiras." % [
			vd["name"], int(mine), int(theirs), dead])
		return false
	var lost_w := int(vd["warriors"] * t.rng.randf_range(0.6, 0.9))
	vd["warriors"] = maxi(0, vd["warriors"] - lost_w)
	vd["population"] = maxi(0, vd["population"] - lost_w)
	vd["status"] = Tribes.DEFEATED
	vd["fear"] = 100.0
	vd["raiding"] = false
	t._remember(v, "conquista")
	for pe in t.raiders():
		if pe.village == v:
			t._retreat(pe)
	t.said.emit("¡%s cae! Mueren %d de sus guerreros; tú pierdes %d. Ahora decides qué hacer con ellos." % [vd["name"], lost_w, dead])
	_echo(v, key)
	if key == Powers.GOD and vd.get("size", "") == "ciudad":
		_god_falls()
	t.conquered.emit(v)
	return true


## Each unit dies with probability f.
func _losses(f: float) -> int:
	var n := 0
	for u in army():
		if t.rng.randf() >= f:
			continue
		n += 1
		if u[0] is Monkey:
			t.colony._kill(u[0], "")
		else:
			t.fauna._kill(u[0])
	return n


## The news of a conquest: its people fear and hate you; their enemies like you.
func _echo(v: int, key: String) -> void:
	for i in t.villages.size():
		if i == v or t.is_yours(i):
			continue
		var other: String = t.villages[i].get("people", "selva")
		if other == key:
			t.villages[i]["attitude"] = maxf(-100.0, t.villages[i]["attitude"] - 20.0)
			t.villages[i]["fear"] = minf(100.0, t.villages[i]["fear"] + 20.0)
		elif t.powers.at_war(key, other):
			t.villages[i]["attitude"] = minf(100.0, t.villages[i]["attitude"] + 10.0)


## El Trono Rojo falls: the False God's realm and his beasts are yours.
func _god_falls() -> void:
	for i in t.villages.size():
		if t.villages[i].get("people", "") == Powers.GOD and not t.is_yours(i):
			t.villages[i]["status"] = Tribes.VASSAL
			t.villages[i]["fear"] = 100.0
	var base := t.player.cell
	for k in 3:
		var a := t.fauna._new_animal(t._walkable_near(base + Vector2i(k - 1, 2)), "jaguar")
		a.young = false
		a.age_days = 400.0
		a.tamed = true
		a.home = base
	t.said.emit("El Trono Rojo es tuyo. El Falso Dios ha caído: sus pueblos se arrodillan y sus jaguares ahora siguen tu silbido.")


# --- what you do with a defeated settlement ----------------------------------

## The choices for a defeated settlement: [label, key, disabled].
func options(v: int) -> Array:
	var vd: Dictionary = t.villages[v]
	var out := [
		["Ocupar: tu gente manda ahí (tributo, pero te odian y pueden rebelarse)", "occupy", false],
		["Someter: que vivan en paz bajo tu mando", "submit", false],
		["Volverlos vasallos: tributo cada día", "vassal", false],
		["Saquear: llevarte lo que tienen y dejarlos", "sack", false],
		["Destruir: quemar todo (todos te temerán… y odiarán)", "destroy", false],
	]
	var origin: String = vd.get("origin", "")
	if origin != "" and origin != vd.get("people", ""):
		out.append(["Liberar: devolverlo a %s" % t._people_def(origin)["name"], "free", false])
	return out


func decide(v: int, what: String) -> void:
	var vd: Dictionary = t.villages[v]
	if vd["status"] != Tribes.DEFEATED:
		return
	match what:
		"occupy":
			vd["status"] = Tribes.OCCUPIED
			vd["attitude"] = minf(vd["attitude"], -30.0)
			t.said.emit("Ocupas %s. Te pagarán tributo, pero vigílalos: si te odian y pierden el miedo, se rebelarán." % vd["name"])
		"submit":
			vd["status"] = Tribes.SUBMITTED
			vd["attitude"] = maxf(vd["attitude"], -20.0)
			t.said.emit("%s queda sometida y en paz." % vd["name"])
		"vassal":
			vd["status"] = Tribes.VASSAL
			t.said.emit("%s te pagará tributo cada día." % vd["name"])
		"sack":
			var tribute: Dictionary = t.people_of(v)["tribute"]
			var got := []
			for item in tribute.keys():
				var n: int = tribute[item] * SACK_DAYS
				t.player.add_item(item, n)
				got.append("%d %s" % [n, Items.label(item).to_lower()])
			vd["population"] = int(vd["population"] * 0.8)
			vd["attitude"] = maxf(-100.0, vd["attitude"] - 40.0)
			vd["status"] = Tribes.CONTACT
			t._remember(v, "saqueo")
			t.said.emit("Saqueas %s: %s. Te dejan ir, pero no lo olvidarán." % [vd["name"], ", ".join(got)])
		"destroy":
			_destroy(v)
		"free":
			var origin: String = vd["origin"]
			vd["people"] = origin
			vd.erase("origin")
			vd["status"] = Tribes.CONTACT
			vd["attitude"] = 60.0
			vd["fear"] = 30.0
			vd["warriors"] = maxi(vd["warriors"], 3)
			var pd := t._people_def(origin)
			for pe in t.people:
				if pe.village == v:
					pe.set_colors(pd["skin"], pd["paint"])
			for i in t.villages.size():
				if i != v and t.villages[i].get("people", "") == origin:
					t.villages[i]["attitude"] = minf(100.0, t.villages[i]["attitude"] + 30.0)
			t._remember(v, "liberación")
			t.said.emit("Devuelves %s a %s. Te reciben como a un libertador." % [vd["name"], pd["name"]])


func _destroy(v: int) -> void:
	var vd: Dictionary = t.villages[v]
	for h in vd["huts"]:
		if t.world.obj_at(h) == TileTypes.Obj.HUT:
			t.world.set_obj(h, TileTypes.Obj.NONE)
	vd["huts"] = []
	vd["population"] = 0
	vd["warriors"] = 0
	vd["status"] = Tribes.DESTROYED
	for pe in t.people.duplicate():
		if pe.village == v:
			t._despawn(pe)
	var key: String = vd.get("people", "selva")
	for i in t.villages.size():
		if i == v or t.is_yours(i) or t.villages[i]["status"] == Tribes.DESTROYED:
			continue
		var near := Vector2(t.villages[i]["center"]).distance_to(Vector2(vd["center"])) <= 80.0
		if t.villages[i].get("people", "") == key:
			t.villages[i]["attitude"] = maxf(-100.0, t.villages[i]["attitude"] - 30.0)
			t.villages[i]["fear"] = minf(100.0, t.villages[i]["fear"] + 30.0)
		elif near:
			t.villages[i]["fear"] = minf(100.0, t.villages[i]["fear"] + 20.0)
	t.said.emit("%s arde hasta los cimientos. Ya no existe. El humo se ve desde muy lejos." % vd["name"])


## Occupied settlements rebel if they hate you and stop fearing you.
func daily() -> void:
	for i in t.villages.size():
		var vd: Dictionary = t.villages[i]
		if vd["status"] != Tribes.OCCUPIED:
			continue
		var tribute: Dictionary = t.people_of(i)["tribute"]
		for item in tribute.keys():
			t.player.add_item(item, tribute[item])
		vd["attitude"] = maxf(-100.0, vd["attitude"] - 0.5)
		vd["fear"] = maxf(0.0, vd["fear"] - 3.0)
		if vd["attitude"] <= REBEL_ATTITUDE and vd["fear"] < REBEL_FEAR and not vd.get("consecrated", false):
			vd["status"] = Tribes.CONTACT
			vd["warriors"] = maxi(vd["warriors"], 5)
			t._remember(i, "rebelión")
			t.said.emit("¡%s se rebela! Echan a tu gente y vuelven a ser libres." % vd["name"])
