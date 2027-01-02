class_name LevelScatter
extends Node3D
## Client: the small things that cover the ground: the carpet of grass, flowers, bushes, pebbles, and the debris
## round explosion craters. They are MultiMeshes built in chunks of CHUNK metres round the local player (on worker
## threads, instanced a couple per frame) and dropped behind them, so the cost stays flat however big the world is.
##
## The grass is one carpet made of tufts: square patches of PATCH metres, sheared to the slope they lie on, full of
## blades that belong to tufts (see _tufts): those of a tuft share a tone and a height and lean out of its middle,
## and where grass is thin whole tufts are left, not single hairs. The shader (grass.gdshader) decides blade by blade whether it grows, from the
## density map of TerrainView (dense meadows, sparse elsewhere, nothing on rock, in water, in craters, on the target
## site or under props), so patches have no visible edge. There are three layers of detail over each other (see
## GRASS): many thin blades near the player, fewer and wider ones further out; blades end one by one with the
## distance, so nothing pops.
##
## The other models come from the mods' scatter.json (Content.level_scatter) when present, else simple procedural
## meshes. Purely visual and random per client: it never touches the layout.

const CHUNK := 20.0
## Chunks within this many metres of the player are alive; the grass fades out before the edge.
const RADIUS := 82.0
const KEEP_RADIUS := 100.0
const CHUNKS_PER_FRAME := 2
## Chunks computed on the worker threads at the same time.
const MAX_JOBS := 6
## Side of a patch of grass, metres (a whole number of them fits a chunk).
const PATCH := 1.25
## The layers of the carpet, from the far one to the near one: blades per square metre, blade width (m), segments of
## a blade, and the distances between which its blades end. "tile": the layer of a chunk is cut into squares of this
## side (m), each shown only while some of its blades can be: the near layer's blades end at 16 m, and drawn by whole
## chunks most of its vertices would belong to blades that have ended.
const GRASS := [
	{"blades": 16.0, "width": 0.075, "segments": 1, "from": 38.0, "to": 82.0},
	{"blades": 44.0, "width": 0.045, "segments": 2, "from": 16.0, "to": 40.0},
	{"blades": 90.0, "width": 0.03, "segments": 3, "from": 7.0, "to": 16.0, "tile": 10.0},
]
## Metres by which the camera may be nearer to a tile of grass than the player the tiles are chosen round.
const CAMERA_SLACK := 4.0
## Metres the player moves before the layers in range are told anew.
const DETAIL_STEP := 0.5
## Different patches of every layer, so the same blades do not repeat side by side.
const PATCH_VARIANTS := 3
## Tufts along the side of a patch, and how far its blades are pulled to the middle of their tuft (0..1).
const TUFTS := 3
const TUFT_PULL := 0.35
const FLOWER_CELL := 4.5
const BUSH_CELL := 9.0
const PEBBLE_CELL := 3.0
const DRIFT_CELL := 2.5
## Pale, sickly flower colours (fallback flowers only; models bring their own).
const FLOWER_COLORS: Array[Color] = [Color(0.78, 0.78, 0.7), Color(0.68, 0.62, 0.34), Color(0.6, 0.48, 0.56), Color(0.48, 0.52, 0.66)]
const KINDS := ["flower", "bush", "pebble", "debris"]

var _layout: LevelGenerator.Layout
var _view: TerrainView
var _seed := 0
## Kind -> Array of Mesh (several variants, picked per instance group).
var _meshes: Dictionary = {}
var _materials: Dictionary = {}
## What the grass shader reads of the terrain: how thickly it grows, and the kinds of ground.
var _density_map: ImageTexture
var _ground_map: ImageTexture
## Chunk key -> Array of [MultiMeshInstance3D, show range in metres].
var _chunks: Dictionary = {}
## Chunk key -> {"task": worker task id, "out": Array the worker fills}, for chunks being computed.
var _pending: Dictionary = {}
var _queue: Array[Vector2i] = []
var _cells_per_side := 0
var _half := 0.0
## The graphics settings the scatter is built for (see configure): shares of the grass blades and of the other
## things, and of the distance they reach.
var _grass_share := 1.0
var _other_share := 1.0
var _reach := 1.0
## Where the player was when the layers in range were last told.
var _detail_at := Vector3.INF
var _bare := 0.0 # how thickly flowers and bushes stand where no grass grows (atmosphere "bare_growth")
var _clumps := 0.0


