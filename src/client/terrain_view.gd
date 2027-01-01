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
## The water's mesh is carried this many samples past the water the server knows, under the banks, so that the shader
## alone decides where the water ends; a square takes part when some corner of it is less than BANK_LIP over the water.
const BANK_REACH := 3
const BANK_LIP := 0.12
## The flow of a river is given to the samples this far past its half width (the mesh under the banks too).
const FLOW_REACH := 4.0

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
const SEED_FIELD := 7709

## The forms of the ground painted into it (_relief_tone): how far round a sample is compared with its surroundings,
## metres (a knoll or a hollow, then a whole hill), and how much each counts for a metre of difference.
const FORM_NEAR := 5
const FORM_FAR := 17
const FORM_NEAR_GAIN := 0.75
const FORM_FAR_GAIN := 0.22
## The broad fields of a lighter and a darker tone over the land, metres across, and how strong they are.
const FIELD_SIZE := 72.0
const FIELD_GAIN := 0.65
## How much lighter the ground stands along the ancients' ways.
const WAY_LIGHT := 0.6

## The ancients paved the ground round their structures and joined them by causeways; what is left of it shows
## through the soil. Causeways join structures up to this far apart, and are this wide (half, metres).
const ROAD_REACH := 150.0
const ROAD_HALF := 4.0
## The ground is worn this far (metres) round the foot of a prop.
const FOOT_REACH := 2.2
## The render layer (besides the first) of the terrain alone, for decals that must not mark what stands on it.
const DECAL_LAYER := 1 << 11
const TERRAIN_SHADER := preload("res://src/client/terrain.gdshader")
const WATER_SHADER := preload("res://src/client/water.gdshader")

## Colour of every terrain sample, and how thickly grass may grow there (0..1; nothing on rock, in water,
## in craters, on the target site and under props). The scatter reads these.
var colors := PackedColorArray()
var grass := PackedFloat32Array()
## 1 where a prop stands on the sample, on whatever ground; `grass` is 0 there.
var covered := PackedByteArray()
## Scorch of every sample (0..1) from the craters, and how close it is to wet ground (1 in the water, down to 0
## SHORE metres away): mud and sand.
var scorch := PackedFloat32Array()
var shore := PackedFloat32Array()
## How much of the old paving is left at every sample (0..1), before noise breaks it up.
var paving := PackedFloat32Array()

## Splat map of the terrain textures, one pixel per sample: (grass, moss, straw, mud) and (sand, ash,
## relic, the tone of the form: see _relief_tone), 8 bit.
var splat_a := PackedByteArray()
var splat_b := PackedByteArray()
## Flow of the water per sample (x, z), a unit vector along a river towards its mouth, zero on still water; shorter
## towards the banks, where it runs slower.
var flow := PackedVector2Array()
## Where a sample lies along its river (metres downstream from where it enters the map) and across it (metres from the
## middle, signed): the water mesh's UV, which the streaks on a river are drawn in. Zero on still water.
var _course := PackedVector2Array()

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
## What the water and the wet ground read per sample (RGBA half: ground height, slope of the ground, height of the water
## or far below, unused), and the texture of it.
var _shore_image: Image
var _shore_tex: ImageTexture
## The air of the level as show_water was last told it.
var _air: Dictionary = {}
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
	if layout.has_vault():
		Perf.step("terrain: vault")
		_chunks.resize(_chunks_per_side * _chunks_per_side)
		await _run_parallel(_build_vault_arrays, _chunks.size())
		Perf.step("terrain: vault meshes")
		for idx in _chunks.size():
			_add_chunk(idx, true)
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
	# Over many frames: cores stay free, or the frames of the loading screen wait for one.
	var threads := LoadBudget.workers() if _rest.is_valid() else -1
	_group = WorkerThreadPool.add_group_task(fn, count, threads, true, "level terrain")
	var tree := get_tree() if _rest.is_valid() else null
	while _rest.is_valid() and _group >= 0 and not WorkerThreadPool.is_group_task_completed(_group):
		Perf.step()
		await tree.process_frame
	# Taken off the screen meanwhile (see Level._next_frame): this is about to be freed, and builds no further.
	while _rest.is_valid() and not is_inside_tree():
		await tree.process_frame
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
			var bend := sin(t * PI) * dist * 0.12 * (1.0 if (k & 1) == 0 else -1.0)
			var p := from.lerp(to, t) + side * bend
			_pave_disc(p.x, p.y, ROAD_HALF, 0.8)


