# gdlint: disable=max-file-lines, max-public-methods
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
## What enemies and projectiles see beyond the generated square, above y = 0 or above the highest ground.
const WALL_HEIGHT := 8.0
## The invisible wall players run into at the very edge, and how far below y = 0 it reaches. On a run with relief it
## grows with the land: as far above the highest ground and below the lowest.
const WALL_BODY_HEIGHT := 60.0
const WALL_DEPTH := 12.0
## A prop's top this much above the ground counts as "on height", if it is at least HIGH_SIZE wide.
const HIGH_MIN := 0.8
const HIGH_SIZE := 1.4
## Set on a Layout (set_meta) whose pieces stand off the cells of the height grid and are ragged on top: a place on
## height is then a point of the model itself (_note_ledges).
const HIGH_ON_MODELS := &"high_on_models"
## ... and it is no place when the model there stands this much over the box, metres.
const LEDGE_OVER := 0.1
## Places tried for something that needs room (ground_point), and how far the ground there may rise or fall, metres.
const ROOM_TRIES := 60
const ROOM_STEP := 0.6
## ... and no steeper than this, for something small: its foundation is as shallow.
const ROOM_SLOPE := 0.2
## Height map resolution, metres per cell.
const HCELL := 0.5
## What stands no higher than this over the ground is part of it for a line that runs along (ground_along), metres.
const LOW := 1.2
## Terrain collision is built in chunks of this many metre squares per side.
const CHUNK := 20
## Under a vault: a triangle all of whose corners are this far inside the rock is never seen nor touched.
const BURIED := 1.0
## Under a vault: the least height between floor and vault that counts as a place (for what is put on the level).
const HEADROOM := 3.0
## Under a vault: with less than this between floor and vault a cell is rock to whoever looks for a way.
const PASSAGE := 2.0
## Over a void (Layout.abyss): what is put on the level keeps this far from the edge, metres.
const EDGE_CLEAR := 1.5

## What marks the cannon target site (OrbitalSight draws it).
const TARGET_COLOR := Color(1.0, 0.72, 0.15)

## The camera sees this far (the vista stands kilometres away); the haze hides most of it.
const CAMERA_FAR := 6000.0
## The fog past the border is drawn over the water (WATER_PRIORITY) but under every other see-through thing, so a hero's
## ghostly parts are not lost before it.
const BORDER_PRIORITY := -1
const WATER_PRIORITY := -2
## Its density at its thickest, per metre, for an air.border_density of 1.
const BORDER_DENSITY := 0.35
## Steps through it for every pixel, and with the volumetric fog switched off in the settings.
const BORDER_STEPS := 14
const BORDER_STEPS_LOW := 8
## Past the border the haze closes in: the fog ends this close when fully lost.
const FOG_LOST_END := 55.0
const FOG_LOST_BEGIN := 2.0
## The fog that lies lower than FOG_HEIGHT, and from how far the haze begins where all of it is cleared (clear_fog).
const FOG_HEIGHT_DENSITY := 0.012
const CLEAR_BEGIN := 45.0
const FOG_LOST_CURVE := 0.2
const FOG_FADE_DISTANCE := 45.0
## How fast the fog follows the player (per second).
const FOG_FOLLOW := 2.5
## Metres from the camera the sun's shadows reach at full quality.
const SUN_SHADOW_DISTANCE := 140.0

## A server that builds the next level while it runs works this long in each frame (ms). A client that shows the
## loading keeps to LoadBudget.
const FRAME_WORK_MS := 12

## A client building over many frames: every piece has its place (LevelGenerator.Layout.placements, total, ring_blocks).
signal planned(placements: Array[Dictionary], total: int, ring: int)
## The work that begins now brings the level up to this share (0..1) of being built.
signal step_begun(share: float)
## The height map or the roofs have changed during play (LevelStamps), in this square of the world (x, z).
signal heights_changed(area: Rect2)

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
## What is being made on a thread for this level, null when nothing is.
var _prep: LevelPrep
## Files being read for this level (_fetch).
var _fetching: Array[String] = []
var _high: Array[Vector3] = []
var _high_known := false
## Top surface height per HCELL x HCELL cell (terrain and box props; no overhangs). Ground enemies use it
## instead of physics rays; outside the generated square it reads as wall.
var heights := PackedFloat32Array()
## Cell of `heights` -> its height without what a piece stacks above its boxes (PieceSolid.in_boxes), see hover_at.
var _in_boxes := {}
## With HIGH_ON_MODELS: 1 m square -> [[middle of a box, the point of the model under it], ...].
var _ledges := {}
var _hsize := 0
## Overhead solids (boxes that are not walkable): cell of `heights` -> Vector2(bottom, top). Projectiles and enemies'
## shots stop in them, flying enemies stay under them; the ground below is what it was. One storey only.
var roofs: Dictionary = {}
## The vault (Layout.vault) per cell of `heights`: the height of its underside, INF under open sky; empty on a level
## with none. All above it is rock. The questions about roofs (in_roof, ceiling, under_roof) answer for it too.
var vault := PackedFloat32Array()
## The places to stand under the vault (open_spots) and the marks of is_open.
var _spots := PackedVector3Array()
var _open := PackedByteArray()
## The moving platforms while there are any: projectiles stop on them, drawn things are moved with them.
var movers: Platforms
## What has been put on the level during play.
var stamps: LevelStamps
var _visuals := true
var _env: Environment
## 0 inside the map, 1 far outside: how thick the fog is, following the player smoothly.
var _fog_amount := 0.0
var _scenes: Dictionary = {}
var _view: TerrainView
var _scatter: LevelScatter
var _vista: LevelVista
var _sun: DirectionalLight3D
## The second light of an air that asks for one (fill_energy), null until then.
var _fill: DirectionalLight3D
var _sky_mat: ShaderMaterial
## The volumetric fog's volumes, once built.
var _mist: Array[Node] = []
var _mist_mat: FogMaterial
var _border_mat: ShaderMaterial
var _ramp: GradientTexture1D
## Which weather comes when, on the server too; clients also draw it.
var weather: WeatherClock
## The sea of a planet that has a tide, null without one; clients also draw it.
var tide: LevelTide
var _tide_view: TideView
var _weather_view: WeatherView
var _run_seed := 0
## The planet burning (show_burning): how far the air has turned, 0 to 1, and to what colours.
var _burning := {}
## How many times as light as its own the fog is where the player is (light_fog).
var _fog_light := 1.0
## How much of the fog is cleared where the player is, 0 to 1, and round what (clear_fog).
var _fog_clear := 0.0
var _fog_clear_at := Vector2.ZERO
## What the whole picture is multiplied by where the player is (tint_picture).
var _picture_tint := Color.WHITE
## Settings.graphics_revision the level was last dressed for.
var _graphics_revision := -1


## The rules a level is built with: the planet's, then mods' ("level.rules"). Makes its planet the current one.
static func rules_of(run_seed: int, info: Dictionary) -> Dictionary:
	var planet: PlanetDef = Content.planets.get(info.get("planet", ""))
	PlanetDef.current = planet
	var out := LevelGenerator.roughen(LevelGenerator.planet_rules(planet), info.get("options", {}).get("modifiers", []))
	# Forced by the server (--relief, Stages.choose), so that it travels to the clients with the level.
	var forced: Variant = info.get("data", {}).get("relief")
	if forced != null:
		out.relief_force = str(forced)
	Hooks.emit("level.rules", {"rules": out, "seed": run_seed, "stage": info.get("stage", 0), "data": info.get("data", {}),
		"planet": planet.id if planet else "", 		"mode": info.get("mode", GameModeDef.STORY), "options": info.get("options", {})})
	return LevelGenerator.complete_rules(out)


