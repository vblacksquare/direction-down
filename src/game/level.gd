class_name Level
extends Node3D
## The level of a run, built from the run seed identically on the server and on clients (docs/level-blocks.md).
##
## A square map of blocks (chests, spawns and the cannon target stay inside it) lies in a ring of further
## blocks: the world goes on past the border, but the fog thickens there and slows
## players down to a stop. An invisible wall
## closes the ring. LevelGenerator lays the pieces out and LevelTerrain makes one continuous height field of
## them (macro relief, river, craters); this node turns the result into collision (terrain in chunks, box
## props), the height map enemies walk on, and, on clients, the visuals (TerrainView, LevelScatter).

const BLOCK := LevelPieceDef.BLOCK
## What enemies and projectiles see beyond the generated square.
const WALL_HEIGHT := 8.0
## The invisible wall players run into at the very edge, and how far below y = 0 it reaches.
const WALL_BODY_HEIGHT := 60.0
const WALL_DEPTH := 12.0
## A prop's top this much above the ground counts as "on height", if it is at least HIGH_SIZE wide.
const HIGH_MIN := 0.8
const HIGH_SIZE := 1.4
## Height map resolution, metres per cell.
const HCELL := 0.5
## Terrain collision is built in chunks of this many metre squares per side.
const CHUNK := 20

## The cannon target site: how far in from the sides the marker is drawn, its line, and its beam.
const TARGET_MARKER_INSET := 2.0
const TARGET_LINE := 0.5
const TARGET_BEAM_HEIGHT := 90.0
const TARGET_COLOR := Color(1.0, 0.72, 0.15)

## The camera sees this far (the vista stands kilometres away); the haze hides most of it.
const CAMERA_FAR := 6000.0
## The fog wall marking the border of the playable map: curtains standing BORDER_LAYERS metres past the border
## (each with its opacity), and, with volumetric fog on, a dense fog band BORDER_BAND metres deep just outside.
const BORDER_LAYERS := [[-2.0, 0.35], [4.0, 0.5], [12.0, 0.65], [24.0, 0.8]]
const BORDER_BASE := -12.0
const BORDER_HEIGHT := 75.0
const BORDER_BAND := 40.0
## Past the border the haze closes in: the fog ends this close when fully lost.
const FOG_LOST_END := 55.0
const FOG_LOST_BEGIN := 2.0
const FOG_LOST_CURVE := 0.2
const FOG_FADE_DISTANCE := 25.0
## How fast the fog follows the player (per second).
const FOG_FOLLOW := 2.5
## Metres from the camera the sun's shadows reach at full quality.
const SUN_SHADOW_DISTANCE := 140.0

## A client that shows the loading builds the level over many frames, working this long in each (ms).
const FRAME_WORK_MS := 12

## A client building over many frames: every piece has its place (LevelGenerator.Layout.placements, total, ring_blocks).
signal planned(placements: Array[Dictionary], total: int, ring: int)
## The work that begins now brings the level up to this share (0..1) of being built.
signal step_begun(share: float)

## The rules the level was built with (LevelGenerator.DEFAULT_RULES, changed by mods).
var rules: Dictionary = {}
## Its air and light: LevelAtmosphere.DEFAULTS, changed by the planet and by mods. Clients only.
var air: Dictionary = LevelAtmosphere.DEFAULTS
var layout: LevelGenerator.Layout
## Half the side of the playable map, and of the whole generated square, metres.
var map_half := 0.0
var outer_half := 0.0
## The cannon target site on the ground (x, z in metres), and the flat spawn area.
var target_rect := Rect2()
var spawn_rect := Rect2()
var _spread := false
var _rested_at := 0
## The generator's task on a worker thread, -1 when there is none.
var _task := -1
var _high: Array[Vector3] = []
var _high_known := false
## Top surface height per HCELL x HCELL cell (terrain and box props; no overhangs). Ground enemies use it
## instead of physics rays; outside the generated square it reads as wall.
var heights := PackedFloat32Array()
var _hsize := 0
var _visuals := true
var _env: Environment
## 0 inside the map, 1 far outside: how thick the fog is, following the player smoothly.
var _fog_amount := 0.0
var _scenes: Dictionary = {}
var _view: TerrainView
var _scatter: LevelScatter
var _vista: LevelVista
var _sun: DirectionalLight3D
var _sky_mat: ShaderMaterial
## The volumetric fog's volumes, once built.
var _mist: Array[Node] = []
var _mist_mat: FogMaterial
var _border_mat: FogMaterial
var _curtains: Array[ShaderMaterial] = []
var _ramp: GradientTexture1D
## Which weather comes when, on the server too; clients also draw it.
var weather: WeatherClock
var _weather_view: WeatherView
var _run_seed := 0
## Settings.graphics_revision the level was last dressed for.
var _graphics_revision := -1


