extends SceneTree
## Headless test for honey and the Robustos: troops with an alpha, honey
## trap, slow taming, heavy work (stone, chopping, building plans).
##   godot --headless --path . -s tests/robust_test.gd

const O := TileTypes.Obj
const S := Monkey.State

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(2026)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var r: Research = main.research
	var col: Colony = main.colony
	var fa: Fauna = main.fauna
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	col.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9
	for t in ["flint_tools", "cordage", "basketry", "palisade"]:
		r.complete(t)

	print("Hives")
	var hives: Array[Vector2i] = []
	for y in w.height:
		for x in w.width:
			if w.obj_at(Vector2i(x, y)) == O.HIVE:
				hives.append(Vector2i(x, y))
	_check(hives.size() >= 4, "hives in the old forest (%d)" % hives.size())
	var hive := hives[0]
	_teleport(p, _free_near(w, hive, 1, 1))
	p.health = 100.0
	p.command_tile(hive)
	_until_idle(main, p)
	_check(p.health < 100.0 and p.inv["honey"] == 0, "without smoke the bees sting (health %.0f)" % p.health)
	r.see("honey")
	_check(r.ideas().has("honey"), "seeing a hive gives the idea of Melería")
	r.complete("honey")
	p.command_tile(hive)
	_until_idle(main, p)
	_check(p.inv["honey"] == 2 and p.inv["wax"] == 1, "with smoke: 2 honey and wax")

	print("Robusto troops")
	var robust_troops := []
	for tid in col.troops.keys():
		if col.troops[tid].get("species", "") == "robust":
			robust_troops.append(tid)
	var far_bands: int = Colony.FAR_ROBUST_TROOPS.values().reduce(func(a, b): return a + b, 0)
	_check(robust_troops.size() == Colony.ROBUST_TROOPS + far_bands, "%d Robusto troops (2 near, %d in the Fin Verde)" % [robust_troops.size(), far_bands])
	var wild_r := 0
	var alphas := 0
	for m in col.monkeys:
		if m.is_robust():
			wild_r += 1
			if m.alpha:
				alphas += 1
	_check(wild_r >= Colony.ROBUST_MIN * 2 and wild_r <= Colony.ROBUST_MAX * 2 + Colony.FAR_ROBUST_SIZE.y * far_bands, "%d wild Robustos (scarce)" % wild_r)
	_check(alphas == robust_troops.size(), "one alpha per troop")

	print("Alpha")
	var tid: int = robust_troops[0]
	var alpha: Monkey = null
	for m in col.monkeys:
		if m.troop == tid and m.alpha:
			alpha = m
	_teleport(p, _free_near(w, alpha.cell, 1, 1))
	alpha.path.clear()
	p.health = 100.0
	for i in 5:
		main.simulate(1.0)
		alpha.path.clear()
	_check(p.health < 100.0 - Colony.ALPHA_DAMAGE / 2.0, "the alpha hits you if you get too close (health %.0f)" % p.health)

	print("Honey trap")
	var home: Vector2i = col.troops[tid]["home"]
	var trap := _free_near(w, home, 4, 1)
	w.set_obj(trap, O.TRAP)
	p.inv["honey"] = 1
	p.inv["fruit"] = 0
	col.bait_trap(trap)
	_check(col.traps[trap]["bait"] == "honey" and p.inv["honey"] == 0, "trap baited with honey")
	_teleport(p, _free_near(w, trap, 16, 12))
	var caught: Array[Monkey] = []
	for i in 2000:
		_keep_alive(p)
		main.simulate(2.0)
		caught = col.captives_in(trap)
		if not caught.is_empty():
			break
	var robust_caught := caught.filter(func(m: Monkey) -> bool: return m.is_robust()).size()
	_check(robust_caught > 0, "Robustos came for the honey (%d caught)" % robust_caught)
	_check(robust_caught <= Colony.TRAP_CAPACITY_ROPE / 2, "a Robusto takes the room of two monkeys")

	print("Taming Robustos")
	_sim(main, p, 30.0 * 60.0)
	p.inv["fruit"] = 50
	col.feed_trap(trap)
	_check(col.tamed_monkeys().is_empty(), "after 30 h a Robusto is still furious (needs 48)")
	_sim(main, p, 20.0 * 60.0)
	col.feed_trap(trap)
	var tamed := col.tamed_monkeys().filter(func(m: Monkey) -> bool: return m.is_robust())
	_check(tamed.size() == robust_caught, "after 2 days of hunger they submit (%d)" % tamed.size())
	for m in tamed:
		m.age_days = 80.0

	print("Heavy work")
	var camp := _free_near(w, w.spawn, 3)
	_teleport(p, camp)
	w.set_obj(_free_near(w, camp, 2, 1), O.FIRE)
	main.fog.reveal([[camp, 25]])
	col.change_task("stone", 1)
	_check(col.task_count("stone") == 1, "a Robusto assigned to stone")
	col.change_task("fruit", 1)
	_check(col.task_count("fruit") == 0, "Robustos don't pick fruit (only small monkeys)")
	# Miners dig whatever you have least of (stone, flint, clay...).
	var minerals := func() -> int:
		var n: int = p.inv["stone"] + p.inv["flint"] + p.inv["clay"]
		for m in col.tamed_monkeys():
			if m.task == "stone":
				n += m.carry
		return n
	var stone0: int = minerals.call()
	_sim(main, p, 8.0 * 60.0)
	_check(minerals.call() > stone0, "the Robusto mined and brought minerals (%d -> %d)" % [stone0, minerals.call()])
	if tamed.size() >= 2:
		var start := _row(w, camp)
		var line := World.line_cells(start, start + Vector2i(3, 0))
		var planned := w.add_plans(line, O.PALISADE)
		p.inv["wood"] = 20
		col.change_task("build", 1)
		_sim(main, p, 6.0 * 60.0)
		var built := 0
		for c in line:
			if w.obj_at(c) == O.PALISADE:
				built += 1
		_check(planned > 0 and built == planned, "a Robusto built the planned palisade (%d/%d)" % [built, planned])
		_check(p.inv["wood"] == 20 - built * 2, "using your wood")

	print("Jaguars respect adult Robustos")
	var j: Animal = fa.of_species("jaguar")[0]
	j.calm_until = 0.0
	j.wary_until = 1e9
	j.hunger = 95.0
	for m in col.monkeys:
		if not m.is_robust():
			m.state = S.CAPTIVE
	for b in fa.of_species("boar"):
		b.cell = Vector2i(0, 0)
	var big: Monkey = tamed[0]
	j.cell = big.cell + Vector2i(2, 0)
	_check(not fa._start_hunt(j, 22.0) or j.prey != big, "a jaguar won't hunt an adult Robusto")

	print("Census and save")
	_check(col.census_text().contains("Robustos:"), "census lists Robustos")
	_check(col.census_text().contains("  Hembras adultas: ") and col.census_text().contains("  Mujeres adultas: "), "people and Robustos listed like the small monkeys")
	var n := col.monkeys.size()
	var robust_now := col.monkeys.filter(func(m: Monkey) -> bool: return m.is_robust()).size()
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	var robust_again: int = again.colony.monkeys.filter(func(m: Monkey) -> bool: return m.is_robust()).size()
	_check(again.colony.monkeys.size() == n and robust_again == robust_now, "species restored (%d Robustos)" % robust_again)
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
	for i in 600:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		main.simulate(2.0)
		if p.state == Player.State.IDLE or p.state == Player.State.DEAD:
			return


func _teleport(p: Player, c: Vector2i) -> void:
	p.cell = c
	p.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	p.state = Player.State.IDLE


func _row(w: World, near: Vector2i) -> Vector2i:
	for r in 20:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				var ok := true
				for k in 4:
					if not w.can_build_at(c + Vector2i(k, 0)) or not w.is_climbable(c + Vector2i(k, 1)):
						ok = false
				if ok and not w.find_climb_path(near, c + Vector2i(0, 1)).is_empty():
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
