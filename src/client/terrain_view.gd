class_name TerrainView
extends Node3D
## Client: draws the terrain of a level and its water. The terrain is one mesh per CHUNK metres square, cut
## from the same height field as the collision (the same diagonal; vertices shared, normals smooth), and
## coloured from several noise layers at different, unrelated scales (grass tones, lush meadow, dry patches),
## rock on steep slopes, mud and sand at the water, scorch in craters. Nothing in the colouring knows the 10 m
## block grid. With the mods' tileable textures (LevelTextures) the terrain shader blends them by a splat map
## made of those same layers (terrain.gdshader); without them the vertex colours are the whole look.
## Colours, weights and meshes are computed on the worker threads (pure functions of the layout).

const CHUNK := 40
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
const SEED_RELIC := 6607

## The ancients paved the ground round their structures and joined them by causeways; what is left of it shows
## through the soil. Causeways join structures up to this far apart, and are this wide (half, metres).
const ROAD_REACH := 150.0
const ROAD_HALF := 4.0
## The ground is worn this far (metres) round the foot of a prop.
const FOOT_REACH := 2.2
## The render layer (besides the first) of the terrain alone, for decals that must not mark what stands on it.
const DECAL_LAYER := 1 << 11

## Colour of every terrain sample, and how thickly grass may grow there (0..1; nothing on rock, in water,
## in craters, on the target site and under props). The scatter reads these.
var colors := PackedColorArray()
var grass := PackedFloat32Array()
## Scorch of every sample (0..1) from the craters, and how close it is to wet ground (1 in the water, down to 0
## SHORE metres away): mud and sand.
var scorch := PackedFloat32Array()
var shore := PackedFloat32Array()
## How much of the old paving is left at every sample (0..1), before noise breaks it up.
var paving := PackedFloat32Array()

## Splat map of the terrain textures, one pixel per sample: (grass, moss, straw, mud) and (sand, ash,
## relic), 8 bit.
var splat_a := PackedByteArray()
var splat_b := PackedByteArray()
## Flow of the water per sample (x, z), a unit vector along a river towards its mouth, zero on still water.
var flow := PackedVector2Array()

var _layout: LevelGenerator.Layout
var _textured := false
var _n := 0
## See _feet.
var foot := PackedFloat32Array()
var _rows: Array = []
## See build(), and the group task running now (-1: none).
var _rest := Callable()
var _group := -1
## Smooth surface normal of every sample (soft lighting instead of one flat tone per triangle).
var _normals := PackedVector3Array()
var _chunks: Array = []
var _water: Array = []
var _chunks_per_side := 0
var _terrain_material: Material
var _water_material: Material


## `sites`: where structures of the ancients stand, Vector3(x, z, radius in metres). `rest`, if given, is awaited
## between pieces of the work and may let frames be drawn (Level.build): then this has to be awaited too.
func build(layout: LevelGenerator.Layout, sites: Array[Vector3] = [], rest: Callable = Callable()) -> void:
	_layout = layout
	_rest = rest
	_n = layout.samples()
	Perf.step("terrain: textures into arrays")
	_textured = not LevelTextures.terrain().is_empty()
	# The four ground passes read the layout and each writes an array of its own: they run side by side.
	var passes: Array[Callable] = [_scorch_from_craters, _shore_from_water, _pave.bind(sites), _feet]
	await _run_parallel(func(i: int) -> void: passes[i].call(), passes.size())
	_rows.resize(_n)
	await _run_parallel(_colour_row, _n)
	Perf.step("terrain: gather rows")
	colors.clear()
	grass.clear()
	_normals.clear()
	splat_a.clear()
	splat_b.clear()
	for row: Array in _rows:
		colors.append_array(row[0])
		grass.append_array(row[1])
		_normals.append_array(row[2])
		splat_a.append_array(row[3])
		splat_b.append_array(row[4])
		await _take_rest()
	_rows.clear()
	Perf.step("terrain: clear under props")
	_clear_under_props()
	_chunks_per_side = ceili(float(_n - 1) / CHUNK)
	_chunks.resize(_chunks_per_side * _chunks_per_side)
	await _run_parallel(_build_chunk_arrays, _chunks.size())
	Perf.step("terrain: chunk meshes")
	for idx in _chunks.size():
		_add_chunk(idx)
		await _take_rest()
	_chunks.clear()
	await _run_parallel(_water_arrays, 1)
	Perf.step("terrain: water mesh")
	_add_water()


