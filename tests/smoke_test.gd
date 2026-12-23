extends SceneTree
## Headless smoke test. Run from the project folder:
##   godot --headless --path . -s tests/smoke_test.gd
## Exit code = number of failures.

const O := TileTypes.Obj
const G := TileTypes.Ground

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	_test_world_generation()
	await _test_gameplay()
	print("FAILURES: %d" % failures)
	quit(failures)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)


## Every seed must give a spawn that can walk to water, not right next to it.
func _test_world_generation() -> void:
	print("World generation (30 seeds)")
	var bad_reach := 0
	var dists: Array[int] = []
	for seed in 30:
		var w := World.new()
		w.generate(96, 96, seed)
		var d := _walk_distance_to_water(w, w.spawn)
		if d < 0:
			bad_reach += 1
		else:
			dists.append(d)
		w.free()
	_check(bad_reach == 0, "spawn reaches water in all seeds (failed: %d)" % bad_reach)
	dists.sort()
	print("       water distance from spawn: min %d, median %d, max %d" % [dists[0], dists[dists.size() / 2], dists[-1]])
	_check(dists[dists.size() / 2] >= 8, "water is usually a real walk away")


func _walk_distance_to_water(w: World, start: Vector2i) -> int:
	var seen := {start: 0}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for n in w.neighbors8(c):
			if w.ground_at(n) == G.WATER:
				return seen[c]
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if w.is_walkable(n) and not seen.has(n):
				seen[n] = seen[c] + 1
				queue.append(n)
	return -1


func _test_gameplay() -> void:
	print("Gameplay")
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var p: Player = main.player
	var w: World = main.world
	main.clock.speed = 0

	_check(main.fog.state_at(p.cell) == FogOfWar.VISIBLE, "fog is clear around the player")
	_check(main.fog.state_at(Vector2i(0, 0)) == FogOfWar.UNSEEN or p.cell.distance_to(Vector2i.ZERO) < 8,
		"far corner starts unexplored")

	# Drink
	var water := _nearest(w, p.cell, func(c: Vector2i) -> bool: return w.ground_at(c) == G.WATER)
	p.thirst = 20.0
	p.said.connect(func(t: String) -> void: print("       [juego] ", t))
	p.command_tile(water)
	_until_idle(main, p)
	_check(p.thirst > 95.0, "walked to water and drank (thirst %.0f)" % p.thirst)
	_check(main.fog.state_at(water) != FogOfWar.UNSEEN, "water tile got explored on the way")

	# Chop a tree
	var tree := _nearest(w, p.cell, func(c: Vector2i) -> bool: return w.obj_at(c) == O.TREE)
	p.command_tile(tree)
	_until_idle(main, p)
	_check(p.inv["wood"] >= 4 and w.obj_at(tree) == O.STUMP, "chopped tree to a stump (wood %d)" % p.inv["wood"])

	# Eat
	p.inv["fruit"] = 1
	p.hunger = 50.0
	p.eat()
	_check(p.hunger >= 69.0 and p.inv["fruit"] == 0, "eating fruit fills hunger")
	# Very thirsty or hungry with water and food on you: you take them yourself.
	p.inv["pot_full"] = 2
	p.inv["fruit"] = 20
	p.thirst = 16.0
	p.hunger = 16.0
	p.advance(60.0)
	_check(p.thirst > 40.0 and p.inv["pot_full"] == 1, "very thirsty with water on you, you drink by yourself (%.0f)" % p.thirst)
	_check(p.hunger >= 60.0 and p.inv["fruit"] < 20, "very hungry with fruit on you, you eat by yourself (%.0f)" % p.hunger)
	p.inv["pot_full"] = 0
	p.inv["fruit"] = 0
	p.thirst = 100.0
	p.hunger = 100.0
	# Worn out and idle: you sit down to rest by yourself, and get up rested.
	p.energy = 10.0
	p._auto_rest()
	var safe: bool = main.fauna.predator_near(p.cell, 8) == null
	_check(not safe or p.state == Player.State.RESTING, "worn out and idle, you rest by yourself")
	p.energy = 99.5
	p.advance(30.0)
	_check(p.state == Player.State.IDLE, "and get up rested")
	p.energy = 100.0

	# Pick a bush
	var bush := _nearest(w, p.cell, func(c: Vector2i) -> bool:
		if w.obj_at(c) != O.BUSH or w.amount_at(c) <= 0:
			return false
		for n in w.neighbors8(c):
			if w.is_walkable(n) and not w.find_path(p.cell, n).is_empty():
				return true
		return false)
	if bush != Vector2i(-1, -1):
		p.command_tile(bush)
		_until_idle(main, p)
		_check(p.inv["fruit"] == World.BUSH_FRUIT and w.amount_at(bush) == 0, "picked fruit from a bush")
		w.advance(World.BUSH_REGROW_MINUTES + 10.0)
		_check(w.amount_at(bush) == World.BUSH_FRUIT, "bush regrows fruit")

	# Build a fire next to the player
	p.inv["wood"] = 5
	p.inv["stone"] = 3
	p.energy = 100.0
	p.thirst = 100.0
	p.hunger = 100.0
	var spot := _nearest(w, p.cell, func(c: Vector2i) -> bool: return c != p.cell and w.can_build_at(c))
	_check(p.command_build(O.FIRE, spot), "fire build accepted")
	_until_idle(main, p)
	_check(w.obj_at(spot) == O.FIRE and w.fires.has(spot), "fire built")
	_check(p.inv["wood"] == 0 and p.inv["stone"] == 0, "fire cost paid")

	# Rest by the fire
	p.energy = 40.0
	p.command_tile(spot)
	main.simulate(30.0)
	_check(p.state == Player.State.RESTING, "tapping the fire makes you rest")
	_until_idle(main, p)
	_check(p.energy >= 99.0 and p.state == Player.State.IDLE, "rest ends when energy is full")

	# Night reduces vision
	main.clock.total_minutes = 23.0 * 60.0
	main.simulate(1.0)
	_check(main._is_night, "it is night at 23:00")

	# Death
	p.thirst = 0.0
	p.hunger = 0.0
	p.energy = 0.0
	main.simulate(3000.0)
	_check(p.state == Player.State.DEAD, "player dies without water, food and rest")
	main.queue_free()


func _until_idle(main: Node2D, p: Player) -> void:
	for i in 400:
		main.simulate(2.0)
		if p.state == Player.State.IDLE or p.state == Player.State.DEAD:
			return


func _nearest(w: World, from: Vector2i, pred: Callable) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_len := 1 << 30
	for y in w.height:
		for x in w.width:
			var c := Vector2i(x, y)
			if not pred.call(c) or c.distance_squared_to(from) > 40 * 40:
				continue
			var reachable := false
			var plen := 1 << 30
			if w.is_walkable(c):
				var p := w.find_path(from, c)
				if not p.is_empty():
					reachable = true
					plen = p.size()
			else:
				for n in w.neighbors8(c):
					if w.is_walkable(n):
						var p := w.find_path(from, n)
						if not p.is_empty():
							reachable = true
							plen = mini(plen, p.size())
			if reachable and plen < best_len:
				best_len = plen
				best = c
	return best
