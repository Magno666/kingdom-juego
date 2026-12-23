extends Node2D
## Entry point: wires world, player, clock, fog of war, camera and HUD, and
## turns taps/clicks into commands.
##
## Controls (PC): left click or right click = order, drag = move camera,
## wheel = zoom, Space = pause, 1/2/3 = speed, E = eat, R = rest,
## F = fire, G = shelter, T = trap, M = census, C = center, Esc = cancel.
## Controls (phone): tap = order, drag = move camera, buttons for the rest.

const MAP_W := 512
const MAP_H := 512
const TILE := PlaceholderArt.T
const VISION_DAY := 7
const VISION_NIGHT := 4
const FIRE_VISION := 5
## Your shelters, complexes, villages and tamed animals also watch around them.
const SHELTER_VISION := 6
const TOWER_VISION := 20
const COMPLEX_VISION := 4
const VILLAGE_VISION := 10
const ANIMAL_VISION := 5
const DRAG_THRESHOLD := 10.0
## Hold a finger this long (seconds) on a complex or a shelter to open its menu.
const LONG_PRESS := 0.5
const ZOOM_MIN := 1.5
const ZOOM_MAX := 6.0
const START_ZOOM := 3.0
const AUTOSAVE_SECONDS := 60.0
## Map objects that give you the idea of a material when you see them.
const SEEN_MATERIAL := {
	TileTypes.Obj.TREE: "wood", TileTypes.Obj.ROCK: "stone", TileTypes.Obj.BUSH: "fruit",
	TileTypes.Obj.FLINT: "flint", TileTypes.Obj.CLAY: "clay", TileTypes.Obj.VINE: "fiber",
	TileTypes.Obj.HERB: "herbs", TileTypes.Obj.HIVE: "honey",
	TileTypes.Obj.ORE_COPPER: "strange_rock", TileTypes.Obj.ORE_TIN: "strange_rock",
	TileTypes.Obj.OBSIDIAN: "obsidian", TileTypes.Obj.COAL: "coal", TileTypes.Obj.SULFUR: "sulfur",
	TileTypes.Obj.RESIN_TREE: "hard_resin", TileTypes.Obj.SALT_CRUST: "salt", TileTypes.Obj.KAOLIN: "kaolin",
	TileTypes.Obj.ORE_IRON: "strange_rock", TileTypes.Obj.LIMESTONE: "limestone",
	TileTypes.Obj.QUARTZ: "quartz", TileTypes.Obj.MAGNETITE: "magnetite", TileTypes.Obj.SALTPETER: "saltpeter",
	TileTypes.Obj.QUINA_TREE: "quina",
}
## What an ore really is, once you know Mining.
const ORE_MATERIAL := {TileTypes.Obj.ORE_COPPER: "copper_ore", TileTypes.Obj.ORE_TIN: "tin_ore", TileTypes.Obj.ORE_IRON: "iron_ore"}
const NIGHT_COLOR := Color(0.03, 0.05, 0.16)
const NIGHT_MAX_ALPHA := 0.72

const O := TileTypes.Obj

var clock: GameClock
var world: World
var player: Player
var colony: Colony
var research: Research
var fauna: Fauna
var tribes: Tribes
var plagues := Plagues.new()
var telemetry: Telemetry
var _sending_save := false
var _hour_seen := -1
var complexes: Complexes
var overlay: PlanOverlay
var fog: FogOfWar
var camera: Camera2D
var night: ColorRect
var hud: Hud
var marker: TargetMarker

var build_kind := -1
## Placing a building as a plan for your builders (not building it yourself).
var build_as_plan := false
const NO_PLAN := -99
## Wall/gate/moat being placed (World.PLAN_MOAT for moat), or NO_PLAN.
var plan_kind := NO_PLAN
var marking_complex := false
var _anchor := Vector2i(-1, -1)
var _pending_rect := Rect2i()
## Name of the complex being marked again (bigger, smaller or moved).
var _remark := ""
var _is_night := false
var _last_speed := 1
var _press_pos := Vector2.ZERO
var _pressing := false
var _press_time := 0.0
## The long press already opened a menu: the release is not a tap.
var _long_fired := false
var _dragging := false
var _last_motion_pos := Vector2(-1e9, -1e9)
var _discovered := {}
var _fog_acc := 0.0
var _seed := 0
var _refill_note := ""
var _autosave_t := 0.0
var _day := 1
var _regions_seen := {}
var _region := -1


## One time: a backup of the owner's game (from the telemetry copies) goes
## back on the phone when the update with it arrives. Never in the tests.
const RESTORE_FILE := "res://data/restore.json"


static func restore_backup(force := false) -> bool:
	if not FileAccess.file_exists(RESTORE_FILE):
		return false
	if DisplayServer.get_name() == "headless" and not force:
		return false
	# The owner's backup is never restored for the public web players.
	if OS.has_feature("web") and not force:
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(RESTORE_FILE))
	if typeof(d) != TYPE_DICTIONARY:
		return false
	var marker := SaveGame.path.get_base_dir().path_join("restored_%s" % d.get("id", ""))
	if FileAccess.file_exists(marker):
		return false
	var bytes := Marshalls.base64_to_raw(d.get("save", ""))
	if bytes.is_empty():
		return false
	DirAccess.make_dir_recursive_absolute(SaveGame.path.get_base_dir())
	var f := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	var m := FileAccess.open(marker, FileAccess.WRITE)
	if m != null:
		m.store_string("ok")
		m.close()
	return true


func _ready() -> void:
	Fonts.install()
	var restored := restore_backup()
	var saved := SaveGame.read()
	var loading := not saved.is_empty()

	clock = GameClock.new()
	add_child(clock)
	telemetry = Telemetry.new()
	add_child(telemetry)
	research = Research.new()

	world = World.new()
	add_child(world)
	_seed = saved["seed"] if loading else randi()
	if loading:
		world.load_state(saved["world"])
		clock.total_minutes = saved["clock"]
		research.load_state(saved["research"])
		_discovered = saved["discovered"]
		_regions_seen = saved.get("regions", {})
	else:
		world.generate(MAP_W, MAP_H, _seed)

	complexes = Complexes.new()
	# Above trees and vines (and the plan ghosts), under creatures.
	complexes.z_index = 3
	add_child(complexes)
	if loading and saved.has("complexes"):
		complexes.load_state(saved["complexes"])
	world.complexes = complexes
	overlay = PlanOverlay.new()
	overlay.z_index = 7
	add_child(overlay)
	overlay.setup(world)

	colony = Colony.new()
	add_child(colony)

	player = Player.new()
	player.z_index = 5
	add_child(player)
	player.setup(world, world.spawn)
	player.research = research
	if loading:
		player.load_state(saved["player"])

	marker = TargetMarker.new()
	marker.z_index = 6
	add_child(marker)

	fog = FogOfWar.new()
	fog.z_index = 10
	add_child(fog)
	fog.setup(world.width, world.height, TILE)
	colony.setup(world, player, fog, clock, research, _seed, not loading)
	player.colony = colony

	fauna = Fauna.new()
	add_child(fauna)
	var fauna_saved: bool = loading and saved.has("fauna")
	fauna.setup(world, player, fog, clock, colony, research, _seed, not fauna_saved)
	tribes = Tribes.new()
	add_child(tribes)
	var tribes_saved: bool = loading and saved.has("tribes")
	tribes.setup(world, player, fog, clock, colony, fauna, research, _seed, not tribes_saved)
	if tribes_saved:
		tribes.load_state(saved["tribes"])
	plagues.setup(world, player, colony, fauna, tribes, clock, research, _seed)
	tribes.plagues = plagues
	if loading and saved.has("plagues"):
		plagues.load_state(saved["plagues"])
	player.tribes = tribes
	colony.tribes = tribes
	colony.fauna = fauna
	colony.complexes = complexes
	player.fauna = fauna
	if loading:
		fog.load_state(saved["fog"])
		colony.load_state(saved["colony"])
		if fauna_saved:
			fauna.load_state(saved["fauna"])
	_day = clock.day()
	# What you already know is noted, so only new crafts call an artisan.
	colony.sync_keep()
	if loading and world.needs_vein_refill:
		var back := world.refill_veins(_seed)
		_refill_note = "Las vetas de mineral ahora duran muchísimo: todo el mapa se rellenó (%d depósitos que ya habías vaciado volvieron)." % back

	var night_layer := CanvasLayer.new()
	night_layer.layer = 1
	add_child(night_layer)
	night = ColorRect.new()
	night.mouse_filter = Control.MOUSE_FILTER_IGNORE
	night.set_anchors_preset(Control.PRESET_FULL_RECT)
	night_layer.add_child(night)

	camera = Camera2D.new()
	camera.zoom = Vector2.ONE * START_ZOOM
	add_child(camera)
	camera.make_current()

	hud = Hud.new()
	add_child(hud)
	hud.bind(player, research, world, complexes)
	hud.update_clock(clock.clock_text())

	clock.ticked.connect(_on_tick)
	player.cell_changed.connect(func(c: Vector2i) -> void:
		_refresh_fog()
		_check_region(c))
	player.said.connect(hud.add_message)
	colony.said.connect(hud.add_message)
	fauna.said.connect(hud.add_message)
	tribes.said.connect(hud.add_message)
	tribes.village_opened.connect(_open_village)
	tribes.emissary_arrived.connect(_open_emissary)
	tribes.conquered.connect(_open_conquered)
	tribes.refugees_arrived.connect(func(n: int, from: String) -> void:
		hud.open_choices("Refugiados de %s" % from, [
			"%d personas llegan a tu campamento, flacas y heridas. Huyen de las bestias del Falso Dios." % n,
			"Si se quedan, trabajarán para ti, pero también comen.",
		], [
			["Dejar que se queden", func() -> void: tribes.powers.accept_refugees(n)],
			["Echarlos", func() -> void: hud.add_message("Los refugiados siguen su camino hacia el norte.")],
		]))
	tribes.totem_opened.connect(func(c: Vector2i) -> void:
		var choices := []
		if research.has("gunpowder"):
			choices.append(["Milagro de fuego (%d pólvora)" % Tribes.MIRACLE_POWDER, func() -> void: tribes.fire_miracle(c),
				player.inv.get("gunpowder", 0) < Tribes.MIRACLE_POWDER])
		hud.open_choices("El tótem de tu rostro", ["Tus cautivos se doman más rápido cerca de él."] + (
			["Con pólvora, puedes hacer que escupa fuego: los pueblos cercanos te temerán como a un dios."] if research.has("gunpowder")
			else ["Algún día, con pólvora, podrías hacerlo escupir fuego."]), choices))
	hud.task_changed.connect(colony.change_task)
	hud.craft_ordered.connect(colony.order_craft)
	hud.drink_pressed.connect(player.drink_pot)
	hud.heal_pressed.connect(func() -> void:
		if player.infected and player.inv.get("salve", 0) <= 0 and player.use_medicine():
			return
		player.use_salve())
	hud.plagues_pressed.connect(_open_plagues)
	hud.arsenal_pressed.connect(_open_arsenal)
	player.burned.connect(plagues.burned)
	plagues.started.connect(func(_kind: String) -> void: _open_plagues())
	hud.craft_pressed.connect(func(r: String, n: int) -> void: player.command_craft(r, n))
	hud.dismount_pressed.connect(fauna.dismount)
	hud.fight_pressed.connect(func() -> void:
		var best: Person = null
		for pe in tribes.raiders():
			if best == null or pe.distance_to_cell(player.cell) < best.distance_to_cell(player.cell):
				best = pe
		if best != null:
			player.command_attack(best))
	hud.research_pressed.connect(func(t: String) -> void: player.command_research(t))
	hud.research_queued.connect(func(t: String) -> void: player.queue_research(t))
	hud.save_pressed.connect(func() -> void:
		if save_game():
			hud.add_message("Partida guardada."))
	hud.new_game_pressed.connect(_new_game)
	hud.send_save_pressed.connect(func() -> void:
		if not telemetry.active:
			hud.add_message("El envío de partidas está apagado en esta versión.")
			return
		hud.add_message("Mandando tu partida...")
		_sending_save = true
		save_game()
		telemetry.upload_save(true)
		telemetry.flush())
	telemetry.update_ready.connect(func(nb: int) -> void:
		save_game()
		hud.add_message("Hay una actualización nueva (build %d; tienes la %d). Cierra el juego y vuelve a abrirlo para tenerla: tu partida ya quedó guardada." % [nb, telemetry.build]))
	telemetry.save_sent.connect(func(ok: bool) -> void:
		if _sending_save:
			_sending_save = false
			hud.add_message("Partida enviada. Ya la pueden revisar." if ok else "No se pudo mandar la partida (¿sin internet?). Se reintenta sola."))
	hud.plan_pressed.connect(_start_plan)
	hud.resume_plans_pressed.connect(player.start_plans)
	hud.cancel_plans_pressed.connect(func() -> void:
		world.clear_plans()
		player.building = false
		hud.add_message("Planos cancelados."))
	hud.complex_pressed.connect(_start_complex)
	hud.complex_removed.connect(complexes.remove)
	hud.complex_opened.connect(func(n: String) -> void:
		var cx := complexes.named(n)
		if not cx.is_empty():
			_open_complex(cx))
	hud.complex_type_chosen.connect(_create_complex)
	hud.map_pressed.connect(_open_map)
	hud.whistle_pressed.connect(_open_whistle)
	hud.empire_pressed.connect(_open_empire)
	hud.edicts_pressed.connect(_open_edicts)
	hud.recall_pressed.connect(_open_recall)
	player.gained.connect(research.see)
	research.idea_found.connect(func(t: String) -> void:
		hud.add_message("Nueva idea: %s. Ábrela en Investigar." % research.tech_name(t)))
	research.completed.connect(func(t: String) -> void:
		hud.add_message("¡Descubriste %s! %s" % [research.tech_name(t), research.techs[t]["effect"]])
		if t == "mining":
			_recognize_ores()
		colony.sync_keep()
		save_game())
	player.died.connect(_on_player_died)
	player.boarded.connect(colony.board_boat)
	player.landed.connect(colony.land_boat)
	world.object_changed.connect(_on_object_changed)
	hud.speed_selected.connect(_set_speed)
	hud.eat_pressed.connect(player.eat)
	hud.rest_pressed.connect(player.command_rest)
	hud.build_pressed.connect(_start_build)
	hud.build_plan_pressed.connect(_start_build_plan)
	hud.cancel_pressed.connect(_end_build)
	hud.center_pressed.connect(_center_camera)
	hud.zoom_pressed.connect(_zoom)
	hud.restart_pressed.connect(_new_game)

	if loading:
		hud.history = saved.get("log", [])
		hud.add_message("Continúas tu partida: día %d." % clock.day())
		if restored:
			hud.add_message("Recuperamos tu partida de antes de morir. ¡Bebe agua ya! Ahora, con mucha sed o hambre, bebes y comes solo de lo que traes.")
	else:
		hud.add_message("Despiertas solo en una selva desconocida.")
	if _refill_note != "":
		hud.add_message(_refill_note)
		hud.add_message("Tienes sed. Explora y busca agua.")
	_region = world.region_at(player.cell)
	_regions_seen[_region] = true
	_is_night = _daylight(clock.hour_f()) < 0.5
	_update_night()
	_refresh_fog()
	_center_camera()
	_set_speed(1)
	_update_hud()