## Samples on a side (for tests).
func get_n() -> int:
	return _n


## Runs `fn(index)` for index in 0 until count on the worker threads, and waits for all of it.
func _run_parallel(fn: Callable, count: int) -> void:
	# Over many frames: two cores stay free, or the frames of the loading screen wait for one.
	var threads := maxi(1, OS.get_processor_count() - 2) if _rest.is_valid() else -1
	_group = WorkerThreadPool.add_group_task(fn, count, threads, true, "level terrain")
	while _rest.is_valid() and not WorkerThreadPool.is_group_task_completed(_group):
		Perf.step()
		await get_tree().process_frame
	_finish_group()


func _finish_group() -> void:
	if _group >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1


## Left while it was being built: the threads work on this node.
func _exit_tree() -> void:
	_finish_group()


func _take_rest() -> void:
	if _rest.is_valid():
		await _rest.call()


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


## The paving round every site and the causeway from it to the nearest site not joined to it yet.
func _pave(sites: Array[Vector3]) -> void:
	paving.resize(_n * _n)
	paving.fill(0.0)
	for k in sites.size():
		var s := sites[k]
		_pave_disc(s.x, s.y, s.z + 9.0, 1.0)
		var best := -1
		var dist := ROAD_REACH
		for o in k:
			var d := Vector2(s.x - sites[o].x, s.y - sites[o].y).length()
			if d < dist:
				dist = d
				best = o
		if best < 0:
			continue
		var from := Vector2(s.x, s.y)
		var to := Vector2(sites[best].x, sites[best].y)
		var side := (to - from).orthogonal().normalized()
		var steps := ceili(dist / 2.0)
		for i in steps + 1:
			var t := float(i) / steps
			var bend := sin(t * PI) * dist * 0.12 * (1.0 if (k % 2) == 0 else -1.0)
			var p := from.lerp(to, t) + side * bend
			_pave_disc(p.x, p.y, ROAD_HALF, 0.8)


## How near the foot of a prop every sample is: 1 against its wall, 0 from FOOT_REACH metres off.
func _feet() -> void:
	foot.resize(_n * _n)
	foot.fill(0.0)
	var half := _layout.outer_half()
	for b: Array in _layout.boxes:
		var ground := _layout.terrain_at(clampf(b[0], -half, half), clampf(b[2], -half, half))
		if float(b[1]) - float(b[4]) * 0.5 > ground + 0.4:
			continue
		var hx: float = b[3] * 0.5
		var hz: float = b[5] * 0.5
		for j in range(maxi(floori(b[2] - hz - FOOT_REACH + half), 0), mini(ceili(b[2] + hz + FOOT_REACH + half), _n - 1) + 1):
			for i in range(maxi(floori(b[0] - hx - FOOT_REACH + half), 0), mini(ceili(b[0] + hx + FOOT_REACH + half), _n - 1) + 1):
				var out := Vector2(maxf(absf(-half + i - b[0]) - hx, 0.0), maxf(absf(-half + j - b[2]) - hz, 0.0)).length()
				var k := j * _n + i
				foot[k] = maxf(foot[k], 1.0 - LevelNoise.smooth(0.3, FOOT_REACH, out))


func _pave_disc(x: float, z: float, radius: float, strength: float) -> void:
	var half := _layout.outer_half()
	for j in range(maxi(floori(z - radius + half), 0), mini(ceili(z + radius + half), _n - 1) + 1):
		for i in range(maxi(floori(x - radius + half), 0), mini(ceili(x + radius + half), _n - 1) + 1):
			var d := Vector2(-half + i - x, -half + j - z).length() / radius
			var k := j * _n + i
			paving[k] = maxf(paving[k], strength * (1.0 - LevelNoise.smooth(0.45, 1.0, d)))


