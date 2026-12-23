extends SceneTree
## Headless test for the giant map: regional resources, boats on the river,
## roads, and the peoples of each region.
##   godot --headless --path . -s tests/regions_test.gd

const O := TileTypes.Obj
const G := TileTypes.Ground
const R := WorldGen.R

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(4004)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var r: Research = main.research
	var tr: Tribes = main.tribes
	var fa: Fauna = main.fauna
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	tr.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9

	print("Each region has its own")
	var where := {
		O.OBSIDIAN: [R.VOLCANIC], O.COAL: [R.VOLCANIC], O.SULFUR: [R.VOLCANIC],
		O.RESIN_TREE: [R.RESIN_VALLEY], O.SALT_CRUST: [R.SALT_DESERT], O.KAOLIN: [R.CANYON],
		O.ORE_COPPER: [R.MOUNTAIN, R.FAR_MOUNTAIN], O.ORE_TIN: [R.FAR_MOUNTAIN],
	}
	var count := {}
	var wrong := {}
	for y in w.height:
		for x in w.width:
			var c := Vector2i(x, y)
			var o := w.obj_at(c)
			if where.has(o):
				count[o] = count.get(o, 0) + 1
				if not (w.region_at(c) in where[o]):
					wrong[o] = wrong.get(o, 0) + 1
	for o in where.keys():
		_check(count.get(o, 0) > 0 and wrong.get(o, 0) == 0, "%s only in its region (%d)" % [O.keys()[o], count.get(o, 0)])
	_check(w.region_at(w.spawn) == R.JUNGLE, "you wake up in the jungle")

	print("Salt meat")
	r.complete("flint_tools")
	r.complete("spear")
	r.complete("smoking")
	p.inv["meat"] = 2
	p.inv["salt"] = 1
	_check(p.command_craft("salt_meat"), "salt the meat without fire")
	_until_idle(main, p)
	_check(p.inv["jerky"] == 3, "2 meat + salt -> 3 jerky")

	print("Raft and canoe")
	r.complete("cordage")
	r.complete("raft")
	var shore := _shore_water(w, w.spawn)
	_check(shore.x >= 0, "a shore with water near you")
	var land := Vector2i(-1, -1)
	for n in w.neighbors8(shore):
		if w.is_walkable(n) and not w.find_path(w.spawn, n).is_empty():
			land = n
	_teleport(p, land)
	p.inv["wood"] = 30
	p.inv["rope"] = 4
	_check(p.command_build(O.BOAT_RAFT, shore), "build a raft on the water by the shore")
	_until_idle(main, p)
	_check(w.obj_at(shore) == O.BOAT_RAFT, "the raft floats there")
	# Three followers by you: two fit on a raft.
	var crew: Array[Monkey] = []
	for k in 3:
		var cm: Monkey = main.colony._new_monkey(main.tribes._walkable_near(p.cell), "human")
		cm.tamed = true
		cm.age_days = 80.0
		cm.state = Monkey.State.IDLE
		cm.escort_until = main.clock.total_minutes + Colony.ESCORT_MINUTES
		crew.append(cm)
	p.command_tile(shore)
	_until_idle(main, p)
	_check(p.boat == "raft" and p.cell == shore, "you board the raft")
	_check(crew.filter(func(m: Monkey) -> bool: return m.aboard).size() == 2, "two of your followers get on the raft with you (one doesn't fit)")
	var far_water := _far_water(w, shore, 25)
	_check(far_water.x >= 0, "the river goes on (%s)" % far_water)
	var t0: float = main.clock.total_minutes
	p.command_tile(far_water)
	_until_idle(main, p)
	_check(p.cell == far_water and p.boat == "raft", "you sail down the river")
	var raft_minutes: float = main.clock.total_minutes - t0
	var bank := Vector2i(-1, -1)
	for n in w.neighbors8(p.cell):
		if w.is_walkable(n):
			bank = n
	if bank.x < 0:
		for rr in range(2, 6):
			for n in [p.cell + Vector2i(rr, 0), p.cell + Vector2i(-rr, 0), p.cell + Vector2i(0, rr), p.cell + Vector2i(0, -rr)]:
				if bank.x < 0 and w.is_walkable(n):
					bank = n
	p.command_tile(bank)
	_until_idle(main, p)
	_check(p.boat == "" and w.is_walkable(p.cell), "you step ashore")
	var landed := crew.filter(func(m: Monkey) -> bool: return not m.aboard and m.distance_to_cell(p.cell) <= 3).size()
	_check(landed >= 2, "and the ones on board get off with you (%d by you)" % landed)
	for cm in crew:
		cm.escort_until = 0.0
	_check(_count_obj(w, O.BOAT_RAFT) == 1, "the raft stays on the shore")
	_check(not fa._player_vulnerable(fa.of_species("jaguar")[0]) or p.boat == "", "on the water jaguars can't get you")

	print("Roads")
	r.complete("roads")
	var start := _row(w, p.cell)
	var line := World.line_cells(start, start + Vector2i(5, 0))
	p.inv["stone"] = 10
	w.add_plans(line, World.PLAN_ROAD)
	p.start_plans()
	_until_idle(main, p)
	var paved := 0
	for c in line:
		if w.ground_at(c) == G.ROAD:
			paved += 1
	_check(paved == 6 and p.inv["stone"] == 4, "6 tiles of road for 6 stone (%d)" % paved)
	_teleport(p, line[0])
	t0 = main.clock.total_minutes
	p.command_tile(line[5])
	_until_idle(main, p)
	var road_min: float = main.clock.total_minutes - t0
	_check(road_min < 5.0 / Player.WALK_TILES_PER_MINUTE, "walking on the road is faster (%.1f min for 5 tiles)" % road_min)

	print("Peoples")
	var by_people := {}
	for i in tr.villages.size():
		var v: Dictionary = tr.villages[i]
		var key: String = v.get("people", "selva")
		by_people[key] = by_people.get(key, 0) + 1
		if key != "selva" and Tribes.PEOPLES.has(key):
			var reg := w.region_at(v["center"])
			_check(reg == Tribes.PEOPLES[key]["region"], "%s lives in %s" % [v["name"], WorldGen.region_name(reg)])
	for key in Tribes.PEOPLES.keys():
		if key == "humo":
			continue  # They arrive later, by sea (sea_test).
		var exact: bool = key in ["selva", "ceniza", "agua", "piedra"]
		var n: int = by_people.get(key, 0)
		_check(n == Tribes.PEOPLES[key]["villages"] if exact else n >= 1, "%d settlements of %s" % [n, Tribes.PEOPLES[key]["name"]])
	var minors := 0
	for key in by_people.keys():
		if key.begins_with("menor_"):
			minors += 1
	_check(minors >= 8, "%d minor peoples scattered over the map" % minors)
	var ash := _first(tr, "ceniza")
	var att0: float = tr.villages[ash]["attitude"]
	p.inv["pot_full"] = 1
	tr.gift(ash, "pot_full")
	_check(tr.villages[ash]["attitude"] >= att0 + Tribes.GIFT_ATTITUDE * 2.0, "the ash clans love a pot of water")
	var delta := _first(tr, "agua")
	p.inv["fruit"] = 4
	var salt0: int = p.inv["salt"]
	tr.trade(delta, 0)
	_check(p.inv["salt"] == salt0 + 2 and p.inv["fruit"] == 0, "the Men of the Water trade fruit for salt")
	var stone_lords := _first(tr, "piedra")
	p.inv["meat"] = 4
	var tin0: int = p.inv["tin_ore"]
	tr.villages[stone_lords]["attitude"] = 0.0
	tr.trade(stone_lords, 0)
	_check(p.inv["tin_ore"] == tin0 + 1, "the Stone Lords trade tin")
	tr.villages[stone_lords]["status"] = Tribes.VASSAL
	tin0 = p.inv["tin_ore"]
	tr.daily()
	_check(p.inv["tin_ore"] == tin0 + 1, "as vassals they pay tribute in tin")
	tr.villages[delta]["attitude"] = -100.0
	_check(not tr._wants_raid(delta, main.clock.total_minutes + 1e7), "the Men of the Water don't raid")
	main.clock.total_minutes = 10.0 * 1440.0
	tr.villages[ash]["attitude"] = -100.0
	var far_raid: bool = Vector2(tr.villages[ash]["center"]).distance_to(Vector2(main.colony.base_cell())) > Tribes.RAID_RANGE
	_check(far_raid == not tr._wants_raid(ash, main.clock.total_minutes), "far-away clans don't raid you")

	print("Save")
	var boats := _count_obj(w, O.BOAT_RAFT)
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(_count_obj(again.world, O.BOAT_RAFT) == boats and again.world.ground_at(line[0]) == G.ROAD, "boats and roads restored")
	_check(again.tribes.villages[ash].get("people", "") == "ceniza", "peoples restored")
	SaveGame.delete()

	print("Wildlife all over the continent")
	var far_troops := 0
	var robust_cold := 0
	for t in again.colony.troops.values():
		if Vector2(t["home"]).distance_to(Vector2(again.world.spawn)) > 60.0:
			far_troops += 1
		if t["species"] == "robust" and again.world.region_at(t["home"]) == WorldGen.R.COLD_FOREST:
			robust_cold += 1
	_check(far_troops >= 15, "%d monkey troops far from where you wake up" % far_troops)
	_check(robust_cold >= 1, "a band of Robustos lives in the Fin Verde (%d)" % robust_cold)
	var far_jag: int = again.fauna.of_species("jaguar").filter(func(a: Animal) -> bool: return a.distance_to_cell(again.world.spawn) > 60).size()
	var deer: int = again.fauna.of_species("deer").size()
	var far_boar: int = again.fauna.of_species("boar").filter(func(a: Animal) -> bool: return a.distance_to_cell(again.world.spawn) > 60).size()
	_check(far_jag >= 8 and far_boar >= 40 and deer >= 40, "far away: %d jaguars, %d boars, %d deer" % [far_jag, far_boar, deer])

	print("FAILURES: %d" % failures)
	quit(failures)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)


