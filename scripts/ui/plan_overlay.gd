class_name PlanOverlay
extends Node2D
## Draws construction plans (ghost tiles) and the first corner/end of a
## wall line or complex while you are placing it.

const TILE := PlaceholderArt.T
const COLORS := {
	TileTypes.Obj.PALISADE: Color("c9965a"),
	TileTypes.Obj.STONE_WALL: Color("b0b0b0"),
	TileTypes.Obj.GATE: Color("f2d24b"),
	-1: Color("5a8fd1"),
	-2: Color("8fd16a"),
	-3: Color("a8926e"),
	-4: Color("4f9a3a"),
	-5: Color("e0562a"),
}

var world: World
## Cell where the current line or rectangle started (or (-1,-1)).
var anchor := Vector2i(-1, -1)


func setup(w: World) -> void:
	world = w
	world.plans_changed.connect(queue_redraw)


func set_anchor(c: Vector2i) -> void:
	anchor = c
	queue_redraw()


func _draw() -> void:
	for c in world.plans.keys():
		var col: Color = COLORS.get(world.plans[c], Color.WHITE)
		var r := Rect2(Vector2(c) * TILE + Vector2(1, 1), Vector2(TILE - 2, TILE - 2))
		draw_rect(r, Color(col, 0.28))
		draw_rect(r, Color(col, 0.9), false, 1.0)
		if world.plans[c] >= 0 and not COLORS.has(world.plans[c]):
			# A building plan: a cross so it stands out from walls.
			draw_line(r.position, r.end, Color(col, 0.9), 1.0)
			draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), Color(col, 0.9), 1.0)
	if anchor.x >= 0:
		var r := Rect2(Vector2(anchor) * TILE, Vector2(TILE, TILE))
		draw_rect(r, Color(1, 1, 0.5, 0.9), false, 2.0)