## `rest`, if given, is awaited between one mesh and the next and may let a frame be drawn: then this has to be
## awaited too (a level loading behind the screen), and nothing else may be asked of the scatter before it answers.
func setup(layout: LevelGenerator.Layout, view: TerrainView, run_seed: int, rest: Callable = Callable()) -> void:
	_layout = layout
	_view = view
	_seed = run_seed & 0xFFFF
	_half = layout.outer_half()
	_cells_per_side = ceili(_half * 2.0 / CHUNK)
	_read_settings()
	_bare = GroundColors.bare_growth
	await _load_meshes(rest)


## Takes the graphics settings; if they changed, drops everything, to be built again over the next frames.
func configure() -> void:
	if [_grass_share, _other_share, _reach, _clumps] == _wanted():
		return
	# Workers read the shares: none may run while they change.
	_finish_jobs()
	for key: Vector2i in _chunks:
		for entry: Array in _chunks[key]:
			(entry[0] as MultiMeshInstance3D).queue_free()
	_chunks.clear()
	_queue.clear()
	_read_settings()
	_load_meshes()


func _wanted() -> Array:
	return [float(Settings.values.grass_density), float(Settings.values.scatter_density),
		float(Settings.values.detail_distance), GroundColors.clumps()]


func _read_settings() -> void:
	var wanted := _wanted()
	_grass_share = wanted[0]
	_other_share = wanted[1]
	_reach = wanted[2]
	_clumps = wanted[3]


func _radius() -> float:
	return RADIUS * _reach


## Chunks further than this are dropped.
func _keep_radius() -> float:
	return _radius() + KEEP_RADIUS - RADIUS


## Moves the centre of the scatter to the player's position `p`: starts computing the chunks round it, builds
## the finished ones, and shows only the detail layers in range.
func follow(p: Vector3) -> void:
	GroundMarks.flush()
	for l in GRASS.size():
		(_materials["grass%d" % l] as ShaderMaterial).set_shader_parameter("press_now", GroundMarks.now())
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
		if _chunk_centre(key).distance_to(Vector2(p.x, p.z)) <= _keep_radius():
			_instantiate(key, job.out[0])
			built += 1
	if built > 0 or p.distance_squared_to(_detail_at) > DETAIL_STEP * DETAIL_STEP:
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
			if _shown(entry, dist, p):
				total += (entry[0] as MultiMeshInstance3D).multimesh.instance_count
	return total


## Where up to `limit` of the bushes and flowers built within `reach` of `p` stand, for what lives among them.
func plants_near(p: Vector3, reach: float, limit: int) -> PackedVector3Array:
	var found := PackedVector3Array()
	for key: Vector2i in _chunks:
		if _chunk_centre(key).distance_to(Vector2(p.x, p.z)) > reach + CHUNK * 0.7:
			continue
		for entry: Array in _chunks[key]:
			var mmi: MultiMeshInstance3D = entry[0]
			if mmi.material_override != _materials["bush"] and mmi.material_override != _materials["flower"]:
				continue
			var multi := mmi.multimesh
			for i in range(0, multi.instance_count, 5):
				var at := multi.get_instance_transform(i).origin
				if at.distance_squared_to(p) <= reach * reach:
					found.append(at)
	# Spread over what there is, not the first chunk's.
	if found.size() <= limit:
		return found
	var some := PackedVector3Array()
	for i in limit:
		some.append(found[i * found.size() / limit])
	return some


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


## Hides the detail layers (and whole chunks and tiles) that are out of range of the player.
func _update_detail(p: Vector3) -> void:
	_detail_at = p
	for key: Vector2i in _chunks:
		var dist := _chunk_centre(key).distance_to(Vector2(p.x, p.z))
		for entry: Array in _chunks[key]:
			(entry[0] as MultiMeshInstance3D).visible = _shown(entry, dist, p)


