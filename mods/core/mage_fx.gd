extends RefCounted
## The light of the mage's spells: rings of runes, the lance and the burst of blood, the pillar of fire. Clients only.

## The glyphs of the runes: strokes in a unit box.
const GLYPHS := [
	[[0.0, 0.0, 0.0, 1.0], [0.0, 1.0, 1.0, 0.6], [1.0, 0.6, 0.0, 0.3]],
	[[0.5, 0.0, 0.5, 1.0], [0.5, 1.0, 1.0, 0.7], [0.5, 0.6, 0.0, 0.3]],
	[[0.0, 0.0, 0.5, 1.0], [0.5, 1.0, 1.0, 0.0], [0.25, 0.5, 0.75, 0.5]],
	[[0.0, 0.0, 0.0, 1.0], [1.0, 0.0, 1.0, 1.0], [0.0, 0.7, 1.0, 0.3]],
	[[0.0, 1.0, 1.0, 1.0], [1.0, 1.0, 0.0, 0.5], [0.0, 0.5, 1.0, 0.0]],
	[[0.5, 0.0, 0.5, 1.0], [0.0, 0.75, 0.5, 0.45], [1.0, 0.75, 0.5, 0.45]],
	[[0.0, 0.5, 0.5, 1.0], [0.5, 1.0, 1.0, 0.5], [1.0, 0.5, 0.5, 0.0], [0.5, 0.0, 0.0, 0.5]],
	[[0.0, 0.0, 0.0, 1.0], [0.0, 1.0, 0.8, 0.75], [0.0, 0.55, 0.8, 0.3]],
]
const RING_GLYPHS := 16
const HAND_RING := 0.34

static var _ring_mesh: ArrayMesh
static var _tongue_mesh: ArrayMesh


## A flat ring of runes between two lines, of radius 1, facing +Z.
static func ring_mesh() -> ArrayMesh:
	if _ring_mesh:
		return _ring_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r: float in [0.98, 0.72]:
		for k in 48:
			_line(st, Vector2.from_angle(TAU * k / 48.0) * r, Vector2.from_angle(TAU * (k + 1) / 48.0) * r, 0.022)
	for g in RING_GLYPHS:
		var out := Vector2.from_angle(TAU * g / RING_GLYPHS)
		var side := Vector2(out.y, -out.x)
		for s: Array in GLYPHS[(g * 5) % GLYPHS.size()]:
			var from := out * (0.77 + 0.16 * float(s[1])) + side * (float(s[0]) - 0.5) * 0.13
			var to := out * (0.77 + 0.16 * float(s[3])) + side * (float(s[2]) - 0.5) * 0.13
			_line(st, from, to, 0.024)
	_ring_mesh = st.commit()
	return _ring_mesh


static func _line(st: SurfaceTool, a: Vector2, b: Vector2, width: float) -> void:
	var along := (b - a).normalized()
	var n := Vector2(-along.y, along.x) * width * 0.5
	a -= along * width * 0.3
	b += along * width * 0.3
	for v: Vector2 in [a - n, b - n, b + n, a - n, b + n, a + n]:
		st.add_vertex(Vector3(v.x, v.y, 0.0))


## A tongue of flame, or a spike of blood: a four-sided point of height 1 standing on the origin.
static func tongue_mesh() -> ArrayMesh:
	if _tongue_mesh:
		return _tongue_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var a := Vector3(cos(TAU * k / 4.0), 0.0, sin(TAU * k / 4.0)) * 0.5
		var b := Vector3(cos(TAU * (k + 1) / 4.0), 0.0, sin(TAU * (k + 1) / 4.0)) * 0.5
		var belt := Vector3(0.0, 0.3, 0.0)
		for v: Vector3 in [Vector3.ZERO, a + belt, b + belt, a + belt, Vector3.UP, b + belt]:
			st.add_vertex(v)
	_tongue_mesh = st.commit()
	return _tongue_mesh


static func light(color: Color, shine: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r * 1.6, color.g * 1.6, color.b * 1.6, clampf(shine, 0.0, 1.0))
	return m


