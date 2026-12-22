class_name LevelScatter
extends Node3D
## Client: the small things that make the ground lush: grass tufts, short ground cover, tall clumps, flowers,
## bushes, pebbles, and the debris round explosion craters. They are MultiMeshes built in chunks of CHUNK metres
## round the local player (on worker threads, instanced a couple per frame) and dropped behind them, so the
## cost stays flat however big the world is. Density comes from TerrainView.grass (dense meadows, sparse
## elsewhere, nothing on rock, in water, in craters, on the target site or under props). Grass has levels of
## detail: every tuft has a rank, and the chunk's grass is split into three MultiMeshes by it: the thin far layer
## shows out to about 70 m, the middle one to 45 m, the dense near one to 25 m (a layer is hidden when its
## chunk is out of range and shrinks away in the shader before that, so nothing pops). Models come from the
## mods' scatter.json (Content.level_scatter) when present, else simple procedural meshes. Purely visual and
## random per client: it never touches the layout.

const CHUNK := 20.0
## Chunks within this many metres of the player are alive; the grass fades out before the edge.
const RADIUS := 76.0
const KEEP_RADIUS := 95.0
const CHUNKS_PER_FRAME := 2
## Chunks computed on the worker threads at the same time.
const MAX_JOBS := 6
## Grass: cell size of the jittered grid (metres).
const GRASS_CELL := 0.45
const COVER_CELL := 0.65
const CLUMP_CELL := 2.2
const FLOWER_CELL := 2.5
const BUSH_CELL := 7.0
const PEBBLE_CELL := 3.0
## Grass levels of detail: the share of the tufts (by rank) in each layer, from the thin far layer to the dense
## near one (cumulative), and how far each layer shows, metres.
const GRASS_RANK := [0.15, 0.48, 1.0]
const GRASS_RANGE := [72.0, 46.0, 27.0]
const COVER_RANGE := 20.0
const CLUMP_RANGE := 62.0
## Pale, sickly flower colours (fallback flowers only; models bring their own).
const FLOWER_COLORS: Array[Color] = [Color(0.78, 0.78, 0.7), Color(0.68, 0.62, 0.34), Color(0.6, 0.48, 0.56), Color(0.48, 0.52, 0.66)]
const KINDS := ["grass", "cover", "clump", "flower", "bush", "pebble", "debris"]

var _layout: LevelGenerator.Layout
var _view: TerrainView
var _seed := 0
## Kind -> Array of Mesh (several variants, picked per instance group).
var _meshes: Dictionary = {}
var _materials: Dictionary = {}
## Chunk key -> Array of [MultiMeshInstance3D, show range in metres].
var _chunks: Dictionary = {}
## Chunk key -> {"task": worker task id, "out": Array the worker fills}, for chunks being computed.
var _pending: Dictionary = {}
var _queue: Array[Vector2i] = []
var _cells_per_side := 0
var _half := 0.0


func setup(layout: LevelGenerator.Layout, view: TerrainView, run_seed: int) -> void:
	_layout = layout
	_view = view
	_seed = run_seed & 0xFFFF
	_half = layout.outer_half()
	_cells_per_side = ceili(_half * 2.0 / CHUNK)
	_load_meshes()


## Moves the centre of the scatter to the player's position `p`: starts computing the chunks round it, builds
## the finished ones, and shows only the detail layers in range.
func follow(p: Vector3) -> void:
	_refresh_queue(p)
	while not _queue.is_empty() and _pending.size() < MAX_JOBS:
		_start_job(_queue.pop_front())
	var built := 0
	for key: Vector2i in _pending.keys():
		if built >= CHUNKS_PER_FRAME:
			break
		var job: Dictionary = _pending[key]
		if not WorkerThreadPool.is_task_completed(job.task):
			continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		_pending.erase(key)
		if _chunk_centre(key).distance_to(Vector2(p.x, p.z)) <= KEEP_RADIUS:
			_instantiate(key, job.out[0])
			built += 1
	_update_detail(p)


## Builds everything round `p` at once (tests; on the calling thread).
func fill(p: Vector3) -> void:
	_finish_jobs()
	_refresh_queue(p)
	while not _queue.is_empty():
		var key: Vector2i = _queue.pop_front()
		_instantiate(key, _compute_chunk(key))
	_update_detail(p)


