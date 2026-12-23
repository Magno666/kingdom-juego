class_name Player
extends Node2D
## The castaway. Walks the tile grid, gathers, builds, rests, and has to stay
## fed, watered and rested. Stats run 0..100 where 100 is full.

signal cell_changed(cell: Vector2i)
signal said(text: String)
signal died
signal gained(item: String)
signal burned(c: Vector2i)
signal boarded(kind: String)
signal landed(land: Vector2i)

enum State { IDLE, MOVING, ACTING, RESTING, DEAD }

const TILE := PlaceholderArt.T
const WALK_TILES_PER_MINUTE := 0.7

const THIRST_PER_HOUR := 4.0
const HUNGER_PER_HOUR := 2.5
const ENERGY_PER_HOUR := 3.5
const ENERGY_PER_HOUR_WORKING := 5.0
const RESTING_DRAIN_FACTOR := 0.6
const DAMAGE_PER_HOUR := 6.0
const HEAL_PER_HOUR := 2.0
const TIRED := 15.0

const REST_GROUND := 15.0
const REST_FIRE := 25.0
const REST_SHELTER := 40.0

const DRINK_WATER := 35.0
const FRUIT_FOOD := 20.0
const SALVE_HEAL := 30.0
const MEAT_FOOD := 35.0
const JERKY_FOOD := 30.0
## Which way you last walked (the sprite looks that way).
var _face_left := false
## With at least this much fruit you eat fruit before jerky when hungry.
const AUTO_FRUIT_FIRST := 20
const SEED_CHANCE := 0.5
const ARMOR_FACTOR := 0.7
const BOW_RANGE := 6
const CORRAL_BAIT := 3
## Tiles per game minute on the water.
const BOAT_SPEED := {"raft": 0.6, "canoe": 1.5, "sail": 2.2, "steam": 3.0}
const BOAT_KIND := {TileTypes.Obj.BOAT_RAFT: "raft", TileTypes.Obj.BOAT_CANOE: "canoe",
	TileTypes.Obj.BOAT_SAIL: "sail", TileTypes.Obj.BOAT_STEAM: "steam"}
const BOAT_OBJ := {"raft": TileTypes.Obj.BOAT_RAFT, "canoe": TileTypes.Obj.BOAT_CANOE,
	"sail": TileTypes.Obj.BOAT_SAIL, "steam": TileTypes.Obj.BOAT_STEAM}
const BOAT_NAME := {"raft": "balsa", "canoe": "canoa", "sail": "velero", "steam": "barco de vapor"}
## Only these can go out on the open sea.
const SEAGOING := ["sail", "steam"]
const FLEET_REACH := 6
const RIFLE_RANGE := 11
const RIFLE_BONUS := 0.5
const FLINT_CHOP_FACTOR := 0.5
const FLINT_MINE_FACTOR := 0.7
## Small things you pick up: object -> [item, minutes per action].
const COLLECT := {
	TileTypes.Obj.FLINT: ["flint", 20.0],
	TileTypes.Obj.CLAY: ["clay", 30.0],
	TileTypes.Obj.VINE: ["fiber", 20.0],
	TileTypes.Obj.HERB: ["herbs", 15.0],
	TileTypes.Obj.HIVE: ["honey", 25.0],
	TileTypes.Obj.ORE_COPPER: ["copper_ore", 60.0],
	TileTypes.Obj.ORE_TIN: ["tin_ore", 70.0],
	TileTypes.Obj.OBSIDIAN: ["obsidian", 30.0],
	TileTypes.Obj.COAL: ["coal", 60.0],
	TileTypes.Obj.SULFUR: ["sulfur", 40.0],
	TileTypes.Obj.RESIN_TREE: ["hard_resin", 30.0],
	TileTypes.Obj.QUINA_TREE: ["quina", 30.0],
	TileTypes.Obj.SALT_CRUST: ["salt", 30.0],
	TileTypes.Obj.KAOLIN: ["kaolin", 40.0],
	TileTypes.Obj.ORE_IRON: ["iron_ore", 70.0],
	TileTypes.Obj.LIMESTONE: ["limestone", 40.0],
	TileTypes.Obj.QUARTZ: ["quartz", 40.0],
	TileTypes.Obj.MAGNETITE: ["magnetite", 60.0],
	TileTypes.Obj.SALTPETER: ["saltpeter", 50.0],
}
const ARQUEBUS_RANGE := 8
const ARQUEBUS_BONUS := 0.35
## Deposits that need Mining to dig.
const NEEDS_MINING := [
	TileTypes.Obj.ORE_COPPER, TileTypes.Obj.ORE_TIN, TileTypes.Obj.COAL, TileTypes.Obj.SULFUR, TileTypes.Obj.ORE_IRON,
	TileTypes.Obj.MAGNETITE,
]
## Best equipment you carry wins: [item, value].
const WEAPONS := [["steel_weapons", 0.25, 20], ["iron_weapons", 0.2, 15], ["bronze_weapons", 0.15, 10], ["obsidian_spear", 0.1, 0],
	["bow", 0.08, 5], ["spear", 0.05, 3]]
const ARMORS := [["steel_armor", 0.4], ["iron_armor", 0.5], ["leather_armor", 0.7]]
const WATER_POWER_RANGE := 8
const ORES := [TileTypes.Obj.ORE_COPPER, TileTypes.Obj.ORE_TIN, TileTypes.Obj.ORE_IRON]
const COPPER_CHOP_FACTOR := 0.35
const COPPER_MINE_FACTOR := 0.5
## Crafting stations a recipe can ask to be near.
const NEAR := {"fire": TileTypes.Obj.FIRE, "kiln": TileTypes.Obj.KILN, "furnace": TileTypes.Obj.FURNACE}
const NEAR_NAME := {"fire": "una fogata", "kiln": "una carbonera", "furnace": "un horno de fundición"}

