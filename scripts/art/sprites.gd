class_name Sprites
extends RefCounted
## People and animals from assets/art/sprites.png (tools/art/build_art.py,
## from the CC0 "Tiny" packs): a strip of 16x16 cells in this order.

const PATH := "res://assets/art/sprites.png"
const NAMES := ["player", "man", "woman", "guard", "villager", "raider", "emissary", "scout",
	"monkey", "robust", "robust_alpha", "boar", "deer", "stag", "horse", "jaguar", "boa"]
## Which way each one looks in the sheet (1 right, -1 left, 0 front).
const FACES := {"monkey": 1, "boar": 1, "deer": 1, "stag": 1, "horse": 1, "boa": 1}

static var _tex: Texture2D = null
static var _tried := false


static func ready() -> bool:
	if not _tried:
		_tried = true
		if ResourceLoader.exists(PATH):
			_tex = load(PATH)
	return _tex != null


## Draws a sprite with its feet at `feet` (the creature's spot is around its
## middle), facing left when `left`, at `s` of its size.
static func draw(ci: CanvasItem, sprite: String, feet: Vector2, left := false, s := 1.0, tint := Color.WHITE) -> void:
	if not ready():
		return
	var i := NAMES.find(sprite)
	if i < 0:
		return
	var size := 16.0 * s
	var face: int = FACES.get(sprite, 0)
	var flip := face != 0 and ((face > 0) == left)
	var rect := Rect2(feet.x - size * 0.5, feet.y - size, size, size)
	if flip:
		# Mirrored around its own middle (a negative rect doesn't draw everywhere).
		ci.draw_set_transform(Vector2(feet.x * 2.0, 0), 0.0, Vector2(-1, 1))
	ci.draw_texture_rect_region(_tex, rect, Rect2(i * 16, 0, 16, 16), tint)
	if flip:
		ci.draw_set_transform(Vector2.ZERO)
