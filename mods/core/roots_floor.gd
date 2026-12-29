extends RefCounted
## Client: what lies on the floor of the Great Roots, drawn only: cushions of moss and drifts of fallen leaves, a few old
## flagstones where the ship comes down and thin roots that surface round it. Nothing here is solid or higher than a
## step is felt.
##
## Placed from the plan with a generator of its own, so every client has the same.

const RootsPlan := preload("res://mods/core/roots_plan.gd")
const RootsLand := preload("res://mods/core/roots_land.gd")

## Side of the squares the patches are gathered into, one mesh each, metres.
const CELL := 48.0
const MOSS := 0.0
const LEAVES := 0.5
## The patches are not drawn past this, metres.
const SEEN := 90.0

var _layout: LevelGenerator.Layout
var _plan: Dictionary
var _cells: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _stone := SurfaceTool.new()


static func draw(root: Node3D, layout: LevelGenerator.Layout, plan: Dictionary) -> void:
	var floor_view: RefCounted = (load("res://mods/core/roots_floor.gd") as GDScript).new()
	floor_view.lay(root, layout, plan)


func lay(root: Node3D, layout: LevelGenerator.Layout, plan: Dictionary) -> void:
	_layout = layout
	_plan = plan
	_rng.seed = int(plan.seed) ^ 0x464C4F52
	_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	_landing()
	_clearings()
	_ways()
	_woods()
	_court(root)
	var material := ShaderMaterial.new()
	material.shader = load("res://mods/core/root_litter.gdshader")
	for key: Vector2i in _cells:
		var cell: Array = _cells[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = cell[0]
		arrays[Mesh.ARRAY_NORMAL] = cell[1]
		arrays[Mesh.ARRAY_TEX_UV] = cell[2]
		arrays[Mesh.ARRAY_COLOR] = cell[3]
		arrays[Mesh.ARRAY_INDEX] = cell[4]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = SEEN
		root.add_child(node)


## The flags as one mesh, dressed like what else the ancients built.
func _court(root: Node3D) -> void:
	var stone := StandardMaterial3D.new()
	stone.resource_name = "rock"
	stone.vertex_color_use_as_albedo = true
	_stone.set_material(stone)
	var holder := Node3D.new()
	var node := MeshInstance3D.new()
	node.mesh = _stone.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(node)
	root.add_child(holder)
	RelicMaterials.dress(holder)
	# Walked on for ages: less moss than on a boulder, and none of the ground's colour, which would swallow so low a thing.
	var worn := node.get_surface_override_material(0) as ShaderMaterial
	if worn:
		worn = worn.duplicate() as ShaderMaterial
		worn.set_shader_parameter("moss", 0.2)
		worn.set_shader_parameter("detail", 0.75)
		worn.set_shader_parameter("normal_strength", 0.6)
		worn.set_shader_parameter("tint", Color(1.04, 1.0, 0.92))
		worn.set_shader_parameter("ground_size", 0.0)
		node.set_surface_override_material(0, worn)


## The landing: an old court of the first expedition the moss has nearly taken, leaves drifted over it.
func _landing() -> void:
	# What is left of its flags: rings of wedges round a hub, many gone and the outer ones the most.
	var turn := _rng.randf() * TAU
	var hub := PackedVector2Array()
	for k in 10:
		hub.append(Vector2.from_angle(turn + TAU * k / 10.0) * 1.75)
	_slab(hub)
	for ring: Array in [[2.05, 4.3, 7, 0.08], [4.65, 7.0, 12, 0.24], [7.35, 9.4, 17, 0.56]]:
		var count: int = ring[2]
		for k in count:
			if _rng.randf() < float(ring[3]):
				continue
			var from := turn + TAU * k / count + float(ring[0]) * 0.31
			var to := from + TAU / count
			var inner := float(ring[0]) + _rng.randf_range(-0.14, 0.14)
			var outer := float(ring[1]) + _rng.randf_range(-0.34, 0.14)
			var gap := 0.14 / inner
			_slab(PackedVector2Array([Vector2.from_angle(from + gap) * inner,
				Vector2.from_angle(from + 0.14 / outer) * outer,
				Vector2.from_angle(to - 0.14 / outer) * outer + Vector2.from_angle(_rng.randf() * TAU) * 0.3,
				Vector2.from_angle(to - gap) * inner]))
	for n in 26:
		var on := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.0, 9.5)
		var small := _rng.randf_range(0.35, 1.0)
		_patch(on, small, small * _rng.randf_range(0.5, 1.0), _rng.randf() * TAU, MOSS)
	for n in 46:
		var at := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf_range(0.02, 1.0)) * 30.0
		var moss := _rng.randf() < 0.55
		var wide := _rng.randf_range(0.8, 2.6) if moss else _rng.randf_range(1.2, 3.4)
		_patch(at, wide, wide * _rng.randf_range(0.6, 1.0), _rng.randf() * TAU, MOSS if moss else LEAVES)


