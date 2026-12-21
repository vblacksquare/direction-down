class_name LevelVista
extends Node3D
## Client: the far scenery beyond the edge of the world, hundreds to thousands of metres away: spires, a mountain
## range, a ring, whatever the mods' vista.json lists (Content.level_vista). Placed by the run seed, never reached
## and without collision; the haze turns it into silhouettes. Without models in vista.json it builds a few
## procedural ones (a mountain range all round, spires, a ring), so the horizon is never empty.

## The procedural mountain range stands this far out, and is this high at most (metres).
const RANGE_RADIUS := 2900.0
const RANGE_HEIGHT := 520.0
const RANGE_SEGMENTS := 180
const ROCK_COLOR := Color(0.2, 0.22, 0.26)
const STRUCTURE_COLOR := Color(0.16, 0.17, 0.2)
## A vista model stays at least this far from the edge of the world (metres).
const CLEARANCE := 250.0

var _rng := RandomNumberGenerator.new()
var _material: StandardMaterial3D


func build(run_seed: int, outer_half: float) -> void:
	_rng.seed = run_seed ^ 0x56495354
	var placed := 0
	for entry: Dictionary in Content.level_vista:
		placed += _place_model(entry, outer_half)
	if placed == 0:
		_procedural(outer_half)


## Places the copies of one vista.json entry; returns how many it placed.
func _place_model(entry: Dictionary, outer_half: float) -> int:
	var path: String = entry.path
	if not ResourceLoader.exists(path):
		push_warning("[level] no vista model %s" % path)
		return 0
	var scene := load(path) as PackedScene
	if scene == null:
		return 0
	var count := _rng.randi_range(int(entry.count_min), maxi(int(entry.count_min), int(entry.count_max)))
	for k in count:
		var dist := maxf(_rng.randf_range(float(entry.min_distance), float(entry.max_distance)), outer_half + 50.0)
		var node := scene.instantiate() as Node3D
		_add_at(node, _rng.randf() * TAU, dist, _rng.randf() * TAU, outer_half)
	return count


## Puts a model at `dist` metres along `angle` and, if its body (it may be kilometres wide) comes closer to the
## world than `clearance` metres past its edge, pushes it outward until it does not.
func _add_at(node: Node3D, angle: float, dist: float, yaw: float, outer_half: float = 0.0) -> void:
	var dir := Vector3(cos(angle), 0.0, sin(angle))
	node.position = dir * dist
	node.rotation.y = yaw
	_no_shadows(node)
	add_child(node)
	for k in 12:
		var gap := _gap_to_world(node, outer_half)
		if gap >= CLEARANCE:
			break
		node.position += dir * (CLEARANCE - gap + 20.0)


## Distance (metres) from the square of the world (half side `outer_half`) to the footprint of the model's
## bounding boxes; 0 when they overlap.
func _gap_to_world(node: Node3D, outer_half: float) -> float:
	var boxes: Array[AABB] = []
	_collect_aabbs(node, Transform3D.IDENTITY, boxes)
	var gap := INF
	for b in boxes:
		var dx := maxf(maxf(b.position.x - outer_half, -outer_half - b.end.x), 0.0)
		var dz := maxf(maxf(b.position.z - outer_half, -outer_half - b.end.z), 0.0)
		gap = minf(gap, Vector2(dx, dz).length())
	return gap


## The bounding boxes of every mesh under `n` in this node's parent space (`xf` is the parent's transform).
func _collect_aabbs(n: Node, xf: Transform3D, out: Array[AABB]) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		out.append(t * (n as MeshInstance3D).mesh.get_aabb())
	for c in n.get_children():
		_collect_aabbs(c, t, out)


func _no_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_no_shadows(c)


# --- Procedural fallback -------------------------------------------------------------------

