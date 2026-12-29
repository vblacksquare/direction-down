class_name LevelDrape
## Client: lays the model of a loose piece (LevelPieceDef.TAG_DRAPE: grass, gravel, worn flags, nothing solid) over the
## ground it stands on. A rigid cluster metres across is half under an uneven floor and half over it.


## Moves every vertex under `root` (a child of the level, placed and turned) up or down by how far the land under it is
## from the root's own height, so that what stood `h` over the floor of the model stands `h` over the ground.
static func drape(root: Node3D, layout: LevelGenerator.Layout) -> void:
	# The height field read here, not by Layout.terrain_at: hundreds of thousands of vertices, and a call each costs
	# as much again as the reading.
	var land := layout.terrain
	var n := layout.samples()
	var half := layout.outer_half()
	var last := float(n - 1)
	var base := root.position.y
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var place := mi.transform
		var up := mi.get_parent() as Node3D
		while up != null:
			place = up.transform * place
			if up == root:
				break
			up = up.get_parent() as Node3D
		var back := place.affine_inverse()
		var laid := ArrayMesh.new()
		for i in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for k in verts.size():
				var at := place * verts[k]
				var gx := clampf(at.x + half, 0.0, last - 0.001)
				var gz := clampf(at.z + half, 0.0, last - 0.001)
				var i0 := int(gx)
				var j0 := int(gz)
				var c := j0 * n + i0
				var u := gx - i0
				var v := gz - j0
				# LevelGenerator.triangle_height.
				var under := land[c] + (land[c + 1] - land[c]) * u + (land[c + n + 1] - land[c + 1]) * v if u >= v \
					else land[c] + (land[c + n + 1] - land[c + n]) * u + (land[c + n] - land[c]) * v
				at.y += under - base
				verts[k] = back * at
			arrays[Mesh.ARRAY_VERTEX] = verts
			laid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			laid.surface_set_material(i, mi.mesh.surface_get_material(i))
		mi.mesh = laid
