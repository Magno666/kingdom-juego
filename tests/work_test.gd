extends SceneTree
## Headless test for the work fixes: trees regrow and reforesting, miners
## dig every mineral they know, fiber gatherers, crafting many at once,
## what villages lack, weapons for your people, archers keep distance,
## breeding pairs in the breeding complex.
##   godot --headless --path . -s tests/work_test.gd

const O := TileTypes.Obj

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(2024)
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
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	col.said.connect(func(t: String) -> void: print("       [juego] ", t))
	tr.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9

	print("Trees grow back")
	var tree := _find(w, p.cell, O.TREE)
	for k in 10:
		w.take(tree)
	_check(w.obj_at(tree) == O.STUMP, "a felled tree leaves a stump")
	w.advance(World.STUMP_REGROW_MINUTES + 1.0)
	_check(w.obj_at(tree) == O.TREE and w.amount_at(tree) > 0, "after 8 days it's a tree again")
	var spot := _free_near(w, p.cell, 3, 1)
	w.add_plans([spot], World.PLAN_TREE)
	_check(p.apply_plan(spot) and w.obj_at(spot) == O.SAPLING, "reforest: a sapling")
	w.advance(World.SAPLING_GROW_MINUTES + 1.0)
	_check(w.obj_at(spot) == O.TREE, "in 5 days a tree")

	print("Miners dig everything they know")
	for t in ["flint_tools", "cordage", "spear", "mining"]:
		r.complete(t)
	var base := col.base_cell()
	var ore := _free_near(w, base, 6, 4)
	w.set_obj(ore, O.ORE_COPPER)
	var rock := _free_near(w, base, 3, 2)
	w.set_obj(rock, O.ROCK)
	var miner := col._new_monkey(base, "human")
	miner.tamed = true
	miner.age_days = 80.0
	miner.state = Monkey.State.IDLE
	col.change_task("stone", 1)
	var copper0: int = p.inv.get("copper_ore", 0)
	for i in 1200:
		_keep(p)
		main.simulate(2.0)
		if p.inv.get("copper_ore", 0) > copper0:
			break
	_check(p.inv.get("copper_ore", 0) > copper0, "a miner brings copper ore, not only stone (%d)" % p.inv.get("copper_ore", 0))
	col.change_task("stone", -1)

	print("Fiber")
	var vine := _free_near(w, base, 5, 3)
	w.set_obj(vine, O.VINE, World.START_AMOUNT.get(O.VINE, 2))
	var small := col._new_monkey(base, "small")
	small.tamed = true
	small.age_days = 40.0
	small.state = Monkey.State.IDLE
	col.change_task("fiber", 1)
	_check(col.task_count("fiber") >= 1, "small monkeys gather fiber")
	var fiber0: int = p.inv.get("fiber", 0)
	for i in 400:
		_keep(p)
		main.simulate(2.0)
		if p.inv.get("fiber", 0) > fiber0:
			break
	_check(p.inv.get("fiber", 0) > fiber0, "they bring fiber (%d)" % p.inv.get("fiber", 0))
	col.change_task("fiber", -1)

	print("Craft many at once")
	p.inv["fiber"] = 16
	p.inv["rope"] = 0
	_check(p.craftable("rope") == 5, "16 fiber: you can make 5 ropes")
	p.command_craft("rope", 5)
	_until_idle(main, p)
	_check(p.inv["rope"] == 5 and p.inv["fiber"] == 1, "5 ropes in one order (%d, fiber left %d)" % [p.inv["rope"], p.inv["fiber"]])
	p.inv["fiber"] = 6
	p.command_craft("rope", 10)
	_until_idle(main, p)
	_check(p.inv["rope"] == 7, "asking for more than you can, it stops when the fiber runs out")

	print("What villages lack")
	var v := 0
	var want := tr.want_of(v)
	_check(not want.is_empty(), "%s lacks %d %s" % [tr.villages[v]["name"], want[1], want[0]])
	p.inv[want[0]] = want[1]
	var att: float = tr.villages[v]["attitude"]
	tr.give_want(v)
	_check(tr.villages[v]["attitude"] >= att + Tribes.WANT_ATTITUDE - 0.1, "helping them is worth a lot (%.0f -> %.0f)" % [att, tr.villages[v]["attitude"]])
	_check(tr.want_of(v).is_empty(), "then they don't ask again for a few days")

	print("Weapons for your people")
	var cq := tr.conquest
	for m in col.tamed_monkeys():
		col._kill(m, "")
	for k in 4:
		var h := col._new_monkey(p.cell, "human")
		h.tamed = true
		h.age_days = 80.0
	var bare := cq.your_strength()
	p.inv["iron_weapons"] = 5
	_check(cq.armory().size() == 4, "you keep one, 4 go to your people")
	_check(cq.your_strength() >= bare + 4 * 8, "armed people fight much better (%d -> %d)" % [bare, cq.your_strength()])

	print("Archers keep their distance")
	# Your people would come out to defend the camp: keep them away for this one.
	for m in col.tamed_monkeys():
		m.sick = true
	var raider := tr._new_person(tr._walkable_near(p.cell + Vector2i(12, 0)), 0, Person.Role.RAIDER)
	raider.state = Person.State.RAID
	tr.villages[0]["raiding"] = true
	p.health = 100.0
	var closest := 99
	for i in 120:
		_keep(p)
		main.simulate(1.0)
		if is_instance_valid(raider) and not raider.is_dead():
			closest = mini(closest, raider.distance_to_cell(p.cell))
	_check(closest >= 2 and closest <= Tribes.ARROW_RANGE, "the archer stops at bow range (%d tiles), not glued to you" % closest)
	for m in col.tamed_monkeys():
		m.sick = false
	if is_instance_valid(raider):
		tr._despawn(raider)

	print("Breeding pairs")
	var cx := Rect2i(base + Vector2i(-3, -3), Vector2i(7, 7))
	main.complexes.add(cx, "primates")
	for k in 2:
		var mm := col._new_monkey(base, "small")
		mm.tamed = true
		mm.age_days = 40.0
		mm.sex = Monkey.Sex.MALE if k == 0 else Monkey.Sex.FEMALE
		mm.state = Monkey.State.IDLE
	col.change_task("breed_m", 1)
	col.change_task("breed_f", 1)
	_check(col.task_count("breed_m") == 1 and col.task_count("breed_f") == 1, "you send a male and a female")
	var fem: Monkey = null
	for m in col.tamed_monkeys():
		if m.task == "breed_f":
			fem = m
	for i in 200:
		_keep(p)
		main.simulate(2.0)
	_check(cx.grow(1).has_point(fem.cell), "they go to the breeding complex")
	_check(col._breed_factor(fem) == Colony.COMPLEX_BREED_FACTOR, "paired in the complex they breed %.0fx more" % Colony.COMPLEX_BREED_FACTOR)

	print("The pen is a nursery")
	var baby := col._new_monkey(Complexes.inside(cx).get_center(), "small")
	baby.tamed = true
	baby.age_days = 5.0
	baby.state = Monkey.State.IDLE
	var outside_baby := col._new_monkey(tr._walkable_near(cx.position + Vector2i(-12, 0)), "small")
	outside_baby.tamed = true
	outside_baby.age_days = 5.0
	outside_baby.state = Monkey.State.IDLE
	outside_baby.cell = tr._walkable_near(cx.position + Vector2i(-12, 0))
	p.inv["fruit"] = 500
	col._daily()
	_check(is_equal_approx(baby.age_days, 5.0 + Colony.PEN_GROWTH) and is_equal_approx(outside_baby.age_days, 6.0),
		"young in the pen grow 1.5x (%.1f vs %.1f outside)" % [baby.age_days, outside_baby.age_days])
	fem.cell = Complexes.inside(cx).get_center()
	fem.pregnant_days = 12
	var days := 0
	while fem.pregnant_days > 0 and days < 30:
		main.clock.total_minutes += 1440.0
		col._daily()
		days += 1
	_check(days <= 9, "a 12-day pregnancy in the pen takes %d days" % days)
	for i in 200:
		_keep(p)
		main.simulate(2.0)
	_check(cx.has_point(outside_baby.cell), "a young one goes to the nursery pen and stays there")

	print("Breeding pens: size = pairs, palisade and a gate for yours")
	_check(Complexes.pairs_in(Rect2i(0, 0, 8, 8)) == 6 and Complexes.pairs_in(Rect2i(0, 0, 4, 4)) == 0,
		"an 8x8 pen fits 6 pairs; a 4x4 one none")
	var pen := Rect2i(base + Vector2i(8, -4), Vector2i(7, 7))
	var f := Complexes.fence(pen)
	_check(f["walls"].size() == 20 and f["gates"].size() == 4, "a 7x7 pen: 20 palisade tiles and a gate on each side")
	for c in f["walls"]:
		w.set_obj(c, O.NONE)
		w.set_ground(c, TileTypes.Ground.GRASS)
		w.set_obj(c, O.PALISADE)
	for g in f["gates"]:
		w.set_obj(g, O.NONE)
		w.set_ground(g, TileTypes.Ground.GRASS)
		w.set_obj(g, O.GATE)
	var inside := pen.get_center()
	w.set_obj(inside, O.NONE)
	w.set_ground(inside, TileTypes.Ground.GRASS)
	var gate_c: Vector2i = f["gates"][1]
	var outside := gate_c + Vector2i(0, 2)
	w.set_obj(outside, O.NONE)
	w.set_obj(gate_c + Vector2i(0, 1), O.NONE)
	w.set_ground(outside, TileTypes.Ground.GRASS)
	w.set_ground(gate_c + Vector2i(0, 1), TileTypes.Ground.GRASS)
	_check(not w.find_climb_path(outside, inside, true).is_empty(), "your monkeys walk in through the closed gate")
	_check(w.find_climb_path(outside, inside, false).is_empty(), "wild animals can't get in")

	print("Breeders stay in the pen")
	main.complexes.add(pen, "primates")
	var breeder := col._new_monkey(inside, "small")
	breeder.tamed = true
	breeder.age_days = 40.0
	breeder.sex = Monkey.Sex.FEMALE
	breeder.state = Monkey.State.IDLE
	breeder.task = "breed_f"
	_check(col.in_pen(breeder), "she's in the pen")
	var jag := fa._new_animal(outside, "jaguar")
	jag.state = Animal.State.WANDER
	_check(not col._flee_predator(breeder), "a jaguar outside: she doesn't run out of the pen")
	col.whistle()
	_check(breeder.escort_until <= main.clock.total_minutes, "the whistle doesn't pull breeders out")
	col.release_escort()
	main.fauna.release_escort()
	fa._kill(jag)

	print("Breeding by species")
	var rb := col._new_monkey(inside, "robust")
	rb.tamed = true
	rb.age_days = 90.0
	rb.sex = Monkey.Sex.MALE
	rb.state = Monkey.State.IDLE
	_check(rb.can_do("breed_rm") and not rb.can_do("breed_m"), "a Robusto male goes to 'Criar Robustos ♂', not to the small monkeys' row")
	_check(not breeder.can_do("breed_rf") and breeder.can_do("breed_f"), "a small female only to 'Criar monos ♀'")

	print("Watchtower lands: they gather far away and it goes straight to your stock")
	var tbase: Vector2i = col.base_cell()
	var tower_c := tr._walkable_near(tbase + Vector2i(Colony.WORK_RADIUS + 15, 0))
	w.set_obj(tower_c, O.WATCHTOWER)
	for y in range(tbase.y - Colony.WORK_RADIUS - 2, tbase.y + Colony.WORK_RADIUS + 3):
		for x in range(tbase.x - Colony.WORK_RADIUS - 2, tbase.x + Colony.WORK_RADIUS + 3):
			if w.in_bounds(Vector2i(x, y)) and w.obj_at(Vector2i(x, y)) == O.BUSH:
				w.set_obj(Vector2i(x, y), O.NONE)
	var far_bush := _free_near(w, tower_c + Vector2i(0, 4), 3, 1)
	w.set_obj(far_bush, O.BUSH, 5)
	main.fog.reveal([[tower_c, 20]])
	var picker2 := col._new_monkey(tr._walkable_near(tbase + Vector2i(1, 1)), "human")
	picker2.tamed = true
	picker2.age_days = 80.0
	picker2.state = Monkey.State.IDLE
	picker2.task = "fruit"
	col._reserved.clear()
	col._unreachable.clear()
	col._next_job(picker2)
	_check(picker2.target.x >= 0 and col.in_tower_lands(picker2.target) and picker2.distance_to_cell(picker2.target) > Colony.WORK_RADIUS, "with nothing near the base, they go gather in your tower's lands (%s)" % picker2.target)
	picker2.cell = far_bush + Vector2i(1, 0)
	picker2.carry = 4
	picker2.carry_kind = "fruit"
	var fr0: int = p.inv.get("fruit", 0)
	col._go_base(picker2)
	_check(p.inv.get("fruit", 0) == fr0 + 4 and picker2.carry == 0, "what they gather there goes straight to your stock")
	picker2.task = ""
	w.set_obj(tower_c, O.NONE)

	print("Your people use the tools in your stock")
	var lumber := col._new_monkey(inside, "human")
	lumber.tamed = true
	lumber.age_days = 80.0
	lumber.task = "wood"
	var plain := col._work_minutes(lumber)
	p.inv["copper_tools"] = 1
	col._assign_tools()
	_check(col._work_minutes(lumber) < plain and col.tools_in_use().get("copper", 0) == 1, "a woodcutter with copper tools chops faster (%.0f -> %.0f min)" % [plain, col._work_minutes(lumber)])
	p.inv["copper_tools"] = 0
	col._assign_tools()
	lumber.task = ""

	print("Grown Robustos: females breed, males join your army")
	var rf := col._new_monkey(inside, "robust")
	rf.tamed = true
	rf.sex = Monkey.Sex.FEMALE
	rf.age_days = float(rf.spec()["adult_at"]) - 0.5
	rf.state = Monkey.State.IDLE
	var rm := col._new_monkey(inside, "robust")
	rm.tamed = true
	rm.sex = Monkey.Sex.MALE
	rm.age_days = float(rm.spec()["adult_at"]) - 0.5
	rm.state = Monkey.State.IDLE
	col._daily()
	_check(rf.task == "breed_rf", "a grown Robusta stays to breed")
	_check(rm.escort_until > main.clock.total_minutes and rm.task == "", "a grown Robusto joins your army")
	rf.task = ""
	col.release_escort()

	print("Young grown in the breeding complex stay in it")
	var cub := col._new_monkey(inside, "small")
	cub.tamed = true
	cub.born_here = true
	cub.age_days = float(cub.spec()["adult_at"]) - 0.5
	cub.state = Monkey.State.IDLE
	col._daily()
	_check(cub.is_adult() and cub.nursery, "grown up, it stays in the complex")
	for i in 20:
		cub.wait = 0.0
		col._think(cub, 1.0, main.clock.total_minutes)
		cub.walk(30.0)
	_check(col.in_pen(cub) and cub.task == "", "it waits inside, not out at the shelter (%s)" % cub.cell)
	col.whistle("small", true)
	_check(not cub.nursery and cub.escort_until > main.clock.total_minutes, "a whistle takes it out")
	col.release_escort()

	print("Small monkeys on guard")
	var guards: Array[Monkey] = []
	for k in 6:
		var gm := col._new_monkey(tr._walkable_near(p.cell + Vector2i(k % 3, 2)), "small")
		gm.tamed = true
		gm.age_days = 40.0
		gm.state = Monkey.State.IDLE
		gm.task = "guard"
		guards.append(gm)
	var raider2 := tr._new_person(tr._walkable_near(p.cell + Vector2i(1, 3)), 0, Person.Role.RAIDER)
	raider2.state = Person.State.RAID
	tr.villages[0]["raiding"] = true
	var driven := false
	for i in 300:
		_keep(p)
		raider2.path.clear()
		for gm in guards:
			gm.cell = raider2.cell + Vector2i(1, 0)
		tr._robust_guards(2.0)
		if not is_instance_valid(raider2) or raider2.is_dead() or raider2.state == Person.State.RETREAT:
			driven = true
			break
	_check(driven, "a band of guard monkeys drives a raider off (or brings him down)")
	_check(tr.conquest.army().filter(func(u: Array) -> bool: return u[0] is Monkey and u[0].species == "small").size() > 0,
		"guard monkeys count in your army (weak, 1 each)")
	for gm in guards:
		col._kill(gm, "")

	print("Plants: quina, herbs, resin")
	var qspot := _free_near(w, base, 5, 3)
	w.set_obj(qspot, O.QUINA_TREE)
	var gatherer := col._new_monkey(base, "small")
	gatherer.tamed = true
	gatherer.age_days = 40.0
	gatherer.state = Monkey.State.IDLE
	col.change_task("plants", 1)
	_check(col.task_count("plants") >= 1, "small monkeys gather plants")
	var q0: int = p.inv.get("quina", 0)
	var h0: int = p.inv.get("herbs", 0)
	for i in 600:
		_keep(p)
		main.simulate(2.0)
		if p.inv.get("quina", 0) > q0 or p.inv.get("herbs", 0) > h0:
			break
	_check(p.inv.get("quina", 0) > q0 or p.inv.get("herbs", 0) > h0, "they bring quina or herbs (quina %d, herbs %d)" % [p.inv.get("quina", 0), p.inv.get("herbs", 0)])
	col.change_task("plants", -1)

	print("Shelters are bases")
	if w.shelters.is_empty():
		w.set_obj(_free_near(w, base, 2, 1), O.SHELTER)
	base = col.base_cell()
	var far := Vector2i(-1, -1)
	var origin := tr._walkable_near(base + Vector2i(1, 1))
	for rr in range(25, 40):
		var c := _free_near(w, origin, rr, rr)
		if c != origin:
			far = c
			break
	w.set_obj(far, O.SHELTER)
	var tree2 := _find(w, far, O.TREE)
	var worker := col._new_monkey(base, "robust")
	worker.tamed = true
	worker.age_days = 90.0
	worker.state = Monkey.State.IDLE
	worker.task = "wood"
	_check(col.send_to_base(far, "robust"), "send a Robusto to the far shelter")
	var sent: Monkey = null
	for m in col.at_base(far):
		sent = m
	_check(sent != null and col.home_of(sent) == far, "it lives there now")
	for i in 600:
		_keep(p)
		main.simulate(2.0)
		if sent.distance_to_cell(far) <= Colony.WORK_RADIUS and sent.state == Monkey.State.RETURN:
			break
	_check(sent.distance_to_cell(far) <= Colony.WORK_RADIUS, "it works around its base (%d tiles from it)" % sent.distance_to_cell(far))
	var wood0: int = p.inv["wood"]
	for i in 600:
		_keep(p)
		main.simulate(2.0)
		if p.inv["wood"] > wood0:
			break
	_check(p.inv["wood"] > wood0 and sent.distance_to_cell(far) <= 7, "and drops the wood at that shelter (then waits by it)")
	print("Jobs per base")
	var home_r := col._new_monkey(tr._walkable_near(col.base_cell() + Vector2i(1, 1)), "robust")
	home_r.tamed = true
	home_r.age_days = 90.0
	home_r.state = Monkey.State.IDLE
	sent.task = ""
	sent.state = Monkey.State.IDLE
	home_r.task = ""
	col.change_task("stone", 1, far)
	_check(sent.task == "stone" and home_r.task == "", "'Minar +' at the far shelter only takes someone living there")
	_check(col.task_count("stone", far) == 1 and col.task_count("stone", col.base_cell()) == 0, "counts per base")
	_check(col.base_name(col.base_cell()) == "Base principal" and col.base_name(far).begins_with("Refugio"), "bases have names")
	col.change_task("stone", -1, col.base_cell())
	_check(sent.task == "stone", "'-' at the main base doesn't touch the far one")
	col.change_task("stone", -1, far)
	_check(sent.task == "", "'-' at the far shelter does")
	_check(col.send_to_base(col.base_cell(), "robust") and col.home_of(sent) == col.base_cell(), "you can bring it back")
	w.set_obj(far, O.NONE)
	_check(col.home_of(sent) == col.base_cell(), "if the shelter is gone, they go home")

	print("Trap: report and release")
	var trap := _free_near(w, p.cell, 4, 2)
	w.set_obj(trap, O.TRAP)
	var caps: Array[Monkey] = []
	for k in 3:
		var cm := col._new_monkey(trap, "small")
		cm.state = Monkey.State.CAPTIVE
		cm.trap = trap
		cm.hours_unfed = 80.0 if k == 0 else 5.0
		caps.append(cm)
	var rep := col.trap_report(trap)
	_check(rep.size() == 3 and rep[0].contains("débil"), "the trap window says who is weak and who is still furious")
	_teleport(p, _free_near(w, trap, 12, 9))
	_check(col.release_trap(trap) == 0, "you must be next to the trap to open it")
	_teleport(p, _free_near(w, trap, 1, 1))
	_check(col.release_trap(trap) == 3 and col.captives_in(trap).is_empty(), "release: they go back to the forest")
	_check(caps.all(func(m: Monkey) -> bool: return m.state == Monkey.State.WANDER and m.troop >= 0), "as wild monkeys of a troop")

	print("Choosing the bait")
	var trap2 := _free_near(w, p.cell, 4, 2)
	w.set_obj(trap2, O.TRAP)
	p.inv["fruit"] = 10
	p.inv["honey"] = 3
	col.next_bait = "fruit"
	col.bait_trap(trap2)
	_check(col.traps[trap2]["bait"] == "fruit" and p.inv["honey"] == 3, "you choose fruit even having honey")
	w.set_amount(trap2, 0)
	col.next_bait = "honey"
	col.bait_trap(trap2)
	_check(col.traps[trap2]["bait"] == "honey" and p.inv["honey"] == 2, "or honey")
	var tid0: int = col.troops.keys()[0]
	var home: Vector2i = col.troops[tid0]["home"]
	col.troops[tid0]["wary_until"] = 0.0
	_check(col.smell_report(home + Vector2i(3, 0), "fruit").contains("olerán"), "the trap window says a troop will smell it")
	col.troops[tid0]["wary_until"] = main.clock.total_minutes + 2880.0
	var lone := true
	for t2 in col.troops.keys():
		if t2 != tid0 and Vector2(col.troops[t2]["home"]).distance_to(Vector2(home)) < 16.0:
			lone = false
	if lone:
		_check(col.smell_report(home + Vector2i(3, 0), "fruit").contains("desconfía"), "or that they distrust it")
	_check(col.smell_report(Vector2i(2, 2), "fruit").contains("Ningún grupo"), "or that nobody lives near")

	print("Wild troops have young")
	var pop0 := col.monkeys.filter(func(m: Monkey) -> bool: return not m.tamed and m.troop >= 0).size()
	for d in 60:
		col._wild_births()
	var pop1 := col.monkeys.filter(func(m: Monkey) -> bool: return not m.tamed and m.troop >= 0).size()
	_check(pop1 > pop0, "wild monkeys breed slowly (%d -> %d in 60 days)" % [pop0, pop1])
	var capped := true
	for t3 in col.troops.keys():
		if col._troop_members(t3).size() > Colony.WILD_TROOP_CAP[col.troops[t3]["species"]]:
			capped = false
	_check(capped, "but each troop has a limit")

	print("Camp fire stays put")
	var fires_backup: Array = w.fires.duplicate()
	var shelters_backup: Array = w.shelters.duplicate()
	var mb0 := col.main_base
	w.shelters.clear()
	var f1 := _free_near(w, tr._walkable_near(w.spawn + Vector2i(2, 2)), 3, 1)
	w.set_obj(f1, O.FIRE)
	var f2 := tr._walkable_near(f1 + Vector2i(0, -25))
	w.set_obj(f2, O.FIRE)
	col.main_base = Vector2i(-1, -1)
	w.fires.erase(f2)
	w.fires.push_front(f2)
	var camp1 := col.base_cell()
	_check(camp1 != f2, "a fire earlier in the map's list doesn't become your camp")
	col.set_camp(f2)
	_check(col.base_cell() == f2, "you can make another fire your camp")
	w.set_obj(f1, O.NONE)
	w.set_obj(f2, O.NONE)
	w.fires.clear()
	w.fires.append_array(fires_backup)
	w.shelters.clear()
	w.shelters.append_array(shelters_backup)
	col.main_base = mb0

	print("Main base stays put")
	var main0 := col.base_cell()
	var north := tr._walkable_near(main0 + Vector2i(0, -20))
	w.set_obj(north, O.SHELTER)
	w.shelters.erase(north)
	w.shelters.push_front(north)
	_check(col.base_cell() == main0, "a shelter earlier in the map's list doesn't steal the main base")
	col.set_main_base(north)
	_check(col.base_cell() == north, "you choose the main base")
	col.set_main_base(main0)

	print("Who does a job")
	for m in col.tamed_monkeys():
		col._kill(m, "")
	var hh := col._new_monkey(tr._walkable_near(main0 + Vector2i(1, 0)), "human")
	hh.tamed = true
	hh.age_days = 80.0
	hh.state = Monkey.State.IDLE
	var rr := col._new_monkey(tr._walkable_near(main0 + Vector2i(1, 1)), "robust")
	rr.tamed = true
	rr.age_days = 90.0
	rr.state = Monkey.State.IDLE
	for m in col.tamed_monkeys():
		m.task = ""
		m.base = main0
	col.change_task("stone", 1, Vector2i(-1, -1), "human")
	_check(hh.task == "stone" and rr.task == "", "'Personas' + Minar sends a person, not the Robusto")
	_check(col.task_count("stone", Vector2i(-1, -1), "human") == 1, "counts per type")
	hh.task = ""

	print("Sowing and reforesting")
	var sow := _free_near(w, tr._walkable_near(main0 + Vector2i(2, 2)), 4, 1)
	w.add_plans([sow], World.PLAN_TREE)
	col.change_task("reforest", 1, Vector2i(-1, -1), "robust")
	_check(rr.task == "reforest", "a Robusto goes to reforest")
	_check(not col.can_anyone("research", Vector2i(-1, -1), "robust") and col.can_anyone("research", Vector2i(-1, -1), "human"),
		"Robustos can't research (the row is hidden for them); people can")
	for i in 300:
		_keep(p)
		main.simulate(2.0)
		if w.obj_at(sow) == O.SAPLING:
			break
	_check(w.obj_at(sow) == O.SAPLING, "it plants the sapling")
	rr.task = ""

	print("Artisans")
	col.auto_keep = false
	col.craft_orders.clear()
	r.complete("cordage")
	p.inv["fiber"] = 30
	var rope0: int = p.inv.get("rope", 0)
	col.change_task("craft", 1, Vector2i(-1, -1), "human")
	_check(hh.task == "craft", "a person becomes an artisan")
	col.order_craft("rope", 3)
	for i in 400:
		_keep(p)
		main.simulate(2.0)
		if p.inv.get("rope", 0) >= rope0 + 3:
			break
	_check(p.inv.get("rope", 0) == rope0 + 3 and p.inv["fiber"] == 21, "the artisan makes the 3 ropes you ordered with your fiber")
	_check(col.craft_orders.is_empty(), "the order is done")
	# Standing order: keep 20 in stock, always.
	p.inv["rope"] = Colony.KEEP_STOCK - 2
	p.inv["fiber"] = 60
	_check(col.toggle_keep("rope") and col.keeps("rope"), "'Mantener' on rope")
	for i in 600:
		_keep(p)
		main.simulate(2.0)
		if p.inv["rope"] >= Colony.KEEP_STOCK:
			break
	_check(p.inv["rope"] == Colony.KEEP_STOCK, "they make rope up to the target (%d)" % p.inv["rope"])
	var fiber_kept: int = p.inv["fiber"]
	_sim_keep(main, p, 300.0)
	_check(p.inv["fiber"] == fiber_kept and col.keeps("rope"), "at the target they stop, and the order stays")
	p.inv["rope"] -= 3
	for i in 600:
		_keep(p)
		main.simulate(2.0)
		if p.inv["rope"] >= Colony.KEEP_STOCK:
			break
	_check(p.inv["rope"] == Colony.KEEP_STOCK, "you use some: they make more")
	_check(not col.toggle_keep("rope") and col.craft_orders.is_empty(), "taken off")
	# Everything you learn is kept at 500 by itself (unless you take it off).
	col.auto_keep = true
	col.keep_removed.clear()
	col.sync_keep()
	_check(col.keeps("rope"), "auto: a recipe you know is kept at 500")
	col.toggle_keep("rope")
	col.sync_keep()
	_check(not col.keeps("rope"), "taken off by hand, it isn't added back")
	col.toggle_keep("rope")
	p.inv["stone"] = 600
	_check(not col.mined_full("stone"), "what comes out of the ground has no limit")
	col.auto_keep = false
	col.craft_orders.clear()
	_check(Colony.KEEP_STOCK == 500 and col.target_of("rope") == 500, "the target is 500 by default")
	_check(col.raise_target("rope") == 1000 and col.target_of("rope") == 1000, "and it can go up")
	col.stock_target.erase("rope")
	# From Jobs: an artisan just for rope, up to the target.
	col.change_task("craft", -1, Vector2i(-1, -1), "human")
	col.change_task("craft:rope", 1, Vector2i(-1, -1), "human")
	_check(col.task_count("craft:rope") == 1 and hh.craft_pick == "rope", "Jobs: one person makes only rope")
	p.inv["rope"] = col.target_of("rope") - 2
	p.inv["fiber"] = 60
	for i in 600:
		_keep(p)
		main.simulate(2.0)
		if p.inv["rope"] >= col.target_of("rope"):
			break
	_check(p.inv["rope"] == col.target_of("rope"), "it makes rope up to the target (%d)" % p.inv["rope"])
	# Rope full: meanwhile it helps with whatever else you're short of.
	col.craft_orders.append({"recipe": "spear", "left": 0, "keep": 500})
	if not r.has("spear"):
		r.complete("spear")
	p.inv["spear"] = 0
	p.inv["wood"] = 500
	p.inv["flint"] = 50
	p.inv["fiber"] = 50
	hh.next_try = 0.0
	for i in 120:
		_keep(p)
		main.simulate(2.0)
		if hh.craft_recipe == "spear":
			break
	_check(hh.craft_recipe == "spear" and int(p.inv["rope"]) <= col.target_of("rope"), "with its rope full it helps making spears")
	col.craft_orders.clear()
	hh.craft_recipe = ""
	col.change_task("craft:rope", -1, Vector2i(-1, -1), "human")
	_check(col.task_count("craft:rope") == 0 and hh.task == "" and hh.craft_pick == "", "taken off rope: free again")
	# A new craft unlocked: a person from your army goes to make it.
	hh.escort_until = main.clock.total_minutes + Colony.ESCORT_MINUTES
	col.sync_keep()
	if not r.has("smoking"):
		r.complete("smoking")
		_check(hh.task == "craft" and r.recipes[hh.craft_pick]["requires"] == "smoking" and hh.escort_until <= main.clock.total_minutes,
			"new craft: one of your army becomes its artisan (%s)" % hh.craft_pick)
	hh.task = ""
	hh.craft_pick = ""

	print("Primary materials have no limit; every furnace has a person by it")
	_check(col.unlimited("iron") if r.recipes.has("iron") else true, "iron has no limit")
	_check(not col.unlimited("rope"), "rope stops at its target")
	var fc := tr._walkable_near(col.base_cell() + Vector2i(-12, 9))
	w.set_obj(fc, O.FURNACE)
	_check(w.stations.has(fc), "the world knows the furnace")
	var smith := col._new_monkey(tr._walkable_near(col.base_cell()), "human")
	smith.tamed = true
	smith.age_days = 80.0
	smith.state = Monkey.State.IDLE
	var placed := col.staff_stations()
	var by_furnace := col.tamed_monkeys().filter(func(m: Monkey) -> bool: return m.task == "craft" and m.station == fc)
	_check(placed >= 1 and by_furnace.size() == 1 and col.home_of(by_furnace[0]) == fc, "a free person goes to stay by the furnace")
	_check(col.staff_stations() == 0, "and only one for it")
	# A second furnace right by it gets its own person, not the same one.
	var fc2 := tr._walkable_near(fc + Vector2i(3, 0))
	w.set_obj(fc2, O.FURNACE)
	var busy := {}
	for m in col.tamed_monkeys():
		if m.is_human() and m.task == "":
			busy[m] = true
			m.task = "stone"  # nobody free: only your army is left
	var soldier := col._new_monkey(tr._walkable_near(p.cell), "human")
	soldier.tamed = true
	soldier.age_days = 80.0
	soldier.state = Monkey.State.IDLE
	soldier.away = true
	soldier.task = "wood"
	soldier.escort_until = main.clock.total_minutes + 600.0
	col.staff_stations()
	_check(soldier.task == "craft" and soldier.station == fc2 and not soldier.away and soldier.escort_until == 0.0,
		"with nobody free, a soldier leaves the army to stay by the new furnace")
	for m in busy:
		m.task = ""
	for m in col.tamed_monkeys():
		if m.station == fc or m.station == fc2:
			m.task = ""
			m.station = Vector2i(-1, -1)
	w.set_obj(fc, O.NONE)
	w.set_obj(fc2, O.NONE)

	print("Whistle calls every fighter")
	var boar_w := fa._new_animal(tr._walkable_near(p.cell + Vector2i(8, 0)), "boar")
	boar_w.tamed = true
	boar_w.young = false
	var horse_w := fa._new_animal(tr._walkable_near(p.cell + Vector2i(-8, 0)), "horse")
	horse_w.tamed = true
	horse_w.young = false
	var robust_w := col._new_monkey(tr._walkable_near(p.cell + Vector2i(0, 8)), "robust")
	robust_w.tamed = true
	robust_w.age_days = 90.0
	robust_w.state = Monkey.State.IDLE
	_check(fa.whistle() >= 2 and col.whistle() >= 1, "boars, horses, Robustos answer the whistle")
	for i in 50:
		_keep(p)
		main.simulate(2.0)
	_check(boar_w.distance_to_cell(p.cell) <= 4 and horse_w.distance_to_cell(p.cell) <= 4 and robust_w.distance_to_cell(p.cell) <= 4,
		"they come to you (boar %d, horse %d, Robusto %d tiles)" % [boar_w.distance_to_cell(p.cell), horse_w.distance_to_cell(p.cell), robust_w.distance_to_cell(p.cell)])

	print("Whistle a group, send them back to work")
	robust_w.task = "wood"
	var human_w := col._new_monkey(tr._walkable_near(p.cell + Vector2i(2, 2)), "human")
	human_w.tamed = true
	human_w.age_days = 80.0
	human_w.state = Monkey.State.IDLE
	human_w.task = "wood"
	col.release_escort()
	fa.release_escort()
	col.whistle("robust")
	_check(col.escorting("robust") >= 1 and col.escorting("human") == 0, "whistling Robustos calls only Robustos")
	for i in 300:
		main.simulate(2.0)
	_check(col.escorting("robust") >= 1, "10 game hours later they still follow you (until 'Al trabajo')")
	col.whistle("human")
	_check(col.release_escort("robust") >= 1 and col.escorting("robust") == 0 and col.escorting("human") >= 1,
		"'Al trabajo' for Robustos sends only them back")
	_check(robust_w.task == "wood", "they keep their job and go back to it")
	col.release_escort()
	_check(col.escorting() == 0, "and everyone else too")

	print("Spears, bows and loot")
	r.complete("spear")
	r.complete("bow")
	p.inv["wood"] = 10
	p.inv["flint"] = 10
	p.inv["fiber"] = 10
	p.inv["rope"] = 10
	p.command_craft("spear", 2)
	_until_idle(main, p)
	p.command_craft("bow", 1)
	_until_idle(main, p)
	_check(p.inv["spear"] >= 2 and p.inv["bow"] >= 1, "you make spears and bows for your people")
	var loot0: int = p.inv["spear"] + p.inv["bow"] + p.inv.get("bronze_weapons", 0) + p.inv["hide"]
	for k in 12:
		var victim := tr._new_person(tr._walkable_near(p.cell + Vector2i(3, 0)), 0, Person.Role.RAIDER)
		tr._kill(victim, "test")
	_check(p.inv["spear"] + p.inv["bow"] + p.inv.get("bronze_weapons", 0) + p.inv["hide"] > loot0, "fallen warriors leave their weapons (sometimes)")

	print("Research queue")
	for t in ["flint_tools", "cordage", "pottery"]:
		r.complete(t)
	r.see("fiber")
	r.see("hide")
	r.see("bone")
	r.current = ""
	var picks: Array[String] = []
	for t in r.ideas():
		if picks.size() < 3 and r.techs[t]["cost"].size() > 0:
			picks.append(t)
	for t in picks:
		for item in r.techs[t]["cost"].keys():
			p.inv[item] = p.inv.get(item, 0) + 20
	for t in picks:
		p.queue_research(t)
	_check(r.current == picks[0] and r.queue == [picks[1], picks[2]], "three techs paid and queued (%s, then %s)" % [r.current, r.queue])
	r.complete(picks[0])
	_check(r.current == picks[1], "when one ends, the next starts by itself")
	p.command_research(picks[2])
	_check(r.current == picks[2] and r.queue.front() == picks[1], "'Investigar ahora' on another puts the current one back first in line")
	r.complete(picks[2])
	_check(r.current == picks[1] and r.queue.is_empty(), "and it continues afterwards")

	print("FAILURES: %d" % failures)
	SaveGame.delete()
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


func _until_idle(main: Node2D, p: Player) -> void:
	for i in 900:
		_keep(p)
		main.simulate(2.0)
		if p.state == Player.State.IDLE or p.state == Player.State.DEAD:
			return


func _find(w: World, c: Vector2i, o: int) -> Vector2i:
	for rr in range(1, 60):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var n := c + Vector2i(dx, dy)
				if w.obj_at(n) == o:
					return n
	return c


func _free_near(w: World, c: Vector2i, r: int, min_r := 0) -> Vector2i:
	for rr in range(min_r, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var n := c + Vector2i(dx, dy)
				if w.can_build_at(n) and w.obj_at(n) == O.NONE and not w.find_climb_path(n, c).is_empty():
					return n
	return c


func _teleport(pl: Player, c: Vector2i) -> void:
	pl.cell = c
	pl.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	pl.state = Player.State.IDLE


func _sim_keep(main, p, minutes: float) -> void:
	while minutes > 0.0:
		_keep(p)
		main.simulate(2.0)
		minutes -= 2.0
