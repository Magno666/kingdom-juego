class_name Animal
extends Creature
## A wild animal driven by the shared brain in Fauna. Species parameters
## live in SPECIES (from docs/FAUNA.md); add a species by adding an entry.

enum State { WANDER, DRINK, SLEEP, FLEE, STALK, CHASE, EAT, CHARGE, DEAD, LURED, CAPTIVE }

## active: "day" or "night". prey: species it hunts. senses in tiles.
const SPECIES := {
	"jaguar": {
		"name": "jaguar", "active": "night", "social": "solitary",
		"walk": 0.7, "run": 2.4, "vision": 7, "smell": 10,
		"hunger_per_hour": 2.0, "thirst_per_hour": 2.5,
		"predator": true, "fears_fire": 4, "territory": 12,
		"meat": 0, "hide": 0, "bone": 0,
	},
	"boar": {
		"name": "jabalí", "active": "day", "social": "herd",
		"walk": 0.6, "run": 1.8, "vision": 6, "smell": 5,
		"hunger_per_hour": 3.0, "thirst_per_hour": 3.0,
		"predator": false, "fears_fire": 0, "territory": 6,
		"meat": 4, "hide": 1, "bone": 1,
	},
	"horse": {
		"name": "caballo", "active": "day", "social": "herd",
		"walk": 0.8, "run": 2.6, "vision": 9, "smell": 6,
		"hunger_per_hour": 3.0, "thirst_per_hour": 3.5,
		"predator": false, "fears_fire": 0, "territory": 10,
		"meat": 6, "hide": 2, "bone": 2,
	},
	"deer": {
		"name": "venado", "active": "day", "social": "herd",
		"walk": 0.8, "run": 2.8, "vision": 9, "smell": 8,
		"hunger_per_hour": 2.5, "thirst_per_hour": 3.0,
		"predator": false, "fears_fire": 0, "territory": 9,
		"meat": 4, "hide": 1, "bone": 1,
	},
	"boa": {
		"name": "boa", "active": "day", "social": "solitary",
		"walk": 0.25, "run": 0.5, "vision": 3, "smell": 3,
		"hunger_per_hour": 0.5, "thirst_per_hour": 0.5,
		"predator": false, "fears_fire": 0, "territory": 3,
		"meat": 3, "hide": 1, "bone": 0,
	},
}
## Tamed breeding per species: [gestation days, min litter, max litter, food].
const BREEDING := {
	"boar": [15, 2, 4, "fruit"],
	"jaguar": [10, 1, 3, "meat"],
	"horse": [30, 1, 1, "fruit"],
	"deer": [20, 1, 2, "fruit"],
}

## Grew up in the beasts complex: lives outside it unless you send it back.
var pen_out := false
## Grew up in the beasts complex: stays there until you send it out.
var pen_keep := false
## The shelter a free tamed animal lives by (-1,-1 = the main base).
var shelter := Vector2i(-1, -1)
const SAVED := [
	"species", "cell", "state", "herd", "leader", "young", "hunger", "thirst",
	"home", "target_cell", "timer", "calm_until", "wary_until",
	"tamed", "female", "age_days", "captive_hours", "corral", "pregnant_days", "hungry_days", "born_here",
	"in_moat", "rage_until", "ridden", "leave_at", "penned", "pen_out", "pen_keep", "shelter",
]
const ADULT_AT := 20.0

var species := "boar"
var state := State.WANDER
var herd := -1
var leader := false
var young := false
var hunger := 30.0
var thirst := 30.0
var home := Vector2i.ZERO
var target_cell := Vector2i(-1, -1)
var timer := 0.0
## Game minute until which it won't attack (after attacking or being hurt).
var calm_until := 0.0
## Game minute until which it stays away from people.
var wary_until := 0.0
var tamed := false
var female := false
var age_days := 40.0
var captive_hours := 0.0
var corral := Vector2i(-1, -1)
var pregnant_days := -1
var hungry_days := 0
var born_here := false
## A boa living in your moat.
var in_moat := false
## A furious animal (a mother whose cub you took) chases you no matter what.
var rage_until := 0.0
## You're riding it (it travels with you, hidden).
var ridden := false
## Someone else's war beast: it goes back home at this game minute.
var leave_at := 0.0
## A wild jaguar you caught, living in your beasts pen: it never tames,
## but it breeds there and its cubs are yours.
var penned := false
## Hunt target (not saved: re-acquired after loading).
var prey: Node2D = null
var _fur := Color.WHITE