## Whether an entry of _chunks, of a chunk whose middle is `far` from the player at `p`, has anything in range.
func _shown(entry: Array, far: float, p: Vector3) -> bool:
	var reach := float(entry[1])
	if entry.size() < 3:
		return far - CHUNK * 0.7 < reach
	reach += CAMERA_SLACK
	# No tile of a chunk this far can be in range (half its diagonal is under 0.71 of its side).
	if far - CHUNK * 0.71 >= reach:
		return false
	var tile: Rect2 = entry[2]
	var at := Vector2(p.x, p.z)
	return at.distance_squared_to(at.clamp(tile.position, tile.end)) < reach * reach


# --- Streaming ---------------------------------------------------------------

func _refresh_queue(p: Vector3) -> void:
	for key: Vector2i in _chunks.keys():
		if _chunk_centre(key).distance_to(Vector2(p.x, p.z)) > _keep_radius():
			for entry: Array in _chunks[key]:
				(entry[0] as MultiMeshInstance3D).queue_free()
			_chunks.erase(key)
	_queue.clear()
	var reach := int(ceil(_radius() / CHUNK)) + 1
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
			if dist <= _radius() + CHUNK * 0.5:
				found.append([dist, key])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for f: Array in found:
		_queue.append(f[1])


func _chunk_centre(key: Vector2i) -> Vector2:
	return Vector2(-_half + (key.x + 0.5) * CHUNK, -_half + (key.y + 0.5) * CHUNK)


## The instance data of one chunk (a pure function of the layout and the seed; runs on a worker thread):
## group name -> [mesh, floats (16 per instance), material key, range in metres, and for a tile of grass its square].
func _compute_chunk(key: Vector2i) -> Dictionary:
	var x0 := -_half + key.x * CHUNK
	var z0 := -_half + key.y * CHUNK
	var groups := {}
	_scatter_grass(x0, z0, groups)
	_scatter_flowers(x0, z0, groups)
	_scatter_drifts(x0, z0, groups)
	_scatter_bushes(x0, z0, groups)
	_scatter_pebbles(x0, z0, groups)
	_scatter_debris(x0, z0, groups)
	_thin(groups)
	return groups


## Leaves the "scatter density" share of everything but the grass, spread evenly, and brings the ranges in.
func _thin(groups: Dictionary) -> void:
	for g: String in groups:
		if g.begins_with("grass"):
			continue
		var data: Array = groups[g]
		data[3] = float(data[3]) * _reach
		if _other_share >= 1.0:
			continue
		var buf: PackedFloat32Array = data[1]
		var kept := PackedFloat32Array()
		for i in buf.size() >> 4:
			if floori((i + 1) * _other_share + 0.5) > floori(i * _other_share + 0.5):
				kept.append_array(buf.slice(i * 16, i * 16 + 16))
		data[1] = kept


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
		if data.size() > 4:
			var tile: Rect2 = data[4]
			made.append([_instance_node(data[0], data[1], data[2], tile), data[3], tile])
		else:
			made.append([_instance_node(data[0], data[1], data[2], Rect2(x0, z0, CHUNK, CHUNK)), data[3]])
	_chunks[key] = made


## The MultiMeshInstance3D of one group of instances in the square `area`: `buf` holds 16 floats each (transform
## and colour).
func _instance_node(mesh: Mesh, buf: PackedFloat32Array, kind: String, area: Rect2) -> MultiMeshInstance3D:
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
	mmi.custom_aabb = AABB(Vector3(area.position.x - 2.0, -10.0, area.position.y - 2.0),
		Vector3(area.size.x + 4.0, 60.0, area.size.y + 4.0))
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