## info: what the server chose (Stages.info): "stage", "planet", "data" and "mode".
## `spread`: over many frames, so that the loading screen can move: await it. Otherwise it is all done on return.
func build(run_seed: int, with_visuals: bool, info: Dictionary = {}, spread: bool = false) -> void:
	_visuals = with_visuals
	_spread = spread
	_rested_at = Time.get_ticks_msec()
	weather = WeatherClock.new(run_seed, info)
	var planet: PlanetDef = Content.planets.get(info.get("planet", ""))
	PlanetDef.current = planet
	rules = LevelGenerator.complete_rules(planet.rules if planet else {})
	Hooks.emit("level.rules", {"rules": rules, "seed": run_seed, "stage": info.get("stage", 0), "data": info.get("data", {}),
		"planet": planet.id if planet else "", 		"mode": info.get("mode", GameModeDef.STORY)})
	rules = LevelGenerator.complete_rules(rules)
	var pieces := PlanetDef.pieces_of(planet)
	await _begin_step(0.5)
	layout = _own_layout(planet, run_seed, pieces) if planet and planet.generator.is_valid() else null
	if layout:
		planned.emit(layout.placements, layout.total, layout.ring_blocks)
	elif _spread:
		await _generate_aside(run_seed, pieces)
	else:
		layout = LevelGenerator.generate(run_seed, pieces, rules)
	map_half = layout.map_half()
	outer_half = layout.outer_half()
	target_rect = layout.target_rect
	spawn_rect = layout.spawn_rect
	await _begin_step(0.65)
	await _build_collision()
	await _build_height_map()
	await _build_props(pieces)
	if _visuals:
		await _begin_step(0.9)
		_run_seed = run_seed
		air = LevelAtmosphere.complete(planet.atmosphere if planet else {})
		air = LevelAtmosphere.complete(Hooks.emit("level.atmosphere", {"level": self, "air": air, "seed": run_seed,
			"stage": info.get("stage", 0), "planet": planet.id if planet else "", "data": info.get("data", {})}).air)
		LevelTextures.follow_planet()
		await _build_visuals(pieces, run_seed)
		await _begin_step(1.0)
		_environment()
		apply_graphics()
		_weather_view = WeatherView.new()
		_weather_view.setup(self, air)
		add_child(_weather_view)


## Tells how far the work that begins now goes, and lets that be drawn.
func _begin_step(share: float) -> void:
	step_begun.emit(share)
	if _spread:
		await get_tree().process_frame
		_rested_at = Time.get_ticks_msec()


## Called between small pieces of work: lets a frame be drawn when this one has worked long enough.
func _rest() -> void:
	if _spread and Time.get_ticks_msec() - _rested_at >= FRAME_WORK_MS:
		await get_tree().process_frame
		_rested_at = Time.get_ticks_msec()


## Runs the generator on a worker thread and waits for it frame by frame.
func _generate_aside(run_seed: int, pieces: Array[LevelPieceDef]) -> void:
	_task = WorkerThreadPool.add_task(_generate.bind(run_seed, pieces), true, "level layout")
	while not WorkerThreadPool.is_task_completed(_task):
		await get_tree().process_frame
	_finish_task()


## On the worker thread.
func _generate(run_seed: int, pieces: Array[LevelPieceDef]) -> void:
	var total := int(rules.map_blocks) + 2 * int(rules.ring_blocks)
	layout = LevelGenerator.generate(run_seed, pieces, rules, func(placements: Array[Dictionary]) -> void:
		planned.emit.call_deferred(placements, total, int(rules.ring_blocks)))


