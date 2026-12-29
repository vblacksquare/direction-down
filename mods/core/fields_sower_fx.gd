extends RefCounted
## Client: what the Last Sower's blows (fields_sower.gd) do to the field: earth thrown up, dust, chaff, and stalks that
## stand up out of the ground and sink back. Looks only, and none of it is the danger colour.

const STRAW := Color(0.5, 0.36, 0.13)
const CHAFF := Color(0.82, 0.66, 0.3)
const EARTH := Color(0.17, 0.11, 0.065)
const DUST := Color(0.44, 0.36, 0.26, 0.6)
## The seed it throws: a brown husk with a pale seam and three dry awns, rimmed dark.
const HUSK := Color(0.33, 0.19, 0.09)
const SEAM := Color(0.8, 0.66, 0.38)
const AWN := Color(0.66, 0.52, 0.24)
## The grain from nose to tail: [along -Z..+Z, metres; how thick there].
const GRAIN: Array[Vector2] = [Vector2(-0.66, 0.0), Vector2(-0.48, 0.2), Vector2(-0.18, 0.33), Vector2(0.14, 0.34),
	Vector2(0.4, 0.22), Vector2(0.56, 0.0)]

## The ground of an open furrow: turned earth, dark and wet of nothing, and the clods thrown up along it.
const TILTH := Color(0.075, 0.042, 0.024, 0.85)
const CLOD := Color(0.13, 0.08, 0.045)
## How high the stalks of a standing clump are, metres (the entity's height).
const STALK_TALL := 3.2
## How much of the usual red fills a chaff circle.
const CHAFF_FILL := 0.3

static var _stalk_mesh: CylinderMesh
static var _seed_mesh: ArrayMesh
static var _head_mesh: SphereMesh


## Registers what the server asks for by name while the march is under way. Called by fields_sower.gd.
static func register(api: ModApi) -> void:
	api.vfx({"id": "fields_march_dust", "color": DUST, "play": _march_dust})
	api.vfx({"id": "fields_reaped", "color": CHAFF, "play": _reaped})


## ProjectileDef.view: the seed, as it gathers in its hand and as it flies, -Z first.
static func grain(_world: World, _info: Dictionary) -> Node3D:
	if _seed_mesh == null:
		_seed_mesh = _make_grain()
	var out := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = _seed_mesh
	body.scale = Vector3.ONE * 1.35  # to be seen in a hand ten metres up
	out.add_child(body)
	return out