## True where nothing may be scattered: water, the target site, outside the terrain, a void and its edge.
func _blocked(x: float, z: float) -> bool:
	if absf(x) >= _half - 1.0 or absf(z) >= _half - 1.0:
		return true
	if _layout.is_water(x, z, 0.4) or not _layout.is_firm(x, z, 0.6):
		return true
	# Over a void, what a level calls bare is stone to the last pebble.
	if _layout.has_abyss() and _is_bare(x, z):
		return true
	return _layout.target_rect.size != Vector2.ZERO and _layout.target_rect.grow(0.8).has_point(Vector2(x, z))


func _is_bare(x: float, z: float) -> bool:
	var bare: PackedByteArray = _layout.get_meta(LevelGenerator.BARE, PackedByteArray())
	var k := _sample(x, z)
	return k < bare.size() and bare[k] != 0


## How thickly flowers and bushes may stand at (x, z): as the grass does, and on bare ground in patches of its own
## where the planet asks for that.
func _growth(x: float, z: float) -> float:
	var d := _density(x, z)
	var k := _sample(x, z)
	if d < _bare and LevelNoise.fbm(x, z, 23.0, 2, _seed + 9) > 0.53 and _view.covered[k] == 0 and _view.paving[k] < 0.2:
		return _bare
	return d


## Grass density at (x, z) from the terrain view (nearest sample).
func _density(x: float, z: float) -> float:
	return _view.grass[_sample(x, z)]


## The terrain sample nearest to (x, z).
func _sample(x: float, z: float) -> int:
	var n := _layout.samples()
	return clampi(roundi(z + _half), 0, n - 1) * n + clampi(roundi(x + _half), 0, n - 1)


func _point(x: float, z: float) -> Vector3:
	return Vector3(x, _layout.terrain_at(x, z), z)


func _rand(ix: int, iz: int, salt: int) -> float:
	return LevelNoise.hash2(ix, iz, _seed * 31 + salt)


## The carpet: every patch of the chunk where any grass grows, in all three layers. A patch is turned by a
## multiple of 90 degrees and sheared along the slope under it, so its blades stand upright on the ground.
func _scatter_grass(x0: float, z0: float, groups: Dictionary) -> void:
	if _grass_share <= 0.0:
		return
	var cells := roundi(CHUNK / PATCH)
	for j in cells:
		for i in cells:
			var x := x0 + (i + 0.5) * PATCH
			var z := z0 + (j + 0.5) * PATCH
			if not _any_grass(x, z):
				continue
			var ci := floori(x / PATCH)
			var cj := floori(z / PATCH)
			var q := PATCH * 0.5
			var hw := _layout.terrain_at(x - q, z)
			var he := _layout.terrain_at(x + q, z)
			var hn := _layout.terrain_at(x, z - q)
			var hs := _layout.terrain_at(x, z + q)
			var gx := (he - hw) / PATCH
			var gz := (hs - hn) / PATCH
			# Between the middle and the edges, sunk a little: no blade hangs over a dip.
			var y := (hw + he + hn + hs) * 0.125 + _layout.terrain_at(x, z) * 0.5 - 0.015
			# The same in every layer, so their tufts stand on the same spots.
			var turn := int(_rand(ci, cj, 1) * 4.0)
			var c: float = [1.0, 0.0, -1.0, 0.0][turn]
			var s: float = [0.0, 1.0, 0.0, -1.0][turn]
			var variant := int(_rand(ci, cj, 11) * PATCH_VARIANTS)
			for l in GRASS.size():
				var group := "grass%d_%d" % [l, variant]
				var tile: float = GRASS[l].get("tile", 0.0)
				var square := Vector2i.ZERO
				if tile > 0.0:
					square = Vector2i(floori((x - x0) / tile), floori((z - z0) / tile))
					group += "_%d_%d" % [square.x, square.y]
				if not groups.has(group):
					groups[group] = [_meshes["grass%d" % l][variant], PackedFloat32Array(), "grass%d" % l, float(GRASS[l].to) * _reach]
					if tile > 0.0:
						groups[group].append(Rect2(Vector2(x0, z0) + Vector2(square) * tile, Vector2(tile, tile)))
				var buf: PackedFloat32Array = groups[group][1]
				buf.append_array(PackedFloat32Array([c, 0.0, s, x, gx * c - gz * s, 1.0, gx * s + gz * c, y, -s, 0.0, c, z,
					1.0, 1.0, 1.0, 1.0]))
				groups[group][1] = buf