func _process(delta: float) -> void:
	if _pressing and not _dragging and not _long_fired and _touches.size() < 2:
		_press_time += delta
		if _press_time >= LONG_PRESS:
			_long_fired = _on_long_press(_press_pos)
			hud.keep_on_release = _long_fired
	# Paused, the HUD still reflects what you do (crafting, menus).
	if clock.speed == 0:
		_update_hud()
	_autosave_t += delta
	if _autosave_t >= AUTOSAVE_SECONDS:
		save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


## The day's summary for the telemetry.
func _daily_report() -> void:
	if telemetry == null or not telemetry.active:
		return
	telemetry.event("day", {"day": _day, "fps": Engine.get_frames_per_second(), "speed": clock.speed,
		"people": colony.humans().size(), "tamed": colony.tamed_monkeys().size(), "animals": fauna.tamed_animals().size(),
		"wild_animals": fauna.animals.size(), "villages": tribes.villages.size(), "complexes": complexes.list.size(),
		"plans": world.plans.size(), "techs": research.known.size(), "age": tribes.knowledge.your_age(),
		"health": player.health, "cell": str(player.cell)})


func build_save() -> Dictionary:
	return {
		"seed": _seed,
		"clock": clock.total_minutes,
		"world": world.save_state(),
		"fog": fog.save_state(),
		"player": player.save_state(),
		"colony": colony.save_state(),
		"fauna": fauna.save_state(),
		"complexes": complexes.save_state(),
		"tribes": tribes.save_state(),
		"plagues": plagues.save_state(),
		"research": research.save_state(),
		"discovered": _discovered,
		"regions": _regions_seen,
		"log": hud.history,
	}


func save_game() -> bool:
	_autosave_t = 0.0
	if player == null or player.state == Player.State.DEAD:
		return false
	var ok := SaveGame.write(build_save())
	if ok and telemetry != null:
		telemetry.upload_save()
	return ok


func _new_game() -> void:
	SaveGame.delete()
	get_tree().reload_current_scene()


## Advances the game by a fixed amount of minutes in small steps (tests/debug).
func simulate(minutes: float) -> void:
	while minutes > 0.0:
		var step := minf(minutes, 2.0)
		clock.advance(step)
		minutes -= step


func _on_tick(minutes: float) -> void:
	player.advance(minutes)
	world.advance(minutes)
	colony.advance(minutes)
	fauna.advance(minutes)
	tribes.advance(minutes)
	if clock.day() != _day:
		_day = clock.day()
		_daily_report()
		fauna.daily()
		tribes.daily()
		plagues.daily()
		var lost := player.spoil_meat()
		if lost > 0:
			hud.add_message("Se pudrieron %d de carne. La carne cruda no dura." % lost)
	var hour := int(clock.hour_f())
	if hour != _hour_seen:
		_hour_seen = hour
		plagues.hourly(hour)
	if colony.vision_dirty:
		_fog_acc += minutes
		if _fog_acc >= 1.5:
			_refresh_fog()
	_update_night()
	_update_hud()


func _update_hud() -> void:
	var danger := false
	for pe in tribes.raiders():
		if pe.distance_to_cell(player.cell) <= 12:
			danger = true
			break
	hud.set_fight_visible(danger and research.has("spear"))
	hud.set_dismount_visible(player.riding)
	hud.set_recall_visible(colony.escorting() + fauna.escorting() > 0)
	hud.update_stats(player)
	hud.update_monkeys(colony)
	hud.update_clock(clock.clock_text())


# --- day / night & fog ----------------------------------------------------

func _daylight(h: float) -> float:
	if h >= 7.0 and h < 18.0:
		return 1.0
	if h >= 18.0 and h < 21.0:
		return 1.0 - (h - 18.0) / 3.0
	if h >= 4.0 and h < 7.0:
		return (h - 4.0) / 3.0
	return 0.0


func _update_night() -> void:
	var d := _daylight(clock.hour_f())
	night.color = Color(NIGHT_COLOR, NIGHT_MAX_ALPHA * (1.0 - d))
	var is_night := d < 0.5
	if is_night != _is_night:
		_is_night = is_night
		_refresh_fog()


func _refresh_fog() -> void:
	var vision := VISION_NIGHT if _is_night else VISION_DAY
	if player.inv.get("spyglass", 0) > 0 and not _is_night:
		vision += 5
	var sources := [[player.cell, vision]]
	sources.append_array(colony.vision_sources())
	for a in fauna.tamed_animals():
		sources.append([a.cell, ANIMAL_VISION])
	# What stays put is worked out again only when it changes.
	var spy := 5 if player.inv.get("spyglass", 0) > 0 else 0
	var mine := []
	for v in tribes.villages.size():
		if tribes.is_yours(v):
			mine.append(v)
	var rects := []
	for cx in complexes.list:
		rects.append(cx["rect"])
	var key := [world.fires.duplicate(), world.shelters.duplicate(), world.towers.duplicate(), rects, mine, spy].hash()
	var fixed := []
	if not fog.fixed_is(key):
		for c in world.fires:
			fixed.append([c, FIRE_VISION])
		for c in world.shelters:
			fixed.append([c, SHELTER_VISION])
		for c in world.towers:
			fixed.append([c, TOWER_VISION + spy])
		for r: Rect2i in rects:
			fixed.append([r.get_center(), maxi(r.size.x, r.size.y) / 2 + COMPLEX_VISION])
		for v in mine:
			fixed.append([tribes.villages[v]["center"], VILLAGE_VISION])
	colony.vision_dirty = false
	_fog_acc = 0.0
	_check_discoveries(fog.reveal(sources, fixed, key))
	colony.update_visibility()
	fauna.update_visibility()
	tribes.update_visibility()


func _check_discoveries(cells: Array[Vector2i]) -> void:
	for c in cells:
		if SEEN_MATERIAL.has(world.obj_at(c)):
			research.see(SEEN_MATERIAL[world.obj_at(c)])
		if ORE_MATERIAL.has(world.obj_at(c)) and research.has("mining"):
			research.see(ORE_MATERIAL[world.obj_at(c)])
		if world.ground_at(c) == TileTypes.Ground.WATER:
			_discover("water", "¡Ves agua! Tócala para beber.")
		match world.obj_at(c):
			O.BUSH:
				_discover("bush", "Arbustos con fruta roja: tócalos para recolectar.")
			O.ROCK:
				_discover("rock", "Rocas: con piedra y madera puedes hacer una fogata.")
			O.TREE:
				_discover("tree", "Toca un árbol para juntar madera.")
			O.FLINT:
				_discover("flint", "Pedernal en la orilla: piedra filosa para herramientas.")
			O.CLAY:
				_discover("clay", "Arcilla en el lodo: con fuego se vuelve vasija.")
			O.VINE:
				_discover("vine", "Lianas: su fibra sirve para hacer cuerda.")
			O.HERB:
				_discover("herb", "Una planta de flores blancas: quizá cura.")
			O.HIVE:
				_discover("hive", "Un panal en un árbol hueco. Sin humo, las abejas te picarán.")
			O.ORE_COPPER, O.ORE_TIN:
				_discover("ore", "Rocas extrañas que brillan entre las piedras. No sabes qué son.")
			O.OBSIDIAN:
				_discover("obsidian", "Obsidiana: piedra negra como vidrio, corta como nada. Una lanza de obsidiana acertaría más.")
			O.COAL:
				_discover("coal", "Piedra negra que mancha las manos... dicen que arde. Con Minería podrías sacarla.")
			O.SULFUR:
				_discover("sulfur", "Cristales amarillos que huelen a huevo podrido: azufre. Algún día servirá.")
			O.RESIN_TREE:
				_discover("resin", "Árboles que lloran resina dura: sella lo que toque. Sirve para barcos.")
			O.SALT_CRUST:
				_discover("salt", "Costras de sal. Con sal la carne se conserva sin fuego.")
			O.QUINA_TREE:
				_discover("quina", "Un árbol de corteza roja y amarga: quina. Dicen que baja la fiebre.")
			O.QUARTZ:
				_discover("quartz", "Cristales transparentes de cuarzo: fundidos darían vidrio.")
			O.MAGNETITE:
				_discover("magnetite", "Una piedra negra que atrae el hierro. Rara.")
			O.SALTPETER:
				_discover("saltpeter", "Costras blancas en la roca del cañón: salitre.")
			O.LIMESTONE:
				_discover("limestone", "Piedra blanca y blanda: caliza. Quemada da cal para el mortero.")
			O.KAOLIN:
				_discover("kaolin", "Arcilla blanca, finísima. Aguanta el fuego más fuerte: algún día, hornos de hierro.")


## A message the first time you walk into each region of the continent.
func _check_region(c: Vector2i) -> void:
	var r := world.region_at(c)
	if r == _region:
		return
	_region = r
	if not _regions_seen.has(r):
		_regions_seen[r] = true
		if _regions_seen.size() > 1:
			hud.add_message("Entras a %s." % WorldGen.region_name(r))


