extends SceneTree
## Headless test for wild troops, traps, taming, work, breeding and escape.
##   godot --headless --path . -s tests/monkey_test.gd

const O := TileTypes.Obj
const S := Monkey.State

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(12345)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var col: Colony = main.colony
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	col.said.connect(func(t: String) -> void: print("       [juego] ", t))

	print("Wild troops")
	_check(col.troops.size() >= 3, "%d wild troops spawned" % col.troops.size())
	_check(col.monkeys.size() >= col.troops.size() * Colony.TROOP_MIN, "%d wild monkeys" % col.monkeys.size())
	_check(col.tamed_monkeys().is_empty(), "no tamed monkeys at start")

	print("Trap")
	var home: Vector2i = col.troops[col.troops.keys()[0]]["home"]
	var trap := _free_cell_near(w, home, 4)
	_check(trap.x >= 0, "found a spot for a trap near troop home %s" % home)
	w.set_obj(trap, O.TRAP)
	_check(col.traps.has(trap), "colony knows the trap")
	p.inv["fruit"] = 2
	_check(col.trap_action(trap) == "bait", "empty trap asks for bait")
	w.set_amount(trap, Colony.BAIT_FRUIT)
	_teleport(p, _free_cell_near(w, trap, 12, 8))
	var caught := 0
	for i in 2000:
		_keep_alive(p)
		main.simulate(2.0)
		caught = col.captives_in(trap).size()
		if caught > 0:
			break
	_check(caught > 0, "monkeys smelled the bait and got caught (%d)" % caught)
	_check(w.amount_at(trap) == 0, "bait was eaten")

	print("Taming")
	p.inv["fruit"] = 20
	col.feed_trap(trap)
	_check(col.tamed_monkeys().is_empty(), "feeding too early does not tame")
	_check(p.inv["fruit"] == 20, "and does not waste fruit")
	_simulate_alive(main, p, Colony.TAME_HOURS * 60.0 + 30.0)
	col.feed_trap(trap)
	var tamed := col.tamed_monkeys().size()
	_check(tamed == caught, "after a day of hunger they take fruit and submit (%d)" % tamed)
	_check(p.inv["fruit"] == 20 - tamed, "one fruit per monkey")

	print("Work")
	main.fog.reveal([[p.cell, 30]])
	var before_wood: int = p.inv["wood"]
	p.inv["fruit"] = 0
	col.change_task("wood", 1)
	_check(col.task_count("wood") == 1 or col.tamed_monkeys().filter(func(m: Monkey) -> bool: return m.is_adult()).is_empty(),
		"assigned a monkey to wood")
	main.clock.total_minutes = (main.clock.day() - 1) * 1440.0 + 7.0 * 60.0
	_simulate_alive(main, p, 600.0)
	_check(p.inv["wood"] > before_wood, "monkey brought wood to camp (%d -> %d)" % [before_wood, p.inv["wood"]])

	print("Breeding")
	var female: Monkey = null
	var male: Monkey = null
	for m in col.tamed_monkeys():
		if m.sex == Monkey.Sex.FEMALE and female == null:
			female = m
		elif m.sex == Monkey.Sex.MALE and male == null:
			male = m
	if female == null:
		female = col.tamed_monkeys()[0]
		female.sex = Monkey.Sex.FEMALE
	female.age_days = 40.0
	var births := 0
	for k in 6:
		var n := col.monkeys.size()
		female.pregnant_days = 1
		p.inv["fruit"] = 50
		col._daily()
		if col.monkeys.size() > n:
			births += 1
	_check(births >= 1, "pregnancies end in births (%d of 6, some may be stillborn)" % births)
	var baby: Monkey = col.monkeys[-1]
	_check(baby.tamed and baby.born_here and baby.is_infant(), "baby is tamed, born here and an infant")

	print("Hunger")
	var adults := 0
	for m in col.tamed_monkeys():
		if not m.is_infant():
			adults += 1
			m.hungry_days = Colony.ESCAPE_AFTER_HUNGRY_DAYS - 1
	p.inv["fruit"] = 0
	var before := col.tamed_monkeys().size()
	col._daily()
	_check(col.tamed_monkeys().size() == before - adults, "hungry monkeys escape (%d left)" % col.tamed_monkeys().size())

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


func _simulate_alive(main: Node2D, p: Player, minutes: float) -> void:
	while minutes > 0.0:
		_keep_alive(p)
		main.simulate(10.0)
		minutes -= 10.0


func _teleport(p: Player, c: Vector2i) -> void:
	p.cell = c
	p.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5


## A player-walkable cell within r of c (and at least min_r away).
func _free_cell_near(w: World, c: Vector2i, r: int, min_r: int = 0) -> Vector2i:
	for rr in range(min_r, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var n := c + Vector2i(dx, dy)
				if w.can_build_at(n) and not w.find_climb_path(n, c).is_empty():
					return n
	return Vector2i(-1, -1)
