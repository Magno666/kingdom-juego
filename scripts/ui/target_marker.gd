class_name TargetMarker
extends Node2D
## Short expanding ring where you tapped.

const DURATION := 0.6

var _t := 0.0


func show_at(c: Vector2i) -> void:
	position = Vector2(c) * PlaceholderArt.T + Vector2.ONE * PlaceholderArt.T * 0.5
	_t = DURATION
	visible = true


func _process(delta: float) -> void:
	if _t <= 0.0:
		return
	_t -= delta
	if _t <= 0.0:
		visible = false
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t / DURATION, 0.0, 1.0)
	draw_arc(Vector2.ZERO, 3.0 + (1.0 - k) * 6.0, 0.0, TAU, 20, Color(1, 1, 0.6, k), 1.0)