## World map: what you have explored, drawn small, with you as a dot.
func _open_map() -> void:
	var w := world.width
	var h := world.height
	var data := PackedByteArray()
	data.resize(w * h * 3)
	var colors := {
		TileTypes.Ground.GRASS: Color("3e7531"), TileTypes.Ground.MUD: Color("6b5233"),
		TileTypes.Ground.WATER: Color("2c5d9c"), TileTypes.Ground.SAND: Color("c9b27a"),
		TileTypes.Ground.MOAT: Color("3b2a1a"), TileTypes.Ground.PLAIN: Color("6f9a46"),
		TileTypes.Ground.ASH: Color("3a3533"), TileTypes.Ground.ROCKY: Color("7a7468"),
		TileTypes.Ground.SNOW: Color("e8eef2"), TileTypes.Ground.SALT: Color("e6e0d0"),
		TileTypes.Ground.DRYLAND: Color("c9a87a"), TileTypes.Ground.COLD: Color("2e5a3e"),
		TileTypes.Ground.RED: Color("9a4a2e"), TileTypes.Ground.ROAD: Color("9a8462"),
	}
	var unseen := Color("1b2230")
	for y in h:
		for x in w:
			var c := Vector2i(x, y)
			var st := fog.state_at(c)
			if st == FogOfWar.UNSEEN:
				# Not explored yet: dark, but still inside the world's frame.
				var u := (y * w + x) * 3
				data[u] = unseen.r8
				data[u + 1] = unseen.g8
				data[u + 2] = unseen.b8
				continue
			var col: Color = colors.get(world.ground_at(c), Color.GRAY)
			var o := world.obj_at(c)
			if o == O.TREE:
				col = col.darkened(0.35)
			elif o != O.NONE and o != O.STUMP:
				col = Color("c98a4a") if o in [O.FIRE, O.SHELTER, O.PALISADE, O.STONE_WALL, O.GATE, O.TOTEM, O.HUT] else col.lightened(0.15)
			if st == FogOfWar.EXPLORED:
				col = col.darkened(0.25)
			var i := (y * w + x) * 3
			data[i] = int(col.r8)
			data[i + 1] = int(col.g8)
			data[i + 2] = int(col.b8)
	var mark := func(c: Vector2i, r: int, col: Color) -> void:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := c + Vector2i(dx, dy)
				if world.in_bounds(q):
					var i := (q.y * w + q.x) * 3
					data[i] = col.r8
					data[i + 1] = col.g8
					data[i + 2] = col.b8
	# The edge of the world.
	for x in w:
		mark.call(Vector2i(x, 0), 0, Color("b0b0b0"))
		mark.call(Vector2i(x, h - 1), 0, Color("b0b0b0"))
	for y in h:
		mark.call(Vector2i(0, y), 0, Color("b0b0b0"))
		mark.call(Vector2i(w - 1, y), 0, Color("b0b0b0"))
	# Villages you know (yours in orange), your bases (yellow), you (red).
	for i in tribes.villages.size():
		var vd: Dictionary = tribes.villages[i]
		if vd.get("seen", false) and vd["status"] != Tribes.DESTROYED:
			mark.call(vd["center"], 1, Color("f08a24") if tribes.is_yours(i) else Color("f2f2f2"))
	for b in colony.bases():
		mark.call(b, 2, Color("f2d24b"))
	mark.call(player.cell, 2, Color(1.0, 0.24, 0.24))
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGB8, data)
	var names: Array[String] = []
	for r in _regions_seen.keys():
		names.append(WorldGen.region_name(r))
	hud.show_map(ImageTexture.create_from_image(img), names, player.cell)


## After Mining, the strange rocks you already saw get their real names.
func _recognize_ores() -> void:
	var found := {}
	for y in world.height:
		for x in world.width:
			var c := Vector2i(x, y)
			var o := world.obj_at(c)
			if ORE_MATERIAL.has(o) and fog.state_at(c) != FogOfWar.UNSEEN:
				research.see(ORE_MATERIAL[o])
				found[o] = true
	if found.has(O.ORE_COPPER):
		hud.add_message("Ahora reconoces las rocas extrañas: algunas son mineral de cobre.")
	if found.has(O.ORE_TIN):
		hud.add_message("¡Y otras, más oscuras, son estaño! Muy escaso: cuídalo.")
	if found.has(O.ORE_IRON):
		hud.add_message("Las rojizas son mineral de hierro: necesitará un horno más fuerte.")


func _discover(key: String, text: String) -> void:
	if not _discovered.has(key):
		_discovered[key] = true
		hud.add_message(text)


func _on_object_changed(_c: Vector2i, o: int) -> void:
	if o == O.FIRE:
		_refresh_fog()


func _on_player_died() -> void:
	clock.speed = 0
	if telemetry != null and telemetry.active:
		telemetry.event("death", {"day": clock.day(), "cause": player.death_cause, "hunger": player.hunger,
			"thirst": player.thirst, "energy": player.energy, "infected": player.infected, "sick": player.sick,
			"cell": str(player.cell), "region": world.region_at(player.cell)})
		# The last autosave (at most a minute old) goes up before it's erased.
		telemetry.upload_save(true)
		telemetry.flush()
	SaveGame.delete()
	hud.show_game_over("Moriste en el día %d. %s" % [clock.day(), player.death_cause])


# --- input ----------------------------------------------------------------

## Fingers on the screen (index -> position), for pinch zoom on the phone.
var _touches := {}
var _pinch_dist := 0.0


## Fingers are tracked here (every touch, even over buttons) so a finger
## lifted over the HUD is never "stuck" as still pressed.
func _input(event: InputEvent) -> void:
	_track_touches(event)
	# The window opened by a long press takes the release: stop pressing here.
	if _long_fired and event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_pressing = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return
	_handle_pointer(event)