func instance_count() -> int:
	var total := 0
	for key: Vector2i in _chunks:
		for entry: Array in _chunks[key]:
			total += (entry[0] as MultiMeshInstance3D).multimesh.instance_count
	return total


## Instances that are shown at the moment (inside the range of their detail layer).
func visible_count(p: Vector3) -> int:
	var total := 0
	for key: Vector2i in _chunks:
		var dist := _chunk_centre(key).distance_to(Vector2(p.x, p.z))
		for entry: Array in _chunks[key]:
			if dist - CHUNK * 0.7 < float(entry[1]):
				total += (entry[0] as MultiMeshInstance3D).multimesh.instance_count
	return total


func chunk_count() -> int:
	return _chunks.size()


func _exit_tree() -> void:
	_finish_jobs()


## Waits for the running workers and drops what they made.
func _finish_jobs() -> void:
	for key: Vector2i in _pending:
		WorkerThreadPool.wait_for_task_completion(_pending[key].task)
	_pending.clear()


func _start_job(key: Vector2i) -> void:
	var out: Array = [null]
	var task := WorkerThreadPool.add_task(func() -> void: out[0] = _compute_chunk(key), false, "level scatter")
	_pending[key] = {"task": task, "out": out}


## Hides the detail layers (and whole chunks) that are out of range of the player.
func _update_detail(p: Vector3) -> void:
	for key: Vector2i in _chunks:
		var dist := _chunk_centre(key).distance_to(Vector2(p.x, p.z))
		for entry: Array in _chunks[key]:
			(entry[0] as MultiMeshInstance3D).visible = dist - CHUNK * 0.7 < float(entry[1])


# --- Streaming ---------------------------------------------------------------

func _refresh_queue(p: Vector3) -> void:
	for key: Vector2i in _chunks.keys():
		if _chunk_centre(key).distance_to(Vector2(p.x, p.z)) > KEEP_RADIUS:
			for entry: Array in _chunks[key]:
				(entry[0] as MultiMeshInstance3D).queue_free()
			_chunks.erase(key)
	_queue.clear()
	var reach := int(ceil(RADIUS / CHUNK)) + 1
	var cx0 := floori((p.x + _half) / CHUNK)
	var cz0 := floori((p.z + _half) / CHUNK)
	var found: Array = []
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var key := Vector2i(cx0 + dx, cz0 + dz)
			if key.x < 0 or key.y < 0 or key.x >= _cells_per_side or key.y >= _cells_per_side or _chunks.has(key) \
					or _pending.has(key):
				continue
			var dist := _chunk_centre(key).distance_to(Vector2(p.x, p.z))
			if dist <= RADIUS + CHUNK * 0.5:
				found.append([dist, key])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for f: Array in found:
		_queue.append(f[1])


func _chunk_centre(key: Vector2i) -> Vector2:
	return Vector2(-_half + (key.x + 0.5) * CHUNK, -_half + (key.y + 0.5) * CHUNK)


## The instance data of one chunk (a pure function of the layout and the seed; runs on a worker thread):
## group name -> [mesh, floats (16 per instance), material key, range in metres].
func _compute_chunk(key: Vector2i) -> Dictionary:
	var x0 := -_half + key.x * CHUNK
	var z0 := -_half + key.y * CHUNK
	var groups := {}
	_scatter_grass(x0, z0, groups)
	_scatter_cover(x0, z0, groups)
	_scatter_clumps(x0, z0, groups)
	_scatter_flowers(x0, z0, groups)
	_scatter_bushes(x0, z0, groups)
	_scatter_pebbles(x0, z0, groups)
	_scatter_debris(x0, z0, groups)
	return groups


## Turns the computed groups of a chunk into MultiMeshInstance3Ds.
func _instantiate(key: Vector2i, groups: Dictionary) -> void:
	if _chunks.has(key):
		return
	var x0 := -_half + key.x * CHUNK
	var z0 := -_half + key.y * CHUNK
	var made: Array = []
	for g: String in groups:
		var data: Array = groups[g]
		if data[1].is_empty():
			continue
		made.append([_instance_node(data[0], data[1], data[2], x0, z0), data[3]])
	_chunks[key] = made


