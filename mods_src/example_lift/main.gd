extends ModBase
## Example mod: moving platforms (world.platforms). Near the start of every level there are a lift, a ferry that turns
## round on its way and a hover sled: the interact key takes the wheel, a second player sits behind, a jump gets off.

## How high the sled hovers over the ground, its middle above it, metres.
const HOVER := 0.9
const SPEED := 11.0
const ACCEL := 12.0
const TURN := 3.0
## Seats from the middle of the sled: the driver in front, a passenger behind.
const SEATS: Array = [Vector3(0.0, 0.2, -0.6), Vector3(0.0, 0.2, 0.8)]
const REACH := 3.5
const PAINT := Color(0.45, 0.85, 1.0)


func _mod_init() -> void:
	# Both sides know the drive by its id: the server runs it, and the driver's client predicts with it.
	api.platform_drive("example_lift:hover", _hover)
	api.on("run.started", _build)
	api.on("level.changed", _build)
	api.on("interact.find", _find)
	api.on("platform.draw", _draw)


func _build(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if not world.is_server:
		return
	var middle := world.level.spawn_rect.get_center()
	var base := Vector3(middle.x, world.level.height_at(middle.x, middle.y), middle.y)
	# A lift: there and back, standing two seconds at each end.
	world.platforms.add({"size": Vector3(4.0, 0.4, 4.0), "loop": "pingpong", "time": 4.0, "wait": 2.0, "ease": "smooth",
		"path": [base + Vector3(9.0, 0.15, 0.0), base + Vector3(9.0, 7.0, 0.0)]})
	# A ferry that turns round on the way over.
	var from := base + Vector3(-9.0, 0.15, 6.0)
	world.platforms.add({"size": Vector3(4.0, 0.3, 6.0), "loop": "pingpong", "time": 8.0, "wait": 3.0, "ease": "smooth",
		"color": Color(0.5, 0.4, 0.3), "path": [{"center": from, "yaw": 0.0},
		{"center": from + Vector3(0.0, 0.0, -18.0), "yaw": PI}]})
	world.platforms.add({"size": Vector3(2.0, 0.4, 2.8), "center": base + Vector3(0.0, HOVER, -7.0), "seats": SEATS,
		"drive": "example_lift:hover", "color": PAINT, "data": {"sled": true}})


## The sled's drive: the keys pull it where the driver looks, and it floats over whatever ground there is.
static func _hover(input: Dictionary, state: Dictionary, delta: float) -> void:
	var move: Vector2 = input.move
	var wish := Basis(Vector3.UP, input.yaw) * Vector3(move.x, 0.0, move.y) * SPEED
	var v: Vector3 = state.velocity
	var flat := Vector3(v.x, 0.0, v.z).move_toward(wish, ACCEL * delta)
	state.velocity = Vector3(flat.x, clampf((float(input.ground) + HOVER - state.center.y) * 6.0, -8.0, 8.0), flat.z)
	if input.driven:
		state.yaw = rotate_toward(float(state.yaw), float(input.yaw), TURN * delta)


func _find(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var p: Player = ctx.player
	if p.motor.ride.size() == 4:
		return  # seated: a jump gets off
	for s: Dictionary in world.platforms.list.values():
		if not s.data.get("sled", false):
			continue
		var driven: bool = s.driver != 0
		ctx.candidates.append({"position": world.platforms.pose(s.id).origin, "reach": REACH, "key": s.id,
			"hint": tr("EXAMPLE_LIFT_RIDE" if driven else "EXAMPLE_LIFT_DRIVE"), "use": _board})


## Server: the key was pressed on the sled.
func _board(world: World, p: Player, candidate: Dictionary) -> void:
	if world.platforms.driver_of(candidate.key) == 0:
		world.platforms.drive(candidate.key, p)
	else:
		world.platforms.sit(candidate.key, p)


## A back to lean on, added to the box the game draws.
func _draw(ctx: Dictionary) -> void:
	if not ctx.platform.data.get("sled", false):
		return
	var back := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.0, 0.6, 0.15)
	back.mesh = mesh
	back.position = Vector3(0.0, 0.5, 1.3)
	back.material_override = Palette.solid(PAINT)
	(ctx.node as Node3D).add_child(back)
