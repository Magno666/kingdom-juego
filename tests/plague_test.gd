extends SceneTree
## Headless test for plagues: fever and medicine (quina), ants and termites
## (burn the mound), vampire bats (fire protects), infected wounds,
## fevers in villages, save.
##   godot --headless --path . -s tests/plague_test.gd

const O := TileTypes.Obj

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
	var r: Research = main.research
	var col: Colony = main.colony
	var fa: Fauna = main.fauna
	var tr: Tribes = main.tribes
	var pl: Plagues = main.plagues
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	tr.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9

	print("Quina grows only in the humid valleys")
	var quina := 0
	var wrong := 0
	for y in w.height:
		for x in w.width:
			var c := Vector2i(x, y)
			if w.obj_at(c) == O.QUINA_TREE:
				quina += 1
				if w.region_at(c) != WorldGen.R.BAMBOO and w.region_at(c) != WorldGen.R.RESIN_VALLEY:
					wrong += 1
	_check(quina > 10 and wrong == 0, "quina trees in the Bamboo and Resin valleys (%d)" % quina)

	print("Fever")
	var base := col.base_cell()
	for k in 6:
		var h := col._new_monkey(tr._walkable_near(base + Vector2i(k % 3, 1)), "human")
		h.tamed = true
		h.age_days = 80.0
		h.state = Monkey.State.IDLE
		h.task = "wood"
	pl.start_fever()
	var sick := pl.sick_people()
	_check(not sick.is_empty(), "%d people fall sick" % sick.size())
	var walker: Monkey = sick[0]
	walker.go(tr._walkable_near(base + Vector2i(8, 0)))
	main.simulate(10.0)
	_check(walker.path.is_empty() and walker.state != Monkey.State.WORKING, "the sick don't work")
	_check(pl.cure_fever() == 0, "no medicine, no cure")
	r.complete("herbalism")
	r.see("quina")
	_check(r.ideas().has("medicine"), "seeing quina gives the idea of Medicine")
	r.complete("medicine")
	p.inv["quina"] = 3
	p.inv["herbs"] = 3
	p.command_craft("medicine", 3)
	for i in 300:
		_keep(p)
		main.simulate(2.0)
		if p.state == Player.State.IDLE:
			break
	_check(p.inv["medicine"] == 6, "quina + herbs -> medicine (%d)" % p.inv["medicine"])
	var n := pl.sick_people().size() + (1 if p.sick else 0)
	_check(pl.cure_fever() == n and pl.sick_people().is_empty(), "medicine cures the sick (%d)" % n)
	pl.start_fever()
	var deaths0 := col.humans().size()
	for d in 30:
		main.clock.total_minutes += 1440.0
		pl._fever_day(main.clock.day())
	_check(not pl.active.has("fever"), "without medicine, the fever burns out by itself")
	_check(col.humans().size() <= deaths0, "...after taking its toll (%d -> %d people)" % [deaths0, col.humans().size()])

	print("Ants")
	p.inv["fruit"] = 40
	_check(pl.start_mound("ants"), "an anthill appears")
	var hill: Vector2i = pl.active["ants"]["mound"]
	_check(w.obj_at(hill) == O.ANTHILL, "you can see it on the map")
	pl._ants_day(main.clock.day())
	_check(p.inv["fruit"] < 40, "ants eat your fruit (%d left)" % p.inv["fruit"])
	p.inv["wood"] = 4
	_teleport(p, _free_near(w, hill, 1, 1))
	_check(p.command_burn(hill), "go burn it")
	for i in 100:
		_keep(p)
		main.simulate(2.0)
		if p.state == Player.State.IDLE:
			break
	_check(w.obj_at(hill) == O.NONE and not pl.active.has("ants"), "burned: no more ants")

	print("Termites")
	var camp := tr._walkable_near(base + Vector2i(3, 3))
	var walls: Array[Vector2i] = []
	for k in 6:
		var c := _free_near(w, camp, 3 + k, 2)
		w.set_obj(c, O.PALISADE)
		walls.append(c)
	_check(pl.start_mound("termites"), "a termite mound appears")
	var mound: Vector2i = pl.active["termites"]["mound"]
	var before := pl._wooden_near(mound).size()
	pl.active["termites"]["day"] = main.clock.day()
	pl._termites_day(main.clock.day())
	_check(pl._wooden_near(mound).size() == before - 1, "termites eat a wooden building")
	pl.burned(mound)
	w.set_obj(mound, O.NONE)
	_check(not pl.active.has("termites"), "burning the mound ends them")

	print("Vampire bats")
	for a in fa.tamed_animals():
		fa._kill(a)
	var boars: Array[Animal] = []
	for k in 10:
		var b := fa._new_animal(tr._walkable_near(base + Vector2i(-10 - k, 0)), "boar")
		b.tamed = true
		b.young = false
		boars.append(b)
	pl.start_bats()
	for night in 10:
		pl._bats_night()
	var alive := boars.filter(func(b: Animal) -> bool: return is_instance_valid(b) and not b.is_dead()).size()
	_check(alive < 10, "bats kill animals far from fire (%d of 10 left)" % alive)
	var safe: Array[Animal] = []
	var fire := _free_near(w, base, 3, 1)
	w.set_obj(fire, O.FIRE)
	for k in 6:
		var b2 := fa._new_animal(tr._walkable_near(fire + Vector2i(k % 3 - 1, 1)), "boar")
		b2.tamed = true
		b2.young = false
		safe.append(b2)
	for night in 10:
		pl._bats_night()
	_check(safe.all(func(b: Animal) -> bool: return is_instance_valid(b) and not b.is_dead()), "near the fire they're safe")

	print("Infected wounds")
	p.health = 60.0
	var infected := false
	for k in 40:
		p.health = 55.0
		p.hurt(10.0, "test")
		if p.infected:
			infected = true
			break
	_check(infected, "a bad wound can get infected")
	p.health = 80.0
	p.thirst = 100.0
	p.hunger = 100.0
	p.energy = 100.0
	main.simulate(120.0)
	_check(p.health < 80.0, "an infected wound drains health (%.0f)" % p.health)
	p.inv["salve"] = 1
	p.use_salve()
	_check(not p.infected, "salve cleans it")

	print("A stuck action never freezes you")
	p.state = Player.State.ACTING
	p._action = {}
	main.simulate(2.0)
	_check(p.state == Player.State.IDLE, "an emptied action leaves you free, not frozen")

	print("Villages get sick too")
	var pop0 := 0
	for v in tr.villages:
		pop0 += v["population"]
	for d in 200:
		pl._village_fevers()
	var pop1 := 0
	for v in tr.villages:
		pop1 += v["population"]
	_check(pop1 < pop0, "fevers empty villages (%d -> %d)" % [pop0, pop1])

	print("Save")
	pl.start_bats()
	p.sick = true
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.plagues.active.has("bats") and again.player.sick, "plagues and sickness restored")
	var ap: Player = again.player
	ap.sick = false
	ap.infected = true
	ap.health = 1.0
	ap.thirst = 100.0
	ap.hunger = 100.0
	ap.energy = 100.0
	again.simulate(120.0)
	_check(ap.state == Player.State.DEAD and ap.death_cause.contains("infectada"), "the game over says what killed you: %s" % ap.death_cause)
	SaveGame.delete()

	print("FAILURES: %d" % failures)
	quit(failures)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)


func _keep(p: Player) -> void:
	p.thirst = 100.0
	p.hunger = 100.0
	p.energy = 100.0
	p.health = 100.0


func _teleport(pl: Player, c: Vector2i) -> void:
	pl.cell = c
	pl.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	pl.state = Player.State.IDLE


func _free_near(w: World, c: Vector2i, r: int, min_r := 0) -> Vector2i:
	for rr in range(min_r, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var n := c + Vector2i(dx, dy)
				if w.can_build_at(n) and w.obj_at(n) == O.NONE:
					return n
	return c
