class_name Fauna
extends Node2D
## The shared animal brain (docs/MECANICAS.md §1) for wild species: senses
## (sight, smell, hearing), needs (hunger, thirst, sleep), schedule (day or
## night), social life (solitary or herd with a leader), fear and attack.
## Also hunting with a spear. Wild populations are finite.

signal said(text: String)

const S := Animal.State

const JAGUARS := 3
const BOAR_HERDS := 4
## Wild horses: finite herds on the northern plains.
const HORSE_HERDS := 5
const HORSE_HERD := Vector2i(6, 10)
## The False God's jaguars go back with his warriors after this long.
const WAR_BEAST_STAY := 1.5 * 1440.0
const HERD_MIN := 6
const HERD_MAX := 10

const BOAR_DETECT_RADIUS := 3
const BOAR_DETECT_PER_MINUTE := 0.12
const BOAR_CHARGE_CHANCE := 0.3
const BOAR_CHARGE_DAMAGE := 15.0
const FLEE_DISTANCE := 7
const HERD_ALARM_MINUTES := 120.0

const HUNT_HUNGER := 55.0
const STALK_RANGE := 3
const CHASE_MAX_MINUTES := 25.0
const EAT_MINUTES := 120.0
const MONKEY_CATCH_CHANCE := 0.6
const JAGUAR_DAMAGE := 35.0
const JAGUAR_DAMAGE_WITH_SPEAR := 15.0
const SAFE_IN_GROUP := 3

const SPEAR_RANGE := 3
const SPEAR_HIT := 0.55
const SPEAR_HIT_CALM_BONUS := 0.2
const SPEAR_HIT_JAGUAR := 0.35
const BOW_BONUS := 0.15

const CORRAL_SMELL := 12.0
const CORRAL_CAPACITY := 6
const CORRAL_TRIGGER_SHARE := 0.6
const CORRAL_WAIT_MINUTES := 60.0
const CORRAL_TAME_HOURS := 48.0
const CORRAL_DEATH_HOURS := 120.0
const CORRAL_WARY_DAYS := 3.0
const BOAR_GESTATION_DAYS := 15
const BOAR_CONCEPTION := 0.12
const BOAR_LITTER := Vector2i(2, 4)
const STILLBIRTH := 0.1
const ESCAPE_HUNGRY_DAYS := 3
const BOAS := 6
const BOA_BITE := 15.0
const BOA_CATCH_CHANCE := 0.6
const BOA_CATCH_BITE := 20.0
const MOAT_BOAS_MAX := 60
const MOAT_BOA_BIRTH := 1.0 / 15.0
const JAGUAR_EATS_MONKEY_DAYS := 2
const JAGUAR_LEAVES_DAYS := 4
## They follow you until you send them back to work (Al trabajo).
const ESCORT_MINUTES := 1.0e9
## Cage traps for jaguars: meat smelled this far, at night, if you're away.
const CAGE_SMELL := 30.0
const CAGE_PLAYER_AWAY := 8
## A caged jaguar without meat dies after this long.
const CAGE_DEATH_HOURS := 96.0
## Marks the jaguar whose cage you're carrying.
const CARRIED := Vector2i(-2, -2)
## A wild jaguar in your pen with no meat for this long breaks out.
const PENNED_ESCAPE_DAYS := 4
## In the beasts pen (fed, with a male): conceive this much more often,
## gestate and grow this much faster.
const PEN_CONCEPTION := 3.0
const PEN_GESTATION := 1.5
const PEN_GROWTH := 1.5
const PEN_SPECIES := ["boar", "jaguar", "horse", "deer"]
const SPECIES_PLURAL := {"boar": "jabalíes", "jaguar": "jaguares", "horse": "caballos", "deer": "venados"}

var world: World
var player: Player
var fog: FogOfWar
var clock: GameClock
var colony: Colony
var research: Research
var rng := RandomNumberGenerator.new()
var animals: Array[Animal] = []
## herd id -> {home: Vector2i, alarm_until: float}
var herds := {}
## corral cell -> {herd: int, first: float}
var corrals := {}
var escort_until := 0.0
## cage cell -> true
var cages := {}
## Species you sent to live and breed in the beasts pen.
var pen_species := {}
## Meat left of a boar you let loose for the jaguars in the beasts complex
## (they hunt it, cache it and eat from it for days; it doesn't rot in your store).
var prey_meat := 0
## On: when the pen's jaguars have no prey nor meat, a boar goes in for them.
var feed_boars := false
## Keep this many tamed boars (0 = off): each day the extra ones (spare
## males first, never the pregnant) become meat, hide and bone.
var keep_boars := 0
## The Return: the boars over what you keep go back to the wild instead of
## becoming meat (so the herds and the hunting peoples don't run out).
var surplus_wild := false
const CULL_PER_DAY := 3

var _said := {}
var _roared_day := -1
var _hour_acc := 0.0
var _lod := Lod.new()
## Awake wild predators, rebuilt every tick (there are only a few).
var _predators: Array[Animal] = []


func setup(w: World, p: Player, f: FogOfWar, c: GameClock, col: Colony, r: Research, seed: int, new_game: bool) -> void:
	world = w
	player = p
	fog = f
	clock = c
	colony = col
	research = r
	rng.seed = seed + 99
	world.object_changed.connect(_on_object_changed)
	if new_game:
		_spawn()


func save_state() -> Dictionary:
	var list := []
	for a in animals:
		list.append(a.to_dict())
	return {"animals": list, "herds": herds, "said": _said, "rng": rng.state, "roared": _roared_day, "corrals": corrals,
		"escort": escort_until, "cages": cages, "pen_species": pen_species, "horses_spawned": true, "wild_far": true, "corral_gift": true, "pen_gift": true, "pen_gift2": true, "pen_gift3": true,
		"prey_meat": prey_meat, "feed_boars": feed_boars, "keep_boars": keep_boars, "surplus_wild": surplus_wild,
		"brigade_target": brigade_target, "pen_kind": pen_kind}


func load_state(d: Dictionary) -> void:
	herds = d["herds"]
	_said = d["said"]
	rng.state = d["rng"]
	_roared_day = d["roared"]
	corrals = d.get("corrals", {})
	escort_until = d.get("escort", 0.0)
	cages = d.get("cages", {})
	pen_species = d.get("pen_species", {})
	prey_meat = d.get("prey_meat", 0)
	feed_boars = d.get("feed_boars", false)
	keep_boars = int(d.get("keep_boars", 0))
	surplus_wild = d.get("surplus_wild", false)
	brigade_target = d.get("brigade_target", "deer")
	pen_kind = d.get("pen_kind", {})
	# Older saves sent a whole species: now males and females go apart.
	for k in pen_species.keys():
		if k in PEN_SPECIES:
			pen_species.erase(k)
			pen_species[k + "_m"] = true
			pen_species[k + "_f"] = true
	for ad in d["animals"]:
		var a := _new_animal(ad["cell"], ad["species"])
		a.from_dict(ad)
		if a.ridden:
			a.visible = false
	# Saves from before horses existed get their herds now.
	if of_species("horse").is_empty() and not d.get("horses_spawned", false):
		_spawn_horses()
	if not d.get("wild_far", false):
		_spawn_far()
	if not d.get("corral_gift", false):
		_corral_gift()
	if not d.get("pen_gift", false):
		_pen_gift.call_deferred(6, 2)
	if not d.get("pen_gift2", false):
		_pen_gift.call_deferred(10, 3)
	if not d.get("pen_gift3", false):
		_pen_gift.call_deferred(10, 10)


## One time each, for the owner's running game (builds 68, 69 and 73): tamed
## boars in his beasts complex so he can breed them.
func _pen_gift(count: int, males: int) -> void:
	var pens := _pens()
	if pens.is_empty():
		return
	var r: Rect2i = pens[0]
	for k in count:
		var spot := r.position + Vector2i(rng.randi_range(1, maxi(1, r.size.x - 2)), rng.randi_range(1, maxi(1, r.size.y - 2)))
		var b := _new_animal(spot, "boar")
		b.female = k >= males
		b.young = false
		b.age_days = maxf(b.age_days, Animal.ADULT_AT + 30.0)
		b.tamed = true
		b.state = S.WANDER
		b.home = r.get_center()
		b.herd = -1
		b.corral = Vector2i(-1, -1)
		b.path.clear()
	pen_species["boar_m"] = true
	pen_species["boar_f"] = true
	_index_tick = -1.0
	var who := "%d machos y %d hembras" % [males, count - males] if males < count else "todos machos"
	said.emit("Llegaron %d jabalíes domados a tu complejo de bestias (%s). Viven y crían ahí; comen fruta." % [count, who])


## One time, for the owner's running game (build 53): every boar corral
## he already has is left full of freshly caught boars.
func _corral_gift() -> void:
	var n := 0
	for c: Vector2i in corrals.keys():
		if world.obj_at(c) != TileTypes.Obj.CORRAL:
			continue
		var have := captives_in(c).size()
		for k in range(have, CORRAL_CAPACITY):
			var b := _new_animal(c, "boar")
			b.female = k % 3 != 0
			b.young = false
			b.age_days = maxf(b.age_days, Animal.ADULT_AT + 30.0)
			b.state = S.CAPTIVE
			b.corral = c
			b.herd = -1
			b.captive_hours = 0.0
			b.path.clear()
			n += 1
		world.set_amount(c, 0)
		corrals[c] = {"herd": -1, "first": -1.0}
	if n > 0:
		_index_tick = -1.0
		said.emit.call_deferred("Tu corral amaneció lleno: %d jabalíes atrapados. En 2 días se acostumbran; luego dales fruta." % n)


# --- queries --------------------------------------------------------------

func of_species(sp: String) -> Array[Animal]:
	var out: Array[Animal] = []
	for a in animals:
		if a.species == sp:
			out.append(a)
	return out


## A hunting or awake predator within r tiles of c, or null.
func predator_near(c: Vector2i, r: int) -> Animal:
	for a in _predators:
		if is_instance_valid(a) and a.state != S.SLEEP and a.state != S.EAT and a.distance_to_cell(c) <= r:
			return a
	return null


## The visible animal closest to a point in world pixels, or null.
func animal_at(p: Vector2, radius := 12.0) -> Animal:
	var best: Animal = null
	var best_d := radius
	for a in animals:
		if not a.visible:
			continue
		var d := a.position.distance_to(p)
		if d < best_d:
			best_d = d
			best = a
	return best


func tamed_animals() -> Array[Animal]:
	var out: Array[Animal] = []
	for a in animals:
		if a.tamed:
			out.append(a)
	return out


func captives_in(corral: Vector2i) -> Array[Animal]:
	var out: Array[Animal] = []
	for a in animals:
		if a.state == S.CAPTIVE and a.corral == corral:
			out.append(a)
	return out


## What tapping a corral should do: "feed_corral", "bait_corral", or "".
func corral_action(c: Vector2i) -> String:
	if not captives_in(c).is_empty():
		return "feed_corral"
	if world.amount_at(c) > 0:
		said.emit("El corral ya tiene cebo. Aléjate y espera a los jabalíes.")
		return ""
	if player.inv["fruit"] < Player.CORRAL_BAIT:
		said.emit("Necesitas %d frutas para el cebo del corral." % Player.CORRAL_BAIT)
		return ""
	return "bait_corral"


