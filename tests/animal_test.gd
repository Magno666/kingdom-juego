extends SceneTree
## Headless test for the shared animal brain: jaguars and boars.
##   godot --headless --path . -s tests/animal_test.gd

const S := Animal.State
const O := TileTypes.Obj

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(4242)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var fa: Fauna = main.fauna
	var col: Colony = main.colony
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	fa.said.connect(func(t: String) -> void: print("       [juego] ", t))

	print("Spawn")
	# The start area (the far wildlife is checked in regions_test).
	var jaguars := fa.of_species("jaguar").filter(func(a: Animal) -> bool: return not a.young and a.distance_to_cell(main.world.spawn) <= 50)
	var boars := fa.of_species("boar")
	_check(jaguars.size() == Fauna.JAGUARS, "%d jaguars" % jaguars.size())
	var boar_herds := {}
	for b in boars:
		boar_herds[b.herd] = true
	_check(boar_herds.size() >= 3, "%d boar herds, %d boars" % [boar_herds.size(), boars.size()])
	var leaders := boars.filter(func(b: Animal) -> bool: return b.leader).size()
	_check(leaders == boar_herds.size(), "one leader per herd")

	print("Needs: thirst")
	_set_hour(main, 10.0)
	var b0: Animal = boars[0]
	b0.thirst = 90.0
	b0.state = S.WANDER
	_sim(main, p, 240.0)
	_check(b0.thirst < 50.0, "a thirsty boar walks to the river and drinks (%.0f)" % b0.thirst)

	print("Schedule")
	_set_hour(main, 12.0)
	_sim(main, p, 10.0)
	var sleeping := jaguars.filter(func(j: Animal) -> bool: return j.state == S.SLEEP).size()
	_check(sleeping == jaguars.size(), "jaguars sleep at noon (%d/%d)" % [sleeping, jaguars.size()])

	print("Jaguar hunts a boar")
	_set_hour(main, 22.0)
	var j: Animal = jaguars[0]
	var prey: Animal = boars[-1]
	_move(j, _free_near(w, prey.cell, 4))
	j.hunger = 90.0
	j.calm_until = 0.0
	j.state = S.WANDER
	_teleport(p, _free_near(w, j.cell, 30, 25))
	var before := fa.of_species("boar").size()
	for i in 300:
		_keep_alive(p)
		main.simulate(2.0)
		if fa.of_species("boar").size() < before or j.state == S.EAT:
			break
	_check(fa.of_species("boar").size() < before, "the jaguar caught a boar (%d -> %d)" % [before, fa.of_species("boar").size()])

	print("Fire protects you")
	for k in jaguars:
		_move(k, _free_near(w, k.home, 2))
		k.state = S.SLEEP
	var camp := _free_near(w, w.spawn, 6)
	_teleport(p, camp)
	var fire := Vector2i(-1, -1)
	for n in w.neighbors8(camp):
		if w.can_build_at(n):
			fire = n
	w.set_obj(fire, O.FIRE)
	_clear_prey_around(fa, col, camp, 15)
	_move(j, _free_near(w, camp, 7, 5))
	j.hunger = 95.0
	j.calm_until = 0.0
	j.wary_until = 0.0
	j.state = S.WANDER
	p.health = 100.0
	_sim(main, p, 180.0, false)
	_check(p.health >= 99.0, "a jaguar does not attack you next to a fire (health %.0f)" % p.health)

	print("Alone in the dark")
	w.set_obj(fire, O.NONE)
	_move(j, _free_near(w, camp, 7, 5))
	j.hunger = 95.0
	j.calm_until = 0.0
	j.state = S.WANDER
	var hit := false
	for i in 200:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		main.simulate(2.0)
		if p.health < 99.0:
			hit = true
			break
	_check(hit, "a hungry jaguar attacks you alone at night without fire (health %.0f)" % p.health)
	_check(j.calm_until > main.clock.total_minutes, "after attacking it backs off")

	print("Monkeys flee")
	var wild: Monkey = null
	for m in col.monkeys:
		if not m.tamed:
			wild = m
			break
	var k2: Animal = jaguars[1]
	k2.state = S.WANDER
	k2.hunger = 10.0
	_move(wild, _free_near(w, k2.cell, 3, 2))
	wild.path.clear()
	wild.state = Monkey.State.WANDER
	var d0 := wild.distance_to_cell(k2.cell)
	k2.path.clear()
	for i in 10:
		main.simulate(2.0)
		k2.path.clear()
	_check(wild.distance_to_cell(k2.cell) > d0, "a wild monkey runs from a jaguar (%d -> %d)" % [d0, wild.distance_to_cell(k2.cell)])

	print("Hunting with a spear")
	_set_hour(main, 10.0)
	main.research.complete("flint_tools")
	main.research.complete("spear")
	var got_meat := false
	for attempt in 12:
		var herd := fa.of_species("boar")
		if herd.is_empty():
			break
		var target: Animal = herd[attempt % herd.size()]
		target.state = S.WANDER
		if fa.herds.has(target.herd):
			fa.herds[target.herd]["alarm_until"] = -1.0
		_teleport(p, _free_near(w, target.cell, 2, 2))
		p.health = 100.0
		p.command_hunt(target)
		for i in 60:
			_keep_alive(p)
			main.simulate(1.0)
			if p.state == Player.State.IDLE:
				break
		if p.inv["meat"] > 0:
			got_meat = true
			break
	_check(got_meat, "spear hunt gives meat, hide and bone (%d / %d / %d)" % [p.inv["meat"], p.inv["hide"], p.inv["bone"]])

	print("Meat")
	p.inv["meat"] = 6
	p.inv["fruit"] = 0
	p.hunger = 40.0
	var far := _free_near(w, w.spawn, 30, 20)
	_teleport(p, far)
	p.eat()
	_check(p.inv["meat"] == 6, "no fire, no roasting")
	w.set_obj(fire, O.FIRE)
	_teleport(p, camp)
	p.eat()
	_check(p.inv["meat"] == 5 and p.hunger > 70.0, "meat roasted by the fire fills you up")
	var day: int = main.clock.day()
	while main.clock.day() == day:
		_keep_alive(p)
		main.simulate(10.0)
	_check(p.inv["meat"] == 2, "raw meat rots by half each day (%d)" % p.inv["meat"])

	print("Save and load")
	var n_animals := fa.animals.size()
	var n_herds := fa.herds.size()
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.fauna.animals.size() == n_animals, "animals restored (%d)" % again.fauna.animals.size())
	_check(again.fauna.herds.size() == n_herds, "herds restored")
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
	p.health = maxf(p.health, 60.0)