## True when grass may grow somewhere on the patch round (x, z).
func _any_grass(x: float, z: float) -> bool:
	for dz: float in [-0.6, 0.6]:
		for dx: float in [-0.6, 0.6]:
			if _density(x + dx, z + dz) > 0.02:
				return true
	return false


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
			var d := _growth(x, z)
			if d < 0.6 or _rand(ci, cj, 23) > d * d * 0.55 or _blocked(x, z):
				continue
			# Flowers grow in small clumps of the same colour.
			var variant := int(_rand(int(ci / 2.0), int(cj / 2.0), 24) * variants.size())
			var count := 2 + int(_rand(ci, cj, 25) * 4.0)
			for k in count:
				var fx := x + (_rand(ci, cj, 30 + k) - 0.5) * 3.2
				var fz := z + (_rand(ci, cj, 50 + k) - 0.5) * 3.2
				if _blocked(fx, fz):
					continue
				_put(groups, "flower%d" % variant, variants[variant], "flower", _point(fx, fz), _rand(ci, cj, 70 + k) * TAU,
					0.8 + 0.5 * _rand(ci, cj, 90 + k), 0.8 + 0.5 * _rand(ci, cj, 110 + k), Color.WHITE)


## Small cold flowers in drifts: here and there a few metres of meadow are sown thick with one pale kind.
func _scatter_drifts(x0: float, z0: float, groups: Dictionary) -> void:
	if _clumps <= 0.0:
		return
	var cells := roundi(CHUNK / DRIFT_CELL)
	var variants: Array = _meshes["flower"]
	for j in cells:
		for i in cells:
			var x := x0 + (i + _rand(i + int(x0), j + int(z0), 231)) * DRIFT_CELL
			var z := z0 + (j + _rand(i + int(x0), j + int(z0), 232)) * DRIFT_CELL
			var drift := _vnoise(Vector2(x, z) * 0.075 + Vector2(19.0, 19.0))
			if drift < 0.73 or _density(x, z) < 0.3 or _blocked(x, z):
				continue
			# One kind to a drift: the pale or the ash-blue.
			var variant := 0 if _vnoise(Vector2(x, z) * 0.03) < 0.5 else variants.size() - 1
			var count := int((drift - 0.7) * 40.0)
			for k in count:
				var fx := x + (_rand(i + int(x0), j + int(z0), 240 + k) - 0.5) * DRIFT_CELL * 1.3
				var fz := z + (_rand(i + int(x0), j + int(z0), 260 + k) - 0.5) * DRIFT_CELL * 1.3
				if _blocked(fx, fz):
					continue
				_put(groups, "flower%d" % variant, variants[variant], "flower", _point(fx, fz),
					_rand(k, i + j, 280) * TAU, 0.55 + 0.35 * _rand(k, i, 281), 0.6 + 0.3 * _rand(k, j, 282), Color.WHITE)


## The value noise of meadow.gdshaderinc, so that what is placed here lies on the patches the shaders draw.
static func _vnoise(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector2(3.0, 3.0) - 2.0 * f)
	return lerpf(lerpf(_hash12(i), _hash12(i + Vector2(1, 0)), f.x),
		lerpf(_hash12(i + Vector2(0, 1)), _hash12(i + Vector2(1, 1)), f.x), f.y)