func feed_corral(c: Vector2i) -> void:
	var caps := captives_in(c)
	if caps.is_empty():
		said.emit("El corral está vacío.")
		return
	var ready: Array[Animal] = []
	var most := 0.0
	for a in caps:
		most = maxf(most, a.captive_hours)
		if a.captive_hours >= _corral_hours(c):
			ready.append(a)
	if ready.is_empty():
		said.emit("Siguen bravos. Necesitan %d horas más en el corral para acostumbrarse." % ceili(_corral_hours(c) - most))
		return
	var n := 0
	for a in ready:
		if player.inv["fruit"] <= 0:
			break
		player.inv["fruit"] -= 1
		a.tamed = true
		a.state = S.WANDER
		a.home = free_home(a)
		a.corral = Vector2i(-1, -1)
		a.hungry_days = 0
		a.visible = true
		n += 1
	if n == 0:
		said.emit("No tienes fruta para darles.")
	else:
		said.emit("%d jabalíes comen de tu mano: ya son tuyos. Crían si tienen macho, hembra y fruta; en un complejo de bestias, 3× más seguido (toca el complejo → Criar aquí)." % n)


## Hours the captives in a corral still need before they eat from your hand.
func corral_hours_left(c: Vector2i) -> float:
	var most := 0.0
	for a in captives_in(c):
		most = maxf(most, a.captive_hours)
	return maxf(0.0, _corral_hours(c) - most)


## Hours penned before they eat from your hand (less with chains, and in
## a capture ground).
func _corral_hours(c: Vector2i) -> float:
	return CORRAL_TAME_HOURS * (0.75 if player.inv.get("chains", 0) > 0 else 1.0) / world.zone_factor(c, "capture")


## One of your hunters kills an animal: hide and bone go to your stock,
## the meat is carried back by the hunter (returned).
func worker_kill(a: Animal) -> int:
	var sp := a.spec()
	var meat := 1 if a.young else int(sp["meat"])
	var herd := a.herd
	var at := a.cell
	_kill(a)
	player.add_item("hide", sp["hide"])
	player.add_item("bone", sp["bone"])
	if herd >= 0:
		var rest := _herd_members(herd)
		if not rest.is_empty():
			_flee_herd(rest[0], at, clock.total_minutes)
	return meat


## Steal a jaguar cub. Its mother, if near, comes for you.
func take_cub(a: Animal) -> void:
	if a == null or not is_instance_valid(a) or a.is_dead() or not a.young or a.tamed:
		return
	if not research.has("predators"):
		said.emit("Un cachorro de jaguar. Con Doma de depredadores podrías criarlo.")
		return
	a.tamed = true
	a.home = free_home(a)
	a.state = S.WANDER
	a.visible = true
	var mother: Animal = null
	for j in animals:
		if j.species == "jaguar" and not j.young and not j.tamed and j.herd == a.herd and a.herd >= 0:
			mother = j
	a.herd = -1
	_index_tick = -1.0
	said.emit("Te llevas al cachorro. Crecerá contigo si lo alimentas con carne (1 al día).")
	if mother != null and mother.distance_to_cell(player.cell) <= 12:
		mother.prey = player
		mother.state = S.CHASE
		mother.speed = mother.spec()["run"]
		mother.timer = CHASE_MAX_MINUTES
		mother.calm_until = 0.0
		mother.wary_until = 0.0
		mother.rage_until = clock.total_minutes + 120.0
		said.emit("¡Un rugido furioso! La madre te vio y viene por ti.")


## A jaguar trained by someone else, sent to hunt the player (the False
## God's war beasts). Furious for a day, then it's just a wild jaguar.
func war_beast(c: Vector2i, target: Node2D, camp := Vector2i(-1, -1)) -> Animal:
	var a := _new_animal(c, "jaguar")
	a.young = false
	a.age_days = 400.0
	a.home = c
	a.leave_at = clock.total_minutes + WAR_BEAST_STAY
	var far := target == player and camp.x >= 0 and a.distance_to_cell(player.cell) > 15
	if far:
		# You're not around: it prowls your camp like a wild jaguar would.
		a.home = camp
		a.state = S.WANDER
		a.go(_climbable_near(camp, camp))
		return a
	a.prey = target
	a.state = S.CHASE
	a.speed = a.spec()["run"]
	a.timer = CHASE_MAX_MINUTES * 4.0
	a.rage_until = clock.total_minutes + 1440.0
	return a


## Catch a boa with a rope and put it in your moat.
func catch_boa(a: Animal) -> void:
	if a == null or not is_instance_valid(a) or a.is_dead() or a.tamed:
		return
	if not research.has("snakes"):
		said.emit("Necesitas el Criadero de serpientes para atrapar boas.")
		return
	var moat := world.wet_moats()
	if moat.is_empty():
		said.emit("No tienes dónde soltarla: cava un foso que se llene de agua.")
		return
	if player.inv.get("rope", 0) < 1:
		said.emit("Necesitas una cuerda para atrapar a la boa.")
		return
	player.inv["rope"] -= 1
	if rng.randf() < BOA_CATCH_CHANCE:
		a.tamed = true
		a.in_moat = true
		a.state = S.WANDER
		a.path.clear()
		_drop_in_moat(a, moat)
		said.emit("¡Atrapaste la boa y la soltaste en tu foso! Ya hay %d boas cuidándolo." % moat_boas().size())
	else:
		player.hurt(BOA_CATCH_BITE, "¡La boa se te enreda en el brazo y te muerde! Se te escapó la cuerda.")


func moat_boas() -> Array[Animal]:
	var out: Array[Animal] = []
	for a in animals:
		if a.in_moat:
			out.append(a)
	return out


## Whistle: your tamed jaguars come too.
func whistle() -> int:
	escort_until = clock.total_minutes + ESCORT_MINUTES
	var n := 0
	for a in tamed_animals():
		if _escorts(a):
			n += 1
	return n


func escorting() -> int:
	if escort_until <= clock.total_minutes:
		return 0
	var n := 0
	for a in tamed_animals():
		if _escorts(a):
			n += 1
	return n


func release_escort() -> int:
	var n := escorting()
	escort_until = 0.0
	for a in tamed_animals():
		if _escorts(a):
			a.path.clear()
	return n


## Tamed adults that come when you whistle (everything that fights).
func _escorts(a: Animal) -> bool:
	return a.tamed and not a.young and not a.in_moat and not a.ridden and a.state != S.CAPTIVE \
		and a.species in ["jaguar", "boar", "horse"]


func _drop_in_moat(a: Animal, moat: Array[Vector2i]) -> void:
	var c: Vector2i = moat[rng.randi() % moat.size()]
	a.cell = c
	a.home = c
	a.position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5


func slaughter(a: Animal) -> void:
	var sp := a.spec()
	var meat := 1 if a.young else int(sp["meat"])
	_kill(a)
	player.add_item("meat", meat)
	player.add_item("hide", sp["hide"])
	player.add_item("bone", sp["bone"])
	said.emit("Sacrificas un %s: %d de carne, piel y hueso." % [sp["name"], meat])


## Daily: tamed animals eat, breed, grow; captives age in the corral.
func daily() -> void:
	for a in animals:
		# Raised in the pen (fed, safe, with their mothers) they grow faster.
		a.age_days += PEN_GROWTH if a.young and in_pen(a) else 1.0
		if a.young and a.age_days >= Animal.ADULT_AT:
			a.young = false
			if a.tamed and pen_at(a.cell).has_area():
				# Grown up in the complex: it stays there until you send it out.
				a.pen_keep = true
				_say_once("grown_pen%d" % clock.day(), "Crías crecieron en el complejo de bestias y se quedan ahí. Para sacarlas: tócalas → ¿A dónde los mando?")
	cull_boars()
	capture_brigade()
	var hungry := 0
	for a in animals.duplicate():
		if a.penned and a.state != S.DEAD:
			_feed_penned(a)
	for a in tamed_animals():
		if a.in_moat:
			continue
		a.home = _pen_spot(a) if lives_in_pen(a) else free_home(a)
		if a.species == "jaguar":
			_feed_jaguar(a)
			continue
		if a.young:
			continue
		if player.inv["fruit"] > 0:
			player.inv["fruit"] -= 1
			a.hungry_days = 0
		else:
			a.hungry_days += 1
			hungry += 1
	if hungry > 0:
		said.emit("No hubo fruta para %d de tus animales." % hungry)
	for a in tamed_animals():
		if (a.species == "boar" or a.species == "horse" or a.species == "deer") and a.hungry_days >= ESCAPE_HUNGRY_DAYS and not a.ridden:
			a.tamed = false
			a.herd = -1
			_index_tick = -1.0
			a.home = _climbable_near(a.cell + Vector2i(rng.randi_range(-15, 15), rng.randi_range(-15, 15)), a.cell)
			said.emit("Un %s hambriento rompió el cerco y se fue al monte." % sp_name(a.species))
	_moat_births()
	var males := {}
	var pen_males := {}
	var breeders := _breeders()
	for a in breeders:
		if not a.young and not a.female:
			males[a.species] = true
			if in_pen(a):
				pen_males["%s|%s" % [pen_at(a.cell), a.species]] = true
	# Each pen has room for so many pairs; those that fit get the bonus.
	var slots := {}
	for r in _pens():
		slots[r] = Complexes.pairs_in(r.grow(1))
	for f in breeders:
		if f.young or not f.female or not Animal.BREEDING.has(f.species):
			continue
		var has_male: bool = males.has(f.species)
		var pr := pen_at(f.cell)
		var bonus: bool = pr.has_area() and pen_males.has("%s|%s" % [pr, f.species]) and slots.get(pr, 0) > 0
		if bonus:
			slots[pr] -= 1
		if f.pregnant_days >= 0:
			# Calm, fed and safe in the pen, she carries them faster.
			f.pregnant_days -= 2 if (in_pen(f) and clock.day() % 2 == 0) else 1
			if f.pregnant_days <= 0:
				f.pregnant_days = -1
				_litter(f)
		elif has_male and f.hungry_days == 0 and rng.randf() < BOAR_CONCEPTION * (PEN_CONCEPTION if bonus else 1.0):
			f.pregnant_days = int(Animal.BREEDING[f.species][0])
			said.emit({"boar": "Una de tus jabalinas está preñada.", "horse": "Una de tus yeguas está preñada.", "deer": "Una de tus venadas está preñada."}.get(f.species, "Tu jaguar hembra está preñada."))


## Your tamed animals and the wild jaguars in your pen (they breed too).
func _breeders() -> Array[Animal]:
	var out: Array[Animal] = []
	for a in animals:
		if (a.tamed and not a.in_moat) or (a.penned and a.state != S.DEAD):
			out.append(a)
	return out


