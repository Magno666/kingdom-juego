extends SceneTree
## Headless test for the Hijos de la Selva: villages, attitude, scouts,
## night raid that burns wood, fighting back, gifts and the procession.
##   godot --headless --path . -s tests/tribe_test.gd

const O := TileTypes.Obj

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(1492)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var tr: Tribes = main.tribes
	var col: Colony = main.colony
	var fa: Fauna = main.fauna
	var r: Research = main.research
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	tr.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9

	print("Villages")
	var selva := tr.villages.filter(func(x: Dictionary) -> bool: return x.get("people", "selva") == "selva")
	_check(selva.size() == Tribes.VILLAGES, "%d villages of the Hijos de la Selva" % selva.size())
	var huts := 0
	for v in selva:
		huts += v["huts"].size()
		for h in v["huts"]:
			if w.obj_at(h) != O.HUT:
				huts -= 100
	_check(huts >= Tribes.VILLAGES * Tribes.HUTS.x, "huts on the map (%d)" % huts)
	_check(tr.people.size() == tr.villages.size() * Tribes.VISIBLE_VILLAGERS, "villagers walking around (%d)" % tr.people.size())
	_check(tr.villages[0]["status"] == Tribes.UNKNOWN, "they start unknown")

	print("Your camp makes them hostile")
	var v := 0
	var center: Vector2i = tr.villages[v]["center"]
	var camp := _free_near(w, center, 16, 12)
	_teleport(p, camp)
	w.set_obj(_free_near(w, camp, 1, 1), O.FIRE)
	var shelter := _free_near(w, camp, 2, 2)
	w.set_obj(shelter, O.SHELTER)
	for k in 5:
		var c := _free_near(w, camp, 4, 3)
		if c != camp:
			w.set_obj(c, O.PALISADE)
	var att0: float = tr.villages[v]["attitude"]
	for d in 10:
		tr.daily()
	_check(tr.villages[v]["attitude"] < att0 - 15.0, "a camp near their village drops their attitude (%.0f -> %.0f)" % [att0, tr.villages[v]["attitude"]])

	print("Gifts")
	tr._meet(v)
	p.inv["fruit"] = 5
	var before: float = tr.villages[v]["attitude"]
	tr.gift(v, "fruit")
	_check(tr.villages[v]["attitude"] > before and p.inv["fruit"] == 0, "a gift raises their attitude")

	print("Scout")
	tr._send_scout(v)
	var scouts := tr.people.filter(func(x: Person) -> bool: return x.role == Person.Role.SCOUT).size()
	_check(scouts >= 1, "they send a scout to watch you")

	print("Night raid")
	tr.villages[v]["attitude"] = -80.0
	tr.villages[v]["fear"] = 0.0
	main.clock.total_minutes = (Tribes.RAID_FIRST_DAY + 1) * 1440.0 + 21.5 * 60.0
	var hurt_or_burned := false
	var raided := false
	p.health = 100.0
	for i in 400:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		main.simulate(2.0)
		if not tr.raiders().is_empty():
			raided = true
		if p.health < 100.0 or w.obj_at(shelter) != O.SHELTER:
			hurt_or_burned = true
		if raided and hurt_or_burned:
			break
	_check(raided, "a hostile village raids you at night")
	_check(hurt_or_burned, "raiders burn your wooden buildings or shoot you (shelter %s, health %.0f)" % [
		"burned" if w.obj_at(shelter) != O.SHELTER else "standing", p.health])

	print("Fight back")
	r.complete("flint_tools")
	r.complete("spear")
	var killed := false
	var warriors0: int = tr.villages[v]["warriors"]
	for attempt in 10:
		var rs := tr.raiders()
		if rs.is_empty():
			break
		var target: Person = rs[0]
		_teleport(p, _free_near(w, target.cell, 2, 1))
		p.health = 100.0
		p.command_attack(target)
		for i in 40:
			p.thirst = 100.0
			p.hunger = 100.0
			p.energy = 100.0
			p.health = maxf(p.health, 50.0)
			main.simulate(1.0)
			if p.state == Player.State.IDLE:
				break
		if tr.villages[v]["warriors"] < warriors0:
			killed = true
			break
	_check(killed, "your spear kills a raider (warriors %d -> %d)" % [warriors0, tr.villages[v]["warriors"]])
	_check(tr.villages[v]["fear"] > 0.0, "killing raiders makes them fear you (%.0f)" % tr.villages[v]["fear"])
	main.clock.total_minutes = (main.clock.day()) * 1440.0 + 5.5 * 60.0
	for i in 200:
		main.simulate(3.0)
		if tr.raiders().is_empty():
			break
	_check(tr.raiders().is_empty(), "raiders go home at dawn")

	print("Procession")
	var v2 := 1
	tr._meet(v2)
	_teleport(p, _free_near(w, tr.villages[v2]["center"], 6, 4))
	tr.procession(v2)
	_check(tr.villages[v2]["status"] != Tribes.SUBMITTED, "alone you don't impress them")
	for k in 4:
		var m := col._new_monkey(_free_near(w, p.cell, 2, 1), "robust")
		m.tamed = true
		m.state = Monkey.State.IDLE
		m.age_days = 90.0
	_check(tr.intimidation() >= tr.courage(v2), "4 Robustos with you: intimidation %d vs courage %d" % [tr.intimidation(), tr.courage(v2)])
	tr.procession(v2)
	_check(tr.villages[v2]["status"] == Tribes.SUBMITTED, "the village kneels")
	_check(tr.villages[2]["fear"] >= 30.0, "the rumor spreads fear to the other villages")
	tr.set_vassal(v2, true)
	var fruit0: int = p.inv["fruit"]
	tr.daily()
	_check(p.inv["fruit"] == fruit0 + 3, "vassals pay tribute")
	tr.villages[v2]["attitude"] = -100.0
	_check(not tr._wants_raid(v2, main.clock.total_minutes + 1e7), "submitted villages don't raid")

	print("Save and load")
	var status: String = tr.villages[v2]["status"]
	var tr_count := tr.villages.size()
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.tribes.villages.size() == tr_count and again.tribes.villages[v2]["status"] == status, "villages restored")
	SaveGame.delete()

	print("FAILURES: %d" % failures)
	quit(failures)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)


func _teleport(p: Player, c: Vector2i) -> void:
	p.cell = c
	p.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	p.state = Player.State.IDLE


func _free_near(w: World, c: Vector2i, r: int, min_r := 0) -> Vector2i:
	for rr in range(min_r, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var n := c + Vector2i(dx, dy)
				if w.can_build_at(n) and not w.find_climb_path(n, c).is_empty():
					return n
	return c