## One row of samples: their colours, grass density, normals and texture weights. Runs on a worker thread.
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
	var out_a := PackedByteArray()
	out_a.resize(n * 4)
	var out_b := PackedByteArray()
	out_b.resize(n * 4)
	var z := -half + j
	var target := _layout.target_rect
	for i in n:
		var x := -half + i
		var k := j * n + i
		var h := t[k]
		var h_w := t[j * n + maxi(i - 1, 0)]
		var h_e := t[j * n + mini(i + 1, n - 1)]
		var h_n := t[maxi(j - 1, 0) * n + i]
		var h_s := t[mini(j + 1, n - 1) * n + i]
		var gx := (h_e - h_w) * 0.5
		var gz := (h_s - h_n) * 0.5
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
		# Grass grows nearly everywhere, thinner off the meadows, with bald patches of a few metres.
		var density := 0.42 + 0.58 * LevelNoise.smooth(0.4, 0.62, meadow)
		density *= LevelNoise.smooth(0.24, 0.42, LevelNoise.fbm(x - 70.0, z + 90.0, 13.0, 2, SEED_PATCH + 9))
		density *= LevelNoise.smooth(0.8, 0.92, ny)
		# The ground under thick grass is darker, so the tufts do not stand on bright bare earth.
		var dark := 1.0 - 0.3 * density
		c = Color(c.r * dark, c.g * dark, c.b * dark)
		# Texture weights: patches of moss and of straw on the grass, mud in hollows, sand and mud at the water,
		# ash in craters; the grass takes what is left. Rock comes from the slope, in the shader.
		var moss := LevelNoise.smooth(0.55, 0.72, LevelNoise.fbm(x + 120.0, z + 40.0, 52.0, 2, SEED_PATCH)) * 0.85
		var straw := LevelNoise.smooth(0.62, 0.8, dry) * 0.9 * (1.0 - moss)
		var hollow := (h_w + h_e + h_n + h_s) * 0.25 - h
		var mud := LevelNoise.smooth(0.04, 0.22, hollow) * 0.7
		var sand := 0.0
		var sh := shore[k]
		if sh > 0.0:
			var w := water[k]
			var under := w > LevelGenerator.WATER_NONE and h < w
			var beach := LevelNoise.smooth(-0.9, 0.0, h - w + (fine - 0.5) * 0.3) if under else 1.0
			var wet := LevelNoise.smooth(0.0, 0.45, sh)
			c = c.lerp(MUD.lerp(SAND, beach), wet)
			moss *= 1.0 - wet
			straw *= 1.0 - wet
			mud = mud * (1.0 - wet) + wet * (1.0 - beach)
			sand = wet * beach
			density *= 1.0 - LevelNoise.smooth(0.05, 0.6, sh)
		# What the tide washes: wet silt and black shingle, nothing growing.
		var washed := 1.0 - LevelNoise.smooth(-0.45, 0.2, h - _layout.wet_below + (fine - 0.5) * 0.25)
		if washed > 0.0:
			var deep := LevelNoise.smooth(0.0, 0.9, _layout.wet_below - h)
			c = c.lerp(MUD.lerp(SAND, 1.0 - deep), washed)
			moss *= 1.0 - washed
			straw *= 1.0 - washed
			mud = mud * (1.0 - washed) + washed * deep
			sand = sand * (1.0 - washed) + washed * (1.0 - deep)
			density *= 1.0 - washed
		# The old paving: broken up by noise, buried in the wet, bare slabs here and there far from any structure.
		var worn := LevelNoise.fbm(x + 11.0, z - 37.0, 8.0, 3, SEED_RELIC)
		var relic := LevelNoise.smooth(0.42, 0.7, paving[k] * (0.45 + 1.1 * worn))
		relic = maxf(relic, LevelNoise.smooth(0.69, 0.78, LevelNoise.fbm(x, z, 27.0, 2, SEED_RELIC + 3)))
		relic *= (1.0 - LevelNoise.smooth(0.0, 0.5, sh)) * (1.0 - rock)
		if relic > 0.0:
			moss *= 1.0 - 0.8 * relic
			straw *= 1.0 - 0.9 * relic
			mud *= 1.0 - 0.8 * relic
			density *= 1.0 - 0.85 * relic
		# Earth heaped against whatever stands here, darker, and grass that nobody treads on.
		var near := foot[k]
		if near > 0.0:
			var heap := near * LevelNoise.smooth(0.2, 0.6, fine * 0.5 + worn * 0.6)
			relic *= 1.0 - 0.75 * heap
			mud = minf(mud + 0.6 * heap * (1.0 - sand), 1.0)
			moss = maxf(moss * (1.0 - 0.5 * heap), 0.35 * near * (1.0 - heap) * (1.0 - sand))
			density = maxf(density, 0.8 * near * LevelNoise.smooth(0.25, 0.5, worn) * (1.0 - LevelNoise.smooth(0.0, 0.3, sh)) * (1.0 - rock))
		var ash := 0.0
		var s := scorch[k]
		if s > 0.0:
			ash = minf(s * 1.2, 1.0)
			c = c.lerp(SCORCH.lerp(ASH, fine), ash)
			density *= 1.0 - LevelNoise.smooth(0.05, 0.4, s)
			moss *= 1.0 - ash
			straw *= 1.0 - ash
			mud *= 1.0 - ash
			sand *= 1.0 - ash
			relic *= 1.0 - ash
		if target.size != Vector2.ZERO and target.has_point(Vector2(x, z)):
			density = 0.0
		var grass_w := clampf(1.0 - moss - straw - mud - sand - ash - relic, 0.0, 1.0)
		var o := i * 4
		out_a[o] = roundi(grass_w * 255.0)
		out_a[o + 1] = roundi(moss * 255.0)
		out_a[o + 2] = roundi(straw * 255.0)
		out_a[o + 3] = roundi(clampf(mud, 0.0, 1.0) * 255.0)
		out_b[o] = roundi(clampf(sand, 0.0, 1.0) * 255.0)
		out_b[o + 1] = roundi(ash * 255.0)
		out_b[o + 2] = roundi(relic * 255.0)
		if _textured:
			# Near-neutral tone variation (1.0 = unchanged after the shader's x1.5): the textures bring the colour.
			var v := (0.97 + 0.25 * (tone - 0.5)) * (0.97 + 0.06 * fine)
			var warm := 0.07 * (dry - 0.5)
			v *= 1.0 - 0.3 * near
			c = Color(v * (1.0 + warm) / 1.5, v / 1.5, v * (1.0 - warm) / 1.5)
		out_c[i] = c
		out_g[i] = clampf(density, 0.0, 1.0) * GroundColors.grass_amount
		out_n[i] = Vector3(-gx, 1.0, -gz).normalized()
	_rows[j] = [out_c, out_g, out_n, out_a, out_b]