func _finish_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Left while it was being built: the thread works on this node.
func _exit_tree() -> void:
	_finish_task()


## What the planet's own generator makes of it; null, with a report, if that is no complete layout.
func _own_layout(planet: PlanetDef, run_seed: int, pieces: Array[LevelPieceDef]) -> LevelGenerator.Layout:
	var made: Variant = planet.generator.call(run_seed, pieces, rules)
	if made is LevelGenerator.Layout and made.problem() == "":
		return made
	Mods.report("%s: planet %s: the generator %s" % [planet.mod_id, planet.id,
		"made a layout with %s" % made.problem() if made is LevelGenerator.Layout else "did not return a Layout"])
	return null


## Centre of the target site on the ground.
func target_center() -> Vector3:
	var c := target_rect.get_center()
	return Vector3(c.x, 0.0, c.y)


func player_spawn_point(r: RandomNumberGenerator) -> Vector3:
	# Test switch (--test-spawn=X,Z): players appear there.
	if Net.has_arg("test-spawn"):
		var at := Net.arg("test-spawn").split(",")
		return Vector3(float(at[0]), height_at(float(at[0]), float(at[1])) + 0.1, float(at[1]))
	return Vector3(r.randf_range(-4.0, 4.0), 0.1, r.randf_range(-4.0, 4.0))


## Ground, or for `high_share` of the calls a platform top the default jump can reach ("secrets on
## height"). Never in water, on a prop or a steep slope, nor on the target site.
func chest_point(r: RandomNumberGenerator, high_share: float = 0.35) -> Vector3:
	var high := high_points()
	if not high.is_empty() and r.randf() < high_share:
		return high[r.randi() % high.size()]
	return ground_point(r)


func ground_point(r: RandomNumberGenerator) -> Vector3:
	var p := Vector3.ZERO
	for attempt in 40:
		var x := r.randf_range(-map_half + 5.0, map_half - 5.0)
		var z := r.randf_range(-map_half + 5.0, map_half - 5.0)
		p = Vector3(x, layout.terrain_at(x, z), z)
		if _chest_spot_ok(p):
			break
	return p


## Tops of props (platforms, stair steps, tower floors) well above the ground: dry, off the target site and
## reachable from the ground with the default jump.
func high_points() -> Array[Vector3]:
	if _high_known:
		return _high
	_high_known = true
	for box: Array in layout.boxes:
		var top := Vector3(box[0], box[1] + box[4] * 0.5, box[2])
		if box[3] < HIGH_SIZE or box[5] < HIGH_SIZE or absf(top.x) > map_half or absf(top.z) > map_half:
			continue
		# The box is only an outline: the stone itself may be lower there.
		top.y = minf(top.y, height_at(top.x, top.z))
		if top.y - layout.terrain_at(top.x, top.z) < HIGH_MIN or layout.is_water(top.x, top.z, 1.0) \
				or target_rect.grow(3.0).has_point(Vector2(top.x, top.z)):
			continue
		if Reachability.from_ground(self, top):
			_high.append(top)
	return _high


## Surface height under (x, z); WALL_HEIGHT outside the generated square.
func height_at(x: float, z: float) -> float:
	var cx := floori((x + outer_half) / HCELL)
	var cz := floori((z + outer_half) / HCELL)
	if cx < 0 or cz < 0 or cx >= _hsize or cz >= _hsize:
		return WALL_HEIGHT
	return heights[cz * _hsize + cx]


## True where (x, z) is under water (a pond, the river). Chests and enemy spawns are kept out of it;
## heroes and ground enemies wade.
func is_water(x: float, z: float, margin: float = 0.0) -> bool:
	return layout.is_water(x, z, margin)


## How far p is past the border of the playable map, metres; 0 inside it.
func distance_outside(p: Vector3) -> float:
	return Vector2(maxf(absf(p.x) - map_half, 0.0), maxf(absf(p.z) - map_half, 0.0)).length()


## How far past the border the fog lets nobody go on, metres: a block short of the edge of the world. In a
## world with a ring of one block or none it is half a block.
func fog_depth() -> float:
	return maxf((layout.ring_blocks - 1) * BLOCK, BLOCK * 0.5)