## info: what the server chose (Stages.info): "stage", "planet", "data" and "mode".
## `spread`: over many frames, so that the loading screen can move: await it. Otherwise it is all done on return.
## `prep`: the arithmetic of exactly this level, made beforehand (LevelPrep.of_level).
func build(run_seed: int, with_visuals: bool, info: Dictionary = {}, spread: bool = false, prep: LevelPrep = null) -> void:
	Perf.step("level: rules and pieces")
	_visuals = with_visuals
	_spread = spread
	_rested_at = Time.get_ticks_msec()
	weather = WeatherClock.new(run_seed, info)
	rules = prep.rules if prep else rules_of(run_seed, info)
	var planet: PlanetDef = Content.planets.get(info.get("planet", ""))
	PlanetDef.current = planet
	var pieces := PlanetDef.pieces_of(planet)
	await _begin_step(0.5)
	if prep == null:
		prep = LevelPrep.taken(run_seed, str(info.get("planet", "")), rules)
	# Said once every piece has its place: early by the thread that works it out, else when it is here.
	var told := false
	if prep == null:
		prep = LevelPrep.new(run_seed, str(info.get("planet", "")), rules)
		var threaded := planet != null and planet.generator_threaded
		var own: LevelGenerator.Layout = null if threaded else own_layout(planet, run_seed, pieces, rules)
		var shape := planet.shape if planet else Callable()
		if _spread:
			told = own == null and not threaded
			var total := int(rules.map_blocks) + 2 * int(rules.ring_blocks)
			var ring := int(rules.ring_blocks)
			prep.start(pieces, shape, true, func(placements: Array[Dictionary]) -> void:
				planned.emit.call_deferred(placements, total, ring), own)
		else:
			prep.make(pieces, shape, true, Callable(), own)
	_prep = prep
	while _spread and not prep.done():
		Perf.step()
		await _next_frame()
	Perf.step("level: layout ready")
	prep.finish()
	_prep = null
	layout = prep.layout
	if not told:
		planned.emit(layout.placements, layout.total, layout.ring_blocks)
	map_half = layout.map_half()
	outer_half = layout.outer_half()
	target_rect = layout.target_rect
	spawn_rect = layout.spawn_rect
	tide = LevelTide.of(planet, self, run_seed, info)
	if tide:
		layout.wet_below = float(tide.clock.rules.high)
	await _begin_step(0.65)
	Perf.step("level: collision")
	await _build_collision(prep.chunks)
	_hsize = int(outer_half * 2.0 / HCELL)
	heights = prep.heights
	vault = prep.vault
	_spots = prep.walked[0] if not prep.walked.is_empty() else PackedVector3Array()
	_open = prep.walked[1] if not prep.walked.is_empty() else PackedByteArray()
	await _build_vault(prep.vault_chunks)
	Perf.step("level: props")
	await _build_props(pieces)
	if _visuals:
		await _begin_step(0.9)
		_run_seed = run_seed
		var mood := str(info.get("mood", ""))
		air = LevelAtmosphere.complete(PlanetMoodDef.air_of(planet, mood))
		air = LevelAtmosphere.complete(Hooks.emit("level.atmosphere", {"level": self, "air": air, "seed": run_seed,
			"stage": info.get("stage", 0), "planet": planet.id if planet else "", "mood": mood,
			"data": info.get("data", {})}).air)
		Perf.step("level: air and ground colours")
		LevelTextures.follow_planet()
		GroundColors.use(air)
		# Held until the views are made of them, so that they are not loaded twice.
		var textures: Array[Resource] = []
		if _spread:
			Perf.step("level: textures fetch")
			textures = await _fetch(LevelTextures.files())
			Perf.step("level: terrain textures")
			await LevelTextures.build_ahead(_rest)
			# Taken while the fetched files are held: a planet with no water asks for them only when its level is
			# dressed, and would read them a second time, all in one frame.
			LevelTextures.water()
		await _build_visuals(pieces, run_seed)
		textures.clear()
		await _begin_step(1.0)
		Perf.step("level: environment")
		_environment()
		Perf.step("level: graphics")
		apply_graphics()
		Perf.step("level: weather view")
		_weather_view = WeatherView.new()
		_weather_view.setup(self, air)
		add_child(_weather_view)
		LevelDress.apply(self)
		if tide:
			Perf.step("level: tide view")
			_tide_view = TideView.new()
			_tide_view.setup(tide, _view.water_material(), _view.terrain_material())
			add_child(_tide_view)


## Loads these on Godot's loader threads while frames go on, and returns them: reading the textures of a planet takes
## hundreds of milliseconds, which would otherwise be one frame.
func _fetch(paths: PackedStringArray) -> Array[Resource]:
	var out: Array[Resource] = []
	for path in paths:
		FileLoads.ask(path)
		_fetching.append(path)
	for path in paths:
		while FileLoads.busy(path):
			Perf.step()
			await _next_frame()
		var got := FileLoads.take(path)
		_fetching.erase(path)
		if got:
			out.append(got)
	_rested_at = Time.get_ticks_msec()
	return out


## Tells how far the work that begins now goes, and lets that be drawn.
func _begin_step(share: float) -> void:
	step_begun.emit(share)
	if _spread:
		Perf.step()
		await _next_frame()
		_rested_at = Time.get_ticks_msec()


## Lets a frame be drawn here, however little this one has worked: what is new to draw costs after the scripts.
func _new_frame() -> void:
	if _spread:
		var doing: String = Perf.steps[-1][1] if Perf.tracing and not Perf.steps.is_empty() else ""
		Perf.step()
		await _next_frame()
		Perf.step(doing)
		_rested_at = Time.get_ticks_msec()


## Called between small pieces of work: lets a frame be drawn when this one has worked long enough.
func _rest() -> void:
	if _spread and (LoadBudget.spent() if _visuals else Time.get_ticks_msec() - _rested_at >= FRAME_WORK_MS):
		var doing: String = Perf.steps[-1][1] if Perf.tracing and not Perf.steps.is_empty() else ""
		Perf.step()
		await _next_frame()
		Perf.step(doing)
		_rested_at = Time.get_ticks_msec()


## A frame goes by. A level taken off the screen while it is built (the server is gone, the match is over) is about to
## be freed, and nothing of it may go on: it waits for frames until it is gone.
func _next_frame() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	while not is_inside_tree():
		await tree.process_frame


## Left while it was being built: the threads are waited for.
func _exit_tree() -> void:
	_fetching.map(FileLoads.drop)
	_fetching.clear()
	if _prep:
		LevelPrep.give_up(_prep)
		_prep.finish()
		_prep = null


## What the planet's own generator makes of it; null if it has none, or, with a report, if that is no complete layout.
static func own_layout(planet: PlanetDef, run_seed: int, pieces: Array[LevelPieceDef], p_rules: Dictionary) -> LevelGenerator.Layout:
	if planet == null or not planet.generator.is_valid():
		return null
	var made: Variant = planet.generator.call(run_seed, pieces, p_rules)
	if made is LevelGenerator.Layout and made.problem() == "":
		return made
	Mods.report("%s: planet %s: the generator %s" % [planet.mod_id, planet.id,
		"made a layout with %s" % made.problem() if made is LevelGenerator.Layout else "did not return a Layout"])
	return null