const ACTION_MINUTES := {
	"drink": 10.0, "chop": 40.0, "mine": 50.0, "pick": 15.0, "bait": 10.0, "feed": 15.0,
	"gate": 2.0, "bait_cage": 10.0, "carry_cage": 30.0, "bait_corral": 10.0, "feed_corral": 15.0, "slaughter": 15.0, "visit": 5.0,
	"take_cub": 5.0, "catch_boa": 20.0, "burn": 30.0,
}
## What each planned construction costs and takes (World.PLAN_MOAT = -1).
const PLAN_SPEC := {
	TileTypes.Obj.PALISADE: {"name": "empalizada", "cost": {"wood": 2}, "minutes": 30.0},
	TileTypes.Obj.STONE_WALL: {"name": "muro de piedra", "cost": {"stone": 3}, "minutes": 45.0},
	TileTypes.Obj.GATE: {"name": "puerta", "cost": {"wood": 4}, "minutes": 60.0},
	-1: {"name": "foso", "cost": {}, "minutes": 60.0},
	-2: {"name": "siembra", "cost": {"seeds": 1}, "minutes": 20.0},
	-3: {"name": "camino", "cost": {"stone": 1}, "minutes": 15.0},
	-4: {"name": "árbol", "cost": {}, "minutes": 20.0},
	-5: {"name": "desmonte", "cost": {}, "minutes": 60.0},
	TileTypes.Obj.MORTAR_WALL: {"name": "muralla con mortero", "cost": {"stone": 3, "lime": 1}, "minutes": 60.0},
}
const BUILD_MINUTES := {
	TileTypes.Obj.FIRE: 60.0, TileTypes.Obj.SHELTER: 180.0, TileTypes.Obj.TRAP: 90.0,
	TileTypes.Obj.TOTEM: 180.0, TileTypes.Obj.CORRAL: 120.0,
	TileTypes.Obj.KILN: 180.0, TileTypes.Obj.FURNACE: 240.0,
	TileTypes.Obj.BOAT_RAFT: 120.0, TileTypes.Obj.BOAT_CANOE: 240.0, TileTypes.Obj.WATERWHEEL: 300.0,
	TileTypes.Obj.CANNON: 240.0, TileTypes.Obj.CAGE: 150.0, TileTypes.Obj.WATCHTOWER: 480.0,
	TileTypes.Obj.STEAM_ENGINE: 300.0, TileTypes.Obj.BOAT_SAIL: 480.0, TileTypes.Obj.BOAT_STEAM: 600.0,
}
## Buildings that need a tech first.
const BUILD_TECH := {
	TileTypes.Obj.TOTEM: "cult", TileTypes.Obj.CORRAL: "corrals",
	TileTypes.Obj.KILN: "charcoal", TileTypes.Obj.FURNACE: "copper",
	TileTypes.Obj.BOAT_RAFT: "raft", TileTypes.Obj.BOAT_CANOE: "canoe", TileTypes.Obj.WATERWHEEL: "waterwheel",
	TileTypes.Obj.CANNON: "cannon", TileTypes.Obj.CAGE: "predators", TileTypes.Obj.WATCHTOWER: "palisade",
	TileTypes.Obj.STEAM_ENGINE: "steam_engine", TileTypes.Obj.BOAT_SAIL: "navigation", TileTypes.Obj.BOAT_STEAM: "steamship",
}
const BUILD_COST := {
	TileTypes.Obj.FIRE: {"wood": 5, "stone": 3},
	TileTypes.Obj.SHELTER: {"wood": 15, "stone": 0},
	TileTypes.Obj.TRAP: {"wood": 8, "stone": 0},
	TileTypes.Obj.TOTEM: {"wood": 12, "stone": 0},
	TileTypes.Obj.CORRAL: {"wood": 10, "stone": 0, "rope": 2},
	TileTypes.Obj.KILN: {"clay": 6, "stone": 4},
	TileTypes.Obj.FURNACE: {"clay": 8, "stone": 6},
	TileTypes.Obj.BOAT_RAFT: {"wood": 6, "rope": 2},
	TileTypes.Obj.BOAT_CANOE: {"wood": 10},
	TileTypes.Obj.WATERWHEEL: {"wood": 12, "rope": 2},
	TileTypes.Obj.CANNON: {"bronze": 6, "wood": 4},
	TileTypes.Obj.WATCHTOWER: {"stone": 40, "wood": 20, "rope": 4},
	TileTypes.Obj.CAGE: {"wood": 10, "rope": 3},
	TileTypes.Obj.STEAM_ENGINE: {"iron": 6, "wood": 4, "coal": 2},
	TileTypes.Obj.BOAT_SAIL: {"wood": 20, "rope": 6, "hard_resin": 2},
	TileTypes.Obj.BOAT_STEAM: {"iron": 8, "wood": 10, "coal": 4},
}
const BUILD_NAME := {
	TileTypes.Obj.FIRE: "una fogata", TileTypes.Obj.SHELTER: "un refugio", TileTypes.Obj.TRAP: "una trampa",
	TileTypes.Obj.TOTEM: "el tótem de tu rostro", TileTypes.Obj.CORRAL: "un corral",
	TileTypes.Obj.KILN: "una carbonera", TileTypes.Obj.FURNACE: "un horno de fundición",
	TileTypes.Obj.BOAT_RAFT: "una balsa", TileTypes.Obj.BOAT_CANOE: "una canoa",
	TileTypes.Obj.STEAM_ENGINE: "una máquina de vapor", TileTypes.Obj.BOAT_SAIL: "un velero", TileTypes.Obj.BOAT_STEAM: "un barco de vapor",
	TileTypes.Obj.WATERWHEEL: "una rueda hidráulica", TileTypes.Obj.CANNON: "un cañón",
	TileTypes.Obj.WATCHTOWER: "una torre de vigilancia",
	TileTypes.Obj.CAGE: "una jaula-trampa",
}
const ACTION_LABEL := {
	"drink": "Bebiendo", "chop": "Talando", "mine": "Picando piedra",
	"pick": "Recolectando fruta", "build": "Construyendo",
	"bait": "Poniendo cebo", "feed": "Alimentando monos",
	"collect": "Recolectando", "research": "Investigando", "craft": "Fabricando",
	"throw": "Lanzando", "plan": "Construyendo", "gate": "Moviendo la puerta",
	"bait_cage": "Poniendo carne en la jaula", "carry_cage": "Cargando la jaula", "bait_corral": "Poniendo cebo", "feed_corral": "Alimentando jabalíes", "slaughter": "Sacrificando",
	"take_cub": "Tomando al cachorro", "catch_boa": "Atrapando la boa", "burn": "Quemando",
}

const O := TileTypes.Obj

var world: World
var colony: Colony
var research: Research
var fauna: Fauna
var tribes: Tribes
var cell := Vector2i.ZERO
var state := State.IDLE

var health := 100.0
var hunger := 80.0
var thirst := 60.0
var energy := 90.0
var inv := Items.empty_inventory()

var _path: Array[Vector2i] = []
var _pending := {}
var _action := {}
## Extra times to repeat the current recipe.
var _craft_more := 0
## A bad wound got infected: health drains until salve or medicine.
var infected := false
## What killed you (shown on the game over screen).
var death_cause := ""
## Fever: energy and health drain until it passes or medicine.
var sick := false
## On horseback: much faster on land.
var riding := false
var _horse_fur := Color("7a4a24")

const HORSE_SPEED := 2.2
## Carrying a cage with a jaguar inside: heavy and it fights the bars.
const CARRY_CAGE_SPEED := 0.5
const CAGE_BAIT := 3
## You're carrying a caged jaguar to your beasts pen.
var carrying_cage := false

const INFECTION_CHANCE := 0.3
const INFECTION_BELOW := 50.0
const INFECTION_PER_HOUR := 2.0
const FEVER_ENERGY_PER_HOUR := 1.5
const FEVER_HEALTH_PER_HOUR := 0.3
var _warned := {}
var _tex: Texture2D
var _hunt: Creature = null
## True while working through the construction plans on its own.
var building := false
## "" on land, or "raft" / "canoe" while on the water.
var boat := ""
## Your other boats sailing with you (kinds): more of your army fits.
var fleet: Array = []
var _skip_plans := {}
var _hunt_goal := Vector2i(-1, -1)


func setup(w: World, start: Vector2i) -> void:
	world = w
	cell = start
	position = _center(start)
	_tex = PlaceholderArt.build_player()


func advance(minutes: float) -> void:
	if state == State.DEAD:
		return
	_update_stats(minutes)
	match state:
		State.MOVING:
			_walk(minutes)
			if _hunt != null:
				_update_hunt()
		State.ACTING:
			_act(minutes)
	queue_redraw()


# --- commands -------------------------------------------------------------