static func _hash12(p: Vector2) -> float:
	var p3 := Vector3(p.x, p.y, p.x) * 0.1031
	p3 -= p3.floor()
	var d := p3.dot(Vector3(p3.y, p3.z, p3.x) + Vector3(33.33, 33.33, 33.33))
	p3 += Vector3(d, d, d)
	return fposmod((p3.x + p3.y) * p3.z, 1.0)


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
			if tone < 0.5 or _growth(x, z) < 0.2 or _blocked(x, z) or _rand(ci, cj, 123) > 0.8:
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
			# Bare patches (meadow_clumps in the shaders) are strewn with bigger stones.
			var bare := smoothstep(0.69, 0.76, _vnoise(Vector2(x, z) * 0.13 + Vector2(33, 33)) * 0.8
				+ _vnoise(Vector2(x, z) * 0.8 + Vector2(5, 5)) * 0.2) * _clumps
			chance += bare
			if _rand(ci, cj, 143) > chance:
				continue
			var count := 1 + int(_rand(ci, cj, 144) * 4.0)
			for k in count:
				var px := x + (_rand(ci, cj, 150 + k) - 0.5) * 1.2
				var pz := z + (_rand(ci, cj, 160 + k) - 0.5) * 1.2
				if _blocked(px, pz):
					continue
				var variant := int(_rand(ci, cj, 170 + k) * variants.size())
				var s := (0.08 + 0.2 * _rand(ci, cj, 180 + k) * _rand(ci, cj, 181 + k)) * (1.0 + 1.2 * bare)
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

## Fills _meshes and _materials: the grass is made here, the other kinds come from the mods' models, or are
## procedural when there are none.
func _load_meshes(rest: Callable = Callable()) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var tufts: Array = []
	for v in PATCH_VARIANTS:
		tufts.append(_tufts(rng))
	if _density_map == null:
		_density_map = await _view.grass_texture(rest)
		_ground_map = _view.splat_texture(_view.splat_a)
	for l in GRASS.size():
		var list: Array = []
		for v in PATCH_VARIANTS:
			list.append(_patch_mesh(rng, GRASS[l], tufts[v]))
			if rest.is_valid():
				await rest.call()
		_meshes["grass%d" % l] = list
		_materials["grass%d" % l] = _grass_material(GRASS[l])
		if rest.is_valid():
			await rest.call()
	for kind: String in KINDS:
		var found: Array = []
		for path: String in PlanetDef.dress("scatter").get(kind, []):
			var mesh := _mesh_from_model(path)
			if mesh:
				found.append(mesh)
		_meshes[kind] = _procedural(kind, rng) if found.is_empty() else found
		if rest.is_valid():
			await rest.call()
	_materials["flower"] = _plant_material(0.12, 40.0 * _reach, 58.0 * _reach)
	_materials["bush"] = _plant_material(0.03, 58.0 * _reach, 76.0 * _reach)
	_materials["pebble"] = _plain_material()
	_materials["debris"] = _plain_material()


