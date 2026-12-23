extends SceneTree
## Headless test for new map resources, research, crafting and save/load.
##   godot --headless --path . -s tests/research_save_test.gd

const O := TileTypes.Obj
const G := TileTypes.Ground

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(777)
	var main: Node2D = await _spawn_main()
	var p: Player = main.player
	var w: World = main.world
	var r: Research = main.research
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))

	print("Map resources")
	var counts := {O.FLINT: 0, O.CLAY: 0, O.VINE: 0, O.HERB: 0}
	for y in w.height:
		for x in w.width:
			var o := w.obj_at(Vector2i(x, y))
			if counts.has(o):
				counts[o] += 1
	_check(counts[O.FLINT] > 5, "flint on river banks (%d)" % counts[O.FLINT])
	_check(counts[O.CLAY] > 5, "clay pits in the mud (%d)" % counts[O.CLAY])
	_check(counts[O.VINE] > 10, "vines in the forest (%d)" % counts[O.VINE])
	_check(counts[O.HERB] > 2, "herbs, rare (%d)" % counts[O.HERB])

	print("Collect")
	var vine := _nearest(w, p.cell, O.VINE)
	p.command_tile(vine)
	_until_idle(main, p)
	_check(p.inv["fiber"] == World.START_AMOUNT[O.VINE], "picked fiber from a vine (%d)" % p.inv["fiber"])
	_check(r.seen.has("fiber"), "fiber counts as seen")

	print("Research")
	_check(r.ideas().has("cordage"), "seeing fiber gives the idea of Cordage")
	_check(not r.ideas().has("basketry"), "Basketry needs Cordage first")
	_check(not r.ideas().has("pottery") or r.seen.has("clay"), "no pottery idea without seeing clay")
	p.inv["fiber"] = 20
	_check(p.command_research("cordage"), "start researching Cordage")
	_check(p.inv["fiber"] == 16, "cost paid up front")
	main.simulate(60.0)
	p.command_tile(p.cell + Vector2i(1, 0))  # interrupt
	_until_idle(main, p)
	var part := r.fraction("cordage")
	_check(part > 0.2 and part < 1.0, "interrupted research keeps progress (%d%%)" % int(part * 100))
	_check(p.command_research("cordage"), "resume without paying again")
	_check(p.inv["fiber"] == 16, "resume is free")
	_until_idle(main, p)
	_check(r.has("cordage"), "Cordage learned")
	_check(r.ideas().has("basketry"), "Basketry is now an idea")

	print("Crafting")
	_check(p.command_craft("rope"), "craft rope")
	_until_idle(main, p)
	_check(p.inv["rope"] == 1 and p.inv["fiber"] == 13, "rope made from 3 fiber")

	print("Flint tools")
	r.complete("flint_tools")
	var tree := _nearest(w, p.cell, O.TREE)
	p.command_tile(tree)
	for i in 400:
		main.simulate(1.0)
		if p.state == Player.State.ACTING:
			break
	_check(is_equal_approx(float(p._action.get("total", 0.0)), Player.ACTION_MINUTES["chop"] * Player.FLINT_CHOP_FACTOR),
		"stone axe halves chop time")
	_until_idle(main, p)

	print("Pottery and water")
	r.complete("pottery")
	p.inv["clay"] = 3
	_check(not p.command_craft("pot"), "a pot needs a fire nearby")
	var spot := Vector2i(-1, -1)
	for n in w.neighbors8(p.cell):
		if w.can_build_at(n):
			spot = n
	w.set_obj(spot, O.FIRE)
	_check(p.command_craft("pot"), "craft a pot by the fire")
	_until_idle(main, p)
	_check(p.inv["pot_empty"] == 1, "got an empty pot")
	var water := Vector2i(-1, -1)
	for y in w.height:
		for x in w.width:
			var c := Vector2i(x, y)
			if w.ground_at(c) == G.WATER and (water.x < 0 or c.distance_squared_to(p.cell) < water.distance_squared_to(p.cell)):
				water = c
	p.thirst = 30.0
	p.command_tile(water)
	_until_idle(main, p)
	_check(p.inv["pot_full"] == 1 and p.inv["pot_empty"] == 0, "pots refill after drinking at the river")
	p.thirst = 40.0
	p.drink_pot()
	_check(p.thirst > 70.0 and p.inv["pot_full"] == 0, "drink from the pot anywhere")

	print("Herbs")
	r.complete("herbalism")
	p.inv["herbs"] = 2
	p.command_craft("salve")
	_until_idle(main, p)
	p.health = 50.0
	p.use_salve()
	_check(p.health >= 79.0, "salve heals")

	print("Save and load")
	var col: Colony = main.colony
	col._tame(col.monkeys[0])
	var stump := _nearest(w, p.cell, O.TREE)
	w.set_obj(stump, O.STUMP)
	p.inv["wood"] = 7
	var minutes: float = main.clock.total_minutes
	var cell := p.cell
	var monkeys := col.monkeys.size()
	main.tribes.said.emit("El emisario escupe al suelo: «Lo lamentarás». Sus guerreros vendrán.")
	var said_day: int = main.clock.day()
	_check(main.hud.history.back()["t"].contains("guerreros") and main.hud.history.back()["d"] == said_day, "messages go to the log with their day")
	_check(Hud.is_alert(main.hud.history.back()["t"]), "a threat is marked as a warning")
	main.hud.open_history()
	_check(main.hud._popup.visible and main.hud._popup_title.text == "Bitácora", "the log opens")
	main.hud._popup.visible = false
	_check(main.save_game(), "game saved")
	main.queue_free()
	await process_frame
	var again: Node2D = await _spawn_main()
	_check(absf(again.clock.total_minutes - minutes) < 5.0, "clock restored (%.0f vs %.0f)" % [again.clock.total_minutes, minutes])
	_check(again.player.cell == cell and again.player.inv["wood"] == 7, "player restored")
	_check(again.player.inv["rope"] == 1, "inventory items restored")
	_check(again.world.obj_at(stump) == O.STUMP, "map changes restored")
	_check(again.world.obj_at(spot) == O.FIRE and again.world.fires.has(spot), "built fire restored")
	_check(again.research.has("cordage") and again.research.has("pottery"), "research restored")
	_check(again.colony.monkeys.size() == monkeys, "monkeys restored (%d)" % again.colony.monkeys.size())
	_check(again.colony.tamed_monkeys().size() == 1, "tamed monkey restored")
	_check(again.fog.state_at(water) != FogOfWar.UNSEEN, "explored map restored")
	var kept: Array = again.hud.history.filter(func(e: Dictionary) -> bool: return e["t"].contains("guerreros"))
	_check(kept.size() == 1, "the log is kept with the save")
	again.simulate(120.0)
	_check(again.player.state != Player.State.DEAD, "loaded game keeps running")

	print("New game")
	again._on_player_died()
	_check(not SaveGame.exists(), "death deletes the save")

	SaveGame.delete()
	print("FAILURES: %d" % failures)
	quit(failures)


func _spawn_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	return main


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)


func _until_idle(main: Node2D, p: Player) -> void:
	for i in 600:
		p.thirst = maxf(p.thirst, 50.0)
		p.hunger = maxf(p.hunger, 50.0)
		p.energy = maxf(p.energy, 50.0)
		main.simulate(2.0)
		if p.state == Player.State.IDLE or p.state == Player.State.DEAD:
			return


func _nearest(w: World, from: Vector2i, o: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_len := 1 << 30
	for y in w.height:
		for x in w.width:
			var c := Vector2i(x, y)
			if w.obj_at(c) != o or c.distance_squared_to(from) > 30 * 30:
				continue
			for n in w.neighbors8(c):
				if w.is_walkable(n):
					var path := w.find_path(from, n)
					if not path.is_empty() and path.size() < best_len:
						best_len = path.size()
						best = c
	return best
