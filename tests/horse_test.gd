extends SceneTree
## Headless test for horses: wild herds on the northern plains, the corral
## (only with the tech), riding (speed, intimidation, strength), carts,
## breeding, mounted Jinetes, old saves get horses, save.
##   godot --headless --path . -s tests/horse_test.gd

const O := TileTypes.Obj

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(1519)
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
	fa.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9

	print("Wild horses on the northern plains")
	var horses := fa.of_species("horse")
	var off := horses.filter(func(a: Animal) -> bool: return w.region_at(a.home) != WorldGen.R.PLAINS).size()
	_check(horses.size() >= Fauna.HORSE_HERDS * Fauna.HORSE_HERD.x, "%d wild horses" % horses.size())
	_check(off == 0, "all of them live on the northern plains")

	print("The corral only works with the tech")
	var herd := horses[0].herd
	var home: Vector2i = fa.herds[herd]["home"]
	var corral := _free_near(w, home, 6, 3)
	w.set_obj(corral, O.CORRAL)
	w.set_amount(corral, 3)
	for a in fa.animals:
		if a.species == "boar":
			a.home = Vector2i(5, 5)
	for h in fa.herds.keys():
		if fa._herd_members(h).size() > 0 and fa._herd_members(h)[0].species == "boar":
			fa.herds[h]["home"] = Vector2i(5, 5)
	_teleport(p, w.spawn)
	fa._lure(main.clock.total_minutes)
	_check(fa.corrals[corral]["herd"] < 0, "without Doma de caballos, horses ignore the corral")
	for t in ["flint_tools", "cordage", "corrals", "spear"]:
		r.complete(t)
	r.see("horse")
	_check(r.ideas().has("horses"), "seeing horses gives the idea")
	r.complete("horses")
	fa._lure(main.clock.total_minutes)
	_check(fa.corrals[corral]["herd"] == herd, "with it, the herd comes to the bait")

	print("Riding")
	var mount: Animal = horses[0]
	mount.tamed = true
	mount.young = false
	mount.state = Animal.State.WANDER
	_teleport(p, w.spawn)
	mount.cell = tr._walkable_near(p.cell + Vector2i(1, 0))
	mount.position = Vector2(mount.cell) * PlaceholderArt.T
	var walk_strength := tr.conquest.your_strength()
	var walk_fear := tr.intimidation()
	_check(fa.mount(mount) and p.riding, "you get on the horse")
	_check(tr.intimidation() >= walk_fear + 15 and tr.conquest.your_strength() >= walk_strength + Conquest.MOUNTED,
		"mounted you scare more and fight better")
	var far := _free_near(w, p.cell, 30, 25)
	p.command_tile(far)
	var t0: float = main.clock.total_minutes
	for i in 400:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		main.simulate(1.0)
		if p.state == Player.State.IDLE:
			break
	var ride_minutes: float = main.clock.total_minutes - t0
	_check(mount.cell == p.cell, "the horse travels with you")
	fa.dismount()
	_check(not p.riding and mount.visible and not mount.ridden, "you get off")
	p.command_tile(w.spawn)
	t0 = main.clock.total_minutes
	for i in 900:
		p.thirst = 100.0
		p.hunger = 100.0
		p.energy = 100.0
		main.simulate(1.0)
		if p.state == Player.State.IDLE:
			break
	var walk_minutes: float = main.clock.total_minutes - t0
	_check(ride_minutes * 1.6 < walk_minutes, "riding is much faster (%.0f vs %.0f min)" % [ride_minutes, walk_minutes])

	print("Carts")
	r.complete("wheel")
	var m := col._new_monkey(p.cell, "human")
	m.tamed = true
	m.age_days = 80.0
	m.task = "wood"
	_check(col._capacity(m) == col._base_capacity(m, false) * 4, "a horse pulls a cart: 4x the load")

	print("Breeding")
	var mare: Animal = null
	for h in horses:
		if h != mount and h.female and not h.young:
			mare = h
			break
	mare.tamed = true
	mount.female = false
	var foals0 := fa.of_species("horse").size()
	for d in 200:
		p.inv["fruit"] = 50
		fa.daily()
		if fa.of_species("horse").size() > foals0:
			break
	_check(fa.of_species("horse").size() > foals0, "tamed horses have foals")

	print("Mounted Jinetes")
	var jv := tr.powers.free_villages("jinetes")[0]
	tr.villages[jv]["fear"] = 0.0
	tr._raid(jv, main.clock.total_minutes)
	var riders := tr.raiders().filter(func(pe: Person) -> bool: return pe.village == jv)
	_check(not riders.is_empty() and riders.all(func(pe: Person) -> bool: return pe.mounted), "the Jinetes del Viento ride horses")

	print("People walk around trees")
	var vil := tr.people.filter(func(pe: Person) -> bool: return pe.role == Person.Role.VILLAGER)
	var through_tree := false
	for i in 200:
		main.simulate(2.0)
		for pe in vil:
			if is_instance_valid(pe) and w.obj_at(pe.cell) == O.TREE:
				through_tree = true
	_check(not through_tree, "villagers never stand inside a tree")

	print("Old saves get horses")
	var d: Dictionary = fa.save_state()
	var no_horses := []
	for ad in d["animals"]:
		if ad["species"] != "horse":
			no_horses.append(ad)
	d["animals"] = no_horses
	d.erase("horses_spawned")
	for a in fa.animals.duplicate():
		fa._kill(a)
	fa.load_state(d)
	_check(fa.of_species("horse").size() >= Fauna.HORSE_HERDS * Fauna.HORSE_HERD.x, "a save from before horses gets its herds (%d)" % fa.of_species("horse").size())

	print("Save")
	var h2: Animal = fa.of_species("horse")[0]
	h2.tamed = true
	h2.young = false
	_teleport(p, tr._walkable_near(h2.cell + Vector2i(1, 0)))
	fa.mount(h2)
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.player.riding and again.fauna.ridden_horse() != null, "still riding after loading")
	SaveGame.delete()

	print("FAILURES: %d" % failures)
	quit(failures)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)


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
				if w.can_build_at(n) and w.obj_at(n) == O.NONE and not w.find_path(c, n).is_empty():
					return n
	return c