## A jaguar in the beasts complex eats from the boar you gave it first
## (or, with the automatic on, one goes in when there's nothing).
func _eat_prey(a: Animal) -> bool:
	if not pen_at(a.cell).has_area() and not a.penned:
		return false
	if prey_meat <= 0 and feed_boars and player.inv.get("meat", 0) <= 0 and player.inv.get("jerky", 0) <= 0:
		feed_boar_to_jaguars(true)
	if prey_meat > 0:
		prey_meat -= 1
		a.hungry_days = 0
		return true
	return false


## The boar to give that keeps the herd breeding: a spare male first (one
## male is enough for four females), then a female that isn't pregnant,
## the oldest first. At least a male and two females always stay.
const FEMALES_PER_MALE := 4


## The extra boars over what you keep become meat (a few a day, so you can
## smoke it before it rots). Returns how many.
func cull_boars() -> int:
	if keep_boars <= 0:
		return 0
	var n := 0
	var meat := 0
	while n < CULL_PER_DAY and of_species("boar").filter(func(b: Animal) -> bool: return b.tamed and b.state != S.DEAD).size() > keep_boars:
		var b := spare_boar()
		if b == null:
			break
		if surplus_wild:
			release_to_wild(b)
			n += 1
			continue
		var sp := b.spec()
		meat += int(sp["meat"])
		_kill(b)
		player.add_item("meat", int(sp["meat"]))
		player.add_item("hide", sp["hide"])
		player.add_item("bone", sp["bone"])
		n += 1
	if n > 0 and surplus_wild:
		said.emit("El Retorno: %d %s de más vuelven al monte (mantienes %d). Las manadas salvajes crecen y los pueblos cazadores lo agradecen." % [n, "jabalí" if n == 1 else "jabalíes", keep_boars])
		t_hunters_glad(n)
		return n
	if n > 0:
		var who := "Sacrificas %d %s de más (mantienes %d): piel, hueso y %d de carne" % [n, "jabalí" if n == 1 else "jabalíes", keep_boars, meat]
		var done := _cure_meat(meat)
		if done != "":
			said.emit("%s; %s" % [who, done])
		else:
			said.emit("%s. Se queda cruda y se pudre: con Ahumado y una fogata por tu base tu gente la haría carne seca." % who)
	return n


## Your people cure the meat of the culled boars at the fire by your base:
## one batch smoked, the next salted (if you have salt), and so on. Both end
## up as dried meat that doesn't rot. Returns what was done, or "" if not.
func _cure_meat(meat: int) -> String:
	if not research.has("smoking") or not world.near(colony.base_cell(), TileTypes.Obj.FIRE, 6):
		return ""
	var smoked := 0
	var salted := 0
	var got := 0
	var left := meat
	var salt_turn := false
	while left >= 2 and player.inv.get("meat", 0) >= 2:
		if salt_turn and player.inv.get("salt", 0) >= 1:
			player.inv["salt"] -= 1
			player.inv["meat"] -= 2
			player.add_item("jerky", 3)
			salted += 2
			got += 3
		else:
			player.inv["meat"] -= 2
			player.add_item("jerky", 2)
			smoked += 2
			got += 2
		left -= 2
		salt_turn = not salt_turn
	if got == 0:
		return ""
	var how := "%d ahumada" % smoked
	if salted > 0:
		how += " y %d salada" % salted
	return "tu gente la cura junto a la fogata (%s): +%d de carne seca, que no se pudre." % [how, got]


## A tamed animal goes back to the wild: it joins the nearest wild herd of its
## kind (or starts one where it is, out of your base).
func release_to_wild(a: Animal) -> void:
	var best := -1
	var bd := 1 << 30
	for h in herds.keys():
		var members := _herd_members(h)
		if members.is_empty() or members[0].species != a.species:
			continue
		var d: int = (herds[h]["home"] - a.cell).length_squared()
		if d < bd:
			bd = d
			best = h
	a.tamed = false
	a.penned = false
	a.pen_keep = false
	a.pen_out = false
	a.shelter = Vector2i(-1, -1)
	a.state = S.WANDER
	a.path.clear()
	if best >= 0:
		a.herd = best
		a.home = herds[best]["home"]
	else:
		var id: int = maxi(4000, (herds.keys().max() + 1) if not herds.is_empty() else 0)
		herds[id] = {"home": a.cell, "alarm_until": -1.0}
		a.herd = id
		a.home = a.cell
	_index_tick = -1.0


# --- the Capture Brigade ------------------------------------------------------

## What a new beasts complex gets filled with by your brigade (each complex
## holds one kind of animal; the brigade fills a free one).
var brigade_target := "deer"
## Complex name -> the kind of animal it's for.
var pen_kind := {}
const BRIGADE_KINDS := ["deer", "horse", "jaguar", "boar"]
## [chance a day per hunter (capped), how many at most, chance to lose a hunter]
const BRIGADE := {"deer": [0.15, 3, 0.03], "horse": [0.1, 2, 0.08], "jaguar": [0.06, 1, 0.3], "boar": [0.15, 3, 0.02]}


## Your beasts complexes: [name, rect inside the fence, kind, how many, room].
func pens_status() -> Array:
	var out := []
	if colony == null or colony.complexes == null:
		return out
	var used := {}
	for cx in colony.complexes.all_of("beasts"):
		var r := Complexes.inside(cx["rect"])
		var count := {}
		for a in animals:
			if (a.tamed or a.penned) and a.state != S.DEAD and r.has_point(a.cell):
				count[a.species] = count.get(a.species, 0) + 1
		var kind: String = pen_kind.get(cx["name"], "")
		if kind == "" and not count.is_empty():
			# The kind most of them already are.
			for k in count.keys():
				if kind == "" or count[k] > count[kind]:
					kind = k
		var n := 0
		for k in count.keys():
			n += count[k]
		out.append([cx["name"], r, kind, n, maxi(4, Complexes.pairs_in(cx["rect"]) * 2)])
		if kind != "":
			used[kind] = true
	# Empty complexes get a kind nobody has yet (your choice first).
	for e in out:
		if e[2] == "":
			var pick := brigade_target
			if used.has(pick):
				for k in BRIGADE_KINDS:
					if not used.has(k):
						pick = k
						break
			e[2] = pick
			used[pick] = true
		pen_kind[e[0]] = e[2]
	return out


## Every day your brigade (people set to "capture") goes out over the whole
## map you know and fills a beasts complex that has room with its kind of
## animal: nets for deer and boars, a corral for horses, a baited cage for
## jaguars. Herds are finite; jaguars are dangerous.
func capture_brigade() -> String:
	var hunters := colony.tamed_monkeys().filter(func(m: Monkey) -> bool: return m.task == "capture" and m.is_adult() and not m.sick)
	if hunters.is_empty():
		return ""
	# A complex with room whose kind of animal can still be found out there.
	var target: Array = []
	var prey: Array[Animal] = []
	var full := true
	var why := ""
	for e in pens_status():
		if e[3] >= e[4]:
			continue
		full = false
		var k: String = e[2]
		if k == "horse" and not research.has("horses"):
			why = "Tu brigada no sabe manejar caballos: investiga Caballos."
			continue
		if k == "jaguar" and not research.has("predators"):
			why = "Para capturar jaguares hace falta Doma de depredadores."
			continue
		if k == "jaguar" and player.inv.get("meat", 0) + player.inv.get("jerky", 0) < 3:
			why = "Tu brigada necesita 3 de carne para cebar la jaula del jaguar."
			continue
		var found: Array[Animal] = []
		for a in animals:
			if a.species == k and not a.tamed and not a.penned and a.state != S.DEAD and a.state != S.CAPTIVE \
					and not a.young and fog.state_at(a.cell) != FogOfWar.UNSEEN:
				found.append(a)
		if found.is_empty():
			why = "Tu brigada no encuentra %s en todo lo que conoces: se acabaron. Suelta crías con El Retorno o explora más." % SPECIES_PLURAL[k]
			continue
		target = e
		prey = found
		break
	if full:
		return _brigade_say("Tus complejos de bestias están llenos: tu brigada descansa. Haz otro complejo de bestias para que traigan más.")
	if target.is_empty():
		return _brigade_say(why)
	var sp: String = target[2]
	var pen: Rect2i = target[1]
	var cfg: Array = BRIGADE[sp]
	if rng.randf() > minf(0.9, float(cfg[0]) * hunters.size()):
		return ""
	var at := pen.get_center()
	prey.sort_custom(func(a: Animal, b: Animal) -> bool: return a.distance_to_cell(at) < b.distance_to_cell(at))
	var n := mini(mini(prey.size(), rng.randi_range(1, int(cfg[1]))), int(target[4]) - int(target[3]))
	if sp == "jaguar":
		var bait := 3
		var from_meat := mini(bait, player.inv.get("meat", 0))
		player.inv["meat"] = player.inv.get("meat", 0) - from_meat
		player.inv["jerky"] = player.inv.get("jerky", 0) - (bait - from_meat)
	for k in n:
		var a := prey[k]
		a.tamed = true
		a.herd = -1
		a.state = S.WANDER
		a.hungry_days = 0
		a.pen_keep = true
		a.pen_out = false
		var spot := pen.position + Vector2i(rng.randi_range(0, pen.size.x - 1), rng.randi_range(0, pen.size.y - 1))
		a.cell = _climbable_near(spot, at)
		a.position = Vector2(a.cell) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
		a.path.clear()
		a.home = a.cell
	_index_tick = -1.0
	var text := "Tu brigada de captura trae %d %s vivos al complejo %s (%d de %d)." % [n, SPECIES_PLURAL[sp] if n > 1 else sp_name(sp), target[0], int(target[3]) + n, target[4]]
	if rng.randf() < float(cfg[2]):
		var lost: Monkey = hunters[rng.randi() % hunters.size()]
		colony._kill(lost, "")
		text += " Pero uno de tus cazadores no volvió: %s." % {"jaguar": "la jaguar rompió la red", "horse": "lo pateó un semental", "deer": "se rompió el cuello en la estampida", "boar": "un colmillo le abrió la pierna"}[sp]
	said.emit(text)
	return text


func sp_name(sp: String) -> String:
	return {"deer": "venado", "horse": "caballo", "jaguar": "jaguar", "boar": "jabalí"}.get(sp, sp)


func _brigade_say(text: String) -> String:
	_say_once("brigade%d" % clock.day(), text)
	return text


## The hunting peoples like it when the herds come back.
func t_hunters_glad(n: int) -> void:
	var tr = colony.tribes
	if tr == null:
		return
	for i in tr.villages.size():
		var key: String = tr.villages[i].get("people", "")
		if key == "cazadores" or key == "jinetes" or tr.is_yours(i):
			tr.villages[i]["attitude"] = minf(100.0, tr.villages[i]["attitude"] + 0.5 * n)


func spare_boar() -> Animal:
	var males: Array[Animal] = adults_of("boar", false)
	var all_f: Array[Animal] = adults_of("boar", true)
	var free_f := all_f.filter(func(b: Animal) -> bool: return b.pregnant_days < 0)
	var oldest := func(x: Animal, y: Animal) -> bool: return x.age_days > y.age_days
	males.sort_custom(oldest)
	free_f.sort_custom(oldest)
	var need_m := maxi(1, ceili(all_f.size() / float(FEMALES_PER_MALE)))
	if males.size() > need_m:
		return males[0]
	if free_f.size() > 0 and all_f.size() > 2:
		return free_f[0]
	return null


