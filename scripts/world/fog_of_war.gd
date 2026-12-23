class_name FogOfWar
extends Sprite2D
## Age of Empires style fog: black = never seen, dim = explored (terrain is
## remembered, live things are not shown), clear = inside a vision radius.
## One pixel per tile, scaled up with linear filtering for soft edges.

const UNSEEN := 0
const EXPLORED := 1
const VISIBLE := 2

const ALPHA := [255, 150, 0]

var width := 0
var height := 0
var _state := PackedByteArray()
## Cells visible right now (so only they get demoted on the next refresh).
var _visible := PackedInt32Array()
var _img: Image
var _tex: ImageTexture
## Sight of things that stay put: 1 inside, worked out only when they change.
var _fixed := PackedByteArray()
var _fixed_list := PackedInt32Array()
var _fixed_key: Variant = null
var _stamp := PackedInt32Array()
var _gen := 0
var _dirty_px := false


func setup(w: int, h: int, tile: int) -> void:
	width = w
	height = h
	_state.resize(w * h)
	_img = Image.create(w, h, false, Image.FORMAT_RGBA8)
	_img.fill(Color.BLACK)
	_tex = ImageTexture.create_from_image(_img)
	texture = _tex
	centered = false
	scale = Vector2(tile, tile)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func save_state() -> Dictionary:
	return {"state": _state}


func load_state(d: Dictionary) -> void:
	_state = d["state"]
	_visible = PackedInt32Array()
	_fixed = PackedByteArray()
	_fixed_list = PackedInt32Array()
	_fixed_key = null
	for i in _state.size():
		if _state[i] == VISIBLE:
			_state[i] = EXPLORED
	_redraw()


func state_at(c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= width or c.y >= height:
		return UNSEEN
	return _state[c.y * width + c.x]


## sources: Array of [Vector2i cell, int radius] that move (you, your
## people, your animals). fixed: the same for things that stay put (towers,
## villages, shelters...), worked out again only when fixed_key changes.
## Returns cells seen for the first time.
func reveal(sources: Array, fixed: Array = [], fixed_key: Variant = null) -> Array[Vector2i]:
	var newly: Array[Vector2i] = []
	if _fixed.size() != _state.size():
		_fixed.resize(_state.size())
		_stamp.resize(_state.size())
	var changed := false
	if not fixed_is(fixed_key):
		_fixed_key = fixed_key
		changed = true
		var old := _fixed_list
		for i in old:
			_fixed[i] = 2  # Leaving, unless it's still in.
		_fixed_list = PackedInt32Array()
		for s in fixed:
			for i in _cells(s):
				if _fixed[i] != 1:
					_fixed[i] = 1
					_fixed_list.append(i)
					_see(i, newly)
		for i in old:
			if _fixed[i] == 2:
				_fixed[i] = 0
				_state[i] = EXPLORED
				_img.set_pixel(i % width, i / width, Color(0, 0, 0, ALPHA[EXPLORED] / 255.0))
	# What moves: only its cells outside the fixed sight are tracked.
	_gen += 1
	var gen := _gen
	var now := PackedInt32Array()
	for s in sources:
		if _inside_fixed(s):
			continue
		for i in _cells(s):
			if _fixed[i] == 1 or _stamp[i] == gen:
				continue
			_stamp[i] = gen
			now.append(i)
			if _state[i] != VISIBLE:
				_see(i, newly)
	for i in _visible:
		if _stamp[i] != gen and _fixed[i] != 1:
			_state[i] = EXPLORED
			_img.set_pixel(i % width, i / width, Color(0, 0, 0, ALPHA[EXPLORED] / 255.0))
			changed = true
	_visible = now
	if changed or _dirty_px:
		_dirty_px = false
		_tex.update(_img)
	return newly


## True when the fixed sight is already worked out for this key.
func fixed_is(key: Variant) -> bool:
	return _fixed_key != null and _fixed_key == key


func _see(i: int, newly: Array[Vector2i]) -> void:
	if _state[i] == VISIBLE:
		return
	if _state[i] == UNSEEN:
		newly.append(Vector2i(i % width, i / width))
	_state[i] = VISIBLE
	_img.set_pixel(i % width, i / width, Color(0, 0, 0, 0))
	_dirty_px = true


## A moving source whose whole circle is already in the fixed sight.
func _inside_fixed(s: Array) -> bool:
	var c: Vector2i = s[0]
	var r: int = s[1]
	for d in [Vector2i.ZERO, Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r),
			Vector2i(r * 7 / 10, r * 7 / 10), Vector2i(-r * 7 / 10, r * 7 / 10), Vector2i(r * 7 / 10, -r * 7 / 10), Vector2i(-r * 7 / 10, -r * 7 / 10)]:
		var p: Vector2i = c + d
		if p.x < 0 or p.y < 0 or p.x >= width or p.y >= height or _fixed[p.y * width + p.x] != 1:
			return false
	return true


func _cells(s: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c: Vector2i = s[0]
	var r: int = s[1]
	for dy in range(-r, r + 1):
		var y := c.y + dy
		if y < 0 or y >= height:
			continue
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy > r * r + r:
				continue
			var x := c.x + dx
			if x < 0 or x >= width:
				continue
			out.append(y * width + x)
	return out


func _redraw() -> void:
	var data := PackedByteArray()
	data.resize(width * height * 4)
	for i in _state.size():
		data[i * 4 + 3] = ALPHA[_state[i]]
	_img.set_data(width, height, false, Image.FORMAT_RGBA8, data)
	_tex.update(_img)
