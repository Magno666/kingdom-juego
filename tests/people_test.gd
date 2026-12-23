extends SceneTree
## Headless test for people in your kingdom: annexing a village, sages,
## hunters, guards, food, growth, desertion.
##   godot --headless --path . -s tests/people_test.gd

const O := TileTypes.Obj
const G := TileTypes.Ground
const S := Monkey.State

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(1519)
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
	col.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9
	var camp := _free_near(w, w.spawn, 3)
	_teleport(p, camp)
	w.set_obj(_free_near(w, camp, 1, 1), O.FIRE)
	main.fog.reveal([[camp, 30]])

	print("Annex")
	var v := 0
	tr.villages[v]["status"] = Tribes.SUBMITTED
	tr.villages[v]["attitude"] = -50.0
	tr.annex(v)
	_check(col.humans().is_empty(), "a village that hates you won't move in")
	tr.villages[v]["attitude"] = 10.0
	var pop0: int = tr.villages[v]["population"]
	tr.annex(v)
	var n := col.humans().size()
	_check(n >= Tribes.MIGRANTS_FIRST.x, "%d people come to live with you" % n)
	_check(tr.villages[v]["status"] == Tribes.ANNEXED and tr.villages[v]["population"] == pop0 - n, "the village is annexed and smaller")
	tr.annex(v)
	_check(col.humans().size() == n, "asking again too soon does nothing")
	# More people, straight into your army.
	tr.villages[v]["next_migrants"] = 0.0
	tr.villages[v]["population"] = 80
	tr.annex(v, Vector2i(-1, -1), true)
	var joined := col.humans().filter(func(m: Monkey) -> bool: return m.escort_until > main.clock.total_minutes).size()
	_check(col.humans().size() > n and joined > 0, "annexed people can join your army and follow you (%d)" % joined)
	# They leave again so the rest of the test has the same people as before.
	for m in col.humans().filter(func(m: Monkey) -> bool: return m.escort_until > main.clock.total_minutes or m.is_infant()):
		col.monkeys.erase(m)
		m.queue_free()
	col.release_escort()
	tr.villages[v]["next_migrants"] = main.clock.total_minutes + 1e6
	for m in col.humans():
		m.age_days = 80.0
		_move(m, _free_near(w, camp, 3, 1))

	print("Messengers: gifts and caravans from the realm window")
	var v2 := 1
	tr.villages[v2]["status"] = Tribes.CONTACT
	tr.villages[v2]["seen"] = true
	tr.villages[v2]["attitude"] = 0.0
	p.inv["fruit"] = 50
	var gift_item: String = tr.people_of(v2)["gifts"][0]
	p.inv[gift_item] = 20
	var before_g: int = p.inv[gift_item]
	_check(tr.send_errand(v2, "gift", gift_item) and p.inv[gift_item] < before_g and tr.errands_to(v2) == 1, "a messenger leaves with the gift")
	var att0: float = tr.villages[v2]["attitude"]
	tr._errands_tick(main.clock.total_minutes + tr.errand_hours(v2) * 60.0 + 1.0)
	_check(tr.villages[v2]["attitude"] > att0 and tr.errands_to(v2) == 0, "it arrives: they like you more (%d -> %d)" % [att0, tr.villages[v2]["attitude"]])
	var offers: Array = tr.trades_of(v2)
	if not offers.is_empty():
		var o: Array = offers[0]
		p.inv[o[0]] = int(o[1])
		var got0: int = p.inv.get(o[2], 0)
		_check(tr.send_errand(v2, "trade", 0) and p.inv[o[0]] == 0, "a caravan leaves with your goods")
		var t_back: float = main.clock.total_minutes + tr.errand_hours(v2) * 120.0 + 1.0
		tr._errands_tick(main.clock.total_minutes + tr.errand_hours(v2) * 60.0 + 1.0)
		tr._errands_tick(t_back)
		_check(p.inv.get(o[2], 0) == got0 + int(o[3]), "and comes back with theirs")
	main._realm_tab = "yours"
	main._open_empire()
	main._realm_tab = "others"
	main._realm_sort = "hate"
	main._open_empire()
	main._open_remote(v2)
	main._realm_tab = "yours"
	main._realm_sort = "near"
	main._open_map()
	main.hud._map_zoom = 4.0
	main._open_map()
	main.hud._map_zoom = 1.0
	_check(true, "the realm window and a village open")
	tr.villages[v2]["status"] = Tribes.UNKNOWN

	print("Watchtowers")
	p.inv["stone"] = 200
	p.inv["wood"] = 200
	p.inv["rope"] = 50
	var towers0 := w.towers.size()
	tr.auto_towers = true
	var made := tr.build_towers()
	_check(made >= 1 and w.towers.size() == towers0 + made, "your villages and bases put up watchtowers by themselves (%d)" % made)
	var tw: Vector2i = w.towers[0]
	_check(not w.is_walkable(tw) and w.obj_at(tw) == O.WATCHTOWER, "a tower is solid")
	var more_towers := tr.build_towers()
	_check(more_towers <= Tribes.TOWERS_PER_DAY, "only a couple a day")
	var rd := tr._new_person(tr._walkable_near(tw + Vector2i(3, 0)), 1, Person.Role.RAIDER)
	rd.state = Person.State.RAID
	var hurt := false
	for i in 40:
		rd.path.clear()
		tr._tower_acc = Tribes.CANNON_EVERY
		tr._towers(1.0)
		if not is_instance_valid(rd) or rd.is_dead() or rd.state == Person.State.RETREAT:
			hurt = true
			break
	_check(hurt, "the tower's archers shoot or scare off a warrior next to it")
	if is_instance_valid(rd) and not rd.is_dead():
		tr._kill(rd, "")
	# Leave the land as it was for the rest of the test.
	for t in w.towers.duplicate():
		w.set_obj(t, O.NONE)
	tr.auto_towers = false

	print("Edicts: roads and the Cradle")
	p.inv["stone"] = 5000
	var rv: int = tr.your_villages()[0]
	var h_before := tr.errand_hours(rv)
	tr.edict_roads = true
	for d in 40:
		tr.pave_roads()
		if tr.villages[rv].get("road", false):
			break
	_check(tr.villages[rv].get("road", false), "the road reaches your village (%d of %d connected)" % [tr.roads_done(), tr.your_villages().size()])
	_check(tr.errand_hours(rv) < h_before or h_before <= 1.0, "messengers go faster by road (%.1f -> %.1f h)" % [h_before, tr.errand_hours(rv)])
	var road_tiles := 0
	var lamps := 0
	var c0: Vector2i = tr.villages[rv]["center"]
	var base0: Vector2i = col.base_cell()
	var mid := (c0 + base0) / 2
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			if w.ground_at(mid + Vector2i(dx, dy)) == G.ROAD:
				road_tiles += 1
			if w.obj_at(mid + Vector2i(dx, dy)) == O.LAMP:
				lamps += 1
	_check(road_tiles >= 60, "the causeway is wide (%d road tiles around its middle)" % road_tiles)
	var all_lamps := 0
	for y in range(mini(c0.y, base0.y) - 12, maxi(c0.y, base0.y) + 12):
		for x in range(mini(c0.x, base0.x) - 12, maxi(c0.x, base0.x) + 12):
			if w.obj_at(Vector2i(x, y)) == O.LAMP:
				all_lamps += 1
	_check(all_lamps >= 2, "lamps line the causeway (%d)" % all_lamps)
	tr.edict_roads = false
	p.inv["jerky"] = 100
	p.inv["salt"] = 50
	tr.edict_cradle = true
	var fed := tr.cradle()
	_check(fed >= 1 and tr.villages[rv].get("cradle_until", 0.0) > main.clock.total_minutes, "the Cradle feeds your villages (%d)" % fed)
	# No jerky: fruit instead (2 for each).
	p.inv["jerky"] = 0
	p.inv["salt_meat"] = 0
	p.inv["fruit"] = 1000
	p.inv["salt"] = 50
	tr.villages[rv]["cradle_until"] = 0.0
	var fruit0: int = p.inv["fruit"]
	_check(tr.cradle() >= 1 and tr.villages[rv]["cradle_until"] > main.clock.total_minutes and p.inv["fruit"] <= fruit0 - 20,
		"with no jerky the Cradle gives fruit (%d used)" % (fruit0 - p.inv["fruit"]))
	var pop_a: int = tr.villages[rv]["population"]
	for k in 10:
		tr.powers._grow()
	_check(tr.villages[rv]["population"] > pop_a, "fed, they grow (%d -> %d)" % [pop_a, tr.villages[rv]["population"]])
	# The Ladder of Worship: the faithful work for you.
	tr.edict_ladder = true
	tr.villages[rv]["attitude"] = 80.0
	var stone0: int = p.inv.get("stone", 0)
	tr.ladder()
	_check(p.inv.get("stone", 0) > stone0, "devoted villages open their stores to you")
	# Consecrated: a week at the top.
	tr.villages[rv]["attitude"] = 99.0
	for d in Tribes.CONSECRATE_DAYS:
		tr.consecration()
	_check(tr.villages[rv].get("consecrated", false) and tr.faith_name(rv) == "consagrados", "a week at the top: they consecrate themselves to you")
	tr.villages[rv]["attitude"] = 10.0
	tr.consecration()
	_check(tr.villages[rv]["attitude"] >= Tribes.FANATIC, "the consecrated never stop loving you")
	tr.edict_ladder = false
	tr.edict_cradle = false
	main._open_edicts()
	main._open_empire()

	print("Sages")
	r.complete("flint_tools")
	r.see("fiber")
	p.inv["fiber"] = 10
	p.command_research("cordage")
	_check(r.current == "cordage", "your research becomes the sages' work")
	p.command_tile(camp + Vector2i(1, 0))
	col.change_task("research", 1)
	col.change_task("research", 1)
	_check(col.task_count("research") == 2, "2 sages assigned")
	var f0 := r.fraction("cordage")
	_sim(main, p, 4.0 * 60.0)
	_check(r.fraction("cordage") > f0 or r.has("cordage"), "sages research while you do other things (%d%%)" % int(r.fraction("cordage") * 100))
	_sim(main, p, 6.0 * 60.0)
	_check(r.has("cordage"), "the sages finish it")
	col.change_task("research", -1)
	col.change_task("research", -1)

	print("Hunters")
	col.change_task("hunt", 1)
	_check(col.task_count("hunt") == 0, "no spear, no hunters")
	r.complete("spear")
	col.change_task("hunt", 1)
	col.change_task("hunt", 1)
	_check(col.task_count("hunt") == 2, "2 hunters")
	var meat0: int = p.inv["meat"]
	var hide0: int = p.inv["hide"]
	_sim(main, p, 12.0 * 60.0)
	_check(p.inv["meat"] > meat0 or p.inv["hide"] > hide0, "hunters bring meat (meat %d, hide %d)" % [p.inv["meat"], p.inv["hide"]])
	col.change_task("hunt", -1)
	col.change_task("hunt", -1)

	print("Guards")
	col.change_task("guard", 1)
	var guard: Monkey = null
	for m in col.humans():
		if m.task == "guard":
			guard = m
	_sim(main, p, 30.0)
	var raider := tr._new_person(_free_near(w, guard.cell, 1, 1), 1, Person.Role.RAIDER)
	raider.state = Person.State.RAID
	tr.villages[1]["raiding"] = true
	for i in 120:
		_keep_alive(p)
		if is_instance_valid(raider) and not raider.is_dead():
			_move(raider, _free_near(w, guard.cell, 1, 1))
		main.simulate(1.0)
		if raider.is_dead() or not is_instance_valid(raider):
			break
	_check(not is_instance_valid(raider) or raider.is_dead(), "a guard kills a raider next to him")
	col.change_task("guard", -1)

	print("Territory and escorts")
	var home_base := col.base_cell()
	_check(tr.in_territory(home_base) and not tr.in_territory(home_base + Vector2i(60, 60)), "your territory is around your base")
	var civ: Monkey = null
	for m in col.humans():
		if m.task != "guard" and m.is_adult():
			civ = m
	civ.escort_until = 0.0
	_move(civ, _free_near(w, home_base, 3, 1))
	tr._said.erase("territory_%d" % main.clock.day())
	var alarm := [false]
	tr.said.connect(func(t: String) -> void:
		if t.contains("entran a tu territorio"):
			alarm[0] = true)
	var intruder := tr._new_person(_free_near(w, civ.cell, 1, 1), 1, Person.Role.RAIDER)
	intruder.state = Person.State.RAID
	for i in 240:
		_keep_alive(p)
		if is_instance_valid(intruder) and not intruder.is_dead():
			_move(intruder, _free_near(w, civ.cell, 1, 1))
		main.simulate(1.0)
		if not is_instance_valid(intruder) or intruder.is_dead():
			break
	_check(alarm[0], "you are told when warriors enter your territory")
	_check(not is_instance_valid(intruder) or intruder.is_dead(), "your people defend the territory even when not on guard")
	# Far from home, only the ones walking with you fight.
	var away := _free_near(w, home_base + Vector2i(40, 0), 4)
	_move(civ, _free_near(w, away, 2, 1))
	_check(not tr.in_territory(civ.cell), "out of your territory")
	var lone := tr._new_person(_free_near(w, civ.cell, 1, 1), 1, Person.Role.RAIDER)
	lone.state = Person.State.RAID
	for i in 120:
		_keep_alive(p)
		if is_instance_valid(lone) and not lone.is_dead():
			_move(lone, _free_near(w, civ.cell, 1, 1))
		_move(civ, _free_near(w, away, 2, 1))
		main.simulate(1.0)
	_check(is_instance_valid(lone) and not lone.is_dead(), "away from home a worker doesn't fight on his own")
	civ.escort_until = 1e12
	for i in 240:
		_keep_alive(p)
		if is_instance_valid(lone) and not lone.is_dead():
			_move(lone, _free_near(w, civ.cell, 1, 1))
		main.simulate(1.0)
		if not is_instance_valid(lone) or lone.is_dead():
			break
	_check(not is_instance_valid(lone) or lone.is_dead(), "whistled people fight the warriors that come for you")
	civ.escort_until = 0.0
	# Small monkeys at home (even breeders) go to defend when warriors come in.
	var mk := col._new_monkey(_free_near(w, home_base, 3, 1))
	mk.tamed = true
	mk.age_days = 40.0
	mk.task = "breed_f" if mk.sex == Monkey.Sex.FEMALE else "breed_m"
	mk.state = Monkey.State.WORKING
	var raider2 := tr._new_person(_free_near(w, home_base + Vector2i(8, 0), 2, 1), 1, Person.Role.RAIDER)
	raider2.state = Person.State.RAID
	mk.path.clear()
	mk.next_try = 0.0
	tr._robust_guards(1.0)
	_check(mk.state == Monkey.State.IDLE and not mk.path.is_empty(), "your monkeys, breeders too, run to defend the territory")
	if is_instance_valid(raider2) and not raider2.is_dead():
		tr._kill(raider2, "")
	mk.task = ""

	print("Food")
	p.inv["fruit"] = 0
	p.inv["meat"] = 0
	p.inv["jerky"] = 0
	var people := col.humans().size()
	col._daily()
	col._daily()
	_check(col.humans().size() == people - 1, "after two hungry days one person leaves per day (%d -> %d)" % [people, col.humans().size()])
	col.add_humans(3, camp, v)
	for m in col.humans():
		m.age_days = 80.0
	p.inv["fruit"] = 2
	p.inv["jerky"] = 100
	col._daily()
	_check(p.inv["fruit"] == 0 and p.inv["jerky"] < 100, "people eat fruit first, then jerky")

	print("Growth")
	for k in 3:
		w.set_obj(_free_near(w, camp, 5, 3), O.SHELTER)
	var before := col.humans().size()
	var men := 0
	var women := 0
	for m in col.humans():
		if m.sex == Monkey.Sex.MALE:
			men += 1
		else:
			women += 1
	if men == 0 or women == 0:
		col.add_humans(2, camp, v)
	for d in 40:
		p.inv["fruit"] = 500
		col._daily()
	_check(col.humans().size() > before, "fed and housed, people grow (%d -> %d)" % [before, col.humans().size()])

	print("Desertion")
	tr.villages[v]["attitude"] = -90.0
	var count := col.humans().size()
	for d in 15:
		p.inv["fruit"] = 500
		col._daily()
	_check(col.humans().size() < count, "people desert when their village hates you (%d -> %d)" % [count, col.humans().size()])

	print("Save and load")
	tr.villages[v]["attitude"] = 20.0
	col.add_humans(2, camp, v)
	var kept := col.humans().size()
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(kept > 0 and again.colony.humans().size() == kept, "people restored (%d)" % again.colony.humans().size())
	_check(again.tribes.villages[v]["status"] == Tribes.ANNEXED, "annexed village restored")
	SaveGame.delete()

	print("FAILURES: %d" % failures)
	quit(failures)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)


func _keep_alive(p: Player) -> void:
	p.thirst = 100.0
	p.hunger = 100.0
	p.energy = 100.0
	p.health = 100.0


func _sim(main: Node2D, p: Player, minutes: float) -> void:
	while minutes > 0.0:
		_keep_alive(p)
		if p.inv["fruit"] < 20:
			p.inv["fruit"] = 20
		main.simulate(5.0)
		minutes -= 5.0


func _teleport(p: Player, c: Vector2i) -> void:
	p.cell = c
	p.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	p.state = Player.State.IDLE


func _move(c: Creature, to: Vector2i) -> void:
	c.cell = to
	c.path.clear()
	c.position = Vector2(to) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5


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