func pen_jaguars() -> int:
	var n := 0
	for a in animals:
		if a.species == "jaguar" and a.state != S.DEAD and (a.penned or (a.tamed and lives_in_pen(a))):
			n += 1
	return n


## A live boar into the beasts complex: the jaguars hunt it and eat from it.
func feed_boar_to_jaguars(auto := false) -> bool:
	if pen_jaguars() == 0:
		if not auto:
			said.emit("No hay jaguares en tu complejo de bestias.")
		return false
	var b := spare_boar()
	if b == null:
		said.emit("No te quedan jabalíes que puedas dar sin dejar de criar (se quedan un macho, dos hembras y las preñadas).")
		return false
	var meat := int(b.spec()["meat"])
	_kill(b)
	prey_meat += meat
	said.emit("%sSueltas un jabalí en el complejo: los jaguares lo cazan y tienen carne para %d días." % ["Los jaguares no tenían carne. " if auto else "", prey_meat / maxi(1, pen_jaguars())])
	return true


## A wild jaguar in your pen eats 1 meat a day; without it, it breaks out.
func _feed_penned(a: Animal) -> void:
	if _eat_prey(a):
		return
	if player.inv.get("meat", 0) > 0:
		player.inv["meat"] -= 1
		a.hungry_days = 0
	elif player.inv.get("jerky", 0) > 0:
		player.inv["jerky"] -= 1
		a.hungry_days = 0
	else:
		a.hungry_days += 1
		if a.hungry_days >= PENNED_ESCAPE_DAYS:
			_break_out(a, "El jaguar salvaje del complejo, sin carne desde hace días, saltó la cerca y se fue.")
		else:
			said.emit("El jaguar salvaje del complejo no comió: necesita 1 de carne al día.")


## Tamed jaguars eat meat; a hungry one eats your monkeys, then leaves.
func _feed_jaguar(a: Animal) -> void:
	if _eat_prey(a):
		return
	if player.inv["meat"] > 0:
		player.inv["meat"] -= 1
		a.hungry_days = 0
		return
	if player.inv["jerky"] > 0:
		player.inv["jerky"] -= 1
		a.hungry_days = 0
		return
	a.hungry_days += 1
	if a.hungry_days >= JAGUAR_LEAVES_DAYS:
		a.tamed = false
		a.home = _climbable_near(a.cell + Vector2i(rng.randi_range(-20, 20), rng.randi_range(-20, 20)), a.cell)
		said.emit("Tu jaguar, sin carne desde hace días, volvió a la selva.")
	elif a.hungry_days >= JAGUAR_EATS_MONKEY_DAYS and not a.young:
		for m in colony.tamed_monkeys():
			if m.species == "small":
				colony._kill(m, "¡Tu jaguar, hambriento, mató y se comió a uno de tus monos! Dale carne.")
				a.hungry_days = 0
				return
	else:
		said.emit("Tu jaguar tiene hambre: necesita carne.")


func _moat_births() -> void:
	var boas := moat_boas()
	var moat := world.wet_moats()
	if boas.size() < 2 or moat.is_empty() or boas.size() >= MOAT_BOAS_MAX or rng.randf() >= MOAT_BOA_BIRTH:
		return
	var n := mini(rng.randi_range(3, 8), MOAT_BOAS_MAX - boas.size())
	for k in n:
		var b := _new_animal(moat[0], "boa")
		b.tamed = true
		b.in_moat = true
		b.young = true
		b.age_days = 0.0
		_drop_in_moat(b, moat)
	said.emit("Nacieron %d boas en tu foso. Ya son %d." % [n, boas.size() + n])


func _litter(mother: Animal) -> void:
	var born := 0
	var br: Array = Animal.BREEDING[mother.species]
	for k in rng.randi_range(br[1], br[2]):
		if rng.randf() < STILLBIRTH:
			continue
		var b := _new_animal(mother.cell, mother.species)
		b.tamed = true
		b.born_here = true
		b.young = true
		b.age_days = 0.0
		b.female = rng.randf() < 0.5
		b.home = mother.home
		b.visible = true
		born += 1
	var kind: String = {"boar": "jabatos", "horse": "potrillo(s)", "deer": "cervatillo(s)"}.get(mother.species, "cachorros de jaguar")
	said.emit("¡Nacieron %d %s!" % [born, kind] if born > 0 else "La camada nació muerta.")


func is_active(a: Animal, hour: float) -> bool:
	if a.spec()["active"] == "night":
		return hour >= 18.0 or hour < 6.0
	return hour >= 6.0 and hour < 19.0


# --- simulation -----------------------------------------------------------

func advance(minutes: float) -> void:
	var now := clock.total_minutes
	var hour := clock.hour_f()
	_predators.clear()
	for a in animals:
		if a.spec()["predator"] and not a.tamed and not a.young and a.state != S.DEAD and a.state != S.CAPTIVE and not a.penned:
			_predators.append(a)
	# Far from you, wild animals think less often (they catch up on time).
	var far_minutes := _lod.step(animals, player.cell, minutes,
		func(a: Animal) -> bool: return a.tamed or a.state == S.CAPTIVE or a.state == S.CHASE or a.state == S.STALK)
	_animals_tick(_lod.near, minutes, now, hour)
	if far_minutes > 0.0:
		_animals_tick(_lod.far, far_minutes, now, hour)
	_check_corrals(now)
	_check_cages()
	_hour_acc += minutes
	if _hour_acc >= 60.0:
		_hour_acc -= 60.0
		_lure(now)
		_lure_cages(hour)
		var moat := world.wet_moats()
		if not moat.is_empty():
			for b in moat_boas():
				_drop_in_moat(b, moat)
	_roar(hour)


func _animals_tick(list: Array, m: float, now: float, hour: float) -> void:
	for a in list:
		if not is_instance_valid(a) or a.state == S.DEAD:
			continue
		if a.ridden:
			a.cell = player.cell
			a.position = player.position
			continue
		if a.corral == CARRIED:
			_carried(a, m)
			continue
		if a.leave_at > 0.0 and now >= a.leave_at and a.state != S.CHASE:
			# A war beast heads back to its master; once out of sight, it's gone.
			if not a.visible:
				_kill(a)
				continue
			if a.path.is_empty():
				a.go_line(a.cell + Vector2i(rng.randi_range(-12, 12), rng.randi_range(-12, 12)))
		a.walk(m)
		_needs(a, m)
		if a.state == S.CAPTIVE:
			_captive(a, m)
			continue
		if a.in_moat:
			continue
		if a.penned:
			_penned(a, m, now)
			continue
		if a.species == "boa":
			_boa(a, now, m)
			continue
		if not a.spec()["predator"] and not a.tamed:
			_prey_alerts(a, m, now)
		_think(a, m, now, hour)
		if a.visible:
			a.refresh_look()


## Wild boas lie still in the swamp and bite whoever steps next to them.
func _boa(a: Animal, now: float, minutes: float) -> void:
	if a.tamed:
		return
	if player.state != Player.State.DEAD and a.distance_to_cell(player.cell) <= 1 and now >= a.calm_until:
		a.calm_until = now + 1440.0
		player.hurt(BOA_BITE, "¡Una boa te muerde y se te enreda en la pierna! Te zafas a duras penas.")
	a.timer -= minutes
	if a.timer <= 0.0 and a.path.is_empty():
		a.timer = rng.randf_range(200.0, 600.0)
		a.go_line(a.home + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)))


func _captive(a: Animal, minutes: float) -> void:
	a.captive_hours += minutes / 60.0
	if a.species == "jaguar":
		if a.captive_hours >= CAGE_DEATH_HOURS:
			_kill(a)
			said.emit("El jaguar de la jaula murió: llevaba días sin carne.")
		return
	if a.captive_hours >= CORRAL_DEATH_HOURS:
		_kill(a)
		said.emit("Un jabalí murió en el corral: llevaba días sin comer.")


func _lure(now: float) -> void:
	for c in corrals.keys():
		var cr: Dictionary = corrals[c]
		if cr["herd"] >= 0 or world.amount_at(c) <= 0 or not captives_in(c).is_empty():
			continue
		if maxi(absi(player.cell.x - c.x), absi(player.cell.y - c.y)) <= 4:
			continue
		var best := -1
		var best_d := CORRAL_SMELL * world.zone_factor(c, "capture") + 1.0
		for h in herds.keys():
			var hd: Dictionary = herds[h]
			if hd.get("wary_until", -1.0) > now or _herd_members(h).is_empty():
				continue
			# Horses only come once you know how to handle them.
			if _herd_members(h)[0].species == "horse" and not research.has("horses"):
				continue
			if _herd_members(h)[0].species == "deer":
				continue
			var d := Vector2(hd["home"]).distance_to(Vector2(c))
			if d < best_d:
				best_d = d
				best = h
		if best < 0:
			continue
		cr["herd"] = best
		for m in _herd_members(best):
			m.state = S.LURED
			m.corral = c
			m.speed = m.spec()["walk"]
			m.go(c)


func _check_corrals(now: float) -> void:
	for c in corrals.keys():
		var cr: Dictionary = corrals[c]
		if cr["herd"] < 0:
			continue
		var lured: Array[Animal] = []
		var inside: Array[Animal] = []
		for m in _herd_members(cr["herd"]):
			if m.state == S.LURED and m.corral == c:
				lured.append(m)
				if m.cell == c:
					inside.append(m)
				elif m.path.is_empty() and not m.go(c):
					m.state = S.WANDER
		if lured.is_empty():
			cr["herd"] = -1
			cr["first"] = -1.0
			continue
		if world.amount_at(c) <= 0:
			for m in lured:
				_calm(m)
			cr["herd"] = -1
			continue
		if inside.is_empty():
			continue
		if cr["first"] < 0.0:
			cr["first"] = now
		if inside.size() >= ceili(lured.size() * CORRAL_TRIGGER_SHARE) or now - cr["first"] >= CORRAL_WAIT_MINUTES:
			_close_corral(c, inside, cr["herd"], now)


func _close_corral(c: Vector2i, inside: Array[Animal], h: int, now: float) -> void:
	var caught := inside.slice(0, CORRAL_CAPACITY)
	for m in caught:
		m.state = S.CAPTIVE
		m.herd = -1
		_index_tick = -1.0
		m.leader = false
		m.captive_hours = 0.0
		m.path.clear()
	world.set_amount(c, 0)
	corrals[c] = {"herd": -1, "first": -1.0}
	var rest := _herd_members(h)
	for m in rest:
		m.corral = Vector2i(-1, -1)
		_flee(m, c)
	if herds.has(h):
		herds[h]["wary_until"] = now + CORRAL_WARY_DAYS * 1440.0
		if not rest.is_empty():
			rest[0].leader = true
	said.emit("¡Se cierra el corral! Atrapaste %d jabalíes. En 2 días se acostumbran: luego dales fruta." % caught.size())


