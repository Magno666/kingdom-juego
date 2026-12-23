extends SceneTree
## Renders the game and saves screenshots (needs a display, e.g. xvfb-run):
##   xvfb-run godot --path . -s tests/screenshot.gd -- <out_dir>

func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	seed(7)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	await _shot(main, out + "/01_inicio.png")
	# explore toward water, then chop and build
	var p: Player = main.player
	var w: World = main.world
	var target := p.cell
	for y in w.height:
		for x in w.width:
			var c := Vector2i(x, y)
			if w.ground_at(c) == TileTypes.Ground.WATER and (target == p.cell or c.distance_squared_to(p.cell) < target.distance_squared_to(p.cell)):
				target = c
	p.command_tile(target)
	for i in 200:
		main.simulate(3.0)
		if p.state == Player.State.IDLE:
			break
	p.inv["wood"] = 5
	p.inv["stone"] = 3
	for n in w.neighbors8(p.cell):
		if w.can_build_at(n):
			p.command_build(TileTypes.Obj.FIRE, n)
			break
	for i in 100:
		main.simulate(3.0)
		if p.state == Player.State.IDLE:
			break
	main._center_camera()
	await _shot(main, out + "/02_agua_fogata.png")
	# monkeys: trap next to a troop, catch, tame, put to work
	var col: Colony = main.colony
	var home: Vector2i = col.troops[col.troops.keys()[0]]["home"]
	var trap := Vector2i(-1, -1)
	for r in range(1, 5):
		for n in w.neighbors8(home + Vector2i(r, 0)):
			if trap.x < 0 and w.can_build_at(n):
				trap = n
	w.set_obj(trap, TileTypes.Obj.TRAP)
	w.set_amount(trap, Colony.BAIT_FRUIT)
	var far := p.cell
	p.cell = trap + Vector2i(0, 9) if w.is_walkable(trap + Vector2i(0, 9)) else far
	for i in 1500:
		p.thirst = 100.0; p.hunger = 100.0; p.energy = 100.0
		main.simulate(2.0)
		if not col.captives_in(trap).is_empty():
			break
	main.camera.position = Vector2(trap) * 16.0
	main._clamp_camera()
	main.fog.reveal([[trap, 6]])
	col.update_visibility()
	await _shot(main, out + "/04_trampa.png")
	for i in 150:
		p.thirst = 100.0; p.hunger = 100.0; p.energy = 100.0
		main.simulate(10.0)
	p.inv["fruit"] = 20
	col.feed_trap(trap)
	col.change_task("wood", 1)
	col.change_task("fruit", 1)
	for i in 30:
		p.thirst = 100.0; p.hunger = 100.0; p.energy = 100.0
		main.simulate(10.0)
	main.hud.toggle_census()
	main._update_hud()
	main.camera.position = Vector2(trap) * 16.0
	main._clamp_camera()
	await _shot(main, out + "/05_monos_censo.png")
	main.hud.toggle_census()
	main.clock.total_minutes += 14.0 * 60.0 - fmod(main.clock.total_minutes, 1440.0) + 8.0 * 60.0
	main.simulate(1.0)
	main._zoom(0.6)
	await _shot(main, out + "/03_noche.png")
	quit()


func _shot(main: Node2D, path: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("saved ", path)
