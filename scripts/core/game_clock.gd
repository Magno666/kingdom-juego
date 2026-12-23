class_name GameClock
extends Node
## Game time in minutes. Everything that changes over time (walking, actions,
## hunger, regrowth) is driven by ticked(), so pause and x2/x3 just work.

signal ticked(minutes: float)

## At x1, one real second is this many game minutes (a day lasts 4 min).
const MINUTES_PER_SECOND := 6.0
const START_HOUR := 7.0

var speed := 1
var total_minutes := START_HOUR * 60.0


func _process(delta: float) -> void:
	if speed > 0:
		advance(delta * MINUTES_PER_SECOND * speed)


func advance(minutes: float) -> void:
	total_minutes += minutes
	ticked.emit(minutes)


func day() -> int:
	return int(total_minutes / 1440.0) + 1


func hour_f() -> float:
	return fmod(total_minutes, 1440.0) / 60.0


func clock_text() -> String:
	var m := int(fmod(total_minutes, 1440.0))
	return "Día %d   %02d:%02d" % [day(), m / 60, m % 60]
