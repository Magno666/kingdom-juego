extends SceneTree
## Headless test for the later eras and the sea: steam, industrial and modern
## techs (steam engine, steamship, mass steel, rifle, dynamite, electricity,
## machine gun), the open sea (only seagoing ships), the Thousand Islands and
## the Children of Smoke.
##   godot --headless --path . -s tests/sea_test.gd

const O := TileTypes.Obj
const G := TileTypes.Ground

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(3131)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var tr: Tribes = main.tribes
	var r: Research = main.research
	var col: Colony = main.colony
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	tr.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in main.fauna.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9

	print("The Thousand Islands")
	_check(w.islands.size() >= 6, "%d islands in the Bitter Sea" % w.islands.size())
	var isl: Vector2i = w.islands[0][0]
	_check(w.region_at(isl) == WorldGen.R.SEA and w.ground_at(isl) != G.WATER, "an island is land in the middle of the sea")
	var isles := tr.villages.filter(func(v: Dictionary) -> bool: return v["people"] == "islas")
	_check(isles.size() >= 6, "the Kingdom of the Thousand Islands: %d settlements on the islands" % isles.size())
	_check(tr.knowledge.age_of("islas") == 2, "they know iron")
	var on_island := true
	for v in isles:
		var c: Vector2i = v["center"]
		if w.region_at(c) != WorldGen.R.SEA:
			on_island = false
	_check(on_island, "every one of their settlements is on an island")

	print("The open sea")
	var coast := _coast(w)
	_check(coast.x >= 0, "a beach facing the sea")
	var sea_cell := coast + Vector2i(6, 0)
	while w.region_at(sea_cell) != WorldGen.R.SEA and sea_cell.x < w.width - 1:
		sea_cell.x += 1
	sea_cell.x += 4
	_teleport(p, coast)
	p.boat = "canoe"
	p.cell = coast + Vector2i(1, 0)
	p.inv["compass"] = 1
	p.command_tile(sea_cell)
	_check(p._path.is_empty(), "a canoe doesn't go out on the open sea")
	p.boat = "sail"
	p.inv["compass"] = 0
	p.command_tile(sea_cell)
	_check(p._path.is_empty(), "a sailing ship without a compass: you don't dare")
	p.inv["compass"] = 1
	p.command_tile(sea_cell)
	_check(not p._path.is_empty(), "a sailing ship with a compass sails out")
	_check(Player.BOAT_SPEED["steam"] > Player.BOAT_SPEED["sail"] and Player.BOAT_SPEED["sail"] > Player.BOAT_SPEED["canoe"], "steam beats sail beats canoe")
	p.boat = ""
	p._path.clear()
	p.state = Player.State.IDLE

	print("New techs")
	for t in ["navigation", "gears", "steam_engine", "steamship", "mass_steel", "rifle", "dynamite", "electricity", "machine_gun"]:
		_check(r.techs.has(t), "tech: %s" % r.tech_name(t))
	_check(Player.BUILD_TECH[O.BOAT_SAIL] == "navigation" and Player.BUILD_TECH[O.STEAM_ENGINE] == "steam_engine", "the sailing ship and the steam engine need their techs")
	var spot := _free_near(w, w.spawn + Vector2i(6, 6), 8)
	_check(not w.powered(spot, Player.WATER_POWER_RANGE), "no power here")
	w.set_obj(spot + Vector2i(2, 0), O.STEAM_ENGINE)
	_check(w.powered(spot, Player.WATER_POWER_RANGE), "a steam engine gives the furnaces power without a river")
	p.inv["rifle"] = 1
	p.inv["gunpowder"] = 5
	_check(p.has_gun() and p.hunt_range() == Player.RIFLE_RANGE, "a rifle shoots farther than the arquebus")
	var base := tr.conquest.your_strength()
	p.inv["machine_gun"] = 1
	_check(tr.conquest.your_strength() > base, "a machine gun makes your army stronger")
	var miner := col._new_monkey(_free_near(w, w.spawn, 4), "human")
	miner.task = "stone"
	var slow := col._work_minutes(miner)
	r.complete("dynamite")
	_check(is_equal_approx(col._work_minutes(miner), slow * 0.5), "dynamite: miners dig twice as fast")
	r.complete("steam_engine")
	_check(tr.knowledge.your_age() == 4, "with the steam engine you're in the steam age")

	print("Boarding a ship with your fleet")
	var dock := Vector2i(-1, -1)
	var dock2 := Vector2i(-1, -1)
	var pier := Vector2i(-1, -1)
	for rr in range(2, 120):
		if dock.x >= 0:
			break
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var c := w.spawn + Vector2i(dx, dy)
				if dock.x >= 0 or not w.in_bounds(c) or not w.can_launch_at(c):
					continue
				for n in w.neighbors8(c):
					if dock2.x < 0 and w.can_launch_at(n):
						dock2 = n
				for n in w.neighbors8(c):
					if pier.x < 0 and w.is_walkable(n):
						pier = n
				if dock2.x >= 0 and pier.x >= 0:
					dock = c
				else:
					dock2 = Vector2i(-1, -1)
					pier = Vector2i(-1, -1)
	if dock.x >= 0:
		w.set_obj(dock, O.BOAT_SAIL)
		w.set_obj(dock2, O.BOAT_SAIL)
		p.cell = pier
		p.position = Vector2(pier) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
		p.state = Player.State.IDLE
		# 25 of your army by you: one ship isn't enough (20), the second one comes.
		var crew: Array[Monkey] = []
		for k in 25:
			var cm: Monkey = col._new_monkey(pier, "human")
			cm.tamed = true
			cm.age_days = 80.0
			cm.state = Monkey.State.IDLE
			cm.escort_until = main.clock.total_minutes + Colony.ESCORT_MINUTES
			crew.append(cm)
		p.command_tile(dock)
		for i in 60:
			main.simulate(1.0)
			if p.boat != "":
				break
		_check(p.boat == "sail" and p.fleet.size() == 1, "you board your sailing ship and your second ship takes the rest of your army")
		_check(crew.filter(func(m: Monkey) -> bool: return m.aboard).size() == 25, "all 25 get on (%d)" % crew.filter(func(m: Monkey) -> bool: return m.aboard).size())
		p.command_tile(pier)
		for i in 60:
			main.simulate(1.0)
			if p.boat == "":
				break
		var sails := 0
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				if w.in_bounds(dock + Vector2i(dx, dy)) and w.obj_at(dock + Vector2i(dx, dy)) == O.BOAT_SAIL:
					sails += 1
		_check(p.boat == "" and p.fleet.is_empty() and sails == 2, "ashore, both ships stay by the shore (%d)" % sails)
		for cm in crew:
			col.monkeys.erase(cm)
			cm.queue_free()

	print("The Children of Smoke")
	var before := tr.villages.size()
	tr.powers._smoke()
	var smoke := tr.villages.filter(func(v: Dictionary) -> bool: return v["people"] == "humo")
	_check(tr.powers.smoke_arrived and smoke.size() >= 2, "they land with %d fortified ports" % smoke.size())
	var on_coast := true
	for v in smoke:
		if float((v["center"] as Vector2i).x) < w.width * 0.8:
			on_coast = false
	_check(on_coast, "on the east coast")
	_check(tr.knowledge.age_of("humo") == 4 and tr.knowledge.power("humo") > tr.knowledge.power("falso_dios"), "they know more than anyone (steam)")
	_check(main.plagues.active.has("fever"), "they brought a fever")
	tr.powers._smoke()
	_check(tr.villages.size() == before + smoke.size(), "they arrive only once")

	print("Old saves get the islands")
	var d := w.save_state()
	d.erase("islands")
	var w2 := World.new()
	root.add_child(w2)
	w2.load_state(d)
	_check(w2.islands.size() == w.islands.size(), "loading a save without islands adds the same islands")
	w2.queue_free()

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


## A walkable tile with the sea right to its east.
func _coast(w: World) -> Vector2i:
	for y in range(w.height / 3, w.height * 2 / 3):
		for x in range(int(w.width * 0.85), w.width - 2):
			var c := Vector2i(x, y)
			if w.is_walkable(c) and w.ground_at(c + Vector2i(1, 0)) == G.WATER and w.is_navigable(c + Vector2i(1, 0)):
				var ok := true
				for k in range(1, 30):
					if not w.is_navigable(c + Vector2i(k, 0)):
						ok = false
						break
				if ok:
					return c
	return Vector2i(-1, -1)


func _free_near(w: World, c: Vector2i, r: int) -> Vector2i:
	for rr in range(0, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var n := c + Vector2i(dx, dy)
				if w.is_walkable(n) and w.obj_at(n) == O.NONE:
					return n
	return c
