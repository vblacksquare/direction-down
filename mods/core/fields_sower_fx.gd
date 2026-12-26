extends RefCounted
## Client: what the Last Sower's blows (fields_sower.gd) do to the field: earth thrown up, dust, chaff, and stalks that
## stand up out of the ground and sink back. Looks only, and none of it is the danger colour.

const STRAW := Color(0.5, 0.36, 0.13)
const CHAFF := Color(0.82, 0.66, 0.3)
const EARTH := Color(0.17, 0.11, 0.065)
const DUST := Color(0.44, 0.36, 0.26, 0.6)

static var _stalk_mesh: CylinderMesh


## Registers what the server asks for by name while the march is under way. Called by fields_sower.gd.
static func register(api: ModApi) -> void:
	api.vfx({"id": "fields_march_dust", "color": DUST, "play": _march_dust})


## The build-up of a blow: the dust of the field lifts round its feet.
static func gather(_world: World, data: Dictionary, node: Node3D) -> void:
	# Where it stands as the blow begins: a client has the telegraph, not the server's enemies.
	var at: Vector3 = data.points[0]
	var size := float(data.get("size", 1.0))
	var motes := FxMotes.of(node)
	var windup := maxf(float(data.windup), 0.1)
	for i in FxMotes.some(34.0, at):
		var a := randf() * TAU
		var from := at + Vector3(cos(a), 0.0, sin(a)) * randf_range(1.5, 4.5) * size
		motes.spark(from + Vector3(0.0, 0.2, 0.0), Vector3(-cos(a) * 1.2, randf_range(1.5, 4.0), -sin(a) * 1.2), CHAFF,
			randf_range(0.6, 1.2), 0.05, 0.04, -0.4, 0.8, randf() * windup * 0.7)