func command_tile(target: Vector2i) -> void:
	if state == State.DEAD or not world.in_bounds(target):
		return
	_action = {}
	_pending = {}
	_hunt = null
	building = false
	if boat != "":
		_sail_to(target)
		return
	var kind := _action_for(target)
	if kind == "trap":
		kind = colony.trap_action(target)
		if kind == "":
			return
	if kind == "corral":
		kind = fauna.corral_action(target)
		if kind == "":
			return
	if kind == "cage":
		kind = fauna.cage_action(target)
		if kind == "":
			return
	if kind == "pick" and world.amount_at(target) <= 0:
		said.emit("Ese arbusto todavía no tiene fruta.")
		return
	if kind == "collect" and world.obj_at(target) in ORES and not research.has("mining"):
		research.see("strange_rock")
		said.emit("Una roca extraña que brilla. No sabes qué es ni cómo sacarle nada (investiga Minería).")
		return
	if kind == "collect" and world.obj_at(target) in NEEDS_MINING and not research.has("mining"):
		said.emit("Sin herramientas de minería no puedes sacar nada de ahí (investiga Minería).")
		return
	if kind == "collect" and world.obj_at(target) == O.SALTPETER and not research.has("saltpeter"):
		research.see("saltpeter")
		said.emit("Una costra blanca y salada en la roca... no sabes cómo aprovecharla (Química del salitre).")
		return
	if kind == "collect" and world.amount_at(target) <= 0:
		said.emit("Ahí ya no queda nada. Vuelve a crecer con el tiempo.")
		return
	if kind == "":
		_walk_to(target)
	else:
		_go_act({"type": kind, "target": target})


## Walk to a cage with a jaguar inside and pick it up.
func command_carry_cage(c: Vector2i) -> void:
	if state == State.DEAD:
		return
	if boat != "":
		said.emit("Baja del bote primero.")
		return
	_action = {}
	_pending = {}
	_hunt = null
	building = false
	_go_act({"type": "carry_cage", "target": c})


func command_build(kind: int, target: Vector2i) -> bool:
	if state == State.DEAD:
		return false
	if boat != "":
		said.emit("Baja a tierra para construir.")
		return false
	if kind in World.ON_WATER:
		if not world.can_launch_at(target):
			said.emit("Eso se construye en el agua, junto a la orilla.")
			return false
	elif not world.can_build_at(target):
		said.emit("No puedes construir ahí.")
		return false
	if target == cell:
		said.emit("Elige un lugar junto a ti, no donde estás parado.")
		return false
	if not can_afford(kind):
		said.emit(missing_text(kind))
		return false
	_action = {}
	return _go_act({"type": "build", "target": target, "build": kind})


var _quiet_rest := false


func command_rest(quiet := false) -> void:
	if state == State.DEAD:
		return
	_path.clear()
	_pending = {}
	_action = {}
	position = _center(cell)
	state = State.RESTING
	var rate := _base_rest_rate()
	var in_base := world.in_zone(cell, "base")
	_quiet_rest = quiet
	if quiet:
		return  # Rested on its own: the bar shows it; no message every time.
	if rate == REST_SHELTER:
		said.emit("Descansas en tu refugio%s." % (", dentro de tu base: descansas más rápido" if in_base else ""))
	elif rate == REST_FIRE:
		said.emit("Descansas junto a la fogata%s." % (", dentro de tu base: descansas más rápido" if in_base else ""))
	else:
		said.emit("Descansas en el suelo%s. Una fogata o un refugio te harían descansar mejor." % (" de tu base" if in_base else ""))


## Research costs are paid once when you start; progress is kept if you stop.
## Pay for a tech now and put it in line: your sages (and you, when you sit
## to think) take it when the current one is done.
func queue_research(tech: String) -> bool:
	if state == State.DEAD or not research.is_idea(tech):
		return false
	if not research.paid.has(tech):
		var cost := research.cost(tech)
		if not _has_items(cost):
			said.emit("Para investigar %s necesitas: %s." % [research.tech_name(tech), Items.cost_text(cost)])
			return false
		_pay(cost)
		research.paid[tech] = true
	research.enqueue(tech)
	said.emit("%s queda en la cola de investigación (pagado)." % research.tech_name(tech))
	return true


func command_research(tech: String) -> bool:
	if state == State.DEAD or not research.is_idea(tech):
		return false
	if not research.paid.has(tech):
		var cost := research.cost(tech)
		if not _has_items(cost):
			said.emit("Para investigar %s necesitas: %s." % [research.tech_name(tech), Items.cost_text(cost)])
			return false
		_pay(cost)
		research.paid[tech] = true
	# The one you were on goes back to the front of the line.
	if research.current != "" and research.current != tech and research.paid.has(research.current):
		research.queue.push_front(research.current)
	research.queue.erase(tech)
	research.current = tech
	_path.clear()
	_pending = {}
	position = _center(cell)
	_action = {"type": "research", "tech": tech, "target": cell}
	state = State.ACTING
	said.emit("Te sientas a pensar en %s." % research.tech_name(tech))
	return true


## How many times you could make a recipe with what you have.
func craftable(recipe: String) -> int:
	var r: Dictionary = research.recipes[recipe]
	var n := 1 << 30
	for item in r["needs"].keys():
		n = mini(n, inv.get(item, 0) / maxi(1, r["needs"][item]))
	return 0 if n == 1 << 30 else n


func command_craft(recipe: String, count: int = 1) -> bool:
	if state == State.DEAD or not research.available_recipes().has(recipe):
		return false
	_craft_more = maxi(0, count - 1)
	var r: Dictionary = research.recipes[recipe]
	if not _has_items(r["needs"]):
		said.emit("Para %s necesitas: %s." % [r["name"].to_lower(), Items.cost_text(r["needs"])])
		return false
	var near: String = r.get("near", "fire" if r["near_fire"] else "")
	if near != "" and not world.near(cell, NEAR[near], 2):
		said.emit("Necesitas estar junto a %s para hacer %s." % [NEAR_NAME[near], r["name"].to_lower()])
		return false
	var powered := world.powered(cell, WATER_POWER_RANGE)
	if r.get("water_power", false) and not powered:
		said.emit("Para %s el horno necesita los fuelles de una rueda hidráulica cerca (a %d casillas)." % [r["name"].to_lower(), WATER_POWER_RANGE])
		return false
	var mins := float(r["minutes"])
	if near == "furnace" and powered:
		mins *= 0.5
	mins /= world.zone_factor(cell, "workshop")
	# Machines: a steam engine nearby doubles the pace; electric light, 1.5×.
	if world.near(cell, O.STEAM_ENGINE, WATER_POWER_RANGE):
		mins *= 0.5
	if research.has("electricity"):
		mins /= 1.5
	_path.clear()
	_pending = {}
	position = _center(cell)
	_action = {"type": "craft", "recipe": recipe, "target": cell, "total": mins, "remaining": mins}
	state = State.ACTING
	return true


## Very thirsty or hungry and carrying water or food: you drink or eat it
## yourself (anybody would), so a long job doesn't kill you.
const AUTO_EAT_AT := 15.0


const AUTO_REST_AT := 20.0


## Worn out and doing nothing: you sit down to rest by yourself (not in a
## boat, not with a beast or warriors close). You get up rested.
func _auto_rest() -> void:
	if state != State.IDLE or energy >= AUTO_REST_AT or boat != "" or not _path.is_empty():
		return
	if fauna != null and fauna.predator_near(cell, 8) != null:
		return
	if tribes != null:
		for pe in tribes.raiders():
			if pe.distance_to_cell(cell) <= 12:
				return
	command_rest(true)


