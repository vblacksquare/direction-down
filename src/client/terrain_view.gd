class_name TerrainView
extends Node3D
## Client: draws the terrain of a level and its water. The terrain is one mesh per CHUNK metres square, cut
## from the same height field as the collision (the same diagonal), and coloured per vertex from several
## noise layers at different, unrelated scales (grass tones, lush meadow, dry patches), rock on steep
## slopes, mud and sand at the water, scorch in craters. Nothing in the colouring knows the 10 m block grid.
## Colours and meshes are computed on the worker threads (pure functions of the layout).

const CHUNK := 20
## Width of the sand beach round the water, metres.
const SHORE := 2.5

const GRASS_DARK := Color(0.2, 0.26, 0.15)
const GRASS_MID := Color(0.31, 0.38, 0.2)
const GRASS_LIGHT := Color(0.43, 0.48, 0.27)
const MEADOW := Color(0.45, 0.5, 0.29)
const DRY := Color(0.55, 0.52, 0.33)
const ROCK := Color(0.47, 0.48, 0.51)
const ROCK_DARK := Color(0.3, 0.31, 0.35)
const MUD := Color(0.17, 0.14, 0.115)
const SAND := Color(0.5, 0.48, 0.4)
const SCORCH := Color(0.07, 0.065, 0.065)
const ASH := Color(0.2, 0.17, 0.15)

const SEED_TONE := 1103
const SEED_FINE := 2207
const SEED_MEADOW := 3301
const SEED_DRY := 4409
const SEED_PATCH := 5501

## Colour of every terrain sample, and how thickly grass may grow there (0..1; nothing on rock, in water,
## in craters, on the target site and under props). The scatter reads these.
var colors := PackedColorArray()
var grass := PackedFloat32Array()
## Scorch of every sample (0..1) from the craters, and how close it is to wet ground (1 in the water, down to 0
## SHORE metres away): mud and sand.
var scorch := PackedFloat32Array()
var shore := PackedFloat32Array()

var _layout: LevelGenerator.Layout
var _n := 0
var _rows: Array = []
## Smooth surface normal of every sample (soft lighting instead of one flat tone per triangle).
var _normals := PackedVector3Array()
var _chunks: Array = []
var _chunks_per_side := 0
static var _terrain_material: StandardMaterial3D
static var _water_material: ShaderMaterial


func build(layout: LevelGenerator.Layout) -> void:
	_layout = layout
	_n = layout.samples()
	_scorch_from_craters()
	_shore_from_water()
	_rows.resize(_n)
	_run_parallel(_colour_row, _n)
	colors.clear()
	grass.clear()
	_normals.clear()
	for row: Array in _rows:
		colors.append_array(row[0])
		grass.append_array(row[1])
		_normals.append_array(row[2])
	_rows.clear()
	_clear_under_props()
	_chunks_per_side = ceili(float(_n - 1) / CHUNK)
	_chunks.resize(_chunks_per_side * _chunks_per_side)
	_run_parallel(_build_chunk_arrays, _chunks.size())
	for idx in _chunks.size():
		_add_chunk(idx)
	_chunks.clear()
	_add_water()


## Runs `fn(index)` for index in 0 until count on the worker threads, and waits for all of it.
func _run_parallel(fn: Callable, count: int) -> void:
	var id := WorkerThreadPool.add_group_task(fn, count, -1, true, "level terrain")
	WorkerThreadPool.wait_for_group_task_completion(id)


# --- Colour ----------------------------------------------------------------------------

