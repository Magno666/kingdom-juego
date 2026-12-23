extends SceneTree
## Headless test for taking settlements: your army, losing, winning, and
## each fate (occupy, submit, vassal, sack, destroy, free), rebellion,
## the fall of the False God, save.
##   godot --headless --path . -s tests/conquest_test.gd

const O := TileTypes.Obj

var failures := 0
var main: Node2D
var p: Player
var tr: Tribes
var cq: Conquest
var col: Colony
var fa: Fauna


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(1700)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	p = main.player
	tr = main.tribes
	cq = tr.conquest
	col = main.colony
	fa = main.fauna
	var w: World = main.world
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	tr.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in fa.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9
		j.wary_until = 1e9
	var conquered := []
	tr.conquered.connect(func(v: int) -> void: conquered.append(v))

	print("Alone you lose")
	var v := 0
	tr.villages[v]["warriors"] = 20
	tr.villages[v]["fear"] = 0.0
	_teleport(p, tr._walkable_near(tr.villages[v]["center"] + Vector2i(4, 0)))
	p.health = 100.0
	_check(not cq.assault(v), "you alone against %d warriors: they hold" % tr.villages[v]["warriors"])
	_check(tr.villages[v]["status"] == Tribes.CONTACT and p.health < 100.0, "you get hurt and they stay free")

	print("With an army you win")
	_army(6, 2)
	var army0 := cq.army().size()
	_check(army0 == 8, "6 Robustos and 2 jaguars with you")
	_check(cq.your_strength() > cq.their_strength(v), "your strength %d vs theirs %d" % [cq.your_strength(), cq.their_strength(v)])
	p.health = 100.0
	var won := false
	for k in 3:
		if cq.assault(v):
			won = true
			break
		_army(6, 2)
	_check(won and conquered.has(v), "the settlement falls")
	_check(tr.villages[v]["status"] == Tribes.DEFEATED and tr.is_yours(v), "it waits for your decision")
	_check(not tr._wants_raid(v, 1e9), "a beaten settlement doesn't raid")
	_check(cq.options(v).size() == 5, "5 choices (no 'free': it was always theirs)")

	print("Occupy and rebellion")
	cq.decide(v, "occupy")
	_check(tr.villages[v]["status"] == Tribes.OCCUPIED, "occupied")
	var fruit0: int = p.inv.get("fruit", 0)
	cq.daily()
	_check(p.inv.get("fruit", 0) > fruit0, "they pay tribute")
	tr.villages[v]["attitude"] = -90.0
	tr.villages[v]["fear"] = 10.0
	cq.daily()
	_check(tr.villages[v]["status"] == Tribes.CONTACT, "hated and unafraid, they rebel")

	print("Sack")
	var v2 := 1
	_beat(v2)
	var pop: int = tr.villages[v2]["population"]
	cq.decide(v2, "sack")
	_check(p.inv.get("fruit", 0) >= fruit0 + 3 * Conquest.SACK_DAYS, "sacking gives their goods")
	_check(tr.villages[v2]["population"] < pop and tr.villages[v2]["status"] == Tribes.CONTACT, "and leaves them poorer, free and angry")

	print("Destroy")
	var v3 := 2
	_beat(v3)
	var huts: Array = tr.villages[v3]["huts"].duplicate()
	var other := -1
	for i in tr.villages.size():
		if i != v3 and tr.villages[i]["people"] == tr.villages[v3]["people"] and not tr.is_yours(i):
			other = i
	var att0: float = tr.villages[other]["attitude"] if other >= 0 else 0.0
	cq.decide(v3, "destroy")
	_check(tr.villages[v3]["status"] == Tribes.DESTROYED and huts.all(func(h: Vector2i) -> bool: return w.obj_at(h) != O.HUT), "the huts burn")
	_check(tr.people.all(func(pe: Person) -> bool: return pe.village != v3), "nobody lives there anymore")
	_check(other < 0 or tr.villages[other]["attitude"] < att0, "their people hate you more")
	_check(not tr.powers.free_villages(tr.villages[v3]["people"]).has(v3), "it no longer counts for anyone")

	print("Free a taken settlement")
	var pw := tr.powers
	var vf := -1
	for i in pw.free_villages("dorados"):
		if tr.villages[i]["size"] != "ciudad":
			vf = i
	pw.take(vf, "jinetes")
	_beat(vf)
	_check(cq.options(vf).size() == 6, "now you can free it")
	var dor := pw.free_villages("dorados")[0]
	var datt: float = tr.villages[dor]["attitude"]
	cq.decide(vf, "free")
	_check(tr.villages[vf]["people"] == "dorados" and tr.villages[vf]["attitude"] >= 60.0, "freed: back to the Dorados, who see you as a liberator")
	_check(tr.villages[dor]["attitude"] > datt, "the whole Dorado people likes you more")

	print("Submit and vassal")
	var v4 := pw.free_villages("cazadores")[0]
	_beat(v4)
	cq.decide(v4, "vassal")
	_check(tr.villages[v4]["status"] == Tribes.VASSAL, "vassals")

	print("The False God falls")
	var throne := -1
	for i in pw.free_villages("falso_dios"):
		if tr.villages[i]["size"] == "ciudad":
			throne = i
	var jag := fa.tamed_animals().filter(func(a: Animal) -> bool: return a.species == "jaguar").size()
	_beat(throne)
	_check(pw.free_villages("falso_dios").is_empty(), "all his settlements kneel")
	_check(fa.tamed_animals().filter(func(a: Animal) -> bool: return a.species == "jaguar").size() == jag + 3, "his jaguars follow your whistle")

	print("Save")
	_check(main.save_game(), "saved")
	main.queue_free()
	await process_frame
	var again: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await process_frame
	_check(again.tribes.villages[v3]["status"] == Tribes.DESTROYED and again.tribes.villages[throne]["status"] == Tribes.DEFEATED,
		"destroyed and conquered settlements restored")
	SaveGame.delete()

	print("FAILURES: %d" % failures)
	quit(failures)


## Tamed adult Robustos and jaguars next to you.
func _army(robusts: int, jaguars: int) -> void:
	for m in col.tamed_monkeys():
		if m.is_robust():
			col._kill(m, "")
	for a in fa.tamed_animals():
		fa._kill(a)
	for k in robusts:
		var m := col._new_monkey(tr._walkable_near(p.cell + Vector2i(k % 3, 1)), "robust")
		m.tamed = true
		m.age_days = 90.0
		m.state = Monkey.State.IDLE
	for k in jaguars:
		var a := fa._new_animal(tr._walkable_near(p.cell + Vector2i(k, -1)), "jaguar")
		a.tamed = true
		a.young = false
		a.age_days = 400.0


## Walk up with a crushing army and win.
func _beat(v: int) -> void:
	_teleport(p, tr._walkable_near(tr.villages[v]["center"] + Vector2i(4, 0)))
	tr.villages[v]["warriors"] = 5
	for k in 5:
		_army(10, 3)
		p.health = 100.0
		if cq.assault(v):
			return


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