func _auto_drink_eat() -> void:
	if state == State.DEAD:
		return
	if thirst < AUTO_EAT_AT and boat == "" and inv.get("pot_full", 0) > 0:
		inv["pot_full"] -= 1
		inv["pot_empty"] = inv.get("pot_empty", 0) + 1
		thirst = minf(100.0, thirst + DRINK_WATER)
		said.emit("Con mucha sed, bebes de una vasija (te quedan %d llenas)." % inv["pot_full"])
	if hunger < AUTO_EAT_AT:
		# Plenty of fruit: eat that and keep the jerky (it feeds your villages).
		if inv.get("jerky", 0) > 0 and inv.get("fruit", 0) < AUTO_FRUIT_FIRST:
			inv["jerky"] -= 1
			hunger = minf(100.0, hunger + JERKY_FOOD)
			said.emit("Con mucha hambre, comes carne seca.")
		elif inv.get("fruit", 0) > 0:
			var n := 0
			while hunger < 60.0 and inv["fruit"] > 0 and n < 10:
				inv["fruit"] -= 1
				hunger = minf(100.0, hunger + FRUIT_FOOD)
				n += 1
			said.emit("Con mucha hambre, comes %d de fruta." % n)


func drink_pot() -> void:
	if state == State.DEAD:
		return
	if boat != "":
		thirst = minf(100.0, thirst + DRINK_WATER)
		said.emit("Bebes del río con las manos.")
		return
	if inv["pot_full"] <= 0:
		said.emit("No traes agua. Llena tus vasijas en el río.")
		return
	if thirst >= 98.0:
		said.emit("No tienes sed.")
		return
	inv["pot_full"] -= 1
	inv["pot_empty"] += 1
	thirst = minf(100.0, thirst + DRINK_WATER)


## Walk to an anthill or termite mound and burn it (2 wood).
func command_burn(c: Vector2i) -> bool:
	if state == State.DEAD:
		return false
	if inv.get("wood", 0) < 2:
		said.emit("Necesitas 2 de madera para quemarlo.")
		return false
	_action = {}
	return _go_act({"type": "burn", "target": c})


## Medicine cures an infected wound (and fever, see Plagues).
func use_medicine() -> bool:
	if inv.get("medicine", 0) <= 0 or not infected:
		return false
	inv["medicine"] -= 1
	infected = false
	said.emit("La medicina limpia la herida.")
	return true


func use_salve() -> void:
	if state == State.DEAD:
		return
	if inv["salve"] <= 0:
		said.emit("No tienes ungüento.")
		return
	if health >= 99.0:
		said.emit("No estás herido.")
		return
	inv["salve"] -= 1
	health = minf(100.0, health + SALVE_HEAL)
	if infected:
		infected = false
		said.emit("El ungüento limpia la herida.")


func save_state() -> Dictionary:
	var keep := state == State.ACTING or state == State.RESTING
	return {
		"cell": cell, "health": health, "hunger": hunger, "thirst": thirst, "energy": energy,
		"inv": inv, "state": state if keep else State.IDLE, "action": _action if state == State.ACTING else {},
		"boat": boat, "fleet": fleet, "infected": infected, "sick": sick, "riding": riding, "carrying_cage": carrying_cage,
	}


func load_state(d: Dictionary) -> void:
	cell = d["cell"]
	position = _center(cell)
	health = d["health"]
	hunger = d["hunger"]
	thirst = d["thirst"]
	energy = d["energy"]
	var saved: Dictionary = d["inv"]
	for k in saved.keys():
		# Older saves could hold 91.0 instead of 91.
		inv[k] = int(saved[k])
	state = d["state"]
	_action = d["action"]
	boat = d.get("boat", "")
	fleet = d.get("fleet", [])
	infected = d.get("infected", false)
	sick = d.get("sick", false)
	riding = d.get("riding", false)
	carrying_cage = d.get("carrying_cage", false)
	if state == State.ACTING and _action.is_empty():
		state = State.IDLE


func eat() -> void:
	if state == State.DEAD:
		return
	if hunger >= 98.0:
		said.emit("No tienes hambre.")
		return
	var by_fire := world.near(cell, O.FIRE, 2)
	if inv["meat"] > 0 and by_fire:
		inv["meat"] -= 1
		hunger = minf(100.0, hunger + MEAT_FOOD)
		said.emit("Asas la carne en la fogata y comes.")
		return
	if inv["jerky"] > 0:
		inv["jerky"] -= 1
		hunger = minf(100.0, hunger + JERKY_FOOD)
		return
	if inv["fruit"] > 0:
		inv["fruit"] -= 1
		hunger = minf(100.0, hunger + FRUIT_FOOD)
		return
	if inv["meat"] > 0:
		said.emit("Necesitas una fogata cerca para asar la carne.")
		return
	said.emit("No tienes comida. Busca arbustos con fruta roja.")


## Finishes one planned tile using your stock (you or your Robustos).
func apply_plan(c: Vector2i) -> bool:
	if world.needs_clearing(c):
		# Fell and uproot first; what it gives goes to your stock.
		var got := world.clear_for_plan(c)
		for k in got.keys():
			add_item(k, got[k])
		return true
	if world.plans.has(c) and world.plans[c] == World.PLAN_CLEAR:
		world.remove_plan(c)
		return true
	if not plan_workable(c):
		return false
	var kind: int = world.plans[c]
	var cost: Dictionary = plan_spec(kind)["cost"]
	if not _has_items(cost):
		return false
	_pay(cost)
	if kind == World.PLAN_MOAT:
		world.dig_moat(c)
		world.remove_plan(c)
	elif kind == World.PLAN_PLANT:
		world.plant(c)
	elif kind == World.PLAN_TREE:
		world.plant_tree(c)
	elif kind == World.PLAN_ROAD:
		world.set_ground(c, TileTypes.Ground.ROAD)
		world.remove_plan(c)
	else:
		world.set_obj(c, kind)
	return true


func can_pay(cost: Dictionary) -> bool:
	return _has_items(cost)


## A planned tile can be worked: buildable, or with something to clear first.
func plan_workable(c: Vector2i) -> bool:
	if world.plans.has(c) and world.plans[c] in World.ON_WATER:
		return world.can_launch_at(c)
	return world.plans.has(c) and (world.needs_clearing(c) or world.can_build_at(c))


## Cost, time and name of a plan kind: walls and works, or a building
## (fire, shelter, kiln, waterwheel...) left as a plan for your builders.
static func plan_spec(kind: int) -> Dictionary:
	if PLAN_SPEC.has(kind):
		return PLAN_SPEC[kind]
	return {"name": BUILD_NAME[kind], "cost": BUILD_COST[kind], "minutes": BUILD_MINUTES[kind]}


## What a planned tile costs right now (clearing is free: it gives).
func plan_cost(c: Vector2i) -> Dictionary:
	return {} if world.needs_clearing(c) else plan_spec(world.plans[c])["cost"]


func plan_minutes(c: Vector2i) -> float:
	return World.CLEAR_MINUTES if world.needs_clearing(c) else float(plan_spec(world.plans[c])["minutes"])


## Works through the construction plans, nearest first, until done or
## out of materials.
func start_plans() -> void:
	if state == State.DEAD:
		return
	building = true
	_skip_plans = {}
	_next_plan()


func _next_plan() -> void:
	if world.plans.is_empty():
		if building:
			said.emit("Terminaste lo que planeaste.")
		building = false
		state = State.IDLE
		return
	var order: Array = world.plans.keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(cell) < b.distance_squared_to(cell))
	var missing := {}
	for c in order:
		if _skip_plans.has(c):
			continue
		var kind: int = world.plans[c]
		var cost: Dictionary = plan_cost(c)
		if not _has_items(cost):
			missing[plan_spec(kind)["name"]] = Items.cost_text(cost)
			continue
		if _go_act({"type": "plan", "target": c}):
			return
		_skip_plans[c] = true
	building = false
	state = State.IDLE
	if not missing.is_empty():
		var parts: Array[String] = []
		for k in missing.keys():
			parts.append("%s (%s por casilla)" % [k, missing[k]])
		said.emit("Te falta material para seguir: " + ", ".join(parts) + ".")
	elif not world.plans.is_empty():
		said.emit("No puedes llegar a lo que falta construir.")