func _until_idle(main: Node2D, p: Player) -> void:
	for i in 900:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		p.health = 100.0
		main.simulate(1.0)
		if p.state == Player.State.IDLE or p.state == Player.State.DEAD:
			return


func _teleport(p: Player, c: Vector2i) -> void:
	p.cell = c
	p.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	p.state = Player.State.IDLE


func _first(tr: Tribes, key: String) -> int:
	for i in tr.villages.size():
		if tr.villages[i].get("people", "selva") == key:
			return i
	return -1


func _count_obj(w: World, o: int) -> int:
	var n := 0
	for y in w.height:
		for x in w.width:
			if w.obj_at(Vector2i(x, y)) == o:
				n += 1
	return n


func _shore_water(w: World, near: Vector2i) -> Vector2i:
	for rr in range(1, 80):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var c := near + Vector2i(dx, dy)
				if w.can_launch_at(c):
					for n in w.neighbors8(c):
						if w.is_walkable(n) and not w.find_path(near, n).is_empty():
							return c
	return Vector2i(-1, -1)


func _far_water(w: World, from: Vector2i, dist: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	for y in range(from.y - dist - 10, from.y + dist + 10):
		for x in range(from.x - dist - 10, from.x + dist + 10):
			var c := Vector2i(x, y)
			if w.is_navigable(c) and w.obj_at(c) == O.NONE and absi(c.x - from.x) + absi(c.y - from.y) >= dist:
				var p := w.find_water_path(from, c)
				if not p.is_empty():
					return c
	return best


func _row(w: World, near: Vector2i) -> Vector2i:
	for rr in 30:
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var c := near + Vector2i(dx, dy)
				var ok := true
				for k in 6:
					if not w.can_build_at(c + Vector2i(k, 0)) or not w.is_walkable(c + Vector2i(k, 1)):
						ok = false
				if ok and not w.find_path(near, c + Vector2i(0, 1)).is_empty():
					return c
	return near