## Centre of the target site on the ground.
func target_center() -> Vector3:
	var c := target_rect.get_center()
	return Vector3(c.x, layout.terrain_at(c.x, c.y) if layout else 0.0, c.y)


func player_spawn_point(r: RandomNumberGenerator) -> Vector3:
	# Test switch (--test-spawn=X,Z): players appear there.
	if Net.has_arg("test-spawn"):
		var at := Net.arg("test-spawn").split(",")
		return Vector3(float(at[0]), height_at(float(at[0]), float(at[1])) + 0.1, float(at[1]))
	# On the ground of the spawn area: the middle of the map, unless the layout lays it elsewhere.
	var at := spawn_rect.get_center()
	var x := at.x + r.randf_range(-4.0, 4.0)
	var z := at.y + r.randf_range(-4.0, 4.0)
	return Vector3(x, (layout.terrain_at(x, z) if layout else 0.0) + 0.1, z)


## Ground, or for `high_share` of the calls a platform top the default jump can reach ("secrets on
## height"). Never in water, on a prop or a steep slope, nor on the target site.
func chest_point(r: RandomNumberGenerator, high_share: float = 0.35) -> Vector3:
	# The rule "chests_on_heights" (a run without jumps) keeps them on the ground.
	var high: Array[Vector3] = []
	if Dials.of("chests_on_heights") > 0.5:
		high = high_points()
	if not high.is_empty() and r.randf() < high_share:
		return high[r.randi() % high.size()]
	return ground_point(r)


## Whether (x, z) is over the void (Layout.abyss); false on a level without one.
func is_void(x: float, z: float) -> bool:
	return layout.is_void(x, z)


## `p`, or, over the void or within `margin` metres of its edge, the nearest ground that far in from the edge, at the
## ground's height there. p itself with no void, and if there is none within 120 m.
func firm_near(p: Vector3, margin: float = EDGE_CLEAR) -> Vector3:
	if layout.is_firm(p.x, p.z, margin):
		return p
	for ring in range(1, 121):
		var around := maxi(8, ring * 4)
		for k in around:
			var at := p + Vector3(ring, 0.0, 0.0).rotated(Vector3.UP, TAU * k / around)
			if layout.is_firm(at.x, at.z, margin) and distance_outside(at) == 0.0:
				return Vector3(at.x, layout.terrain_at(at.x, at.z), at.z)
	return p


## `room`: metres round the point that must be free and close to level too, for something that big.
func ground_point(r: RandomNumberGenerator, room: float = 0.0) -> Vector3:
	if room > 0.0:
		for attempt in ROOM_TRIES:
			var at := ground_point(r)
			if _room_ok(at, room):
				return at
	var p := Vector3.ZERO
	# Under a vault most of the map is rock: the places are drawn from those there are.
	var spots := open_spots()
	if not spots.is_empty():
		for attempt in 200:
			p = spots[r.randi() % spots.size()]
			if _chest_spot_ok(p):
				break
		return p
	for attempt in 200:
		var x := r.randf_range(-map_half + 5.0, map_half - 5.0)
		var z := r.randf_range(-map_half + 5.0, map_half - 5.0)
		p = Vector3(x, layout.terrain_at(x, z), z)
		if _chest_spot_ok(p):
			break
		# After 40 misses whatever is there will do, unless the sea comes over it: nothing is ever lost to the tide.
		if attempt >= 39 and not (tide and tide.floods(p)) and not layout.is_barred(x, z):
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
		var ledge: Variant = _ledge(top.x, top.z)
		if ledge == null:
			# The box is only an outline: the stone itself may be lower there.
			top.y = minf(top.y, height_at(top.x, top.z))
		elif (ledge as Vector3).y > top.y + LEDGE_OVER:
			continue  # the wood goes on far over the box: what was meant to be stood on is inside it
		else:
			top = ledge
		if layout.is_void(top.x, top.z) or top.y - layout.terrain_at(top.x, top.z) < HIGH_MIN \
				or layout.is_water(top.x, top.z, 1.0) \
				or target_rect.grow(3.0).has_point(Vector2(top.x, top.z)) or (tide and tide.floods(top)):
			continue
		if room(top.x, top.z) < HEADROOM:
			continue
		if Reachability.from_ground(self, top):
			_high.append(top)
	return _high


## Surface height under (x, z); outer_wall_height() outside the generated square.
func height_at(x: float, z: float) -> float:
	var cx := floori((x + outer_half) / HCELL)
	var cz := floori((z + outer_half) / HCELL)
	if cx < 0 or cz < 0 or cx >= _hsize or cz >= _hsize:
		return outer_wall_height()
	return heights[cz * _hsize + cx]


## The height of the ground at (x, z) for a line that runs over it from `from`: what stands on the ground counts only while
## it is low enough to step on, or when `from` itself is up on something.
func ground_along(from: Vector3, x: float, z: float) -> float:
	var top := height_at(x, z)
	var bare := layout.terrain_at(x, z)
	if top - bare <= LOW or height_at(from.x, from.z) - layout.terrain_at(from.x, from.z) > LOW:
		return top
	return bare


## The height the edge of the world stands at for enemies and projectiles: WALL_HEIGHT over the highest ground.
func outer_wall_height() -> float:
	return WALL_HEIGHT + (maxf(layout.highest, 0.0) if layout else 0.0)


## True where (x, z) is under water (a pond, the river). Chests and enemy spawns are kept out of it;
## heroes and ground enemies wade.
func is_water(x: float, z: float, margin: float = 0.0) -> bool:
	return layout.is_water(x, z, margin)


## The height of the water at (x, z), a pond's, the river's or the tide's; LevelGenerator.WATER_NONE where there is
## none. The ground may still stand higher (is_water).
func water_surface(x: float, z: float) -> float:
	var surface := layout.water_at(x, z)
	if tide and height_at(x, z) < tide.height:
		surface = maxf(surface, tide.height)
	return surface


## How thickly grass grows at (x, z), 0 to 1; 0 on a level built without a picture.
func grass_at(x: float, z: float) -> float:
	var n := layout.samples()
	var i := clampi(roundi(x + outer_half), 0, n - 1)
	var j := clampi(roundi(z + outer_half), 0, n - 1)
	return _view.grass[j * n + i] if _view and _view.grass.size() == n * n else 0.0


## height_at without the masts and spires that go on up from a piece's boxes: what a flyer keeps over. It passes
## through those rather than rising a hundred metres over each.
func hover_at(x: float, z: float) -> float:
	var h := height_at(x, z)
	if _in_boxes.is_empty():
		return h
	var k := floori((z + outer_half) / HCELL) * _hsize + floori((x + outer_half) / HCELL)
	return _in_boxes.get(k, h)


## Whether height_at here is that of something a piece stacks above its boxes.
func stacked_at(x: float, z: float) -> bool:
	return not _in_boxes.is_empty() and _in_boxes.has(floori((z + outer_half) / HCELL) * _hsize + floori((x + outer_half) / HCELL))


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
## away: the planet is not to be heard (World.planet_left).
func update_local(p: Vector3, delta: float, time: float = 0.0, away: bool = false) -> void:
	if _graphics_revision != Settings.graphics_revision:
		apply_graphics()
	if _weather_view:
		_weather_view.advance(time, delta, p, away)
	if tide:
		tide.advance(time)
		if _tide_view:
			_tide_view.advance(delta, away)
	update_outside(distance_outside(p), delta)
	if _scatter:
		_scatter.follow(p)


