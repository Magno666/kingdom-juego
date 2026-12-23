class_name UiIcons
extends RefCounted
## Icons for the HUD buttons, drawn in code (32x32).

const S := 32
static var _cache := {}


static func get_icon(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	match id:
		"build":
			# Hammer.
			_line(img, Vector2(9, 25), Vector2(19, 13), 3.0, Color("a8743a"))
			_rect(img, 14, 5, 13, 7, Color("b8c0c8"))
			_rect(img, 14, 5, 13, 2, Color("e0e6ea"))
		"craft":
			# Anvil.
			_rect(img, 5, 10, 22, 6, Color("8a929a"))
			_rect(img, 5, 10, 22, 2, Color("c0c8d0"))
			_rect(img, 1, 10, 5, 3, Color("8a929a"))
			_rect(img, 12, 16, 8, 6, Color("6a7078"))
			_rect(img, 8, 22, 16, 4, Color("5a6068"))
		"research":
			# Light bulb.
			_disc(img, 16.0, 13.0, 8.5, Color("f0d040"))
			_disc(img, 13.0, 10.0, 2.5, Color("fff6c0"))
			_rect(img, 12, 21, 8, 3, Color("b0b0b0"))
			_rect(img, 13, 24, 6, 3, Color("8a8a8a"))
		"center":
			# Crosshair.
			_ring(img, 16.0, 16.0, 10.0, 2.0, Color("f0f0f0"))
			_rect(img, 15, 2, 2, 9, Color("f0f0f0"))
			_rect(img, 15, 21, 2, 9, Color("f0f0f0"))
			_rect(img, 2, 15, 9, 2, Color("f0f0f0"))
			_rect(img, 21, 15, 9, 2, Color("f0f0f0"))
			_disc(img, 16.0, 16.0, 2.0, Color("f05a4a"))
		"work":
			# Pick on a shoulder: back to work.
			_line(img, Vector2(8, 26), Vector2(22, 8), 2.0, Color("a8743a"))
			_rect(img, 15, 4, 14, 4, Color("b8c0c8"))
			_rect(img, 15, 4, 14, 1, Color("e0e6ea"))
		"horse":
			_rect(img, 5, 13, 18, 8, Color("8a5a30"))
			for lx in [6, 9, 17, 20]:
				_rect(img, lx, 21, 2, 7, Color("6a4224"))
			_rect(img, 20, 5, 5, 10, Color("8a5a30"))
			_rect(img, 22, 4, 7, 4, Color("8a5a30"))
			_rect(img, 19, 4, 2, 9, Color("3a2a1a"))
			_line(img, Vector2(5, 14), Vector2(2, 22), 1.2, Color("3a2a1a"))
		"fight":
			# Crossed swords.
			_line(img, Vector2(6, 6), Vector2(26, 26), 2.5, Color("e0e6ea"))
			_line(img, Vector2(26, 6), Vector2(6, 26), 2.5, Color("e0e6ea"))
			_rect(img, 4, 22, 7, 2, Color("a8743a"))
			_rect(img, 21, 22, 7, 2, Color("a8743a"))
	var tex := ImageTexture.create_from_image(img)
	_cache[id] = tex
	return tex


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(maxi(0, y), mini(S, y + h)):
		for xx in range(maxi(0, x), mini(S, x + w)):
			img.set_pixel(xx, yy, c)


static func _disc(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	for yy in S:
		for xx in S:
			if Vector2(xx + 0.5, yy + 0.5).distance_to(Vector2(cx, cy)) <= r:
				img.set_pixel(xx, yy, c)


static func _ring(img: Image, cx: float, cy: float, r: float, w: float, c: Color) -> void:
	for yy in S:
		for xx in S:
			var d := Vector2(xx + 0.5, yy + 0.5).distance_to(Vector2(cx, cy))
			if d <= r and d >= r - w:
				img.set_pixel(xx, yy, c)


static func _line(img: Image, a: Vector2, b: Vector2, w: float, c: Color) -> void:
	var steps := int(a.distance_to(b) * 2.0)
	for k in steps + 1:
		var p := a.lerp(b, float(k) / steps)
		_disc(img, p.x, p.y, w, c)
