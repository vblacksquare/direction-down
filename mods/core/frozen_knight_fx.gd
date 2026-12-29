extends RefCounted
## Client: what the Rime Knight (frozen_knight.gd) looks like beyond its clips: the ice that bursts where a blow lands,
## the thorns that stay in the ground, the ward before its guard and the thorns that arc from its back. The red of a
## telegraph is the game's; what is drawn here is ice, but for the ring round a standing thorn, which hurts.

const Me := preload("frozen_knight_fx.gd")

const ICE := Color(0.55, 0.68, 0.82)
const DARK_ICE := Color(0.19, 0.27, 0.36)
const RIME := Color(0.82, 0.88, 0.92)
## Spikes of a standing cluster, how tall the tallest is, metres, and the seconds they take to come up.
const SPIKES := 9
const SPIKE_TALL := 3.2
const RISE := 0.18
## The ward before its guard: its slabs, the arc it stands on (half, radians: the guarded one) and how far out, metres,
## and the height of the sheet of ice between the slabs.
const SLABS := 7
const WARD_HALF := 1.31
const WARD_OUT := 6.2
const WARD_TALL := 4.6
## The chips that fly off the ward as a blow glances off it.
const CHIPS := 14.0

static var _spike: ArrayMesh


## A shard of ice a metre high and a metre wide at the foot, crooked, flat faced.
static func spike() -> ArrayMesh:
	if _spike:
		return _spike
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot: Array[Vector3] = []
	var waist: Array[Vector3] = []
	for i in 5:
		var turn := TAU * i / 5.0 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(turn), 0.0, sin(turn)) * 0.5 * rng.randf_range(0.7, 1.2)
		foot.append(out)
		waist.append(out * 0.55 + Vector3(0.1, rng.randf_range(0.4, 0.62), 0.0))
	var tip := Vector3(0.24, 1.0, 0.04)
	for i in 5:
		var j := (i + 1) % 5
		for face: Array in [[foot[i], foot[j], waist[j]], [foot[i], waist[j], waist[i]], [waist[i], waist[j], tip]]:
			st.set_normal((face[2] - face[0]).cross(face[1] - face[0]).normalized())
			for p: Vector3 in face:
				st.add_vertex(p)
	_spike = st.commit()
	return _spike


static func _piece(color: Color) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = spike()
	out.material_override = Palette.toon(color)
	return out


## The thorns that stand in the ground: a crown of shards round a tall one, and a red ring as wide as what pricks.
static func cluster(telegraph: Dictionary, node: Node3D) -> void:
	var radius := float(telegraph.values.radius)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(telegraph.id)
	for point: Vector3 in telegraph.points:
		var root := Node3D.new()
		node.add_child(root)
		root.position = point
		for i in SPIKES:
			var shard := _piece(DARK_ICE if i % 3 else ICE)
			var turn := TAU * i / float(SPIKES - 1) + rng.randf_range(-0.25, 0.25)
			var far := 0.0 if i == 0 else radius * rng.randf_range(0.35, 0.75)
			var tall := SPIKE_TALL if i == 0 else SPIKE_TALL * rng.randf_range(0.35, 0.7)
			var wide := tall * rng.randf_range(0.28, 0.4)
			shard.position = Vector3(sin(turn) * far, -0.25, cos(turn) * far)
			# Turned to lean out from the middle.
			shard.basis = Basis(Vector3.UP, turn - PI * 0.5) * Basis(Vector3.BACK, -0.05 - far / radius * 0.45) \
				* Basis().scaled(Vector3(wide, tall, wide))
			root.add_child(shard)
		if root.is_inside_tree():
			root.scale = Vector3(1.0, 0.05, 1.0)
			root.create_tween().tween_property(root, "scale", Vector3.ONE, RISE)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = radius - 0.16
		torus.outer_radius = radius
		torus.rings = 40
		torus.ring_segments = 4
		ring.mesh = torus
		var glass := StandardMaterial3D.new()
		glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.albedo_color = Color(Palette.DANGER, 0.55)
		ring.material_override = glass
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = point + Vector3(0.0, 0.14, 0.0)
		ring.scale = Vector3(1.0, 0.25, 1.0)
		node.add_child(ring)


## The ward before its guard: a crescent of pale ice that stands between it and whoever it faces, and turns with it.
class Ward:
	extends Node3D

	var world: World
	var slot := -1
	var grown := 0.0
	var seconds := 0.4

	func _process(delta: float) -> void:
		grown = minf(grown + delta / seconds, 1.0)
		scale = Vector3.ONE * maxf(grown, 0.05)
		var c: Variant = world.enemy_view.cur.get(slot) if world.enemy_view else null
		if c == null:
			return
		position = position.lerp(c[2], minf(delta * 12.0, 1.0))
		rotation.y = lerp_angle(rotation.y, float(c[3]), minf(delta * 10.0, 1.0))