## How near the foot of a prop every sample is: 1 against its wall, 0 from FOOT_REACH metres off.
func _feet() -> void:
	foot.resize(_n * _n)
	foot.fill(0.0)
	var half := _layout.outer_half()
	for b: Array in _layout.boxes:
		var x: float = b[0]
		var z: float = b[2]
		var ground := _layout.terrain_at(clampf(x, -half, half), clampf(z, -half, half))
		if float(b[1]) - float(b[4]) * 0.5 > ground + 0.4:
			continue
		var hx := float(b[3]) * 0.5
		var hz := float(b[5]) * 0.5
		for j in range(maxi(floori(z - hz - FOOT_REACH + half), 0), mini(ceili(z + hz + FOOT_REACH + half), _n - 1) + 1):
			for i in range(maxi(floori(x - hx - FOOT_REACH + half), 0), mini(ceili(x + hx + FOOT_REACH + half), _n - 1) + 1):
				var out := Vector2(maxf(absf(-half + i - x) - hx, 0.0), maxf(absf(-half + j - z) - hz, 0.0)).length()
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
	var abyss := _layout.abyss
	for i in n:
		var x := -half + i
		var k := j * n + i
		var h := t[k]
		var h_w := t[j * n + maxi(i - 1, 0)]
		var h_e := t[j * n + mini(i + 1, n - 1)]
		var h_n := t[maxi(j - 1, 0) * n + i]
		var h_s := t[mini(j + 1, n - 1) * n + i]
		# The void is no slope: ground at its edge lies as flat as it is.
		if minf(minf(h_w, h_e), minf(h_n, h_s)) < abyss:
			h_w = h if h_w < abyss else h_w
			h_e = h if h_e < abyss else h_e
			h_n = h if h_n < abyss else h_n
			h_s = h if h_s < abyss else h_s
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
		var wet_shore := LevelNoise.smooth(0.0, 0.45, sh)
		if sh > 0.0:
			var w := water[k]
			var under := w > LevelGenerator.WATER_NONE and h < w
			var beach := LevelNoise.smooth(-0.9, 0.0, h - w + (fine - 0.5) * 0.3) if under else 1.0
			var wet := wet_shore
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
		relic = maxf(relic, LevelNoise.smooth(0.74, 0.82, LevelNoise.fbm(x, z, 27.0, 2, SEED_RELIC + 3)))
		# Earth has crept back over it in tongues a few metres wide, more the further from what was paved: no clean
		# disc, and the eye follows what is left of the way.
		var crept := LevelNoise.smooth(0.52, 0.64, LevelNoise.fbm(x - 40.0, z + 25.0, 11.0, 2, SEED_RELIC + 7))
		relic *= 1.0 - crept * (1.0 - 0.75 * LevelNoise.smooth(0.45, 0.75, paving[k]))
		relic *= (1.0 - LevelNoise.smooth(0.0, 0.5, sh)) * (1.0 - rock)
		if relic > 0.0:
			moss *= 1.0 - 0.8 * relic
			straw *= 1.0 - 0.9 * relic
			mud *= 1.0 - 0.8 * relic
			density *= 1.0 - 0.85 * relic
		# The ancients' ways are trodden pale: a lighter line that leads from one of their places to the next.
		var way := LevelNoise.smooth(0.15, 0.6, paving[k]) * (1.0 - 0.7 * LevelNoise.smooth(0.85, 1.0, paving[k])) * (1.0 - wet_shore) * (1.0 - rock)
		if way > 0.0:
			straw = maxf(straw, way * 0.9)
			moss *= 1.0 - way
			relic *= 1.0 - way * LevelNoise.smooth(0.3, 0.6, worn)
			density *= 1.0 - 0.5 * way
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
		var own := _layout.tones[k] if k < _layout.tones.size() else 0.0
		var lift := clampf(_relief_tone(i, j, x, z, near) + WAY_LIGHT * way + own, -1.0, 1.0)
		out_b[o + 3] = roundi((lift * 0.5 + 0.5) * 255.0)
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
		# Nothing grows against the rock of a vault.
		if not _layout.vault.is_empty() and _layout.vault[k] - h < 2.0:
			density = 0.0
		out_g[i] = clampf(density, 0.0, 1.0) * GroundColors.grass_amount
		out_n[i] = Vector3(-gx, 1.0, -gz).normalized()
	_rows[j] = [out_c, out_g, out_n, out_a, out_b]