func _on_object_changed(c: Vector2i, o: int) -> void:
	if o == TileTypes.Obj.CAGE:
		cages[c] = true
	elif cages.has(c):
		cages.erase(c)
		# Cage gone (not carried away by you): the jaguar inside is free.
		for a in animals:
			if a.corral == c and (a.state == S.LURED or a.state == S.CAPTIVE):
				a.state = S.WANDER
				a.corral = Vector2i(-1, -1)
				a.speed = a.spec()["walk"]
				a.path.clear()
	if o == TileTypes.Obj.CORRAL:
		corrals[c] = {"herd": -1, "first": -1.0}
	elif corrals.has(c):
		corrals.erase(c)
		# Corral gone: lured animals go back, penned ones run free.
		for a in animals:
			if a.corral == c and (a.state == S.LURED or a.state == S.CAPTIVE):
				a.state = S.WANDER
				a.tamed = false
				a.speed = a.spec()["walk"]
				a.path.clear()


func update_visibility() -> void:
	for a in animals:
		a.visible = not a.ridden and (a.tamed or a.state == S.CAPTIVE or fog.state_at(a.cell) == FogOfWar.VISIBLE)
		if a.visible:
			research.see(a.species)
			if a.species == "boar":
				_say_once("boar", "Una manada de jabalíes. Con una lanza podrías cazarlos (carne, piel, hueso).")
			elif a.species == "deer" and not a.tamed:
				_say_once("deer", "Venados. Huyen rápido: con arco o lanza puedes cazarlos (carne, piel, hueso).")
			elif a.species == "horse" and not a.tamed:
				_say_once("horse", "¡Caballos salvajes! Rápidos y desconfiados. Con Doma de caballos podrías atraerlos a un corral con fruta.")
			elif a.species == "jaguar":
				if a.young and not a.tamed:
					_say_once("cub", "Cachorros de jaguar en una guarida. Con Doma de depredadores podrías robar uno... si la madre no está.")
				else:
					_say_once("jaguar", "¡Un jaguar! Caza de noche. Lejos del fuego y solo, eres presa.")
			elif a.species == "boa" and not a.tamed:
				_say_once("boa", "Una boa enorme en el lodo. No te le acerques. Con cuerda y el Criadero podrías llevarla a tu foso.")


func _needs(a: Animal, minutes: float) -> void:
	var h := minutes / 60.0
	var sp := a.spec()
	a.hunger = minf(100.0, a.hunger + float(sp["hunger_per_hour"]) * h)
	a.thirst = minf(100.0, a.thirst + float(sp["thirst_per_hour"]) * h)
	# Herbivores graze while calmly wandering.
	if not sp["predator"] and a.state == S.WANDER and a.path.is_empty():
		a.hunger = maxf(0.0, a.hunger - 10.0 * h)
	if a.tamed:
		a.thirst = minf(a.thirst, 40.0)


func _think(a: Animal, minutes: float, now: float, hour: float) -> void:
	match a.state:
		S.FLEE:
			if a.path.is_empty():
				_calm(a)
		S.CHARGE:
			_charge(a, minutes, now)
		S.STALK:
			_stalk(a, now)
		S.CHASE:
			_chase(a, minutes, now)
		S.EAT:
			a.timer -= minutes
			if a.timer <= 0.0:
				_calm(a)
		S.DRINK:
			if a.path.is_empty():
				if _near_water(a.cell):
					a.thirst = 0.0
				_calm(a)
		S.SLEEP:
			if is_active(a, hour):
				_calm(a)
		S.WANDER:
			_wander(a, minutes, now, hour)


func _calm(a: Animal) -> void:
	a.state = S.WANDER
	a.speed = a.spec()["walk"]
	a.prey = null
	a.timer = rng.randf_range(10.0, 40.0)


func _wander(a: Animal, minutes: float, now: float, hour: float) -> void:
	if escort_until > now and _escorts(a):
		if a.distance_to_cell(player.cell) > 2 and a.path.is_empty() and now >= a.next_try:
			if not a.go(_climbable_near(player.cell + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1)), player.cell)):
				a.next_try = now + 30.0
		return
	if not is_active(a, hour) and not a.tamed:
		a.state = S.SLEEP
		a.path.clear()
		return
	if a.thirst > 60.0:
		if _go_drink(a):
			return
	if a.spec()["predator"] and not a.tamed and not a.young and a.hunger > HUNT_HUNGER and now >= a.calm_until:
		if _start_hunt(a, hour):
			return
	# Cubs stay at the den while the mother hunts.
	if a.young and a.species == "jaguar" and not a.tamed:
		if a.distance_to_cell(a.home) > 1 and a.path.is_empty():
			a.go(a.home)
		return
	# Herd followers stay near their leader.
	if a.herd >= 0 and not a.leader:
		var l := _leader(a.herd)
		if l != null and a.distance_to_cell(l.cell) > 3 and a.path.is_empty():
			if not a.go_line(l.cell + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))) and a.distance_to_cell(l.cell) > 10:
				a.go(_climbable_near(l.cell, l.cell))
		return
	if a.tamed and lives_in_pen(a):
		var pr := pen_at(a.home)
		if not pr.has_area():
			a.home = _pen_spot(a)
			pr = pen_at(a.home)
		if not pr.has_point(a.cell):
			if a.path.is_empty() and now >= a.next_try and not a.go(_pen_spot(a)):
				a.next_try = now + 60.0
			return
		a.timer -= minutes
		if a.timer <= 0.0 and a.path.is_empty():
			a.timer = rng.randf_range(40.0, 120.0)
			a.go_line(_pen_spot(a))
		return
	# Your free animals stay by their shelter, where you can see them.
	if a.tamed and not a.in_moat:
		var base := free_home(a)
		if base.x >= 0 and a.home.distance_squared_to(base) > 16:
			a.home = base
	a.timer -= minutes
	if a.timer <= 0.0 and a.path.is_empty():
		a.timer = rng.randf_range(40.0, 120.0)
		var r: int = 4 if a.tamed else a.spec()["territory"]
		var t := a.home + Vector2i(rng.randi_range(-r, r), rng.randi_range(-r, r))
		if a.distance_to_cell(a.home) > r * 2:
			a.go(_climbable_near(a.home, a.home))
		else:
			a.go_line(t)


# --- prey: fear and flight ------------------------------------------------

func _prey_alerts(a: Animal, minutes: float, now: float) -> void:
	if a.state == S.FLEE or a.state == S.CHARGE:
		return
	for j in _predators:
		var d := a.distance_to_cell(j.cell)
		if (j.state == S.CHASE and d <= 5) or (j.state == S.STALK and d <= 2):
			_flee_herd(a, j.cell, now)
			return
	if player.state == Player.State.DEAD:
		return
	var dp := a.distance_to_cell(player.cell)
	var alarmed: bool = a.herd >= 0 and herds.has(a.herd) and herds[a.herd]["alarm_until"] > now
	if alarmed and dp <= BOAR_DETECT_RADIUS + 1:
		_flee_herd(a, player.cell, now)
	elif dp <= BOAR_DETECT_RADIUS:
		var p := BOAR_DETECT_PER_MINUTE * minutes * (0.5 if not is_active(a, clock.hour_f()) else 1.0)
		if rng.randf() < p:
			_flee_herd(a, player.cell, now)


func _flee_herd(a: Animal, from: Vector2i, now: float) -> void:
	var group: Array[Animal] = [a]
	if a.herd >= 0:
		group = _herd_members(a.herd)
		if herds.has(a.herd):
			herds[a.herd]["alarm_until"] = now + HERD_ALARM_MINUTES
	for m in group:
		_flee(m, from)


func _flee(a: Animal, from: Vector2i) -> void:
	var dir := Vector2(a.cell - from)
	if dir.length() < 0.5:
		dir = Vector2.RIGHT.rotated(rng.randf() * TAU)
	var t := a.cell + Vector2i((dir.normalized() * FLEE_DISTANCE).round())
	a.state = S.FLEE
	a.speed = a.spec()["run"]
	a.prey = null
	if not a.go_line(t):
		a.go_line(a.cell + Vector2i(rng.randi_range(-4, 4), rng.randi_range(-4, 4)))


func _charge(a: Animal, minutes: float, now: float) -> void:
	a.timer -= minutes
	if player.state == Player.State.DEAD or a.timer <= 0.0:
		_calm(a)
		return
	if a.distance_to_cell(player.cell) <= 1:
		player.hurt(BOAR_CHARGE_DAMAGE, "¡Un jabalí te embiste!")
		_flee(a, player.cell)
	elif a.path.is_empty() or a.target_cell != player.cell:
		a.target_cell = player.cell
		a.go(player.cell)


# --- predators: the hunt --------------------------------------------------

func _start_hunt(a: Animal, hour: float) -> bool:
	var smell: int = a.spec()["smell"]
	var best: Node2D = null
	var best_d := smell + 1
	for b in animals:
		if b != a and not b.spec()["predator"] and b.state != S.DEAD and b.species != "boa" and not b.in_moat and not b.ridden:
			var d := a.distance_to_cell(b.cell)
			if d < best_d and not _near_fire(b.cell, a):
				best_d = d
				best = b
	for m in colony.monkeys:
		if m.state == Monkey.State.CAPTIVE or m.is_human() or (m.is_robust() and m.is_adult()) or colony.in_pen(m):
			continue
		var d := a.distance_to_cell(m.cell)
		if d < best_d and d <= 8 and not _near_fire(m.cell, a):
			best_d = d
			best = m
	var dp := a.distance_to_cell(player.cell)
	if dp < best_d and _player_vulnerable(a):
		best = player
	if best == null:
		return false
	a.prey = best
	a.state = S.STALK
	a.speed = a.spec()["walk"]
	a.target_cell = _cell_of(best)
	a.go(_climbable_near(a.target_cell, a.target_cell))
	return true


func _stalk(a: Animal, now: float) -> void:
	if not _prey_valid(a):
		_calm(a)
		return
	var pc := _cell_of(a.prey)
	if a.distance_to_cell(pc) <= STALK_RANGE:
		a.state = S.CHASE
		a.speed = a.spec()["run"]
		a.timer = CHASE_MAX_MINUTES
		return
	if a.path.is_empty() or Vector2(a.target_cell).distance_to(Vector2(pc)) > 2.0:
		a.target_cell = pc
		if not a.go(_climbable_near(pc, pc)):
			_calm(a)


func _chase(a: Animal, minutes: float, now: float) -> void:
	if not _prey_valid(a):
		_calm(a)
		return
	a.timer -= minutes
	if a.timer <= 0.0:
		a.calm_until = now + 180.0
		_calm(a)
		return
	var pc := _cell_of(a.prey)
	if a.distance_to_cell(pc) <= 1:
		_strike(a, now)
	elif a.path.is_empty() or a.target_cell != pc:
		a.target_cell = pc
		if not a.go(_climbable_near(pc, pc)):
			# Can't reach the prey (water, walls): give up.
			_calm(a)