## Hunting: walk toward the animal and throw the spear when in range.
func command_hunt(a: Animal) -> void:
	if state == State.DEAD or a == null:
		return
	if boat != "":
		said.emit("Baja a tierra para eso.")
		return
	if a.tamed or a.state == Animal.State.CAPTIVE:
		if not research.has("flint_tools"):
			said.emit("Necesitas un cuchillo de pedernal para sacrificar animales.")
			return
		_action = {}
		_pending = {}
		_hunt = null
		building = false
		_go_act({"type": "slaughter", "target": a.cell, "animal": a})
		return
	if research == null or not research.has("spear"):
		said.emit("Necesitas una lanza para cazar. Investiga Lanza.")
		return
	_action = {}
	_pending = {}
	_path.clear()
	_hunt = a
	_hunt_goal = Vector2i(-1, -1)
	state = State.MOVING
	_update_hunt()


## Walk next to an animal and do something with it (take a cub, catch a boa).
func command_animal(kind: String, a: Animal) -> void:
	if state == State.DEAD or a == null:
		return
	_action = {}
	_pending = {}
	_hunt = null
	building = false
	_go_act({"type": kind, "target": a.cell, "animal": a})


## Attack a person (raider or scout) with your spear or bow.
func command_attack(pe: Person) -> void:
	if state == State.DEAD or pe == null:
		return
	if research == null or not research.has("spear"):
		said.emit("Necesitas una lanza para defenderte. Investiga Lanza.")
		return
	_action = {}
	_pending = {}
	_path.clear()
	building = false
	_hunt = pe
	_hunt_goal = Vector2i(-1, -1)
	state = State.MOVING
	_update_hunt()


func hurt(amount: float, text: String) -> void:
	if state == State.DEAD:
		return
	amount *= armor_factor()
	health -= amount
	said.emit(text)
	if not infected and health < INFECTION_BELOW and amount >= 8.0 and randf() < INFECTION_CHANCE:
		infected = true
		said.emit("La herida se ve fea y caliente: se infectó. Cúrala con ungüento o medicina.")
	if state == State.RESTING:
		state = State.IDLE
	if health <= 0.0:
		health = 0.0
		state = State.DEAD
		_path.clear()
		death_cause = text
		died.emit()


func add_item(item: String, n: int) -> void:
	_gain(item, n)


## Raw meat rots: half of it is lost every day.
func spoil_meat() -> int:
	var lost := ceili(inv["meat"] / 2.0)
	inv["meat"] -= lost
	return lost


func _update_hunt() -> void:
	if not is_instance_valid(_hunt) or _hunt.is_dead():
		_hunt = null
		_path.clear()
		state = State.IDLE
		return
	if _hunt.distance_to_cell(cell) <= hunt_range():
		_path.clear()
		position = _center(cell)
		_action = {"type": "throw", "target": _hunt.cell, "total": 2.0, "remaining": 2.0}
		state = State.ACTING
		return
	if _path.is_empty() or Vector2(_hunt_goal).distance_to(Vector2(_hunt.cell)) > 1.5:
		_hunt_goal = _hunt.cell
		var goals: Array[Vector2i] = [_hunt.cell]
		goals.append_array(world.neighbors8(_hunt.cell))
		for g in goals:
			if world.is_walkable(g):
				var p := world.find_path(cell, g)
				if not p.is_empty():
					p.remove_at(0)
					_path = p
					return
		said.emit("No puedes alcanzarlo por ahí.")
		_hunt = null
		state = State.IDLE


func can_afford(kind: int) -> bool:
	return _has_items(BUILD_COST[kind])


func missing_text(kind: int) -> String:
	var cost: Dictionary = BUILD_COST[kind]
	var parts: Array[String] = []
	for k in cost.keys():
		if inv.get(k, 0) < cost[k]:
			parts.append("%d de %s" % [cost[k] - inv.get(k, 0), Items.label(k).to_lower()])
	return "Para %s te falta: %s." % [BUILD_NAME[kind], ", ".join(parts)]


## Aim bonus of the best weapon you carry.
func weapon_bonus() -> float:
	for w in WEAPONS:
		if inv.get(w[0], 0) > 0:
			return w[1]
	return 0.0


func weapon_intimidation() -> int:
	for w in WEAPONS:
		if inv.get(w[0], 0) > 0:
			return w[2]
	return 0


## How much of a hit gets through your best armor.
func armor_factor() -> float:
	for a in ARMORS:
		if inv.get(a[0], 0) > 0:
			return a[1]
	return 1.0


## A deposit you (and your miners) know how to dig.
func can_extract(o: int) -> bool:
	if o == O.ROCK:
		return true
	if not COLLECT.has(o) or not (o in World.DEPLETES):
		return false
	if o in NEEDS_MINING and not research.has("mining"):
		return false
	if o == O.SALTPETER and not research.has("saltpeter"):
		return false
	return true


func hunt_range() -> int:
	if has_gun():
		return RIFLE_RANGE if inv.get("rifle", 0) > 0 else ARQUEBUS_RANGE
	return BOW_RANGE if research != null and research.has("bow") else Fauna.SPEAR_RANGE


## An arquebus with powder to shoot.
func has_gun() -> bool:
	return (inv.get("arquebus", 0) > 0 or inv.get("rifle", 0) > 0) and inv.get("gunpowder", 0) > 0


## Aim bonus for one shot; firing the arquebus spends powder.
func shot_bonus() -> float:
	if has_gun():
		inv["gunpowder"] -= 1
		return RIFLE_BONUS if inv.get("rifle", 0) > 0 else ARQUEBUS_BONUS
	return weapon_bonus()


func status_text() -> String:
	match state:
		State.MOVING:
			return "A caballo" if riding else "Caminando"
		State.ACTING:
			if _action.get("type", "") == "research":
				var t: String = _action["tech"]
				return "Investigando %s (%d%%)" % [research.tech_name(t), int(research.fraction(t) * 100)]
			return ACTION_LABEL.get(_action.get("type", ""), "Trabajando")
		State.RESTING:
			return "Descansando"
		State.DEAD:
			return "Muerto"
	return "Sin hacer nada"


# --- movement -------------------------------------------------------------

func _action_for(target: Vector2i) -> String:
	match world.obj_at(target):
		O.TREE:
			return "chop"
		O.ROCK:
			return "mine"
		O.BUSH:
			return "pick"
		O.FIRE, O.SHELTER:
			return "rest"
		O.TRAP:
			return "trap"
		O.FLINT, O.CLAY, O.VINE, O.HERB:
			return "collect"
		O.GATE:
			return "gate"
		O.CORRAL:
			return "corral"
		O.CAGE:
			return "cage"
		O.HIVE, O.ORE_COPPER, O.ORE_TIN, O.OBSIDIAN, O.COAL, O.SULFUR, O.RESIN_TREE, O.SALT_CRUST, O.KAOLIN, O.QUINA_TREE:
			return "collect"
		O.HUT:
			return "visit"
		O.TOTEM:
			return "totem"
		O.QUARTZ, O.MAGNETITE, O.SALTPETER:
			return "collect"
		O.BOAT_RAFT, O.BOAT_CANOE, O.BOAT_SAIL, O.BOAT_STEAM:
			return "embark"
	if world.ground_at(target) == TileTypes.Ground.WATER:
		return "drink"
	return ""