## How light or dark the ground stands at a sample for its form (-1..1): crests and the tops of hills are lighter and
## drier, hollows and the feet of hills and of props darker and greener, and over all of it lie a few broad fields of
## one tone, so that the land reads as large calm shapes and not as one flat sheet. Worker thread.
func _relief_tone(i: int, j: int, x: float, z: float, near: float) -> float:
	var h := _layout.terrain[j * _n + i]
	# Round a void the heights about a sample say nothing of its form.
	var form := 0.0 if _layout.has_abyss() else (h - _mean_round(i, j, FORM_NEAR)) * FORM_NEAR_GAIN \
		+ (h - _mean_round(i, j, FORM_FAR)) * FORM_FAR_GAIN
	var f := LevelNoise.fbm(x - 510.0, z + 270.0, FIELD_SIZE, 2, SEED_FIELD)
	var field := LevelNoise.smooth(0.52, 0.57, f) - LevelNoise.smooth(0.46, 0.41, f)
	# A little above nothing on the whole: the hollows must not make the land darker than it was.
	return clampf(form + field * FIELD_GAIN + 0.1 - 0.7 * near, -1.0, 1.0)


## The mean height of eight samples on a ring `r` metres round sample (i, j).
func _mean_round(i: int, j: int, r: int) -> float:
	var t := _layout.terrain
	var d := roundi(r * 0.707)
	var w := maxi(i - r, 0)
	var e := mini(i + r, _n - 1)
	var row := j * _n
	var sum := t[row + w] + t[row + e] + t[maxi(j - r, 0) * _n + i] + t[mini(j + r, _n - 1) * _n + i]
	var up := maxi(j - d, 0) * _n
	var down := mini(j + d, _n - 1) * _n
	var dw := maxi(i - d, 0)
	var de := mini(i + d, _n - 1)
	return (sum + t[up + dw] + t[up + de] + t[down + dw] + t[down + de]) * 0.125


