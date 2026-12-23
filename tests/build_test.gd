extends SceneTree
## Headless test for walls, gates, moats, plans and complexes.
##   godot --headless --path . -s tests/build_test.gd

const O := TileTypes.Obj
const G := TileTypes.Ground
const S := Animal.State

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(9090)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var fa: Fauna = main.fauna
	var col: Colony = main.colony
	var cx: Complexes = main.complexes
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	main.research.complete("flint_tools")
	main.research.complete("palisade")
	for j in fa.of_species("jaguar"):
		j.state = S.SLEEP
		j.calm_until = 1e9

	print("Wall plans")
	var start := _free_line_start(w, p.cell)
	var line := World.line_cells(start, start + Vector2i(4, 0))
	var n := w.add_plans(line, O.PALISADE)
	_check(n == 5, "planned 5 palisade tiles (%d)" % n)
	p.inv["wood"] = 30
	p.start_plans()
	_until_idle(main, p)
	var built := 0
	for c in line:
		if w.obj_at(c) == O.PALISADE:
			built += 1
	_check(built == 5, "player built the palisade (%d/5)" % built)
	_check(p.inv["wood"] == 20, "2 wood per tile (%d left)" % p.inv["wood"])
	_check(w.plans.is_empty(), "plans cleared when done")
	_check(not w.is_walkable(line[0]) and not w.is_climbable(line[0]), "a palisade blocks you and the animals")

	print("Out of materials")
	var line2 := World.line_cells(start + Vector2i(0, 2), start + Vector2i(3, 2))
	var n2 := w.add_plans(line2, O.STONE_WALL)
	p.inv["stone"] = 6
	p.start_plans()
	_until_idle(main, p)
	_check(w.plans.size() == n2 - 2, "built what the stone allowed, rest stays planned (%d left)" % w.plans.size())
	w.clear_plans()

	print("Diagonal lines have no gaps")
	var diag := World.line_cells(Vector2i(0, 0), Vector2i(3, 3))
	var gaps := false
	for i in range(1, diag.size()):
		if absi(diag[i].x - diag[i - 1].x) + absi(diag[i].y - diag[i - 1].y) != 1:
			gaps = true
	_check(not gaps, "wall lines step without diagonal gaps")

	print("Gate")
	var gate := line[2]
	w.set_obj(gate, O.GATE)
	_check(not w.gate_open[gate], "a new gate starts closed")
	_check(w.is_walkable(gate) and not w.is_climbable(gate), "closed: you pass, wild animals and outsiders don't")
	_check(w.is_passable(gate, true), "closed: your own monkeys and animals pass (it opens for them)")
	_teleport(p, gate + Vector2i(0, 1) if w.is_walkable(gate + Vector2i(0, 1)) else gate + Vector2i(0, -1))
	p.command_tile(gate)
	_until_idle(main, p)
	_check(w.gate_open[gate] and w.is_climbable(gate), "tapping it opens it for everyone")
	p.command_tile(gate)
	_until_idle(main, p)
	_check(not w.gate_open[gate], "tap again to close it")

	print("Enclosure stops a jaguar")
	var camp := p.cell
	var ring: Array[Vector2i] = []
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			if maxi(absi(dx), absi(dy)) == 3:
				ring.append(camp + Vector2i(dx, dy))
	for c in ring:
		if w.ground_at(c) != G.WATER:
			w.set_obj(c, O.PALISADE)
	for b in fa.of_species("boar"):
		b.cell = b.home
		b.path.clear()
	for m in col.monkeys:
		m.state = Monkey.State.CAPTIVE
	_set_hour(main, 22.0)
	var j: Animal = fa.of_species("jaguar")[0]
	_move(j, _free_near(w, camp, 9, 6))
	j.hunger = 95.0
	j.calm_until = 0.0
	j.wary_until = 0.0
	j.state = S.WANDER
	p.health = 100.0
	for i in 100:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		main.simulate(2.0)
	_check(p.health >= 99.0, "inside a closed palisade the jaguar can't reach you (health %.0f)" % p.health)
	_check(j.distance_to_cell(camp) > 3, "the jaguar stayed outside (distance %d)" % j.distance_to_cell(camp))

	print("Moat")
	var shore := _shore_start(w)
	_check(shore.x >= 0, "found a bank next to the water")
	var water_dir := Vector2i.ZERO
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if w.ground_at(shore + d) == G.WATER:
			water_dir = d
	var trench := World.line_cells(shore, shore - water_dir * 3)
	_teleport(p, _free_near(w, shore, 3, 2))
	var moats := w.add_plans(trench, World.PLAN_MOAT)
	p.start_plans()
	_until_idle(main, p)
	var flooded := 0
	for c in trench:
		if w.ground_at(c) == G.WATER:
			flooded += 1
	_check(moats > 0 and flooded == moats, "the moat dug from the river fills with water (%d/%d)" % [flooded, moats])

	print("Complexes")
	var zone := cx.add(Rect2i(camp - Vector2i(2, 2), Vector2i(5, 5)), "primates")
	_check(zone["name"] == "Alfa", "first complex is Alfa")
	_check(cx.primate_pairs() == 1, "a 5x5 breeding pen fits 1 pair (3x3 inside)")
	var base := cx.add(Rect2i(camp, Vector2i(3, 3)), "base")
	_check(base["name"] == "Beta", "second complex is Beta")
	for k in 6:
		var m := col._new_monkey(camp)
		m.tamed = true
		m.state = Monkey.State.IDLE
		m.age_days = 40.0
		m.sex = Monkey.Sex.FEMALE if k % 2 == 0 else Monkey.Sex.MALE
	for k in 3:
		col.change_task("breed_f", 1)
		col.change_task("breed_m", 1)
	_check(col.crowded(), "3 pairs sent where 1 fits: crowded")
	var slots := {zone["name"]: Complexes.pairs_in(zone["rect"])}
	var boosted := 0
	for m in col.tamed_monkeys():
		if m.task == "breed_f":
			m.cell = zone["rect"].get_center()
	for m in col.tamed_monkeys():
		if m.task == "breed_m":
			m.cell = zone["rect"].get_center()
	for m in col.tamed_monkeys():
		if m.task == "breed_f" and col._paired_factor(m, slots) > 1.0:
			boosted += 1
	_check(boosted == 1, "only the pairs that fit breed faster (%d)" % boosted)
	cx.add(Rect2i(camp + Vector2i(5, 5), Vector2i(8, 8)), "primates")
	_check(not col.crowded(), "a second breeding pen makes room (%d pairs)" % cx.primate_pairs())

	print("Save and load")
	var gate_state: bool = w.gate_open[gate]
	w.add_plans([_free_near(w, camp, 2)], O.PALISADE)
	var plans := w.plans.size()
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.world.obj_at(line[0]) == O.PALISADE, "walls restored")
	_check(again.world.gate_open.get(gate, true) == gate_state, "gate state restored")
	_check(again.world.plans.size() == plans, "plans restored (%d)" % again.world.plans.size())
	_check(again.complexes.list.size() == 3, "complexes restored")
	SaveGame.delete()

	print("Your things watch around them")
	var far: Vector2i = again.player.cell + (Vector2i(40, 0) if again.player.cell.x < 256 else Vector2i(-40, 0))
	far.y = clampi(far.y, 20, 490)
	var cx_rect := Rect2i(far - Vector2i(2, 2), Vector2i(5, 5))
	again._refresh_fog()
	var was_visible: bool = again.fog.state_at(far) == FogOfWar.VISIBLE
	again.complexes.add(cx_rect, again.complexes.TYPES.keys()[0])
	again._refresh_fog()
	_check(not was_visible and again.fog.state_at(far) == FogOfWar.VISIBLE, "a complex gives vision around it")
	_check(again.fog.state_at(far + Vector2i(6, 0)) == FogOfWar.VISIBLE, "...a few cells past its edge")

	print("FAILURES: %d" % failures)
	quit(failures)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)