static func _part(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Two rings of runes turn round the casting hand of args.player for args.duration seconds.
static func hand_ring(parent: Node3D, args: Dictionary) -> Node:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = args.position
	var shine := float(args.get("shine", 1.0))
	var material := light(args.get("color", Color.ORANGE_RED), shine)
	var rings: Array[MeshInstance3D] = [_part(root, ring_mesh(), material), _part(root, ring_mesh(), material)]
	var turn := root.create_tween()
	turn.tween_method(func(t: float) -> void:
		if is_instance_valid(args.get("player")):
			var p: Player = args.player
			root.global_position = p.hand_position(p.middle())
			root.global_basis = Basis.looking_at(PlayerMotor.aim_dir(p.yaw, p.pitch), Vector3.UP)
		var size := HAND_RING * float(args.get("size", 1.0)) * maxf(ease(clampf(t * 5.0, 0.0, 1.0), 0.4), 0.01)
		rings[0].basis = Basis(Vector3.BACK, t * 5.0).scaled(Vector3.ONE * size)
		rings[1].basis = Basis(Vector3.RIGHT, 1.2) * Basis(Vector3.BACK, -t * 7.0).scaled(Vector3.ONE * size * 1.25)
		material.albedo_color.a = shine * clampf((1.0 - t) * 3.0, 0.0, 1.0), 0.0, 1.0, float(args.get("duration", 0.42)))
	turn.tween_callback(root.queue_free)
	return root


## Where a pillar of fire will rise: a circle of runes on the ground.
static func circle(parent: Node3D, args: Dictionary) -> Node:
	var radius := float(args.get("radius", 4.0))
	var seconds := float(args.get("duration", 0.45))
	var material := light(args.get("color", Color.ORANGE_RED), float(args.get("shine", 1.0)))
	var ring := _part(parent, ring_mesh(), material)
	ring.position = args.position + Vector3.UP * 0.12
	var tw := ring.create_tween()
	tw.tween_method(func(t: float) -> void:
		var grown := radius * lerpf(0.55, 1.0, ease(t, 0.3))
		ring.basis = Basis(Vector3.UP, t * 1.6) * Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * grown), 0.0, 1.0, seconds)
	tw.tween_property(material, "albedo_color:a", 0.0, 0.35)
	tw.tween_callback(ring.queue_free)
	return ring


## Tongues of fire shoot up all over the circle, highest in the middle.
static func pillar(parent: Node3D, args: Dictionary) -> Node:
	var radius := float(args.get("radius", 4.0))
	var color: Color = args.get("color", Color.ORANGE_RED)
	var root := Node3D.new()
	parent.add_child(root)
	root.position = args.position
	var shine := float(args.get("shine", 1.0))
	var skins := [light(color, 0.75 * shine), light(Color(1.0, 0.7, 0.25), 0.8 * shine)]
	var tongues: Array = []
	for i in maxi(Graphics.particles(26), 8):
		var out := sqrt(randf())
		var mi := _part(root, tongue_mesh(), skins[i % 2])
		var at := Vector2.from_angle(randf() * TAU) * out * radius * 0.85
		mi.position = Vector3(at.x, 0.0, at.y)
		mi.rotation.y = randf() * TAU
		tongues.append([mi, lerpf(6.5, 1.8, out) * randf_range(0.8, 1.2), lerpf(1.3, 0.7, out), randf() * 0.25])
	var tw := root.create_tween()
	tw.tween_method(func(t: float) -> void:
		for f: Array in tongues:
			var u := clampf((t - float(f[3])) / 0.75, 0.0, 1.0)
			var high := sin(PI * pow(u, 0.55))
			(f[0] as Node3D).scale = Vector3(float(f[2]) * (1.0 - 0.6 * u), float(f[1]), float(f[2]) * (1.0 - 0.6 * u)) \
				* maxf(high, 0.001)
			(f[0] as Node3D).position.y = u * u * 2.0, 0.0, 1.0, 0.8)
	tw.tween_callback(root.queue_free)
	return root


