class_name Monkey
extends Creature
## A small monkey: abundant, fast-breeding species. Holds data and moves; the
## Colony decides what it does. Monkeys travel through the canopy, so trees
## and bushes don't block them (water, rocks, fires and huts do).

enum Sex { MALE, FEMALE }
enum State { WANDER, TO_BAIT, AT_BAIT, CAPTIVE, IDLE, GO_WORK, WORKING, RETURN, DEAD }

const WALK_TILES_PER_MINUTE := 0.9
const JUVENILE_AT := 10.0
const ADULT_AT := 25.0
## Small monkeys (abundant) and Robustos (scarce, strong). Ages in game days.
const SPECIES := {
	"small": {
		"name": "mono", "walk": 0.9, "juvenile_at": 10.0, "adult_at": 25.0, "gestation": 15,
		"tame_hours": 24.0, "tame_hours_veterans": 12.0, "scale": 1.0, "weight": 1, "eats": 1,
		"tasks": ["fruit", "wood", "fiber", "plants", "guard", "breed"], "fur_a": Color("8a5a30"), "fur_b": Color("4e321c"),
	},
	"robust": {
		"name": "Robusto", "walk": 0.7, "juvenile_at": 25.0, "adult_at": 60.0, "gestation": 26,
		"tame_hours": 48.0, "tame_hours_veterans": 24.0, "scale": 1.7, "weight": 2, "eats": 2,
		"tasks": ["wood", "stone", "build", "sow", "reforest", "breed"], "fur_a": Color("b0582e"), "fur_b": Color("7a3a1c"),
	},
	# People who joined your kingdom (annexed villages). Same worker brain.
	"human": {
		"name": "persona", "walk": 0.8, "juvenile_at": 20.0, "adult_at": 50.0, "gestation": 27,
		"tame_hours": 0.0, "tame_hours_veterans": 0.0, "scale": 1.0, "weight": 2, "eats": 2,
		"tasks": ["fruit", "wood", "fiber", "plants", "stone", "build", "sow", "reforest", "craft", "research", "hunt", "guard", "capture"],
		"fur_a": Color("b5845a"), "fur_b": Color("7a5434"),
	},
}

var species := "small"
var alpha := false
var sex := Sex.MALE
var age_days := 30.0
var tamed := false
var born_here := false
var troop := -1
var state := State.WANDER
var task := ""
## Free, so it went to help with your pending works by itself.
var helping := false
## Name of the complex this worker is bound to (set from the complex menu):
## lives there and only works inside it. "" = free.
var complex := ""
var target := Vector2i(-1, -1)
var trap := Vector2i(-1, -1)
var work_left := 0.0
var carry_kind := ""
var carry := 0
var hours_unfed := 0.0
var hungry_days := 0
var pregnant_days := -1
var wait := 0.0
## Game minute until which it follows you (whistle).
var escort_until := 0.0
## Working wherever you are while following you (its task is that job until
## you send it back to its base).
var away := false
## Left working at a spot (you went on without it); (-1,-1) = with you.
var anchor := Vector2i(-1, -1)
## Born in the breeding complex: stays in it, grown too, until you give it
## a job, whistle it or send it to a base.
var nursery := false
## An artisan set from Jobs to make one thing (recipe id), "" = your orders.
var craft_pick := ""
## On the boat with you (hidden, travels with you until you land).
var aboard := false
## The furnace or kiln this artisan keeps working ((-1,-1) = its base).
var station := Vector2i(-1, -1)
## Village a person came from (-1 for animals).
var origin := -1
## The shelter this worker lives at (-1,-1 = the main base).
var base := Vector2i(-1, -1)

const BREED_TASKS := {
	"breed_m": ["small", Sex.MALE], "breed_f": ["small", Sex.FEMALE],
	"breed_rm": ["robust", Sex.MALE], "breed_rf": ["robust", Sex.FEMALE],
}


static func is_breeding(task: String) -> bool:
	return task in BREED_TASKS


static func is_female_breeding(task: String) -> bool:
	return task == "breed_f" or task == "breed_rf"


static func is_male_breeding(task: String) -> bool:
	return task == "breed_m" or task == "breed_rm"
## Sick with fever: doesn't work.
var sick := false
## Artisan: the recipe being made right now ("" = none).
var craft_recipe := ""
## Animal a hunter is after (not saved).
var hunt_ref: Animal = null

var _fur := Color("7a4e2a")


const SAVED := [
	"species", "alpha", "sex", "age_days", "tamed", "born_here", "troop", "state", "cell", "task", "target",
	"trap", "work_left", "carry_kind", "carry", "hours_unfed", "hungry_days", "pregnant_days", "wait",
	"escort_until", "origin", "base", "sick", "craft_recipe", "helping", "complex", "away", "anchor", "nursery", "craft_pick", "aboard", "station",
]


func to_dict() -> Dictionary:
	var d := {}
	for k in SAVED:
		d[k] = get(k)
	return d


func from_dict(d: Dictionary) -> void:
	for k in SAVED:
		if d.has(k):
			set(k, d[k])
	path.clear()
	position = _center(cell)
	speed = spec()["walk"]
	_fur = (spec()["fur_a"] as Color).lerp(spec()["fur_b"], 0.5)