func _scorch_from_craters() -> void:
	scorch.resize(_n * _n)
	scorch.fill(0.0)
	var half := _layout.outer_half()
	for c in _layout.craters:
		var reach := c.z * 1.6
		var i0 := maxi(floori(c.x - reach + half), 0)
		var i1 := mini(ceili(c.x + reach + half), _n - 1)
		var j0 := maxi(floori(c.y - reach + half), 0)
		var j1 := mini(ceili(c.y + reach + half), _n - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var t := Vector2(-half + i - c.x, -half + j - c.y).length() / c.z
				var s := 0.85 * (1.0 - LevelNoise.smooth(0.55, 1.2, t))
				s = maxf(s, 0.25 * (1.0 - LevelNoise.smooth(1.0, 1.6, t)))
				var k := j * _n + i
				scorch[k] = maxf(scorch[k], s)


## Wet samples (water over the ground) and the sand round them.
func _shore_from_water() -> void:
	shore.resize(_n * _n)
	shore.fill(0.0)
	var reach := ceili(SHORE)
	for j in _n:
		for i in _n:
			var k := j * _n + i
			var w := _layout.water[k]
			if w <= LevelGenerator.WATER_NONE or _layout.terrain[k] >= w:
				continue
			for dj in range(maxi(j - reach, 0) - j, mini(j + reach, _n - 1) - j + 1):
				for di in range(maxi(i - reach, 0) - i, mini(i + reach, _n - 1) - i + 1):
					var q := 1.0 - sqrt(float(di * di + dj * dj)) / SHORE
					var o := (j + dj) * _n + i + di
					if q > shore[o]:
						shore[o] = q


## One row of samples: their colours and grass density. Runs on a worker thread.
func _colour_row(j: int) -> void:
	var n := _n
	var half := _layout.outer_half()
	var t := _layout.terrain
	var water := _layout.water
	var out_c := PackedColorArray()
	out_c.resize(n)
	var out_g := PackedFloat32Array()
	out_g.resize(n)
	var out_n := PackedVector3Array()
	out_n.resize(n)
	var z := -half + j
	var target := _layout.target_rect
	for i in n:
		var x := -half + i
		var k := j * n + i
		var h := t[k]
		var gx := (t[j * n + mini(i + 1, n - 1)] - t[j * n + maxi(i - 1, 0)]) * 0.5
		var gz := (t[mini(j + 1, n - 1) * n + i] - t[maxi(j - 1, 0) * n + i]) * 0.5
		var ny := 1.0 / sqrt(1.0 + gx * gx + gz * gz)
		var tone := LevelNoise.fbm(x, z, 34.0, 3, SEED_TONE)
		var fine := LevelNoise.value(x * 0.37 + 11.0, z * 0.37 - 5.0, SEED_FINE)
		var meadow := LevelNoise.fbm(x, z, 61.0, 2, SEED_MEADOW)
		var dry := LevelNoise.fbm(x + 300.0, z - 200.0, 47.0, 2, SEED_DRY)
		var c := GRASS_DARK.lerp(GRASS_MID, LevelNoise.smooth(0.3, 0.55, tone)).lerp(GRASS_LIGHT, LevelNoise.smooth(0.55, 0.75, tone))
		c = c.lerp(MEADOW, LevelNoise.smooth(0.55, 0.75, meadow) * 0.8)
		c = c.lerp(DRY, LevelNoise.smooth(0.62, 0.8, dry) * 0.55)
		var shade := 0.9 + fine * 0.2
		c = Color(c.r * shade, c.g * shade, c.b * shade)
		var rock := 1.0 - LevelNoise.smooth(0.66, 0.84, ny)
		c = c.lerp(ROCK.lerp(ROCK_DARK, fine), rock)
		var density := 0.1 + 0.9 * LevelNoise.smooth(0.5, 0.72, meadow)
		density *= 0.55 + 0.45 * LevelNoise.smooth(0.25, 0.6, tone)
		density *= 1.0 - LevelNoise.smooth(0.78, 0.9, 1.0 - ny) * 0.0
		density *= LevelNoise.smooth(0.8, 0.92, ny)
		# The ground under thick grass is darker, so the tufts do not stand on bright bare earth.
		var dark := 1.0 - 0.3 * density
		c = Color(c.r * dark, c.g * dark, c.b * dark)
		var sh := shore[k]
		if sh > 0.0:
			var w := water[k]
			var under := w > LevelGenerator.WATER_NONE and h < w
			var bed := MUD.lerp(SAND, LevelNoise.smooth(-0.9, 0.0, h - w + (fine - 0.5) * 0.3)) if under else SAND
			c = c.lerp(bed, LevelNoise.smooth(0.0, 0.45, sh))
			density *= 1.0 - LevelNoise.smooth(0.05, 0.6, sh)
		var s := scorch[k]
		if s > 0.0:
			c = c.lerp(SCORCH.lerp(ASH, fine), minf(s * 1.2, 1.0))
			density *= 1.0 - LevelNoise.smooth(0.05, 0.4, s)
		if target.size != Vector2.ZERO and target.has_point(Vector2(x, z)):
			density = 0.0
		out_c[i] = c
		out_g[i] = clampf(density, 0.0, 1.0)
		out_n[i] = Vector3(-gx, 1.0, -gz).normalized()
	_rows[j] = [out_c, out_g, out_n]


## Props are solid: no grass inside their footprint.
func _clear_under_props() -> void:
	var half := _layout.outer_half()
	for b: Array in _layout.boxes:
		var i0 := maxi(floori(b[0] - b[3] * 0.5 - 0.6 + half), 0)
		var i1 := mini(ceili(b[0] + b[3] * 0.5 + 0.6 + half), _n - 1)
		var j0 := maxi(floori(b[2] - b[5] * 0.5 - 0.6 + half), 0)
		var j1 := mini(ceili(b[2] + b[5] * 0.5 + 0.6 + half), _n - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				grass[j * _n + i] = 0.0


# --- Meshes ----------------------------------------------------------------------------

## The arrays of one chunk of terrain: a triangle for each half of every metre square, faceted. Worker thread.
func _build_chunk_arrays(idx: int) -> void:
	var n := _n
	var gx0 := (idx % _chunks_per_side) * CHUNK
	var gz0 := (idx / _chunks_per_side) * CHUNK
	var w := mini(CHUNK, n - 1 - gx0)
	var d := mini(CHUNK, n - 1 - gz0)
	var t := _layout.terrain
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(w * d * 6)
	normals.resize(w * d * 6)
	cols.resize(w * d * 6)
	var f := 0
	for j in d:
		for i in w:
			var k := (gz0 + j) * n + gx0 + i
			var a := Vector3(i, t[k], j)
			var b := Vector3(i + 1, t[k + 1], j)
			var c := Vector3(i, t[k + n], j + 1)
			var e := Vector3(i + 1, t[k + n + 1], j + 1)
			var ca := colors[k]
			var cb := colors[k + 1]
			var cc := colors[k + n]
			var ce := colors[k + n + 1]
			var n1 := (e - a).cross(b - a).normalized()
			var n2 := (c - a).cross(e - a).normalized()
			var na := _normals[k]
			var nb := _normals[k + 1]
			var nc := _normals[k + n]
			var ne := _normals[k + n + 1]
			var rock := ROCK.lerp(ROCK_DARK, LevelNoise.hash2(gx0 + i, gz0 + j, 7))
			var r1 := 1.0 - LevelNoise.smooth(0.62, 0.8, n1.y)
			var r2 := 1.0 - LevelNoise.smooth(0.62, 0.8, n2.y)
			verts[f] = a
			verts[f + 1] = b
			verts[f + 2] = e
			verts[f + 3] = a
			verts[f + 4] = e
			verts[f + 5] = c
			normals[f] = na
			normals[f + 1] = nb
			normals[f + 2] = ne
			normals[f + 3] = na
			normals[f + 4] = ne
			normals[f + 5] = nc
			cols[f] = ca.lerp(rock, r1)
			cols[f + 1] = cb.lerp(rock, r1)
			cols[f + 2] = ce.lerp(rock, r1)
			cols[f + 3] = ca.lerp(rock, r2)
			cols[f + 4] = ce.lerp(rock, r2)
			cols[f + 5] = cc.lerp(rock, r2)
			f += 6
	_chunks[idx] = [verts, normals, cols]


func _add_chunk(idx: int) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var data: Array = _chunks[idx]
	arrays[Mesh.ARRAY_VERTEX] = data[0]
	arrays[Mesh.ARRAY_NORMAL] = data[1]
	arrays[Mesh.ARRAY_COLOR] = data[2]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _terrain_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half := _layout.outer_half()
	mi.position = Vector3(-half + (idx % _chunks_per_side) * CHUNK, 0.0, -half + (idx / _chunks_per_side) * CHUNK)
	add_child(mi)


## The water: every metre square that has water on all four corners and ground below the surface on at least
## one, flat at the surface height of its corners.
func _add_water() -> void:
	var n := _n
	var half := _layout.outer_half()
	var w := _layout.water
	var t := _layout.terrain
	var verts := PackedVector3Array()
	var none := LevelGenerator.WATER_NONE
	for j in n - 1:
		for i in n - 1:
			var k := j * n + i
			var wa := w[k]
			var wb := w[k + 1]
			var wc := w[k + n]
			var we := w[k + n + 1]
			if wa <= none or wb <= none or wc <= none or we <= none:
				continue
			if t[k] >= wa and t[k + 1] >= wb and t[k + n] >= wc and t[k + n + 1] >= we:
				continue
			var x := -half + i
			var z := -half + j
			verts.append_array(PackedVector3Array([Vector3(x, wa, z), Vector3(x + 1, wb, z), Vector3(x + 1, we, z + 1),
				Vector3(x, wa, z), Vector3(x + 1, we, z + 1), Vector3(x, wc, z + 1)]))
	if verts.is_empty():
		return
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = mesh
	mi.material_override = _water_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Plain lit vertex colours, like the models' own materials (the terrain is not cel shaded).
static func _terrain_mat() -> StandardMaterial3D:
	if _terrain_material == null:
		_terrain_material = StandardMaterial3D.new()
		_terrain_material.vertex_color_use_as_albedo = true
		_terrain_material.vertex_color_is_srgb = true
		_terrain_material.roughness = 1.0
		_terrain_material.metallic_specular = 0.0
	return _terrain_material


## One water material for the whole level (see water.gdshader).
static func _water_mat() -> ShaderMaterial:
	if _water_material == null:
		_water_material = ShaderMaterial.new()
		_water_material.shader = preload("res://src/client/water.gdshader")
	return _water_material