## The MultiMeshInstance3D of one group of instances: `buf` holds 16 floats each (transform and colour).
func _instance_node(mesh: Mesh, buf: PackedFloat32Array, kind: String, x0: float, z0: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _materials[kind]
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(x0 - 2.0, -10.0, z0 - 2.0), Vector3(CHUNK + 4.0, 60.0, CHUNK + 4.0))
	add_child(mmi)
	return mmi


## Appends one instance (turned by `yaw`, `h_scale` wide and `v_scale` tall, tinted) to a group.
func _put(groups: Dictionary, group: String, mesh: Mesh, kind: String, p: Vector3, yaw: float, h_scale: float,
		v_scale: float, tint: Color, reach: float = 70.0) -> void:
	if not groups.has(group):
		groups[group] = [mesh, PackedFloat32Array(), kind, reach]
	var buf: PackedFloat32Array = groups[group][1]
	var c := cos(yaw) * h_scale
	var s := sin(yaw) * h_scale
	buf.append_array(PackedFloat32Array([c, 0.0, s, p.x, 0.0, v_scale, 0.0, p.y, -s, 0.0, c, p.z, tint.r, tint.g, tint.b, 1.0]))
	groups[group][1] = buf


## True where nothing may be scattered: water, the target site, outside the terrain.
func _blocked(x: float, z: float) -> bool:
	if absf(x) >= _half - 1.0 or absf(z) >= _half - 1.0:
		return true
	if _layout.is_water(x, z, 0.4):
		return true
	return _layout.target_rect.size != Vector2.ZERO and _layout.target_rect.grow(0.8).has_point(Vector2(x, z))


## Grass density at (x, z) from the terrain view (nearest sample).
func _density(x: float, z: float) -> float:
	var n := _layout.samples()
	var i := clampi(roundi(x + _half), 0, n - 1)
	var j := clampi(roundi(z + _half), 0, n - 1)
	return _view.grass[j * n + i]


func _point(x: float, z: float) -> Vector3:
	return Vector3(x, _layout.terrain_at(x, z), z)


func _rand(ix: int, iz: int, salt: int) -> float:
	return LevelNoise.hash2(ix, iz, _seed * 31 + salt)


## Which detail layer a tuft with this rank (0..1) belongs to.
func _grass_layer(rank: float) -> int:
	for l in GRASS_RANK.size():
		if rank < GRASS_RANK[l]:
			return l
	return GRASS_RANK.size() - 1


func _scatter_grass(x0: float, z0: float, groups: Dictionary) -> void:
	var cells := int(CHUNK / GRASS_CELL)
	var variants: Array = _meshes["grass"]
	var gi := floori(x0 / GRASS_CELL)
	var gj := floori(z0 / GRASS_CELL)
	for j in cells:
		for i in cells:
			var ci := gi + i
			var cj := gj + j
			var x := (ci + _rand(ci, cj, 1)) * GRASS_CELL
			var z := (cj + _rand(ci, cj, 2)) * GRASS_CELL
			var d := _density(x, z)
			if d <= 0.02 or _rand(ci, cj, 3) > d or _blocked(x, z):
				continue
			var variant := int(_rand(ci, cj, 4) * variants.size())
			var layer := _grass_layer(_rand(ci, cj, 14))
			var p := _point(x, z)
			var tall := 0.5 + 0.45 * _rand(ci, cj, 5) * (0.6 + 0.6 * d)
			var shade := 0.85 + 0.3 * _rand(ci, cj, 6)
			_put(groups, "grass%d_%d" % [variant, layer], variants[variant], "grass_%d" % layer, p, _rand(ci, cj, 7) * TAU,
				0.7 + 0.5 * _rand(ci, cj, 8), tall, Color(shade, shade, shade), GRASS_RANGE[layer])
			if d > 0.45 and _rand(ci, cj, 9) < (d - 0.45) * 1.8:
				var x2 := x + (_rand(ci, cj, 10) - 0.5) * GRASS_CELL
				var z2 := z + (_rand(ci, cj, 11) - 0.5) * GRASS_CELL
				if not _blocked(x2, z2):
					_put(groups, "grass%d_%d" % [variant, layer], variants[variant], "grass_%d" % layer, _point(x2, z2),
						_rand(ci, cj, 12) * TAU, 0.6 + 0.4 * _rand(ci, cj, 13), tall * 0.9, Color(shade, shade, shade),
						GRASS_RANGE[layer])