## Props are solid: no grass inside their footprint.
func _clear_under_props() -> void:
	var half := _layout.outer_half()
	for b: Array in _layout.boxes:
		var i0 := maxi(floori(b[0] - b[3] * 0.5 + 0.2 + half), 0)
		var i1 := mini(ceili(b[0] + b[3] * 0.5 - 0.2 + half), _n - 1)
		var j0 := maxi(floori(b[2] - b[5] * 0.5 + 0.2 + half), 0)
		var j1 := mini(ceili(b[2] + b[5] * 0.5 - 0.2 + half), _n - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				grass[j * _n + i] = 0.0


# --- Meshes ----------------------------------------------------------------------------

## The arrays of one chunk of terrain: a grid of shared vertices (smooth normals), two triangles for every metre
## square, cut along the same diagonal as the collision. Worker thread.
func _build_chunk_arrays(idx: int) -> void:
	var n := _n
	var gx0 := (idx % _chunks_per_side) * CHUNK
	var gz0 := (idx / _chunks_per_side) * CHUNK
	var w := mini(CHUNK, n - 1 - gx0)
	var d := mini(CHUNK, n - 1 - gz0)
	var t := _layout.terrain
	var cols_n := w + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(cols_n * (d + 1))
	normals.resize(cols_n * (d + 1))
	cols.resize(cols_n * (d + 1))
	for j in d + 1:
		for i in w + 1:
			var k := (gz0 + j) * n + gx0 + i
			var v := j * cols_n + i
			verts[v] = Vector3(i, t[k], j)
			normals[v] = _normals[k]
			cols[v] = colors[k]
	var indices := PackedInt32Array()
	indices.resize(w * d * 6)
	var f := 0
	for j in d:
		for i in w:
			var a := j * cols_n + i
			var b := a + 1
			var c := a + cols_n
			var e := c + 1
			indices[f] = a
			indices[f + 1] = b
			indices[f + 2] = e
			indices[f + 3] = a
			indices[f + 4] = e
			indices[f + 5] = c
			f += 6
	_chunks[idx] = [verts, normals, cols, indices]


func _add_chunk(idx: int) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var data: Array = _chunks[idx]
	arrays[Mesh.ARRAY_VERTEX] = data[0]
	arrays[Mesh.ARRAY_NORMAL] = data[1]
	arrays[Mesh.ARRAY_COLOR] = data[2]
	arrays[Mesh.ARRAY_INDEX] = data[3]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _terrain_mat()
	mi.layers = 1 | DECAL_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half := _layout.outer_half()
	mi.position = Vector3(-half + (idx % _chunks_per_side) * CHUNK, 0.0, -half + (idx / _chunks_per_side) * CHUNK)
	add_child(mi)


## The water: every metre square that has water on all four corners and ground below the surface on at least
## one, flat at the surface height of its corners. Vertex colour: the flow (x, z in red and green, 0.5 is
## still) and how fast it runs (blue).
## The water's triangles (vertices, flow colours, normals), empty without water. Arithmetic alone: on a worker thread.
func _water_arrays(_index: int = 0) -> void:
	var n := _n
	var half := _layout.outer_half()
	var w := _layout.water
	var t := _layout.terrain
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var none := LevelGenerator.WATER_NONE
	_flow_field()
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
			var ca := _flow_colour(k)
			var cb := _flow_colour(k + 1)
			var cc := _flow_colour(k + n)
			var ce := _flow_colour(k + n + 1)
			cols.append_array(PackedColorArray([ca, cb, ce, ca, ce, cc]))
	if verts.is_empty():
		_water = []
		return
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols
	_water = arrays


func _add_water() -> void:
	if _water.is_empty():
		return
	var arrays := _water
	_water = []
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = mesh
	mi.material_override = _water_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _flow_colour(k: int) -> Color:
	var f := flow[k]
	return Color(f.x * 0.5 + 0.5, f.y * 0.5 + 0.5, minf(f.length(), 1.0), 1.0)


## Fills `flow`: along each river, towards its low end, over the water and its banks; fades towards the edges.
func _flow_field() -> void:
	flow.resize(_n * _n)
	flow.fill(Vector2.ZERO)
	var best := PackedFloat32Array()
	best.resize(_n * _n)
	best.fill(1.0e9)
	var half := _layout.outer_half()
	for river: Dictionary in _layout.rivers:
		var pts: PackedVector2Array = river.points
		var hw: PackedFloat32Array = river.half
		var ys: PackedFloat32Array = river.y
		if pts.size() < 3:
			continue
		# Downstream is the way the water surface falls.
		var sign_ := 1.0 if ys[0] >= ys[ys.size() - 1] else -1.0
		for k in pts.size() - 1:
			var dir := (pts[k + 1] - pts[k]).normalized() * sign_
			var reach := hw[k] + 2.5
			var i0 := maxi(floori(pts[k].x - reach + half), 0)
			var i1 := mini(ceili(pts[k].x + reach + half), _n - 1)
			var j0 := maxi(floori(pts[k].y - reach + half), 0)
			var j1 := mini(ceili(pts[k].y + reach + half), _n - 1)
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					var d := Vector2(-half + i, -half + j).distance_to(pts[k])
					var idx := j * _n + i
					if d < reach and d < best[idx]:
						best[idx] = d
						# Slower at the banks, full speed in the middle.
						flow[idx] = dir * (1.0 - LevelNoise.smooth(0.5, 1.0, d / reach) * 0.7)


## The terrain material: the texture-blending shader when the mods bring textures, else plain lit vertex colours
## (like the models' own materials).
func _terrain_mat() -> Material:
	if _terrain_material == null:
		_terrain_material = _textured_material() if _textured else _plain_material()
	return _terrain_material


func _plain_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.metallic_specular = 0.0
	return m


func _textured_material() -> Material:
	var tex := LevelTextures.terrain()
	var shader := preload("res://src/client/terrain.gdshader")
	if not _shader_ok(shader):
		push_error("[level] terrain.gdshader does not compile, the terrain keeps its vertex colours")
		return _plain_material()
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("albedo_tex", tex.albedo)
	m.set_shader_parameter("normal_tex", tex.normal)
	m.set_shader_parameter("orm_tex", tex.orm)
	m.set_shader_parameter("tiles", tex.tiles)
	m.set_shader_parameter("flip_green", -1.0 if not tex.flip_green else 1.0)
	var side := float(_n)
	m.set_shader_parameter("splat_a", splat_texture(splat_a))
	m.set_shader_parameter("splat_b", splat_texture(splat_b))
	m.set_shader_parameter("splat_origin", _layout.outer_half() + 0.5)
	m.set_shader_parameter("splat_size", side)
	GroundColors.apply(m)
	return m


## One of the splat maps as a texture (the grass reads the ground it grows on from it too).
func splat_texture(bytes: PackedByteArray) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(_n, _n, false, Image.FORMAT_RGBA8, bytes))