func _draw_person(s: float) -> void:
	draw_circle(Vector2(0, 5 * s), 3.5 * s, Color(0, 0, 0, 0.25))
	draw_rect(Rect2(Vector2(-2, -1) * s, Vector2(4, 5) * s), _fur)
	draw_rect(Rect2(Vector2(-2, 1) * s, Vector2(4, 2) * s), Color("6b4a2b") if task != "guard" else Color("8a8a8a"))
	draw_circle(Vector2(0, -3.5) * s, 2.2 * s, _fur)
	draw_rect(Rect2(Vector2(-2, -6) * s, Vector2(4, 1.5) * s), Color("1a1a1a"))
	draw_line(Vector2(-2, 0) * s, Vector2(2, 0) * s, Color("5fd65a"), 1.0)
	if task == "research":
		draw_circle(Vector2(4, -6) * s, 1.3, Color("f2d24b"))
	elif task == "hunt" or task == "guard":
		draw_line(Vector2(3, -6) * s, Vector2(3, 4) * s, Color("8a6238"), 1.0)
	if carry > 0:
		draw_circle(Vector2(3.0 * s, 1.0 * s), 1.4, Color("e23b3b") if carry_kind == "fruit" else Color("8a6238"))


## The Tiny sprite: its size by species and age, marks on top.
func _draw_sprite() -> void:
	var age := 1.0 if is_adult() else (0.6 if is_infant() else 0.8)
	var sprite := "monkey"
	var size := 0.75
	if is_human():
		sprite = "guard" if task == "guard" else ("woman" if sex == Sex.FEMALE else "man")
		size = 1.0
	elif is_robust():
		sprite = "robust_alpha" if alpha else "robust"
		size = 1.15 if alpha else 1.0
	var s := age * size
	var feet := Vector2(0, 7)
	draw_circle(Vector2(0, 6), 4.0 * s, Color(0, 0, 0, 0.22))
	Sprites.draw(self, sprite, feet, face_left, s)
	var top := feet.y - 16.0 * s
	if tamed:
		draw_line(Vector2(-3, top - 1), Vector2(3, top - 1), Color("5fd65a"), 1.0)
	if is_human() and task == "research":
		draw_circle(Vector2(5, top + 1), 1.4, Color("f2d24b"))
	if carry > 0:
		draw_circle(Vector2(5, 3), 1.6, Color("e23b3b") if carry_kind == "fruit" else Color("8a6238"))
	if pregnant_days >= 0:
		draw_circle(Vector2(-5, top + 2), 1.3, Color("f28aa8"))


func is_ally() -> bool:
	return tamed


## Your people walk on the ground; monkeys and Robustos go through the forest.
func uses_canopy() -> bool:
	return species != "human"


func setup(w: World, c: Vector2i, rng: RandomNumberGenerator, sp: String = "small") -> void:
	species = sp
	place(w, c, rng)
	speed = spec()["walk"]
	_fur = (spec()["fur_a"] as Color).lerp(spec()["fur_b"], rng.randf())


func spec() -> Dictionary:
	return SPECIES[species]


func is_robust() -> bool:
	return species == "robust"


func is_human() -> bool:
	return species == "human"


## Small monkeys climb into trees and bushes to work; the big ones work from beside.
func climbs() -> bool:
	return species == "small"


func can_do(task: String) -> bool:
	# Breeding is split by sex so you choose who goes.
	# Breeding: you choose the species and the sex.
	if task in BREED_TASKS:
		var want: Array = BREED_TASKS[task]
		return "breed" in spec()["tasks"] and species == want[0] and sex == want[1]
	return task in spec()["tasks"]


func is_adult() -> bool:
	return age_days >= float(spec()["adult_at"])


func is_infant() -> bool:
	return age_days < float(spec()["juvenile_at"])


func sex_text() -> String:
	return "macho" if sex == Sex.MALE else "hembra"


## Redraw only when how it looks changes (drawing every frame for every
## worker was most of the cost with a big colony on a phone).
var _look := 0


func refresh_look() -> void:
	var sig := hash([task, carry > 0, carry_kind, pregnant_days >= 0, is_adult(), is_infant(), tamed, alpha, species])
	if sig != _look:
		_look = sig
		queue_redraw()


func _draw() -> void:
	var s := (1.0 if is_adult() else (0.6 if is_infant() else 0.8)) * float(spec()["scale"])
	if Sprites.ready():
		_draw_sprite()
		return
	if is_human():
		_draw_person(s)
		return
	draw_circle(Vector2(0, 3.0 * s), 3.0 * s, Color(0, 0, 0, 0.25))
	draw_line(Vector2(2.0 * s, 1.0 * s), Vector2(5.0 * s, -2.5 * s), _fur.darkened(0.25), 1.0)
	draw_circle(Vector2.ZERO, 3.0 * s, _fur)
	draw_circle(Vector2(0, -3.5 * s), 2.3 * s, _fur)
	draw_circle(Vector2(0, -3.2 * s), 1.3 * s, Color("d9b38c"))
	if alpha and is_robust():
		draw_rect(Rect2(Vector2(-2.0 * s, -1.0 * s), Vector2(4.0 * s, 1.5)), Color("d9d9d9"))
	if tamed:
		draw_line(Vector2(-2.0 * s, -1.4 * s), Vector2(2.0 * s, -1.4 * s), Color("5fd65a"), 1.0)
	if carry > 0:
		var c := Color("e23b3b") if carry_kind == "fruit" else Color("8a6238")
		draw_circle(Vector2(3.0 * s, 1.0 * s), 1.4, c)
	if pregnant_days >= 0:
		draw_circle(Vector2(0, 0.8 * s), 1.6 * s, _fur.lightened(0.15))