func clamp_inside(p: Vector3, margin: float = 3.0) -> Vector3:
	return Vector3(clampf(p.x, -map_half + margin, map_half - margin), p.y, clampf(p.z, -map_half + margin, map_half - margin))


## Client: follows the local player: thickens the fog the further it is past the border, and streams the
## grass and the other scatter in round it. time: of the run, for the weather.
func update_local(p: Vector3, delta: float, time: float = 0.0) -> void:
	if _graphics_revision != Settings.graphics_revision:
		apply_graphics()
	if _weather_view:
		_weather_view.advance(time, delta, p)
	update_outside(distance_outside(p), delta)
	if _scatter:
		_scatter.follow(p)


## Client: how hard it rains, 0 to 1.
func rain() -> float:
	return _weather_view.rain if _weather_view else 0.0


## Client: dresses the level by the graphics settings, also when they change during a run.
func apply_graphics() -> void:
	if _env == null:
		return
	_graphics_revision = Settings.graphics_revision
	var full := Graphics.has_renderer() and Graphics.full_renderer()
	_env.ssao_enabled = full and bool(Settings.values.ssao)
	var mist := full and bool(Settings.values.volumetric_fog)
	if mist and _mist.is_empty():
		var before := get_child_count()
		add_child(_ground_mist())
		_border_fog_volumes()
		for i in range(before, get_child_count()):
			_mist.append(get_child(i))
	for volume in _mist:
		(volume as FogVolume).visible = mist
	_env.volumetric_fog_enabled = mist
	_env.glow_enabled = bool(Settings.values.bloom)
	Graphics.apply_sun(_sun, SUN_SHADOW_DISTANCE, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	_sky_mat.set_shader_parameter("planet_radius", air.planet_radius if _far_scenery() else 0.0)
	if _far_scenery() and _vista == null:
		_vista = LevelVista.new()
		_vista.name = "Vista"
		add_child(_vista)
		_vista.build(_run_seed, outer_half)
	if _vista:
		_vista.visible = _far_scenery()
	_scatter.configure()


## Client: closes the haze in the further the local player is past the border (`outside` metres), smoothly.
func update_outside(outside: float, delta: float) -> void:
	if _env == null:
		return
	var want := LevelNoise.smooth(0.0, FOG_FADE_DISTANCE, outside)
	_fog_amount = lerpf(_fog_amount, want, 1.0 - exp(-FOG_FOLLOW * delta))
	_env.fog_depth_end = lerpf(air.fog_end, minf(FOG_LOST_END, air.fog_end), sqrt(_fog_amount))
	_env.fog_depth_begin = lerpf(air.fog_begin, FOG_LOST_BEGIN, _fog_amount)
	_env.fog_depth_curve = lerpf(air.fog_curve, FOG_LOST_CURVE, _fog_amount)
	_env.fog_density = lerpf(air.fog_max, 1.0, _fog_amount)
	_env.fog_light_color = air.fog_color.lerp(air.fog_color_lost, _fog_amount)
	_env.fog_sky_affect = lerpf(0.5, 1.0, _fog_amount)
	if _env.volumetric_fog_enabled:
		_env.volumetric_fog_density = lerpf(air.mist_air, air.mist_air_lost, _fog_amount)


## Client, for tests and screenshots: builds all the scatter round a point at once, instead of over frames.
func fill_scatter(p: Vector3) -> void:
	if _scatter:
		_scatter.fill(p)


## Number of scatter instances alive (grass, flowers, bushes, pebbles, debris).
func scatter_count() -> int:
	return _scatter.instance_count() if _scatter else 0


func _chest_spot_ok(p: Vector3) -> bool:
	if target_rect.grow(3.0).has_point(Vector2(p.x, p.z)):
		return false
	if height_at(p.x, p.z) > p.y + 0.05 or layout.is_water(p.x, p.z, 1.0):
		return false
	return absf(layout.terrain_at(p.x + 1.0, p.z) - p.y) < 0.7 and absf(layout.terrain_at(p.x, p.z + 1.0) - p.y) < 0.7


# --- Collision and height map -------------------------------------------------

## The terrain as trimesh chunks, and the invisible wall round the generated square.
func _build_collision() -> void:
	var side := outer_half * 2.0
	var wall_mid := (WALL_BODY_HEIGHT - WALL_DEPTH) * 0.5
	var wall_h := WALL_BODY_HEIGHT + WALL_DEPTH
	for side_sign in [-1.0, 1.0]:
		_static_box(Vector3(side_sign * (outer_half + 1.0), wall_mid, 0.0), Vector3(2.0, wall_h, side + 4.0))
		_static_box(Vector3(0.0, wall_mid, side_sign * (outer_half + 1.0)), Vector3(side + 4.0, wall_h, 2.0))
	var n := layout.samples()
	var quads := n - 1
	for cz in range(0, quads, CHUNK):
		for cx in range(0, quads, CHUNK):
			add_child(_terrain_body(cx, cz, mini(CHUNK, quads - cx), mini(CHUNK, quads - cz), n))
			await _rest()


## What stands on the pieces, into the collision and onto the height map: the model of the piece as it is seen
## (PieceSolid), or its boxes when it has none. And the boxes a mod's generator put down by itself (Layout.add_box).
func _build_props(pieces: Array[LevelPieceDef]) -> void:
	var by_id: Dictionary = {}
	for p in pieces:
		by_id[p.id] = p
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece" or not pl.props or not by_id.has(pl.id):
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		if piece.boxes.is_empty():
			continue
		await _rest()
		var at: Vector3 = pl.center + Vector3(0.0, pl.lift, 0.0)
		var solid := PieceSolid.of(piece, _scene_of(piece))
		if solid:
			_static_model(solid, Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER), at))
			continue
		for b: Array in piece.rotated_boxes(pl.rot):
			var middle := at + Vector3(b[0], b[1], b[2])
			var size := Vector3(b[3], b[4], b[5])
			_static_box(middle, size)
			_rasterize(middle, size)
	for b: Array in layout.drawn_boxes:
		_static_box(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))
		_rasterize(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))