## Client: the environment the level is seen in, null without a picture.
func surroundings() -> Environment:
	return _env


## Share of its speed kept by whoever has its feet at `p`: the sea holds those who stand in it (Level.tide).
func ground_mult(p: Vector3) -> float:
	return tide.share_at(p) if tide else 1.0


## Client: where up to `limit` bushes and flowers stand within `reach` of `p`.
func plants_near(p: Vector3, reach: float, limit: int) -> PackedVector3Array:
	return _scatter.plants_near(p, reach, limit) if _scatter else PackedVector3Array()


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
		for i in range(before, get_child_count()):
			_mist.append(get_child(i))
	for volume in _mist:
		(volume as FogVolume).visible = mist
	_env.volumetric_fog_enabled = mist
	if _border_mat:
		_border_mat.set_shader_parameter("steps", BORDER_STEPS if mist else BORDER_STEPS_LOW)
	_env.glow_enabled = bool(Settings.values.bloom)
	Graphics.apply_sun(_sun, SUN_SHADOW_DISTANCE, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	# Under a vault the sun is a light without a sky: its shadows would be the whole vault's.
	if layout.has_vault():
		_sun.shadow_enabled = false
	if _sky_mat:  # null: a mod's sky is not a shader
		_sky_mat.set_shader_parameter("planet_radius",
			air.planet_radius if _far_scenery() or air.planet_ring.a > 0.0 else 0.0)
	if _far_scenery() and _vista == null:
		Perf.step("level: vista")
		_vista = LevelVista.new()
		_vista.name = "Vista"
		add_child(_vista)
		_vista.build(_run_seed, outer_half)
	if _vista:
		_vista.visible = _far_scenery()
	if _view:
		_view.set_detail(float(Settings.values.detail_distance))
	Perf.step("level: scatter configure")
	_scatter.configure()


## Client: closes the haze in the further the local player is past the border (`outside` metres), smoothly.
func update_outside(outside: float, delta: float) -> void:
	if _env == null:
		return
	var want := LevelNoise.smooth(0.0, FOG_FADE_DISTANCE, outside)
	_fog_amount = lerpf(_fog_amount, want, 1.0 - exp(-FOG_FOLLOW * delta))
	# Where the fog is cleared one is not lost in it, and the haze begins farther off.
	var lost := _fog_amount * (1.0 - _fog_clear)
	var left := 1.0 - _fog_clear
	_env.fog_depth_end = lerpf(air.fog_end, minf(FOG_LOST_END, air.fog_end), sqrt(lost))
	_env.fog_depth_begin = lerpf(lerpf(air.fog_begin, FOG_LOST_BEGIN, lost), maxf(air.fog_begin, CLEAR_BEGIN), _fog_clear)
	_env.fog_depth_curve = lerpf(air.fog_curve, FOG_LOST_CURVE, lost)
	_env.fog_density = lerpf(air.fog_max, 1.0, lost)
	_env.fog_height_density = FOG_HEIGHT_DENSITY * left
	_env.fog_light_color = air.fog_color.lerp(air.fog_color_lost, lost) * _fog_light
	_env.fog_sky_affect = lerpf(0.5, 1.0, lost)
	if _mist_mat:
		_mist_mat.density = air.mist_density * left
	var tint: Color = air.tint * _picture_tint
	if _ramp.gradient.get_color(1) != tint:
		_ramp.gradient.set_color(1, tint)
	# Darkens along with the haze: the two stay one fog.
	if _border_mat:
		_border_mat.set_shader_parameter("color", air.border_color.lerp(air.fog_color_lost, lost * 0.7) * _fog_light)
		_border_mat.set_shader_parameter("opened", _fog_clear)
		_border_mat.set_shader_parameter("opened_at", _fog_clear_at)
	if _env.volumetric_fog_enabled:
		_env.volumetric_fog_density = lerpf(air.mist_air, air.mist_air_lost, lost) * left
	_turn_air()


## Client: the fog and the haze so many times as light as the planet's own, 1 for as they are: for a place out there that
## has a light of its own. It lasts until it is set again.
func light_fog(times: float) -> void:
	_fog_light = maxf(times, 0.0)


## Client: so much of the fog, 0 to 1, is gone for the player, and of the haze past the border round `at`: for a place
## out there that the fog keeps off. It lasts until it is set again.
func clear_fog(share: float, at: Vector3 = Vector3.ZERO) -> void:
	_fog_clear = clampf(share, 0.0, 1.0)
	_fog_clear_at = Vector2(at.x, at.z)


## Client: the light of the whole scene, sky too, takes this colour: the picture is multiplied by it, on top of the
## planet's own tint. White puts it back. For a place that changes the light round itself. It lasts until it is set again.
func tint_picture(color: Color) -> void:
	_picture_tint = color


## Client: the air and the light of the planet burning, over the planet's own (Hellfire.air). look: {"amount": 0 to
## 1, "haze": Color of what is far off, "light": Color of what falls on everything}.
func show_burning(look: Dictionary) -> void:
	if look.get("amount", 0.0) <= 0.0 and _burning.get("amount", 0.0) <= 0.0:
		return
	_burning = look
	_turn_air()


func _turn_air() -> void:
	if _env == null or _burning.is_empty():
		return
	var turned: float = _burning.amount
	var haze: Color = _burning.haze
	var light: Color = _burning.light
	_sun.light_color = air.sun_color.lerp(light, turned)
	_sun.light_energy = air.sun_energy * lerpf(1.0, 0.55, turned)
	# The cold sky no longer lights the shade: a dim warm light does.
	_env.ambient_light_color = haze.lerp(light, 0.25)
	_env.ambient_light_sky_contribution = 1.0 - turned
	_env.ambient_light_energy = air.ambient_energy * lerpf(1.0, 0.7, turned)
	if _fill:
		_fill.light_energy = air.fill_energy * lerpf(1.0, 0.55, turned)
	var fog: Color = air.fog_color.lerp(air.fog_color_lost, _fog_amount)
	_env.fog_light_color = fog.lerp(haze, turned)
	_env.volumetric_fog_albedo = air.mist_color.lerp(haze, turned)
	_env.volumetric_fog_density = lerpf(air.mist_air, air.mist_air_lost, _fog_amount) * lerpf(1.0, 0.2, turned)
	_border_mat.set_shader_parameter("color",
		air.border_color.lerp(air.fog_color_lost, _fog_amount * 0.7).lerp(haze, turned))
	# The mist on the ground is burnt off.
	if _mist_mat:
		_mist_mat.density = air.mist_density * lerpf(1.0, 0.12, turned)
		_mist_mat.albedo = air.mist_color.lerp(haze, turned)


## Client, for tests and screenshots: builds all the scatter round a point at once, instead of over frames.
func fill_scatter(p: Vector3) -> void:
	if _scatter:
		_scatter.fill(p)


## Number of scatter instances alive (grass, flowers, bushes, pebbles, debris).
func scatter_count() -> int:
	return _scatter.instance_count() if _scatter else 0


## Whether something can stand on the ground at p: dry, level enough, clear of props and of the target site.
func open_ground(p: Vector3) -> bool:
	return _chest_spot_ok(p)


func _chest_spot_ok(p: Vector3) -> bool:
	if target_rect.grow(3.0).has_point(Vector2(p.x, p.z)) or layout.is_barred(p.x, p.z):
		return false
	if not layout.is_firm(p.x, p.z, EDGE_CLEAR):
		return false
	if height_at(p.x, p.z) > p.y + 0.05 or layout.is_water(p.x, p.z, 1.0) or (tide and tide.floods(p)):
		return false
	if not vault.is_empty() and room(p.x, p.z) < HEADROOM:
		return false
	return absf(layout.terrain_at(p.x + 1.0, p.z) - p.y) < 0.7 and absf(layout.terrain_at(p.x, p.z + 1.0) - p.y) < 0.7


## Whether everything within `room` metres of `p` is dry open ground, about as high as `p`.
func _room_ok(p: Vector3, room: float) -> bool:
	if target_rect.grow(3.0 + room).has_point(Vector2(p.x, p.z)):
		return false
	for ring: float in [0.5, 1.0, 1.4]:
		for k in 8:
			var at := p + Vector3(room * ring, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 8.0)
			var ground := layout.terrain_at(at.x, at.z)
			if height_at(at.x, at.z) > ground + 0.05 or layout.is_water(at.x, at.z, 0.5) or layout.is_barred(at.x, at.z) \
					or (tide and tide.floods(at)) \
					or (not vault.is_empty() and room(at.x, at.z) < HEADROOM) \
					or absf(ground - p.y) > minf(ROOM_STEP, room * ROOM_SLOPE) * maxf(ring, 1.0):
				return false
	return true


# --- Collision and height map -------------------------------------------------

## The terrain as trimesh chunks (terrain_chunks), and the invisible wall round the generated square.
func _build_collision(chunks: Array) -> void:
	var side := outer_half * 2.0
	var wall_top := WALL_BODY_HEIGHT + maxf(layout.highest, 0.0)
	var wall_depth := maxf(WALL_DEPTH, WALL_HEIGHT - layout.lowest)
	var wall_mid := (wall_top - wall_depth) * 0.5
	var wall_h := wall_top + wall_depth
	for side_sign in [-1.0, 1.0]:
		_static_box(Vector3(side_sign * (outer_half + 1.0), wall_mid, 0.0), Vector3(2.0, wall_h, side + 4.0))
		_static_box(Vector3(0.0, wall_mid, side_sign * (outer_half + 1.0)), Vector3(side + 4.0, wall_h, 2.0))
	for chunk: Array in chunks:
		if (chunk[2] as PackedVector3Array).is_empty():
			continue
		add_child(_terrain_body(chunk[0], chunk[1], chunk[2]))
		await _rest()


func _build_vault(chunks: Array) -> void:
	for chunk: Array in chunks:
		if (chunk[2] as PackedVector3Array).is_empty():
			continue
		var body := _terrain_body(chunk[0], chunk[1], chunk[2])
		body.name = "Vault%d_%d" % [chunk[0], chunk[1]]
		add_child(body)
		await _rest()


## What stands on the pieces, into the collision and onto the height map: the model of the piece as it is seen
## (PieceSolid), or its boxes when it has none. And the boxes a mod's generator put down by itself (Layout.add_box).
func _build_props(pieces: Array[LevelPieceDef]) -> void:
	_in_boxes.clear()
	_ledges.clear()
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
			var place := Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER), at)
			_static_model(solid, place)
			if layout.get_meta(HIGH_ON_MODELS, false):
				_note_ledges(solid, place, piece.rotated_boxes(pl.rot))
			for b: Array in piece.rotated_boxes(pl.rot):
				if b.size() > 6 and not bool(b[6]):
					_roof(at + Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))
			continue
		for b: Array in piece.rotated_boxes(pl.rot):
			var middle := at + Vector3(b[0], b[1], b[2])
			var size := Vector3(b[3], b[4], b[5])
			_static_box(middle, size)
			if b.size() > 6 and not bool(b[6]):
				_roof(middle, size)
			else:
				_rasterize(middle, size)
	for faces: PackedVector3Array in layout.solids:
		_static_faces(faces)
	for b: Array in layout.drawn_boxes:
		_static_box(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))
		if b.size() > 7 and not bool(b[7]):
			_roof(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))
		else:
			_rasterize(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))