func _strike(a: Animal, now: float) -> void:
	var prey := a.prey
	if prey is Animal:
		var b := prey as Animal
		var seen := b.visible
		_kill(b)
		a.hunger = 0.0
		a.state = S.EAT
		a.timer = EAT_MINUTES
		a.path.clear()
		if seen:
			said.emit("Un jaguar cazó un %s." % b.spec()["name"])
	elif prey is Monkey:
		var m := prey as Monkey
		if rng.randf() < MONKEY_CATCH_CHANCE:
			var text := "¡Un jaguar mató a uno de tus monos!" if m.tamed else ""
			colony._kill(m, text)
			a.hunger = 0.0
			a.state = S.EAT
			a.timer = EAT_MINUTES
			a.path.clear()
		else:
			a.calm_until = now + 60.0
			_calm(a)
	elif prey == player:
		var spear := research.has("spear")
		if spear:
			player.hurt(JAGUAR_DAMAGE_WITH_SPEAR, "¡Un jaguar te ataca! Lo hieres con tu lanza y huye.")
			a.calm_until = now + 3.0 * 1440.0
		else:
			player.hurt(JAGUAR_DAMAGE, "¡Un jaguar te ataca en la oscuridad! Te hiere y se aleja.")
			a.calm_until = now + 1440.0
		a.wary_until = a.calm_until
		_flee(a, player.cell)


func _player_vulnerable(a: Animal) -> bool:
	if player.state == Player.State.DEAD or clock.total_minutes < a.wary_until:
		return false
	if player.boat != "":
		return false
	if _near_fire(player.cell, a) or world.near(player.cell, TileTypes.Obj.SHELTER, 1):
		return false
	var escort := 0
	for m in colony.tamed_monkeys():
		if m.distance_to_cell(player.cell) <= 3:
			escort += 1
	if escort >= SAFE_IN_GROUP:
		return false
	return is_active(a, clock.hour_f()) or player.health < 50.0


func _prey_valid(a: Animal) -> bool:
	var p := a.prey
	if p == null or not is_instance_valid(p):
		return false
	if p is Animal and (p as Animal).state == S.DEAD:
		return false
	if p is Monkey and (p as Monkey).state == Monkey.State.CAPTIVE:
		return false
	if p == player:
		if clock.total_minutes < a.rage_until and player.state != Player.State.DEAD:
			return true
		return _player_vulnerable(a)
	return not _near_fire(_cell_of(p), a)


func _cell_of(n: Node2D) -> Vector2i:
	if n is Creature:
		return (n as Creature).cell
	return (n as Player).cell


func _near_fire(c: Vector2i, a: Animal) -> bool:
	var r: int = a.spec()["fears_fire"]
	if r <= 0:
		return false
	for f in world.fires:
		if maxi(absi(f.x - c.x), absi(f.y - c.y)) <= r:
			return true
	return false


func _roar(hour: float) -> void:
	if hour < 18.0 and hour >= 6.0:
		return
	if _roared_day == clock.day() or player.state == Player.State.DEAD:
		return
	for a in animals:
		if a.species == "jaguar" and not a.visible and a.state != S.SLEEP and a.distance_to_cell(player.cell) <= 12:
			_roared_day = clock.day()
			said.emit("Escuchas el rugido de un jaguar en la oscuridad... no está lejos.")
			return


# --- hunting with a spear -------------------------------------------------

func spear_throw(a: Animal) -> void:
	if a == null or not is_instance_valid(a) or a.state == S.DEAD:
		return
	var now := clock.total_minutes
	var calm: bool = a.state != S.FLEE and not (a.herd >= 0 and herds.has(a.herd) and herds[a.herd]["alarm_until"] > now)
	var chance := SPEAR_HIT_JAGUAR if a.species == "jaguar" else SPEAR_HIT + (SPEAR_HIT_CALM_BONUS if calm else 0.0)
	if research.has("bow"):
		chance += BOW_BONUS
	chance = minf(0.95, chance + player.shot_bonus())
	if rng.randf() < chance:
		var sp := a.spec()
		var name: String = sp["name"]
		var herd := a.herd
		var at := a.cell
		_kill(a)
		if a.species == "jaguar":
			player.add_item("jaguar_pelt", 1)
			said.emit("¡Mataste al jaguar! Su piel impone respeto.")
		else:
			player.add_item("meat", 1 if a.young else int(sp["meat"]))
			player.add_item("hide", sp["hide"])
			player.add_item("bone", sp["bone"])
			said.emit("¡Cazaste un %s! Carne, piel y hueso. Ásala en la fogata: se pudre pronto." % name)
		if herd >= 0:
			var rest := _herd_members(herd)
			if not rest.is_empty():
				_flee_herd(rest[0], at, now)
		return
	said.emit("¡Fallas la lanza!")
	if a.species == "jaguar":
		a.prey = player
		a.state = S.CHASE
		a.speed = a.spec()["run"]
		a.timer = CHASE_MAX_MINUTES
		a.wary_until = 0.0
		return
	var group: Array[Animal] = [a]
	if a.herd >= 0:
		group = _herd_members(a.herd)
	var adults: Array[Animal] = []
	for m in group:
		if not m.young:
			adults.append(m)
	_flee_herd(a, player.cell, now)
	if not adults.is_empty() and a.species == "boar" and rng.randf() < BOAR_CHARGE_CHANCE:
		var c: Animal = adults[rng.randi() % adults.size()]
		c.state = S.CHARGE
		c.speed = c.spec()["run"]
		c.timer = 15.0
		c.path.clear()
		said.emit("¡Un jabalí se te viene encima!")


# --- helpers --------------------------------------------------------------

func _spawn() -> void:
	var jaguar_homes: Array[Vector2i] = []
	var tries := 0
	while jaguar_homes.size() < JAGUARS and tries < 3000:
		tries += 1
		var c := _random_cell()
		if not world.is_climbable(c) or not _far_from(c, world.spawn, 18.0, 45.0) or not _apart(c, jaguar_homes, 20.0):
			continue
		if world.find_climb_path(world.spawn, c).is_empty():
			continue
		# The den (first jaguar) is in a clearing you can walk to.
		if jaguar_homes.is_empty() and (not world.is_walkable(c) or world.find_path(world.spawn, c).is_empty()):
			continue
		jaguar_homes.append(c)
		var jg := _new_animal(c, "jaguar")
		jg.hunger = rng.randf_range(10.0, 50.0)
		jg.female = jaguar_homes.size() != 2
		if jaguar_homes.size() == 1:
			# The first female has a den with cubs.
			jg.herd = 1000
			_index_tick = -1.0
			for k in rng.randi_range(1, 2):
				var cub := _new_animal(c, "jaguar")
				cub.young = true
				cub.age_days = rng.randf_range(2.0, 8.0)
				cub.herd = 1000
				_index_tick = -1.0
				cub.female = rng.randf() < 0.5
				cub.home = c
	_spawn_boas()
	var herd_homes: Array[Vector2i] = []
	tries = 0
	while herd_homes.size() < BOAR_HERDS and tries < 3000:
		tries += 1
		var c := _random_cell()
		if world.obj_at(c) != TileTypes.Obj.NONE or not world.is_climbable(c):
			continue
		if not _far_from(c, world.spawn, 10.0, 40.0) or not _apart(c, herd_homes, 12.0):
			continue
		if world.find_climb_path(world.spawn, c).is_empty():
			continue
		var id := herd_homes.size()
		herd_homes.append(c)
		herds[id] = {"home": c, "alarm_until": -1.0}
		var n := rng.randi_range(HERD_MIN, HERD_MAX)
		for k in n:
			var b := _new_animal(_climbable_near(c + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1)), c), "boar")
			b.home = c
			b.herd = id
			_index_tick = -1.0
			b.leader = k == 0
			b.young = k > 2 and rng.randf() < 0.3
			b.female = k == 1 or (k > 1 and rng.randf() < 0.5)
			b.age_days = rng.randf_range(2.0, 15.0) if b.young else rng.randf_range(25.0, 80.0)
			b.hunger = rng.randf_range(10.0, 50.0)
			b.thirst = rng.randf_range(10.0, 50.0)
	# Horses and the far wildlife last, so the start stays as it was.
	_spawn_horses()
	_spawn_far()


## Wild horse herds in the northern plains, each with a lead mare.
func _spawn_horses() -> void:
	var homes: Array[Vector2i] = []
	var tries := 0
	while homes.size() < HORSE_HERDS and tries < 6000:
		tries += 1
		var c := _random_cell()
		if world.region_at(c) != WorldGen.R.PLAINS or not world.is_walkable(c) or not _apart(c, homes, 30.0):
			continue
		var id: int = (herds.keys().max() + 1) if not herds.is_empty() else 0
		id = maxi(id, 2000)
		while herds.has(id):
			id += 1
		homes.append(c)
		herds[id] = {"home": c, "alarm_until": -1.0}
		for k in rng.randi_range(HORSE_HERD.x, HORSE_HERD.y):
			var hz := _new_animal(_climbable_near(c + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)), c), "horse")
			hz.home = c
			hz.herd = id
			_index_tick = -1.0
			hz.leader = k == 0
			hz.female = k == 0 or (k > 1 and rng.randf() < 0.6)
			hz.young = k > 2 and rng.randf() < 0.25
			hz.age_days = rng.randf_range(5.0, 20.0) if hz.young else rng.randf_range(40.0, 200.0)


## Wildlife over the whole continent (the start area has its own): jaguars
## in the forests, boar herds, deer on the open lands, more boas in swamps.
const FAR_JAGUARS := 14
const FAR_BOAR_HERDS := 16
const DEER_HERDS := 12
const FAR_BOAS := 8


func _spawn_far() -> void:
	var forest := [WorldGen.R.JUNGLE, WorldGen.R.RESIN_VALLEY, WorldGen.R.BAMBOO, WorldGen.R.COLD_FOREST]
	var homes: Array[Vector2i] = []
	var tries := 0
	var made := 0
	while made < FAR_JAGUARS and tries < 20000:
		tries += 1
		var c := _random_cell()
		if not (world.region_at(c) in forest) or not world.is_climbable(c) or not _far_from(c, world.spawn, 50.0, 9999.0) or not _apart(c, homes, 28.0):
			continue
		homes.append(c)
		var j := _new_animal(c, "jaguar")
		j.hunger = rng.randf_range(10.0, 50.0)
		j.female = rng.randf() < 0.5
		j.age_days = rng.randf_range(100.0, 900.0)
		made += 1
	_spawn_far_herds("boar", FAR_BOAR_HERDS, [WorldGen.R.JUNGLE, WorldGen.R.PLAINS, WorldGen.R.RESIN_VALLEY, WorldGen.R.DELTA, WorldGen.R.BAMBOO], Vector2i(5, 9))
	_spawn_far_herds("deer", DEER_HERDS, [WorldGen.R.PLAINS, WorldGen.R.COLD_FOREST, WorldGen.R.CANYON, WorldGen.R.RED_LANDS], Vector2i(4, 8))
	var boas := 0
	tries = 0
	while boas < FAR_BOAS and tries < 8000:
		tries += 1
		var c := _random_cell()
		var g := world.ground_at(c)
		if g != TileTypes.Ground.MUD or not world.is_climbable(c) or not _near_water(c) or not _far_from(c, world.spawn, 40.0, 9999.0):
			continue
		_new_animal(c, "boa").timer = rng.randf_range(0.0, 300.0)
		boas += 1