func is_dead() -> bool:
	return state == State.DEAD


func spec() -> Dictionary:
	return SPECIES[species]


func is_ally() -> bool:
	return tamed


## A horse seen from above-side, drawn on any canvas item (also under riders).
## The Tiny sprite, with the same marks as before on top.
func _draw_sprite(s: float) -> void:
	var sprite: String = {"jaguar": "jaguar", "boar": "boar", "horse": "horse", "boa": "boa"}.get(species, "deer")
	if species == "deer" and not female and not young:
		sprite = "stag"
	var size: float = {"boar": 0.85, "boa": 0.8, "deer": 0.9}.get(species, 1.0) * s
	var feet := Vector2(0, 7)
	if species != "boa":
		draw_circle(Vector2(0, 6), 4.5 * size, Color(0, 0, 0, 0.22))
	Sprites.draw(self, sprite, feet, face_left, size, Color(1, 1, 1, 0.8) if in_moat else Color.WHITE)
	var top := feet.y - 16.0 * size
	if tamed:
		draw_line(Vector2(-3, top - 1), Vector2(3, top - 1), Color("5fd65a"), 1.0)
	elif penned:
		draw_line(Vector2(-3, top - 1), Vector2(3, top - 1), Color("e2632b"), 1.0)
	if state == State.SLEEP and species == "jaguar":
		draw_string(ThemeDB.fallback_font, Vector2(5, top + 2), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color.WHITE)
	if state == State.CAPTIVE and species == "jaguar":
		for x in [-6, -3, 0, 3, 6]:
			draw_line(Vector2(x, -8), Vector2(x, 7), Color("6e4a28"), 1.2)
		draw_line(Vector2(-7, -8), Vector2(7, -8), Color("3e2814"), 1.5)
		draw_line(Vector2(-7, 7), Vector2(7, 7), Color("3e2814"), 1.5)
	if state == State.FLEE or state == State.CHARGE or state == State.CHASE:
		draw_string(ThemeDB.fallback_font, Vector2(-2, top - 2), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("ff5a4a"))


## A horse sprite under a rider (feet at the creature's spot + offset).
static func draw_horse_sprite(ci: CanvasItem, left: bool, offset := Vector2.ZERO) -> void:
	ci.draw_circle(Vector2(0, 6) + offset, 5.0, Color(0, 0, 0, 0.22))
	Sprites.draw(ci, "horse", Vector2(0, 7) + offset, left, 1.1)


static func draw_horse(ci: CanvasItem, fur: Color, s: float, offset := Vector2.ZERO) -> void:
	var o := offset
	ci.draw_circle(o + Vector2(0, 5) * s, 5.0 * s, Color(0, 0, 0, 0.25))
	ci.draw_rect(Rect2(o + Vector2(-6, -2) * s, Vector2(11, 5) * s), fur)
	for lx in [-5.0, -3.0, 2.0, 4.0]:
		ci.draw_rect(Rect2(o + Vector2(lx, 3) * s, Vector2(1.2, 3) * s), fur.darkened(0.25))
	ci.draw_rect(Rect2(o + Vector2(4, -6) * s, Vector2(2.5, 5) * s), fur)
	ci.draw_rect(Rect2(o + Vector2(5, -7) * s, Vector2(4, 2.5) * s), fur)
	ci.draw_rect(Rect2(o + Vector2(3.5, -7) * s, Vector2(1.2, 5) * s), fur.darkened(0.5))
	ci.draw_line(o + Vector2(-6, -1) * s, o + Vector2(-9, 3) * s, fur.darkened(0.5), 1.5)