## Collision a generator asked for by its triangles (Layout.solids), solid from both sides.
func _static_faces(faces: PackedVector3Array) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


## Where the model is under the middle of each box wide enough for a chest, for high_points(): not the box's own top,
## which a ragged root is over in one place and under in another. The point is one the grid was made from (the middle of
## a cell of the model), so the model is there; with no model round the middle the box holds no place (-INF).
func _note_ledges(solid: PieceSolid, place: Transform3D, boxes: Array) -> void:
	for b: Array in boxes:
		if b[3] < HIGH_SIZE or b[5] < HIGH_SIZE:
			continue
		var middle := place.origin + Vector3(b[0], b[1], b[2])
		var local := place.affine_inverse() * middle
		var at := Vector2i(floori(local.x / HCELL + solid.columns * 0.5), floori(local.z / HCELL + solid.rows * 0.5))
		var best := Vector3(middle.x, -INF, middle.z)
		var near := INF
		for j in range(maxi(at.y - 1, 0), mini(at.y + 2, solid.rows)):
			for i in range(maxi(at.x - 1, 0), mini(at.x + 2, solid.columns)):
				var top := solid.tops[j * solid.columns + i]
				var cell := solid.cell_middle(i, j)
				var off := cell.distance_squared_to(Vector2(local.x, local.z))
				if top != PieceSolid.NO_TOP and off < near:
					near = off
					best = place * Vector3(cell.x, top, cell.y)
		_ledges.get_or_add(Vector2i(floori(middle.x), floori(middle.z)), []).append([Vector2(middle.x, middle.z), best])


## The point noted for the box with its middle at (x, z), null for a box of no model.
func _ledge(x: float, z: float) -> Variant:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for entry: Array in _ledges.get(Vector2i(floori(x) + dx, floori(z) + dz), []):
				if (entry[0] as Vector2).distance_to(Vector2(x, z)) < 0.01:
					return entry[1]
	return null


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
			var gx := floori((p.x + outer_half) / HCELL)
			var gz := floori((p.z + outer_half) / HCELL)
			# A generator of a mod's may stand something past the edge of its own map.
			if gx < 0 or gz < 0 or gx >= _hsize or gz >= _hsize:
				continue
			var k := gz * _hsize + gx
			var cell := j * solid.columns + i
			if solid.in_boxes.has(cell):
				var low: float = p.y - (top - float(solid.in_boxes[cell]))
				_in_boxes[k] = maxf(_in_boxes.get(k, heights[k]), low)
			heights[k] = maxf(heights[k], p.y)


## A chunk's body sits at its lowest corner (terrain sample (gx0, gz0)).
func _terrain_body(gx0: int, gz0: int, faces: PackedVector3Array) -> StaticBody3D:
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


