extends SceneTree
## Headless test for the great powers: growth, wars, conquest of
## settlements, news, emissaries (pay / refuse / kill) and save.
##   godot --headless --path . -s tests/powers_test.gd

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(1600)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var p: Player = main.player
	var tr: Tribes = main.tribes
	var pw: Powers = tr.powers
	var fa: Fauna = main.fauna
	var news: Array[String] = []
	tr.said.connect(func(t: String) -> void:
		news.append(t)
		print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9

	print("Wars at the start")
	_check(pw.at_war("jinetes", "dorados") and pw.at_war("jaguar", "dardos"), "Jinetes vs Dorados and Jaguar Negro vs Dardos Negros")

	print("A battle and a conquest")
	var att := pw.free_villages("jinetes")[0]
	var def := -1
	for i in pw.free_villages("dorados"):
		if tr.villages[i]["size"] != "ciudad":
			def = i
	tr.villages[att]["warriors"] = 200
	tr.villages[def]["warriors"] = 3
	tr.villages[def]["status"] = Tribes.CONTACT
	var name: String = tr.villages[def]["name"]
	pw.fight(att, def)
	_check(tr.villages[def]["people"] == "jinetes", "the Jinetes take %s" % name)
	_check(tr.villages[def]["origin"] == "dorados", "it remembers it was of the Dorados")
	_check(news.any(func(n: String) -> bool: return n.contains(name)), "you hear the news because you know them")
	var city := -1
	for i in pw.free_villages("dorados"):
		if tr.villages[i]["size"] == "ciudad":
			city = i
	tr.villages[city]["warriors"] = 1
	pw.fight(att, city)
	_check(tr.villages[city]["people"] == "dorados", "a capital city isn't taken in one battle")

	print("Kingdoms swallow small peoples")
	var minors0 := 0
	for v in tr.villages:
		if v.get("origin", "") .begins_with("menor_"):
			minors0 += 1
	for d in 200:
		pw._conquest("dorados")
		pw._conquest("jaguar")
	var taken := 0
	for v in tr.villages:
		if v.get("origin", "").begins_with("menor_"):
			taken += 1
	_check(taken > minors0, "kingdoms took %d minor settlements" % taken)

	print("Growth")
	var v0 := pw.free_villages("cazadores")[0]
	tr.villages[v0]["population"] = 20
	tr.villages[v0]["max_pop"] = 40
	for d in 60:
		pw._grow()
	_check(tr.villages[v0]["population"] > 20 and tr.villages[v0]["population"] <= 40, "peoples grow, but not forever (%d)" % tr.villages[v0]["population"])

	print("Emissary")
	var dv := pw.free_villages("dorados")[0]
	tr.villages[dv]["status"] = Tribes.CONTACT
	var arrived := []
	tr.emissary_arrived.connect(func(pe: Person) -> void: arrived.append(pe))
	var em := pw.send_emissary(dv)
	for i in 400:
		_keep(p)
		main.simulate(2.0)
		if not arrived.is_empty():
			break
	_check(not arrived.is_empty(), "the emissary walks up to you")
	_check(not pw.can_pay(em), "you can't pay what you don't have")
	p.inv["hide"] = 3
	p.inv["meat"] = 3
	var att0: float = tr.villages[dv]["attitude"]
	pw.pay(em)
	_check(p.inv["hide"] == 0 and p.inv["meat"] == 0 and tr.villages[dv]["attitude"] > att0, "paying pleases them")
	_check(pw.pending().is_empty(), "the emissary leaves")

	var em2 := pw.send_emissary(dv)
	pw.refuse(em2)
	_check(pw.is_angry("dorados") and tr.villages[dv]["attitude"] < att0, "refusing offends the Dorados")
	tr.villages[dv]["fear"] = 0.0
	tr.villages[dv]["raiding"] = false
	main.clock.total_minutes = maxf(main.clock.total_minutes, Tribes.RAID_FIRST_DAY * 1440.0 + 100.0)
	pw.angry_until["dorados"] = main.clock.total_minutes + 1e6
	_check(tr._wants_raid(dv, main.clock.total_minutes), "even the Dorados, who never raid, come for you")

	var em3 := pw.send_emissary(dv)
	em3.timer = 1.0
	for i in 5:
		_keep(p)
		main.simulate(2.0)
	_check(not is_instance_valid(em3) or not tr.people.has(em3), "if you don't answer, the emissary leaves")

	print("Save")
	pw.wars.append(["dorados", "piedra"])
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.tribes.powers.at_war("dorados", "piedra") and again.tribes.villages[def]["people"] == "jinetes", "wars and conquests restored")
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
