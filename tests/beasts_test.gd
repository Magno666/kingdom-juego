extends SceneTree
## Headless test for jaguar cubs (steal, raise with meat, guard) and boas
## (wild bite, catch with rope, moat, breeding).
##   godot --headless --path . -s tests/beasts_test.gd

const O := TileTypes.Obj
const G := TileTypes.Ground
const S := Animal.State

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(808)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var fa: Fauna = main.fauna
	var col: Colony = main.colony
	var tr: Tribes = main.tribes
	var r: Research = main.research
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	fa.said.connect(func(t: String) -> void: print("       [juego] ", t))

	print("Dens and boas")
	var cubs := fa.of_species("jaguar").filter(func(a: Animal) -> bool: return a.young)
	_check(cubs.size() >= 1, "a jaguar den with %d cubs" % cubs.size())
	var boas := fa.of_species("boa")
	_check(boas.size() == Fauna.BOAS + Fauna.FAR_BOAS, "%d wild boas in the swamps (near and far)" % boas.size())

	print("Steal a cub")
	var cub: Animal = cubs[0]
	var mother: Animal = null
	for j in fa.of_species("jaguar"):
		if not j.young and j.herd == cub.herd:
			mother = j
	_check(mother != null and mother.female, "the cubs have a mother")
	_set_hour(main, 12.0)
	_move(mother, _free_near(w, cub.cell, 8, 6))
	mother.state = S.SLEEP
	_teleport(p, _free_near(w, cub.cell, 1, 1))
	p.command_animal("take_cub", cub)
	_until_idle(main, p)
	_check(not cub.tamed, "without the tech you can't take it")
	for t in ["flint_tools", "cordage", "spear", "whistle", "corrals", "predators", "pottery", "snakes"]:
		r.complete(t)
	p.health = 100.0
	p.command_animal("take_cub", cub)
	_until_idle(main, p)
	_check(cub.tamed, "you take the cub")
	_check(mother.state == S.CHASE and mother.prey == p, "the mother comes for you")

	print("Raising a jaguar")
	var camp := _free_near(w, w.spawn, 3)
	_teleport(p, camp)
	mother.state = S.SLEEP
	mother.prey = null
	mother.calm_until = 1e9
	mother.wary_until = 1e9
	for j in fa.of_species("jaguar"):
		if not j.tamed:
			j.state = S.SLEEP
			j.calm_until = 1e9
			j.wary_until = 1e9
	p.inv["meat"] = 1
	cub.hungry_days = 0
	fa.daily()
	_check(p.inv["meat"] == 0 and cub.hungry_days == 0, "a tamed jaguar eats meat")
	var monkey := col._new_monkey(camp, "small")
	monkey.tamed = true
	monkey.state = Monkey.State.IDLE
	cub.young = false
	cub.age_days = 30.0
	p.inv["meat"] = 0
	p.inv["jerky"] = 0
	fa.daily()
	fa.daily()
	_check(not is_instance_valid(monkey) or monkey.state == Monkey.State.DEAD or not col.monkeys.has(monkey),
		"a hungry jaguar eats one of your monkeys")
	cub.hungry_days = 0
	_check(tr.intimidation() >= 20 or cub.distance_to_cell(p.cell) > 5, "a grown jaguar next to you adds intimidation")
	var raider := tr._new_person(_free_near(w, cub.cell, 1, 1), 0, Person.Role.RAIDER)
	raider.state = Person.State.RAID
	tr.villages[0]["raiding"] = true
	for i in 120:
		_keep_alive(p)
		raider.path.clear()
		cub.path.clear()
		main.simulate(1.0)
		if not is_instance_valid(raider) or raider.is_dead():
			break
	_check(not is_instance_valid(raider) or raider.is_dead(), "your jaguar kills a raider")

	print("Boas")
	var boa: Animal = boas[0]
	_teleport(p, _free_near(w, boa.cell, 1, 1))
	boa.path.clear()
	boa.calm_until = 0.0
	p.health = 100.0
	r.known.erase("snakes")
	# Teleporting skips the walk, so give the far-creature update a few ticks.
	for i in 16:
		boa.path.clear()
		main.simulate(1.0)
		if p.health < 100.0:
			break
	_check(p.health < 100.0, "a wild boa bites you if you step next to it (health %.0f)" % p.health)
	r.complete("snakes")
	p.inv["rope"] = 5
	fa.catch_boa(boa)
	_check(not boa.tamed and p.inv["rope"] == 5, "no moat, nowhere to put it")
	var shore := _shore(w)
	var trench := World.line_cells(shore, shore + Vector2i(0, 0))
	w.add_plans(trench, World.PLAN_MOAT)
	for c in trench:
		w.dig_moat(c)
		w.remove_plan(c)
	_check(not w.wet_moats().is_empty(), "a moat full of water")
	var caught := 0
	for k in 10:
		var b: Animal = null
		for x in fa.of_species("boa"):
			if not x.tamed:
				b = x
				break
		if b == null:
			break
		p.health = 100.0
		p.inv["rope"] = 5
		fa.catch_boa(b)
		if b.in_moat:
			caught += 1
		if caught >= 2:
			break
	_check(caught >= 2, "boas caught with rope and dropped in the moat (%d)" % caught)
	_check(fa.moat_boas().size() >= 2, "%d boas in your moat" % fa.moat_boas().size())
	var before := fa.moat_boas().size()
	for d in 200:
		if fa.moat_boas().size() > before:
			break
		p.inv["fruit"] = 100
		p.inv["meat"] = 10
		fa.daily()
	_check(fa.moat_boas().size() > before, "boas breed in the moat (%d -> %d)" % [before, fa.moat_boas().size()])

	print("Save and load")
	var tamed := fa.tamed_animals().size()
	var in_moat := fa.moat_boas().size()
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.fauna.tamed_animals().size() == tamed and again.fauna.moat_boas().size() == in_moat,
		"tamed beasts and moat boas restored (%d / %d)" % [again.fauna.tamed_animals().size(), again.fauna.moat_boas().size()])
	_check(not again.world.wet_moats().is_empty(), "moat restored")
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


func _until_idle(main: Node2D, p: Player) -> void:
	for i in 300:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		main.simulate(1.0)
		if p.state == Player.State.IDLE or p.state == Player.State.DEAD:
			return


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


func _shore(w: World) -> Vector2i:
	for y in range(4, w.height - 4):
		for x in range(4, w.width - 4):
			var c := Vector2i(x, y)
			if w.can_build_at(c):
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					if w.ground_at(c + d) == G.WATER:
						return c
	return Vector2i(-1, -1)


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
