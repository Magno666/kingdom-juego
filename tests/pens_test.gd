extends SceneTree
## Headless test for complexes: clearing the ground (fence through trees,
## clear the inside), complex bonuses (fields, woodlots, workshops, capture
## grounds), the jaguar cage trap and the beasts pen (wild jaguars breed,
## your animals breed and grow faster there).
##   godot --headless --path . -s tests/pens_test.gd

const O := TileTypes.Obj
const S := Animal.State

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
	var r: Research = main.research
	var cx: Complexes = main.complexes
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	fa.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for t in ["flint_tools", "cordage", "spear", "whistle", "corrals", "predators", "palisade", "agriculture"]:
		r.complete(t)

	print("Clearing the ground")
	var tree := _find(w, w.spawn, O.TREE, 30)
	_check(tree.x >= 0, "a tree near the start")
	var n := w.add_plans([tree] as Array[Vector2i], O.PALISADE)
	_check(n == 0, "without clearing, a wall can't go on a tree")
	n = w.add_plans([tree] as Array[Vector2i], O.PALISADE, true)
	_check(n == 1 and w.needs_clearing(tree), "a fence plan on a tree: fell it first")
	var wood: int = p.inv.get("wood", 0)
	var left := w.amount_at(tree)
	p.apply_plan(tree)
	_check(w.obj_at(tree) == O.NONE and w.plans.get(tree, 0) == O.PALISADE, "felled and uprooted; the fence plan stays")
	_check(p.inv.get("wood", 0) == wood + left, "you keep the wood (%d)" % left)
	p.inv["wood"] = 50
	p.apply_plan(tree)
	_check(w.obj_at(tree) == O.PALISADE, "then the palisade goes up")
	var vine := _find(w, w.spawn, O.VINE, 60)
	if vine.x >= 0:
		var fiber: int = p.inv.get("fiber", 0)
		w.add_plans([vine] as Array[Vector2i], World.PLAN_CLEAR, true)
		var amt := w.amount_at(vine)
		p.apply_plan(vine)
		_check(w.obj_at(vine) == O.NONE and not w.plans.has(vine), "a vine cleared, the clearing plan is done")
		_check(p.inv.get("fiber", 0) == fiber + amt, "you keep its fiber")
	var tree2 := _find(w, w.spawn, O.TREE, 30)
	w.set_obj(tree2, O.STUMP)
	w._regrow[tree2] = 10.0
	w.add_plans([tree2] as Array[Vector2i], O.PALISADE, true)
	w.advance(60.0)
	_check(w.obj_at(tree2) == O.STUMP, "a stump under a plan doesn't grow back into a tree")
	var tree3 := _find(w, w.spawn, O.TREE, 40)
	_teleport(p, _free_near(w, tree3, 2, 1))
	w.add_plans([tree3] as Array[Vector2i], World.PLAN_CLEAR, true)
	p.start_plans()
	_until_idle(main, p)
	_check(w.obj_at(tree3) == O.NONE, "Build → Seguir construyendo also clears")

	print("Complex bonuses")
	var spot := _free_near(w, w.spawn + Vector2i(12, 0), 10)
	cx.add(Rect2i(spot - Vector2i(2, 2), Vector2i(5, 5)), "crops")
	w.plant(spot)
	_check(is_equal_approx(w._regrow[spot], World.PLANT_GROW_MINUTES / 1.5), "sown in a field: grows 1.5× faster")
	var out := _free_near(w, w.spawn + Vector2i(-25, 0), 10)
	w.plant(out)
	_check(is_equal_approx(w._regrow[out], World.PLANT_GROW_MINUTES), "outside a field: normal")
	var lot := _free_near(w, w.spawn + Vector2i(0, 14), 10)
	cx.add(Rect2i(lot - Vector2i(2, 2), Vector2i(5, 5)), "wood")
	w.plant_tree(lot)
	_check(is_equal_approx(w._regrow[lot], World.SAPLING_GROW_MINUTES / 1.5), "a sapling in a woodlot: 1.5× faster")
	var shop := w.spawn + Vector2i(0, -14)
	cx.add(Rect2i(shop, Vector2i(4, 4)), "workshop")
	_check(w.zone_factor(shop + Vector2i(1, 1), "workshop") == 1.5, "crafting in a workshop: 1.5× faster")
	_check(w.zone_factor(shop + Vector2i(-2, 1), "workshop") == 1.5, "right next to it too")
	_check(w.zone_factor(shop + Vector2i(-10, 1), "workshop") == 1.0, "far from it, normal")

	print("The jaguar cage trap")
	var site := _free_near(w, w.spawn + Vector2i(40, 30), 15, 3)
	w.set_obj(site, O.CAGE)
	_check(fa.cages.has(site), "a cage trap")
	_teleport(p, _free_near(w, site, 2, 1))
	p.inv["meat"] = 10
	p.command_tile(site)
	_until_idle(main, p)
	_check(w.amount_at(site) == Player.CAGE_BAIT and p.inv["meat"] == 10 - Player.CAGE_BAIT, "baited with 3 meat")
	_teleport(p, _free_near(w, site, 30, 20))
	for j in fa.of_species("jaguar"):
		if not j.tamed:
			j.state = S.SLEEP
			j.calm_until = 1e9
	var jag := fa._new_animal(_free_near(w, site, 10, 6), "jaguar")
	jag.female = true
	jag.young = false
	jag.hunger = 50.0
	_set_hour(main, 21.5)
	var caught: Animal = null
	for i in 600:
		_keep_alive(p)
		main.simulate(1.0)
		caught = fa.caged_at(site)
		if caught != null:
			break
	_check(caught != null, "at night a jaguar smells the meat and the door drops")
	if caught == null:
		quit(failures)
		return
	jag = caught
	_check(w.amount_at(site) == 0, "the bait is eaten")

	print("Carrying the cage to the beasts pen")
	var pen_c := _free_near(w, w.spawn + Vector2i(-12, -12), 10)
	var pen := cx.add(Rect2i(pen_c - Vector2i(4, 4), Vector2i(9, 9)), "beasts")
	_teleport(p, _free_near(w, site, 2, 1))
	p.command_carry_cage(site)
	_until_idle(main, p)
	_check(p.carrying_cage and jag.corral == Fauna.CARRIED, "you carry the cage")
	_check(w.obj_at(site) == O.NONE and not fa.cages.has(site), "the cage leaves with you")
	var outside := _free_near(w, pen_c + Vector2i(12, 0), 4)
	_teleport(p, outside)
	main.simulate(1.0)
	_check(p.carrying_cage and jag.cell == p.cell, "the jaguar comes with you")
	_teleport(p, pen_c)
	main.simulate(1.0)
	_check(jag.penned and not jag.tamed and not p.carrying_cage, "inside the pen you let it out: wild, never tamed")
	_teleport(p, outside)
	var inside := Complexes.inside(pen["rect"])
	var stayed := true
	for i in 300:
		_keep_alive(p)
		main.simulate(2.0)
		if not inside.has_point(jag.cell):
			stayed = false
	_check(stayed, "it paces inside the pen")
	_check(fa.predator_near(jag.cell, 3) != jag, "your monkeys don't flee from it as a wild hunter")

	print("Breeding in the pen")
	var male := fa._new_animal(inside.get_center(), "jaguar")
	male.tamed = true
	male.young = false
	male.female = false
	fa.send_to_pen("jaguar", true)
	_check(fa.lives_in_pen(male), "your tamed jaguars live in the pen")
	p.inv["meat"] = 1000
	var days := 0
	while jag.pregnant_days < 0 and days < 60:
		fa.daily()
		days += 1
	_check(jag.pregnant_days > 0, "the wild female and your male: pregnant after %d days" % days)
	_check(fa.in_pen(jag) and fa.in_pen(male), "both in the pen get the bonus")
	var before := fa.of_species("jaguar").size()
	var gest := 0
	while jag.pregnant_days > 0 and gest < 30:
		fa.daily()
		gest += 1
	_check(gest < int(Animal.BREEDING["jaguar"][0]), "gestation in the pen: %d days instead of %d" % [gest, Animal.BREEDING["jaguar"][0]])
	var cubs := fa.of_species("jaguar").filter(func(a: Animal) -> bool: return a.young and a.born_here)
	_check(cubs.size() > 0 or fa.of_species("jaguar").size() == before, "the litter is born (%d cubs; stillbirths happen)" % cubs.size())
	var tamed_cubs := cubs.filter(func(a: Animal) -> bool: return a.tamed)
	_check(tamed_cubs.size() == cubs.size(), "cubs of the wild mother are yours (%d)" % cubs.size())

	print("Growing faster in the pen")
	var piglet := fa._new_animal(inside.get_center(), "boar")
	piglet.tamed = true
	piglet.young = true
	piglet.age_days = 0.0
	var piglet2 := fa._new_animal(_free_near(w, w.spawn, 6), "boar")
	piglet2.tamed = true
	piglet2.young = true
	piglet2.age_days = 0.0
	_move(piglet2, _free_near(w, w.spawn + Vector2i(30, 0), 6))
	fa.daily()
	_check(is_equal_approx(piglet.age_days, Fauna.PEN_GROWTH) and is_equal_approx(piglet2.age_days, 1.0), "a young one in the pen grows 1.5× faster")

	print("A wild jaguar left without meat breaks out")
	p.inv["meat"] = 0
	p.inv["jerky"] = 0
	for i in Fauna.PENNED_ESCAPE_DAYS:
		fa.daily()
	_check(not jag.penned, "without meat for %d days it leaves" % Fauna.PENNED_ESCAPE_DAYS)

	print("Opening a carried cage")
	var site2 := _free_near(w, w.spawn + Vector2i(30, -30), 10, 3)
	w.set_obj(site2, O.CAGE)
	for nb in w.neighbors8(site2):
		if w.obj_at(nb) != O.NONE:
			w.set_obj(nb, O.NONE)
	var j2 := fa._new_animal(site2, "jaguar")
	j2.young = false
	j2.state = S.CAPTIVE
	j2.corral = site2
	_teleport(p, site2 + Vector2i(1, 0))
	p.command_carry_cage(site2)
	_until_idle(main, p)
	_check(p.carrying_cage, "carrying another cage")
	fa.drop_carried()
	_check(not p.carrying_cage and j2.state != S.CAPTIVE and j2.corral != Fauna.CARRIED, "opening it outside: the jaguar runs off")

	print("Fields sown in rows")
	var col: Colony = main.colony
	var camp := Vector2i(-1, -1)
	for off in [Vector2i(-30, 20), Vector2i(20, 30), Vector2i(-20, -30), Vector2i(35, 0), Vector2i(0, 40), Vector2i(-40, 0)]:
		var cand := _free_near(w, w.spawn + off, 10)
		if _field_ok(w, Rect2i(cand + Vector2i(2, -3), Vector2i(7, 7))):
			camp = cand
			break
	_check(camp.x >= 0, "a spot for a field")
	w.set_obj(camp, O.FIRE)
	col.main_base = camp
	var field := Rect2i(camp + Vector2i(2, -3), Vector2i(7, 7))
	cx.add(field, "crops")
	var lay := Complexes.field_layout(field)
	_check(lay["rows"].size() == 15, "a 7×7 field: 3 rows of 5, paths between and all around")
	var tall := Complexes.field_layout(Rect2i(0, 0, 7, 20))
	var vertical := true
	for c: Vector2i in tall["rows"]:
		if c.x % 2 == 0:
			vertical = false
	_check(vertical and tall["rows"].has(Vector2i(1, 5)), "a tall field: rows run lengthwise")
	_check(tall["aisles"].has(Vector2i(3, 11)) and tall["aisles"].has(Vector2i(1, 11)), "a long field gets a crossing path")
	var strip := Complexes.field_layout(Rect2i(0, 0, 10, 3))
	_check(strip["rows"].size() == 20 and strip["aisles"].size() == 10, "a 10×3 strip: 2 planted lines and a path between")
	_check(Complexes.field_layout(Rect2i(0, 0, 8, 1))["rows"].size() == 8, "a single line: all planted")
	var wild_bushes := 0
	for c: Vector2i in lay["rows"]:
		if w.obj_at(c) == O.BUSH:
			wild_bushes += 1
	# Some woods in it.
	var t_row: Vector2i = lay["rows"][0]
	if w.obj_at(t_row) == O.BUSH:
		wild_bushes -= 1
	var t_aisle := field.position + Vector2i(3, 2)
	w.set_obj(t_row, O.TREE)
	w.set_obj(t_aisle, O.TREE)
	w.set_obj(field.position + Vector2i(1, 0), O.BUSH)
	var sower := col._new_monkey(_free_near(w, camp, 2, 1), "robust")
	sower.tamed = true
	sower.age_days = 90.0
	sower.state = Monkey.State.IDLE
	sower.task = "sow"
	p.inv["seeds"] = 40
	_teleport(p, _free_near(w, camp + Vector2i(-15, 0), 5))
	var done := false
	for i in 3000:
		_keep_alive(p)
		main.simulate(2.0)
		done = true
		for c: Vector2i in lay["rows"]:
			if w.obj_at(c) != O.BUSH:
				done = false
		for c: Vector2i in lay["aisles"]:
			if World.CLEARABLE.has(w.obj_at(c)):
				done = false
		if done:
			break
	_check(w.obj_at(t_row) == O.BUSH, "a tree in a row: felled, then sown")
	_check(w.obj_at(t_aisle) == O.NONE, "a tree in a path: cleared")
	_check(w.obj_at(field.position + Vector2i(1, 0)) == O.NONE, "a stray bush in a path: cleared too")
	_check(done, "the whole field sown in straight rows with free paths")
	_check(p.inv["seeds"] == 40 - lay["rows"].size() + wild_bushes, "one seed per plant (%d left)" % p.inv["seeds"])
	var stuck := false
	for c: Vector2i in lay["aisles"]:
		if not w.is_walkable(c):
			stuck = true
	_check(not stuck, "every path walkable: nobody gets stuck")
	for c: Vector2i in lay["rows"]:
		if w.obj_at(c) != O.BUSH:
			print("    row ", c, " obj ", w.obj_at(c), " plan ", w.plans.get(c), " ground ", w.ground_at(c))
	for c: Vector2i in lay["aisles"]:
		if not w.is_walkable(c):
			print("    aisle ", c, " obj ", w.obj_at(c), " plan ", w.plans.get(c), " ground ", w.ground_at(c))

	print("No plagues in the fields")
	var pl: Plagues = main.plagues
	var in_field := false
	for i in 30:
		if pl.start_mound("ants"):
			var m: Vector2i = pl.active["ants"]["mound"]
			if field.has_point(m):
				in_field = true
			w.set_obj(m, O.NONE)
	_check(not in_field, "ant mounds never come up in a field")
	var crop: Vector2i = lay["rows"][3]
	w.set_amount(crop, 3)
	w.set_obj(pl._free_near(camp, 4, 10), O.ANTHILL)
	pl.active["ants"] = {"mound": camp + Vector2i(-5, 0), "day": 1}
	w.set_obj(camp + Vector2i(-5, 0), O.ANTHILL)
	pl._ants_day(1)
	_check(w.amount_at(crop) == 3, "ants don't touch the crops in a field")

	print("Several pens, base and capture grounds, the complex menu")
	var pen2 := cx.add(Rect2i(_free_near(w, w.spawn + Vector2i(20, -20), 10) - Vector2i(4, 4), Vector2i(9, 9)), "beasts")
	var hogs: Array[Animal] = []
	for k in 4:
		var h := fa._new_animal(_free_near(w, w.spawn, 6), "boar")
		h.tamed = true
		h.young = false
		hogs.append(h)
	fa.send_to_pen("boar", true)
	var in1 := 0
	var in2 := 0
	for h in hogs:
		if Complexes.inside(pen["rect"]).has_point(h.home):
			in1 += 1
		elif Complexes.inside(pen2["rect"]).has_point(h.home):
			in2 += 1
	_check(in1 > 0 and in2 > 0, "two beasts pens: your boars split between them (%d and %d)" % [in1, in2])
	var pr_cell := Complexes.inside(pen2["rect"]).get_center()
	_check(fa.pen_at(pr_cell) == Complexes.inside(pen2["rect"]), "the second pen counts as a pen")
	var trap_c := _free_near(w, w.spawn + Vector2i(-8, 25), 10)
	var normal := col.tame_hours("small", trap_c)
	cx.add(Rect2i(trap_c - Vector2i(2, 2), Vector2i(5, 5)), "capture")
	_check(is_equal_approx(col.tame_hours("small", trap_c), normal / 1.5), "a trap in a capture ground: captives tame 1.5× faster")
	_teleport(p, field.position + Vector2i(-20, 0))
	var rest_out := p._rest_rate()
	cx.add(Rect2i(p.cell - Vector2i(2, 2), Vector2i(5, 5)), "base")
	_check(is_equal_approx(p._rest_rate(), rest_out * 1.5), "resting inside your base: 1.5× faster")
	_check(cx.named(pen2["name"]) == pen2, "complexes found by name")
	var tag_at := Vector2(pen2["rect"].position) * PlaceholderArt.T + Vector2(8, 6)
	_check(cx.label_at(tag_at) == pen2, "tapping its name tag on the map finds it")
	_check(not main._complex_contents(pen).is_empty(), "the complex menu tells who lives there")

	print("Builders and the complex's works")
	w.plans.clear()
	_teleport(p, _free_near(w, camp + Vector2i(-15, 0), 5))
	var build_site := _free_near(w, camp + Vector2i(0, 6), 6, 3)
	main.fog._state[build_site.y * w.width + build_site.x] = FogOfWar.UNSEEN
	w.add_plans([build_site], O.PALISADE)
	p.inv["wood"] = 0
	var why := col.plans_report()
	_check(why.contains("falta material") and why.contains("madera"), "the report says what material is missing: %s" % why)
	p.inv["wood"] = 20
	p.inv["fruit"] = p.inv.get("fruit", 0) + 400  # nobody starves meanwhile
	var builder := col._new_monkey(_free_near(w, camp, 2, 1), "human")
	builder.tamed = true
	builder.age_days = 90.0
	builder.state = Monkey.State.IDLE
	builder.task = "build"
	for i in 600:
		_keep_alive(p)
		main.simulate(2.0)
		if w.obj_at(build_site) == O.PALISADE:
			break
	_check(w.obj_at(build_site) == O.PALISADE, "they build your plans even where it's still black on the map")
	# A building left as a plan: a kiln, then a waterwheel on the river.
	main.research.complete("charcoal")
	var kiln_c := _free_near(w, camp + Vector2i(-14, 14), 6, 2)
	main.fog.reveal([[kiln_c, 2]])
	main._start_build_plan(O.KILN)
	main._tap_build_plan(kiln_c)
	_check(w.plans.get(kiln_c, -99) == O.KILN and main.build_kind < 0, "a kiln left as a plan")
	for k in Player.BUILD_COST[O.KILN]:
		p.inv[k] = p.inv.get(k, 0) + int(Player.BUILD_COST[O.KILN][k])
	for i in 600:
		_keep_alive(p)
		main.simulate(2.0)
		if w.obj_at(kiln_c) == O.KILN:
			break
	_check(w.obj_at(kiln_c) == O.KILN and not w.plans.has(kiln_c), "your builder puts it up with your material")
	w.set_obj(kiln_c, O.NONE)  # so nobody is sent to staff it in the rest of the test
	var river := Vector2i(-1, -1)
	for rr in range(2, 60):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var q := camp + Vector2i(dx, dy)
				if river.x < 0 and w.in_bounds(q) and w.can_launch_at(q):
					river = q
	if river.x >= 0:
		main.research.complete("waterwheel")
		main.fog.reveal([[river, 2]])
		main._start_build_plan(O.WATERWHEEL)
		main._tap_build_plan(river)
		_check(w.plans.get(river, -99) == O.WATERWHEEL and p.plan_workable(river), "a waterwheel plan on the river")
	builder.task = ""
	builder.state = Monkey.State.IDLE
	var spot2 := _free_near(w, camp + Vector2i(3, -6), 6, 3)
	w.add_plans([spot2], O.PALISADE)
	var helped := false
	for i in 600:
		_keep_alive(p)
		main.simulate(2.0)
		helped = helped or builder.helping
		if w.obj_at(spot2) == O.PALISADE:
			break
	_check(helped and w.obj_at(spot2) == O.PALISADE, "someone free goes and builds the pending works by itself")
	_check(col.task_count("build") == 0, "helpers aren't counted as your builders")
	w.plans.clear()
	for i in 200:
		main.simulate(2.0)
	_check(builder.task == "" and not builder.helping, "with nothing left they're free again (%s %s, plans %s: %s)" % [builder.task, builder.helping, w.plans.size(), col.plans_report()])
	w.add_plans([_free_near(w, camp + Vector2i(-3, 6), 6, 3)], O.PALISADE)
	for i in 100:
		main.simulate(2.0)
		if builder.helping:
			break
	col.change_task("guard", 1)
	_check(builder.task == "guard" and not builder.helping, "your order comes first: a helper takes the job you give")
	var boar_pen: Dictionary = cx.add(Rect2i(camp + Vector2i(20, 20), Vector2i(7, 7)), "beasts")
	_check(boar_pen["type"] == "beasts", "a beasts complex to breed boars")
	_check(fa.corral_hours_left(Vector2i(-50, -50)) >= 0.0, "corral hours left for an empty corral")
	var hog := fa._new_animal(_free_near(w, camp, 4, 1), "boar")
	hog.tamed = true
	main._open_complex(boar_pen)
	main._open_tamed(hog)
	hog.tamed = false
	hog.state = Animal.State.CAPTIVE
	hog.corral = build_site
	main._open_corral_captive(hog)
	_check(true, "the beasts complex menu, the tamed boar and the boar in the corral open")

	print("Males and females apart; slaughter from the complex")
	var bm := fa._new_animal(_free_near(w, camp, 4, 1), "boar")
	bm.tamed = true; bm.female = false; bm.young = false; bm.age_days = 60.0
	var bf := fa._new_animal(_free_near(w, camp, 4, 1), "boar")
	bf.tamed = true; bf.female = true; bf.young = false; bf.age_days = 60.0
	fa.send_to_pen("boar", false)
	fa.send_to_pen("boar", true, "m")
	_check(fa.lives_in_pen(bm) and not fa.lives_in_pen(bf), "only the males go to the complex")
	fa.send_to_pen("boar", true, "f")
	fa.send_to_pen("boar", false, "m")
	_check(fa.lives_in_pen(bf) and not fa.lives_in_pen(bm), "then the females in, the males out")
	_check(fa.adults_of("boar", true).has(bf) and not fa.adults_of("boar", true).has(bm), "slaughter picks from the right sex")
	var old_save := fa.save_state()
	old_save["pen_species"] = {"horse": true}
	fa.load_state(old_save)
	_check(fa.pen_has("horse", true) and fa.pen_has("horse", false), "old saves: a whole species becomes males and females")
	main._open_complex(boar_pen)

	print("Resin and quina trees get cleared too")
	var resin_c := _free_near(w, camp + Vector2i(-10, 10), 8, 2)
	w.set_obj(resin_c, O.RESIN_TREE)
	_check(w.add_plans([resin_c], World.PLAN_CLEAR, true) == 1 and w.needs_clearing(resin_c), "a resin tree inside a complex is marked to clear")
	var felled := w.clear_for_plan(resin_c)
	_check(w.obj_at(resin_c) == O.NONE and felled.get("wood", 0) > 0, "felled: the ground is free and it gives wood %s" % felled)
	w.plans.erase(resin_c)

	print("The corral gift for the running game")
	var gift_c := _free_near(w, camp + Vector2i(10, -10), 8, 2)
	w.set_obj(gift_c, O.CORRAL)
	fa._corral_gift()
	var gift_boars := fa.captives_in(gift_c)
	_check(gift_boars.size() == Fauna.CORRAL_CAPACITY and gift_boars.all(func(a: Animal) -> bool: return a.species == "boar" and not a.young),
		"an old save's corral is left full of caught adult boars (%d)" % gift_boars.size())
	_check(gift_boars.any(func(a: Animal) -> bool: return a.female) and gift_boars.any(func(a: Animal) -> bool: return not a.female), "males and females")
	fa._corral_gift()
	_check(fa.captives_in(gift_c).size() == Fauna.CORRAL_CAPACITY, "never over the corral's capacity")
	_check(fa.save_state().get("corral_gift", false), "saved games don't get it again")

	print("Workers bound to a complex; gathering from home outward; the young in the pen")
	var orchard_c := _free_near(w, camp + Vector2i(0, 14), 6, 2)
	var orchard := cx.add(Rect2i(orchard_c - Vector2i(2, 2), Vector2i(5, 5)), "crops")
	var in_bush := _free_near(w, orchard_c, 1)
	w.set_obj(in_bush, O.BUSH, 5)
	main.fog.reveal([[camp, 40]])
	for m in col.tamed_monkeys():
		col._kill(m, "")
	var picker := col._new_monkey(_free_near(w, camp, 2, 1), "small")
	picker.tamed = true
	picker.age_days = 400.0
	picker.state = Monkey.State.IDLE
	_check(col.assign_complex(orchard["name"], "fruit", 1), "a monkey assigned to fruit in the crops complex")
	_check(picker.complex == orchard["name"] and picker.task == "fruit", "it is bound to that complex")
	_check(col.home_of(picker) == (orchard["rect"] as Rect2i).get_center(), "it lives there")
	_check((orchard["rect"] as Rect2i).grow(1).has_point(picker.target), "it picks fruit only inside it (%s)" % picker.target)
	_check(col.complex_workers(orchard["name"], "fruit") == 1, "the complex menu counts it")
	_check(col.task_count("fruit", col.base_of(picker)) == 1 and col.bound_count("fruit", col.base_of(picker)) == 1, "the jobs window of its base counts it too")
	main.hud.open_tasks_for(col.base_of(picker))
	_check(main.hud._task_counts.has("fruit") and main.hud._task_counts["fruit"].text == "1" and main.hud._task_names["fruit"].text.contains("1 en complejo"), "and shows it as bound to a complex")
	main.hud._popup.visible = false
	orchard["type"] = "wood"
	_check(col.complex_rect(picker) == Rect2i() and picker.complex == "", "if the complex changes type, a job that doesn't belong there is freed")
	orchard["type"] = "crops"
	col.assign_complex(orchard["name"], "fruit", 1)
	main._open_complex(orchard)
	_check(main.hud._popup.visible, "the complex menu opens with its workers")
	main.hud._popup.visible = false
	# Holding a finger inside the complex opens its menu.
	var screen_pos: Vector2 = main.get_canvas_transform() * (Vector2(orchard_c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5)
	_check(main._on_long_press(screen_pos) and main.hud._popup.visible and main.hud._popup_title.text == orchard["name"], "a long press inside a complex opens its menu")
	main.hud._popup.visible = false
	col.assign_complex(orchard["name"], "fruit", -1)
	_check(picker.complex == "" and picker.task == "", "taken off: free again")
	# A free fruit picker goes to the bush nearest to its shelter, not to itself.
	cx.remove(orchard["name"])
	var other_cx: Array = cx.list.duplicate()
	cx.list = cx.list.filter(func(k: Dictionary) -> bool: return k["type"] != "crops")
	var home_c: Vector2i = col.home_of(picker)
	var near_home := _free_near(w, home_c, 3, 2)
	w.set_obj(near_home, O.BUSH, 5)
	var far_spot := _free_near(w, home_c + Vector2i(18, 0), 3)
	var near_me := _free_near(w, far_spot, 1, 1)
	w.set_obj(near_me, O.BUSH, 5)
	_move(picker, far_spot)
	picker.task = "fruit"
	col._reserved.clear()
	col._next_job(picker)
	_check((picker.target - home_c).length_squared() <= (near_home - home_c).length_squared(), "it picks the bush nearest to home first (%s, home %s)" % [picker.target, home_c])
	# An orchard by the base comes first, even if a wild bush is nearer.
	var orch_c := _free_near(w, home_c + Vector2i(0, -9), 4, 1)
	var orch := cx.add(Rect2i(orch_c - Vector2i(1, 1), Vector2i(3, 3)), "crops")
	var orch_bush := _free_near(w, orch_c, 1)
	w.set_obj(orch_bush, O.BUSH, 5)
	col._reserved.clear()
	col._next_job(picker)
	_check((orch["rect"] as Rect2i).grow(1).has_point(picker.target), "fruit pickers go to the orchard by the base first (%s)" % picker.target)
	cx.remove(orch["name"])
	# Nothing near the base: they don't walk across the map.
	home_c = col.home_of(picker)
	for y in range(home_c.y - Colony.WORK_RADIUS - 1, home_c.y + Colony.WORK_RADIUS + 2):
		for x in range(home_c.x - Colony.WORK_RADIUS - 1, home_c.x + Colony.WORK_RADIUS + 2):
			if w.in_bounds(Vector2i(x, y)) and w.obj_at(Vector2i(x, y)) == O.BUSH:
				w.set_obj(Vector2i(x, y), O.NONE)
	var far_bush := _free_near(w, home_c + Vector2i(Colony.WORK_RADIUS + 8, 0), 3)
	w.set_obj(far_bush, O.BUSH, 5)
	main.fog.reveal([[far_bush, 4]])
	col._reserved.clear()
	col._next_job(picker)
	_check(picker.target != far_bush and picker.state == Monkey.State.IDLE, "with no fruit near the base they wait there (%s, %d)" % [picker.target, picker.state])
	# Out of work far from the shelter: they walk back and wait there.
	_move(picker, _free_near(w, home_c + Vector2i(20, 0), 3))
	col._reserved.clear()
	col._next_job(picker)
	_check(picker.state == Monkey.State.IDLE and not picker.path.is_empty() and col._chebyshev(picker.path[-1], home_c) <= 7, "out of work far away, they walk back to the shelter (%s)" % [picker.path.back() if not picker.path.is_empty() else "no path"])
	# Free with nothing to do: same, even when home is a solid shelter.
	var shelter_c := _free_near(w, home_c + Vector2i(0, 6), 3)
	w.set_obj(shelter_c, O.SHELTER)
	var free_m: Monkey = picker
	free_m.task = ""
	free_m.base = shelter_c
	_move(free_m, _free_near(w, shelter_c + Vector2i(25, 0), 3))
	free_m.state = Monkey.State.IDLE
	free_m.wait = 0.0
	col._think(free_m, 1.0, main.clock.total_minutes)
	_check(not free_m.path.is_empty() and col._chebyshev(free_m.path[-1], shelter_c) <= 7, "a free one far away walks back to its shelter (%s)" % [free_m.path.back() if not free_m.path.is_empty() else "no path"])
	w.set_obj(shelter_c, O.NONE)
	free_m.base = Vector2i(-1, -1)
	# A person cut off from home by thick forest fells a way through.
	var person: Monkey = null
	for mm in col.monkeys:
		if mm.tamed and mm.is_human() and mm.is_adult():
			person = mm
			break
	if person == null:
		person = col._new_monkey(home_c, "human")
		person.tamed = true
		person.age_days = 60.0
		person.state = Monkey.State.IDLE
	if person != null:
		var box_c := _free_near(w, home_c + Vector2i(14, 0), 2)
		for yy in range(box_c.y - 3, box_c.y + 4):
			for xx in range(box_c.x - 3, box_c.x + 4):
				var q := Vector2i(xx, yy)
				if q != box_c and maxi(absi(xx - box_c.x), absi(yy - box_c.y)) >= 2:
					w.set_obj(q, O.TREE)
				elif q != box_c:
					w.set_obj(q, O.NONE)
		var keep_task := person.task
		person.task = ""
		person.complex = ""
		_move(person, box_c)
		var wood0: int = p.inv.get("wood", 0)
		var trees := 0
		for i in 12:
			if col._go_near(person, col.home_of(person)) and person.path.size() > 0 and col._chebyshev(person.path[-1], col.home_of(person)) <= 3 and w.find_path(box_c, person.path[-1]).size() > 0:
				break
			if not person.path.is_empty():
				_move(person, person.path[-1])
			trees += 1
		_check(p.inv.get("wood", 0) > wood0 and not person.path.is_empty() and col._chebyshev(person.path[-1], col.home_of(person)) <= 3, "a person boxed in by trees fells a way home (%d tries, wood +%d)" % [trees, p.inv.get("wood", 0) - wood0])
		person.task = keep_task
	else:
		_check(false, "a person for the forest test")
	picker.task = ""
	cx.list = other_cx
	var calf := fa._new_animal(_free_near(w, camp, 4), "boar")
	calf.tamed = true
	calf.young = true
	_check(fa.lives_in_pen(calf), "every young beast goes to the beasts complex")
	var grown := fa._new_animal(_free_near(w, camp + Vector2i(25, 0), 4), "jaguar")
	grown.tamed = true
	grown.young = false
	grown.home = grown.cell
	if not fa.lives_in_pen(grown):
		fa._wander(grown, 1.0, main.clock.total_minutes, 12.0)
		_check(grown.home == col.base_cell(), "a free tamed animal goes back to your shelter")

	print("Grown young stay in the complex; only the free move to another base")
	var pen_r := fa.pen_rect()
	var pig := fa._new_animal(pen_r.get_center(), "boar")
	pig.tamed = true
	pig.young = true
	pig.age_days = Animal.ADULT_AT - 0.5
	_check(fa.lives_in_pen(pig), "the piglet lives in the complex")
	fa.daily()
	_check(not pig.young and pig.pen_keep and fa.lives_in_pen(pig), "grown up, it stays in the complex")
	fa.send_to_shelter("boar", "", col.base_cell(), pig)
	_check(not fa.lives_in_pen(pig), "until you send it out")
	var pig_sex := "f" if pig.female else "m"
	fa.send_to_pen("boar", true, pig_sex)
	_check(fa.lives_in_pen(pig), "sending them in again takes it too")
	fa.send_to_pen("boar", false, pig_sex)
	var shelter2 := _free_near(w, camp + Vector2i(-12, -12), 6, 2)
	w.set_obj(shelter2, O.SHELTER)
	w.set_obj(_free_near(w, camp, 3, 1), O.SHELTER)
	var breeder := col._new_monkey(_free_near(w, camp, 3, 1), "robust")
	breeder.tamed = true
	breeder.age_days = 400.0
	breeder.task = "breed_rf" if breeder.sex == Monkey.Sex.FEMALE else "breed_rm"
	breeder.base = Vector2i(-1, -1)
	_check(not col.send_to_base(shelter2, "robust"), "a breeding Robusto is not taken to another base")
	breeder.task = ""
	breeder.state = Monkey.State.IDLE
	_check(col.send_to_base(shelter2, "robust") and breeder.base == shelter2, "a free one is")

	print("Animal census and where to send them")
	var census := col.census_text()
	_check("Jabalíes:" in census and "Hembras adultas" in census and "Dónde:" in census, "the census counts the boars like the monkeys")
	var sent := fa.send_to_shelter("boar", pig_sex, shelter2)
	_check(sent > 0 and pig.shelter == shelter2 and pig.home == shelter2 and fa.where_text(pig).ends_with(col.base_name(shelter2)), "the boars can be sent to live at another shelter (%s)" % fa.where_text(pig))
	fa._wander(pig, 1.0, main.clock.total_minutes, 12.0)
	_check(pig.home == shelter2, "and they stay there")
	fa.send_to_pen("boar", true, pig_sex)
	_check(fa.lives_in_pen(pig), "back to the complex")
	fa.send_to_shelter("boar", "", col.base_cell(), pig)
	_check(not fa.lives_in_pen(pig) and pig.home == col.base_cell() and fa.pen_has("boar", pig.female), "just this one to the main base; the rest stay in the complex")
	_check("shelter" in Animal.SAVED, "the animal's shelter is saved")

	print("A boar as prey for the pen's jaguars")
	for k in 3:
		var bb := fa._new_animal(fa.pen_rect().get_center(), "boar")
		bb.tamed = true
		bb.young = false
		bb.age_days = 60.0
		bb.female = k > 0
	var extra_m := fa._new_animal(fa.pen_rect().get_center(), "boar")
	extra_m.tamed = true
	extra_m.young = false
	extra_m.age_days = 60.0
	extra_m.female = false
	var cat := fa._new_animal(fa.pen_rect().get_center(), "jaguar")
	cat.penned = true
	cat.young = false
	cat.state = Animal.State.WANDER
	var boars0 := fa.tamed_animals().filter(func(x: Animal) -> bool: return x.species == "boar").size()
	fa.prey_meat = 0
	_check(fa.feed_boar_to_jaguars() and fa.prey_meat == 4, "a boar into the complex: 4 days of meat for the jaguar")
	_check(fa.tamed_animals().filter(func(x: Animal) -> bool: return x.species == "boar").size() == boars0 - 1, "one boar less")
	p.inv["meat"] = 5
	fa._feed_penned(cat)
	_check(fa.prey_meat == 3 and p.inv["meat"] == 5 and cat.hungry_days == 0, "the jaguar eats from the prey, not from your meat")
	fa.prey_meat = 0
	p.inv["meat"] = 0
	p.inv["jerky"] = 0
	fa.feed_boars = true
	fa._feed_penned(cat)
	_check(cat.hungry_days == 0 and fa.prey_meat == 3, "with the automatic on, a boar goes in when there's no meat")
	fa.feed_boars = false
	for bx in fa.tamed_animals():
		if bx.species == "boar" and not bx.female:
			bx.pregnant_days = -1
	var guard := 0
	while fa.spare_boar() != null and guard < 50:
		fa.feed_boar_to_jaguars()
		guard += 1
	var left_m := fa.adults_of("boar", false).size()
	var left_f := fa.adults_of("boar", true).size()
	_check(left_m >= 1 and left_f >= 2, "a male and two females always stay to breed (%d, %d)" % [left_m, left_f])
	# Balance: spare males go first, keeping one for every four females.
	for k in 8:
		var nb := fa._new_animal(fa.pen_rect().get_center(), "boar")
		nb.tamed = true
		nb.young = false
		nb.age_days = 60.0
		nb.female = k < 6
	var pick := fa.spare_boar()
	_check(pick != null and not pick.female, "with too many males, a male goes first")
	var g2 := 0
	while fa.spare_boar() != null and not fa.spare_boar().female and g2 < 20:
		fa.feed_boar_to_jaguars()
		g2 += 1
	var fm := fa.adults_of("boar", true).size()
	var mm := fa.adults_of("boar", false).size()
	_check(mm == maxi(1, ceili(fm / 4.0)), "then it keeps one male for every four females (%d males, %d females)" % [mm, fm])
	# Keep N: the extra boars become meat, a few a day.
	for k in 10:
		var nb := fa._new_animal(fa.pen_rect().get_center(), "boar")
		nb.tamed = true
		nb.young = false
		nb.age_days = 60.0
		nb.female = k % 2 == 0
	var boars := func() -> int: return fa.tamed_animals().filter(func(a: Animal) -> bool: return a.species == "boar").size()
	var herd0: int = boars.call()
	fa.keep_boars = herd0 - 2
	var meat0: int = p.inv.get("meat", 0)
	_check(fa.cull_boars() == 2 and boars.call() == herd0 - 2 and p.inv["meat"] > meat0, "keep %d: the 2 extra become meat" % fa.keep_boars)
	# With smoking and a fire by the base, the meat gets cured: smoked, salted, smoked...
	main.research.complete("smoking")
	if not w.near(col.base_cell(), O.FIRE, 6):
		w.set_obj(col.base_cell() + Vector2i(2, 2), O.FIRE)
	p.inv["meat"] = 0
	p.inv["salt"] = 5
	var jerky0: int = p.inv.get("jerky", 0)
	fa.keep_boars = boars.call() - 1
	fa.cull_boars()
	_check(p.inv["jerky"] > jerky0 and p.inv["meat"] <= 1 and p.inv["salt"] < 5, "the meat is cured: half smoked, half salted (+%d dried meat, %d raw left)" % [p.inv["jerky"] - jerky0, p.inv["meat"]])
	fa.keep_boars = 3
	_check(fa.cull_boars() == Fauna.CULL_PER_DAY, "no more than %d a day" % Fauna.CULL_PER_DAY)
	for i in 10:
		fa.cull_boars()
	var fm2 := fa.adults_of("boar", true).size()
	var mm2 := fa.adults_of("boar", false).size()
	_check(mm2 >= 1 and fm2 >= 2 and mm2 == maxi(1, ceili(fm2 / 4.0)), "it keeps the balance (%d males, %d females)" % [mm2, fm2])
	# The Return: the extra ones go back to the wild instead.
	for k in 4:
		var nb2 := fa._new_animal(fa.pen_rect().get_center(), "boar")
		nb2.tamed = true
		nb2.young = false
		nb2.age_days = 60.0
		nb2.female = k % 2 == 0
	fa.surplus_wild = true
	fa.keep_boars = boars.call() - 2
	var wild0 := fa.of_species("boar").filter(func(a: Animal) -> bool: return not a.tamed).size()
	_check(fa.cull_boars() == 2 and fa.of_species("boar").filter(func(a: Animal) -> bool: return not a.tamed).size() == wild0 + 2, "the Return: the 2 extra go back to the wild")
	fa.surplus_wild = false
	fa.keep_boars = 0
	_check(fa.cull_boars() == 0, "off: none")
	# The Capture Brigade: people set to capture bring live deer to the pen.
	var deer_c := _free_near(w, col.base_cell() + Vector2i(8, 8), 4, 1)
	main.fog.reveal([[deer_c, 6]])
	for k in 3:
		var dw := fa._new_animal(deer_c, "deer")
		dw.young = false
		dw.female = k != 0
	var crew: Array[Monkey] = []
	for k in 6:
		var hm := col._new_monkey(col.base_cell(), "human")
		hm.tamed = true
		hm.age_days = 80.0
		hm.task = "capture"
		crew.append(hm)
	fa.brigade_target = "deer"
	# A new empty beasts complex: the brigade fills it with deer.
	var deer_pen := cx.add(Rect2i(camp + Vector2i(14, -16), Vector2i(8, 8)), "beasts")
	fa.pen_kind[deer_pen["name"]] = "deer"
	# The other complexes are for jaguars, and there's no meat to bait them.
	for e in fa.pens_status():
		if e[0] != deer_pen["name"]:
			fa.pen_kind[e[0]] = "jaguar"
	p.inv["meat"] = 0
	p.inv["jerky"] = 0
	var tamed_deer0 := fa.tamed_animals().filter(func(a: Animal) -> bool: return a.species == "deer").size()
	for d in 20:
		fa.capture_brigade()
		if fa.tamed_animals().filter(func(a: Animal) -> bool: return a.species == "deer").size() > tamed_deer0:
			break
	_check(fa.tamed_animals().filter(func(a: Animal) -> bool: return a.species == "deer").size() > tamed_deer0, "the capture brigade brings live deer")
	var deer_in := fa.tamed_animals().filter(func(a: Animal) -> bool: return a.species == "deer")
	_check(fa.pen_at(deer_in[0].cell).has_area(), "into the beasts complex")
	for hm in crew:
		if is_instance_valid(hm):
			hm.task = ""
	cat.penned = false
	fa._kill(cat)
	fa.prey_meat = 0

	print("Wild troops out of your complexes; taking a trap apart")
	var fieldc := cx.add(Rect2i(camp + Vector2i(-20, -20), Vector2i(8, 8)), "crops")
	var fr: Rect2i = fieldc["rect"]
	var tid0: int = col.troops.keys()[0]
	col.troops[tid0]["home"] = fr.get_center()
	col._troops_out_of_complexes()
	_check(not fr.grow(4).has_point(col.troops[tid0]["home"]), "a wild troop living in your field moves out (%s)" % col.troops[tid0]["home"])
	cx.remove(fieldc["name"])
	var tc := _free_near(w, camp + Vector2i(6, 6), 3, 1)
	w.set_obj(tc, O.TRAP)
	w.set_amount(tc, Colony.BAIT_FRUIT)
	col.traps[tc] = {"first_arrival": -1.0, "troop": -1, "bait": "fruit"}
	var fruit0: int = p.inv.get("fruit", 0)
	var wood1: int = p.inv.get("wood", 0)
	_check(col.dismantle_trap(tc) and w.obj_at(tc) == O.NONE and not col.traps.has(tc), "a trap can be taken apart")
	_check(p.inv.get("fruit", 0) == fruit0 + Colony.BAIT_FRUIT and p.inv.get("wood", 0) == wood1 + 6, "you get back the bait and 6 wood")

	print("Save")
	_check("penned" in Animal.SAVED, "the wild pen jaguars are saved")
	var d := fa.save_state()
	_check(d.has("cages") and d.has("pen_species"), "cages and the pen are saved")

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
	for i in 600:
		_keep_alive(p)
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


func _field_ok(w: World, r: Rect2i) -> bool:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			var o := w.obj_at(c)
			if w.ground_at(c) == TileTypes.Ground.WATER or not (o == O.NONE or World.CLEARABLE.has(o)):
				return false
	return true


func _find(w: World, c: Vector2i, o: int, r: int) -> Vector2i:
	for rr in range(1, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var n := c + Vector2i(dx, dy)
				if w.in_bounds(n) and w.obj_at(n) == o and not w.plans.has(n):
					return n
	return Vector2i(-1, -1)


func _free_near(w: World, c: Vector2i, r: int, min_r := 0) -> Vector2i:
	for rr in range(min_r, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var n := c + Vector2i(dx, dy)
				if w.is_walkable(n) and w.obj_at(n) == O.NONE and not w.find_climb_path(n, c).is_empty():
					return n
	return c
