class_name LevelStamps
extends RefCounted
## Boxes put on a level while it is played (runtime solids, obstacle map objects): each is written over the level's
## height map (or, not walkable, over its roofs), and taking one away restores what was there before it. The server and
## the clients keep the same ones, so their ground stays the same.

## A thinner footprint is written this wide (metres each side of the middle), or a slanted wall would have gaps in the
## grid that enemies and projectiles slip through.
const MIN_HALF := 0.36

var level: Level
## Key -> {center, size, yaw, walkable, cells: Rect2i}.
var list: Dictionary = {}
var _base := PackedFloat32Array()
var _base_roofs: Dictionary = {}


func _init(p_level: Level) -> void:
	level = p_level


func put(key: String, center: Vector3, size: Vector3, yaw: float, walkable: bool) -> void:
	if list.has(key):
		take(key)
	if _base.is_empty():
		_base = level.heights.duplicate()
		_base_roofs = level.roofs.duplicate()
	var s := {"center": center, "size": size, "yaw": yaw, "walkable": walkable, "cells": cells(level, center, size, yaw)}
	list[key] = s
	level.write_box(s.cells, center, size, yaw, walkable)
	level.heights_changed.emit(_area(s.cells))


func take(key: String) -> void:
	var s: Dictionary = list.get(key, {})
	if s.is_empty():
		return
	list.erase(key)
	var rect: Rect2i = s.cells
	level.restore_cells(rect, _base, _base_roofs)
	for other: Dictionary in list.values():
		var shared := rect.intersection(other.cells)
		if shared.has_area():
			level.write_box(shared, other.center, other.size, other.yaw, other.walkable)
	level.heights_changed.emit(_area(rect))


## The height cells a box may cover.
static func cells(p_level: Level, center: Vector3, size: Vector3, yaw: float) -> Rect2i:
	var half := Vector2(maxf(size.x * 0.5, MIN_HALF), maxf(size.z * 0.5, MIN_HALF))
	var c := absf(cos(yaw))
	var s := absf(sin(yaw))
	var reach := Vector2(half.x * c + half.y * s, half.x * s + half.y * c)
	var side := p_level.cells_on_side()
	var from := Vector2i(
		clampi(floori((center.x - reach.x + p_level.outer_half) / Level.HCELL), 0, side),
		clampi(floori((center.z - reach.y + p_level.outer_half) / Level.HCELL), 0, side))
	var to := Vector2i(
		clampi(ceili((center.x + reach.x + p_level.outer_half) / Level.HCELL), 0, side),
		clampi(ceili((center.z + reach.y + p_level.outer_half) / Level.HCELL), 0, side))
	return Rect2i(from, to - from)


## The cells' square in the world (x, z).
func _area(rect: Rect2i) -> Rect2:
	return Rect2(Vector2(rect.position) * Level.HCELL - Vector2.ONE * level.outer_half, Vector2(rect.size) * Level.HCELL)