## Short ground cover (grass patches, 40 cm): thick underfoot near the player, also on thin grass, never on
## bare rock or in the water.
func _scatter_cover(x0: float, z0: float, groups: Dictionary) -> void:
	var cells := int(CHUNK / COVER_CELL)
	var variants: Array = _meshes["cover"]
	var gi := floori(x0 / COVER_CELL)
	var gj := floori(z0 / COVER_CELL)
	for j in cells:
		for i in cells:
			var ci := gi + i
			var cj := gj + j
			var x := (ci + _rand(ci, cj, 301)) * COVER_CELL
			var z := (cj + _rand(ci, cj, 302)) * COVER_CELL
			var d := _density(x, z)
			if d <= 0.04 or _rand(ci, cj, 303) > 0.2 + 0.6 * d or _blocked(x, z):
				continue
			var variant := int(_rand(ci, cj, 304) * variants.size())
			var shade := 0.8 + 0.35 * _rand(ci, cj, 305)
			_put(groups, "cover%d" % variant, variants[variant], "cover", _point(x, z), _rand(ci, cj, 306) * TAU,
				0.8 + 0.6 * _rand(ci, cj, 307), 0.7 + 0.6 * _rand(ci, cj, 308), Color(shade, shade, shade), COVER_RANGE)


## Tall clumps of grass (1.5 m), scattered through the thick meadows.
func _scatter_clumps(x0: float, z0: float, groups: Dictionary) -> void:
	var cells := int(CHUNK / CLUMP_CELL)
	var variants: Array = _meshes["clump"]
	var gi := floori(x0 / CLUMP_CELL)
	var gj := floori(z0 / CLUMP_CELL)
	for j in cells:
		for i in cells:
			var ci := gi + i
			var cj := gj + j
			var x := (ci + _rand(ci, cj, 321)) * CLUMP_CELL
			var z := (cj + _rand(ci, cj, 322)) * CLUMP_CELL
			var d := _density(x, z)
			if d < 0.5 or _rand(ci, cj, 323) > (d - 0.4) * 0.8 or _blocked(x, z):
				continue
			var variant := int(_rand(ci, cj, 324) * variants.size())
			var shade := 0.8 + 0.3 * _rand(ci, cj, 325)
			var s := 0.75 + 0.6 * _rand(ci, cj, 326)
			_put(groups, "clump%d" % variant, variants[variant], "clump", _point(x, z), _rand(ci, cj, 327) * TAU,
				s, s * (0.8 + 0.4 * _rand(ci, cj, 328)), Color(shade, shade, shade), CLUMP_RANGE)


func _scatter_flowers(x0: float, z0: float, groups: Dictionary) -> void:
	var cells := int(CHUNK / FLOWER_CELL)
	var gi := floori(x0 / FLOWER_CELL)
	var gj := floori(z0 / FLOWER_CELL)
	var variants: Array = _meshes["flower"]
	for j in cells:
		for i in cells:
			var ci := gi + i
			var cj := gj + j
			var x := (ci + _rand(ci, cj, 21)) * FLOWER_CELL
			var z := (cj + _rand(ci, cj, 22)) * FLOWER_CELL
			var d := _density(x, z)
			if d < 0.45 or _rand(ci, cj, 23) > d * d * 0.9 or _blocked(x, z):
				continue
			# Flowers grow in small clumps of the same colour.
			var variant := int(_rand(ci / 2, cj / 2, 24) * variants.size())
			var count := 3 + int(_rand(ci, cj, 25) * 5.0)
			for k in count:
				var fx := x + (_rand(ci, cj, 30 + k) - 0.5) * 1.6
				var fz := z + (_rand(ci, cj, 50 + k) - 0.5) * 1.6
				if _blocked(fx, fz):
					continue
				_put(groups, "flower%d" % variant, variants[variant], "flower", _point(fx, fz), _rand(ci, cj, 70 + k) * TAU,
					0.8 + 0.5 * _rand(ci, cj, 90 + k), 0.8 + 0.5 * _rand(ci, cj, 110 + k), Color.WHITE)


