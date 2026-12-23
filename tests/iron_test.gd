extends SceneTree
## Headless test for the Iron Age: wheel and carts, waterwheel, lime and
## mortar, iron, smithing, chains, steel, equipment tiers.
##   godot --headless --path . -s tests/iron_test.gd

const O := TileTypes.Obj
const R := WorldGen.R

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(1100)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var r: Research = main.research
	var fa: Fauna = main.fauna
	var col: Colony = main.colony
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9

	print("Iron and limestone are in the mountains")
	var iron := 0
	var wrong := 0
	var lime := 0
	for y in w.height:
		for x in w.width:
			var c := Vector2i(x, y)
			if w.obj_at(c) == O.ORE_IRON:
				iron += 1
				if w.region_at(c) != R.MOUNTAIN and w.region_at(c) != R.RED_LANDS:
					wrong += 1
			elif w.obj_at(c) == O.LIMESTONE:
				lime += 1
	_check(iron > 10 and wrong == 0, "iron ore only in the Icy Mountains and the Red Lands (%d)" % iron)
	_check(lime > 10, "limestone in the mountains and the canyon (%d)" % lime)

	print("Tech chain")
	for t in ["flint_tools", "cordage", "corrals", "palisade", "pottery", "charcoal", "tanning", "bellows", "mining", "copper"]:
		r.complete(t)
	r.see("limestone")
	r.see("iron_ore")
	_check(r.ideas().has("wheel"), "Wheel is an idea")
	r.complete("wheel")
	_check(r.ideas().has("waterwheel") and r.ideas().has("lime"), "Waterwheel and Lime are ideas")
	r.complete("waterwheel")
	_check(r.ideas().has("iron"), "Iron is an idea (copper + waterwheel + iron ore seen)")

	print("Carts")
	var m := col._new_monkey(p.cell, "human")
	m.tamed = true
	m.age_days = 80.0
	m.task = "wood"
	var base_cap := col._capacity(m)
	var boar := fa._new_animal(p.cell, "boar")
	boar.tamed = true
	boar.young = false
	_check(col._capacity(m) == base_cap * 3, "with the wheel and a tamed boar, carts triple the load (%d -> %d)" % [base_cap, col._capacity(m)])

	print("Waterwheel and iron")
	var shore := _shore_water(w, p.cell)
	var land := Vector2i(-1, -1)
	for n in w.neighbors8(shore):
		if w.is_walkable(n):
			land = n
	_teleport(p, land)
	p.inv["wood"] = 40
	p.inv["rope"] = 4
	_check(p.command_build(O.WATERWHEEL, shore), "build a waterwheel in the river")
	_until_idle(main, p)
	_check(w.obj_at(shore) == O.WATERWHEEL, "the wheel turns in the river")
	var furnace := _free_near(w, land, 3, 1)
	w.set_obj(furnace, O.FURNACE)
	_teleport(p, _free_near(w, furnace, 1, 1))
	r.complete("iron")
	p.inv["iron_ore"] = 20
	p.inv["coal"] = 20
	_check(p.command_craft("iron"), "smelt iron by the powered furnace")
	_check(is_equal_approx(float(p._action["total"]), 60.0), "water power halves furnace time (%.0f min)" % float(p._action["total"]))
	_until_idle(main, p)
	_check(p.inv["iron"] == 1, "iron made")
	var far_furnace := _free_near(w, w.spawn, 3, 1)
	if far_furnace.distance_to(Vector2(shore)) > Player.WATER_POWER_RANGE + 2:
		w.set_obj(far_furnace, O.FURNACE)
		_teleport(p, _free_near(w, far_furnace, 1, 1))
		_check(not p.command_craft("iron"), "without a waterwheel nearby, no iron")
		_teleport(p, _free_near(w, furnace, 1, 1))

	print("Smithing")
	r.complete("smithing")
	p.inv["iron"] = 20
	p.inv["leather"] = 10
	for rec in ["iron_tools", "iron_weapons", "iron_armor", "chains"]:
		p.command_craft(rec)
		_until_idle(main, p)
	_check(p.inv["iron_tools"] == 1 and p.inv["iron_weapons"] == 1 and p.inv["iron_armor"] == 1 and p.inv["chains"] == 1,
		"iron tools, weapons, armor and chains")
	_check(is_equal_approx(p.weapon_bonus(), 0.2) and is_equal_approx(p.armor_factor(), 0.5), "iron weapon and armor count")
	p.health = 100.0
	p.hurt(20.0, "test")
	_check(absf(p.health - 90.0) < 0.01, "iron armor halves a hit")
	_check(col.tame_hours() < 24.0, "chains shorten taming (%.0f h)" % col.tame_hours())

	print("Lime and mortar")
	r.complete("lime")
	var kiln := _free_near(w, p.cell, 2, 1)
	w.set_obj(kiln, O.KILN)
	p.inv["limestone"] = 4
	p.inv["charcoal"] = 4
	p.command_craft("lime")
	_until_idle(main, p)
	_check(p.inv["lime"] == 2, "limestone + charcoal in the kiln -> lime")
	var spot := _free_near(w, p.cell, 1, 1)
	p.inv["stone"] = 6
	w.add_plans([spot], O.MORTAR_WALL)
	p.start_plans()
	_until_idle(main, p)
	_check(w.obj_at(spot) == O.MORTAR_WALL and not w.is_climbable(spot), "a mortar wall stands and blocks")
	_check(not (O.MORTAR_WALL in Tribes.FLAMMABLE), "raiders can't burn it")

	print("Steel")
	r.see("kaolin")
	_check(r.ideas().has("steel"), "seeing kaolin gives the idea of Steel")
	r.complete("steel")
	p.inv["iron"] = 4
	p.inv["coal"] = 4
	p.inv["kaolin"] = 2
	p.inv["leather"] = 4
	_teleport(p, _free_near(w, furnace, 1, 1))
	p.command_craft("steel")
	_until_idle(main, p)
	p.command_craft("steel")
	_until_idle(main, p)
	_check(p.inv["steel"] == 2, "steel made (%d)" % p.inv["steel"])
	p.command_craft("steel_weapons")
	_until_idle(main, p)
	_check(is_equal_approx(p.weapon_bonus(), 0.25), "steel weapons are the best")

	print("FAILURES: %d" % failures)
	SaveGame.delete()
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
		p.health = maxf(p.health, 50.0)
		main.simulate(2.0)
		if p.state == Player.State.IDLE or p.state == Player.State.DEAD:
			return


func _teleport(p: Player, c: Vector2i) -> void:
	p.cell = c
	p.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	p.state = Player.State.IDLE


func _shore_water(w: World, near: Vector2i) -> Vector2i:
	for rr in range(1, 90):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var c := near + Vector2i(dx, dy)
				if w.can_launch_at(c):
					return c
	return Vector2i(-1, -1)


func _free_near(w: World, c: Vector2i, r: int, min_r := 0) -> Vector2i:
	for rr in range(min_r, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var n := c + Vector2i(dx, dy)
				if w.can_build_at(n):
					return n
	return c