func _walk_to(target: Vector2i) -> void:
	if not world.is_walkable(target):
		said.emit("No puedes caminar ahí.")
		return
	var p := world.find_path(cell, target)
	if p.is_empty():
		said.emit("No encuentras camino hasta ahí.")
		return
	p.remove_at(0)
	_path = p
	state = State.MOVING if not _path.is_empty() else State.IDLE


## Walks to the best tile next to the target, then starts the action.
func _go_act(a: Dictionary) -> bool:
	var target: Vector2i = a["target"]
	if _adjacent(cell, target):
		_path.clear()
		position = _center(cell)
		_start_action(a)
		return true
	var best: Array[Vector2i] = []
	for n in world.neighbors8(target):
		if not world.is_walkable(n):
			continue
		var p := world.find_path(cell, n)
		if not p.is_empty() and (best.is_empty() or p.size() < best.size()):
			best = p
	if best.is_empty():
		said.emit("No encuentras cómo llegar ahí.")
		state = State.IDLE
		return false
	best.remove_at(0)
	_path = best
	_pending = a
	state = State.MOVING
	return true


## On the water: sail to water, or to the shore next to land and step off.
func _sail_to(target: Vector2i) -> void:
	if world.is_navigable(target):
		var p := world.find_water_path(cell, target)
		if p.is_empty():
			said.emit("No hay agua que lleve hasta ahí.")
			return
		var why := _sea_blocked(p)
		if why != "":
			said.emit(why)
			return
		p.remove_at(0)
		_path = p
		_pending = {}
		state = State.MOVING if not _path.is_empty() else State.IDLE
		return
	# Land: find the water tile next to it that we can reach, then go ashore.
	var best: Array[Vector2i] = []
	var shore := Vector2i(-1, -1)
	var land := target
	if not world.is_walkable(land):
		for n in world.neighbors8(target):
			if world.is_walkable(n):
				land = n
				break
	# Right by the shore you tapped: just step off, wherever the boat is.
	if world.is_walkable(land) and maxi(absi(land.x - cell.x), absi(land.y - cell.y)) <= 1:
		_path.clear()
		_disembark(land)
		return
	for n in world.neighbors8(land):
		if not world.is_navigable(n):
			continue
		var p := world.find_water_path(cell, n)
		if not p.is_empty() and (best.is_empty() or p.size() < best.size()):
			best = p
			shore = n
	if best.is_empty() or not world.is_walkable(land):
		said.emit("No puedes desembarcar ahí: busca una orilla junto al agua.")
		return
	var why2 := _sea_blocked(best)
	if why2 != "":
		said.emit(why2)
		return
	best.remove_at(0)
	_path = best
	_pending = {"type": "land", "target": land}
	state = State.MOVING if not _path.is_empty() else State.IDLE
	if _path.is_empty():
		_disembark(land)


func _by_the_coast(c: Vector2i) -> bool:
	for n in world.neighbors8(c):
		if world.is_walkable(n):
			return true
	return false


## The open sea: only a seagoing ship, and with a compass.
func _sea_blocked(p: Array[Vector2i]) -> String:
	for k in p.size():
		var c: Vector2i = p[k]
		# Where you already are, and the water hugging the coast, are fine for
		# any boat: only the open sea needs a ship.
		if k == 0 or _by_the_coast(c):
			continue
		if world.region_at(c) == WorldGen.R.SEA:
			if not (boat in SEAGOING):
				return "Mar abierto: las olas hunden balsas y canoas. Necesitas un velero (Navegación de altura)."
			if inv.get("compass", 0) <= 0:
				return "Mar abierto: sin brújula te perderías. No te atreves."
			return ""
	return ""


func _disembark(land: Vector2i) -> void:
	world.set_obj(cell, BOAT_OBJ[boat])
	# The rest of your fleet anchors next to it.
	var left: Array = []
	for k in fleet:
		var spot := Vector2i(-1, -1)
		for r in range(1, 4):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var c := cell + Vector2i(dx, dy)
					if spot.x < 0 and world.in_bounds(c) and world.can_launch_at(c):
						spot = c
		if spot.x >= 0:
			world.set_obj(spot, BOAT_OBJ[k])
		else:
			left.append(k)
	var n := fleet.size() - left.size()
	fleet = left
	said.emit("Bajas a tierra. Tu %s queda en la orilla%s." % [BOAT_NAME[boat], " con %d barco(s) más de tu flota" % n if n > 0 else ""])
	boat = ""
	cell = land
	position = _center(cell)
	state = State.IDLE
	cell_changed.emit(cell)
	landed.emit(land)


func _walk(minutes: float) -> void:
	var speed := WALK_TILES_PER_MINUTE * (0.5 if energy < TIRED else 1.0)
	if boat != "":
		speed = BOAT_SPEED[boat]
	else:
		if riding:
			speed = WALK_TILES_PER_MINUTE * HORSE_SPEED
		if carrying_cage:
			speed *= CARRY_CAGE_SPEED
		if world.ground_at(cell) == TileTypes.Ground.ROAD:
			speed *= World.ROAD_SPEED
	var budget := speed * minutes * TILE
	while budget > 0.0 and not _path.is_empty():
		var to := _center(_path[0]) - position
		if absf(to.x) > 0.5:
			_face_left = to.x < 0.0
		var dist := to.length()
		if dist <= budget:
			position = _center(_path[0])
			budget -= dist
			cell = _path.pop_front()
			cell_changed.emit(cell)
		else:
			position += to / dist * budget
			budget = 0.0
	if _path.is_empty() and _hunt == null:
		if _pending.is_empty():
			state = State.IDLE
		elif _pending.get("type", "") == "land":
			var land: Vector2i = _pending["target"]
			_pending = {}
			_disembark(land)
		else:
			var a := _pending
			_pending = {}
			_start_action(a)


# --- actions --------------------------------------------------------------