## The terrain's collision: [gx0, gz0, faces] for every square of CHUNK metres. Each metre square is cut along its
## (x0, z0) - (x1, z1) diagonal, the same way the visuals, the Blender models and the enemies' height map read it.
## Arithmetic alone: on any thread.
static func terrain_chunks(p_layout: LevelGenerator.Layout, parallel: bool) -> Array:
	var n := p_layout.samples()
	var quads := n - 1
	var across := ceili(float(quads) / CHUNK)
	var t := p_layout.terrain
	var v := p_layout.vault
	var abyss := p_layout.abyss
	var out: Array = []
	out.resize(across * across)
	LevelTerrain.each(out.size(), func(index: int) -> void:
		var gx0 := posmod(index, across) * CHUNK
		var gz0 := int(float(index) / across) * CHUNK
		var w := mini(CHUNK, quads - gx0)
		var d := mini(CHUNK, quads - gz0)
		var faces := PackedVector3Array()
		faces.resize(w * d * 6)
		var f := 0
		for j in d:
			for i in w:
				var k := (gz0 + j) * n + gx0 + i
				var a := Vector3(i, t[k], j)
				var e := Vector3(i + 1, t[k + n + 1], j + 1)
				var b := Vector3(i + 1, t[k + 1], j)
				var c := Vector3(i, t[k + n], j + 1)
				# Under a vault a steep square may be cut the other way, as it is drawn.
				var other := not v.is_empty() and LevelTerrain.saws(t, k, n)
				# Over a void only the triangles that are ground.
				var halves := 3
				if abyss > -INF:
					halves = LevelGenerator.ground_halves(t[k], t[k + 1], t[k + n], t[k + n + 1], abyss)
					if halves == 0:
						continue
					other = halves & 4 != 0
				faces[f] = a
				faces[f + 1] = b
				faces[f + 2] = c if other else e
				faces[f + 3] = b if other else a
				faces[f + 4] = e
				faces[f + 5] = c
				f += 6
				if halves & 3 != 3:
					if halves & 1 == 0:
						for s in 3:
							faces[f - 6 + s] = faces[f - 3 + s]
					f -= 3
				# Ground deep in the rock of the vault is left out.
				elif not v.is_empty():
					var first := LevelTerrain.buried(t, v, k, k + 1, k + (n if other else n + 1))
					var second := LevelTerrain.buried(t, v, k + (1 if other else 0), k + n + 1, k + n)
					if first and not second:
						for s in 3:
							faces[f - 6 + s] = faces[f - 3 + s]
					f -= 3 * (int(first) + int(second))
		faces.resize(f)
		out[index] = [gx0, gz0, faces], parallel)
	return out


## The vault's collision, chunk by chunk as the ground's, its triangles turned to face down.
static func vault_collision(p_layout: LevelGenerator.Layout, parallel: bool) -> Array:
	var n := p_layout.samples()
	var quads := n - 1
	var across := ceili(float(quads) / CHUNK)
	var t := p_layout.terrain
	var v := p_layout.vault
	var out: Array = []
	out.resize(across * across)
	LevelTerrain.each(out.size(), func(index: int) -> void:
		var gx0 := posmod(index, across) * CHUNK
		var gz0 := int(float(index) / across) * CHUNK
		var faces := PackedVector3Array()
		for j in mini(CHUNK, quads - gz0):
			for i in mini(CHUNK, quads - gx0):
				var k := (gz0 + j) * n + gx0 + i
				var a := Vector3(i, v[k], j)
				var b := Vector3(i + 1, v[k + 1], j)
				var e := Vector3(i + 1, v[k + n + 1], j + 1)
				var c := Vector3(i, v[k + n], j + 1)
				# Cut as it is drawn, facing down.
				var other := a.y + b.y + c.y + e.y < INF and LevelTerrain.saws(v, k, n)
				var third := n if other else n + 1
				if a.y + b.y + (c.y if other else e.y) < INF and not LevelTerrain.buried(t, v, k, k + 1, k + third):
					faces.append(a)
					faces.append(c if other else e)
					faces.append(b)
				var from := 1 if other else 0
				if (b.y if other else a.y) + e.y + c.y < INF and not LevelTerrain.buried(t, v, k + from, k + n + 1, k + n):
					faces.append(b if other else a)
					faces.append(c)
					faces.append(e)
		out[index] = [gx0, gz0, faces], parallel)
	return out


## The vault per cell of the height map, read as its triangles; INF where a corner of the square is under open sky.
static func vault_heights(p_layout: LevelGenerator.Layout, parallel: bool) -> PackedFloat32Array:
	var v := p_layout.vault
	var n := p_layout.samples()
	var per := int(1.0 / HCELL)
	var hsize := int(p_layout.outer_half() * 2.0 / HCELL)
	var strips: Array = []
	strips.resize(n - 1)
	LevelTerrain.each(n - 1, func(j: int) -> void:
		var strip := PackedFloat32Array()
		strip.resize(hsize * per)
		for i in n - 1:
			var k := j * n + i
			var h00 := v[k]
			var h10 := v[k + 1]
			var h01 := v[k + n]
			var h11 := v[k + n + 1]
			var open := h00 + h10 + h01 + h11 == INF
			for dz in per:
				var fz := (dz + 0.5) / per
				var row := dz * hsize + i * per
				for dx in per:
					strip[row + dx] = INF if open else LevelGenerator.triangle_height(h00, h10, h01, h11, (dx + 0.5) / per, fz)
		strips[j] = strip, parallel)
	var out := PackedFloat32Array()
	for strip: PackedFloat32Array in strips:
		out.append_array(strip)
	out.resize(hsize * hsize)
	return out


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


## The enemies' height map without the props (_build_props adds them): the terrain read exactly as the collision
## triangles. Arithmetic alone: on any thread.
static func terrain_heights(p_layout: LevelGenerator.Layout, parallel: bool) -> PackedFloat32Array:
	var t := p_layout.terrain
	var n := p_layout.samples()
	var per := int(1.0 / HCELL)
	var hsize := int(p_layout.outer_half() * 2.0 / HCELL)
	var abyss := p_layout.abyss
	# One metre of rows of cells to an index.
	var strips: Array = []
	strips.resize(n - 1)
	LevelTerrain.each(n - 1, func(j: int) -> void:
		var strip := PackedFloat32Array()
		strip.resize(hsize * per)
		for i in n - 1:
			var k := j * n + i
			var h00 := t[k]
			var h10 := t[k + 1]
			var h01 := t[k + n]
			var h11 := t[k + n + 1]
			var holed := abyss > -INF and minf(minf(h00, h10), minf(h01, h11)) < abyss
			for dz in per:
				var fz := (dz + 0.5) / per
				var row := dz * hsize + i * per
				for dx in per:
					strip[row + dx] = LevelGenerator.firm_height(h00, h10, h01, h11, (dx + 0.5) / per, fz, abyss) if holed \
						else LevelGenerator.triangle_height(h00, h10, h01, h11, (dx + 0.5) / per, fz)
		strips[j] = strip, parallel)
	var out := PackedFloat32Array()
	for strip: PackedFloat32Array in strips:
		out.append_array(strip)
	out.resize(hsize * hsize)
	return out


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


# --- Roofs and boxes put during play ------------------------------------------------

func cells_on_side() -> int:
	return _hsize


## Puts a box on the ground (or over it) during play, under a name of the caller's; put_box() with the same name
## moves it.
func put_box(key: String, center: Vector3, size: Vector3, yaw: float = 0.0, walkable: bool = true) -> void:
	if stamps == null:
		stamps = LevelStamps.new(self)
	stamps.put(key, center, size, yaw, walkable)


func take_box(key: String) -> void:
	if stamps:
		stamps.take(key)


## Whether anything at all is overhead anywhere: roofs, or a vault.
func has_roofs() -> bool:
	return not roofs.is_empty() or not vault.is_empty()


## Whether `p` is inside something overhead: a roof, or the rock of the vault.
func in_roof(p: Vector3) -> bool:
	var k := _cell_of(p.x, p.z)
	if k < 0:
		return false
	if not vault.is_empty() and p.y >= vault[k]:
		return true
	if roofs.is_empty():
		return false
	var r: Variant = roofs.get(k)
	return typeof(r) != TYPE_NIL and p.y >= (r as Vector2).x and p.y <= (r as Vector2).y