## Props are solid: no grass inside their footprint. Nor where the planet's shape says the ground is bare (LevelGenerator.BARE).
func _clear_under_props() -> void:
	var half := _layout.outer_half()
	var bare: PackedByteArray = _layout.get_meta(LevelGenerator.BARE, PackedByteArray())
	for k in mini(bare.size(), grass.size()):
		if bare[k] != 0:
			grass[k] = 0.0
	covered.resize(0)
	covered.resize(_n * _n)
	for b: Array in _layout.boxes:
		var i0 := maxi(floori(b[0] - b[3] * 0.5 + 0.2 + half), 0)
		var i1 := mini(ceili(b[0] + b[3] * 0.5 - 0.2 + half), _n - 1)
		var j0 := maxi(floori(b[2] - b[5] * 0.5 + 0.2 + half), 0)
		var j1 := mini(ceili(b[2] + b[5] * 0.5 - 0.2 + half), _n - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				grass[j * _n + i] = 0.0
				covered[j * _n + i] = 1


# --- Meshes ----------------------------------------------------------------------------

## The arrays of one chunk of terrain: a grid of shared vertices (smooth normals), two triangles for every metre
## square, cut along the same diagonal as the collision. Worker thread.
func _build_chunk_arrays(idx: int) -> void:
	var n := _n
	var gx0 := posmod(idx, _chunks_per_side) * CHUNK
	var gz0 := int(float(idx) / _chunks_per_side) * CHUNK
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
	var v := _layout.vault
	var f := 0
	for j in d:
		for i in w:
			var a := j * cols_n + i
			var b := a + 1
			var c := a + cols_n
			var e := c + 1
			var k := (gz0 + j) * n + gx0 + i
			var across := not v.is_empty() and LevelTerrain.saws(t, k, n)
			# Over a void only the triangles that are ground (LevelGenerator.ground_halves).
			if _layout.abyss > -INF:
				var halves := LevelGenerator.ground_halves(t[k], t[k + 1], t[k + n], t[k + n + 1], _layout.abyss)
				across = halves & 4 != 0
				if halves & 1 != 0:
					indices[f] = a
					indices[f + 1] = b
					indices[f + 2] = c if across else e
					f += 3
				if halves & 2 != 0:
					indices[f] = b if across else a
					indices[f + 1] = e
					indices[f + 2] = c
					f += 3
				continue
			# Ground deep in the rock of the vault is not drawn.
			if v.is_empty() or not LevelTerrain.buried(t, v, k, k + 1, k + (n if across else n + 1)):
				indices[f] = a
				indices[f + 1] = b
				indices[f + 2] = c if across else e
				f += 3
			if v.is_empty() or not LevelTerrain.buried(t, v, k + (1 if across else 0), k + n + 1, k + n):
				indices[f] = b if across else a
				indices[f + 1] = e
				indices[f + 2] = c
				f += 3
	indices.resize(f)
	_chunks[idx] = [verts, normals, cols, indices]


## The arrays of one chunk of the vault (Layout.vault), as of the ground, seen from below. Worker thread.
func _build_vault_arrays(idx: int) -> void:
	var n := _n
	var gx0 := posmod(idx, _chunks_per_side) * CHUNK
	var gz0 := int(float(idx) / _chunks_per_side) * CHUNK
	var w := mini(CHUNK, n - 1 - gx0)
	var d := mini(CHUNK, n - 1 - gz0)
	var t := _layout.terrain
	var v := _layout.vault
	var cols_n := w + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(cols_n * (d + 1))
	normals.resize(cols_n * (d + 1))
	cols.resize(cols_n * (d + 1))
	for j in d + 1:
		for i in w + 1:
			var x := gx0 + i
			var z := gz0 + j
			var k := z * n + x
			var at := j * cols_n + i
			var h := v[k]
			verts[at] = Vector3(i, h if h < INF else 0.0, j)
			var west := v[z * n + maxi(x - 1, 0)]
			var east := v[z * n + mini(x + 1, n - 1)]
			var north := v[maxi(z - 1, 0) * n + x]
			var south := v[mini(z + 1, n - 1) * n + x]
			var gx := (east - west) * 0.5 if west + east < INF else 0.0
			var gz := (south - north) * 0.5 if north + south < INF else 0.0
			normals[at] = Vector3(gx, -1.0, gz).normalized() if h < INF else Vector3.DOWN
			# The same near-neutral tone as the ground's, a little uneven; without textures, the colour of the rock.
			var tone := 0.9 + 0.2 * LevelNoise.value(-_layout.outer_half() + x * 0.31, -_layout.outer_half() + z * 0.31, SEED_FINE)
			var c := ROCK.lerp(ROCK_DARK, 0.5)
			cols[at] = Color(tone / 1.5, tone / 1.5, tone / 1.5) if _textured else Color(c.r * tone, c.g * tone, c.b * tone)
	var indices := PackedInt32Array()
	for j in d:
		for i in w:
			var a := j * cols_n + i
			var b := a + 1
			var c := a + cols_n
			var e := c + 1
			var k := (gz0 + j) * n + gx0 + i
			var across := v[k] + v[k + 1] + v[k + n] + v[k + n + 1] < INF and LevelTerrain.saws(v, k, n)
			var third := n if across else n + 1
			if v[k] + v[k + 1] + v[k + third] < INF and not LevelTerrain.buried(t, v, k, k + 1, k + third):
				indices.append(a)
				indices.append(c if across else e)
				indices.append(b)
			var first := 1 if across else 0
			if v[k + first] + v[k + n + 1] + v[k + n] < INF \
					and not LevelTerrain.buried(t, v, k + first, k + n + 1, k + n):
				indices.append(b if across else a)
				indices.append(c)
				indices.append(e)
	_chunks[idx] = [verts, normals, cols, indices]


func _add_chunk(idx: int, vault: bool = false) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var data: Array = _chunks[idx]
	if (data[3] as PackedInt32Array).is_empty():
		return
	arrays[Mesh.ARRAY_VERTEX] = data[0]
	arrays[Mesh.ARRAY_NORMAL] = data[1]
	arrays[Mesh.ARRAY_COLOR] = data[2]
	arrays[Mesh.ARRAY_INDEX] = data[3]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _terrain_mat()
	# Marks on the ground (decals) do not go onto the vault.
	mi.layers = 1 if vault else 1 | DECAL_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half := _layout.outer_half()
	mi.position = Vector3(-half + (idx % _chunks_per_side) * CHUNK, 0.0, -half + (idx / _chunks_per_side) * CHUNK)
	add_child(mi)


## The water. The server's water (Layout.water) is carried BANK_REACH samples further under the banks, and every metre
## square near the waterline gets two triangles at the height of its corners: where the water ends is decided by the
## water shader, from the height of the ground under each pixel. Vertex colour: the flow (x, z in red and green, 0.5
## is still), how fast it runs (blue) and alpha 1 (inland; the sea of TideView has 0). UV: `_course`.
## The water's triangles, empty without water, and the shore map. Arithmetic alone: on a worker thread.
func _water_arrays(_index: int = 0) -> void:
	var n := _n
	var half := _layout.outer_half()
	var t := _layout.terrain
	var none := LevelGenerator.WATER_NONE
	_flow_field()
	var spread := _spread_water()
	var w: PackedFloat32Array = spread[0]
	var levels: PackedFloat32Array = spread[1]
	_make_shore_image(levels)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for j in n - 1:
		for i in n - 1:
			var k := j * n + i
			var wa := w[k]
			var wb := w[k + 1]
			var wc := w[k + n]
			var we := w[k + n + 1]
			if wa <= none or wb <= none or wc <= none or we <= none:
				continue
			if minf(minf(t[k] - wa, t[k + 1] - wb), minf(t[k + n] - wc, t[k + n + 1] - we)) >= BANK_LIP:
				continue
			var x := -half + i
			var z := -half + j
			# A corner over a dip the server has dry goes under the ground, so that no water shows there.
			var ya := wa if levels[k] > none or t[k] >= wa else t[k] - 0.2
			var yb := wb if levels[k + 1] > none or t[k + 1] >= wb else t[k + 1] - 0.2
			var yc := wc if levels[k + n] > none or t[k + n] >= wc else t[k + n] - 0.2
			var ye := we if levels[k + n + 1] > none or t[k + n + 1] >= we else t[k + n + 1] - 0.2
			verts.append_array(PackedVector3Array([Vector3(x, ya, z), Vector3(x + 1, yb, z), Vector3(x + 1, ye, z + 1),
				Vector3(x, ya, z), Vector3(x + 1, ye, z + 1), Vector3(x, yc, z + 1)]))
			var ca := _flow_colour(k)
			var cb := _flow_colour(k + 1)
			var cc := _flow_colour(k + n)
			var ce := _flow_colour(k + n + 1)
			cols.append_array(PackedColorArray([ca, cb, ce, ca, ce, cc]))
			uvs.append_array(PackedVector2Array([_course[k], _course[k + 1], _course[k + n + 1], _course[k],
				_course[k + n + 1], _course[k + n]]))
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
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	_water = arrays


## [the water carried BANK_REACH samples past its edge, at the height of its neighbours; the same, but far below where
## that would put water over ground the server has dry].
func _spread_water() -> Array:
	var n := _n
	var t := _layout.terrain
	var none := LevelGenerator.WATER_NONE
	var out := _layout.water.duplicate()
	var front := PackedInt32Array()
	for k in n * n:
		if out[k] > none:
			front.append(k)
	var added := PackedInt32Array()
	var around := [-n - 1, -n, -n + 1, -1, 1, n - 1, n, n + 1]
	for step in BANK_REACH:
		var next := {}
		for k in front:
			for d: int in around:
				var o := k + d
				if o >= 0 and o < n * n and out[o] <= none and absi(posmod(o, n) - posmod(k, n)) <= 1:
					next[o] = true
		var heights := PackedFloat32Array()
		var found := PackedInt32Array()
		for o: int in next:
			var sum := 0.0
			var count := 0
			for d: int in around:
				var q := o + d
				if q >= 0 and q < n * n and out[q] > none and absi(posmod(q, n) - posmod(o, n)) <= 1:
					sum += out[q]
					count += 1
			found.append(o)
			heights.append(sum / count)
		for i in found.size():
			out[found[i]] = heights[i]
		added.append_array(found)
		front = found
	var levels := out.duplicate()
	for k in added:
		if t[k] < out[k] - 0.02:
			levels[k] = none
	return [out, levels]


## The shore map: ground height, its slope (rise per metre, over 4 m, so that the foam's lines run evenly) and the
## water's height, one texel per sample.
func _make_shore_image(levels: PackedFloat32Array) -> void:
	var n := _n
	var t := _layout.terrain
	var data := PackedFloat32Array()
	data.resize(n * n * 4)
	for j in n:
		var north := maxi(j - 2, 0) * n
		var south := mini(j + 2, n - 1) * n
		for i in n:
			var k := j * n + i
			var gx := (t[j * n + mini(i + 2, n - 1)] - t[j * n + maxi(i - 2, 0)]) * 0.25
			var gz := (t[south + i] - t[north + i]) * 0.25
			data[k * 4] = t[k]
			data[k * 4 + 1] = sqrt(gx * gx + gz * gz)
			data[k * 4 + 2] = levels[k]
	_shore_image = Image.create_from_data(n, n, false, Image.FORMAT_RGBAF, data.to_byte_array())
	_shore_image.convert(Image.FORMAT_RGBAH)


func _add_water() -> void:
	_shore_tex = ImageTexture.create_from_image(_shore_image)
	_shore_image = null
	_give_shore(_terrain_material)
	_give_shore(_water_material)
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


func _give_shore(material: Material) -> void:
	if material is ShaderMaterial and _shore_tex != null:
		(material as ShaderMaterial).set_shader_parameter("shore_tex", _shore_tex)
		(material as ShaderMaterial).set_shader_parameter("shore_half", _layout.outer_half())


func _flow_colour(k: int) -> Color:
	var f := flow[k]
	return Color(f.x * 0.5 + 0.5, f.y * 0.5 + 0.5, minf(f.length(), 1.0), 1.0)


## Fills `flow` and `_course`: along each river, towards its low end, over the water and its banks; full speed in the
## middle, a quarter of it at the water's edge.
func _flow_field() -> void:
	flow.resize(_n * _n)
	flow.fill(Vector2.ZERO)
	_course.resize(_n * _n)
	_course.fill(Vector2.ZERO)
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
		var down := ys[0] >= ys[ys.size() - 1]
		if not down:
			pts = pts.duplicate()
			pts.reverse()
			hw = hw.duplicate()
			hw.reverse()
		var last := pts.size() - 1
		# The direction at every point, between the two pieces that meet there: it turns smoothly round the bends.
		var turn := PackedVector2Array()
		turn.resize(pts.size())
		for k in pts.size():
			turn[k] = (pts[mini(k + 1, last)] - pts[maxi(k - 1, 0)]).normalized()
		var gone := 0.0
		for k in last:
			var a := pts[k]
			var ab := pts[k + 1] - a
			var length := ab.length()
			var reach := maxf(hw[k], hw[k + 1]) + FLOW_REACH
			var i0 := maxi(floori(minf(a.x, a.x + ab.x) - reach + half), 0)
			var i1 := mini(ceili(maxf(a.x, a.x + ab.x) + reach + half), _n - 1)
			var j0 := maxi(floori(minf(a.y, a.y + ab.y) - reach + half), 0)
			var j1 := mini(ceili(maxf(a.y, a.y + ab.y) + reach + half), _n - 1)
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					var p := Vector2(-half + i, -half + j)
					var u := clampf((p - a).dot(ab) / (length * length), 0.0, 1.0)
					var d := p.distance_to(a + ab * u)
					var idx := j * _n + i
					if d < reach and d < best[idx]:
						best[idx] = d
						var dir := turn[k].lerp(turn[k + 1], u).normalized()
						var wide := lerpf(hw[k], hw[k + 1], u)
						flow[idx] = dir * (1.0 - LevelNoise.smooth(0.25, 1.05, d / wide) * 0.75)
						_course[idx] = Vector2(gone + u * length, d * signf(dir.cross(p - a)))
			gone += length


## The "detail distance" setting: how far out the ground takes a second, turned sample of every set (it hides the
## repeat of the textures close up). At the whole distance it is the shader's own 55 m.
func set_detail(reach: float) -> void:
	var material := _terrain_mat() as ShaderMaterial
	if material:
		material.set_shader_parameter("near_end", 55.0 * clampf((reach - 0.35) / 0.65, 0.02, 1.0))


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
	if not _shader_ok(TERRAIN_SHADER):
		push_error("[level] terrain.gdshader does not compile, the terrain keeps its vertex colours")
		return _plain_material()
	var m := ShaderMaterial.new()
	m.shader = TERRAIN_SHADER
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
	_give_shore(m)
	return m


## One of the splat maps as a texture (the grass reads the ground it grows on from it too).
func splat_texture(bytes: PackedByteArray) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(_n, _n, false, Image.FORMAT_RGBA8, bytes))


