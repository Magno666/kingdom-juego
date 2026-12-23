class_name Creature
extends Node2D
## Shared body for every animal (monkeys included): a cell on the map, a path,
## and walking at a given speed. Animals move through vegetation (trees and
## bushes don't block them); water, rocks, fires and huts do.

signal cell_changed(c: Creature)

const TILE := PlaceholderArt.T

var world: World
var cell := Vector2i.ZERO
var path: Array[Vector2i] = []
## Tiles per game minute right now (states change it: walk, run, sprint).
var speed := 0.8
## Which way it last walked (sprites look that way).
var face_left := false
var _offset := Vector2.ZERO
## The cell that stopped it last (a closed gate, for people).
var blocked_at := Vector2i(-1, -1)
## After a failed path search, don't search again before this game minute
## (a failed A* on a 512x512 map is expensive).
var next_try := 0.0



func place(w: World, c: Vector2i, rng: RandomNumberGenerator) -> void:
	world = w
	cell = c
	_offset = Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0))
	position = _center(c)


## Starts walking to a cell. False if unreachable.
func go(to: Vector2i) -> bool:
	if to == cell:
		path.clear()
		return true
	var ally := is_ally()
	var canopy := uses_canopy()
	var start := cell
	if not can_stand(cell):
		# Standing on something solid (built under it): step off first.
		for n in world.neighbors8(cell):
			if can_stand(n):
				start = n
				break
	var dest := to
	if not canopy and not world.is_walkable(to):
		# On foot you can't stand in a tree: go next to it.
		var best := Vector2i(-1, -1)
		for n in world.neighbors8(to):
			if world.is_walkable(n) and (best.x < 0 or (n - start).length_squared() < (best - start).length_squared()):
				best = n
		if best.x < 0:
			return false
		dest = best
		if dest == cell:
			path.clear()
			return true
	var p := world.find_climb_path(start, dest, ally) if canopy else world.find_path(start, dest)
	if p.is_empty():
		return false
	if start == cell:
		p.remove_at(0)
	path = p
	return true


## Monkeys and animals move through the canopy and undergrowth; people walk
## on the ground like you (trees block them).
func uses_canopy() -> bool:
	return true


## A cell this creature can stand on.
func can_stand(c: Vector2i) -> bool:
	return world.is_passable(c, is_ally()) if uses_canopy() else world.is_walkable(c)


## Whether it may step into a cell now (people stop at closed gates).
func can_enter(_c: Vector2i) -> bool:
	return true


## Stroll toward a cell in a straight line, stopping where something blocks
## the way. No pathfinding: cheap, for wandering around.
func go_line(to: Vector2i) -> bool:
	var line := World.line_cells(cell, to)
	var p: Array[Vector2i] = []
	for k in range(1, line.size()):
		if not can_stand(line[k]) or not can_enter(line[k]):
			break
		p.append(line[k])
	path = p
	return not p.is_empty()


func walk(minutes: float) -> void:
	if path.is_empty():
		return
	if not can_enter(path[0]):
		blocked_at = path[0]
		path.clear()
		return
	var budget := speed * minutes * TILE
	if world.ground_at(cell) == TileTypes.Ground.ROAD:
		budget *= World.ROAD_SPEED
	while budget > 0.0 and not path.is_empty():
		var to := _center(path[0]) - position
		var d := to.length()
		if absf(to.x) > 0.5:
			face_left = to.x < 0.0
		if d <= budget:
			if not can_enter(path[0]):
				blocked_at = path[0]
				path.clear()
				return
			position = _center(path[0])
			budget -= d
			cell = path.pop_front()
			cell_changed.emit(self)
		else:
			position += to / d * budget
			budget = 0.0


## Your creatures: gates open for them.
func is_ally() -> bool:
	return false


func is_dead() -> bool:
	return false


func distance_to_cell(c: Vector2i) -> int:
	return maxi(absi(cell.x - c.x), absi(cell.y - c.y))


func _center(c: Vector2i) -> Vector2:
	return Vector2(c) * TILE + Vector2(TILE, TILE) * 0.5 + _offset
