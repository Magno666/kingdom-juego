extends SceneTree
## Headless test for the gunpowder era: quartz, glass, spyglass, magnetite,
## compass, saltpeter, gunpowder, arquebus, cannon, the totem's fire miracle.
##   godot --headless --path . -s tests/gunpowder_test.gd

const O := TileTypes.Obj
const R := WorldGen.R

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(1520)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var w: World = main.world
	var r: Research = main.research
	var fa: Fauna = main.fauna
	var tr: Tribes = main.tribes
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	tr.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9

	print("Where the new materials are")
	var count := {O.QUARTZ: 0, O.MAGNETITE: 0, O.SALTPETER: 0}
	var wrong := 0
	var salt_cell := Vector2i(-1, -1)
	for y in w.height:
		for x in w.width:
			var c := Vector2i(x, y)
			var o := w.obj_at(c)
			if count.has(o):
				count[o] += 1
				var reg := w.region_at(c)
				if (o == O.SALTPETER and reg != R.CANYON) or (o != O.SALTPETER and reg != R.VOLCANIC):
					wrong += 1
				if o == O.SALTPETER and salt_cell.x < 0:
					salt_cell = c
	_check(count[O.QUARTZ] > 5 and count[O.MAGNETITE] > 5, "quartz and magnetite in the volcanic land (%d, %d)" % [count[O.QUARTZ], count[O.MAGNETITE]])
	_check(count[O.SALTPETER] > 5, "saltpeter in the canyon (%d)" % count[O.SALTPETER])
	_check(wrong == 0, "each only in its region")

	print("Saltpeter needs its tech")
	for t in ["flint_tools", "cordage", "spear", "bow", "corrals", "palisade", "pottery", "charcoal", "tanning", "bellows",
			"mining", "copper", "bronze", "wheel", "waterwheel", "iron", "smithing"]:
		r.complete(t)
	_teleport(p, _free_near(w, salt_cell, 1, 1))
	p.command_tile(salt_cell)
	_until_idle(main, p)
	_check(p.inv.get("saltpeter", 0) == 0 and r.seen.has("saltpeter"), "without the tech you only notice it")
	_check(r.ideas().has("saltpeter"), "it gives the idea of Saltpeter chemistry")
	r.complete("saltpeter")
	p.command_tile(salt_cell)
	_until_idle(main, p)
	_check(p.inv.get("saltpeter", 0) >= 1, "now you scrape saltpeter (%d)" % p.inv.get("saltpeter", 0))

	print("Gunpowder")
	r.see("sulfur")
	_check(r.ideas().has("gunpowder"), "Gunpowder is an idea")
	r.complete("gunpowder")
	_teleport(p, _free_near(w, w.spawn, 3, 1))
	p.inv["saltpeter"] = 10
	p.inv["sulfur"] = 10
	p.inv["charcoal"] = 10
	p.command_craft("gunpowder")
	_until_idle(main, p)
	_check(p.inv["gunpowder"] == 2, "saltpeter + sulfur + charcoal -> 2 powder")

	print("Glass, spyglass, compass")
	r.see("quartz")
	r.complete("glass")
	r.complete("optics")
	r.complete("compass")
	var furnace := _free_near(w, p.cell, 2, 1)
	w.set_obj(furnace, O.FURNACE)
	p.inv["quartz"] = 4
	p.inv["copper"] = 2
	p.inv["magnetite"] = 1
	p.inv["iron"] = 10
	p.inv["wood"] = 10
	for rec in ["glass", "glass", "spyglass", "compass"]:
		p.command_craft(rec)
		_until_idle(main, p)
	_check(p.inv["spyglass"] == 1 and p.inv["compass"] == 1, "spyglass and compass made")

	print("Arquebus")
	r.complete("arquebus")
	p.command_craft("arquebus")
	_until_idle(main, p)
	_check(p.inv["arquebus"] == 1, "arquebus forged")
	_check(p.has_gun() and p.hunt_range() == Player.ARQUEBUS_RANGE, "with powder you shoot from %d tiles" % p.hunt_range())
	var before := tr.intimidation()
	_check(before >= 25, "a gun terrifies (intimidation %d)" % before)
	var powder: int = p.inv["gunpowder"]
	p.shot_bonus()
	_check(p.inv["gunpowder"] == powder - 1, "each shot spends powder")
	p.inv["gunpowder"] = 0
	_check(not p.has_gun(), "without powder it's just a club")

	print("Cannon")
	r.complete("cannon")
	p.inv["bronze"] = 6
	p.inv["wood"] = 4
	var gun_spot := _free_near(w, p.cell, 1, 1)
	_check(p.command_build(O.CANNON, gun_spot), "build a cannon")
	_until_idle(main, p)
	_check(w.obj_at(gun_spot) == O.CANNON, "the cannon stands")
	p.inv["gunpowder"] = 20
	tr.villages[0]["raiding"] = true
	var kills := 0
	var driven_off := 0
	for attempt in 8:
		var raider := tr._new_person(_free_near(w, gun_spot, 6, 4), 0, Person.Role.RAIDER)
		raider.state = Person.State.RAID
		var warriors: int = tr.villages[0]["warriors"]
		for i in 60:
			_keep(p)
			if is_instance_valid(raider):
				raider.path.clear()
			main.simulate(2.0)
			if not tr.raiders().has(raider):
				break
		if tr.villages[0]["warriors"] < warriors:
			kills += 1
		elif not tr.raiders().has(raider):
			driven_off += 1
		if kills > 0:
			break
	_check(kills > 0, "the cannon kills a raider (%d kills, %d fled from the thunder)" % [kills, driven_off])
	_check(p.inv["gunpowder"] < 20, "the cannon used powder (%d left)" % p.inv["gunpowder"])

	print("Fire miracle")
	var v := 0
	var totem := _free_near(w, tr.villages[v]["center"], 20, 15)
	w.set_obj(totem, O.TOTEM)
	tr.villages[v]["fear"] = 0.0
	p.inv["gunpowder"] = 2
	tr.fire_miracle(totem)
	_check(tr.villages[v]["fear"] == 0.0 and p.inv["gunpowder"] == 2, "not enough powder, no miracle")
	p.inv["gunpowder"] = 3
	tr.fire_miracle(totem)
	_check(tr.villages[v]["fear"] >= 40.0 and p.inv["gunpowder"] == 0, "the totem spits fire and they tremble (fear %.0f)" % tr.villages[v]["fear"])

	print("Save")
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.world.obj_at(gun_spot) == O.CANNON and again.player.inv["arquebus"] == 1, "cannon and arquebus restored")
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


func _until_idle(main: Node2D, p: Player) -> void:
	for i in 900:
		_keep(p)
		main.simulate(2.0)
		if p.state == Player.State.IDLE or p.state == Player.State.DEAD:
			return


func _teleport(p: Player, c: Vector2i) -> void:
	p.cell = c
	p.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	p.state = Player.State.IDLE


func _free_near(w: World, c: Vector2i, r: int, min_r := 0) -> Vector2i:
	for rr in range(min_r, r + 1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var n := c + Vector2i(dx, dy)
				if w.can_build_at(n):
					return n
	return c
