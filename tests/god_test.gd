extends SceneTree
## Headless test for the False God: the Red Lands, his realm, rumors,
## conquests, refugees (your choice), his scouts, emissary and war beasts.
##   godot --headless --path . -s tests/god_test.gd

const R := WorldGen.R

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(1666)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var tr: Tribes = main.tribes
	var pw: Powers = tr.powers
	var fa: Fauna = main.fauna
	var col: Colony = main.colony
	var said: Array[String] = []
	tr.said.connect(func(t: String) -> void:
		said.append(t)
		print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9

	print("The Red Lands")
	var red := 0
	var sum := Vector2.ZERO
	for y in w.height:
		for x in w.width:
			if w.region_at(Vector2i(x, y)) == R.RED_LANDS:
				red += 1
				sum += Vector2(x, y)
	var mid := sum / maxi(1, red)
	_check(red > w.width * w.height / 25, "a big region (%d tiles)" % red)
	_check(mid.x < w.width * 0.3 and mid.y > w.height * 0.7, "far to the southwest (%.0f, %.0f)" % [mid.x, mid.y])
	_check(Vector2(w.spawn).distance_to(mid) > 150.0, "far from where you wake up (%.0f tiles)" % Vector2(w.spawn).distance_to(mid))
	var gods := pw.free_villages("falso_dios")
	_check(gods.size() == 6, "his realm: %d settlements" % gods.size())
	var in_red := true
	for i in gods:
		if w.region_at(tr.villages[i]["center"]) != R.RED_LANDS:
			in_red = false
	_check(in_red, "all in the Red Lands")
	_check(tr.villages[gods[0]]["name"] == "El Trono Rojo" and tr.villages[gods[0]]["size"] == "ciudad", "his capital, El Trono Rojo")

	print("Rumors")
	main.clock.total_minutes = Powers.RUMOR_DAY * 1440.0
	pw._god()
	_check(pw.god_stage == 0, "no rumors if you know no one")
	tr.villages[0]["status"] = Tribes.CONTACT
	tr.villages[1]["status"] = Tribes.CONTACT
	pw._god()
	_check(pw.god_stage == 1 and said.back().contains("dios que manda a las bestias"), "you hear of a god who commands beasts")

	print("He grows")
	_check(pw._conquest_range("falso_dios") > Powers.CONQUER_RANGE, "his reach is longer than any kingdom's")
	var offers := []
	tr.refugees_arrived.connect(func(n: int, from: String) -> void: offers.append([n, from]))
	for d in 120:
		main.clock.total_minutes += 1440.0
		pw._conquest("falso_dios")
		if not offers.is_empty():
			break
	var taken := pw.free_villages("falso_dios").size()
	_check(taken > 6, "he takes settlements (%d)" % taken)
	_check(not offers.is_empty(), "refugees come to you")
	_check(pw.god_stage == 2, "you learn more")
	var humans0 := col.monkeys.filter(func(m: Monkey) -> bool: return m.is_human() and m.tamed).size()
	pw.accept_refugees(offers[0][0])
	var humans1 := col.monkeys.filter(func(m: Monkey) -> bool: return m.is_human() and m.tamed).size()
	_check(humans1 == humans0 + offers[0][0], "if you accept them, %d refugees join you" % offers[0][0])

	print("His scouts")
	main.clock.total_minutes = Powers.SCOUT_DAY * 1440.0
	var jag0 := fa.of_species("jaguar").size()
	pw._god()
	_check(pw.god_stage == 3, "his scout finds your camp")
	_check(fa.of_species("jaguar").size() == jag0 + 1, "with a jaguar at his side")

	print("His emissary")
	pw.next_emissary.clear()
	for k in Powers.DEMANDS.keys():
		if k != "falso_dios":
			pw.next_emissary[k] = 1e9
	pw._emissaries()
	var em: Array = pw.pending()
	_check(not em.is_empty() and tr.villages[em[0].village]["people"] == "falso_dios", "the False God sends for your tribute")
	_check(pw.demand_of(em[0]).has("iron"), "he wants iron and meat")
	pw.refuse(em[0])
	_check(pw.is_angry("falso_dios"), "you refuse")

	print("War beasts")
	var gv: int = pw.free_villages("falso_dios")[0]
	tr.villages[gv]["fear"] = 0.0
	tr.villages[gv]["raiding"] = false
	tr.villages[gv]["next_raid"] = 0.0
	main.clock.total_minutes = maxf(main.clock.total_minutes, Tribes.RAID_FIRST_DAY * 1440.0 + 60.0)
	_check(tr._wants_raid(gv, main.clock.total_minutes), "he comes for you from his far land")
	jag0 = fa.of_species("jaguar").size()
	tr._raid(gv, main.clock.total_minutes)
	_check(tr.raiders().size() >= 3, "his warriors appear near your camp")
	_check(fa.of_species("jaguar").size() == jag0 + 2, "with 2 trained jaguars")
	var near := true
	for r in tr.raiders():
		if r.distance_to_cell(main.colony.base_cell()) > 40:
			near = false
	_check(near, "they don't walk across the whole map")
	var camp: Vector2i = main.colony.base_cell()
	var close := fa.war_beast(tr._walkable_near(p.cell + Vector2i(4, 0)), p, camp)
	_check(close.state == Animal.State.CHASE and close.prey == p, "near you, a war jaguar hunts you")
	var away := fa.war_beast(tr._walkable_near(p.cell + Vector2i(40, 0)), p, camp)
	_check(away.state != Animal.State.CHASE and away.home == camp, "far from you, it prowls your camp instead of tracking you")

	print("Raiders go to your camp, not to wherever you are")
	if w.fires.is_empty() and w.shelters.is_empty():
		var fire_at := tr._walkable_near(camp + Vector2i(1, 0))
		w.set_obj(fire_at, TileTypes.Obj.FIRE)
	camp = main.colony.base_cell()
	var off_camp := tr._walkable_near(camp + Vector2i(0, 60))
	p.cell = off_camp
	p.position = Vector2(off_camp) * PlaceholderArt.T
	for r in tr.raiders():
		tr._despawn(r)
	tr.villages[gv]["raiding"] = false
	main.clock.total_minutes = floorf(main.clock.total_minutes / 1440.0) * 1440.0 + 20.0 * 60.0
	tr._raid(gv, main.clock.total_minutes)
	var seen_raiders := tr.raiders().size()
	var closest := 9999
	for i in 120:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		p.health = 100.0
		main.simulate(2.0)
		for r in tr.raiders():
			closest = mini(closest, r.distance_to_cell(p.cell))
	_check(seen_raiders >= 3 and closest > Tribes.RAIDER_SIGHT, "%d raiders; you're 60 tiles from camp: they never come near you (closest %d)" % [seen_raiders, closest])

	print("Save")
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.tribes.powers.god_stage == 3 and again.tribes.powers.free_villages("falso_dios").size() == taken, "the False God's realm restored")
	SaveGame.delete()

	print("FAILURES: %d" % failures)
	quit(failures)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)