## In the clearings the leaves lie in wide drifts toward their edges.
func _clearings() -> void:
	var clearings: Array = _plan.clearings
	for c in range(1, clearings.size()):
		var middle: Vector2 = clearings[c][0]
		var radius := float(clearings[c][1])
		for n in int(radius * 1.3):
			var at := middle + Vector2.from_angle(_rng.randf() * TAU) * radius * _rng.randf_range(0.4, 1.25)
			var moss := _rng.randf() < 0.3
			var wide := _rng.randf_range(1.2, 3.2)
			_patch(at, wide, wide * _rng.randf_range(0.55, 1.0), _rng.randf() * TAU, MOSS if moss else LEAVES)


## Along the ways: moss at their sides, a few leaves across them.
func _ways() -> void:
	for lane: PackedVector2Array in _plan.lanes:
		for i in range(1, lane.size() - 1, 2):
			var side := (lane[i + 1] - lane[i - 1]).orthogonal().normalized()
			for s: float in [-1.0, 1.0]:
				if _rng.randf() < 0.45:
					continue
				var moss := _rng.randf() < 0.6
				var out := _rng.randf_range(3.6, 9.0) if moss else _rng.randf_range(0.0, 7.0)
				var wide := _rng.randf_range(1.0, 2.8)
				_patch(lane[i] + side * s * out, wide, wide * _rng.randf_range(0.5, 1.0), _rng.randf() * TAU,
					MOSS if moss else LEAVES)


## Under the groves the floor is deep in leaves; the dead grove's is bare but for the old ones.
func _woods() -> void:
	var groves: Array = _plan.groves.duplicate()
	groves.append(_plan.dead)
	for grove: Array in groves:
		var middle: Vector2 = grove[0]
		var radius := float(grove[1])
		for n in int(radius * 1.6):
			var at := middle + Vector2.from_angle(_rng.randf() * TAU) * radius * sqrt(_rng.randf()) * 1.1
			var moss: bool = _rng.randf() < 0.4 and grove != _plan.dead
			var wide := _rng.randf_range(1.4, 3.8)
			_patch(at, wide, wide * _rng.randf_range(0.55, 1.0), _rng.randf() * TAU, MOSS if moss else LEAVES)


## A flag with these corners (ring-wise, seen from above): a thick slab of the stone of the towers (RelicMaterials), its
## edges chipped and worn round. Some lie broken in two, some have sunk on one side; moss fills the joints.
func _slab(corners: PackedVector2Array) -> void:
	if corners.size() == 4 and _rng.randf() < 0.3:
		# Broken across, from one long side to the other.
		var near := corners[0].lerp(corners[1], _rng.randf_range(0.3, 0.7))
		var far := corners[3].lerp(corners[2], _rng.randf_range(0.3, 0.7))
		var apart := (corners[1] - corners[0]).normalized() * 0.07
		_flag(PackedVector2Array([corners[0], near - apart, far - apart, corners[3]]))
		_flag(PackedVector2Array([near + apart, corners[1], corners[2], far + apart]))
	else:
		_flag(corners)
	for k in corners.size():
		if _rng.randf() < 0.45:
			continue
		var a := corners[k]
		var b := corners[(k + 1) % corners.size()]
		_patch(a.lerp(b, _rng.randf_range(0.3, 0.7)), _rng.randf_range(0.3, 0.75), _rng.randf_range(0.18, 0.32),
			(b - a).angle(), MOSS)