## A faceted almond, flattened, with a crease down its back, and the awns behind it.
static func _make_grain() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var sides := 10
	var at := func(i: int, j: int) -> Array:
		var a := TAU * (j % sides) / sides + PI * 0.5
		var crease := j % sides == 0
		var r := GRAIN[i].y * (0.62 if crease else 1.0)
		var shade := SEAM if crease or j % sides == sides / 2 else HUSK.darkened(0.25 if i < 1 or j % 2 == 0 else 0.0)
		return [Vector3(cos(a) * r, sin(a) * r * 0.78, GRAIN[i].x), shade]
	for i in GRAIN.size() - 1:
		for j in sides:
			var corners := [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				tool.set_color(corners[k][1])
				tool.add_vertex(corners[k][0])
	for way: Vector3 in [Vector3(0.0, 0.42, 1.0), Vector3(-0.36, -0.14, 1.0), Vector3(0.36, -0.14, 1.0)]:
		var d := way.normalized()
		var across := d.cross(Vector3.UP).normalized()
		var over := across.cross(d)
		var root := Vector3(0.0, 0.0, 0.42)
		var tip := root + d * 0.85
		for j in 4:
			var from := root + (across * cos(TAU * j / 4.0) + over * sin(TAU * j / 4.0)) * 0.05
			var to := root + (across * cos(TAU * (j + 1) / 4.0) + over * sin(TAU * (j + 1) / 4.0)) * 0.05
			for p: Vector3 in [from, tip, to]:
				tool.set_color(AWN)
				tool.add_vertex(p)
	tool.generate_normals()
	var mesh := tool.commit()
	var rim := StandardMaterial3D.new()
	rim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim.albedo_color = Color(0.05, 0.03, 0.015)
	rim.cull_mode = BaseMaterial3D.CULL_FRONT
	rim.grow = true
	rim.grow_amount = 0.035
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 1.0
	paint.next_pass = rim
	mesh.surface_set_material(0, paint)
	return mesh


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


## The share turned round under its feet: a ring of earth and broken straw flies out from it.
static func tread(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius := float(data.radius)
	for i in 14:
		var a := TAU * i / 14.0 + randf() * 0.3
		var out := Vector3(cos(a), 0.0, sin(a))
		var p := _floor(world, at + out * radius * randf_range(0.45, 0.9))
		_earth(world, p, out, 1.0, randf() * 0.08)
		if i % 2 == 0:
			_stalks(world, p, 7, randf_range(0.8, 1.6), 0.4, randf() * 0.1, 0.3)
	_shake(world, at, 1.0, radius * 4.0)


## What an open furrow looks like while it lasts: dark turned earth along each of its three lanes, clods thrown up on
## both sides. Not the danger colour: it only slows.
static func open_ground(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var near := 1.5 * float(data.get("size", 1.0))
	var far := float(data.values.length)
	var half := float(data.values.width) * 0.5
	var earth := SurfaceTool.new()
	earth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clods: Array[Transform3D] = []
	for angle: float in data.values.angles:
		var a := float(data.yaw) - angle
		var out := Vector3(-sin(a), 0.0, -cos(a))
		var side := Vector3(-out.z, 0.0, out.x)
		var d := near
		while d < far:
			var next := minf(d + 1.5, far)
			var corners: Array[Vector3] = []
			for c: Array in [[d, -1.0], [next, -1.0], [next, 1.0], [d, 1.0]]:
				var p: Vector3 = at + out * float(c[0]) + side * half * float(c[1]) * randf_range(0.8, 1.05)
				p.y = world.level.ground_along(at, p.x, p.z) + 0.05
				corners.append(p)
			for k: int in [0, 1, 2, 0, 2, 3]:
				earth.set_normal(Vector3.UP)
				earth.add_vertex(corners[k])
			for edge: float in [-1.0, 1.0]:
				var p: Vector3 = at + out * (d + randf_range(0.0, 1.5)) + side * half * edge * randf_range(0.85, 1.1)
				p.y = world.level.ground_along(at, p.x, p.z) + 0.05
				var turned := Basis(Vector3(randf(), randf(), randf()).normalized(), randf() * TAU)
				clods.append(Transform3D(turned.scaled_local(Vector3.ONE * randf_range(0.18, 0.5)), p))
			d = next
	var ground := MeshInstance3D.new()
	ground.mesh = earth.commit()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = TILTH
	paint.roughness = 1.0
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ground.material_override = paint
	node.add_child(ground)
	var lump := BoxMesh.new()
	var brown := StandardMaterial3D.new()
	brown.albedo_color = CLOD
	brown.roughness = 1.0
	lump.material = brown
	node.add_child(_many(lump, clods))


## The stalk that stays (the entity fields_stalk): a clump taller than a hero, dry rods with heads of seed, that shoots up.
static func stalk(_def: EntityDef, data: Dictionary) -> Node3D:
	var rods: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var random := RandomNumberGenerator.new()
	random.seed = int(data.id) * 7919
	for i in 26:
		var a := random.randf() * TAU
		var away := sqrt(random.randf()) * 0.5
		var high := STALK_TALL * random.randf_range(0.65, 1.1)
		var turn := Basis(Vector3(sin(a), 0.0, -cos(a)), random.randf_range(0.02, 0.22))
		var root := Vector3(cos(a) * away, 0.0, sin(a) * away)
		rods.append(Transform3D(turn.scaled_local(Vector3(1.9, high, 1.9)), root + turn.y * high * 0.5))
		if i % 2 == 0:
			heads.append(Transform3D(turn.scaled_local(Vector3(1.0, 2.6, 1.0) * random.randf_range(0.8, 1.2)),
				root + turn.y * high))
	var out := Node3D.new()
	var clump := Node3D.new()
	out.add_child(clump)
	clump.add_child(_many(_rod(), rods))
	if _head_mesh == null:
		_head_mesh = SphereMesh.new()
		_head_mesh.radius = 0.09
		_head_mesh.height = 0.18
		_head_mesh.radial_segments = 6
		_head_mesh.rings = 3
		var pale := StandardMaterial3D.new()
		pale.albedo_color = CHAFF
		pale.roughness = 1.0
		_head_mesh.material = pale
	clump.add_child(_many(_head_mesh, heads))
	clump.scale = Vector3(1.0, 0.05, 1.0)
	clump.tree_entered.connect(func() -> void:
		clump.create_tween().tween_property(clump, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK) 			.set_ease(Tween.EASE_OUT), CONNECT_ONE_SHOT)
	return out


## A stalk about to be mown stirs: chaff lifts off it over the windup.
static func rustle(_world: World, data: Dictionary, node: Node3D) -> void:
	# Ten of these lie over one another: each is filled faintly and keeps its rim, or the field is one floor of red.
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var red := mi.mesh.surface_get_material(0) as StandardMaterial3D if mi.mesh else null
		if red and red.albedo_color.a < 0.5:
			red.albedo_color.a *= CHAFF_FILL
	var at: Vector3 = data.points[0]
	var motes := FxMotes.of(node)
	var windup := maxf(float(data.windup), 0.1)
	for i in FxMotes.some(18.0, at):
		var a := randf() * TAU
		motes.spark(at + Vector3(cos(a) * 0.5, randf_range(0.5, STALK_TALL), sin(a) * 0.5),
			Vector3(cos(a) * 0.4, randf_range(1.0, 3.0), sin(a) * 0.4), CHAFF, randf_range(0.5, 1.0), 0.07, 0.05, -0.3,
			0.6, randf() * windup * 0.85)


## ... and flies: straw all round it, up to where the heroes of the air hang.
static func chaff(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius := float(data.radius)
	var motes := FxMotes.of(world.fx_root())
	for i in FxMotes.some(26.0, at):
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		motes.bit(at + Vector3(0.0, 1.0, 0.0), out * randf_range(3.0, radius * 2.5) \
			+ Vector3(0.0, randf_range(3.0, 16.0), 0.0), CHAFF, Vector3(0.07, 0.07, randf_range(0.35, 0.7)), 1.4, at.y,
			12.0, 11.0)
	for i in 6:
		var a := TAU * i / 6.0
		motes.puff(at + Vector3(cos(a), 0.3, sin(a)), Vector3(cos(a), 0.4, sin(a)) * radius, DUST, randf_range(0.8, 1.3),
			0.7, 2.6, 3.0, 0.3)


## The last cut: a ring of dust and straw as wide as the harvest was.
static func harvest(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius := float(data.values.radius)
	var motes := FxMotes.of(world.fx_root())
	for i in FxMotes.some(52.0, at):
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var p := _floor(world, at + out * radius * randf_range(0.5, 1.0))
		var along := out.cross(Vector3.UP)
		motes.puff(p + Vector3(0.0, 0.5, 0.0), along * 4.0 + out * 2.0, DUST, randf_range(0.8, 1.5), 0.7, 3.0, 3.0, 0.3)
		motes.bit(p + Vector3(0.0, 0.4, 0.0), along * randf_range(4.0, 10.0) + Vector3(0.0, randf_range(2.0, 7.0), 0.0),
			CHAFF, Vector3(0.07, 0.07, 0.55), 1.6, p.y, 14.0, 12.0)
	_shake(world, at, 1.0, radius * 2.5)


## A stalk broken or mown: it falls apart into straw.
static func _reaped(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(16.0, at):
		var a := randf() * TAU
		motes.bit(at + Vector3(0.0, randf_range(0.4, STALK_TALL * 0.8), 0.0),
			Vector3(cos(a) * randf_range(1.0, 5.0), randf_range(1.0, 5.0), sin(a) * randf_range(1.0, 5.0)), STRAW,
			Vector3(0.09, 0.09, randf_range(0.6, 1.2)), 1.3, at.y)
	motes.puff(at + Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.8, 0.0), DUST, 1.4, 0.8, 2.8, 2.0, 0.3)
	return null


static func _rod() -> CylinderMesh:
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
	return _stalk_mesh


static func _many(mesh: Mesh, at: Array[Transform3D]) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = at.size()
	for i in at.size():
		many.set_instance_transform(i, at[i])
	var out := MultiMeshInstance3D.new()
	out.multimesh = many
	return out


## A clump of dry stalks that shoots up out of the ground, stands a moment and sinks back.
static func _stalks(world: World, at: Vector3, count: int, tall: float, wide: float, wait: float, stays := 0.7) -> void:
	# One draw for the whole clump, as the grass is: there are many at once.
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _rod()
	many.instance_count = count
	for i in count:
		var a := randf() * TAU
		var away := sqrt(randf()) * wide
		var high := tall * randf_range(0.55, 1.0)
		var turn := Basis(Vector3(sin(a), 0.0, -cos(a)), randf_range(0.0, 0.5))
		many.set_instance_transform(i, Transform3D(
			turn.scaled_local(Vector3(1.0 + tall * 0.12, high, 1.0 + tall * 0.12)),
			Vector3(cos(a) * away, 0.0, sin(a) * away) + turn.y * high * 0.5))
	var clump := MultiMeshInstance3D.new()
	clump.multimesh = many
	world.fx_root().add_child(clump)
	clump.position = at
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
