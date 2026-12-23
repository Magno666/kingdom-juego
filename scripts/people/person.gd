class_name Person
extends Creature
## A villager or warrior of a native people. The Tribes brain decides what
## they do; they walk through the forest like animals (walls and closed
## gates stop them, so raiders burn wood to get in).

enum Role { VILLAGER, SCOUT, RAIDER, EMISSARY }
enum State { WANDER, SLEEP, SCOUT, RAID, BURN, RETREAT, DEAD, ENVOY }

const SAVED := ["role", "state", "village", "cell", "home", "target", "timer", "next_shot", "mounted", "speed"]

var role := Role.VILLAGER
var state := State.WANDER
var village := -1
var home := Vector2i.ZERO
var target := Vector2i(-1, -1)
var timer := 0.0
var next_shot := 0.0
## Riders of the Jinetes del Viento come on horseback.
var mounted := false
var _skin := Color("a8784e")
var _paint := Color("c22b2b")


func setup(w: World, c: Vector2i, rng: RandomNumberGenerator, v: int, r: int) -> void:
	village = v
	role = r
	place(w, c, rng)
	home = c
	speed = 0.75
	_skin = Color("b5845a").lerp(Color("7a5434"), rng.randf())


func set_colors(skin: Color, paint: Color) -> void:
	_skin = skin.lerp(Color("7a5434"), randf() * 0.3)
	_paint = paint
	queue_redraw()


## People walk on the ground: trees block them, like they block you.
func uses_canopy() -> bool:
	return false


## Outsiders stop at your closed gates (raiders burn them).
func can_enter(c: Vector2i) -> bool:
	# An envoy comes in peace: your people open the gate for it.
	if role == Role.EMISSARY:
		return true
	return not (world.obj_at(c) == TileTypes.Obj.GATE and not world.gate_open.get(c, true))


func is_dead() -> bool:
	return state == State.DEAD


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


func _draw() -> void:
	if Sprites.ready():
		_draw_sprite()
		return
	if mounted:
		Animal.draw_horse(self, Color("6a4a2a"), 1.0, Vector2(0, 3))
		draw_set_transform(Vector2(0, -4))
	draw_circle(Vector2(0, 5), 3.5, Color(0, 0, 0, 0.25))
	draw_rect(Rect2(-2, -1, 4, 5), _skin)
	draw_rect(Rect2(-2, 1, 4, 2), Color("6b4a2b"))
	draw_line(Vector2(-2, -3), Vector2(2, -3), _paint, 1.0)
	draw_circle(Vector2(0, -3.5), 2.2, _skin)
	draw_rect(Rect2(-2, -6, 4, 1.5), Color("1a1a1a"))
	if role == Role.RAIDER:
		draw_line(Vector2(-2, -4), Vector2(2, -4), _paint, 1.0)
		draw_line(Vector2(3, -6), Vector2(3, 4), Color("8a6238"), 1.0)
		if state == State.BURN:
			draw_circle(Vector2(4, -6), 1.6, Color("f39a3a"))
	elif role == Role.EMISSARY:
		draw_line(Vector2(-2, -4), Vector2(2, -4), _paint, 1.0)
		draw_line(Vector2(3, -9), Vector2(3, 4), Color("8a6238"), 1.0)
		draw_rect(Rect2(3, -9, 5, 3), Color("f4f0e0"))
		draw_rect(Rect2(3, -8, 5, 1), _paint)
	elif role == Role.SCOUT:
		draw_line(Vector2(-2, -4), Vector2(2, -4), Color("3f8fe0"), 1.0)
	if mounted:
		draw_set_transform(Vector2.ZERO)


## The Tiny sprite: villagers, raiders, emissaries, scouts; their village's
## paint as a band on the chest.
func _draw_sprite() -> void:
	var lift := Vector2.ZERO
	if mounted:
		Animal.draw_horse_sprite(self, face_left, Vector2(0, 2))
		lift = Vector2(0, -6)
	else:
		draw_circle(Vector2(0, 6), 4.0, Color(0, 0, 0, 0.22))
	var sprite := "villager"
	match role:
		Role.RAIDER:
			sprite = "raider"
		Role.EMISSARY:
			sprite = "emissary"
		Role.SCOUT:
			sprite = "scout"
	var feet := Vector2(0, 7) + lift
	Sprites.draw(self, sprite, feet, face_left)
	draw_line(Vector2(-3, feet.y - 6), Vector2(3, feet.y - 6), _paint, 1.0)
	if role == Role.RAIDER and state == State.BURN:
		draw_circle(Vector2(6, feet.y - 15), 1.8, Color("f39a3a"))
	elif role == Role.EMISSARY:
		draw_line(Vector2(7, feet.y - 18), Vector2(7, feet.y), Color("8a6238"), 1.0)
		draw_rect(Rect2(7, feet.y - 18, 5, 3), Color("f4f0e0"))
		draw_rect(Rect2(7, feet.y - 17, 5, 1), _paint)