## The lance: a straight spike of blood with a thread of it winding round, thinning out where it flew.
static func lance(parent: Node3D, args: Dictionary) -> Node:
	var from: Vector3 = args.get("from", args.position)
	var to: Vector3 = args.get("to", args.position)
	var far := from.distance_to(to)
	if far < 0.1:
		return null
	var way := from.direction_to(to)
	var side := way.cross(Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT).normalized()
	var root := Node3D.new()
	parent.add_child(root)
	root.transform = Transform3D(Basis(side, way, side.cross(way)), from)
	var skin := light(Color(0.75, 0.03, 0.05), float(args.get("shine", 1.0)))
	var spike := _part(root, tongue_mesh(), skin)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := clampi(roundi(far * 2.0), 8, 90)
	for k in steps:
		var rows: Array[Vector3] = []
		for j in 2:
			var t := float(k + j) / steps
			var a := t * far * 1.4
			var r := 0.18 * sin(PI * t)
			rows.append(Vector3(cos(a) * r, t * far, sin(a) * r))
			rows.append(Vector3(cos(a) * r * 1.35, t * far + 0.05, sin(a) * r * 1.35))
		for v: Vector3 in [rows[0], rows[1], rows[3], rows[0], rows[3], rows[2]]:
			st.add_vertex(v)
	var thread := _part(root, st.commit(), light(Color(1.0, 0.28, 0.08), 0.8))
	var time := 0.32 * float(args.get("duration", 1.0))
	var tw := root.create_tween()
	tw.tween_method(func(t: float) -> void:
		spike.scale = Vector3(0.16 * (1.0 - t) + 0.001, far, 0.16 * (1.0 - t) + 0.001)
		thread.scale = Vector3(1.0 + 2.0 * t, 1.0, 1.0 + 2.0 * t)
		skin.albedo_color.a = 1.0 - t
		(thread.material_override as StandardMaterial3D).albedo_color.a = 0.8 * (1.0 - t), 0.0, 1.0, time)
	tw.tween_callback(root.queue_free)
	return root


## Spikes of blood fly out of her in all directions and a ring of runes runs out to where they reach.
static func burst(parent: Node3D, args: Dictionary) -> Node:
	var radius := float(args.get("radius", 10.0))
	var root := Node3D.new()
	parent.add_child(root)
	root.position = args.position
	var shine := float(args.get("shine", 1.0))
	var skin := light(Color(0.75, 0.03, 0.05), shine)
	var fire := light(Color(1.0, 0.32, 0.08), shine)
	var ring := _part(root, ring_mesh(), fire)
	var spikes: Array = []
	var count := maxi(Graphics.particles(44), 14)
	for i in count:
		# Evenly over a ball, along a spiral.
		var y := 1.0 - 2.0 * (i + 0.5) / count
		var way := Vector3(0.0, y, sqrt(1.0 - y * y)).rotated(Vector3.UP, i * 2.4)
		var mi := _part(root, tongue_mesh(), skin if i % 4 else fire)
		var turn := Basis(Quaternion(Vector3.UP, way)) if way.y > -0.99 else Basis(Vector3.RIGHT, PI)
		spikes.append([mi, way, turn, randf_range(0.8, 1.6)])
	var tw := root.create_tween()
	tw.tween_method(func(t: float) -> void:
		var out := ease(t, 0.35)
		ring.basis = Basis(Vector3.UP, t * 1.2) * Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * maxf(radius * out, 0.01))
		for s: Array in spikes:
			var mi: MeshInstance3D = s[0]
			var thin := 0.22 * (1.0 - t) + 0.001
			mi.transform = Transform3D((s[2] as Basis) * Basis.from_scale(Vector3(thin, float(s[3]) * (1.0 - 0.5 * t), thin)),
				(s[1] as Vector3) * radius * 0.85 * out)
		skin.albedo_color.a = shine * clampf((1.0 - t) * 2.0, 0.0, 1.0)
		fire.albedo_color.a = shine * clampf((1.0 - t) * 1.6, 0.0, 1.0), 0.0, 1.0, 0.65)
	tw.tween_callback(root.queue_free)
	return root