func _scatter_bushes(x0: float, z0: float, groups: Dictionary) -> void:
	var cells := int(CHUNK / BUSH_CELL) + 1
	var gi := floori(x0 / BUSH_CELL)
	var gj := floori(z0 / BUSH_CELL)
	var variants: Array = _meshes["bush"]
	for j in cells:
		for i in cells:
			var ci := gi + i
			var cj := gj + j
			var x := (ci + _rand(ci, cj, 121)) * BUSH_CELL
			var z := (cj + _rand(ci, cj, 122)) * BUSH_CELL
			if x < x0 or x >= x0 + CHUNK or z < z0 or z >= z0 + CHUNK:
				continue
			var tone := LevelNoise.fbm(x, z, 29.0, 2, _seed + 7)
			if tone < 0.5 or _density(x, z) < 0.2 or _blocked(x, z) or _rand(ci, cj, 123) > 0.8:
				continue
			var variant := int(_rand(ci, cj, 124) * variants.size())
			var s := 0.7 + 0.8 * _rand(ci, cj, 125)
			var shade := 0.8 + 0.4 * _rand(ci, cj, 126)
			_put(groups, "bush%d" % variant, variants[variant], "bush", _point(x, z) - Vector3(0.0, 0.1, 0.0),
				_rand(ci, cj, 127) * TAU, s, s * (0.8 + 0.4 * _rand(ci, cj, 128)), Color(shade, shade, shade))


func _scatter_pebbles(x0: float, z0: float, groups: Dictionary) -> void:
	var cells := int(CHUNK / PEBBLE_CELL) + 1
	var gi := floori(x0 / PEBBLE_CELL)
	var gj := floori(z0 / PEBBLE_CELL)
	var variants: Array = _meshes["pebble"]
	for j in cells:
		for i in cells:
			var ci := gi + i
			var cj := gj + j
			var x := (ci + _rand(ci, cj, 141)) * PEBBLE_CELL
			var z := (cj + _rand(ci, cj, 142)) * PEBBLE_CELL
			if x < x0 or x >= x0 + CHUNK or z < z0 or z >= z0 + CHUNK or _blocked(x, z):
				continue
			# More where the grass is thin (bare patches, slopes, shores).
			var chance := 0.18 + 0.5 * (1.0 - _density(x, z))
			if _rand(ci, cj, 143) > chance:
				continue
			var count := 1 + int(_rand(ci, cj, 144) * 4.0)
			for k in count:
				var px := x + (_rand(ci, cj, 150 + k) - 0.5) * 1.2
				var pz := z + (_rand(ci, cj, 160 + k) - 0.5) * 1.2
				if _blocked(px, pz):
					continue
				var variant := int(_rand(ci, cj, 170 + k) * variants.size())
				var s := 0.08 + 0.2 * _rand(ci, cj, 180 + k) * _rand(ci, cj, 181 + k)
				var shade := 0.7 + 0.5 * _rand(ci, cj, 190 + k)
				_put(groups, "pebble%d" % variant, variants[variant], "pebble", _point(px, pz) - Vector3(0.0, s * 0.3, 0.0),
					_rand(ci, cj, 200 + k) * TAU, s, s * 0.7, Color(shade, shade, shade))