## Where the roof or the vault over (x, z) begins, for a body `tall` metres high to stay under; INF with nothing there.
## A roof with no room under it (one resting on a wall) does not count; the vault always does: in its rock there is no
## room at all.
func ceiling(x: float, z: float, tall: float) -> float:
	if vault.is_empty() and roofs.is_empty():
		return INF
	var k := _cell_of(x, z)
	var over := vault[k] if k >= 0 and not vault.is_empty() else INF
	var r: Variant = roofs.get(k)
	if typeof(r) == TYPE_NIL or (r as Vector2).x - height_at(x, z) < tall + 0.3:
		return over
	return minf(over, (r as Vector2).x)


## Whether `p` is on top of (or above) a roof. Nothing is over the vault.
func over_roof(p: Vector3) -> bool:
	var r: Variant = roofs.get(_cell_of(p.x, p.z))
	return typeof(r) != TYPE_NIL and p.y >= (r as Vector2).y


## `p`, brought down under the roof over it if a body `tall` metres high would not fit under the roof from there.
func under_roof(p: Vector3, tall: float) -> Vector3:
	var roof := ceiling(p.x, p.z, tall)
	if p.y + tall > roof:
		p.y = roof - tall - 0.1
	return p


## Whether there is a vault over any of the level.
func has_vault() -> bool:
	return not vault.is_empty()


## Under a vault: whether a body `tall` metres high may not step from `from` to (x, z): it does not fit there and has
## less room there than where it is (so that nothing is held fast by rock it already touches).
func no_room(from: Vector3, x: float, z: float, tall: float) -> bool:
	var there := room(x, z)
	return there < tall and there < room(from.x, from.z)


## The height between the ground and the vault over (x, z), metres: INF under open sky and on a level without one,
## nothing or less in solid rock.
func room(x: float, z: float) -> float:
	if vault.is_empty():
		return INF
	var k := _cell_of(x, z)
	return 0.0 if k < 0 else vault[k] - heights[k]


## `p`, or the nearest place about it with room for a body `tall` metres high under the vault (p itself if none is
## found near). On a level without a vault, p.
func into_open(p: Vector3, tall: float) -> Vector3:
	if vault.is_empty() or room(p.x, p.z) >= tall + 0.3:
		return p
	for ring in range(1, 41):
		var around := maxi(8, ring * 3)
		for k in around:
			var at := p + Vector3(ring, 0.0, 0.0).rotated(Vector3.UP, TAU * k / around)
			if room(at.x, at.z) >= tall + 0.3:
				return Vector3(at.x, height_at(at.x, at.z), at.z)
	return p


## Under a vault: every place in the map a player on foot gets to from the spawn with the default jump and back again,
## one for every 2 x 2 metres, on the ground with HEADROOM over it. Empty on a level without a vault.
func open_spots() -> PackedVector3Array:
	return _spots


## Whether (x, z) is among the places walked to from the spawn and back (open_spots); true everywhere on a level without
## a vault.
func is_open(x: float, z: float) -> bool:
	if _open.is_empty():
		return true
	var half := layout.outer_half()
	var n := layout.samples()
	var i := roundi(x + half)
	var j := roundi(z + half)
	return i >= 0 and j >= 0 and i < n and j < n and _open[j * n + i] == 2


## For LevelPrep, of a layout with a vault or a void: [the spots of open_spots, a mark for every sample of the terrain, 2 where a
## player gets from the spawn and back]. A pit that can be dropped into and not climbed out of is not walked.
static func walked(p_layout: LevelGenerator.Layout) -> Array:
	var n := p_layout.samples()
	var half := p_layout.outer_half()
	var from := p_layout.spawn_rect.get_center()
	# Inside the map, whatever a generator of a mod's says.
	var first := clampi(int(from.y + half), 0, n - 1) * n + clampi(int(from.x + half), 0, n - 1)
	var mark := PackedByteArray()
	mark.resize(n * n)
	# There, then back again within what was got to.
	_flood(p_layout, first, mark, 0, false)
	_flood(p_layout, first, mark, 1, true)
	var spots := PackedVector3Array()
	var t := p_layout.terrain
	var inside := p_layout.map_half() - 5.0
	for j in range(0, n, 2):
		var z := j - half
		if absf(z) >= inside:
			continue
		for i in range(0, n, 2):
			if mark[j * n + i] == 2 and absf(i - half) < inside and p_layout.is_firm(i - half, z, EDGE_CLEAR):
				spots.append(Vector3(i - half, t[j * n + i], z))
	return [spots, mark]


## Spreads from `first` over the samples marked `over`, marking them `over` + 1; `back`: against the way walked.
static func _flood(p_layout: LevelGenerator.Layout, first: int, mark: PackedByteArray, over: int, back: bool) -> void:
	var n := p_layout.samples()
	var t := p_layout.terrain
	var v := p_layout.vault
	var climb := PlayerMotor.DEFAULT_JUMP_HEIGHT
	var around: Array[int] = [1, -1, n, -n]
	var queue := PackedInt32Array([first])
	mark[first] = over + 1
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		for d in around:
			var o := k + d
			if o < 0 or o >= n * n or mark[o] != over or t[o] < p_layout.abyss:
				continue
			if (t[k] - t[o] if back else t[o] - t[k]) > climb or (not v.is_empty() and v[o] - maxf(t[o], t[k]) < HEADROOM):
				continue
			mark[o] = over + 1
			queue.append(o)


func _cell_of(x: float, z: float) -> int:
	var cx := floori((x + outer_half) / HCELL)
	var cz := floori((z + outer_half) / HCELL)
	return -1 if cx < 0 or cz < 0 or cx >= _hsize or cz >= _hsize else cz * _hsize + cx


func _roof(center: Vector3, size: Vector3) -> void:
	write_box(LevelStamps.cells(self, center, size, 0.0), center, size, 0.0, false)


## For LevelStamps: writes a box turned by `yaw` over the cells of `rect` whose middle it covers, onto the height map,
## or onto the roofs if it is not walkable.
func write_box(rect: Rect2i, center: Vector3, size: Vector3, yaw: float, walkable: bool) -> void:
	var half := Vector2(maxf(size.x * 0.5, LevelStamps.MIN_HALF), maxf(size.z * 0.5, LevelStamps.MIN_HALF))
	var top := center.y + size.y * 0.5
	var bottom := center.y - size.y * 0.5
	var c := cos(yaw)
	var s := sin(yaw)
	for z in range(rect.position.y, rect.end.y):
		var dz := (z + 0.5) * HCELL - outer_half - center.z
		for x in range(rect.position.x, rect.end.x):
			var dx := (x + 0.5) * HCELL - outer_half - center.x
			if absf(dx * c - dz * s) > half.x + 0.0001 or absf(dx * s + dz * c) > half.y + 0.0001:
				continue
			var k := z * _hsize + x
			if walkable:
				heights[k] = maxf(heights[k], top)
			else:
				var had: Variant = roofs.get(k)
				roofs[k] = Vector2(bottom, top) if had == null \
					else Vector2(minf((had as Vector2).x, bottom), maxf((had as Vector2).y, top))


## For LevelStamps: the cells of `rect` as they were before anything was put on them.
func restore_cells(rect: Rect2i, base: PackedFloat32Array, base_roofs: Dictionary) -> void:
	for z in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var k := z * _hsize + x
			heights[k] = base[k]
			if base_roofs.has(k):
				roofs[k] = base_roofs[k]
			else:
				roofs.erase(k)


