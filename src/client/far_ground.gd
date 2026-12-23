class_name FarGround
extends MeshInstance3D
## Client: the land beyond the edge of the generated world, out to the horizon, so that nothing far away stands over a
## void. One mesh of square rings: the innermost follow the edge of the terrain (and dip under it, which hides the
## joint), the rest rise into low hills, always at or above y = 0, where the vista models have their feet.

## Metres past the edge of the terrain.
const RINGS: Array[float] = [-6.0, 0.0, 12.0, 30.0, 60.0, 100.0, 160.0, 250.0, 380.0, 560.0, 820.0, 1200.0, 1800.0, 2700.0, 4000.0, 5600.0]
## Metres between the corners along the innermost ring.
const STEP := 10.0
const HILL_LOW := 5.0
const HILL_HIGH := 26.0
const SEED := 7717
## The bed of the open sea, on the side of the world where the layout has one.
const SEA_BED := -2.4


func build(layout: LevelGenerator.Layout) -> void:
	name = "FarGround"
	var half := layout.outer_half()
	var per_side := roundi(half * 2.0 / STEP)
	var count := per_side * 4
	var verts := PackedVector3Array()
	for d in RINGS:
		for k in count:
			var side := k / per_side
			var t := -1.0 + 2.0 * float(k % per_side) / per_side
			var p := [Vector2(t, -1.0), Vector2(1.0, t), Vector2(-t, 1.0), Vector2(-1.0, -t)][side] as Vector2
			var at := p * (half + d)
			var rim := (p * half).clampf(-half, half)
			var edge := layout.terrain_at(rim.x, rim.y)
			var y := edge - 0.03
			if d < 0.0:
				var inner := p * (half + d)
				y = minf(edge, layout.terrain_at(inner.x, inner.y)) - 2.5
			elif d > 0.0:
				var hills := LevelNoise.fbm(at.x, at.y, lerpf(140.0, 900.0, LevelNoise.smooth(50.0, 2000.0, d)), 2, SEED)
				var high := lerpf(HILL_LOW, HILL_HIGH, LevelNoise.smooth(80.0, 1500.0, d))
				var land := hills * high
				if layout.sea != Vector2.ZERO:
					land = lerpf(land, SEA_BED, LevelNoise.smooth(-0.15, 0.45, at.normalized().dot(layout.sea)))
				y = lerpf(edge, land, LevelNoise.smooth(0.0, 110.0, d))
			verts.append(Vector3(at.x, y, at.y))
	var index := PackedInt32Array()
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for r in RINGS.size() - 1:
		for k in count:
			var a := r * count + k
			var b := r * count + (k + 1) % count
			for tri: Array in [[a, a + count, b + count], [a, b + count, b]]:
				var n := (verts[tri[2]] - verts[tri[0]]).cross(verts[tri[1]] - verts[tri[0]])
				if n.y < 0.0:
					tri = [tri[0], tri[2], tri[1]]
					n = -n
				for v: int in tri:
					index.append(v)
					normals[v] += n.normalized()
	for v in normals.size():
		normals[v] = normals[v].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var land := ArrayMesh.new()
	land.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = land
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/client/far_ground.gdshader")
	GroundColors.apply(m)
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
