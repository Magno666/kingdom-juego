extends SceneTree
## Headless test for the Bronze Age: strange rocks, Mining, kiln and
## charcoal, bellows, furnace, copper, copper tools, tin, bronze, weapons.
##   godot --headless --path . -s tests/bronze_test.gd

const O := TileTypes.Obj

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(3000)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var r: Research = main.research
	var fa: Fauna = main.fauna
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9

	print("Ores on the map")
	var copper: Array[Vector2i] = []
	var tin: Array[Vector2i] = []
	for y in w.height:
		for x in w.width:
			var c := Vector2i(x, y)
			if w.obj_at(c) == O.ORE_COPPER:
				copper.append(c)
			elif w.obj_at(c) == O.ORE_TIN:
				tin.append(c)
	_check(copper.size() >= 4, "copper ore in the mountains (%d)" % copper.size())
	_check(tin.size() >= 1 and tin.size() < copper.size() / 2, "tin is much scarcer than copper (%d)" % tin.size())
	var in_mountain := true
	for c in copper:
		var reg := w.region_at(c)
		if reg != WorldGen.R.MOUNTAIN and reg != WorldGen.R.FAR_MOUNTAIN:
			in_mountain = false
	_check(in_mountain, "copper only in the mountains (not at hand in the jungle)")
	var far_only := true
	for c in tin:
		if w.region_at(c) != WorldGen.R.FAR_MOUNTAIN:
			far_only = false
	_check(far_only, "tin only in the Far Mountain")
	var far := true
	for c in tin:
		if Vector2(c).distance_to(Vector2(w.spawn)) <= 30.0:
			far = false
	_check(far, "tin is far from where you wake up")

	print("Strange rock before Mining")
	var ore := _reachable(w, p.cell, copper)
	_teleport(p, _free_near(w, ore, 1, 1))
	p.command_tile(ore)
	_until_idle(main, p)
	_check(p.inv["copper_ore"] == 0, "without Mining you get nothing from it")
	_check(r.seen.has("strange_rock") and r.ideas().has("mining") == r.has("flint_tools"), "it gives the idea of Mining")
	r.complete("flint_tools")
	_check(r.ideas().has("mining"), "Mining is an idea once you have flint tools")
	r.complete("mining")
	main._recognize_ores()
	p.command_tile(ore)
	_until_idle(main, p)
	_check(p.inv["copper_ore"] >= 1, "with Mining you dig copper ore (%d)" % p.inv["copper_ore"])
	_check(r.seen.has("copper_ore"), "and you recognize it")

	print("Charcoal")
	for t in ["pottery", "charcoal", "tanning", "bellows"]:
		r.complete(t)
	var camp := _free_near(w, p.cell, 4, 2)
	p.inv["clay"] = 20
	p.inv["stone"] = 20
	p.inv["wood"] = 30
	_check(not p.command_craft("charcoal"), "charcoal needs a kiln nearby")
	var kiln := _free_near(w, p.cell, 2, 1)
	w.set_obj(kiln, O.KILN)
	_check(p.command_craft("charcoal"), "craft charcoal by the kiln")
	_until_idle(main, p)
	p.command_craft("charcoal")
	_until_idle(main, p)
	_check(p.inv["charcoal"] == 4, "4 wood -> 2 charcoal, twice (%d)" % p.inv["charcoal"])

	print("Copper")
	_check(r.ideas().has("copper"), "Copper smelting is an idea (ore seen + mining + kiln + bellows)")
	p.inv["copper_ore"] = 10
	p.inv["charcoal"] = 12
	p.command_research("copper")
	_until_idle(main, p)
	_check(r.has("copper"), "Copper smelting learned")
	var furnace := _free_near(w, p.cell, 2, 1)
	w.set_obj(furnace, O.FURNACE)
	p.command_craft("copper")
	_until_idle(main, p)
	p.command_craft("copper")
	_until_idle(main, p)
	_check(p.inv["copper"] == 2, "copper ore + charcoal in the furnace -> copper (%d)" % p.inv["copper"])
	p.command_craft("copper_tools")
	_until_idle(main, p)
	_check(p.inv["copper_tools"] == 1, "copper tools made")
	var tree := Vector2i(-1, -1)
	for n in range(1, 15):
		for dy in range(-n, n + 1):
			for dx in range(-n, n + 1):
				var c := p.cell + Vector2i(dx, dy)
				if tree.x < 0 and w.obj_at(c) == O.TREE and not w.find_path(p.cell, _free_near(w, c, 1, 1)).is_empty():
					tree = c
	p.command_tile(tree)
	for i in 300:
		main.simulate(1.0)
		if p.state == Player.State.ACTING:
			break
	_check(is_equal_approx(float(p._action.get("total", 0.0)), Player.ACTION_MINUTES["chop"] * Player.COPPER_CHOP_FACTOR),
		"copper axe chops much faster (%.0f min)" % float(p._action.get("total", 0.0)))
	_until_idle(main, p)

	print("Bronze")
	r.see("tin_ore")
	_check(r.ideas().has("bronze"), "seeing tin gives the idea of Bronze")
	p.inv["copper"] = 6
	p.inv["tin_ore"] = 3
	p.inv["charcoal"] = 6
	r.complete("bronze")
	_teleport(p, _free_near(w, furnace, 1, 1))
	p.command_craft("tin")
	_until_idle(main, p)
	p.command_craft("bronze")
	_until_idle(main, p)
	_check(p.inv["bronze"] == 2, "copper + tin -> bronze (%d)" % p.inv["bronze"])
	var before: int = main.tribes.intimidation()
	p.command_craft("bronze_weapons")
	_until_idle(main, p)
	_check(p.inv["bronze_weapons"] == 1 and main.tribes.intimidation() >= before + 10, "bronze weapons add intimidation")
	# Your people by you carry the rest of your weapons and armor: they scare more and fight better.
	var soldier: Monkey = main.colony._new_monkey(p.cell, "human")
	soldier.tamed = true
	soldier.age_days = 80.0
	var bare: int = main.tribes.intimidation()
	var bare_str: int = main.tribes.conquest.your_strength()
	p.inv["bronze_weapons"] = 2
	p.inv["leather_armor"] = 2
	_check(main.tribes.intimidation() > bare, "an armed and armored person with you scares more (%d -> %d)" % [bare, main.tribes.intimidation()])
	_check(main.tribes.conquest.your_strength() > bare_str, "and fights better (%d -> %d)" % [bare_str, main.tribes.conquest.your_strength()])
	main.colony.monkeys.erase(soldier)
	soldier.queue_free()
	p.inv["bronze_weapons"] = 1
	p.inv["leather_armor"] = 0

	print("Save")
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.player.inv["bronze_weapons"] == 1 and again.world.obj_at(furnace) == O.FURNACE, "bronze age restored")
	SaveGame.delete()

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
		main.simulate(2.0)
		if p.state == Player.State.IDLE or p.state == Player.State.DEAD:
			return


func _teleport(p: Player, c: Vector2i) -> void:
	p.cell = c
	p.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	p.state = Player.State.IDLE


func _reachable(w: World, from: Vector2i, cells: Array[Vector2i]) -> Vector2i:
	for c in cells:
		for n in w.neighbors8(c):
			if w.is_walkable(n):
				return c
	return cells[0]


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