func _spawn_far_herds(sp: String, count: int, regions: Array, size: Vector2i) -> void:
	var homes: Array[Vector2i] = []
	for h in herds.values():
		homes.append(h["home"])
	var made := 0
	var tries := 0
	while made < count and tries < 20000:
		tries += 1
		var c := _random_cell()
		if not (world.region_at(c) in regions) or not world.is_walkable(c) or not _far_from(c, world.spawn, 45.0, 9999.0) or not _apart(c, homes, 24.0):
			continue
		homes.append(c)
		var id: int = maxi(3000, (herds.keys().max() + 1) if not herds.is_empty() else 0)
		while herds.has(id):
			id += 1
		herds[id] = {"home": c, "alarm_until": -1.0}
		for k in rng.randi_range(size.x, size.y):
			var b := _new_animal(_climbable_near(c + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)), c), sp)
			b.home = c
			b.herd = id
			b.leader = k == 0
			b.female = k == 1 or (k > 1 and rng.randf() < 0.55)
			b.young = k > 2 and rng.randf() < 0.25
			b.age_days = rng.randf_range(3.0, 15.0) if b.young else rng.randf_range(30.0, 150.0)
		made += 1
	_index_tick = -1.0


## Get on a tamed adult horse next to you.
func mount(a: Animal) -> bool:
	if a == null or a.species != "horse" or not a.tamed or a.young:
		return false
	if not research.has("horses"):
		said.emit("Necesitas Doma de caballos para montarlo.")
		return false
	if player.boat != "":
		said.emit("Baja del bote primero.")
		return false
	if a.distance_to_cell(player.cell) > 2:
		said.emit("Acércate al caballo para montarlo.")
		return false
	a.ridden = true
	a.visible = false
	a.path.clear()
	player.riding = true
	player._horse_fur = a._fur
	player.queue_redraw()
	said.emit("Montas el caballo. Vas mucho más rápido.")
	return true


func ridden_horse() -> Animal:
	for a in animals:
		if a.ridden:
			return a
	return null


func dismount() -> void:
	var a := ridden_horse()
	player.riding = false
	if a == null:
		return
	a.ridden = false
	a.cell = player.cell
	a.position = player.position + Vector2(6, 0)
	a.home = free_home(a)
	a.visible = true
	player.queue_redraw()
	said.emit("Te bajas del caballo.")


func _spawn_boas() -> void:
	var n := 0
	var tries := 0
	while n < BOAS and tries < 4000:
		tries += 1
		var c := _random_cell()
		var g := world.ground_at(c)
		if (g != TileTypes.Ground.MUD and g != TileTypes.Ground.SAND) or not world.is_climbable(c) or not _near_water(c):
			continue
		if Vector2(c).distance_to(Vector2(world.spawn)) < 8.0:
			continue
		_new_animal(c, "boa").timer = rng.randf_range(0.0, 300.0)
		n += 1


func _new_animal(c: Vector2i, sp: String) -> Animal:
	var a := Animal.new()
	a.z_index = 4
	add_child(a)
	_lod.dirty()
	a.setup(world, c, sp, rng)
	animals.append(a)
	_index_tick = -1.0
	return a


func _kill(a: Animal) -> void:
	_index_tick = -1.0
	if a.ridden:
		a.ridden = false
		player.riding = false
		player.queue_redraw()
		said.emit("Tu caballo cae muerto bajo tus piernas.")
	if a.corral == CARRIED:
		player.carrying_cage = false
	a.state = S.DEAD
	animals.erase(a)
	a.queue_free()
	if a.leader and a.herd >= 0:
		var rest := _herd_members(a.herd)
		if not rest.is_empty():
			rest[0].leader = true


## Herds indexed once per tick (looking them up animal by animal over the
## whole list was quadratic, and with the horse herds it got slow).
var _herd_index := {}
var _leader_index := {}
var _index_tick := -1.0


func _reindex() -> void:
	if _index_tick == clock.total_minutes:
		return
	_index_tick = clock.total_minutes
	_herd_index.clear()
	_leader_index.clear()
	for a in animals:
		if a.herd < 0 or a.state == S.DEAD:
			continue
		if not _herd_index.has(a.herd):
			_herd_index[a.herd] = []
		_herd_index[a.herd].append(a)
		if a.leader:
			_leader_index[a.herd] = a


func _leader(herd: int) -> Animal:
	_reindex()
	var l: Animal = _leader_index.get(herd, null)
	if l != null and (not is_instance_valid(l) or l.state == S.DEAD or l.herd != herd):
		return null
	return l


func _herd_members(herd: int) -> Array[Animal]:
	_reindex()
	var out: Array[Animal] = []
	for a in _herd_index.get(herd, []):
		if is_instance_valid(a) and a.herd == herd and a.state != S.DEAD:
			out.append(a)
	return out


## Where each home's animals drink (searched once; NO_WATER if none near).
var _water_spots := {}
const NO_WATER := Vector2i(-9, -9)


func _go_drink(a: Animal) -> bool:
	if a.timer > 0.0 and not a.path.is_empty():
		return false
	var key := a.home / 8
	if _water_spots.has(key):
		var spot: Vector2i = _water_spots[key]
		if spot == NO_WATER:
			# No water near their land: they drink from puddles and dew.
			a.thirst = 0.0
			return false
		if a.go(spot):
			a.state = S.DRINK
			return true
	var best := Vector2i(-1, -1)
	for r in range(1, 21):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := a.cell + Vector2i(dx, dy)
				if world.is_climbable(c) and _near_water(c):
					best = c
					break
			if best.x >= 0:
				break
		if best.x >= 0:
			break
	_water_spots[key] = best if best.x >= 0 else NO_WATER
	if best.x >= 0 and a.go(best):
		a.state = S.DRINK
		return true
	a.thirst = 0.0
	return false


func _near_water(c: Vector2i) -> bool:
	for n in world.neighbors8(c):
		if world.ground_at(n) == TileTypes.Ground.WATER:
			return true
	return false


func _climbable_near(c: Vector2i, fallback: Vector2i) -> Vector2i:
	c = Vector2i(clampi(c.x, 0, world.width - 1), clampi(c.y, 0, world.height - 1))
	for r in 5:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if world.is_climbable(n):
					return n
	return fallback


func _random_cell() -> Vector2i:
	return Vector2i(rng.randi_range(2, world.width - 3), rng.randi_range(2, world.height - 3))


func _far_from(c: Vector2i, from: Vector2i, lo: float, hi: float) -> bool:
	var d := Vector2(c).distance_to(Vector2(from))
	return d >= lo and d <= hi


func _apart(c: Vector2i, others: Array[Vector2i], dist: float) -> bool:
	for o in others:
		if Vector2(o).distance_to(Vector2(c)) < dist:
			return false
	return true


func _say_once(key: String, text: String) -> void:
	if not _said.has(key):
		_said[key] = true
		said.emit(text)


# --- cage traps and the beasts pen ----------------------------------------

## The insides of all your beasts pens.
func _pens() -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	if colony == null or colony.complexes == null:
		return out
	for cx in colony.complexes.all_of("beasts"):
		out.append(Complexes.inside(cx["rect"]))
	return out


## A beasts pen (inside its fence), or an empty rect if you have none.
func pen_rect() -> Rect2i:
	var p := _pens()
	return p[0] if not p.is_empty() else Rect2i()


## The pen (inside) that holds a cell, or an empty rect.
func pen_at(c: Vector2i) -> Rect2i:
	for r in _pens():
		if r.has_point(c):
			return r
	return Rect2i()


## Where an animal of the pen lives: the pen it's already in, or the one
## with the fewest animals (so several pens fill up evenly).
func _home_pen(a: Animal) -> Rect2i:
	var here := pen_at(a.home)
	if here.has_area():
		return here
	here = pen_at(a.cell)
	if here.has_area():
		return here
	var best := Rect2i()
	var fewest := 1 << 30
	for r in _pens():
		var n := 0
		for b in animals:
			if b != a and (b.tamed or b.penned) and (r.has_point(b.cell) or r.has_point(b.home)):
				n += 1
		var per_tile := n * 1000 / maxi(1, r.get_area())
		if per_tile < fewest:
			fewest = per_tile
			best = r
	return best


## Lives in the beasts pen: a caught wild jaguar, or a tamed animal of a
## species you sent there (not while riding it or it walks with you).
func lives_in_pen(a: Animal) -> bool:
	if a.penned:
		return true
	if not a.tamed or a.ridden or a.pen_out or not pen_rect().has_area():
		return false
	if a.pen_keep:
		return true
	# All the young grow up in the beasts complex.
	return a.species in PEN_SPECIES if a.young else pen_has(a.species, a.female)


func pen_has(sp: String, female: bool) -> bool:
	return pen_species.has(sp + ("_f" if female else "_m"))


func pen_any(sp: String) -> bool:
	return pen_has(sp, true) or pen_has(sp, false)


## Your adult tamed animals of a species and sex (those in a pen first,
## then the oldest): who goes when you choose to slaughter one.
func adults_of(sp: String, female: bool) -> Array[Animal]:
	var out: Array[Animal] = []
	for a in tamed_animals():
		if a.species == sp and a.female == female and not a.young and not a.ridden and not a.in_moat:
			out.append(a)
	out.sort_custom(func(x: Animal, y: Animal) -> bool:
		var xi := in_pen(x)
		var yi := in_pen(y)
		if xi != yi:
			return xi
		return x.age_days > y.age_days)
	return out


func in_pen(a: Animal) -> bool:
	return (a.tamed or a.penned) and pen_at(a.cell).has_area()


## Send (or take out) your tamed animals of a species to the pen: all, or
## only the males ("m") or the females ("f").
func send_to_pen(sp: String, on: bool, sex := "") -> void:
	if on and not pen_rect().has_area():
		said.emit("Primero marca un complejo de Crianza de bestias (Construir → Complejo).")
		return
	var sexes: Array = ["m", "f"] if sex == "" else [sex]
	for x in sexes:
		if on:
			pen_species[sp + "_" + x] = true
			# Sending them in again takes the grown-up ones too.
			for a in tamed_animals():
				if a.species == sp and a.female == (x == "f"):
					a.pen_out = false
		else:
			pen_species.erase(sp + "_" + x)
			for a in tamed_animals():
				if a.species == sp and a.female == (x == "f"):
					a.pen_keep = false
	var who: String = SPECIES_PLURAL[sp] if sex == "" else "%s %s" % [SPECIES_PLURAL[sp], "machos" if sex == "m" else "hembras"]
	if on:
		said.emit("Tus %s viven ahora en el complejo de bestias. Con macho y hembra ahí crían 3× más seguido." % who)
	else:
		said.emit("Tus %s vuelven a andar por tu base." % who)
	for a in tamed_animals():
		if a.species == sp and not a.ridden:
			a.home = _pen_spot(a) if lives_in_pen(a) else free_home(a)
			a.timer = 0.0


## Where a free tamed animal lives: the shelter you sent it to, or the main base.
func free_home(a: Animal) -> Vector2i:
	if a.shelter.x >= 0 and world.obj_at(a.shelter) == TileTypes.Obj.SHELTER:
		return a.shelter
	return colony.base_cell()