## How thickly grass may grow, one pixel per sample.
func grass_texture() -> ImageTexture:
	var bytes := PackedByteArray()
	bytes.resize(_n * _n)
	for k in bytes.size():
		bytes[k] = roundi(grass[k] * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(_n, _n, false, Image.FORMAT_R8, bytes))


## The water of this level, for what draws more of it (TideView).
func water_material() -> Material:
	return _water_mat()


## One water material for the whole level (see water.gdshader).
func _water_mat() -> Material:
	if _water_material == null:
		var shader := preload("res://src/client/water.gdshader")
		if not _shader_ok(shader):
			push_error("[level] water.gdshader does not compile, the water is a plain blue surface")
			var plain := StandardMaterial3D.new()
			plain.albedo_color = Color(0.05, 0.09, 0.11, 0.8)
			plain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			plain.roughness = 0.1
			_water_material = plain
		else:
			var m := ShaderMaterial.new()
			m.shader = shader
			var tex := LevelTextures.water()
			m.set_shader_parameter("use_maps", tex.has("normal_large") and tex.has("normal_small"))
			for key: String in ["normal_large", "normal_small", "foam"]:
				if tex.has(key):
					m.set_shader_parameter("tex_" + key, tex[key])
			for key: String in ["tile_large", "tile_small", "tile_foam"]:
				if tex.has(key):
					m.set_shader_parameter(key, tex[key])
			m.set_shader_parameter("use_foam_map", tex.has("foam"))
			m.set_shader_parameter("flip_green", 1.0 if bool(PlanetDef.dress("textures").get("flip_green", false)) else -1.0)
			_water_material = m
		_water_material.render_priority = Level.WATER_PRIORITY
	return _water_material


## The colour of the murk the surface mirrors from below.
func show_water(color: Color) -> void:
	if _water_material is ShaderMaterial:
		(_water_material as ShaderMaterial).set_shader_parameter("under_color", color)


## True when the shader compiled. Without a renderer (headless) nothing is compiled and it counts as fine; a
## shader the real renderer rejected lists no uniforms.
static func _shader_ok(shader: Shader) -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	return not shader.get_shader_uniform_list().is_empty()