func _start_action(a: Dictionary) -> void:
	var target: Vector2i = a["target"]
	var type: String = a["type"]
	state = State.IDLE
	match type:
		"rest":
			command_rest()
			return
		"chop":
			if world.obj_at(target) != O.TREE:
				return
		"mine":
			if world.obj_at(target) != O.ROCK:
				return
		"pick":
			if world.obj_at(target) != O.BUSH or world.amount_at(target) <= 0:
				return
		"bait", "feed":
			if world.obj_at(target) != O.TRAP:
				return
		"collect":
			if not COLLECT.has(world.obj_at(target)) or world.amount_at(target) <= 0:
				return
		"gate":
			if world.obj_at(target) != O.GATE:
				return
		"bait_corral", "feed_corral":
			if world.obj_at(target) != O.CORRAL:
				return
		"bait_cage", "carry_cage":
			if world.obj_at(target) != O.CAGE:
				return
			if type == "carry_cage" and (carrying_cage or fauna.caged_at(target) == null):
				return
		"slaughter":
			var an = a.get("animal")
			if an == null or not is_instance_valid(an) or an.state == Animal.State.DEAD:
				return
		"visit":
			if world.obj_at(target) != O.HUT:
				return
		"burn":
			if world.obj_at(target) != O.ANTHILL and world.obj_at(target) != O.TERMITE_MOUND:
				return
		"totem":
			if world.obj_at(target) != O.TOTEM:
				return
			tribes.totem_opened.emit(target)
			return
		"embark":
			if not BOAT_KIND.has(world.obj_at(target)):
				return
			if riding:
				said.emit("Bájate del caballo para subir al bote.")
				return
			if carrying_cage:
				said.emit("Con la jaula a cuestas no cabes en el bote.")
				return
			boat = BOAT_KIND[world.obj_at(target)]
			world.set_obj(target, O.NONE)
			# Your other boats tied up nearby take the rest of your army, the
			# biggest first (sailing ships, then down), only as many as needed.
			# To the open sea only ships go, so rafts and canoes join a raft or
			# canoe, and ships join a ship.
			var need := 0
			if colony != null:
				need = colony.followers().filter(func(m: Monkey) -> bool: return m.distance_to_cell(cell) <= Colony.BOARD_RANGE).size()
			var seats: int = Colony.BOAT_SEATS.get(boat, 0)
			var spare: Array = []
			for dy in range(-FLEET_REACH, FLEET_REACH + 1):
				for dx in range(-FLEET_REACH, FLEET_REACH + 1):
					var bc := target + Vector2i(dx, dy)
					if world.in_bounds(bc) and bc != target and BOAT_KIND.has(world.obj_at(bc)):
						var k: String = BOAT_KIND[world.obj_at(bc)]
						if (boat in SEAGOING) == (k in SEAGOING):
							spare.append([bc, k])
			spare.sort_custom(func(a: Array, b: Array) -> bool: return Colony.BOAT_SEATS[a[1]] > Colony.BOAT_SEATS[b[1]])
			for sb in spare:
				if seats >= need:
					break
				fleet.append(sb[1])
				world.set_obj(sb[0], O.NONE)
				seats += int(Colony.BOAT_SEATS[sb[1]])
			cell = target
			position = _center(cell)
			state = State.IDLE
			cell_changed.emit(cell)
			said.emit("Te subes a tu %s%s. Toca el agua para navegar; toca la orilla para bajar." % [BOAT_NAME[boat], " y %d barco(s) más navegan contigo" % fleet.size() if not fleet.is_empty() else ""])
			boarded.emit(boat)
			return
		"take_cub", "catch_boa":
			var an2 = a.get("animal")
			if an2 == null or not is_instance_valid(an2) or an2.is_dead():
				return
		"plan":
			if not plan_workable(target) or target == cell:
				if building:
					_skip_plans[target] = true
					_next_plan()
				return
			if not _has_items(plan_cost(target)):
				if building:
					_next_plan()
				return
		"build":
			var placeable: bool = world.can_launch_at(target) if a["build"] in World.ON_WATER else world.can_build_at(target)
			if not placeable or target == cell:
				said.emit("Ya no se puede construir ahí.")
				return
			if not can_afford(a["build"]):
				said.emit(missing_text(a["build"]))
				return
	var total: float
	if type == "build":
		total = BUILD_MINUTES[a["build"]]
	elif type == "plan":
		total = plan_minutes(target)
	elif type == "collect":
		total = COLLECT[world.obj_at(target)][1]
	else:
		total = ACTION_MINUTES[type]
	if inv.get("iron_tools", 0) > 0:
		if type == "chop":
			total *= 0.25
		elif type == "mine" or (type == "collect" and world.obj_at(target) in ORES):
			total *= 0.35
	elif inv.get("copper_tools", 0) > 0:
		if type == "chop":
			total *= COPPER_CHOP_FACTOR
		elif type == "mine" or (type == "collect" and world.obj_at(target) in ORES):
			total *= COPPER_MINE_FACTOR
	elif research != null and research.has("flint_tools"):
		if type == "chop":
			total *= FLINT_CHOP_FACTOR
		elif type == "mine":
			total *= FLINT_MINE_FACTOR
	if research != null and research.has("dynamite") and (type == "mine" or (type == "collect" and world.obj_at(target) in World.DEPLETES)):
		total *= 0.5
	_action = a.duplicate()
	_action["total"] = total
	_action["remaining"] = total
	state = State.ACTING


func _act(minutes: float) -> void:
	if _action.is_empty():
		# A tap cancelled what you were doing without starting anything new.
		state = State.IDLE
		return
	var work := minutes * (0.6 if energy < TIRED else 1.0)
	if _action["type"] == "research":
		var tech: String = _action["tech"]
		if research.add_progress(tech, work):
			_action = {}
			state = State.IDLE
			# Keep thinking about the next one in the queue.
			if research.current != "" and research.paid.has(research.current):
				command_research(research.current)
		return
	_action["remaining"] -= work
	if _action["remaining"] <= 0.0:
		_finish_action()


func _finish_action() -> void:
	var a := _action
	_action = {}
	state = State.IDLE
	var target: Vector2i = a["target"]
	match a["type"]:
		"drink":
			thirst = minf(100.0, thirst + DRINK_WATER)
			if thirst < 99.0:
				_start_action(a)
			else:
				said.emit("Bebes hasta saciarte.")
				if inv["pot_empty"] > 0:
					var n: int = inv["pot_empty"]
					said.emit("Llenas tu vasija de agua." if n == 1 else "Llenas %d vasijas de agua." % n)
					inv["pot_full"] += inv["pot_empty"]
					inv["pot_empty"] = 0
		"chop":
			_gain("wood", world.take(target))
			if world.obj_at(target) == O.TREE:
				_start_action(a)
			else:
				said.emit("El árbol cae. Tienes %d de madera." % inv["wood"])
		"mine":
			_gain("stone", world.take(target))
			if world.obj_at(target) == O.ROCK:
				_start_action(a)
			else:
				said.emit("La roca se agotó. Tienes %d de piedra." % inv["stone"])
		"pick":
			var got := world.take(target)
			_gain("fruit", got)
			if randf() < SEED_CHANCE:
				_gain("seeds", 1)
				said.emit("Recolectas %d frutas y guardas una semilla." % got)
			else:
				said.emit("Recolectas %d frutas." % got)
		"collect":
			var o := world.obj_at(target)
			if o == O.HIVE:
				_take_honey(target)
				return
			var item: String = COLLECT[o][0]
			_gain(item, world.take(target))
			if o in World.DEPLETES and world.obj_at(target) == o:
				_start_action(a)
			else:
				said.emit("Tienes %d de %s." % [inv[item], Items.label(item).to_lower()])
		"burn":
			if inv.get("wood", 0) >= 2:
				inv["wood"] -= 2
				world.set_obj(target, O.NONE)
				said.emit("Le prendes fuego: arde y no queda nada.")
				burned.emit(target)
		"craft":
			var r: Dictionary = research.recipes[a["recipe"]]
			if not _has_items(r["needs"]):
				said.emit("Te faltó material para terminar.")
				return
			_pay(r["needs"])
			for k in r["gives"].keys():
				_gain(k, r["gives"][k])
			if _craft_more > 0 and _has_items(r["needs"]):
				var left := _craft_more
				command_craft(a["recipe"], left)
				return
			_craft_more = 0
			said.emit("Hiciste: %s. Tienes %s." % [r["name"].to_lower(), ", ".join(r["gives"].keys().map(
				func(k: String) -> String: return "%d %s" % [inv.get(k, 0), Items.label(k).to_lower()]))])
		"bait":
			colony.bait_trap(target)
		"feed":
			colony.feed_trap(target)
		"bait_corral":
			if inv["fruit"] < CORRAL_BAIT:
				said.emit("Necesitas %d frutas para el cebo del corral." % CORRAL_BAIT)
				return
			inv["fruit"] -= CORRAL_BAIT
			world.set_amount(target, CORRAL_BAIT)
			said.emit("Dejas fruta en el corral. Aléjate: los jabalíes no se acercan si estás cerca.")
		"feed_corral":
			fauna.feed_corral(target)
		"bait_cage":
			if inv.get("meat", 0) < CAGE_BAIT:
				said.emit("Necesitas %d de carne para el cebo de la jaula." % CAGE_BAIT)
				return
			inv["meat"] -= CAGE_BAIT
			world.set_amount(target, CAGE_BAIT)
			said.emit("Dejas carne en la jaula. Aléjate: un jaguar que la huela vendrá de noche si no te ve cerca.")
		"carry_cage":
			fauna.carry_cage(target)
		"slaughter":
			var an = a.get("animal")
			if an != null and is_instance_valid(an) and an.state != Animal.State.DEAD:
				fauna.slaughter(an)
		"visit":
			var v := tribes.village_at(target)
			if v >= 0:
				tribes.village_opened.emit(v)
		"take_cub", "catch_boa":
			var an3 = a.get("animal")
			if an3 != null and is_instance_valid(an3) and not an3.is_dead() and (an3 as Animal).distance_to_cell(cell) <= 1:
				if a["type"] == "take_cub":
					fauna.take_cub(an3)
				else:
					fauna.catch_boa(an3)
			else:
				said.emit("Se movió: vuelve a intentarlo.")
		"gate":
			var open: bool = not world.gate_open.get(target, true)
			world.set_gate(target, open)
			said.emit("Abres la puerta." if open else "Cierras la puerta. Ningún animal pasa.")
		"plan":
			apply_plan(target)
			if building:
				_next_plan()
		"throw":
			var quarry := _hunt
			_hunt = null
			if is_instance_valid(quarry) and quarry.distance_to_cell(cell) <= hunt_range() + 1:
				if quarry is Person:
					tribes.strike(quarry as Person)
				else:
					fauna.spear_throw(quarry as Animal)
			else:
				said.emit("Se te escapó.")
		"build":
			var kind: int = a["build"]
			var placeable2: bool = world.can_launch_at(target) if kind in World.ON_WATER else world.can_build_at(target)
			if not can_afford(kind) or not placeable2:
				said.emit("No se pudo terminar la construcción.")
				return
			_pay(BUILD_COST[kind])
			world.set_obj(target, kind)
			said.emit("Construiste %s." % BUILD_NAME[kind])