func _until_idle(main: Node2D, p: Player) -> void:
	for i in 800:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		p.health = 100.0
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


func _move(c: Creature, to: Vector2i) -> void:
	c.cell = to
	c.path.clear()
	c.position = Vector2(to) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5


## A cell from which 5 tiles to the right (and the row 2 below) are buildable.
func _free_line_start(w: World, near: Vector2i) -> Vector2i:
	for r in 25:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				var ok := true
				for k in 5:
					if not w.can_build_at(c + Vector2i(k, 0)) or not w.can_build_at(c + Vector2i(k, 2)) \
							or not w.is_walkable(c + Vector2i(k, 1)):
						ok = false
				if ok and not w.find_path(near, c + Vector2i(0, 1)).is_empty():
					return c
	return near


func _shore_start(w: World) -> Vector2i:
	for y in range(4, w.height - 4):
		for x in range(4, w.width - 4):
			var c := Vector2i(x, y)
			if not w.can_build_at(c):
				continue
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if w.ground_at(c + d) == G.WATER and w.can_build_at(c - d) and w.can_build_at(c - d * 2):
					return c
	return Vector2i(-1, -1)


func _free_near(w: World, c: Vector2i, r: int, min_r := 0) -> Vector2i:
	for rr in range(min_r, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var n := c + Vector2i(dx, dy)
				if w.is_walkable(n) and w.obj_at(n) != O.GATE:
					return n
	return c