## The beam through the air: dust and straw off the whole arc it raked.
static func sweep(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var reach := float(data.reach)
	var half := deg_to_rad(float(data.angle))
	var motes := FxMotes.of(world.fx_root())
	for i in FxMotes.some(30.0, at):
		var f := randf()
		var a := float(data.yaw) + lerpf(-half, half, f)
		var out := Vector3(-sin(a), 0.0, -cos(a))
		var p := _floor(world, at + out * reach * randf_range(0.45, 0.95))
		var along := out.cross(Vector3.UP) * -1.0
		var wait := f * 0.14
		motes.puff(p + Vector3(0.0, 0.5, 0.0), along * 3.0 + out * 1.5, DUST, randf_range(0.7, 1.2), 0.6, 2.6, 3.0, 0.3,
			0.0, wait)
		motes.bit(p + Vector3(0.0, 0.3, 0.0), along * randf_range(3.0, 8.0) + Vector3(0.0, randf_range(2.0, 6.0), 0.0),
			CHAFF, Vector3(0.06, 0.06, 0.5), 1.6, p.y, 14.0, 12.0, wait)
	_shake(world, at + Vector3(-sin(data.yaw), 0.0, -cos(data.yaw)) * reach * 0.6, 0.8, 24.0)


## The share through the ground: along every lane the earth flies and stalks stand up in the torn row.
static func furrow(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var size := float(data.get("size", 1.0))
	var long := float(data.values.length)
	for angle: float in data.values.get("angles", [0.0]):
		var a := float(data.yaw) - angle
		var out := Vector3(-sin(a), 0.0, -cos(a))
		var d := 2.0 * size
		while d < long:
			var p := _floor(world, at + out * d)
			var wait := d / 55.0
			_earth(world, p, out, float(data.values.width) * 0.5, wait)
			if randf() < 0.5:
				_stalks(world, p + out.cross(Vector3.UP) * randf_range(-0.8, 0.8), 8, randf_range(1.0, 2.0) * size, 0.35,
					wait)
			d += 2.2
	_shake(world, at + Vector3(-sin(data.yaw), 0.0, -cos(data.yaw)) * long * 0.3, 0.9, 30.0)


## What it sowed comes up.
static func sprout(world: World, data: Dictionary) -> void:
	for p: Vector3 in data.points:
		_stalks(world, p, 30, float(data.radius) * 1.1, float(data.radius) * 0.75, 0.0)
		_earth(world, p, Vector3.ZERO, float(data.radius) * 0.6, 0.0)


## It stands up out of the furrows and brings everything down.
static func arrival(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius := float(data.radius)
	for i in 26:
		var a := TAU * i / 26.0 + randf() * 0.2
		var p := _floor(world, at + Vector3(cos(a), 0.0, sin(a)) * radius * randf_range(0.55, 0.95))
		_stalks(world, p, 11, randf_range(1.8, 3.4), 0.7, randf() * 0.15)
		_earth(world, p, Vector3(cos(a), 0.0, sin(a)), 1.0, randf() * 0.1)
	_shake(world, at, 1.0, 60.0)


## Its death (EnemyDef.death_view): the dust of its fall, and a last row coming up round it. The body itself is drawn as
## usual (false).
static func dies(world: World, death: Dictionary) -> bool:
	var at: Vector3 = death.position
	var yaw: float = death.yaw
	var size := float(death.get("scale", 1.0))
	var later := Node3D.new()
	world.fx_root().add_child(later)
	var tween := later.create_tween()
	tween.tween_interval(3.55)
	tween.tween_callback(func() -> void:
		var motes := FxMotes.of(world.fx_root())
		for i in FxMotes.some(36.0, at):
			var a := randf() * TAU
			var p := at + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.5, 4.0) * size
			motes.puff(_floor(world, p) + Vector3(0.0, 0.6, 0.0), Vector3(cos(a), 0.3, sin(a)) * 3.0, DUST,
				randf_range(1.6, 2.8), 1.0, 4.5 * size, 2.0, 0.4)
		_shake(world, at, 1.0, 60.0))
	tween.tween_interval(1.4)
	tween.tween_callback(func() -> void:
		for i in 14:
			var a := yaw + TAU * i / 14.0
			var p := _floor(world, at + Vector3(cos(a), 0.0, sin(a)) * randf_range(3.0, 4.5) * size)
			_stalks(world, p, 9, randf_range(0.8, 1.8) * size, 0.6, randf() * 0.8, 3.0))
	tween.tween_interval(0.1)
	tween.tween_callback(later.queue_free)
	return false


static func _march_dust(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var radius := float(args.get("radius", 3.0))
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(9.0, at):
		var p := at + Vector3(randf_range(-radius, radius), 0.4, randf_range(-radius, radius))
		motes.puff(p, Vector3(randf_range(-2.0, 2.0), randf_range(0.5, 2.0), randf_range(-2.0, 2.0)), DUST,
			randf_range(0.9, 1.6), 0.8, 3.2, 2.5, 0.3)
		motes.bit(p, Vector3(randf_range(-4.0, 4.0), randf_range(4.0, 9.0), randf_range(-4.0, 4.0)), EARTH,
			Vector3.ONE * randf_range(0.15, 0.4), 1.4, at.y)
	return null


static func _earth(world: World, at: Vector3, out: Vector3, spread: float, wait: float) -> void:
	var motes := FxMotes.of(world.fx_root())
	for i in FxMotes.some(3.0, at):
		var side := Vector3(randf_range(-spread, spread), 0.0, randf_range(-spread, spread))
		motes.bit(at + side * 0.5 + Vector3(0.0, 0.2, 0.0),
			side * 2.0 + out * randf_range(1.0, 4.0) + Vector3(0.0, randf_range(4.0, 9.0), 0.0), EARTH,
			Vector3.ONE * randf_range(0.14, 0.42), 1.5, at.y, 18.0, 10.0, wait)
		motes.puff(at + side + Vector3(0.0, 0.4, 0.0), out + Vector3(0.0, 1.2, 0.0), DUST, randf_range(0.8, 1.4), 0.7,
			2.4, 3.0, 0.3, 0.0, wait)


## A clump of dry stalks that shoots up out of the ground, stands a moment and sinks back.
static func _stalks(world: World, at: Vector3, count: int, tall: float, wide: float, wait: float, stays := 0.7) -> void:
	if _stalk_mesh == null:
		_stalk_mesh = CylinderMesh.new()
		_stalk_mesh.top_radius = 0.012
		_stalk_mesh.bottom_radius = 0.045
		_stalk_mesh.height = 1.0
		_stalk_mesh.radial_segments = 5
		_stalk_mesh.rings = 0
		var paint := StandardMaterial3D.new()
		paint.albedo_color = STRAW
		paint.roughness = 1.0
		_stalk_mesh.material = paint
	var clump := Node3D.new()
	world.fx_root().add_child(clump)
	clump.position = at
	for i in count:
		var stalk := MeshInstance3D.new()
		stalk.mesh = _stalk_mesh
		var a := randf() * TAU
		var away := sqrt(randf()) * wide
		var high := tall * randf_range(0.55, 1.0)
		var turn := Basis(Vector3(sin(a), 0.0, -cos(a)), randf_range(0.0, 0.5))
		stalk.transform = Transform3D(turn.scaled_local(Vector3(1.0 + tall * 0.12, high, 1.0 + tall * 0.12)),
			Vector3(cos(a) * away, 0.0, sin(a) * away) + turn.y * high * 0.5)
		clump.add_child(stalk)
	clump.scale = Vector3(1.0, 0.02, 1.0)
	clump.visible = false
	var tween := clump.create_tween()
	tween.tween_interval(maxf(wait, 0.001))
	tween.tween_callback(clump.show)
	tween.tween_property(clump, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(stays)
	tween.tween_property(clump, "position:y", at.y - tall * 1.2, 0.7).set_ease(Tween.EASE_IN)
	tween.tween_callback(clump.queue_free)


static func _floor(world: World, p: Vector3) -> Vector3:
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


## Shakes the local player's view: `strength` at the place, nothing `reach` metres away.
static func _shake(world: World, at: Vector3, strength: float, reach: float) -> void:
	var p: Player = world.local_player
	if p == null:
		return
	p.shake = maxf(p.shake, strength * sqrt(clampf(1.0 - p.position.distance_to(at) / reach, 0.0, 1.0)))
