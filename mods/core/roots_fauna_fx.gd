extends RefCounted
## Client: what is seen of the Great Roots' creatures (roots_fauna.gd) beyond their own animations: the roots the shaggy
## thicket calls out of the ground (small ends poking up where they will be, then the whole of them curling in over
## whoever stands there) and the leaves it loses when it is badly hurt.

const BARK := Color(0.2, 0.12, 0.062)
const LEAF := Color(0.2, 0.33, 0.08)
const LEAF_DARK := Color(0.09, 0.18, 0.055)
const DUST := Color(0.2, 0.17, 0.12, 0.45)
## Roots in the outer ring and the inner one, as shares of the radius.
const OUTER := 13
const OUTER_AT := 0.86
const INNER := 7
const INNER_AT := 0.46
## Seconds the roots take to break out, how long they stand and how long they take to sink back.
const RISE := 0.16
const STAND := 1.05
const SINK := 0.45

static var _root: ArrayMesh


## Over the windup: the ends of the roots work their way up, all round where they are about to break out.
static func warn(world: World, data: Dictionary, node: Node3D) -> void:
	var roots := Roots.new()
	roots.windup = float(data.windup)
	roots.warning = true
	node.add_child(roots)
	_plant(world, data, roots)


## The blow: the roots break out, curl in and sink back.
static func burst(world: World, data: Dictionary) -> void:
	var roots := Roots.new()
	world.fx_root().add_child(roots)
	_plant(world, data, roots)
	var at: Vector3 = data.points[0]
	var motes := FxMotes.of(world.fx_root())
	var radius := float(data.radius)
	for i in FxMotes.some(34.0, at):
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var p := at + out * radius * randf_range(0.35, 0.95)
		p.y = world.level.height_at(p.x, p.z)
		motes.puff(p + Vector3.UP * 0.2, out * 0.8 + Vector3.UP * randf_range(0.3, 1.6), DUST, randf_range(0.6, 1.1), 0.5,
			1.6, 2.6, 0.25)
		motes.bit(p, out * randf_range(0.5, 2.5) + Vector3.UP * randf_range(2.0, 5.0), Color(BARK, 0.0),
			Vector3(0.06, 0.05, randf_range(0.16, 0.34)), 1.2, p.y)


## The leaves a thicket loses, off its crown and down about its feet. args: position (of the crown).
static func leaves(parent: Node3D, args: Dictionary) -> void:
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(46.0, at):
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		motes.bit(at + out * randf_range(0.2, 0.8) + Vector3.UP * randf_range(-0.3, 0.4),
			out * randf_range(0.8, 2.8) + Vector3.UP * randf_range(0.4, 3.2),
			Color(LEAF if i % 3 else LEAF_DARK, 0.0), Vector3(randf_range(0.14, 0.24), 0.02, randf_range(0.1, 0.17)),
			randf_range(1.6, 2.6), at.y - 1.9, 5.5, 9.0)


static func _plant(world: World, data: Dictionary, roots: Roots) -> void:
	var centre: Vector3 = data.points[0]
	var radius := float(data.radius)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.get("id", 0))  # the same roots warn and break out
	for ring: Array in [[OUTER, OUTER_AT, 1.15], [INNER, INNER_AT, 0.8]]:
		for k in int(ring[0]):
			var a := TAU * (k + rng.randf_range(-0.3, 0.3)) / int(ring[0])
			var far := radius * float(ring[1]) * rng.randf_range(0.9, 1.08)
			var p := centre + Vector3(cos(a), 0.0, sin(a)) * far
			p.y = world.level.height_at(p.x, p.z)
			var mi := MeshInstance3D.new()
			mi.mesh = _mesh()
			# (PI - a turns the hook of the mesh, which bends towards +X, in towards the middle.)
			var size := float(ring[2]) * rng.randf_range(0.82, 1.2)
			mi.basis = Basis(Vector3.UP, PI - a + rng.randf_range(-0.4, 0.4)).scaled(Vector3.ONE * size)
			mi.position = p + Vector3.DOWN * 3.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			roots.add_child(mi)
			roots.plants.append([mi, p, size, rng.randf()])


## One hooked root: a tapering five-sided tube that rises, thins and bends over towards +X, with a knot of a side shoot.
static func _mesh() -> ArrayMesh:
	if _root:
		return _root
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(st, [Vector3(0.0, -0.35, 0.0), Vector3(0.02, 0.35, 0.0), Vector3(0.12, 0.85, 0.03), Vector3(0.38, 1.16, 0.05),
		Vector3(0.7, 1.06, 0.02)], [0.19, 0.155, 0.115, 0.07, 0.012])
	_tube(st, [Vector3(0.03, 0.4, 0.0), Vector3(-0.2, 0.66, 0.1), Vector3(-0.24, 0.92, 0.12)], [0.085, 0.05, 0.008])
	st.generate_normals()
	_root = st.commit()
	_root.surface_set_material(0, Palette.solid(BARK))
	return _root


static func _tube(st: SurfaceTool, path: Array, thick: Array) -> void:
	const SIDES := 5
	var rings: Array = []
	for k in path.size():
		var along: Vector3 = (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		var u := along.cross(Vector3.BACK if absf(along.z) < 0.9 else Vector3.RIGHT).normalized()
		var v := along.cross(u)
		var ring: Array[Vector3] = []
		for s in SIDES:
			var w := TAU * s / SIDES
			ring.append(path[k] + (u * cos(w) + v * sin(w)) * float(thick[k]))
		rings.append(ring)
	for k in path.size() - 1:
		for s in SIDES:
			var n := (s + 1) % SIDES
			var middle: Vector3 = (path[k] + path[k + 1]) * 0.5
			_triangle(st, rings[k][s], rings[k][n], rings[k + 1][n], middle)
			_triangle(st, rings[k][s], rings[k + 1][n], rings[k + 1][s], middle)


## A flat triangle that faces away from `inside` (Godot's front faces go clockwise as seen).
static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var outwards := (b - a).cross(c - a).dot((a + b + c) / 3.0 - inside) > 0.0
	st.set_smooth_group(-1)
	for p: Vector3 in ([a, c, b] if outwards else [a, b, c]):
		st.add_vertex(p)


class Roots extends Node3D:
	var plants: Array = []  # [mesh instance, its foot on the ground, size, chance 0..1]
	var warning := false
	var windup := 1.0
	var _time := 0.0

	func _process(delta: float) -> void:
		_time += delta
		if not warning and _time > RISE + STAND + SINK:
			queue_free()
			return
		for plant: Array in plants:
			var mi: MeshInstance3D = plant[0]
			var size: float = plant[2]
			var chance: float = plant[3]
			var deep: float
			if warning:
				# Only the bent tips, creeping up and twitching; they never stand high enough to hide the warning.
				var up := clampf(_time / maxf(windup, 0.1) * 1.3 - chance * 0.3, 0.0, 1.0)
				deep = lerpf(1.45, 0.72, up) + 0.05 * sin(_time * 19.0 + chance * 40.0)
			elif _time < RISE + chance * 0.08:
				deep = lerpf(0.96, -0.08, clampf(_time / RISE - chance * 0.3, 0.0, 1.0))
			elif _time < RISE + STAND:
				deep = 0.0 + 0.03 * sin(_time * 14.0 + chance * 40.0)
			else:
				deep = lerpf(0.0, 1.55, (_time - RISE - STAND) / SINK)
			mi.position = (plant[1] as Vector3) + Vector3.DOWN * deep * size