## Honey: without the Melería technique the bees sting you.
func _take_honey(c: Vector2i) -> void:
	if not research.has("honey"):
		hurt(15.0, "¡Las abejas te pican! Necesitas humo para sacar la miel (Melería).")
		return
	var got := world.take(c)
	_gain("honey", got)
	_gain("wax", 1)
	said.emit("Sacas el panal con humo: %d de miel y cera." % got)


func _gain(item: String, n: int) -> void:
	if n <= 0:
		return
	inv[item] = inv.get(item, 0) + n
	gained.emit(item)


func _has_items(cost: Dictionary) -> bool:
	for k in cost.keys():
		if inv.get(k, 0) < cost[k]:
			return false
	return true


func _pay(cost: Dictionary) -> void:
	for k in cost.keys():
		inv[k] -= int(cost[k])


# --- survival -------------------------------------------------------------

func _update_stats(minutes: float) -> void:
	var hours := minutes / 60.0
	var resting := state == State.RESTING
	var drain := RESTING_DRAIN_FACTOR if resting else 1.0
	thirst = maxf(0.0, thirst - THIRST_PER_HOUR * hours * drain)
	hunger = maxf(0.0, hunger - HUNGER_PER_HOUR * hours * drain)
	if resting:
		energy = minf(100.0, energy + _rest_rate() * hours)
		if energy >= 100.0:
			state = State.IDLE
			if not _quiet_rest:
				said.emit("Te sientes descansado.")
	else:
		var per_hour := ENERGY_PER_HOUR_WORKING if state == State.ACTING else ENERGY_PER_HOUR
		energy = maxf(0.0, energy - per_hour * hours)

	if infected:
		health -= INFECTION_PER_HOUR * hours
	if sick:
		energy = maxf(0.0, energy - FEVER_ENERGY_PER_HOUR * hours)
		health -= FEVER_HEALTH_PER_HOUR * hours
	var empty := int(thirst <= 0.0) + int(hunger <= 0.0) + int(energy <= 0.0)
	if empty > 0:
		health -= DAMAGE_PER_HOUR * empty * hours
	elif thirst > 30.0 and hunger > 30.0 and energy > 20.0 and not infected and not sick:
		health = minf(100.0, health + HEAL_PER_HOUR * hours)

	_auto_drink_eat()
	_auto_rest()
	_warn("thirst", thirst, 30.0, "Tienes sed.")
	_warn("thirst_bad", thirst, 10.0, "¡Te estás deshidratando!")
	_warn("hunger", hunger, 30.0, "Tienes hambre.")
	_warn("hunger_bad", hunger, 10.0, "¡Te mueres de hambre!")
	_warn("energy", energy, 20.0, "Estás agotado. Descansa.")
	_warn("health", health, 40.0, "Tu salud empeora.")

	if health <= 0.0:
		health = 0.0
		state = State.DEAD
		_path.clear()
		var causes: Array[String] = []
		if infected:
			causes.append("una herida infectada")
		if sick:
			causes.append("la fiebre")
		if thirst <= 0.0:
			causes.append("sed")
		if hunger <= 0.0:
			causes.append("hambre")
		if energy <= 0.0:
			causes.append("agotamiento")
		death_cause = "Moriste de %s." % " y ".join(causes) if not causes.is_empty() else "Tu cuerpo no aguantó más."
		died.emit()


func _warn(key: String, value: float, threshold: float, text: String) -> void:
	if value < threshold and not _warned.get(key, false):
		_warned[key] = true
		said.emit(text)
	elif value > threshold + 10.0:
		_warned[key] = false


func _rest_rate() -> float:
	return _base_rest_rate() * world.zone_factor(cell, "base")


func _base_rest_rate() -> float:
	if world.near(cell, O.SHELTER, 1):
		return REST_SHELTER
	if world.near(cell, O.FIRE, 2):
		return REST_FIRE
	return REST_GROUND


# --- helpers & drawing ----------------------------------------------------

func _center(c: Vector2i) -> Vector2:
	return Vector2(c) * TILE + Vector2(TILE, TILE) * 0.5


func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	return a != b and absi(a.x - b.x) <= 1 and absi(a.y - b.y) <= 1


func _draw() -> void:
	if Sprites.ready():
		if riding:
			Animal.draw_horse_sprite(self, _face_left, Vector2(0, 2))
			Sprites.draw(self, "player", Vector2(0, 1), _face_left)
		else:
			draw_circle(Vector2(0, 6), 4.5, Color(0, 0, 0, 0.3))
			Sprites.draw(self, "player", Vector2(0, 7), _face_left)
	elif riding:
		Animal.draw_horse(self, _horse_fur, 1.1, Vector2(0, 2))
		draw_texture(_tex, Vector2(-8, -16))
	else:
		draw_circle(Vector2(0, 5), 4.0, Color(0, 0, 0, 0.3))
		draw_texture(_tex, Vector2(-8, -11))
	if state == State.ACTING and not _action.is_empty():
		var p := 0.0
		if _action["type"] == "research":
			p = research.fraction(_action["tech"])
		else:
			p = 1.0 - float(_action["remaining"]) / float(_action["total"])
		draw_rect(Rect2(-7, -15, 14, 3), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(-7, -15, 14.0 * clampf(p, 0.0, 1.0), 3), Color("f2d24b"))
	elif state == State.RESTING:
		draw_string(ThemeDB.fallback_font, Vector2(4, -10), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)
