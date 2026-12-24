class_name ShipBay
extends RefCounted
## The ship's compartment the players stand in between two planets (ShipFlight): where it is and what of it is solid, the
## same on the server and on clients. It hangs high over the middle of the planet they have left, whose level stays
## loaded meanwhile, so nothing but the players has to move. What it looks like is ShipBayView's; the model
## (tools/blender/ship_bay.py) is built to these measures.
##
## Its own axes: x to the right, z towards the back, the big window in the wall at -z, the hatch in the floor. Metres.

## The middle of its floor in the world.
const ORIGIN := Vector3(0.0, 900.0, 0.0)
## Half of the room between its walls, and its height.
const HALF := Vector2(8.0, 7.5)
const HEIGHT := 6.5
## How high one can get: the ceiling is solid under its beams, not at its plates, or a flying head goes in among them
## and the camera after it.
const CEILING := HEIGHT - 0.7
## The hatch: a square in the floor, its middle and half its side, and how far the shaft goes down under it.
const HATCH := Vector3(0.0, 0.0, -1.0)
const HATCH_HALF := 2.2
const SHAFT := 26.0
## How high over the hatch a player still counts as on it: a jump, a hover.
const HATCH_REACH := 3.0
## The chart table, to the right of the hatch: the middle of its foot, half its side and the height of its rim.
const TABLE := Vector3(5.1, 0.0, -2.7)
const TABLE_HALF := 1.45
const TABLE_TOP := 1.04
const WALL := 1.0
## Where players appear: rows behind the hatch, facing the window.
const SPOT := Vector3(0.0, 0.05, 3.0)
const SPOT_STEP := Vector2(1.7, 1.2)
const SPOTS_IN_ROW := 9
const SPOT_ROWS := 3
## A player this far out of the room has got through a wall.
const OUTSIDE := 0.6


## The place of the player number `n`, filled from the middle outwards.
static func spot(n: int) -> Vector3:
	var column := n % SPOTS_IN_ROW
	var side := ceilf(column / 2.0) * (1.0 if column % 2 == 1 else -1.0)
	var row := (n / SPOTS_IN_ROW) % SPOT_ROWS
	return ORIGIN + SPOT + Vector3(side * SPOT_STEP.x, 0.0, row * SPOT_STEP.y)


static func in_hatch(at: Vector3) -> bool:
	var off := at - ORIGIN - HATCH
	return absf(off.x) <= HATCH_HALF and absf(off.z) <= HATCH_HALF and off.y > -1.0 and off.y <= HATCH_REACH


static func inside(at: Vector3) -> bool:
	var off := at - ORIGIN
	return absf(off.x) <= HALF.x + OUTSIDE and absf(off.z) <= HALF.y + OUTSIDE and off.y > -1.0 \
		and off.y <= HEIGHT + OUTSIDE


## The solid room; the hatch is a body of its own named "Hatch", so that it can be opened (open_hatch).
static func body() -> StaticBody3D:
	var room := StaticBody3D.new()
	room.name = "ShipBay"
	room.position = ORIGIN
	room.collision_layer = 1
	room.collision_mask = 0
	var x := HALF.x + WALL
	var z := HALF.y + WALL
	var h := HATCH_HALF
	# The floor, round the hatch.
	_box(room, Vector3(-x, -WALL, -z), Vector3(HATCH.x - h, 0.0, z))
	_box(room, Vector3(HATCH.x + h, -WALL, -z), Vector3(x, 0.0, z))
	_box(room, Vector3(HATCH.x - h, -WALL, -z), Vector3(HATCH.x + h, 0.0, HATCH.z - h))
	_box(room, Vector3(HATCH.x - h, -WALL, HATCH.z + h), Vector3(HATCH.x + h, 0.0, z))
	# Walls (the window is one too) and the ceiling.
	_box(room, Vector3(-x, 0.0, -z), Vector3(-HALF.x, HEIGHT, z))
	_box(room, Vector3(HALF.x, 0.0, -z), Vector3(x, HEIGHT, z))
	_box(room, Vector3(-x, 0.0, -z), Vector3(x, HEIGHT, -HALF.y))
	_box(room, Vector3(-x, 0.0, HALF.y), Vector3(x, HEIGHT, z))
	_box(room, Vector3(-x, CEILING, -z), Vector3(x, HEIGHT + WALL, z))
	_box(room, TABLE - Vector3(TABLE_HALF, 0.0, TABLE_HALF), TABLE + Vector3(TABLE_HALF, TABLE_TOP, TABLE_HALF))
	# The shaft keeps those who fall in it from drifting out of the picture.
	for side: float in [-1.0, 1.0]:
		var a := side * h
		var b := side * (h + WALL)
		_box(room, Vector3(HATCH.x + minf(a, b), -SHAFT, HATCH.z - h - WALL),
			Vector3(HATCH.x + maxf(a, b), -WALL, HATCH.z + h + WALL))
		_box(room, Vector3(HATCH.x - h, -SHAFT, HATCH.z + minf(a, b)),
			Vector3(HATCH.x + h, -WALL, HATCH.z + maxf(a, b)))
	var hatch := StaticBody3D.new()
	hatch.name = "Hatch"
	hatch.collision_layer = 1
	hatch.collision_mask = 0
	_box(hatch, Vector3(HATCH.x - h, -WALL, HATCH.z - h), Vector3(HATCH.x + h, 0.0, HATCH.z + h))
	room.add_child(hatch)
	return room


## Whoever stands on the hatch falls.
static func open_hatch(room: StaticBody3D, open: bool) -> void:
	(room.get_node("Hatch") as StaticBody3D).collision_layer = 0 if open else 1


static func _box(to: StaticBody3D, low: Vector3, high: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = high - low
	shape.shape = box
	shape.position = (low + high) * 0.5
	to.add_child(shape)