## Shards and burnt lumps in and round every crater whose centre lies in this chunk.
func _scatter_debris(x0: float, z0: float, groups: Dictionary) -> void:
	var variants: Array = _meshes["debris"]
	for idx in _layout.craters.size():
		var c := _layout.craters[idx]
		if c.x < x0 or c.x >= x0 + CHUNK or c.y < z0 or c.y >= z0 + CHUNK:
			continue
		var count := int(c.z * 8.0)
		for k in count:
			var a := _rand(idx, k, 220) * TAU
			var rr := c.z * (0.15 + 1.25 * sqrt(_rand(idx, k, 221)))
			var px := c.x + cos(a) * rr
			var pz := c.y + sin(a) * rr
			if _blocked(px, pz):
				continue
			var variant := int(_rand(idx, k, 222) * variants.size())
			var s := 0.12 + 0.35 * _rand(idx, k, 223) * _rand(idx, k, 224)
			var shade := 0.6 + 0.6 * _rand(idx, k, 225)
			_put(groups, "debris%d" % variant, variants[variant], "debris", _point(px, pz) - Vector3(0.0, s * 0.2, 0.0),
				_rand(idx, k, 226) * TAU, s, s * (0.5 + _rand(idx, k, 227)), Color(shade, shade, shade))


# --- Meshes ------------------------------------------------------------------

## Fills _meshes and _materials from the mods' models, falling back to procedural ones per kind. The "grass"
## entries named grass_patch_* are short ground cover and grass_clump_* tall clumps (kinds "cover" and "clump"
## of scatter.json work too).
func _load_meshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var found := {}
	for kind: String in KINDS:
		found[kind] = []
	for kind: String in Content.level_scatter:
		for path: String in Content.level_scatter[kind]:
			var target := kind
			var name := path.get_file()
			if kind == "grass" and name.begins_with("grass_patch"):
				target = "cover"
			elif kind == "grass" and name.begins_with("grass_clump"):
				target = "clump"
			if not found.has(target):
				continue
			var mesh := _mesh_from_model(path)
			if mesh:
				found[target].append(mesh)
	for kind: String in KINDS:
		var list: Array = found[kind]
		if list.is_empty():
			list = _procedural(kind, rng)
		_meshes[kind] = list
	for layer in GRASS_RANGE.size():
		_materials["grass_%d" % layer] = _grass_material(0.22, GRASS_RANGE[layer] - 12.0, GRASS_RANGE[layer])
	_materials["cover"] = _grass_material(0.12, COVER_RANGE - 7.0, COVER_RANGE)
	_materials["clump"] = _grass_material(0.2, CLUMP_RANGE - 12.0, CLUMP_RANGE)
	_materials["flower"] = _grass_material(0.12, 52.0, 70.0)
	_materials["bush"] = _grass_material(0.03, 52.0, 70.0)
	_materials["pebble"] = _plain_material()
	_materials["debris"] = _plain_material()


