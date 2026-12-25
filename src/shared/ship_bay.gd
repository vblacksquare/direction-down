class_name ShipBay
extends RefCounted
## The hall of the ship the players stand in between two planets (ShipFlight), its navigation core: where it is and what
## of it is solid, the same on the server and on clients. It hangs high over the middle of the planet they have left,
## whose level stays loaded meanwhile, so nothing but the players has to move. What it looks like is ShipBayView's; the
## model (tools/blender/ship_bay.py) is built to these measures.
##
## A round hall of twelve bays: a terrace along the walls, steps and ramps down to the hatch in the middle, a glass dome
## over it and the gyroscope hanging in the dome. Its own axes: x to the right, z towards the back, where the players
## appear; they look to -z. Metres.

## The middle of its hatch in the world: the lowest floor is at 0.
const ORIGIN := Vector3(0.0, 900.0, 0.0)
## From the axis to the middle of each wall, how many walls there are, and the height of the dome's top.
const RADIUS := 12.5
const BAYS := 12
const HEIGHT := 14.0
## Half of the room as a box round it.
const HALF := Vector2(RADIUS, RADIUS)
## The terrace: its floor, and the slope down from it (the steps are solid as a slope: nobody stumbles).
const TERRACE := 1.2
const SLOPE_IN := 4.98
const SLOPE_OUT := 7.18
## The dome's solid side, from the top of the walls up: [distance of its middle from the axis, height]. Above it the
## room is closed flat: a flying head does not go in among the ribs of the top, nor the camera after it.
const DOME: Array[Vector2] = [Vector2(12.35, 5.9), Vector2(11.45, 8.6), Vector2(9.1, 11.0)]
const CEILING := 11.0
## The hatch: a round one in the lowest floor, its middle, its radius, and how far the shaft goes down under it.
const HATCH := Vector3.ZERO
const HATCH_HALF := 2.5
const SHAFT := 26.0
## How high over the hatch a player still counts as on it: a jump, a hover.
const HATCH_REACH := 3.0
## The gyroscope over the hatch: solid as the ball its outer ring turns in.
const GYRO := Vector3(0.0, 7.2, 0.0)
const GYRO_RADIUS := 2.4
## The chart table, on the terrace to the right: the middle of its foot, its radius and the height of its rim.
const TABLE := Vector3(9.3, TERRACE, 0.9)
const TABLE_HALF := 1.9
const TABLE_TOP := 1.04
const WALL := 1.0
## The pillars between the bays: how far they stand into the room from its corners, half their width in front and at the
## wall.
const PILLAR := 0.48
const PILLAR_HALF := Vector2(0.44, 0.62)
## Where the players' boards hang (FlightBoard): the bays of the wall, degrees clockwise from straight ahead, the ones in
## sight of who has just come aboard first; how far out, how high, how far they lean over, radians, how large they are.
const BOARDS: Array[float] = [300.0, 60.0, 330.0, 30.0, 270.0, 240.0, 120.0, 210.0, 150.0, 90.0]
const BOARD_AWAY := 11.75
const BOARD_HEIGHT := 4.05
const BOARD_LEAN := 0.14
const BOARD_SIZE := 1.2
## A board in its frame before BOARD_SIZE: half its width and height, and how far the frame stands out before the face.
const BOARD_HALF := Vector3(1.7, 1.31, 0.08)
## Where players appear: arcs on the terrace behind the hatch, everybody looking across it.
const SPOT_RADIUS := 8.5
const SPOT_STEP := Vector2(1.55, 1.2)
const SPOTS_IN_ROW := 9
const SPOT_ROWS := 3
## A player this far out of the room has got through a wall.
const OUTSIDE := 0.6
## The round floors are made of this many flat pieces, as the model's are.
const PIECES := 24


## The place of the player number `n`, filled from the middle outwards.
static func spot(n: int) -> Vector3:
	var column := n % SPOTS_IN_ROW
	var side := ceilf(column / 2.0) * (1.0 if column % 2 == 1 else -1.0)
	var away := SPOT_RADIUS + (n / SPOTS_IN_ROW) % SPOT_ROWS * SPOT_STEP.y
	var turn := side * SPOT_STEP.x / SPOT_RADIUS
	return ORIGIN + Vector3(sin(turn) * away, TERRACE + 0.05, cos(turn) * away)


## The height of the floor there, over ORIGIN.
static func floor_at(at: Vector3) -> float:
	var away := Vector2(at.x - ORIGIN.x, at.z - ORIGIN.z).length()
	return clampf((away - SLOPE_IN) / (SLOPE_OUT - SLOPE_IN), 0.0, 1.0) * TERRACE


static func in_hatch(at: Vector3) -> bool:
	var off := at - ORIGIN - HATCH
	return Vector2(off.x, off.z).length() <= HATCH_HALF and off.y > -1.0 and off.y <= HATCH_REACH


static func inside(at: Vector3) -> bool:
	var off := at - ORIGIN
	return Vector2(off.x, off.z).length() <= RADIUS / cos(PI / BAYS) + OUTSIDE and off.y > -1.0 \
		and off.y <= HEIGHT + OUTSIDE


## Where the board number `n` hangs, in the room's space; its face looks along z.
static func board(n: int) -> Transform3D:
	var turn := deg_to_rad(BOARDS[n])
	return Transform3D(Basis.from_euler(Vector3(BOARD_LEAN, -turn, 0.0)).scaled(Vector3.ONE * BOARD_SIZE),
		_at(turn, BOARD_AWAY, BOARD_HEIGHT))