func _flag(corners: PackedVector2Array) -> void:
	var middle := Vector2.ZERO
	for corner: Vector2 in corners:
		middle += corner / corners.size()
	if _layout.is_water(middle.x, middle.y, 0.1):
		return
	var tone := _rng.randf_range(0.58, 0.82)
	# The outline: every corner knocked off, every side nibbled.
	var rim := PackedVector2Array()
	var n := corners.size()
	for k in n:
		var a := corners[k]
		var b := corners[(k + 1) % n]
		var long := a.distance_to(b)
		var chip := minf(_rng.randf_range(0.08, 0.3) / maxf(long, 0.1), 0.3)
		for t: float in [chip, _rng.randf_range(0.34, 0.45), _rng.randf_range(0.55, 0.68), 1.0 - chip]:
			var p := a.lerp(b, t)
			rim.append(p + (middle - p).normalized() * _rng.randf_range(0.0, 0.11))
	# It lies as it settled: nearly flat, or with one side gone down into the earth.
	var sunk := _rng.randf() < 0.18
	var tilt := Vector2.from_angle(_rng.randf() * TAU) * (_rng.randf_range(0.04, 0.07) if sunk
		else _rng.randf_range(0.0, 0.014))
	var high := _layout.terrain_at(middle.x, middle.y) + (0.05 if sunk else _rng.randf_range(0.09, 0.15))
	var top := func(p: Vector2, drop: float) -> Vector3:
		return Vector3(p.x, maxf(high + tilt.dot(p - middle), _layout.terrain_at(p.x, p.y) - 0.04) - drop, p.y)
	var heart: Vector3 = top.call(middle, -0.008)
	var m := rim.size()
	for k in m:
		var a := rim[k]
		var b := rim[(k + 1) % m]
		var in_a := a.move_toward(middle, 0.13)
		var in_b := b.move_toward(middle, 0.13)
		var out := ((a + b) * 0.5 - middle).normalized()
		var edge_a: Vector3 = top.call(a, 0.05)
		var edge_b: Vector3 = top.call(b, 0.05)
		_quad(edge_a, edge_b, top.call(in_b, 0.0), top.call(in_a, 0.0), Vector3(out.x * 0.6, 1.0, out.y * 0.6).normalized(),
			tone * 0.9)
		_quad(top.call(in_a, 0.0), top.call(in_b, 0.0), heart, heart, Vector3.UP, tone)
		_quad(edge_a, edge_b, Vector3(b.x, _layout.terrain_at(b.x, b.y) - 0.08, b.y),
			Vector3(a.x, _layout.terrain_at(a.x, a.y) - 0.08, a.y), Vector3(out.x, 0.15, out.y).normalized(), tone * 0.55)


## A flat quad of the flags, wound to be seen from where `normal` points.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, shade: float) -> void:
	for tri: Array in [[a, b, c], [a, c, d]]:
		var cross: Vector3 = ((tri[1] as Vector3) - tri[0]).cross((tri[2] as Vector3) - tri[0])
		if cross.length_squared() < 0.000001:
			continue
		if cross.dot(normal) > 0.0:
			tri = [tri[0], tri[2], tri[1]]
		for p: Vector3 in tri:
			_stone.set_normal(normal)
			_stone.set_color(Color(shade, shade, shade))
			_stone.add_vertex(p)


func _cell(at: Vector2) -> Array:
	var key := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
	if not _cells.has(key):
		_cells[key] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedColorArray(),
			PackedInt32Array()]
	return _cells[key]


## A patch `wide` by `deep` (half sides) turned by `turn`, draped on the ground; nothing where the ground is under water,
## on a giant or in a scene, or too broken to lie on.
func _patch(at: Vector2, wide: float, deep: float, turn: float, kind: float) -> void:
	if maxf(absf(at.x), absf(at.y)) > _layout.map_half() + 20.0 or _layout.is_water(at.x, at.y, 0.1):
		return
	for f: Dictionary in _plan.features:
		if f.kind != "land" and RootsLand.to_rect(at, f) < maxf(wide, deep):
			return
	var here := _layout.terrain_at(at.x, at.y)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p := at + Vector2(corner.x * wide, corner.y * deep).rotated(turn)
		if absf(_layout.terrain_at(p.x, p.y) - here) > 0.5 + maxf(wide, deep) * 0.55:
			return
	var cell := _cell(at)
	var verts: PackedVector3Array = cell[0]
	var normals: PackedVector3Array = cell[1]
	var uvs: PackedVector2Array = cell[2]
	var colors: PackedColorArray = cell[3]
	var indices: PackedInt32Array = cell[4]
	var base := verts.size()
	var across := clampi(ceili(wide * 2.0 / 0.9), 2, 9)
	var along := clampi(ceili(deep * 2.0 / 0.9), 2, 9)
	var tone := _rng.randf()
	# Each a hair above the last, so two that overlap do not flicker.
	var lift := 0.035 + float(_rng.randi() % 8) * 0.004
	for j in along + 1:
		for i in across + 1:
			var uv := Vector2(float(i) / across, float(j) / along)
			var p := at + Vector2((uv.x * 2.0 - 1.0) * wide, (uv.y * 2.0 - 1.0) * deep).rotated(turn)
			verts.append(Vector3(p.x, _layout.terrain_at(p.x, p.y) + lift, p.y))
			normals.append(Vector3(_layout.terrain_at(p.x - 0.5, p.y) - _layout.terrain_at(p.x + 0.5, p.y), 1.0,
				_layout.terrain_at(p.x, p.y - 0.5) - _layout.terrain_at(p.x, p.y + 0.5)).normalized())
			uvs.append(uv)
			colors.append(Color(kind, tone, 0.0))
	for j in along:
		for i in across:
			var a := base + j * (across + 1) + i
			var b := a + across + 1
			indices.append_array([a, a + 1, b + 1, a, b + 1, b])
	cell[0] = verts
	cell[1] = normals
	cell[2] = uvs
	cell[3] = colors
	cell[4] = indices