static func ward(world: World, telegraph: Dictionary, node: Node3D) -> void:
	var out := Ward.new()
	out.world = world
	out.slot = int(telegraph.enemy)
	out.seconds = float(telegraph.windup)
	out.position = telegraph.points[0]
	out.rotation.y = float(telegraph.yaw)
	node.add_child(out)
	out.add_child(_sheet())
	for i in SLABS:
		var at := lerpf(-WARD_HALF, WARD_HALF, i / float(SLABS - 1))
		var slab := _piece(ICE if i % 2 else RIME)
		var tall := 5.0 - absf(at) * 1.4
		# Forward is -Z.
		slab.position = Vector3(sin(at) * WARD_OUT, 2.4 + (i % 2) * 0.7, -cos(at) * WARD_OUT)
		slab.basis = Basis(Vector3.UP, -at) * Basis().scaled(Vector3(1.5, tall, 0.3))
		out.add_child(slab)
		# Its lower half: the same shard, point down.
		var root := _piece(DARK_ICE)
		root.position = slab.position
		root.basis = Basis(Vector3.UP, -at) * Basis().scaled(Vector3(1.5, -tall * 0.45, 0.3))
		out.add_child(root)


## A curved pane of ice over the whole guarded arc, seen through: which side turns blows shows at any distance.
static func _sheet() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 16
	for i in steps:
		var a := lerpf(-WARD_HALF, WARD_HALF, float(i) / steps)
		var b := lerpf(-WARD_HALF, WARD_HALF, float(i + 1) / steps)
		var low := Vector3(sin(a), 0.0, -cos(a)) * WARD_OUT
		var next := Vector3(sin(b), 0.0, -cos(b)) * WARD_OUT
		var up := Vector3(0.0, WARD_TALL, 0.0)
		for p: Vector3 in [low, next, next + up, low, next + up, low + up]:
			st.add_vertex(p)
	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.albedo_color = Color(RIME, 0.3)
	var out := MeshInstance3D.new()
	out.mesh = st.commit()
	out.material_override = glass
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## A blow glances off the ward: chips fly.
static func glance(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var from: Vector3 = args.get("position", Vector3.ZERO)
	for i in FxMotes.some(CHIPS, from):
		var away := Vector3(randf_range(-1.0, 1.0), randf_range(-0.2, 1.0), randf_range(-1.0, 1.0)).normalized()
		var cold := RIME.lerp(ICE, randf())
		cold.a = 0.0
		motes.bit(from, away * randf_range(3.0, 7.0), cold, Vector3(0.09, 0.09, randf_range(0.2, 0.45)),
			randf_range(0.4, 0.8), from.y - 4.0)
	return motes


## The thorns it sows arc from its back into every ring but the first, which the game's own shell takes.
static func lobs(_world: World, telegraph: Dictionary, node: Node3D) -> void:
	var shot: ProjectileDef = Content.projectiles.get("frozen_thorn")
	if shot == null or not telegraph.has("muzzle"):
		return
	for i in range(1, (telegraph.points as Array).size()):
		var lob := LobView.new()
		node.add_child(lob)
		lob.setup(telegraph.muzzle, telegraph.points[i], telegraph.windup, shot)


## Splinters along a line `length` metres from `at` towards `yaw`, and a round of them of `radius` at its end.
static func burst(world: World, at: Vector3, yaw: float, length: float, radius: float) -> void:
	if world.fx_root() == null:
		return
	Fx.play("frozen_crack_burst", world.fx_root(), {"world": world, "position": at, "yaw": yaw, "length": length,
		"radius": radius, "important": true})


## Ice bursts in a ring where it landed or came out, or where a thorn shattered.
static func ring_burst(world: World, data: Dictionary) -> void:
	for point: Vector3 in data.points:
		burst(world, point, 0.0, 0.0, float(data.radius) * 0.8)
		burst(world, point, 0.0, 0.0, float(data.radius) * 0.4)


static func lane_burst(world: World, data: Dictionary) -> void:
	burst(world, data.points[0], float(data.yaw), float(data.values.length), float(data.values.width) * 0.6)


static func sweep_burst(world: World, data: Dictionary) -> void:
	for i in 3:
		burst(world, data.points[0], float(data.yaw) + deg_to_rad(float(data.angle)) * (i - 1) / 2.0,
			float(data.reach) * 0.85, 1.2)


static func crown_burst(world: World, data: Dictionary) -> void:
	if data.values.get("disc", true):
		burst(world, data.points[0], 0.0, 0.0, float(data.values.inner))
	var spokes := int(data.values.spokes)
	for k in spokes:
		burst(world, data.points[0], float(data.yaw) + TAU * k / spokes, float(data.values.radius) * 0.85, 1.6)
		burst(world, data.points[0], float(data.yaw) + TAU * k / spokes, float(data.values.radius) * 0.5, 1.2)


static func seeds_burst(world: World, data: Dictionary) -> void:
	for point: Vector3 in data.points:
		burst(world, point, 0.0, 0.0, float(data.values.radius))
