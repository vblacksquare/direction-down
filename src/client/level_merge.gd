class_name LevelMerge
## Client: puts what many pieces are drawn with into one mesh per material and square of ground, so that a level of
## hundreds of small pieces costs hundreds of draw calls and not thousands (PlanetDef.merge_pieces). What is seen does
## not change: the same vertices, moved to where their piece stood. Each keeps the place of its piece in CUSTOM0.xyz,
## for a shader that would have read it from MODEL_MATRIX[3]. UVs are kept where a model has them (the textured wood
## and leaves of the tree kit).

## The side of a square of ground, metres: smaller culls better, larger draws less.
const CELL := 80.0
## A mesh whose node name ends with this is of small things: joined in smaller squares of their own, without a
## shadow, and not drawn further than NEAR_SEEN metres from the camera. Nothing of it nearer than that is ever hidden.
const NEAR_SUFFIX := "_near_decor"
const NEAR_CELL := 20.0
const NEAR_SEEN := 35.0
## Metres over which small things fade out beyond that.
const NEAR_FADE := 5.0


## Merges the meshes of `roots` (children of `level` that nothing moves afterwards) and frees them; whatever else a
## root holds stays. `rest` is awaited between squares when the level is built over several frames.
static func merge(level: Node3D, roots: Array[Node3D], rest: Callable = Callable()) -> void:
	# [square, material] -> [[source, the transform of it, the place of its piece], ...]
	var groups: Dictionary = {}
	var sources: Dictionary = {}
	var spent: Array[MeshInstance3D] = []
	# What two materials are alike in -> the one of them that stands for both.
	var drawn: Dictionary = {}
	for root: Node3D in roots:
		var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			meshes.append(root)
		for node: Node in meshes:
			var mi := node as MeshInstance3D
			if mi.mesh == null or not mi.visible or mi.skin != null:
				continue
			var place := mi.transform
			var up := mi.get_parent() as Node3D
			while mi != root and up != null and up != level:
				place = up.transform * place
				up = up.get_parent() as Node3D
			var near := String(mi.name).ends_with(NEAR_SUFFIX)
			var cell := (root.position / (NEAR_CELL if near else CELL)).floor()
			var square := Vector2i(int(cell.x), int(cell.z))
			for i in mi.mesh.get_surface_count():
				var material := mi.get_active_material(i)
				if not drawn.has(_same_as(material)):
					drawn[_same_as(material)] = material
				var key := [square, _same_as(material), near]
				if not groups.has(key):
					groups[key] = []
				var from := [mi.mesh, i]
				if not sources.has(from):
					sources[from] = _unindexed(mi.mesh, i)
				groups[key].append([sources[from], place, root.position])
			spent.append(mi)
		if rest.is_valid():  # the loading screen goes on while the models are read
			await rest.call()
	for key: Array in groups:
		var made := _joined(groups[key], drawn[key[1]])
		if key[2]:
			_near_only(made)
		level.add_child(made)
		if rest.is_valid():
			await rest.call()
	for mi: MeshInstance3D in spent:
		mi.free()
	for root: Node3D in roots:
		if is_instance_valid(root) and root.get_child_count() == 0:
			root.free()


## The range of a mesh is measured to the middle of its box: its own radius is added, so that what is near stays.
static func _near_only(mi: MeshInstance3D) -> void:
	mi.visibility_range_end = NEAR_SEEN + mi.mesh.get_aabb().size.length() * 0.5
	mi.visibility_range_end_margin = NEAR_FADE
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Every model brings its own copy of a plain material of the same name: those are one.
static func _same_as(material: Material) -> Variant:
	var plain := material as BaseMaterial3D
	if plain == null or plain.resource_name == "":
		return material
	return [plain.resource_name, plain.albedo_color, plain.albedo_texture, plain.emission_enabled, plain.emission,
		plain.transparency, plain.cull_mode]


## One surface without its index, so that many can be joined by appending: [vertices, normals, colours, UVs (empty if
## it has none)].
static func _unindexed(mesh: Mesh, surface: int) -> Array:
	Perf.read_back("level merge")
	var arrays := mesh.surface_get_arrays(surface)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	if arrays[Mesh.ARRAY_COLOR] != null:
		colors = arrays[Mesh.ARRAY_COLOR]
	else:
		colors.resize(vertices.size())
		colors.fill(Color.WHITE)
	var uvs := PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV] != null:
		uvs = arrays[Mesh.ARRAY_TEX_UV]
	if arrays[Mesh.ARRAY_INDEX] == null:
		return [vertices, normals, colors, uvs]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	v.resize(index.size())
	n.resize(index.size())
	c.resize(index.size())
	for k in index.size():
		var i := index[k]
		v[k] = vertices[i]
		n[k] = normals[i]
		c[k] = colors[i]
	var t := PackedVector2Array()
	if not uvs.is_empty():
		t.resize(index.size())
		for k in index.size():
			t[k] = uvs[index[k]]
	return [v, n, c, t]


static func _joined(parts: Array, material: Material) -> MeshInstance3D:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var places := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var textured := parts.any(func(part: Array) -> bool: return not (part[0][3] as PackedVector2Array).is_empty())
	for part: Array in parts:
		var source: Array = part[0]
		var place: Transform3D = part[1]
		vertices.append_array(place * (source[0] as PackedVector3Array))
		normals.append_array(Transform3D(place.basis, Vector3.ZERO) * (source[1] as PackedVector3Array))
		colors.append_array(source[2])
		if textured:
			var mine_uv: PackedVector2Array = source[3]
			if mine_uv.is_empty():
				mine_uv.resize((source[0] as PackedVector3Array).size())
			uvs.append_array(mine_uv)
		# The piece's place, once per vertex: doubled up to the length instead of a loop over every vertex.
		var at: Vector3 = part[2]
		var size: int = (source[0] as PackedVector3Array).size() * 3
		var mine := PackedFloat32Array([at.x, at.y, at.z])
		while mine.size() < size:
			mine.append_array(mine)
		mine.resize(size)
		places.append_array(mine)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = places
	if textured:
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, material)
	var out := MeshInstance3D.new()
	out.name = "Merged"
	out.mesh = mesh
	return out