func _sim(main: Node2D, p: Player, minutes: float, heal := true) -> void:
	while minutes > 0.0:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		if heal:
			p.health = 100.0
		main.simulate(2.0)
		minutes -= 2.0


func _set_hour(main: Node2D, h: float) -> void:
	var c: GameClock = main.clock
	c.total_minutes = (c.day() - 1) * 1440.0 + h * 60.0


func _teleport(p: Player, c: Vector2i) -> void:
	p.cell = c
	p.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	p.state = Player.State.IDLE


func _move(c: Creature, to: Vector2i) -> void:
	c.cell = to
	c.path.clear()
	c.position = Vector2(to) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5


func _clear_prey_around(fa: Fauna, col: Colony, at: Vector2i, r: int) -> void:
	for b in fa.of_species("boar"):
		if b.distance_to_cell(at) <= r:
			_move(b, b.home)
	for m in col.monkeys:
		if m.distance_to_cell(at) <= r:
			m.state = Monkey.State.CAPTIVE


## A walkable cell at distance between min_r and r from c.
func _free_near(w: World, c: Vector2i, r: int, min_r := 0) -> Vector2i:
	for rr in range(min_r, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var n := c + Vector2i(dx, dy)
				if w.is_walkable(n) and not w.find_climb_path(n, c).is_empty():
					return n
	return c