func _track_touches(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		if _touches.size() >= 2:
			# Two fingers: zooming, not tapping or dragging the map.
			_dragging = true
			_pinch_dist = _pinch_distance()
		else:
			_pinch_dist = 0.0
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			var d := _pinch_distance()
			if _pinch_dist > 0.0 and d > 0.0:
				_zoom(d / _pinch_dist)
			_pinch_dist = d


func _handle_pointer(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_pressing = true
					_dragging = false
					_press_pos = mb.position
					_press_time = 0.0
					_long_fired = false
				elif _pressing:
					_pressing = false
					if not _dragging and not _long_fired:
						_on_tap(mb.position)
					hud.set_deferred("keep_on_release", false)
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_on_tap(mb.position)
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom(1.15)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom(1.0 / 1.15)
	elif event is InputEventMouseMotion and _pressing and _touches.size() < 2:
		var mm := event as InputEventMouseMotion
		# In the browser a finger drag arrives twice as mouse motion (the same
		# position and the same step): count it once or the map moves double.
		if mm.position == _last_motion_pos and mm.relative != Vector2.ZERO:
			return
		_last_motion_pos = mm.position
		if not _dragging and mm.position.distance_to(_press_pos) > DRAG_THRESHOLD:
			_dragging = true
		if _dragging:
			camera.position -= mm.relative / camera.zoom
			_clamp_camera()
	elif event is InputEventMagnifyGesture:
		_zoom((event as InputEventMagnifyGesture).factor)
	elif event is InputEventKey and event.pressed and not event.echo:
		_on_key((event as InputEventKey).keycode)


func _on_key(key: Key) -> void:
	match key:
		KEY_SPACE:
			_set_speed(0 if clock.speed > 0 else _last_speed)
		KEY_1:
			_set_speed(1)
		KEY_2:
			_set_speed(2)
		KEY_3:
			_set_speed(3)
		KEY_E:
			player.eat()
		KEY_R:
			player.command_rest()
		KEY_F:
			_start_build(O.FIRE)
		KEY_G:
			_start_build(O.SHELTER)
		KEY_T:
			_start_build(O.TRAP)
		KEY_M:
			hud.toggle_census()
		KEY_L:
			hud.open_history()
		KEY_C:
			_center_camera()
		KEY_ESCAPE:
			_end_build()


## Holding a finger on the map: the menu of the complex or shelter there.
## Returns true if a menu opened.
func _on_long_press(screen_pos: Vector2) -> bool:
	if marking_complex or plan_kind != NO_PLAN or build_kind >= 0:
		return false
	var wp := get_canvas_transform().affine_inverse() * screen_pos
	var c := Vector2i(floori(wp.x / TILE), floori(wp.y / TILE))
	if not world.in_bounds(c) or fog.state_at(c) == FogOfWar.UNSEEN:
		return false
	for n in [c] + Array(world.neighbors8(c)):
		if world.in_bounds(n) and world.obj_at(n) == O.SHELTER:
			_open_base(n)
			return true
	# The smallest complex under the finger (one can sit inside another).
	var best := {}
	for cx in complexes.list:
		var r: Rect2i = cx["rect"]
		if r.has_point(c) and (best.is_empty() or r.get_area() < (best["rect"] as Rect2i).get_area()):
			best = cx
	if best.is_empty():
		return false
	_open_complex(best)
	return true


func _on_tap(screen_pos: Vector2) -> void:
	var wp := get_canvas_transform().affine_inverse() * screen_pos
	var c := Vector2i(floori(wp.x / TILE), floori(wp.y / TILE))
	if not world.in_bounds(c):
		return
	if marking_complex:
		_tap_complex(c)
		return
	if plan_kind != NO_PLAN:
		_tap_plan(c)
		return
	if build_kind >= 0 and build_as_plan:
		_tap_build_plan(c)
		return
	if build_kind >= 0:
		if fog.state_at(c) == FogOfWar.UNSEEN:
			hud.add_message("No puedes construir en un lugar que no conoces.")
		elif player.command_build(build_kind, c):
			marker.show_at(c)
			_end_build()
		return
	var tag := complexes.label_at(wp)
	if not tag.is_empty():
		_open_complex(tag)
		return
	var person := tribes.person_at(wp)
	if person != null and person.role == Person.Role.EMISSARY:
		_open_emissary(person)
		return
	if person != null and person.role != Person.Role.VILLAGER:
		player.command_attack(person)
		marker.show_at(person.cell)
		return
	var animal := fauna.animal_at(wp)
	if animal != null and animal.corral == Fauna.CARRIED:
		_open_carried(animal)
		return
	if animal != null and animal.species == "jaguar" and animal.state == Animal.State.CAPTIVE:
		_open_cage(animal)
		return
	if animal != null and animal.penned:
		var wild := animal
		hud.open_choices("Jaguar salvaje (%s)" % ("hembra" if wild.female else "macho"), [
			"Vive en tu complejo de bestias. No se doma: no te le acerques, tira zarpazos.",
			"Cría con tus jaguares (domados o salvajes) y sus cachorros nacen tuyos. Come 1 de carne al día.",
		], [
			["Sacrificar (%d de carne y su piel)" % int(wild.spec()["meat"]), func() -> void: player.command_hunt(wild)],
		])
		return
	if animal != null and animal.tamed and animal.species in Fauna.PEN_SPECIES and not animal.in_moat:
		_open_tamed(animal)
		return
	if animal != null and animal.state == Animal.State.CAPTIVE and animal.corral.x >= 0:
		_open_corral_captive(animal)
		return
	if animal != null and (animal.tamed or animal.state == Animal.State.CAPTIVE):
		var meat := 1 if animal.young else int(animal.spec()["meat"])
		hud.confirm("¿Sacrificar este %s?" % animal.spec()["name"], "Sí, sacrificar (%d de carne)" % meat,
			func() -> void: player.command_hunt(animal))
		return
	if animal != null and animal.species == "jaguar" and animal.young:
		if research.has("predators"):
			player.command_animal("take_cub", animal)
		else:
			hud.add_message("Un cachorro de jaguar. Con Doma de depredadores podrías criarlo.")
		return
	if animal != null and animal.species == "boa" and research.has("snakes"):
		player.command_animal("catch_boa", animal)
		return
	if animal != null:
		player.command_hunt(animal)
		marker.show_at(animal.cell)
		return
	if world.obj_at(c) == O.SHELTER:
		_open_base(c)
		return
	if world.obj_at(c) == O.FIRE and world.shelters.is_empty() and world.fires.size() > 1:
		var is_camp := c == colony.base_cell()
		hud.open_choices("Fogata", [
			"Esta es tu campamento: aquí traen lo que juntan y aquí llegan los guerreros." if is_camp
			else "Tu campamento es otra fogata. Los guerreros van al campamento, no a donde estés.",
		], [
			["Descansar aquí", func() -> void:
				player.command_tile(c)
				marker.show_at(c)],
			["Hacer aquí mi campamento", func() -> void: colony.set_camp(c), is_camp],
		])
		return
	if world.obj_at(c) == O.ANTHILL or world.obj_at(c) == O.TERMITE_MOUND:
		var ants := world.obj_at(c) == O.ANTHILL
		hud.open_choices("Hormiguero" if ants else "Termitero", [
			"Mientras exista, %s." % ("las hormigas se comen tu fruta y tus arbustos" if ants else "las termitas se comen tus construcciones de madera"),
			"Quemarlo cuesta 2 de madera y media hora junto a él. Tienes %d de madera." % player.inv.get("wood", 0),
		], [["Quemarlo", func() -> void:
			player.command_burn(c)
			marker.show_at(c), player.inv.get("wood", 0) < 2]])
		return
	if world.obj_at(c) == O.TRAP and not colony.captives_in(c).is_empty():
		_open_trap(c)
		return
	if world.obj_at(c) == O.TRAP and world.amount_at(c) <= 0:
		_open_bait(c)
		return
	if world.obj_at(c) == O.TRAP:
		hud.open_choices("Trampa con cebo", [
			"Aléjate y espera: los monos no se acercan si estás a menos de %d casillas. %s" % [Colony.PLAYER_SCARE_RADIUS, colony.smell_report(c, colony.traps.get(c, {}).get("bait", "fruit"))],
		], [["Desarmarla (recuperas el cebo y 6 de madera)", func() -> void: colony.dismantle_trap(c)]])
		return
	player.command_tile(c)
	marker.show_at(c)


## An empty trap: choose the bait. Fruit brings small monkeys; honey brings
## Robustos (and small monkeys too).
func _open_bait(c: Vector2i) -> void:
	var bait_with := func(kind: String) -> void:
		colony.next_bait = kind
		player.command_tile(c)
		marker.show_at(c)
	hud.open_choices("Trampa sin cebo", [
		"Fruta (%d): atrae monos pequeños. %s" % [Colony.BAIT_FRUIT, colony.smell_report(c, "fruit")],
		"Miel (1): atrae Robustos, que la huelen desde más lejos. %s" % colony.smell_report(c, "honey"),
		"Después de poner el cebo, aléjate: no se acercan si estás a menos de %d casillas." % Colony.PLAYER_SCARE_RADIUS,
	], [
		["Poner fruta (tienes %d)" % player.inv.get("fruit", 0), func() -> void: bait_with.call("fruit"),
			player.inv.get("fruit", 0) < Colony.BAIT_FRUIT],
		["Poner miel (tienes %d)" % player.inv.get("honey", 0), func() -> void: bait_with.call("honey"),
			player.inv.get("honey", 0) < 1],
		["Desarmarla (recuperas 6 de madera)", func() -> void: colony.dismantle_trap(c)],
	])


const GROUPS := [["", "Todos"], ["human", "Personas"], ["robust", "Robustos"], ["small", "Monos"], ["animals", "Animales (jaguares, jabalíes, caballos)"]]


## Whistle a group: they follow you for 2 hours.
func _open_whistle() -> void:
	if not research.has("whistle"):
		hud.add_message("Necesitas Silbatos de hueso.")
		return
	var choices := []
	for g in GROUPS:
		var key: String = g[0]
		choices.append([g[1], func() -> void:
			var n := 0
			if key != "animals":
				n += colony.whistle(key)
			if key == "" or key == "animals":
				n += fauna.whistle()
			hud.add_message("Silbas: %d vienen a escoltarte. Te siguen hasta que los regreses con 'Al trabajo'." % n if n > 0
				else "Silbas, pero nadie de ese grupo puede seguirte.")])
	for g in GROUPS:
		var key: String = g[0]
		if key == "animals":
			continue
		var free := colony.free_count(key)
		choices.append(["Solo los libres: %s (%d)" % [g[1].to_lower() if key != "" else "todos", free], func() -> void:
			var n := colony.whistle(key, true)
			hud.add_message("Silbas: %d libres vienen a escoltarte. Los que trabajan siguen en lo suyo." % n if n > 0
				else "Silbas, pero no hay libres de ese grupo."), free == 0])
	if colony.escorting() > 0:
		var can := colony.can_work_here()
		choices.append(["Recolectar alrededor (%d)" % can, func() -> void:
			var n := colony.work_here()
			hud.add_message("%d se ponen a juntar de todo lo que saben (fruta, madera, fibra, piedra, plantas, caza) a %d pasos a la redonda y te lo traen. Siguen peleando a tu lado; si caminas, trabajan donde estés." % [n, Colony.AWAY_RADIUS]), can == 0])
		var working := colony.working_here_count()
		choices.append(["Dejar aquí a uno trabajando (personas primero)", func() -> void:
			hud.add_message("Uno se queda trabajando aquí. Para que vuelva contigo, sílbale." if colony.leave_here(true) > 0 else "Nadie está trabajando contigo."), working == 0])
		choices.append(["Dejar aquí a todos los que trabajan (%d)" % working, func() -> void:
			hud.add_message("%d se quedan trabajando aquí. Para que vuelvan contigo, sílbales." % colony.leave_here(false)), working == 0])
		choices.append(["Que dejen de trabajar y solo te sigan", func() -> void:
			hud.add_message("%d dejan de trabajar y solo te siguen." % colony.stop_work_here())])
	hud.open_choices("Silbar: ¿a quién llamas?", ["Te siguen hasta que los regreses con 'Al trabajo' y pelean contra los guerreros que te atacan (los monos chicos los acosan). Los que están criando no salen.",
		"En tu territorio (cerca de tus bases, complejos y aldeas) toda tu gente adulta sale a defender cuando entran guerreros, aunque no sean guardias.",
		"Los libres que te siguen pueden trabajar donde tú estés y te traen lo que juntan; puedes dejar a alguno trabajando en un lugar (lo traes de vuelta silbando). 'Al trabajo' los regresa a su base.%s" % ("\nTrabajando donde los dejaste: %d." % colony.working_here_count(true) if colony.working_here_count(true) > 0 else "")], choices)


## Edicts: standing orders for your whole realm, carried out by your people.
func _open_edicts() -> void:
	var yv := tribes.your_villages().size()
	var notes := ["Tus edictos valen para todo tu reino y los cumple tu gente sola, día con día. Tienes %d aldeas y %d torres de vigilancia." % [yv, world.towers.size()]]
	var onoff := func(b: bool) -> String: return "PRENDIDO" if b else "apagado"
	var choices := []
	choices.append(["🛣️ Calzadas a tus aldeas: %s (%d de %d conectadas)" % [onoff.call(tribes.edict_roads), tribes.roads_done(), yv], func() -> void:
		tribes.edict_roads = not tribes.edict_roads
		if tribes.edict_roads:
			tribes.pave_roads()
		_open_edicts.call_deferred()])
	notes.append("Calzadas: una gran calzada de piedra de %d de ancho desde tu Base principal hasta cada aldea tuya, la más cercana primero. Cada día tu gente empedra hasta %d casillas (1 piedra cada una), tala y quita las rocas del paso (te da la madera y la piedra), pone lámparas a los lados y levanta una torre de vigilancia cada tramo (con tus materiales). Con calzada, mensajeros y caravanas van al doble y tú caminas más rápido por ella." % [Tribes.ROAD_WIDTH, Tribes.ROAD_PER_DAY])
	choices.append(["👶 Edicto de la Cuna: %s" % onoff.call(tribes.edict_cradle), func() -> void:
		tribes.edict_cradle = not tribes.edict_cradle
		if tribes.edict_cradle:
			tribes.cradle()
		_open_edicts.call_deferred()])
	notes.append("La Cuna: cada semana cada aldea tuya recibe %s (si no hay carne seca, carne salada o 2 de fruta por cada una). Alimentadas crecen 3 veces más rápido (y más allá de lo que da su tierra) y te quieren un poco más. Si un día no alcanza, a las que faltan no les llega." % Items.cost_text(Tribes.CRADLE))
	choices.append(["⚖️ Reparto por devoción: %s" % onoff.call(tribes.edict_devotion), func() -> void:
		tribes.edict_devotion = not tribes.edict_devotion
		_open_edicts.call_deferred()])
	notes.append("Reparto por devoción: la comida de la Cuna va primero a las aldeas más fieles (las fanáticas reciben el doble y te quieren más rápido); las tibias (por debajo de neutrales) no reciben nada y la envidia las empuja a creer.")
	var counts := {"leales": 0, "devotos": 0, "fanáticos": 0, "consagrados": 0}
	for v in tribes.your_villages():
		var f := tribes.faith_name(v)
		if counts.has(f):
			counts[f] += 1
	choices.append(["🪜 Escalera de la Adoración: %s (leales %d, devotas %d, fanáticas %d, consagradas %d)" % [onoff.call(tribes.edict_ladder),
		counts["leales"], counts["devotos"], counts["fanáticos"], counts["consagrados"]], func() -> void:
		tribes.edict_ladder = not tribes.edict_ladder
		_open_edicts.call_deferred()])
	notes.append("Escalera de la Adoración: les enseñas según su fe. Leales (40+): te hacen cuerda, carne seca y cuero cada día. Devotas (75+): te abren su almacén (lo que producen entra a tu inventario). Fanáticas (90+): cada semana un joven se une a tu Guardia de Hierro y te sigue. Consagradas (fanáticas por una semana con 98+): nunca se rebelan, trabajan por dos, pero si no las alimentas con la Cuna se mueren de hambre bendiciéndote.")
	var hunters := colony.task_count("capture")
	var pens := fauna.pens_status()
	choices.append(["🪤 Brigada de captura (%d cazadores): el próximo complejo vacío será de %s" % [hunters, Fauna.SPECIES_PLURAL[fauna.brigade_target]], func() -> void:
		var ks: Array = Fauna.BRIGADE_KINDS
		fauna.brigade_target = ks[(ks.find(fauna.brigade_target) + 1) % ks.size()]
		_open_edicts.call_deferred()])
	for e in pens:
		var pe: Array = e
		choices.append(["   Complejo %s: %s %d de %d (toca para cambiar el tipo)" % [pe[0], Fauna.SPECIES_PLURAL[pe[2]], pe[3], pe[4]], func() -> void:
			var ks: Array = Fauna.BRIGADE_KINDS
			fauna.pen_kind[pe[0]] = ks[(ks.find(pe[2]) + 1) % ks.size()]
			_open_edicts.call_deferred()])
	notes.append("Brigada de captura: pon personas en 'Brigada de captura' (Trabajos). Cada día salen por todo el mapa que conoces y llenan un complejo de bestias que tenga lugar, cada complejo con un solo tipo de animal (venados, caballos, jaguares o jabalíes). Si haces 2 o 3 complejos, escogen uno libre. Jaguares: 3 de carne de cebo y a veces matan a un cazador.")
	choices.append(["🌿 El Retorno: %s" % onoff.call(fauna.surplus_wild), func() -> void:
		fauna.surplus_wild = not fauna.surplus_wild
		_open_edicts.call_deferred()])
	notes.append("El Retorno: los jabalíes de más (sobre lo que mantienes en el complejo de bestias: %s) vuelven al monte en vez de hacerse carne. Las manadas salvajes crecen y los pueblos cazadores te quieren más." % ("mantener %d" % fauna.keep_boars if fauna.keep_boars > 0 else "pon 'Mantener jabalíes' primero"))
	choices.append(["🗼 Torres de vigilancia en automático: %s (tienes %d)" % [onoff.call(tribes.auto_towers), world.towers.size()], func() -> void:
		tribes.auto_towers = not tribes.auto_towers
		if tribes.auto_towers:
			tribes.build_towers()
		_open_edicts.call_deferred()])
	hud.open_choices("Edictos", notes, choices)


## Your realm: every village you've found, in two tabs: yours (to look after
## them: what they lack, gifts, to all at once) and the others (by how much
## they love or hate you). Managed without going there.
var _realm_tab := "yours"
var _realm_sort := "near"


func _open_empire() -> void:
	var known := []
	for i in tribes.villages.size():
		var vd: Dictionary = tribes.villages[i]
		if vd["status"] != Tribes.UNKNOWN and vd["status"] != Tribes.DESTROYED and vd.get("seen", false):
			known.append(i)
	var yours := known.filter(func(i: int) -> bool: return tribes.is_yours(i) or tribes.villages[i]["status"] == Tribes.OCCUPIED)
	var others := known.filter(func(i: int) -> bool: return not yours.has(i))
	var base := colony.base_cell()
	var list: Array = yours if _realm_tab == "yours" else others
	if _realm_tab == "others" and _realm_sort == "hate":
		list.sort_custom(func(a: int, b: int) -> bool: return tribes.villages[a]["attitude"] < tribes.villages[b]["attitude"])
	elif _realm_tab == "others" and _realm_sort == "love":
		list.sort_custom(func(a: int, b: int) -> bool: return tribes.villages[a]["attitude"] > tribes.villages[b]["attitude"])
	else:
		list.sort_custom(func(a: int, b: int) -> bool:
			return (tribes.villages[a]["center"] - base).length_squared() < (tribes.villages[b]["center"] - base).length_squared())
	var notes := ["Aldeas que conoces: %d. Tuyas: %d. Desde aquí les mandas regalos, lo que les falta y caravanas con mensajeros (tardan según la distancia), espías y tributo, sin ir a cada pueblo." % [known.size(), yours.size()]]
	var choices := []
	choices.append(["%sTuyas (%d)" % ["▶ " if _realm_tab == "yours" else "", yours.size()], func() -> void:
		_realm_tab = "yours"
		_open_empire.call_deferred(), _realm_tab == "yours"])
	choices.append(["%sLas demás (%d)" % ["▶ " if _realm_tab == "others" else "", others.size()], func() -> void:
		_realm_tab = "others"
		_open_empire.call_deferred(), _realm_tab == "others"])
	choices.append(["Torres de vigilancia en automático: %s (tienes %d)" % ["prendido" if tribes.auto_towers else "apagado", world.towers.size()], func() -> void:
		tribes.auto_towers = not tribes.auto_towers
		if tribes.auto_towers:
			tribes.build_towers()
			_refresh_fog()
		hud.add_message("Torres en automático: %s. Cada día tus aldeas y bases levantan hasta %d (40 piedra, 20 madera, 4 cuerda cada una), junto a cada aldea tuya y entre las que estén lejos." % ["prendido" if tribes.auto_towers else "apagado", Tribes.TOWERS_PER_DAY])
		_open_empire.call_deferred()])
	if _realm_tab == "yours":
		# To all of them at once.
		var lack := {}
		var lacking := 0
		for i in yours:
			var w := tribes.want_of(i)
			if not w.is_empty():
				lacking += 1
				lack[w[0]] = lack.get(w[0], 0) + int(w[1])
		var cost := []
		for k in lack.keys():
			cost.append("%d %s" % [lack[k], Items.label(k).to_lower()])
		choices.append(["Mandar a todas lo que les falta (%d aldeas: %s)" % [lacking, ", ".join(cost) if not cost.is_empty() else "nada"], func() -> void:
			var sent := 0
			tribes.errand_missing.clear()
			for i in yours:
				if not tribes.want_of(i).is_empty() and tribes.send_errand(i, "want", null, true):
					sent += 1
			hud.add_message("Salen %d mensajeros con lo que les falta a tus aldeas.%s" % [sent, _missing_text()])
			_open_empire.call_deferred(), lacking == 0])
		choices.append(["Mandar un regalo a todas (lo que más les gusta que tengas)", func() -> void:
			var sent := 0
			tribes.errand_missing.clear()
			for i in yours:
				var item := _best_gift(i)
				if item != "" and tribes.send_errand(i, "gift", item, true):
					sent += 1
			hud.add_message("Salen %d mensajeros con regalos para tus aldeas.%s" % [sent, _missing_text()])
			_open_empire.call_deferred(), yours.is_empty()])
	else:
		for srt in [["near", "más cerca"], ["hate", "los que menos te quieren"], ["love", "los que más te quieren"]]:
			var key: String = srt[0]
			choices.append(["Ordenar: %s%s" % [srt[1], " ✓" if _realm_sort == key else ""], func() -> void:
				_realm_sort = key
				_open_empire.call_deferred(), _realm_sort == key])
	for i in list:
		var v: int = i
		var vd: Dictionary = tribes.villages[v]
		var d: Vector2i = vd["center"] - player.cell
		var going := tribes.errands_to(v)
		var w := tribes.want_of(v)
		choices.append(["%s · %s · %s · %s (%d) · a %d pasos%s%s" % [vd["name"], tribes.people_of(v)["name"], vd["status"], tribes.faith_name(v),
			int(vd["attitude"]), maxi(absi(d.x), absi(d.y)), " · les falta %d %s" % [w[1], Items.label(w[0]).to_lower()] if not w.is_empty() else "",
			" · %d mensajero(s)" % going if going > 0 else ""], func() -> void: _open_remote(v)])
	if list.is_empty():
		notes.append("No hay aldeas en esta pestaña." if not known.is_empty() else "Todavía no conoces ninguna aldea. Explora.")
	hud.open_choices("Reino", notes, choices)


## The gift a village likes most among what you have enough of ("" if none).
## What a send-to-all couldn't cover, in one line.
func _missing_text() -> String:
	if tribes.errand_missing.is_empty():
		return ""
	var parts := []
	for k in tribes.errand_missing.keys():
		parts.append("%d %s" % [tribes.errand_missing[k], Items.label(k).to_lower()])
	return " Para las demás no alcanzó: faltan %s." % ", ".join(parts)


func _best_gift(v: int) -> String:
	var pd: Dictionary = tribes.people_of(v)
	var loved: String = Tribes.LOVED_GIFT.get(tribes.villages[v].get("people", ""), "")
	var opts: Array = pd["gifts"].duplicate()
	if loved != "" and opts.has(loved):
		opts.erase(loved)
		opts.push_front(loved)
	for it in opts:
		if player.inv.get(it, 0) >= int(Tribes.GIFT_AMOUNT.get(it, 3)):
			return it
	return ""


## One village from the realm window.
func _open_remote(v: int) -> void:
	var vd: Dictionary = tribes.villages[v]
	var pd: Dictionary = tribes.people_of(v)
	var pkey: String = vd.get("people", "selva")
	var h := ceili(tribes.errand_hours(v))
	var notes := [
		"%s · %s de %d personas, unos %d guerreros." % [pd["name"], vd.get("size", "aldea"), vd["population"], vd["warriors"]],
		"Actitud hacia ti: %s (%d). Miedo: %d. Estado: %s." % [Tribes.level_name(vd["attitude"]), int(vd["attitude"]), int(vd["fear"]), vd["status"]],
		"Un mensajero tarda unas %d horas en llegar desde tu base%s." % [h, " (%d en camino)" % tribes.errands_to(v) if tribes.errands_to(v) > 0 else ""],
	]
	var choices := []
	choices.append(["Diplomacia y espías con %s" % pd["name"], func() -> void: _open_diplomacy(pkey)])
	var want := tribes.want_of(v)
	if not want.is_empty():
		notes.append("Les hace falta: %d %s." % [want[1], Items.label(want[0]).to_lower()])
		choices.append(["Mandarles lo que les falta: %d %s" % [want[1], Items.label(want[0]).to_lower()],
			func() -> void: tribes.send_errand(v, "want"), player.inv.get(want[0], 0) < want[1]])
	for item in pd["gifts"]:
		var it: String = item
		var n: int = Tribes.GIFT_AMOUNT.get(it, 3)
		choices.append(["Mandar regalo: %d %s%s" % [n, Items.label(it).to_lower(), " (lo que más desean)" if Tribes.LOVED_GIFT.get(pkey, "") == it else ""],
			func() -> void: tribes.send_errand(v, "gift", it), player.inv.get(it, 0) < n])
	var offers: Array = tribes.trades_of(v)
	for k in offers.size():
		var o: Array = offers[k]
		var kk: int = k
		choices.append(["Mandar caravana: %d %s → %d %s" % [o[1], Items.label(o[0]).to_lower(), o[3], Items.label(o[2]).to_lower()],
			func() -> void: tribes.send_errand(v, "trade", kk), player.inv.get(o[0], 0) < o[1]])
	var status: String = vd["status"]
	if status == Tribes.SUBMITTED:
		choices.append(["Exigir tributo (vasallos)", func() -> void: tribes.set_vassal(v, true)])
	elif status == Tribes.VASSAL:
		choices.append(["Dejarlos en paz, sin tributo", func() -> void: tribes.set_vassal(v, false)])
	if status == Tribes.SUBMITTED or status == Tribes.VASSAL:
		choices.append(["Anexar: que vengan a vivir contigo", func() -> void: _open_annex(v)])
	elif status == Tribes.ANNEXED:
		choices.append(["Pedir más gente (%d)" % tribes.more_migrants(v), func() -> void: _open_annex(v)])
	if not tribes.is_yours(v):
		notes.append("Para la procesión o el ataque tienes que ir allá con tu ejército.")
	choices.append(["Ir allá con tu ejército (caminas; los que te siguen van contigo)", func() -> void:
		var c: Vector2i = tribes._walkable_near(vd["center"] + Vector2i(4, 4))
		player.command_tile(c)
		marker.show_at(c)
		hud.add_message("Vas hacia %s. Silba antes si quieres que tu ejército te acompañe." % vd["name"])])
	hud.open_choices(vd["name"], notes, choices)


## Where the people of a village you annex go: one of your bases, or with
## you as part of your army.
func _open_annex(v: int) -> void:
	var choices := []
	for b in colony.bases():
		var base: Vector2i = b
		choices.append(["A vivir a %s" % colony.base_name(base), func() -> void: tribes.annex(v, base)])
	choices.append(["Que se unan a tu ejército (te siguen)", func() -> void: tribes.annex(v, Vector2i(-1, -1), true)])
	hud.open_choices("¿A dónde van?", ["La gente de %s viene contigo. Elige a qué base van a vivir, o que se unan a tu ejército y te sigan (luego los mandas a trabajar desde Trabajos → Contigo)." % tribes.villages[v]["name"]], choices)


## How many boars to keep; the extra ones become meat each day.
func _open_keep_boars(cx: Dictionary) -> void:
	var choices := []
	for k in [0, 10, 20, 30, 40, 60]:
		var keep: int = k
		choices.append(["Apagado (no sacrificar)" if keep == 0 else "Mantener %d" % keep, func() -> void:
			fauna.keep_boars = keep
			hud.add_message("Ya no se sacrifican jabalíes solos." if keep == 0 else "Mantienes %d jabalíes: los de más se hacen carne, hasta %d al día (primero machos de sobra, nunca preñadas)." % [keep, Fauna.CULL_PER_DAY])
			_open_complex.call_deferred(cx)])
	hud.open_choices("Mantener jabalíes", ["Cada día, si tienes más jabalíes domados que esto, los de más se sacrifican: carne, piel y hueso. Se queda 1 macho por cada 4 hembras y nunca se toca a las preñadas.",
		"La carne de los sacrificados la cura tu gente junto a la fogata de tu base: una tanda ahumada, otra salada (si tienes sal), y queda como carne seca que no se pudre. Necesitas Ahumado."], choices)


## Send followers back to their jobs (all, or a group).
func _open_recall() -> void:
	var choices := []
	for g in GROUPS:
		var key: String = g[0]
		var n := (colony.escorting() + fauna.escorting()) if key == "" else (fauna.escorting() if key == "animals" else colony.escorting(key))
		choices.append(["%s (%d)" % [g[1], n], func() -> void:
			var back := 0
			if key != "animals":
				back += colony.release_escort(key)
			if key == "" or key == "animals":
				back += fauna.release_escort()
			hud.add_message("%d regresan a su trabajo." % back), n == 0])
	hud.open_choices("Que vuelvan al trabajo", ["Los que te siguen regresan a su tarea y a su base."], choices)


## War inventory: weapons and armor in stock, who is armed, your army.
func _open_arsenal() -> void:
	var lines := []
	var arms := []
	for wpn in Player.WEAPONS:
		if player.inv.get(wpn[0], 0) > 0:
			arms.append("%d %s" % [player.inv[wpn[0]], Items.label(wpn[0]).to_lower()])
	for arm in Player.ARMORS:
		if player.inv.get(arm[0], 0) > 0:
			arms.append("%d %s" % [player.inv[arm[0]], Items.label(arm[0]).to_lower()])
	if player.inv.get("arquebus", 0) > 0:
		arms.append("%d arcabuz (pólvora %d)" % [player.inv["arquebus"], player.inv.get("gunpowder", 0)])
	lines.append("En tu almacén: %s." % (", ".join(arms) if not arms.is_empty() else "nada"))
	var people := colony.humans().filter(func(m: Monkey) -> bool: return m.is_adult()).size()
	var armed := mini(people, tribes.conquest.armory().size())
	lines.append("Tu gente adulta: %d, armados: %d. Tú usas la mejor arma; las demás son para ellos, una cada uno." % [people, armed])
	var units := {}
	for u in tribes.conquest.army():
		var k: String = u[0].species
		units[k] = units.get(k, 0) + 1
	var names := {"robust": "Robustos", "human": "personas", "small": "monos de guardia", "jaguar": "jaguares", "boar": "jabalíes", "horse": "caballos"}
	var parts := []
	for k in units.keys():
		parts.append("%d %s" % [units[k], names.get(k, k)])
	lines.append("Contigo ahora (a %d casillas): %s. Fuerza total: %d." % [Conquest.ARMY_RANGE,
		", ".join(parts) if not parts.is_empty() else "nadie", tribes.conquest.your_strength()])
	lines.append("Para juntar a tu ejército: Silbar (te siguen hasta que los mandes 'Al trabajo'). Para armarlos: fabrica lanzas y arcos (o bronce, hierro, acero). A los guerreros que matas les quitas su arma a veces.")
	hud.open_choices("Arsenal", lines, [])


## Active plagues and what fixes each.
func _open_plagues() -> void:
	var lines: Array = plagues.report()
	if lines.is_empty():
		lines = ["No hay plagas ahora. Pueden llegar: fiebre (medicina), hormigas y termitas (quemar su nido), vampiros (fuego cerca de tus animales)."]
	var choices := []
	if plagues.active.has("fever"):
		choices.append(["Dar medicina a los enfermos (tienes %d)" % player.inv.get("medicine", 0), func() -> void: plagues.cure_fever(),
			player.inv.get("medicine", 0) <= 0])
	if player.infected:
		choices.append(["Curar tu herida con ungüento (tienes %d)" % player.inv.get("salve", 0), func() -> void: player.use_salve(),
			player.inv.get("salve", 0) <= 0])
		choices.append(["Curar tu herida con medicina (tienes %d)" % player.inv.get("medicine", 0), func() -> void: player.use_medicine(),
			player.inv.get("medicine", 0) <= 0])
	hud.open_choices("Plagas y enfermedades", lines, choices)


## A trap with captives: see how they are, tame the ready ones or let them go.
func _open_trap(c: Vector2i) -> void:
	var notes: Array = colony.trap_report(c)
	if colony.alpha_near(c):
		notes.append("¡Cuidado! El macho alfa de los Robustos ronda la trampa: si te acercas a 2 casillas te golpea (una vez cada 12 h).")
	notes.append("Sin comida 4 días, mueren. Tienes %d de fruta." % player.inv.get("fruit", 0))
	hud.open_choices("Trampa", notes, [
		["Ir a darles fruta (doma a los listos)", func() -> void:
			player.command_tile(c)
			marker.show_at(c)],
		["Liberarlos (tienes que estar junto a la trampa)", func() -> void:
			hud.confirm("¿Abrir la compuerta y dejarlos ir?", "Liberarlos", func() -> void: colony.release_trap(c))],
	])


## A shelter is a base: send workers to live there and gather what's around.
## One of your tamed boars, jaguars or horses.
func _open_tamed(a: Animal) -> void:
	var sp := a.species
	var has_pen := complexes.has_type("beasts")
	var notes := []
	if sp == "horse" and not a.young:
		notes.append("Montado vas %.1f veces más rápido por tierra, intimidas más y peleas mejor." % Player.HORSE_SPEED)
		notes.append("Si no lo montas, tira de las carretas (con la Rueda: 4 veces la carga de madera y piedra).")
	notes.append("En el complejo de bestias (con macho y comida) crían 3× más seguido, gestan 1.5× más rápido y las crías crecen 1.5× más rápido. Ahí están a salvo." if has_pen
		else "Marca un complejo de Crianza de bestias para que críen más rápido y a salvo.")
	var choices := []
	if sp == "horse" and not a.young:
		choices.append(["Montar", func() -> void: fauna.mount(a), not research.has("horses")])
	notes.push_front("Vive %s." % fauna.where_text(a))
	choices.append(["¿A dónde los mando?", func() -> void: _open_send_animals.call_deferred(sp, a)])
	var meat := 1 if a.young else int(a.spec()["meat"])
	choices.append(["Sacrificar (%d de carne)" % meat, func() -> void:
		hud.confirm("¿Sacrificar este %s?" % a.spec()["name"], "Sí, sacrificar (%d de carne)" % meat,
			func() -> void: player.command_hunt(a))])
	hud.open_choices("Tu %s%s" % [a.spec()["name"], " (cría)" if a.young else ""], notes, choices)


## Where to send your tamed animals: the beasts complex or any of your
## shelters; the males, the females, all of them or just this one.
func _open_send_animals(sp: String, a: Animal) -> void:
	var plural: String = Fauna.SPECIES_PLURAL[sp]
	var has_pen := complexes.has_type("beasts")
	var groups := [["m", "Los machos (%d)" % fauna.adults_of(sp, false).size()], ["f", "Las hembras (%d)" % fauna.adults_of(sp, true).size()],
		["", "Todos mis %s" % plural]]
	if a != null and is_instance_valid(a) and a.tamed:
		groups.append(["one", "Solo este (%s%s)" % [a.spec()["name"], ", cría" if a.young else ""]])
	var choices := []
	for g in groups:
		var sex: String = g[0]
		choices.append([g[1], func() -> void:
			var dest := []
			if sex != "one":
				dest.append(["Al complejo de bestias (crían más y a salvo)", func() -> void: fauna.send_to_pen(sp, true, sex), not has_pen])
			for b in colony.bases():
				dest.append(["A " + colony.base_name(b), func() -> void:
					fauna.send_to_shelter(sp, "" if sex == "one" else sex, b, a if sex == "one" else null)])
			hud.open_choices.call_deferred("¿A dónde van %s?" % (g[1] as String).to_lower(),
				["Las crías crecen en el complejo de bestias si tienes uno; al crecer salen a donde viven los suyos."], dest)])
	hud.open_choices("Mandar %s" % plural, [], choices)


## A boar (or horse) still wild in your corral: it has to get used to you
## before it eats from your hand; then it's yours and can breed.
func _open_corral_captive(a: Animal) -> void:
	var c := a.corral
	var left := ceili(fauna.corral_hours_left(c))
	hud.open_choices("%s en el corral" % a.spec()["name"].capitalize(), [
		"Todavía es salvaje. %s" % ("Ya se acostumbró: dale fruta y será tuyo." if left <= 0
			else "Le faltan %d horas en el corral para acostumbrarse; luego dale fruta." % left),
		"Ya domados, crían solos si tienes macho, hembra y fruta para todos. En un complejo de Crianza de bestias crían 3× más seguido (tócalo y elige 'Criar aquí').",
		"Tienes %d de fruta." % player.inv.get("fruit", 0),
	], [
		["Ir a darles fruta", func() -> void:
			player.command_tile(c)
			marker.show_at(c), left > 0 or player.inv.get("fruit", 0) <= 0],
		["Sacrificar (%d de carne)" % int(a.spec()["meat"]), func() -> void:
			hud.confirm("¿Sacrificar este %s?" % a.spec()["name"], "Sí, sacrificar", func() -> void: player.command_hunt(a))],
	])


## A jaguar caught in a cage trap.
func _open_cage(a: Animal) -> void:
	var left := int(Fauna.CAGE_DEATH_HOURS - a.captive_hours)
	var has_pen := complexes.has_type("beasts")
	hud.open_choices("Jaguar en la jaula (%s)" % ("hembra" if a.female else "macho"), [
		"Un jaguar adulto no se doma, pero en tu complejo de bestias cría y sus cachorros nacen tuyos.",
		"Sin carne aguanta unas %d horas más en la jaula." % maxi(0, left),
		"Cargarla te hace caminar a la mitad de velocidad hasta que entres al complejo." if has_pen
		else "Primero marca un complejo de Crianza de bestias (y mejor cércalo).",
	], [
		["Cargar la jaula al complejo de bestias", func() -> void: player.command_carry_cage(a.corral), not has_pen or player.carrying_cage],
		["Darle carne", func() -> void: fauna.feed_caged(a), player.inv.get("meat", 0) + player.inv.get("jerky", 0) <= 0],
		["Soltarlo", func() -> void: a.state = Animal.State.WANDER; a.corral = Vector2i(-1, -1); a.wary_until = clock.total_minutes + 720.0],
		["Sacrificarlo (%d de carne y su piel)" % int(a.spec()["meat"]), func() -> void: player.command_hunt(a)],
	])


func _open_carried(a: Animal) -> void:
	hud.open_choices("La jaula que cargas", [
		"Llévala a tu complejo de bestias: al entrar sueltas al jaguar ahí.",
		"Sin carne aguanta unas %d horas más." % maxi(0, int(Fauna.CAGE_DEATH_HOURS - a.captive_hours)),
	], [
		["Darle carne", func() -> void: fauna.feed_caged(a), player.inv.get("meat", 0) + player.inv.get("jerky", 0) <= 0],
		["Abrir la jaula aquí (se escapa)", func() -> void: fauna.drop_carried()],
	])


func _open_base(c: Vector2i) -> void:
	var main_base := c == colony.base_cell()
	var here := colony.at_base(c)
	var counts := {"small": 0, "robust": 0, "human": 0}
	var tasks := {}
	for m in here:
		counts[m.species] += 1
		if m.task != "":
			tasks[m.task] = tasks.get(m.task, 0) + 1
	var task_names := {"fruit": "fruta", "wood": "madera", "fiber": "fibra", "stone": "minar", "build": "construir",
		"research": "investigar", "hunt": "cazar", "guard": "guardia", "breed_m": "criar monos ♂", "breed_f": "criar monos ♀",
		"breed_rm": "criar Robustos ♂", "breed_rf": "criar Robustos ♀", "plants": "plantas",
		"sow": "sembrar", "reforest": "reforestar", "craft": "artesanos"}
	var parts := []
	for t in tasks.keys():
		parts.append("%d %s" % [tasks[t], task_names.get(t, t)])
	var notes := [
		"%s · viven aquí: %d personas, %d Robustos, %d monos." % [colony.base_name(c),
			counts["human"], counts["robust"], counts["small"]],
		"Trabajando: %s." % (", ".join(parts) if not parts.is_empty() else "nadie (dales tarea en el panel de la derecha)"),
		"Solo se mandan los libres (sin tarea): los que crían o trabajan en un complejo se quedan. Caminan hasta esta base y recolectan a %d casillas de aquí. Lo que juntan va a tu almacén." % Colony.WORK_RADIUS,
	]
	var choices := [["Tareas de esta base (quién hace qué aquí)", func() -> void: hud.open_tasks_for(c)],
		["Descansar aquí", func() -> void:
		player.command_tile(c)
		marker.show_at(c)]]
	for sp in [["human", "una persona"], ["robust", "un Robusto"], ["small", "un mono"]]:
		var species: String = sp[0]
		choices.append(["Mandar aquí %s" % sp[1], func() -> void:
			if colony.send_to_base(c, species):
				hud.add_message("Va en camino a esta base.")
				_open_base(c)])
	if not main_base:
		choices.append(["Hacer base principal", func() -> void:
			colony.set_main_base(c)
			_open_base(c)])
	if not main_base and not here.is_empty():
		choices.append(["Regresar uno a la base principal", func() -> void:
			colony.send_to_base(colony.base_cell(), here[0].species)
			_open_base(c)])
	hud.open_choices("Refugio", notes, choices)


func _start_build(kind: int) -> void:
	var need: String = Player.BUILD_TECH.get(kind, "")
	if need != "" and not research.has(need):
		hud.add_message("Investiga %s primero." % research.tech_name(need))
		return
	if not player.can_afford(kind):
		hud.add_message(player.missing_text(kind))
		return
	build_kind = kind
	var name: String = {O.FIRE: "la fogata", O.SHELTER: "el refugio", O.TRAP: "la trampa",
		O.TOTEM: "el tótem", O.CORRAL: "el corral", O.KILN: "la carbonera", O.FURNACE: "el horno",
		O.BOAT_RAFT: "la balsa (en el agua, junto a la orilla)", O.BOAT_CANOE: "la canoa (en el agua, junto a la orilla)",
		O.WATERWHEEL: "la rueda hidráulica (en el río, junto a la orilla)", O.CANNON: "el cañón",
		O.WATCHTOWER: "la torre de vigilancia",
		O.STEAM_ENGINE: "la máquina de vapor", O.BOAT_SAIL: "el velero (en el agua, junto a la orilla)",
		O.BOAT_STEAM: "el barco de vapor (en el agua, junto a la orilla)",
		O.CAGE: "la jaula-trampa (lejos de tu base: los jaguares no se acercan si te ven)"}.get(kind, "eso")
	hud.show_build_hint("Toca dónde construir %s" % name)


## A building left as a plan: your builders put it up when there's material.
func _start_build_plan(kind: int) -> void:
	var need: String = Player.BUILD_TECH.get(kind, "")
	if need != "" and not research.has(need):
		hud.add_message("Investiga %s primero." % research.tech_name(need))
		return
	build_kind = kind
	build_as_plan = true
	hud.show_build_hint("Toca dónde va el plano de %s" % Player.BUILD_NAME[kind])


func _tap_build_plan(c: Vector2i) -> void:
	var kind := build_kind
	var ok: bool = world.can_launch_at(c) if kind in World.ON_WATER else world.can_build_at(c)
	if fog.state_at(c) == FogOfWar.UNSEEN:
		hud.add_message("No puedes planear en un lugar que no conoces.")
		return
	if not ok or world.plans.has(c) or c == player.cell:
		hud.add_message("Eso va en el agua, junto a la orilla." if kind in World.ON_WATER else "Ahí no se puede construir (agua, rocas o ya hay algo).")
		return
	world.plans[c] = kind
	world.plans_changed.emit()
	marker.show_at(c)
	_end_build()
	var builders := colony.task_count("build")
	var cost: Dictionary = Player.BUILD_COST[kind]
	var army := colony.army_builds_here() if maxi(absi(c.x - player.cell.x), absi(c.y - player.cell.y)) <= Colony.AWAY_RADIUS else 0
	var who := "%d de tu ejército se ponen a construirlo." % army if army > 0 else (
		"Tus constructores lo hacen cuando tengan el material (trabajan a %d pasos de su base; si está más lejos, silba a tu ejército y pon el plano junto a ti, o hazlo tú: Construir → Seguir construyendo)." % Colony.WORK_RADIUS if builders > 0
		else "No tienes constructores: asigna gente a Construir, trae a tu ejército, o hazlo tú (Construir → Seguir construyendo).")
	hud.add_message("Plano de %s (%s). %s" % [Player.BUILD_NAME[kind], Items.cost_text(cost), who])


func _end_build() -> void:
	build_as_plan = false
	build_kind = -1
	plan_kind = NO_PLAN
	marking_complex = false
	_remark = ""
	_anchor = Vector2i(-1, -1)
	overlay.set_anchor(_anchor)
	hud.hide_build_hint()


const PLAN_NAMES := {
	TileTypes.Obj.PALISADE: "la empalizada", TileTypes.Obj.STONE_WALL: "el muro de piedra",
	TileTypes.Obj.GATE: "la puerta", World.PLAN_MOAT: "el foso", World.PLAN_PLANT: "la siembra",
	World.PLAN_ROAD: "el camino", TileTypes.Obj.MORTAR_WALL: "la muralla con mortero", World.PLAN_TREE: "la reforestación",
	World.PLAN_CLEAR: "el desmonte",
}


func _start_plan(kind: int) -> void:
	var need := "agriculture" if kind == World.PLAN_PLANT else ("roads" if kind == World.PLAN_ROAD else \
		("lime" if kind == O.MORTAR_WALL else ("" if kind in [World.PLAN_TREE, World.PLAN_CLEAR] else "palisade")))
	if need != "" and not research.has(need):
		hud.add_message("Investiga %s primero." % research.tech_name(need))
		return
	_end_build()
	plan_kind = kind
	if kind == O.GATE:
		hud.show_build_hint("Toca dónde va la puerta (en un hueco del muro)")
	elif kind == World.PLAN_CLEAR:
		hud.show_build_hint("Toca una esquina del terreno a desmontar")
	else:
		hud.show_build_hint("Toca dónde empieza %s" % PLAN_NAMES[kind])


func _tap_plan(c: Vector2i) -> void:
	if fog.state_at(c) == FogOfWar.UNSEEN:
		hud.add_message("No puedes planear en un lugar que no conoces.")
		return
	var cells: Array[Vector2i] = []
	if plan_kind == O.GATE:
		cells = [c]
	elif _anchor.x < 0:
		_anchor = c
		overlay.set_anchor(c)
		hud.show_build_hint("Toca la esquina opuesta" if plan_kind == World.PLAN_CLEAR else "Toca dónde termina %s" % PLAN_NAMES[plan_kind])
		return
	elif plan_kind == World.PLAN_CLEAR:
		var r := Complexes.rect_from(_anchor, c)
		if r.size.x > Complexes.MAX_SIDE or r.size.y > Complexes.MAX_SIDE:
			hud.add_message("Demasiado grande: máximo %d casillas por lado." % Complexes.MAX_SIDE)
			_end_build()
			return
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				cells.append(Vector2i(x, y))
	else:
		cells = World.line_cells(_anchor, c)
	var known: Array[Vector2i] = []
	for x in cells:
		if fog.state_at(x) != FogOfWar.UNSEEN:
			known.append(x)
	# Walls, gates, roads and moats go through the woods: they fell first.
	var clears := not (plan_kind in [World.PLAN_PLANT, World.PLAN_TREE])
	var n := world.add_plans(known, plan_kind, clears)
	var skipped := cells.size() - n
	_end_build()
	if n == 0:
		hud.add_message("No hay nada que desmontar ahí." if plan_kind == World.PLAN_CLEAR else "Ahí no se puede construir (agua, rocas o ya hay algo).")
		return
	if plan_kind == World.PLAN_CLEAR:
		hud.add_message("Marcaste %d casillas para desmontar: se talan y se arrancan árboles, lianas y arbustos (te quedas con la madera, la fibra y la fruta). Lo hacen tus constructores o tú." % n)
		player.start_plans()
		return
	var spec: Dictionary = Player.plan_spec(plan_kind)
	var cost := Items.cost_text(spec["cost"])
	hud.add_message("Planeaste %d casillas de %s%s.%s" % [n, spec["name"],
		" (" + cost + " cada una)" if cost != "" else "",
		" Se saltaron %d con agua o rocas." % skipped if skipped > 0 else ""])
	player.start_plans()


func _open_village(v: int) -> void:
	var vd: Dictionary = tribes.villages[v]
	var att: float = vd["attitude"]
	var pd: Dictionary = tribes.people_of(v)
	var notes := [
		"%s · %s de %d personas, unos %d guerreros." % [pd["name"], vd.get("size", "aldea"), vd["population"], vd["warriors"]],
		"Actitud hacia ti: %s (%d). Miedo: %d. Estado: %s." % [Tribes.level_name(att), int(att), int(vd["fear"]), vd["status"]],
		"Tu intimidación ahora: %d (lo que camina contigo a 8 pasos: Robustos, monos, jaguares, jabalíes, tu gente con las armas y armaduras de tu almacén, tu armadura y armas, piel de jaguar). Su valor: %d." % [tribes.intimidation(), tribes.courage(v)],
	]
	var choices := []
	var pkey: String = vd.get("people", "selva")
	if not tribes.is_yours(v):
		notes.append(tribes.knowledge.describe(pkey))
		var pact := tribes.diplomacy.pact(pkey)
		choices.append(["Diplomacia con %s%s" % [pd["name"], " (%s)" % pact if pact != "" else (" · te ofrecen alianza" if tribes.diplomacy.offers.has(pkey) else "")],
			func() -> void: _open_diplomacy(pkey)])
	var want := tribes.want_of(v)
	if not want.is_empty():
		notes.append("Les hace falta: %d %s. Si se lo das, te querrán mucho más que con un regalo." % [want[1], Items.label(want[0]).to_lower()])
		choices.append(["Darles lo que les falta: %d %s" % [want[1], Items.label(want[0]).to_lower()],
			func() -> void: tribes.give_want(v), player.inv.get(want[0], 0) < want[1]])
	for item in pd["gifts"]:
		var n: int = Tribes.GIFT_AMOUNT.get(item, 3)
		var label := "Regalar %d %s" % [n, Items.label(item).to_lower()]
		if Tribes.LOVED_GIFT.get(vd.get("people", ""), "") == item:
			label += " (lo que más desean)"
		choices.append([label, func() -> void: tribes.gift(v, item), player.inv.get(item, 0) < n])
	var offers: Array = tribes.trades_of(v)
	for k in offers.size():
		var o: Array = offers[k]
		choices.append(["Comerciar: %d %s → %d %s" % [o[1], Items.label(o[0]).to_lower(), o[3], Items.label(o[2]).to_lower()],
			func() -> void: tribes.trade(v, k), player.inv.get(o[0], 0) < o[1]])
	if not offers.is_empty():
		notes.append("Son comerciantes: cambian lo suyo por lo tuyo.")
	var status: String = vd["status"]
	if status == Tribes.DEFEATED:
		_open_conquered(v)
		return
	if status == Tribes.OCCUPIED:
		notes.append("Los ocupas: te pagan tributo cada día. Si te odian y pierden el miedo, se rebelarán (regalos ayudan).")
	if status == Tribes.ANNEXED:
		notes.append("Son parte de tu reino: te mandan fruta cada día.")
		choices.append(["Pedir más gente (%d)" % tribes.more_migrants(v), func() -> void: _open_annex(v)])
	elif status == Tribes.SUBMITTED or status == Tribes.VASSAL:
		if status == Tribes.SUBMITTED:
			choices.append(["Exigir tributo (vasallos)", func() -> void: tribes.set_vassal(v, true)])
		else:
			choices.append(["Dejarlos en paz, sin tributo", func() -> void: tribes.set_vassal(v, false)])
		choices.append(["Anexar: que vengan a vivir contigo", func() -> void: _open_annex(v)])
	elif status != Tribes.OCCUPIED:
		choices.append(["Procesión: mostrar tu fuerza", func() -> void: tribes.procession(v)])
		var cq := tribes.conquest
		notes.append("Para atacar: tu ejército es lo que está a %d casillas de ti (silba para traerlos). Tu fuerza: %d. La suya: %d." % [
			Conquest.ARMY_RANGE, cq.your_strength(), cq.their_strength(v)])
		notes.append(cq.armory_text())
		choices.append(["Atacar con tu ejército (%d contra %d)" % [cq.your_strength(), cq.their_strength(v)],
			func() -> void: hud.confirm("¿Atacar %s? Habrá muertos de los dos lados." % vd["name"], "Atacar",
				func() -> void: cq.assault(v))])
	hud.open_choices(vd["name"], notes, choices)


## Treaties and spies with a whole people.
func _open_diplomacy(key: String) -> void:
	var dip := tribes.diplomacy
	var name: String = tribes._people_def(key)["name"]
	var notes: Array = dip.describe(key)
	notes.append(tribes.knowledge.describe(key))
	var choices := []
	var p := dip.pact(key)
	if p == "":
		var why_t := dip.can_trade(key)
		choices.append(["Proponer pacto de comercio%s" % ("" if why_t == "" else "  · " + why_t), func() -> void: dip.make_trade(key), why_t != ""])
	var why_a := dip.can_ally(key)
	if p != Diplomacy.ALLIANCE:
		choices.append(["Proponer alianza%s" % ("" if why_a == "" else "  · " + why_a), func() -> void: dip.make_alliance(key), why_a != ""])
	if p != "":
		choices.append(["Romper el %s" % ("pacto de comercio" if p == Diplomacy.TRADE else "la alianza"), func() -> void:
			hud.confirm("¿Romper tu trato con %s? Todos los que se enteren confiarán menos en ti." % name, "Romperlo", func() -> void: dip.break_pact(key))])
	if tribes.powers.is_angry(key):
		choices.append(["Pagar por la paz (%s)" % Items.cost_text(Diplomacy.PEACE_PRICE), func() -> void: dip.buy_peace(key), not dip.can_buy_peace(key)])
	choices.append(["Mandar a una persona a espiar (informe completo; puede robar lo que saben)", func() -> void: dip.send_spy(key, "human"),
		dip.spy_candidate("human") == null])
	choices.append(["Mandar a un mono a espiar (solo señales; casi nunca lo atrapan)", func() -> void: dip.send_spy(key, "small"),
		dip.spy_candidate("small") == null])
	var lack := tribes.knowledge.missing(key)
	if lack != "":
		notes.append("Para avanzar les falta %s. Con un pacto contigo usan lo que tú tengas en tu almacén: tú decides si les ayudas a crecer." % lack)
	notes.append("Pacto de comercio: caravanas con sus productos, se llevan mejor y aprenden unos de otros. Alianza: no te atacan, pelean contigo contra sus enemigos, pero sus enemigos te odiarán. Un aliado descontento (o con miedo al Falso Dios) puede traicionarte.")
	hud.open_choices("Diplomacia: %s" % name, notes, choices)


## A settlement you just beat: you decide its fate (it waits until you do).
func _open_conquered(v: int) -> void:
	var vd: Dictionary = tribes.villages[v]
	var choices := []
	for o in tribes.conquest.options(v):
		var what: String = o[1]
		choices.append([o[0], func() -> void: tribes.conquest.decide(v, what), o[2]])
	hud.open_choices("%s es tuya" % vd["name"], [
		"Quedan %d personas y %d guerreros." % [vd["population"], vd["warriors"]],
		"Puedes cerrar y decidir después tocando una de sus chozas.",
	], choices)


func _start_complex() -> void:
	_end_build()
	marking_complex = true
	hud.show_build_hint("Toca una esquina del complejo")


func _tap_complex(c: Vector2i) -> void:
	if _anchor.x < 0:
		_anchor = c
		overlay.set_anchor(c)
		hud.show_build_hint("Toca la esquina opuesta")
		return
	var rect := Complexes.rect_from(_anchor, c)
	var remark := _remark
	_end_build()
	if rect.size.x > Complexes.MAX_SIDE or rect.size.y > Complexes.MAX_SIDE:
		hud.add_message("Demasiado grande: máximo %d casillas por lado." % Complexes.MAX_SIDE)
		return
	_pending_rect = rect
	if remark != "":
		var cx := complexes.named(remark)
		if not cx.is_empty():
			cx["rect"] = rect
			complexes.queue_redraw()
			hud.add_message("%s ahora mide %d×%d." % [cx["name"], rect.size.x, rect.size.y])
			if cx["type"] in Complexes.PENS:
				_offer_fence(cx)
			return
	hud.choose_complex_type(rect.size)


## What a complex holds and what you can do with it.
func _open_complex(cx: Dictionary) -> void:
	var r: Rect2i = cx["rect"]
	var type: String = cx["type"]
	var notes := [Complexes.describe(cx), Complexes.TYPES[type]["info"]]
	notes.append_array(_complex_contents(cx))
	var pending := 0
	for c: Vector2i in world.plans.keys():
		if r.grow(1).has_point(c):
			pending += 1
	var choices := []
	if pending > 0:
		notes.append("Obras: " + colony.plans_report(r))
		choices.append(["Poner a uno más a construir (hay %d)" % colony.task_count("build"), func() -> void:
			colony.change_task("build", 1)
			hud.add_message("Constructores: %d." % colony.task_count("build"))])
	# Workers bound to this complex: they live here and only do that job here.
	var names := {}
	for t in Hud.TASKS:
		names[t[0]] = t[1]
	var bound := []
	for task: String in Colony.COMPLEX_TASKS.get(type, []):
		var n := colony.complex_workers(cx["name"], task)
		if n > 0:
			bound.append("%s %d" % [names.get(task, task), n])
		choices.append(["+ %s aquí (%d)" % [names.get(task, task), n], func() -> void:
			if colony.assign_complex(cx["name"], task, 1):
				hud.add_message("Uno más se queda en %s: %s." % [cx["name"], names.get(task, task).to_lower()])
			_open_complex.call_deferred(cx)])
		if n > 0:
			choices.append(["- %s aquí" % names.get(task, task), func() -> void:
				colony.assign_complex(cx["name"], task, -1)
				_open_complex.call_deferred(cx)])
	if Colony.COMPLEX_TASKS.has(type):
		notes.append("Trabajadores de este complejo (viven aquí y solo hacen eso adentro): %s." % (", ".join(bound) if not bound.is_empty() else "ninguno"))
	if type == "beasts" and fauna.pen_jaguars() > 0:
		var jn := fauna.pen_jaguars()
		notes.append("Jaguares aquí: %d (1 de carne al día cada uno). Presa: %d de carne (%d días). Un jabalí les da 4." % [jn, fauna.prey_meat, fauna.prey_meat / jn])
		choices.append(["Echarles un jabalí a los jaguares", func() -> void:
			fauna.feed_boar_to_jaguars()
			_open_complex.call_deferred(cx), fauna.spare_boar() == null])
		choices.append(["Automático: echarles un jabalí cuando no haya carne (%s)" % ("prendido" if fauna.feed_boars else "apagado"), func() -> void:
			fauna.feed_boars = not fauna.feed_boars
			hud.add_message("Automático de presa para los jaguares: %s." % ("prendido" if fauna.feed_boars else "apagado"))
			_open_complex.call_deferred(cx)])
	if type == "beasts" and not fauna.tamed_animals().filter(func(a: Animal) -> bool: return a.species == "boar").is_empty():
		var nb := fauna.tamed_animals().filter(func(a: Animal) -> bool: return a.species == "boar").size()
		choices.append(["Mantener jabalíes: %s (tienes %d)" % [("%d" % fauna.keep_boars) if fauna.keep_boars > 0 else "apagado", nb], func() -> void:
			_open_keep_boars(cx)])
	if type == "beasts":
		for sp in Fauna.PEN_SPECIES:
			var mine := fauna.tamed_animals().filter(func(a: Animal) -> bool: return a.species == sp).size()
			if mine == 0:
				continue
			var plural: String = Fauna.SPECIES_PLURAL[sp]
			for female in [false, true]:
				var sex := "f" if female else "m"
				var label := "hembras" if female else "machos"
				var adults := fauna.adults_of(sp, female)
				if fauna.pen_has(sp, female):
					choices.append(["Sacar a los %s %s (%d)" % [plural, label, adults.size()], func() -> void: fauna.send_to_pen(sp, false, sex)])
				else:
					choices.append(["Mandar aquí a los %s %s (%d)" % [plural, label, adults.size()], func() -> void: fauna.send_to_pen(sp, true, sex), adults.is_empty()])
			for female in [false, true]:
				var adults := fauna.adults_of(sp, female)
				var one := "una hembra" if female else "un macho"
				var meat := 0 if adults.is_empty() else int(adults[0].spec()["meat"])
				choices.append(["Sacrificar %s de %s (%d de carne)" % [one, plural, meat], func() -> void:
					var victim: Animal = adults[0]
					hud.confirm("¿Sacrificar %s de %s? Tienes %d." % [one, plural, adults.size()], "Sí, sacrificar", func() -> void:
						player.command_hunt(victim)
						marker.show_at(victim.cell)), adults.is_empty()])
	choices.append(["Cambiar el tipo", func() -> void:
		var opts := []
		for t in Complexes.TYPES.keys():
			if t != type:
				opts.append([Complexes.TYPES[t]["name"], func() -> void:
					cx["type"] = t
					complexes.queue_redraw()
					hud.add_message("%s ahora es %s." % [cx["name"], Complexes.TYPES[t]["name"]])
					if t in Complexes.PENS:
						_offer_fence(cx)])
		hud.open_choices("¿Qué será %s?" % cx["name"], [], opts)])
	choices.append(["Volver a marcarlo (agrandar, achicar o mover)", func() -> void:
		_start_complex()
		_remark = cx["name"]
		hud.show_build_hint("Toca una esquina del nuevo %s" % cx["name"])])
	choices.append(["Cercarlo con empalizada", func() -> void: _offer_fence(cx), not research.has("palisade")])
	choices.append(["Desmontar el interior", func() -> void:
		hud.add_message("Marcaste %d casillas para desmontar en %s." % [_clear_inside(Complexes.inside(r) if type in Complexes.PENS else r, type == "crops"), cx["name"]])])
	choices.append(["Quitarlo", func() -> void:
		hud.confirm("¿Quitar %s? (La cerca y lo construido se quedan.)" % cx["name"], "Quitar", func() -> void: complexes.remove(cx["name"]))])
	hud.open_choices(cx["name"], notes, choices)


## Lines about who lives in a complex or what's in it.
func _complex_contents(cx: Dictionary) -> Array:
	var r: Rect2i = cx["rect"]
	var out := []
	match cx["type"]:
		"primates":
			var counts := {}
			var young := 0
			for m in colony.tamed_monkeys():
				if r.has_point(m.cell):
					if not m.is_adult():
						young += 1
					else:
						var k := "%s %s" % ["Robustos" if m.is_robust() else ("personas" if m.is_human() else "monos"), "♀" if m.sex == Monkey.Sex.FEMALE else "♂"]
						counts[k] = counts.get(k, 0) + 1
			var parts: Array[String] = []
			for k in counts.keys():
				parts.append("%d %s" % [counts[k], k])
			out.append("Adentro: %s%s." % [", ".join(parts) if not parts.is_empty() else "nadie", ", %d crías" % young if young > 0 else ""])
			out.append("Los que mandas a criar van al complejo de primates más cercano a su base.")
		"beasts":
			var counts := {}
			var wild := 0
			var young := 0
			for a in fauna.animals:
				if (a.tamed or a.penned) and r.has_point(a.cell):
					if a.penned:
						wild += 1
					elif a.young:
						young += 1
					else:
						counts[a.species] = counts.get(a.species, 0) + 1
			var parts: Array[String] = []
			for k in counts.keys():
				parts.append("%d %s" % [counts[k], Fauna.SPECIES_PLURAL.get(k, k)])
			if wild > 0:
				parts.append("%d jaguares salvajes" % wild)
			out.append("Adentro: %s%s." % [", ".join(parts) if not parts.is_empty() else "nadie", ", %d crías" % young if young > 0 else ""])
			out.append("Con macho, hembra y fruta (carne los jaguares) crían. Aquí crían 3× más seguido. Con varios complejos se reparten.")
		"crops":
			var lay := Complexes.field_layout(r)
			var sown := 0
			for c: Vector2i in lay["rows"]:
				if world.obj_at(c) == O.BUSH:
					sown += 1
			out.append("Sembrado: %d de %d casillas. Semillas: %d. Sembradores: %d." % [sown, lay["rows"].size(), player.inv.get("seeds", 0), colony.task_count("sow")])
		"wood":
			var trees := 0
			var growing := 0
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					var o := world.obj_at(Vector2i(x, y))
					if o == O.TREE:
						trees += 1
					elif o == O.SAPLING or o == O.STUMP:
						growing += 1
			out.append("Árboles: %d. Creciendo (arbolitos y tocones): %d." % [trees, growing])
		"capture":
			var traps := 0
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					if world.obj_at(Vector2i(x, y)) in [O.TRAP, O.CORRAL, O.CAGE]:
						traps += 1
			out.append("Trampas, corrales y jaulas adentro: %d." % traps)
		"workshop":
			var n := 0
			for m in colony.tamed_monkeys():
				if m.task == "craft" and r.grow(World.WORKSHOP_REACH).has_point(colony.home_of(m)):
					n += 1
			out.append("Artesanos con base aquí: %d." % n)
	return out


func _create_complex(type: String) -> void:
	var c := complexes.add(_pending_rect, type)
	hud.add_message("Marcaste el complejo %s. Deja el dedo presionado sobre él para abrir su menú." % Complexes.describe(c))
	if type in Complexes.PENS:
		_offer_fence(c)
	elif type == "crops":
		var lay := Complexes.field_layout(c["rect"])
		hud.add_message("Pon gente en Sembrar (Trabajos): desmontan el campo y siembran solos %d casillas en hileras rectas, con pasillos para pasar (1 semilla cada una)." % lay["rows"].size())
	elif type in ["workshop", "base"]:
		_offer_clear(c)


## Fields, workshops and bases work better on cleared ground.
func _offer_clear(c: Dictionary) -> void:
	var r: Rect2i = c["rect"]
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if World.CLEARABLE.has(world.obj_at(Vector2i(x, y))) and world.obj_at(Vector2i(x, y)) != O.BUSH:
				n += 1
	if n == 0:
		return
	hud.open_choices("¿Desmontar %s?" % c["name"], [
		"Adentro hay %d casillas con árboles, lianas o tocones." % n,
		"Tus constructores (o tú) los talan y arrancan: te quedas con la madera y la fibra, y el terreno queda limpio.",
	], [
		["Desmontarlo", func() -> void:
			hud.add_message("Marcaste %d casillas para desmontar en %s." % [_clear_inside(r, true), c["name"]])],
		["Dejarlo así", func() -> void: pass],
	])


## Breeding pens are fenced: a palisade around with a gate that opens for
## your own creatures and stays shut for wild animals and enemies.
func _offer_fence(c: Dictionary) -> void:
	var r: Rect2i = c["rect"]
	var f := Complexes.fence(r)
	var walls: Array[Vector2i] = f["walls"]
	var gates: Array[Vector2i] = f["gates"]
	var wood := walls.size() * int(Player.PLAN_SPEC[O.PALISADE]["cost"]["wood"]) + gates.size() * int(Player.PLAN_SPEC[O.GATE]["cost"]["wood"])
	var notes := [
		"Dentro caben %d parejas (%d casillas por pareja). Más grande, más parejas." % [Complexes.pairs_in(r), Complexes.TILES_PER_PAIR],
		"Cercarlo: %d casillas de empalizada y una puerta en cada lado = %d de madera (tienes %d)." % [walls.size(), wood, player.inv.get("wood", 0)],
		"Las puertas se abren solas para ti, tus animales y tu gente; los salvajes y los enemigos no entran. Los que mandes a criar se quedan adentro.",
		"Lo construyen tus Robustos y tu gente con la tarea Construir (o tú: Construir → Seguir construyendo).",
	]
	if not research.has("palisade"):
		notes.append("Primero investiga Foso y empalizada.")
	hud.open_choices("¿Cercar %s?" % c["name"], notes, [
		["Cercarlo con empalizada y 4 puertas", func() -> void: _fence_complex(c, false), not research.has("palisade")],
		["Cercarlo y desmontar todo el interior", func() -> void: _fence_complex(c, true), not research.has("palisade")],
		["Dejarlo sin cerca", func() -> void: pass],
	])


## Plans the fence (felling what's in the way) and, if asked, clears inside.
func _fence_complex(c: Dictionary, clear_inside: bool) -> void:
	var r: Rect2i = c["rect"]
	var f := Complexes.fence(r)
	var walls: Array[Vector2i] = f["walls"]
	var gates: Array[Vector2i] = f["gates"]
	var n := world.add_plans(walls, O.PALISADE, true)
	n += world.add_plans(gates, O.GATE, true)
	var cleared := 0
	if clear_inside:
		cleared = _clear_inside(Complexes.inside(r))
	hud.add_message("Planeaste la cerca de %s: %d casillas%s%s." % [c["name"], n,
		"" if n == walls.size() + gates.size() else " (donde hay rocas o agua no se puede)",
		", y desmontar %d casillas adentro" % cleared if cleared > 0 else ""])
	hud.add_message("Donde hay árboles o lianas, primero los talan y arrancan (te quedas con la madera y la fibra).")


func _clear_inside(r: Rect2i, keep_bushes := false) -> int:
	var cells: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if not (keep_bushes and world.obj_at(Vector2i(x, y)) == O.BUSH):
				cells.append(Vector2i(x, y))
	return world.add_plans(cells, World.PLAN_CLEAR, true)


func _set_speed(s: int) -> void:
	if s > 0:
		_last_speed = s
	clock.speed = s
	hud.set_speed(s)


# --- camera ---------------------------------------------------------------

func _center_camera() -> void:
	camera.position = player.position
	_clamp_camera()


func _pinch_distance() -> float:
	var pts := _touches.values()
	if pts.size() < 2:
		return 0.0
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


func _zoom(factor: float) -> void:
	var z := clampf(camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	camera.zoom = Vector2(z, z)
	_clamp_camera()


func _clamp_camera() -> void:
	var view := get_viewport_rect().size / camera.zoom
	var map := Vector2(world.width, world.height) * TILE
	var p := camera.position
	p.x = map.x * 0.5 if view.x >= map.x else clampf(p.x, view.x * 0.5, map.x - view.x * 0.5)
	p.y = map.y * 0.5 if view.y >= map.y else clampf(p.y, view.y * 0.5, map.y - view.y * 0.5)
	camera.position = p


## An emissary of a great power demands tribute. You decide.
func _open_emissary(pe: Person) -> void:
	if not is_instance_valid(pe) or pe.is_dead():
		return
	var pw := tribes.powers
	var key: String = tribes.villages[pe.village]["people"]
	var dem := pw.demand_of(pe)
	var war := ""
	for w in pw.wars:
		if key in w:
			war = " Están en guerra con %s." % tribes._people_def(w[1] if w[0] == key else w[0])["name"]
	hud.open_choices("Emisario de %s" % tribes._people_def(key)["name"], [
		"«Nuestro pueblo es grande y sus lanzas muchas. Paga tributo y vivirás en paz.»",
		"Pide: %s.%s" % [Items.cost_text(dem), war],
		"Si no respondes en 2 días, lo tomará como un no. Puedes cerrar y volver a tocarlo.",
	], [
		["Pagar (%s)" % Items.cost_text(dem), func() -> void: pw.pay(pe), not pw.can_pay(pe)],
		["Negarse", func() -> void: pw.refuse(pe)],
		["Atacar al emisario", func() -> void: player.command_attack(pe)],
	])