## How thickly grass may grow (red) and the tone of the ground's form (green, see splat_b's alpha), one pixel per
## sample. `rest`, if given, is awaited every few rows: then this has to be awaited too.
func grass_texture(rest: Callable = Callable()) -> ImageTexture:
	var bytes := PackedByteArray()
	bytes.resize(_n * _n * 2)
	for j in _n:
		for k in range(j * _n, (j + 1) * _n):
			bytes[k * 2] = roundi(grass[k] * 255.0)
			bytes[k * 2 + 1] = splat_b[k * 4 + 3]
		if rest.is_valid() and j % 16 == 15:
			await rest.call()
	return ImageTexture.create_from_image(Image.create_from_data(_n, _n, false, Image.FORMAT_RG8, bytes))


## The water of this level, for what draws more of it (TideView).
func water_material() -> Material:
	return _water_mat()


## The ground of this level, for what wets more of it (TideView).
func terrain_material() -> Material:
	return _terrain_mat()


## One water material for the whole level (see water.gdshader).
func _water_mat() -> Material:
	if _water_material == null:
		if not _shader_ok(WATER_SHADER):
			push_error("[level] water.gdshader does not compile, the water is a plain blue surface")
			var plain := StandardMaterial3D.new()
			plain.albedo_color = Color(0.05, 0.09, 0.11, 0.8)
			plain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			plain.roughness = 0.1
			_water_material = plain
		else:
			var m := ShaderMaterial.new()
			m.shader = WATER_SHADER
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
			# The swell of the sea comes in from the side of the world it lies on.
			if _layout.sea != Vector2.ZERO:
				m.set_shader_parameter("swell_dir", -_layout.sea.normalized())
			_water_material = m
			_give_shore(m)
			_paint_water()
		_water_material.render_priority = Level.WATER_PRIORITY
	return _water_material


## The air of the level (LevelAtmosphere) on the water: its colour, the sky it mirrors and how lively it is.
func show_water(air: Dictionary) -> void:
	_air = air
	_paint_water()


func _paint_water() -> void:
	var m := _water_material as ShaderMaterial
	if m == null or _air.is_empty():
		return
	var murk: Color = _air.water_color
	m.set_shader_parameter("under_color", murk)
	m.set_shader_parameter("shallow_color", Color(murk.r * 0.7, murk.g * 0.56, murk.b * 0.5))
	m.set_shader_parameter("deep_color", Color(murk.r * 0.15, murk.g * 0.14, murk.b * 0.15))
	m.set_shader_parameter("sky_color", _air.sky_horizon)
	m.set_shader_parameter("waves", _air.water_waves)
	m.set_shader_parameter("foam_amount", _air.water_foam)
	m.set_shader_parameter("flow_rate", _air.water_flow)


## True when the shader compiled. Without a renderer (headless) nothing is compiled and it counts as fine; a
## shader the real renderer rejected lists no uniforms.
static func _shader_ok(shader: Shader) -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	return not shader.get_shader_uniform_list().is_empty()