func setup(w: World, c: Vector2i, sp: String, rng: RandomNumberGenerator) -> void:
	species = sp
	place(w, c, rng)
	home = c
	speed = spec()["walk"]
	match species:
		"jaguar":
			_fur = Color("d9a441").lerp(Color("c48a2c"), rng.randf())
		"boa":
			_fur = Color("4a5a2a")
		"boar":
			_fur = Color("4a3a2e").lerp(Color("2e241c"), rng.randf())
		"deer":
			_fur = Color("a0703a").lerp(Color("8a5a2c"), rng.randf())
		"horse":
			_fur = [Color("7a4a24"), Color("3a2a1a"), Color("c8a070"), Color("e8e0d0"), Color("5a3a20")][rng.randi() % 5]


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


## Redraw only when how it looks changes.
var _look := 0


func refresh_look() -> void:
	var sig := hash([state, young, female, in_moat, penned, tamed, species])
	if sig != _look:
		_look = sig
		queue_redraw()


func _draw() -> void:
	var s := 0.6 if young else 1.0
	if Sprites.ready():
		_draw_sprite(s)
		return
	match species:
		"jaguar":
			draw_circle(Vector2(0, 3), 4.5 * s, Color(0, 0, 0, 0.25))
			draw_rect(Rect2(-5 * s, -2 * s, 10 * s, 5 * s), _fur)
			draw_circle(Vector2(5 * s, -2 * s), 2.6 * s, _fur)
			draw_line(Vector2(-5 * s, 0), Vector2(-8 * s, -3 * s), _fur, 1.5)
			for p in [Vector2(-3, -1), Vector2(0, 1), Vector2(2, -1), Vector2(-1, -1), Vector2(3, 1)]:
				draw_rect(Rect2(p * s, Vector2.ONE), Color("3a2a14"))
			if state == State.SLEEP:
				draw_string(ThemeDB.fallback_font, Vector2(4, -6), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color.WHITE)
		"boa":
			var pts := PackedVector2Array()
			for k in 9:
				pts.append(Vector2(-6 + k * 1.5, sin(k * 1.1 + position.x * 0.1) * 1.8) * s)
			draw_polyline(pts, Color("4a5a2a") if not in_moat else Color("3a4a2a", 0.8), 2.2 * s)
			draw_polyline(pts, Color("8a7a3a"), 0.8 * s)
			draw_circle(pts[pts.size() - 1], 1.3 * s, Color("4a5a2a"))
		"horse":
			Animal.draw_horse(self, _fur, s)
		"deer":
			Animal.draw_horse(self, _fur, s * 0.75)
			if not female and not young:
				draw_line(Vector2(5, -6) * s, Vector2(3, -9) * s, Color("e8dcc0"), 1.0)
				draw_line(Vector2(6.5, -6) * s, Vector2(8, -9) * s, Color("e8dcc0"), 1.0)
		"boar":
			draw_circle(Vector2(0, 3), 3.8 * s, Color(0, 0, 0, 0.25))
			draw_circle(Vector2.ZERO, 3.6 * s, _fur)
			draw_circle(Vector2(3.5 * s, 0.5 * s), 2.0 * s, _fur.darkened(0.15))
			draw_rect(Rect2(Vector2(5 * s, 0), Vector2(1.5, 1)), Color("e8e0c8"))
			draw_rect(Rect2(Vector2(-1 * s, -3.6 * s), Vector2(3 * s, 1)), _fur.lightened(0.2))
	if tamed:
		draw_line(Vector2(-2.5 * s, -2.5 * s), Vector2(2.5 * s, -2.5 * s), Color("5fd65a"), 1.0)
	elif penned:
		draw_line(Vector2(-2.5 * s, -2.5 * s), Vector2(2.5 * s, -2.5 * s), Color("e2632b"), 1.0)
	if state == State.CAPTIVE and species == "jaguar":
		# Inside the cage: bars in front.
		for x in [-6, -3, 0, 3, 6]:
			draw_line(Vector2(x, -6), Vector2(x, 5), Color("6e4a28"), 1.2)
		draw_line(Vector2(-7, -6), Vector2(7, -6), Color("3e2814"), 1.5)
		draw_line(Vector2(-7, 5), Vector2(7, 5), Color("3e2814"), 1.5)
	if state == State.FLEE or state == State.CHARGE or state == State.CHASE:
		draw_string(ThemeDB.fallback_font, Vector2(-2, -7), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("ff5a4a"))
