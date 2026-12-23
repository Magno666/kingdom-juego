class_name DragScroll
extends Node
## Drag a finger (or the mouse) anywhere on a list to scroll it, even when
## the finger starts on a button. Once you've dragged, the button you
## started on is NOT pressed when you let go. A plain tap still presses.

const THRESHOLD := 12.0

var scroll: ScrollContainer
var _down := false
var _drag := false
var _start := Vector2.ZERO
var _last_pos := Vector2(-1e9, -1e9)
## Buttons switched off while a drag is going on (restored after).
var _locked: Array[BaseButton] = []


func _input(event: InputEvent) -> void:
	if scroll == null or not scroll.is_visible_in_tree():
		_down = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_down = scroll.get_global_rect().has_point(mb.position)
			_drag = false
			_start = mb.position
		else:
			if _drag:
				# Move the release away so the button under the finger isn't clicked.
				mb.position = Vector2(-9999, -9999)
				mb.global_position = mb.position
				_unlock_soon()
			_down = false
			_drag = false
	elif event is InputEventMouseMotion and _down:
		var mm := event as InputEventMouseMotion
		# In the browser a finger drag can arrive twice as mouse motion (the
		# same position and step): count it once.
		if mm.position == _last_pos and mm.relative != Vector2.ZERO:
			return
		_last_pos = mm.position
		if not _drag and mm.position.distance_to(_start) > THRESHOLD:
			_drag = true
			_lock()
		if _drag:
			scroll.scroll_vertical -= int(mm.relative.y)
			mm.position = Vector2(-9999, -9999)
			mm.global_position = mm.position
			mm.relative = Vector2.ZERO


## While you drag, no button in the list can be pressed (whatever path the
## touch takes on the phone).
func _lock() -> void:
	for b in scroll.find_children("*", "BaseButton", true, false):
		var btn := b as BaseButton
		if not btn.disabled:
			btn.disabled = true
			_locked.append(btn)


func _unlock_soon() -> void:
	var list := _locked.duplicate()
	_locked.clear()
	await get_tree().create_timer(0.2).timeout
	for b in list:
		if is_instance_valid(b):
			b.disabled = false
