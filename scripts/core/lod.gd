class_name Lod
extends RefCounted
## Level of detail for crowds: things near the player update every tick;
## the far ones are updated together every few ticks with the time they
## missed. Looping over far creatures (even to skip them) costs, so the
## split is only rebuilt every REBUILD ticks.

const DISTANCE := 60
## Beyond this, creatures rest until you come closer (nobody sees them).
const DORMANT := 110
const EVERY := 8
const REBUILD := 30

var near: Array = []
var far: Array = []
var _tick := 0
var _far_minutes := 0.0


## Call once per tick. Returns the minutes the far group should simulate
## now (0 when it's not its turn).
func step(items: Array, player_cell: Vector2i, minutes: float, always_near: Callable) -> float:
	if _tick % REBUILD == 0:
		near.clear()
		far.clear()
		for it in items:
			if always_near.call(it):
				near.append(it)
				continue
			var d: int = it.distance_to_cell(player_cell)
			if d <= DISTANCE:
				near.append(it)
			elif d <= DORMANT:
				far.append(it)
	_tick += 1
	_far_minutes += minutes
	if _tick % EVERY != 0:
		return 0.0
	var out := _far_minutes
	_far_minutes = 0.0
	return out


## Forces a rebuild next tick (something was added or removed).
func dirty() -> void:
	_tick = 0