func _mesh_from_model(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		push_warning("[level] no scatter model %s" % path)
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var root := scene.instantiate()
	var found: Mesh = null
	var stack: Array[Node] = [root]
	while not stack.is_empty() and found == null:
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and (node as MeshInstance3D).mesh:
			found = (node as MeshInstance3D).mesh
		stack.append_array(node.get_children())
	root.free()
	return found


func _grass_material(sway: float, fade_start: float, fade_end: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/client/grass.gdshader")
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("fade_start", fade_start)
	m.set_shader_parameter("fade_end", fade_end)
	return m


func _plain_material() -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.vertex_color_use_as_albedo = true
	s.vertex_color_is_srgb = false
	s.roughness = 1.0
	s.metallic_specular = 0.0
	return s


func _procedural(kind: String, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	match kind:
		"grass":
			for v in 3:
				out.append(_tuft(rng, 4 + v, 0.8 + 0.2 * v))
		"cover":
			for v in 2:
				out.append(_tuft(rng, 3, 0.16 + 0.04 * v))
		"clump":
			for v in 2:
				out.append(_tuft(rng, 9, 1.3 + 0.3 * v))
		"flower":
			for c in FLOWER_COLORS:
				out.append(_flower(c))
		"bush":
			for v in 2:
				out.append(_blob(rng, Color(0.08, 0.13, 0.07), Color(0.24, 0.3, 0.14), 0.8, 1.0))
		"pebble":
			for v in 3:
				out.append(_blob(rng, Color(0.25, 0.26, 0.28), Color(0.45, 0.46, 0.48), 1.0, 0.5))
		"debris":
			for v in 3:
				out.append(_blob(rng, Color(0.05, 0.045, 0.045), Color(0.2, 0.17, 0.15), 1.0, 1.0, true))
	return out


## A tuft: `blades` tapering blades round a point, bent outward, dark at the root and light at the tip.
func _tuft(rng: RandomNumberGenerator, blades: int, height: float) -> ArrayMesh:
	var st := _Builder.new()
	var root := Color(0.07, 0.1, 0.05)
	var tip := Color(0.33, 0.4, 0.17)
	for b in blades:
		var yaw := TAU * b / blades + rng.randf() * 0.6
		var lean := 0.12 + 0.2 * rng.randf()
		var h := height * (0.7 + 0.5 * rng.randf())
		var dir := Vector3(cos(yaw), 0.0, sin(yaw))
		var side := Vector3(-dir.z, 0.0, dir.x) * 0.035
		var base := dir * 0.04
		var mid := base + dir * lean * 0.4 + Vector3(0.0, h * 0.55, 0.0)
		var top := base + dir * lean + Vector3(0.0, h, 0.0)
		var cmid := root.lerp(tip, 0.5)
		st.tri(base - side, base + side, mid - side * 0.7, root, root, cmid)
		st.tri(base + side, mid + side * 0.7, mid - side * 0.7, root, cmid, cmid)
		st.tri(mid - side * 0.7, mid + side * 0.7, top, cmid, cmid, tip)
	return st.mesh()


## A flower: a thin stem and a head of four petals round a centre, in the given colour.
func _flower(color: Color) -> ArrayMesh:
	var st := _Builder.new()
	var stem := Color(0.16, 0.24, 0.1)
	var h := 0.42
	var w := 0.012
	st.tri(Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(0, h, 0), stem, stem, stem)
	st.tri(Vector3(0, 0, -w), Vector3(0, 0, w), Vector3(0, h, 0), stem, stem, stem)
	var heart := Color(0.6, 0.5, 0.2)
	var top := Vector3(0.0, h, 0.0)
	for k in 5:
		var a := TAU * k / 5.0
		var a2 := TAU * (k + 1) / 5.0
		var p1 := top + Vector3(cos(a) * 0.075, 0.03, sin(a) * 0.075)
		var p2 := top + Vector3(cos(a2) * 0.075, 0.03, sin(a2) * 0.075)
		st.tri(top + Vector3(0, 0.02, 0), p1, p2, heart, color, color)
	return st.mesh()


## A lumpy low-poly blob (an icosahedron with jittered corners), `rough` of it shattered into sharp points
## when `shard`; dark at the bottom and light at the top.
func _blob(rng: RandomNumberGenerator, low: Color, high: Color, width: float, height: float, shard: bool = false) -> ArrayMesh:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var corners: Array[Vector3] = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6],
		[7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var pts: Array[Vector3] = []
	for c in corners:
		var jitter := 0.75 + (0.9 if shard else 0.4) * rng.randf()
		var v := c.normalized() * jitter
		pts.append(Vector3(v.x * width, maxf(v.y, -0.2 if not shard else 0.0) * height + 0.4 * height, v.z * width) * 0.5)
	var st := _Builder.new()
	for f: Array in faces:
		var a := pts[f[0]]
		var b := pts[f[1]]
		var c := pts[f[2]]
		var shade := rng.randf() * 0.25
		st.tri(a, b, c, low.lerp(high, clampf(a.y / (0.6 * height) + shade, 0.0, 1.0)),
			low.lerp(high, clampf(b.y / (0.6 * height) + shade, 0.0, 1.0)), low.lerp(high, clampf(c.y / (0.6 * height) + shade, 0.0, 1.0)))
	return st.mesh()


## Collects coloured triangles and turns them into an ArrayMesh with flat normals (up for the grass).
class _Builder:
	extends RefCounted
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var normals := PackedVector3Array()

	func tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
		var n := (b - a).cross(c - a)
		n = n.normalized() if n.length() > 0.00001 else Vector3.UP
		# Facing outward means counter-clockwise seen from outside; Godot wants clockwise, so swap b and c.
		verts.append_array(PackedVector3Array([a, c, b]))
		cols.append_array(PackedColorArray([ca.srgb_to_linear(), cc.srgb_to_linear(), cb.srgb_to_linear()]))
		normals.append_array(PackedVector3Array([n, n, n]))

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = cols
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return m