# --- Visuals (clients) ------------------------------------------------------------

func _build_visuals(pieces: Array[LevelPieceDef], run_seed: int) -> void:
	Perf.step("level: terrain view")
	_view = TerrainView.new()
	_view.name = "Terrain"
	add_child(_view)
	var by_id: Dictionary = {}
	for p in pieces:
		by_id[p.id] = p
	await _view.build(layout, _structure_sites(by_id), _rest if _spread else Callable())
	await _begin_step(0.97)
	Perf.step("level: ground blend")
	GroundBlend.use(layout, _view)
	# Under a vault there is no far off to see, and round a void there is no far land.
	if not layout.has_vault() and not layout.has_abyss():
		Perf.step("level: far ground")
		var land := FarGround.new()
		land.build(layout)
		add_child(land)
	await _new_frame()  # the ground's shaders are made as it is first drawn: not in one frame with the pieces'
	Perf.step("level: piece visuals")
	var stood: Array[Node3D] = []
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece":
			continue
		var piece: LevelPieceDef = by_id.get(pl.id, LevelBuiltinPieces.flat())
		var node := _piece_visual(piece, pl)
		if node:
			stood.append(node)
		await _rest()
	if PlanetDef.current and PlanetDef.current.merge_pieces:
		Perf.step("level: merge pieces")
		await LevelMerge.merge(self, stood, _rest if _spread else Callable())
	Perf.step("level: layout models and boxes")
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
	Perf.step("level: scatter setup")
	var scatter := LevelScatter.new()
	scatter.name = "Scatter"
	add_child(scatter)
	await scatter.setup(layout, _view, run_seed, _rest if _spread else Callable())
	_scatter = scatter  # not before: it cannot be asked anything while its meshes are being made


## Where the structures and the other paved pieces stand, for the paving round them: Vector3(x, z, radius in metres).
func _structure_sites(by_id: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and pl.props and by_id.has(pl.id) and (by_id[pl.id].has_tag(LevelPieceDef.TAG_STRUCTURE)
				or by_id[pl.id].has_tag(LevelPieceDef.TAG_PAVED)):
			out.append(Vector3(pl.center.x, pl.center.z, maxi(pl.size.x, pl.size.y) * BLOCK * 0.4))
	return out


## What stands on a piece: its model, turned and lifted onto the relief (a `terrain` node in it is ignored);
## without a model, its props drawn as plain boxes. When the river or a crater took the piece's props
## (`props` false, and its boxes are gone) its props model is left out, so what is seen is what collides.
func _piece_visual(piece: LevelPieceDef, pl: Dictionary) -> Node3D:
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
		if piece.has_tag(LevelPieceDef.TAG_DRAPE):
			LevelDrape.drape(node, layout)
		if not pl.props:
			for child in node.get_children():
				if not String(child.name).ends_with("_decor"):
					child.free()
		return node
	if not pl.props:
		return null
	var color: Color = air.structure_color if piece.has_tag(LevelPieceDef.TAG_STRUCTURE) else air.rock_color
	for b: Array in piece.rotated_boxes(pl.rot):
		_draw_box(center + lift + Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]), color)
	return null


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


## Where the level's key light comes from, a unit vector.
func sun_toward() -> Vector3:
	return _sun.basis.z if _sun else Vector3.UP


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
	# Where a storm comes from and a strip of light lies: the side of the sea, else the sun's.
	var side := Vector3(layout.sea.x, 0.0, layout.sea.y) if layout.sea != Vector2.ZERO else Vector3(to_sun.x, 0.0, to_sun.z)
	_sky_mat.set_shader_parameter("side", side.normalized())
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
	_env.fog_height_density = FOG_HEIGHT_DENSITY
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
	_border_fog()
	show_air(air)
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	add_child(_sun)


## Client: the light of the shaded side (LevelAtmosphere.fill_energy), from across the sun.
func _show_fill() -> void:
	if _fill == null:
		if air.fill_energy <= 0.0:
			return
		_fill = DirectionalLight3D.new()
		_fill.name = "Fill"
		_fill.light_specular = 0.0
		# The sky draws one sun.
		_fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		add_child(_fill)
	_fill.rotation = Vector3(deg_to_rad(air.fill_pitch), deg_to_rad(air.sun_yaw + 180.0), 0.0)
	_fill.light_color = air.fill_color
	_fill.light_energy = air.fill_energy
	_fill.visible = air.fill_energy > 0.0


## Client: from now on the air is this (LevelAtmosphere fields; the weather changes it). The haze follows in
## update_outside. The sun stays where it is. `with_sky` false leaves the sky as it was: painting it lights the scene anew.
func show_air(p_air: Dictionary, with_sky: bool = true) -> void:
	air = p_air
	if _env == null:
		return
	_sun.light_color = air.sun_color
	_sun.light_energy = air.sun_energy
	_sun.shadow_opacity = air.shadow_opacity
	_show_fill()
	_env.ambient_light_energy = air.ambient_energy
	# A colour of its own for the shade, where the sky is not what lights it (under a vault).
	var own: bool = air.ambient_color.a > 0.0
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if own else Environment.AMBIENT_SOURCE_SKY
	if own:
		_env.ambient_light_color = air.ambient_color
		_env.ambient_light_sky_contribution = 0.0
	_env.tonemap_exposure = air.exposure
	_env.adjustment_saturation = air.saturation
	_env.adjustment_contrast = air.contrast
	if _ramp.gradient.get_color(1) != air.tint:
		_ramp.gradient.set_color(1, air.tint)
	_env.volumetric_fog_albedo = air.mist_color
	if _view:
		_view.show_water(air)
	if _mist_mat:
		_mist_mat.density = air.mist_density
		_mist_mat.albedo = air.mist_color
	if _border_mat:
		_border_mat.set_shader_parameter("density", air.border_density * BORDER_DENSITY)
	if with_sky and _sky_mat:
		for p: String in LevelAtmosphere.SKY:
			_sky_mat.set_shader_parameter(p, air[LevelAtmosphere.SKY[p]])
	GroundColors.mist(air)
	_turn_air()


## The fog past the border of the playable map, thickening so slowly that no edge shows (border_fog.gdshader).
func _border_fog() -> void:
	_border_mat = ShaderMaterial.new()
	_border_mat.shader = preload("res://src/client/border_fog.gdshader")
	_border_mat.render_priority = BORDER_PRIORITY
	_border_mat.set_shader_parameter("noise_tex", VoidFog.noise())
	_border_mat.set_shader_parameter("map_half", map_half)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mi := MeshInstance3D.new()
	mi.name = "BorderFog"
	mi.mesh = quad
	mi.material_override = _border_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader puts it before the camera: always in view.
	mi.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	# Round a void the far things are seen past the border: no bank of fog stands before them.
	mi.visible = not layout.has_abyss()
	add_child(mi)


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
	# Ground below the usual box (a run with relief) is inside it too: the box grows both ways, its middle (the
	# height the mist thins out from) stays where it was.
	var middle: float = air.mist_height * 0.5 - 6.0
	var tall := maxf(air.mist_height, (middle - layout.lowest + 1.0) * 2.0)
	vol.size = Vector3(outer_half * 2.0, tall, outer_half * 2.0)
	vol.position = Vector3(0.0, middle, 0.0)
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
	return bool(Settings.values.get("far_scenery", true)) and not layout.has_vault()