func _procedural(outer_half: float) -> void:
	_material = StandardMaterial3D.new()
	_material.albedo_color = ROCK_COLOR
	_material.roughness = 1.0
	_material.metallic_specular = 0.0
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mountain_range()
	for k in 7:
		_spire(_rng.randf() * TAU, _rng.randf_range(900.0, 2300.0))
	_ring(_rng.randf() * TAU, 2500.0)


## A ring of jagged mountains all round the horizon, as one mesh: a wall whose top follows layered noise.
func _mountain_range() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var seed_a := _rng.randi() & 0xFFFF
	var tops: Array[float] = []
	for k in RANGE_SEGMENTS + 1:
		var a := TAU * (k % RANGE_SEGMENTS) / RANGE_SEGMENTS
		var h := RANGE_HEIGHT * (0.25 + 0.75 * LevelNoise.fbm(cos(a) * 900.0 + 5000.0, sin(a) * 900.0, 600.0, 3, seed_a))
		tops.append(h)
	for k in RANGE_SEGMENTS:
		var a0 := TAU * k / RANGE_SEGMENTS
		var a1 := TAU * (k + 1) / RANGE_SEGMENTS
		var p0 := Vector3(cos(a0), 0.0, sin(a0)) * RANGE_RADIUS
		var p1 := Vector3(cos(a1), 0.0, sin(a1)) * RANGE_RADIUS
		var t0 := p0 + Vector3(0.0, tops[k], 0.0) - p0.normalized() * 60.0
		var t1 := p1 + Vector3(0.0, tops[k + 1], 0.0) - p1.normalized() * 60.0
		var b0 := p0 + Vector3(0.0, -40.0, 0.0)
		var b1 := p1 + Vector3(0.0, -40.0, 0.0)
		verts.append_array(PackedVector3Array([b0, b1, t1, b0, t1, t0]))
		var n := Vector3(-(p0 + p1).x, 0.0, -(p0 + p1).z).normalized()
		for i in 6:
			normals.append(n)
	_mesh_node(verts, normals, "Range")


## A tall, thin spire: eight sides, narrowing to a point, a kilometre high.
func _spire(angle: float, dist: float) -> void:
	var height := _rng.randf_range(500.0, 1400.0)
	var radius := _rng.randf_range(35.0, 90.0)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var sides := 8
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var b0 := Vector3(cos(a0), 0.0, sin(a0)) * radius
		var b1 := Vector3(cos(a1), 0.0, sin(a1)) * radius
		var m0 := b0 * 0.5 + Vector3(0.0, height * 0.6, 0.0)
		var m1 := b1 * 0.5 + Vector3(0.0, height * 0.6, 0.0)
		var tip := Vector3(0.0, height, 0.0)
		var n := Vector3(cos((a0 + a1) * 0.5), 0.2, sin((a0 + a1) * 0.5)).normalized()
		verts.append_array(PackedVector3Array([b0, b1, m1, b0, m1, m0, m0, m1, tip]))
		for i in 9:
			normals.append(n)
	var mi := _mesh_node(verts, normals, "Spire")
	mi.position = Vector3(cos(angle), 0.0, sin(angle)) * dist
	mi.position.y = -30.0


## A huge ring standing on its edge far away, a gate of the natives.
func _ring(angle: float, dist: float) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 420.0
	torus.outer_radius = 500.0
	torus.rings = 48
	torus.ring_segments = 8
	var mi := MeshInstance3D.new()
	mi.name = "Ring"
	mi.mesh = torus
	var mat := _material.duplicate() as StandardMaterial3D
	mat.albedo_color = STRUCTURE_COLOR
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(cos(angle), 0.0, sin(angle)) * dist + Vector3(0.0, 380.0, 0.0)
	mi.rotation = Vector3(PI * 0.5, angle + PI * 0.5 + 0.35, 0.0)
	add_child(mi)


func _mesh_node(verts: PackedVector3Array, normals: PackedVector3Array, node_name: String) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = _material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4000.0
	add_child(mi)
	return mi