func _static_model(solid: PieceSolid, place: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.transform = place
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = solid.shape
	body.add_child(cs)
	add_child(body)
	for j in solid.rows:
		for i in solid.columns:
			var top := solid.tops[j * solid.columns + i]
			if top == PieceSolid.NO_TOP:
				continue
			var middle := solid.cell_middle(i, j)
			var p := place * Vector3(middle.x, top, middle.y)
			var k := floori((p.z + outer_half) / HCELL) * _hsize + floori((p.x + outer_half) / HCELL)
			heights[k] = maxf(heights[k], p.y)


## A chunk of terrain (w x d metre squares from sample (gx0, gz0)) as a trimesh. The body sits at the chunk's
## lowest corner. Each square is cut along its (x0, z0) - (x1, z1) diagonal, the same way the visuals, the
## Blender models and the enemies' height map read it.
func _terrain_body(gx0: int, gz0: int, w: int, d: int, n: int) -> StaticBody3D:
	var t := layout.terrain
	var faces := PackedVector3Array()
	faces.resize(w * d * 6)
	var f := 0
	for j in d:
		for i in w:
			var k := (gz0 + j) * n + gx0 + i
			var a := Vector3(i, t[k], j)
			var b := Vector3(i + 1, t[k + 1], j)
			var c := Vector3(i, t[k + n], j + 1)
			var e := Vector3(i + 1, t[k + n + 1], j + 1)
			faces[f] = a
			faces[f + 1] = b
			faces[f + 2] = e
			faces[f + 3] = a
			faces[f + 4] = e
			faces[f + 5] = c
			f += 6
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.position = Vector3(-outer_half + gx0, 0.0, -outer_half + gz0)
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	return body


func _static_box(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	return body


## The enemies' height map: the terrain read exactly as the collision triangles (_build_props adds the props).
func _build_height_map() -> void:
	_hsize = int(outer_half * 2.0 / HCELL)
	heights.resize(_hsize * _hsize)
	heights.fill(0.0)
	var t := layout.terrain
	var n := layout.samples()
	var per := int(1.0 / HCELL)
	for j in n - 1:
		for i in n - 1:
			var k := j * n + i
			var h00 := t[k]
			var h10 := t[k + 1]
			var h01 := t[k + n]
			var h11 := t[k + n + 1]
			for dz in per:
				var fz := (dz + 0.5) / per
				var row := (j * per + dz) * _hsize + i * per
				for dx in per:
					heights[row + dx] = LevelGenerator.triangle_height(h00, h10, h01, h11, (dx + 0.5) / per, fz)
		await _rest()


## Writes the box top into every height cell whose centre lies inside the box footprint (where it is higher).
func _rasterize(center: Vector3, size: Vector3) -> void:
	var top := center.y + size.y * 0.5
	var x0 := maxi(ceili((center.x - size.x * 0.5 + outer_half) / HCELL - 0.5), 0)
	var x1 := mini(floori((center.x + size.x * 0.5 + outer_half) / HCELL - 0.5), _hsize - 1)
	var z0 := maxi(ceili((center.z - size.z * 0.5 + outer_half) / HCELL - 0.5), 0)
	var z1 := mini(floori((center.z + size.z * 0.5 + outer_half) / HCELL - 0.5), _hsize - 1)
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var k := z * _hsize + x
			heights[k] = maxf(heights[k], top)


# --- Visuals (clients) ------------------------------------------------------------

func _build_visuals(pieces: Array[LevelPieceDef], run_seed: int) -> void:
	_view = TerrainView.new()
	_view.name = "Terrain"
	add_child(_view)
	var by_id: Dictionary = {}
	for p in pieces:
		by_id[p.id] = p
	await _view.build(layout, _structure_sites(by_id), _rest if _spread else Callable())
	await _begin_step(0.97)
	GroundBlend.use(layout, _view)
	var land := FarGround.new()
	land.build(layout)
	add_child(land)
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece":
			continue
		var piece: LevelPieceDef = by_id.get(pl.id, LevelBuiltinPieces.flat())
		_piece_visual(piece, pl)
		await _rest()
	for m: Dictionary in layout.models:
		var scene := ModFiles.scene(str(m.path))
		if scene == null:
			push_warning("[level] no model %s" % m.path)
			continue
		var node := scene.instantiate() as Node3D
		node.transform = m.transform
		add_child(node)
	for d: Array in layout.drawn_boxes:
		_draw_box(Vector3(d[0], d[1], d[2]), Vector3(d[3], d[4], d[5]), d[6])
	_target_marker()
	_scatter = LevelScatter.new()
	_scatter.name = "Scatter"
	add_child(_scatter)
	_scatter.setup(layout, _view, run_seed)


## Where the structures stand, for the paving round them: Vector3(x, z, radius in metres).
func _structure_sites(by_id: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and pl.props and by_id.has(pl.id) and by_id[pl.id].has_tag(LevelPieceDef.TAG_STRUCTURE):
			out.append(Vector3(pl.center.x, pl.center.z, maxi(pl.size.x, pl.size.y) * BLOCK * 0.4))
	return out


## What stands on a piece: its model, turned and lifted onto the relief (a `terrain` node in it is ignored);
## without a model, its props drawn as plain boxes. When the river or a crater took the piece's props
## (`props` false, and its boxes are gone) its props model is left out, so what is seen is what collides.
func _piece_visual(piece: LevelPieceDef, pl: Dictionary) -> void:
	var center: Vector3 = pl.center
	var lift := Vector3(0.0, pl.lift, 0.0)
	var scene := _scene_of(piece)
	if scene:
		var node := scene.instantiate() as Node3D
		node.position = center + lift
		node.rotation.y = int(pl.rot) * LevelPieceDef.QUARTER
		RelicMaterials.dress(node)
		add_child(node)
		var ground := node.find_child("terrain", true, false)
		if ground:
			ground.free()
		if not pl.props:
			for child in node.get_children():
				if not String(child.name).ends_with("_decor"):
					child.free()
		return
	if not pl.props:
		return
	var color: Color = air.structure_color if piece.has_tag(LevelPieceDef.TAG_STRUCTURE) else air.rock_color
	for b: Array in piece.rotated_boxes(pl.rot):
		_draw_box(center + lift + Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]), color)


func _draw_box(at: Vector3, size: Vector3, color: Color) -> void:
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	box.mesh = bm
	box.material_override = Palette.level(color)
	box.position = at
	add_child(box)


## The piece's .glb as a scene, loaded once; null when it has none or the file cannot be loaded.
func _scene_of(piece: LevelPieceDef) -> PackedScene:
	if piece.glb == "":
		return null
	if not _scenes.has(piece.glb):
		var scene := ModFiles.scene(piece.glb)
		if scene == null:
			push_warning("[level] no model %s for piece %s" % [piece.glb, piece.id])
		_scenes[piece.glb] = scene
	return _scenes[piece.glb]


## Placeholder of the cannon target: a glowing square outline and pad on the ground, and a beam of light.
func _target_marker() -> void:
	if target_rect.size == Vector2.ZERO:
		return
	var root := Node3D.new()
	root.name = "TargetMarker"
	root.position = target_center()
	add_child(root)
	var side := target_rect.size.x - TARGET_MARKER_INSET * 2.0
	var pad := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(side, side)
	pad.mesh = plane
	pad.material_override = _glass(Color(TARGET_COLOR, 0.12))
	pad.position.y = 0.08
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pad)
	var edge := Palette.glow(TARGET_COLOR, 3.0)
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var strip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var along_x: bool = dir.y != 0.0
		bm.size = Vector3(side if along_x else TARGET_LINE, 0.12, TARGET_LINE if along_x else side)
		strip.mesh = bm
		strip.material_override = edge
		strip.position = Vector3(dir.x, 0.0, dir.y) * (side - TARGET_LINE) * 0.5 + Vector3(0.0, 0.1, 0.0)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(strip)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.9
	cyl.bottom_radius = 0.9
	cyl.height = TARGET_BEAM_HEIGHT
	cyl.radial_segments = 12
	cyl.rings = 1
	beam.mesh = cyl
	beam.material_override = _glass(Color(TARGET_COLOR, 0.35))
	beam.position.y = TARGET_BEAM_HEIGHT * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)