## The tufts of a patch, one in every cell of a jittered grid: [middle, tone, rank, height], the last three 0..1.
func _tufts(rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var cell := PATCH / TUFTS
	for j in TUFTS:
		for i in TUFTS:
			out.append([Vector2((i + rng.randf_range(0.15, 0.85)) * cell, (j + rng.randf_range(0.15, 0.85)) * cell)
				- Vector2.ONE * PATCH * 0.5, rng.randf(), rng.randf(), rng.randf()])
	return out


## A square of the carpet: blades of the given tufts, each bent mostly out of its own. What the shader needs of a
## blade is in the vertices: UV its root, UV2 its rank and the height along it, COLOR its tone and phase.
func _patch_mesh(rng: RandomNumberGenerator, layer: Dictionary, tufts: Array) -> ArrayMesh:
	# Fewer blades are drawn wider, so the ground does not look bald.
	var widen := clampf(1.0 / sqrt(maxf(_grass_share, 0.01)), 1.0, 1.8)
	var side := maxi(1, ceili(sqrt(float(layer.blades) * _grass_share) * PATCH))
	var cell := PATCH / side
	var segments: int = layer.segments
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	var roots := PackedVector2Array()
	var marks := PackedVector2Array()
	var index := PackedInt32Array()
	for j in side:
		for i in side:
			var root := Vector3((i + rng.randf()) * cell - PATCH * 0.5, 0.0, (j + rng.randf()) * cell - PATCH * 0.5)
			# The nearest tuft, over the edges of the patch too: patches repeat side by side.
			var tuft: Array = tufts[0]
			var away := Vector2(INF, INF)
			for t: Array in tufts:
				var d := Vector2(root.x, root.z) - (t[0] as Vector2)
				d -= (d / PATCH).round() * PATCH
				if d.length_squared() < away.length_squared():
					away = d
					tuft = t
			root -= Vector3(away.x, 0.0, away.y) * TUFT_PULL
			var out_of := clampf(away.length() / (PATCH / TUFTS * 0.6), 0.0, 1.0)
			var yaw := away.angle() + rng.randf_range(-1.0, 1.0) * lerpf(PI, 0.7, out_of)
			var lean := Vector3(cos(yaw), 0.0, sin(yaw))
			var twist := yaw + PI * 0.5 + rng.randf_range(-0.7, 0.7)
			var across := Vector3(cos(twist), 0.0, sin(twist)) * float(layer.width) * widen * rng.randf_range(0.7, 1.25)
			# Tall in the middle of a tuft, short and lying further over at its edge.
			var height := lerpf(0.34, 0.8, float(tuft[3]) * float(tuft[3])) * lerpf(1.1, 0.65, out_of) * rng.randf_range(0.7, 1.15)
			var bend := height * (lerpf(0.1, 0.35, out_of) + rng.randf_range(0.0, 0.2))
			# Low ranks are common: where grass is half as thick, most tufts still stand.
			var mark := pow(lerpf(float(tuft[2]), rng.randf(), 0.3), 1.6)
			var tone := Color(lerpf(float(tuft[1]), rng.randf(), 0.35), rng.randf(), 0.0)
			var first := verts.size()
			for k in segments + 1:
				var t := float(k) / segments
				var mid := root + lean * bend * t * t + Vector3(0.0, height * (t - 0.22 * t * t * bend / height), 0.0)
				var half := across * 0.5 * (1.0 - 0.75 * t * t)
				var row: Array[Vector3] = [mid]
				if k < segments:
					row = [mid - half, mid + half]
				for p in row:
					verts.append(p)
					# Not used: the shader lights a blade as the ground under it.
					normals.append(Vector3.UP)
					cols.append(tone)
					roots.append(Vector2(root.x, root.z))
					marks.append(Vector2(mark, t))
			for k in segments:
				var a := first + k * 2
				if k < segments - 1:
					index.append_array(PackedInt32Array([a, a + 1, a + 3, a, a + 3, a + 2]))
				else:
					index.append_array(PackedInt32Array([a, a + 1, a + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = roots
	arrays[Mesh.ARRAY_TEX_UV2] = marks
	arrays[Mesh.ARRAY_INDEX] = index
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _mesh_from_model(path: String) -> Mesh:
	var scene := ModFiles.scene(path)
	if scene == null:
		push_warning("[level] no scatter model %s" % path)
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


func _grass_material(layer: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/client/grass.gdshader")
	m.set_shader_parameter("density_tex", _density_map)
	m.set_shader_parameter("splat_a", _ground_map)
	m.set_shader_parameter("splat_origin", _half + 0.5)
	m.set_shader_parameter("splat_size", float(_layout.samples()))
	m.set_shader_parameter("press_tex", GroundMarks.texture())
	m.set_shader_parameter("press_span", GroundMarks.SPAN)
	m.set_shader_parameter("press_life", GroundMarks.LIFE)
	m.set_shader_parameter("burn_tex", GroundMarks.burnt_texture())
	m.set_shader_parameter("burn_span", GroundMarks.BURN_SPAN)
	m.set_shader_parameter("burn_life", GroundMarks.BURN_LIFE)
	m.set_shader_parameter("fade_start", float(layer.from) * _reach)
	m.set_shader_parameter("fade_end", float(layer.to) * _reach)
	GroundColors.apply(m)
	PlantBend.watch(m)
	return m


func _plant_material(sway: float, fade_start: float, fade_end: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/client/plant.gdshader")
	GroundColors.apply(m)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("fade_start", fade_start)
	m.set_shader_parameter("fade_end", fade_end)
	PlantBend.watch(m)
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