## Where it lives now, in words.
func where_text(a: Animal) -> String:
	if a.in_moat:
		return "en tu foso"
	if a.ridden:
		return "contigo (lo montas)"
	if lives_in_pen(a):
		return "en el complejo de bestias"
	return "en " + colony.base_name(free_home(a))


## Send a species (sex "m", "f" or "" for both; or just one animal) to live
## by a shelter, out of the beasts complex. The young keep growing up in the
## complex if you have one.
func send_to_shelter(sp: String, sex: String, shelter: Vector2i, only: Animal = null) -> int:
	var main := shelter == colony.base_cell()
	if only == null:
		for x in (["m", "f"] if sex == "" else [sex]):
			pen_species.erase(sp + "_" + x)
	var n := 0
	for a in tamed_animals():
		if a.species != sp or a.ridden or a.in_moat:
			continue
		if only != null and a != only:
			continue
		if only == null and sex != "" and a.female != (sex == "f"):
			continue
		a.shelter = Vector2i(-1, -1) if main else shelter
		a.pen_keep = false
		if only != null:
			a.pen_out = true
		a.home = _pen_spot(a) if lives_in_pen(a) else free_home(a)
		a.path.clear()
		a.timer = 0.0
		n += 1
	var who: String = only.spec()["name"] if only != null else (SPECIES_PLURAL[sp] if sex == "" else "%s %s" % [SPECIES_PLURAL[sp], "machos" if sex == "m" else "hembras"])
	if n > 0:
		if only != null:
			said.emit("Tu %s se va a vivir a %s." % [who, colony.base_name(shelter)])
		else:
			said.emit("Tus %s se van a vivir a %s." % [who, colony.base_name(shelter)])
	return n


## Census lines for your tamed animals, like the monkeys'.
func census_lines() -> Array[String]:
	var out: Array[String] = []
	for sp in PEN_SPECIES:
		var mine := tamed_animals().filter(func(a: Animal) -> bool: return a.species == sp and not a.in_moat)
		var wild_pen := animals.filter(func(a: Animal) -> bool: return a.species == sp and a.penned and a.state != S.DEAD)
		var corral := animals.filter(func(a: Animal) -> bool: return a.species == sp and a.state == S.CAPTIVE and not a.tamed and a.corral.x >= 0 and a.corral != CARRIED)
		if mine.is_empty() and wild_pen.is_empty() and corral.is_empty():
			continue
		var males := 0
		var females := 0
		var pregnant := 0
		var young := 0
		var born := 0
		var where := {}
		for a: Animal in mine:
			if a.young:
				young += 1
			elif a.female:
				females += 1
				if a.pregnant_days >= 0:
					pregnant += 1
			else:
				males += 1
			if a.born_here:
				born += 1
			var w := where_text(a)
			where[w] = where.get(w, 0) + 1
		var title: String = SPECIES_PLURAL[sp]
		out.append("")
		out.append("%s: %d" % [title.capitalize(), mine.size()])
		out.append("  Machos adultos: %d" % males)
		out.append("  Hembras adultas: %d (preñadas: %d)" % [females, pregnant])
		out.append("  Crías: %d" % young)
		out.append("  Nacidos contigo: %d" % born)
		var parts: Array[String] = []
		for w in where:
			parts.append("%s %d" % [w, where[w]])
		if not parts.is_empty():
			out.append("  Dónde: " + ", ".join(parts))
		if not wild_pen.is_empty():
			out.append("  Salvajes en tu complejo (crían, no se doman): %d" % wild_pen.size())
		if not corral.is_empty():
			out.append("  En el corral sin domar: %d" % corral.size())
		out.append("  Comen: %s" % ("1 de carne al día cada uno" if sp == "jaguar" else "1 de fruta al día los adultos"))
		if sp == "jaguar" and (prey_meat > 0 or feed_boars):
			out.append("  Presa en el complejo: %d de carne%s" % [prey_meat, " (automático: les echas un jabalí cuando no hay)" if feed_boars else ""])
	return out


func _pen_spot(a: Animal) -> Vector2i:
	var r := _home_pen(a)
	if not r.has_area():
		return free_home(a)
	return r.position + Vector2i(rng.randi_range(0, r.size.x - 1), rng.randi_range(0, r.size.y - 1))


## The jaguar inside a cage, or null.
func caged_at(c: Vector2i) -> Animal:
	for a in animals:
		if a.state == S.CAPTIVE and a.corral == c and a.species == "jaguar":
			return a
	return null


func carried() -> Animal:
	for a in animals:
		if a.corral == CARRIED and a.state != S.DEAD:
			return a
	return null


## What tapping an empty cage does: "bait_cage" or "".
func cage_action(c: Vector2i) -> String:
	if not research.has("predators"):
		said.emit("Necesitas Doma de depredadores.")
		return ""
	if world.amount_at(c) > 0:
		said.emit("La jaula ya tiene carne. Aléjate y espera la noche.")
		return ""
	if player.inv.get("meat", 0) < Player.CAGE_BAIT:
		said.emit("Necesitas %d de carne para el cebo de la jaula." % Player.CAGE_BAIT)
		return ""
	return "bait_cage"


## Every hour: a hungry wild jaguar that smells a baited cage at night
## comes for it, if you're not nearby.
func _lure_cages(hour: float) -> void:
	if cages.is_empty() or (hour >= 6.0 and hour < 18.0):
		return
	for c in cages.keys():
		if world.amount_at(c) <= 0 or caged_at(c) != null or _cage_has_lured(c):
			continue
		if maxi(absi(player.cell.x - c.x), absi(player.cell.y - c.y)) <= CAGE_PLAYER_AWAY:
			continue
		var best: Animal = null
		var best_d := CAGE_SMELL * world.zone_factor(c, "capture")
		for a in _predators:
			if a.species != "jaguar" or a.leave_at > 0.0 or a.state == S.CHASE or a.state == S.LURED:
				continue
			var d := Vector2(a.cell).distance_to(Vector2(c))
			if d <= best_d:
				best_d = d
				best = a
		if best == null:
			continue
		best.state = S.LURED
		best.corral = c
		best.speed = best.spec()["walk"]
		if not best.go(c):
			best.state = S.WANDER
			best.corral = Vector2i(-1, -1)


func _cage_has_lured(c: Vector2i) -> bool:
	for a in _predators:
		if a.state == S.LURED and a.corral == c:
			return true
	return false


## Lured jaguars walk into the cage; the door drops behind them.
func _check_cages() -> void:
	if cages.is_empty():
		return
	for a in _predators:
		if a.state != S.LURED or not cages.has(a.corral):
			continue
		var c := a.corral
		if world.amount_at(c) <= 0:
			a.corral = Vector2i(-1, -1)
			_calm(a)
		elif a.cell == c:
			a.state = S.CAPTIVE
			a.captive_hours = 0.0
			a.hunger = 0.0
			a.path.clear()
			a.position = a._center(c)
			a.herd = -1
			_index_tick = -1.0
			world.set_amount(c, 0)
			said.emit("¡Cayó la puerta de la jaula! Atrapaste un jaguar %s. Llévalo a tu complejo de bestias: tócalo." % ("hembra" if a.female else "macho"))
		elif a.path.is_empty() and not a.go(c):
			a.corral = Vector2i(-1, -1)
			_calm(a)


## Feed a caged (or carried) jaguar.
func feed_caged(a: Animal) -> void:
	if player.inv.get("meat", 0) <= 0 and player.inv.get("jerky", 0) <= 0:
		said.emit("No tienes carne.")
		return
	if player.inv.get("meat", 0) > 0:
		player.inv["meat"] -= 1
	else:
		player.inv["jerky"] -= 1
	a.captive_hours = 0.0
	said.emit("El jaguar arranca la carne entre los barrotes.")


## You lift the cage (you walk at half speed until you set it down).
func carry_cage(c: Vector2i) -> void:
	var a := caged_at(c)
	if a == null:
		return
	a.corral = CARRIED
	cages.erase(c)
	world.set_obj(c, TileTypes.Obj.NONE)
	player.carrying_cage = true
	player.queue_redraw()
	said.emit("Cargas la jaula con el jaguar (vas a la mitad de velocidad). Entra a tu complejo de bestias para soltarlo ahí.")


func _carried(a: Animal, minutes: float) -> void:
	a.cell = player.cell
	a.position = player.position + Vector2(0, -10)
	_captive(a, minutes)
	if a.state == S.DEAD or not is_instance_valid(a):
		return
	if pen_at(player.cell).has_area():
		_release_in_pen(a)


func _release_in_pen(a: Animal) -> void:
	a.state = S.WANDER
	a.corral = Vector2i(-1, -1)
	a.penned = true
	a.tamed = false
	a.home = _pen_spot(a)
	a.hungry_days = 0
	a.speed = a.spec()["walk"]
	a.visible = true
	player.carrying_cage = false
	player.add_item("wood", 6)
	player.add_item("rope", 2)
	_index_tick = -1.0
	said.emit("Sueltas al jaguar en el complejo y desarmas la jaula (recuperas 6 de madera y 2 de cuerda). Es salvaje: no se doma, pero cría aquí y sus cachorros serán tuyos. Come 1 de carne al día.")


## Set the cage down outside the pen: the jaguar runs off and the cage breaks.
func drop_carried() -> void:
	var a := carried()
	player.carrying_cage = false
	if a == null:
		return
	a.state = S.WANDER
	a.corral = Vector2i(-1, -1)
	a.wary_until = clock.total_minutes + 720.0
	a.calm_until = clock.total_minutes + 720.0
	a.home = a.cell
	_flee(a, player.cell)
	said.emit("Abres la jaula: el jaguar sale de un salto y se pierde en la selva.")


## A caught wild jaguar living in the pen: paces inside, swipes at you if
## you get too close, breaks out if left without meat.
func _penned(a: Animal, minutes: float, now: float) -> void:
	var r := pen_at(a.home)
	if not r.has_area():
		if _pens().is_empty():
			_break_out(a, "Quitaste el complejo de bestias: el jaguar salvaje se fue a la selva.")
			return
		a.home = _pen_spot(a)
		r = pen_at(a.home)
	if player.state != Player.State.DEAD and a.distance_to_cell(player.cell) <= 1 and now >= a.calm_until and not a.young:
		a.calm_until = now + 240.0
		player.hurt(15.0, "¡El jaguar salvaje del complejo te tira un zarpazo! No es manso.")
	if not r.has_point(a.cell):
		if a.path.is_empty() and now >= a.next_try and not a.go(a.home):
			a.next_try = now + 60.0
		return
	a.timer -= minutes
	if a.timer <= 0.0 and a.path.is_empty():
		a.timer = rng.randf_range(40.0, 120.0)
		a.go_line(_pen_spot(a))
	if a.visible:
		a.refresh_look()


func _break_out(a: Animal, text: String) -> void:
	a.penned = false
	a.home = _climbable_near(a.cell + Vector2i(rng.randi_range(-20, 20), rng.randi_range(-20, 20)), a.cell)
	a.state = S.WANDER
	a.path.clear()
	said.emit(text)