func _glass(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	return m


## The air of the planet. The first one: a pale hazy overcast sky with a world hanging in it, a low cold sun, depth haze, muted colour
## grading, soft lighting (what the settings switch off is in apply_graphics).
func _environment() -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation = Vector3(deg_to_rad(air.sun_pitch), deg_to_rad(air.sun_yaw), 0.0)
	var to_sun := _sun.basis.z
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = preload("res://src/client/sky.gdshader")
	_sky_mat.set_shader_parameter("sun_dir", to_sun)
	# The world in the sky stands opposite the sun's azimuth, a good way up, half lit.
	var planet_dir := Vector3(-to_sun.z, 0.0, to_sun.x).normalized() * 0.86 + Vector3(0.0, 0.5, 0.0)
	_sky_mat.set_shader_parameter("planet_dir", planet_dir.normalized())
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_light_color = air.fog_color
	_env.fog_density = air.fog_max
	_env.fog_depth_begin = air.fog_begin
	_env.fog_depth_end = air.fog_end
	_env.fog_depth_curve = air.fog_curve
	_env.fog_sky_affect = 0.5
	_env.fog_height = 3.0
	_env.fog_height_density = 0.012
	_env.adjustment_enabled = true
	_ramp = _cool_tint()
	_env.adjustment_color_correction = _ramp
	_env.glow_intensity = 0.7
	_env.glow_hdr_threshold = 1.1
	_env.ssao_radius = 2.5
	_env.ssao_intensity = 2.2
	_env.ssao_power = 1.6
	_env.ssao_light_affect = 0.25
	_env.volumetric_fog_density = air.mist_air
	_env.volumetric_fog_length = 140.0
	_env.volumetric_fog_detail_spread = 1.5
	# Lit by the sky as well as the sun, so the mist is a pale veil in the shade too, not a dark one.
	_env.volumetric_fog_ambient_inject = 1.0
	_env.volumetric_fog_anisotropy = 0.3
	_env.volumetric_fog_sky_affect = 0.0
	_border_fog_wall()
	show_air(air)
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	add_child(_sun)


## Client: from now on the air is this (LevelAtmosphere fields; the weather changes it). The haze follows in
## update_outside. The sun stays where it is. `with_sky` false leaves the sky as it was: painting it lights the scene anew.
func show_air(p_air: Dictionary, with_sky: bool = true) -> void:
	air = p_air
	if _env == null:
		return
	_sun.light_color = air.sun_color
	_sun.light_energy = air.sun_energy
	_env.ambient_light_energy = air.ambient_energy
	_env.tonemap_exposure = air.exposure
	_env.adjustment_saturation = air.saturation
	_env.adjustment_contrast = air.contrast
	if _ramp.gradient.get_color(1) != air.tint:
		_ramp.gradient.set_color(1, air.tint)
	_env.volumetric_fog_albedo = air.mist_color
	if _view:
		_view.show_water(air.water_color)
	for m in _curtains:
		m.set_shader_parameter("color", air.border_color)
	if _mist_mat:
		_mist_mat.density = air.mist_density
		_mist_mat.albedo = air.mist_color
	if _border_mat:
		_border_mat.density = air.border_density
		_border_mat.albedo = air.border_color
	if with_sky:
		for p: String in LevelAtmosphere.SKY:
			_sky_mat.set_shader_parameter(p, air[LevelAtmosphere.SKY[p]])


## The curtains of fog round the playable map, so its border shows from inside: dense at the ground, thinning
## upward, several layers deep.
func _border_fog_wall() -> void:
	var shader := preload("res://src/client/border_fog.gdshader")
	for i in BORDER_LAYERS.size():
		var layer: Array = BORDER_LAYERS[i]
		var d: float = map_half + float(layer[0])
		var mat := ShaderMaterial.new()
		mat.shader = shader
		_curtains.append(mat)
		mat.set_shader_parameter("opacity", float(layer[1]))
		mat.set_shader_parameter("base_y", BORDER_BASE)
		mat.set_shader_parameter("height", BORDER_HEIGHT)
		mat.set_shader_parameter("seed", float(i) * 3.1)
		for side in 4:
			var quad := QuadMesh.new()
			quad.size = Vector2(d * 2.0, BORDER_HEIGHT)
			var mi := MeshInstance3D.new()
			mi.mesh = quad
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.rotation.y = side * PI * 0.5
			mi.position = Vector3(0.0, BORDER_BASE + BORDER_HEIGHT * 0.5, 0.0) + mi.basis * Vector3(0.0, 0.0, -d)
			add_child(mi)


## With volumetric fog on: a dense band of fog just outside the border, all round the map.
func _border_fog_volumes() -> void:
	var mat := FogMaterial.new()
	_border_mat = mat
	mat.density = air.border_density
	mat.albedo = air.border_color
	mat.height_falloff = 0.04
	mat.edge_fade = 0.35
	var length := map_half * 2.0 + BORDER_BAND * 2.0
	for side in 4:
		var vol := FogVolume.new()
		vol.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		vol.material = mat
		vol.rotation.y = side * PI * 0.5
		vol.size = Vector3(length, BORDER_HEIGHT, BORDER_BAND)
		vol.position = Vector3(0.0, BORDER_BASE + BORDER_HEIGHT * 0.5, 0.0) \
				+ vol.basis * Vector3(0.0, 0.0, -(map_half + BORDER_BAND * 0.5))
		add_child(vol)


## The patchy mist lying on the ground: one fog volume over the whole generated square, its density broken up
## by 3D noise and falling off with height.
func _ground_mist() -> FogVolume:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.08
	noise.fractal_octaves = 3
	var tex := NoiseTexture3D.new()
	# About 4 m a texel over the whole world, so the patches stay the size they were on a smaller map.
	tex.width = 128
	tex.height = 16
	tex.depth = 128
	tex.noise = noise
	var mat := FogMaterial.new()
	_mist_mat = mat
	mat.density = air.mist_density
	mat.albedo = air.mist_color
	mat.height_falloff = air.mist_falloff
	mat.edge_fade = air.mist_edge_fade
	mat.density_texture = tex
	var vol := FogVolume.new()
	vol.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	vol.size = Vector3(outer_half * 2.0, air.mist_height, outer_half * 2.0)
	vol.position = Vector3(0.0, air.mist_height * 0.5 - 6.0, 0.0)
	vol.material = mat
	return vol


## The colour ramp of the picture. The first planet's cools it a little: red a bit down, blue a bit up.
func _cool_tint() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(0.0, 0.0, 0.0))
	g.set_color(1, air.tint)
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 64
	return t


func _far_scenery() -> bool:
	return bool(Settings.values.get("far_scenery", true))