## The solid room with the boards of that many players; the hatch is a body of its own named "Hatch", so that it can be
## opened (open_hatch).
static func body(boards: int = 0) -> StaticBody3D:
	var room := StaticBody3D.new()
	room.name = "ShipBay"
	room.position = ORIGIN
	room.collision_layer = 1
	room.collision_mask = 0
	var out := RADIUS + WALL
	for i in PIECES:
		var a := TAU * i / PIECES
		var b := TAU * (i + 1) / PIECES
		# The lowest floor, round the hatch and on under the terrace, and the terrace with its slope.
		_block(room, a, b, [Vector2(HATCH_HALF, -WALL), Vector2(out, -WALL), Vector2(out, 0.0), Vector2(HATCH_HALF, 0.0)])
		_block(room, a, b, [Vector2(SLOPE_IN, 0.0), Vector2(out, 0.0), Vector2(out, TERRACE), Vector2(SLOPE_OUT, TERRACE)])
		# The shaft keeps those who fall in it from drifting out of the picture.
		_block(room, a, b, [Vector2(HATCH_HALF, -SHAFT), Vector2(HATCH_HALF + WALL, -SHAFT),
			Vector2(HATCH_HALF + WALL, -WALL), Vector2(HATCH_HALF, -WALL)])
	for i in BAYS:
		# A wall's middle lies straight ahead: its edges are half a bay off.
		var a := TAU * (i - 0.5) / BAYS
		var b := TAU * (i + 0.5) / BAYS
		_block(room, a, b, [Vector2(RADIUS, 0.0), Vector2(out, 0.0), Vector2(out, DOME[0].y), Vector2(RADIUS, DOME[0].y)], true)
		for k in DOME.size() - 1:
			var low := DOME[k]
			var high := DOME[k + 1]
			_block(room, a, b, [low, low + Vector2(WALL, 0.0), high + Vector2(WALL, WALL), high], true)
		_pillar(room, b)
	for n in mini(boards, BOARDS.size()):
		_board(room, n)
	var top := DOME[DOME.size() - 1].x + WALL
	_box(room, Vector3(-top, CEILING, -top), Vector3(top, CEILING + WALL, top))
	var table := CylinderShape3D.new()
	table.radius = TABLE_HALF
	table.height = TABLE_TOP
	_add(room, table, TABLE + Vector3(0.0, TABLE_TOP * 0.5, 0.0))
	var gyro := SphereShape3D.new()
	gyro.radius = GYRO_RADIUS
	_add(room, gyro, GYRO)
	var hatch := StaticBody3D.new()
	hatch.name = "Hatch"
	hatch.collision_layer = 1
	hatch.collision_mask = 0
	var lid := ConvexPolygonShape3D.new()
	var rim := PackedVector3Array()
	for i in PIECES:
		for y: float in [-WALL, 0.0]:
			rim.append(_at(TAU * i / PIECES, HATCH_HALF, y))
	lid.points = rim
	_add(hatch, lid, HATCH)
	room.add_child(hatch)
	return room


## Whoever stands on the hatch falls.
static func open_hatch(room: StaticBody3D, open: bool) -> void:
	(room.get_node("Hatch") as StaticBody3D).collision_layer = 0 if open else 1


## A piece of a ring from angle `a` to `b`: `outline` is its section [distance from the axis, height]. The distances are
## the corners' or, with `flat`, those of the middle of its faces.
static func _block(to: StaticBody3D, a: float, b: float, outline: Array[Vector2], flat: bool = false) -> void:
	var grow := 1.0 / cos((b - a) * 0.5) if flat else 1.0
	var points := PackedVector3Array()
	for corner in outline:
		for turn: float in [a, b]:
			points.append(_at(turn, corner.x * grow, corner.y))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_add(to, shape, Vector3.ZERO)


static func _pillar(to: StaticBody3D, turn: float) -> void:
	var corner := RADIUS / cos(PI / BAYS)
	var aside := _at(turn + PI * 0.5, 1.0, 0.0)
	var points := PackedVector3Array()
	for y: float in [TERRACE, DOME[0].y]:
		for side: float in [-1.0, 1.0]:
			points.append(_at(turn, corner - PILLAR, y) + aside * side * PILLAR_HALF.x)
			points.append(_at(turn, corner, y) + aside * side * PILLAR_HALF.y)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_add(to, shape, Vector3.ZERO)


## A board is solid back to the wall: nobody gets in behind it.
static func _board(to: StaticBody3D, n: int) -> void:
	var out := _at(deg_to_rad(BOARDS[n]), 1.0, 0.0)
	var points := PackedVector3Array()
	for x: float in [-BOARD_HALF.x, BOARD_HALF.x]:
		for y: float in [-BOARD_HALF.y, BOARD_HALF.y]:
			var front := board(n) * Vector3(x, y, BOARD_HALF.z)
			points.append(front)
			points.append(front + out * (RADIUS - front.dot(out)))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_add(to, shape, Vector3.ZERO)


## Straight ahead at angle 0, then clockwise as seen from above.
static func _at(turn: float, away: float, y: float) -> Vector3:
	return Vector3(sin(turn) * away, y, -cos(turn) * away)


static func _box(to: StaticBody3D, low: Vector3, high: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = high - low
	_add(to, box, (low + high) * 0.5)


static func _add(to: StaticBody3D, shape: Shape3D, at: Vector3) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	to.add_child(node)
