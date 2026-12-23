extends SceneTree
## Headless test for the second batch of Stone Age techs: bow, smoking,
## tanning/armor, whistle, totem, agriculture and corrals (boar taming).
##   godot --headless --path . -s tests/stone_age_test.gd

const O := TileTypes.Obj
const S := Animal.State

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(31337)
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
	fa.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = S.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9
	for t in ["flint_tools", "cordage", "spear"]:
		r.complete(t)

	print("Tech tree")
	r.see("hide")
	r.see("meat")
	r.see("bone")
	r.see("seeds")
	r.see("boar")
	var ideas := r.ideas()
	for t in ["bow", "smoking", "tanning", "whistle", "cult", "agriculture", "corrals"]:
		_check(ideas.has(t), "idea available: %s" % r.tech_name(t))
	for t in ["bow", "smoking", "tanning", "whistle", "cult", "agriculture", "corrals"]:
		r.complete(t)

	print("Bow")
	_check(p.hunt_range() == Player.BOW_RANGE, "bow reaches %d tiles" % p.hunt_range())

	print("Smoking and tanning")
	var fire := _free_near(w, p.cell, 2, 1)
	w.set_obj(fire, O.FIRE)
	p.inv["meat"] = 4
	_check(p.command_craft("jerky"), "smoke meat by the fire")
	_until_idle(main, p)
	_check(p.inv["jerky"] == 2 and p.inv["meat"] == 2, "2 meat -> 2 jerky")
	p.inv["meat"] = 0
	p.inv["fruit"] = 0
	p.hunger = 40.0
	_teleport(p, _free_near(w, p.cell, 30, 20))
	p.eat()
	_check(p.inv["jerky"] == 1 and p.hunger > 65.0, "jerky is eaten anywhere")
	var day: int = main.clock.day()
	while main.clock.day() == day:
		_keep_alive(p)
		main.simulate(20.0)
	_check(p.inv["jerky"] == 1, "jerky does not rot")
	p.inv["hide"] = 6
	p.inv["rope"] = 1
	p.command_craft("leather")
	_until_idle(main, p)
	p.command_craft("leather")
	_until_idle(main, p)
	p.command_craft("leather")
	_until_idle(main, p)
	_check(p.inv["leather"] == 3, "6 hides -> 3 leather")
	p.command_craft("leather_armor")
	_until_idle(main, p)
	_check(p.inv["leather_armor"] == 1, "leather armor made")
	p.health = 100.0
	p.hurt(20.0, "test")
	_check(absf(p.health - 86.0) < 0.01, "armor takes 30%% off a hit (health %.0f)" % p.health)

	print("Agriculture")
	var field := World.line_cells(_row_start(w, p.cell), _row_start(w, p.cell) + Vector2i(2, 0))
	p.inv["seeds"] = 3
	var planted := w.add_plans(field, World.PLAN_PLANT)
	p.start_plans()
	_until_idle(main, p)
	var bushes := 0
	for c in field:
		if w.obj_at(c) == O.BUSH:
			bushes += 1
	_check(planted == 3 and bushes == 3 and p.inv["seeds"] == 0, "3 seeds sown in a row (%d bushes)" % bushes)
	_check(w.amount_at(field[0]) == 0, "a fresh plant has no fruit yet")
	w.advance(World.PLANT_GROW_MINUTES + 1.0)
	_check(w.amount_at(field[0]) == World.BUSH_FRUIT, "after 3 days it bears fruit")
	var seeds := 0
	for k in 20:
		p.inv["seeds"] = 0
		w.set_amount(field[k % 3], World.BUSH_FRUIT)
		_teleport(p, _free_near(w, field[k % 3], 1, 1))
		p.command_tile(field[k % 3])
		_until_idle(main, p)
		seeds += p.inv["seeds"]
	_check(seeds > 4 and seeds < 16, "picking fruit sometimes gives a seed (%d in 20)" % seeds)

	print("Whistle")
	# Somewhere 6+ tiles away with a direct way to you (not across a river).
	var spot := _free_near(w, p.cell, 12, 9)
	var found := false
	for rr in range(6, 13):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var c := p.cell + Vector2i(dx, dy)
				if found or maxi(absi(dx), absi(dy)) != rr or not w.can_build_at(c):
					continue
				var path := w.find_climb_path(c, p.cell)
				if not path.is_empty() and path.size() <= rr + 4:
					spot = c
					found = true
	for k in 4:
		var m := col._new_monkey(spot)
		m.tamed = true
		m.state = Monkey.State.IDLE
		m.age_days = 40.0
	var worker: Monkey = col.tamed_monkeys()[0]
	worker.task = "fruit"
	_check(col.free_count() == 3 and col.whistle("", true) == 3 and worker.escort_until <= main.clock.total_minutes, "only the free: the one picking fruit stays at work")
	col.release_escort()
	worker.task = ""
	_check(col.whistle() == 4, "4 monkeys answer the whistle")
	_sim(main, p, 60.0)
	var close := 0
	for m in col.tamed_monkeys():
		if m.distance_to_cell(p.cell) <= 3:
			close += 1
	_check(close >= 3, "they come and escort you (%d close)" % close)
	# Working around you: they pick the bushes near you and bring you the fruit.
	for k in 4:
		var bc := _free_near(w, p.cell + Vector2i(3 + k, 2), 2, 1)
		w.set_obj(bc, O.BUSH)
		w.set_amount(bc, World.BUSH_FRUIT)
	p.inv["fruit"] = 0
	_check(col.can_work_here() == 4 and col.work_here() == 4, "one button: the followers work around you")
	var fol: Monkey = col.tamed_monkeys()[1]
	var jobs := {}
	for m in col.tamed_monkeys():
		jobs[m.task] = true
	_check(jobs.size() >= 3, "each does something it can, spread over the jobs (%s)" % [jobs.keys()])
	_check(col.home_of(fol) == p.cell, "their home is wherever you are")
	_sim(main, p, 300.0)
	_check(p.inv["fruit"] > 0 or p.inv.get("wood", 0) > 0, "they bring you what they gather (%d fruit)" % p.inv["fruit"])
	_check(fol.escort_until > main.clock.total_minutes, "and they still walk with you (they fight by your side)")
	_check(p.inv["fruit"] > 0 or p.inv.get("wood", 0) > 0, "what they gather goes straight to your stock")
	# Your army in Jobs, like a base.
	var A := Colony.ARMY
	var follow0 := col.task_count(Colony.ARMY_FOLLOW, A)
	var fruit0 := col.task_count("fruit", A)
	col.change_task("fruit", -1, A)
	_check(col.task_count("fruit", A) == fruit0 - 1 and col.task_count(Colony.ARMY_FOLLOW, A) == follow0 + 1, "army: one fruit picker back to escorting you")
	col.change_task("wood", 1, A)
	_check(col.task_count(Colony.ARMY_FOLLOW, A) == follow0 and col.task_count("wood", A) >= 1, "army: an escort set to wood around you")
	_check(col.army_status().contains("Te siguen 4"), "army status: %s" % col.army_status())
	# Everyone busy: + on a job takes one from the busiest job.
	var busy_before := col.task_count("build", A)
	var escorts := col.task_count(Colony.ARMY_FOLLOW, A)
	for k in escorts:
		col.change_task("fruit", 1, A)
	var other := ""
	for job in ["wood", "fiber", "stone", "plants", "build"]:
		if other == "" and col.followers().any(func(x: Monkey) -> bool: return x.can_do(job) and x.task != job):
			other = job
	if col.task_count(Colony.ARMY_FOLLOW, A) == 0 and other != "":
		busy_before = col.task_count(other, A)
		col.change_task(other, 1, A)
		_check(col.task_count(other, A) == busy_before + 1, "army: all busy, + on %s takes one from another job" % other)
		col.change_task(other, -1, A)
	for k in escorts:
		col.change_task("fruit", -1, A)
	# A plan left by you: your army builds it.
	var fire_c := Vector2i(-1, -1)
	for rr in range(2, 8):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var fc := p.cell + Vector2i(dx, dy)
				if fire_c.x < 0 and w.can_build_at(fc) and not w.find_path(p.cell, fc + Vector2i(1, 0)).is_empty() and w.is_walkable(fc + Vector2i(1, 0)):
					fire_c = fc
	w.plans[fire_c] = O.FIRE
	p.inv["wood"] = p.inv.get("wood", 0) + 20
	p.inv["stone"] = p.inv.get("stone", 0) + 10
	var mason := col._new_monkey(p.cell, "human")
	mason.tamed = true
	mason.age_days = 80.0
	mason.state = Monkey.State.IDLE
	mason.escort_until = main.clock.total_minutes + Colony.ESCORT_MINUTES
	var builders_here := col.army_builds_here()
	for i in 300:
		main.simulate(2.0)
		if w.obj_at(fire_c) == O.FIRE:
			break
	_check(builders_here >= 1 and w.obj_at(fire_c) == O.FIRE, "your army builds a plan you leave by you (%d builders)" % builders_here)
	mason.escort_until = 0.0
	mason.away = false
	mason.task = ""
	main.hud.open_tasks_for(Colony.ARMY)
	_check(main.hud._task_counts.has(Colony.ARMY_FOLLOW) and main.hud._task_counts.has("wood"), "the Jobs window opens your army like a base")
	main.hud.open_tasks_for(Vector2i(-1, -1))
	var here := p.cell
	_check(col.leave_here(true) == 1 and col.working_here_count(true) == 1, "leave one working here")
	var left: Monkey = null
	for m in col.tamed_monkeys():
		if m.anchor.x >= 0:
			left = m
	_check(left != null and col.home_of(left) == here and left.escort_until <= main.clock.total_minutes, "it stays working at that spot, not following")
	col.whistle()
	_check(left.anchor.x < 0 and not left.away and left.escort_until > main.clock.total_minutes, "a whistle brings it back to you")
	col.work_here()
	col.release_escort()
	_check(fol.task == "" and not fol.away, "back to work: they're free again at their base")

	print("Totem")
	var before := col.tame_hours()
	w.set_obj(_free_near(w, p.cell, 3, 2), O.TOTEM)
	_check(col.tame_hours() < before, "a totem shortens taming (%.0f -> %.0f h)" % [before, col.tame_hours()])

	print("Corral")
	var herd_id: int = fa.herds.keys()[0]
	var home: Vector2i = fa.herds[herd_id]["home"]
	var corral := _free_near(w, home, 3, 1)
	w.set_obj(corral, O.CORRAL)
	_check(fa.corrals.has(corral), "fauna knows the corral")
	p.inv["fruit"] = 3
	_check(fa.corral_action(corral) == "bait_corral", "empty corral asks for bait")
	w.set_amount(corral, Player.CORRAL_BAIT)
	_teleport(p, _free_near(w, corral, 14, 10))
	_set_hour(main, 9.0)
	var caught := 0
	for i in 1500:
		_keep_alive(p)
		main.simulate(2.0)
		caught = fa.captives_in(corral).size()
		if caught > 0:
			break
	_check(caught > 0, "boars smelled the fruit and got penned (%d)" % caught)
	p.inv["fruit"] = 30
	fa.feed_corral(corral)
	_check(fa.tamed_animals().is_empty(), "too early: still wild")
	_sim(main, p, Fauna.CORRAL_TAME_HOURS * 60.0 + 20.0)
	fa.feed_corral(corral)
	var tame := fa.tamed_animals().size()
	_check(tame == caught, "after 2 days they eat from your hand (%d)" % tame)
	var mom: Animal = fa.tamed_animals()[0]
	mom.female = true
	mom.young = false
	var dad: Animal = fa.tamed_animals()[-1]
	if dad == mom:
		dad = fa._new_animal(mom.cell, "boar")
		dad.tamed = true
	dad.female = false
	dad.young = false
	var n0 := fa.tamed_animals().size()
	mom.pregnant_days = 1
	p.inv["fruit"] = 50
	fa.daily()
	_check(fa.tamed_animals().size() > n0, "a sow gives birth to piglets (%d -> %d)" % [n0, fa.tamed_animals().size()])
	var meat0: int = p.inv["meat"]
	fa.slaughter(dad)
	_check(p.inv["meat"] == meat0 + 4, "slaughtering a tamed boar gives meat")

	print("Save and load")
	var tamed_n := fa.tamed_animals().size()
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.fauna.tamed_animals().size() == tamed_n, "tamed boars restored (%d)" % again.fauna.tamed_animals().size())
	_check(again.research.has("corrals") and again.world.totems.size() == 1, "techs and totem restored")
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
		main.simulate(5.0)
		minutes -= 5.0


func _until_idle(main: Node2D, p: Player) -> void:
	for i in 800:
		_keep_alive(p)
		main.simulate(2.0)
		if p.state == Player.State.IDLE or p.state == Player.State.DEAD:
			return


func _set_hour(main: Node2D, h: float) -> void:
	var c: GameClock = main.clock
	c.total_minutes = (c.day() - 1) * 1440.0 + h * 60.0


func _teleport(p: Player, c: Vector2i) -> void:
	p.cell = c
	p.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	p.state = Player.State.IDLE


func _row_start(w: World, near: Vector2i) -> Vector2i:
	for r in 20:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				var ok := true
				for k in 3:
					if not w.can_build_at(c + Vector2i(k, 0)) or not w.is_walkable(c + Vector2i(k, 1)):
						ok = false
				if ok and not w.find_path(near, c + Vector2i(0, 1)).is_empty():
					return c
	return near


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
