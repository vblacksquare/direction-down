extends Node3D
## Client: hides the hard line where what stands on the level goes into the ground: its wood (trunks, roots, stumps, fallen
## logs, the great roots grown by roots_view.gd) and its stones, walls and wrecks. Along all of it that meets the terrain
## it lays a skirt: a low ragged bank of moss, earth, ash or snow against it, and grass, reeds or dry straw growing out of
## it, all in the colour and with the drawing of the ground under them; bark and stone themselves take that colour at
## their foot (ground_blend.gdshaderinc). Where the foot
## of a model hangs over its ground (a snag over lowered water) roots of its own bark reach down to the bed. Drawn
## only: nothing here is walked into, and neither the enemies' grid nor the places of chests know of it.
##
## It needs nothing of a piece but the names of its materials, so the pieces of a mod get it too. A mod gives its
## planet a look of its own by setting `styles[id]` (keys as in PLAIN below). The lines are found and the instances
## worked out on a worker thread, so a level does not stand still for them: they are there a moment after it.

const TreeView := preload("tree_view.gd")
const NAME := "TreeGround"

## Heights over a piece's own ground at which its outline is taken, and how far apart they are: the one nearest to
## the terrain under a spot is the line the eye sees there.
const LOWEST := -0.9
const HIGHEST := 1.2
const STEP := 0.3
## Metres between two spots of an outline, and of the line one skirt covers.
const SPOT := 0.5
const SEG := 1.5
## The most skirts a level lays at full grass density: a map with more line than that is thinned evenly.
const MOST := 34000
## Wood that lies flatter than this (the y of its normal) has no line where it meets the ground: it is a floor.
const FLAT := 0.85
## Floats of one spot of an outline: x, z, the way out (x, z; twice as long from stone as from wood), 1 where nothing
## stands lower.
const SPAN := 5
## Floats of one skirt in a MultiMesh: its transform, then metres of its bank, of its growth, of air under the wood, and 1 at stone.
const STRIDE := 16
## The side of a square of ground whose skirts are drawn as one, metres, and how far they are seen.
const CELL := 40.0
## The growth at stone is no higher than this, metres, and stone that hangs higher than this over the ground has no foot.
const STONE_TALL := 0.42
const STONE_HANGS := 0.35
const SEEN := 45.0
## Wood whose foot hangs this high over its ground is given roots down to it, metres.
## The most a bank is raised to close the air under wood that hangs, metres: higher, it would stand as a wall.
const GAP := 0.35
const HANGS := 0.35
## What of a model is no body that stands on the ground: leaves and blades, light, water, what lies or hangs on the rest,
## and what is drifted ground itself.
const LOOSE := "^(tree_leaf|leaf|crown|reed|bf_stalk|scatter|down|snow|shade|pelt|twig|fungus|cap|gill|sac|vein|crack|yolk|shell|rubble" \
		+ "|.*glow.*|eye|lamp|.*line|.*slit|.*void|.*ember|.*_far|nc_window|nc_puddle|nc_smoke)(\\.\\d+)?$"
## A part of a model no higher than this over its origin is meant to rest on the ground.
const RESTS := 0.45

## What lies and grows at the foot of the wood. tuft: "grass", "reed" or "straw"; many: the share of skirts with
## growth; tall: its height, metres; tip: how much lighter than the ground the blades end; tint, own: a colour of
## their own and how much of it they take; cover, covered: the colour of the bank beside the ground's, and how much
## of it; high, wide: metres of the bank; whole: how little its rim breaks into crumbs (0..1); grain, shade: how
## mottled and how light it is; lean: where the wind has laid the blades; sway: how much they stir; hanging: how far
## over the ground the lowest line of a model may be and still be met, the bank reaching up to it; water: the height of
## a sheet of water the planet draws itself, which the layout does not know of; stones: whether anything lies at the foot
## of stone and walls.
const PLAIN := {"water": -1000.0, "tuft": "grass", "many": 0.95, "tall": 0.75, "tip": 1.75, "tint": Color(0.4, 0.44, 0.24), "own": 0.2,
	"cover": Color(0.14, 0.19, 0.11), "covered": 0.4, "high": 0.16, "wide": 0.65, "whole": 0.0, "grain": 0.36,
	"shade": 0.9, "lean": Vector2.ZERO, "sway": 0.09, "hanging": 0.8, "drift": false,
	"stones": true}
const STYLES := {
	"": {"tall": 0.95, "tip": 2.5, "high": 0.18},
	"salt_waste": {"tuft": "straw", "many": 0.12, "tall": 0.4, "tint": Color(0.42, 0.42, 0.42), "own": 0.7,
		"cover": Color(0.5, 0.53, 0.6), "covered": 0.25, "high": 0.24, "wide": 1.0, "whole": 0.3, "grain": 0.12,
		"shade": 0.97, "drift": true},
	"barren_fields": {"tuft": "straw", "tall": 0.7, "tip": 1.8, "tint": Color(0.52, 0.42, 0.2), "own": 0.6,
		"cover": Color(0.25, 0.2, 0.12), "covered": 0.4, "high": 0.2},
	"great_roots": {"tall": 0.9, "tip": 1.75, "cover": Color(0.13, 0.22, 0.09), "covered": 0.6, "high": 0.2,
		"wide": 0.75, "hanging": 1.3},
	"warm_mire": {"water": -0.27, "tuft": "reed", "many": 0.8, "tall": 1.0, "tip": 1.8, "tint": Color(0.54, 0.52, 0.27), "own": 0.5,
		"cover": Color(0.11, 0.15, 0.08), "covered": 0.6, "high": 0.14, "hanging": 1.3},
	"frozen_reach": {"stones": false, "tuft": "straw", "many": 0.3, "tall": 0.5, "tint": Color(0.5, 0.45, 0.34), "own": 0.8,
		"cover": Color(0.5, 0.56, 0.68), "covered": 0.35, "high": 0.26, "wide": 1.15, "whole": 0.55, "grain": 0.06,
		"shade": 0.92, "drift": true},
	"storm_roost": {"tall": 0.65, "tip": 1.85, "tint": Color(0.56, 0.56, 0.38), "own": 0.4, "high": 0.26,
		"lean": Vector2(0.55, 0.3), "sway": 0.2},
	"native_city": {"stones": false, "tall": 0.55, "tint": Color(0.33, 0.47, 0.26), "own": 0.75, "cover": Color(0.14, 0.22, 0.1),
		"covered": 0.75, "high": 0.24, "wide": 0.6},
	"ashen_coast": {"tuft": "straw", "tall": 0.75, "tip": 2.0, "tint": Color(0.66, 0.6, 0.48), "own": 0.75,
		"cover": Color(0.2, 0.2, 0.21), "covered": 0.6, "high": 0.3},
	"hollow": {"stones": false, "many": 0.8, "tall": 0.5, "tint": Color(0.3, 0.42, 0.4), "own": 0.65,
		"cover": Color(0.1, 0.17, 0.14), "covered": 0.6, "high": 0.24},
}

## Planet id -> style, over STYLES: what a mod sets.
static var styles: Dictionary = {}
## For tests: every MultiMeshInstance3D keeps its floats as the meta "buffer" (a headless run cannot read them back).
static var keep_buffers := false
static var _loose: RegEx
## Model path (with "|decor" when only its decor stands, "|wood" when its stone is left out) ->
## [its outline (_outline), its feet (_feet), the mesh and surface its lowest wood is drawn with].
static var _outlines: Dictionary = {}

var _level: Level
var _style: Dictionary
## Spot -> metres of air under the wood there.
var _gaps: Dictionary = {}
var _skirts: Array[ArrayMesh] = []
## The same for the foot of stone and walls.
var _low: Array[ArrayMesh] = []
var _stilt: ArrayMesh
var _look: ShaderMaterial
## What is still to be covered: pieces as [outline key, place, draped], the meshes of the outlines not known yet as
## key -> [[vertices, normals, index], ...], the outlines known, and limbs as [spine, radii].
var _pieces: Array = []
var _raw: Dictionary = {}
var _known: Dictionary = {}
var _woods: Dictionary = {}
var _tubes: Array = []
var _share := 1.0
## The weights of sand, ash and slabs on the terrain (TerrainView.splat_b).
var _slabs := PackedByteArray()
var _task := -1
var _queued := false
## What the worker made: [square, mesh] -> floats of the skirts, and outline key -> floats of the stilts.
var _made: Dictionary = {}
var _stilts: Dictionary = {}


static func register(api: ModApi) -> void:
	var view: Script = load("res://mods/core/tree_ground.gd")
	api.on("level.dressed", func(ctx: Dictionary) -> void: view.of(ctx.level).cover_pieces())
	api.on("mods.reloaded", func(_ctx: Dictionary) -> void: _outlines.clear())


## The level's own, made on the first call.
static func of(level: Level) -> Node3D:
	var found := level.get_node_or_null(NAME) as Node3D
	if found:
		return found
	var made: Node3D = (load("res://mods/core/tree_ground.gd") as GDScript).new()
	made.name = NAME
	made.set("_level", level)
	made.call("_prepare", PlanetDef.current.id if PlanetDef.current else "")
	level.add_child(made)
	return made


## How many skirts and stilts it drew (for tests).
func count() -> int:
	var total := 0
	for node: Node in get_children():
		total += (node as MultiMeshInstance3D).multimesh.instance_count
	return total


## At the foot of every piece standing on the level.
func cover_pieces() -> void:
	var by_id: Dictionary = {}
	for piece in PlanetDef.pieces_of(PlanetDef.current):
		by_id[piece.id] = piece
	for pl: Dictionary in _level.layout.placements:
		if pl.kind != "piece" or not by_id.has(pl.id):
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		if piece.glb == "":
			continue
		var key := piece.glb + ("" if pl.props else "|decor") + ("" if _style.stones else "|wood")
		if _outlines.has(key):
			_known[key] = _outlines[key]
		elif not _raw.has(key):
			_raw[key] = _meshes(piece.glb, not pl.props)
		_pieces.append([key, Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER),
				(pl.center as Vector3) + Vector3(0.0, pl.lift, 0.0)), piece.has_tag(LevelPieceDef.TAG_DRAPE)])
	_later()


## At the sides of a limb of wood that lies in the ground or goes into it: its middle line and its radius along it.
func cover_tube(spine: PackedVector3Array, radii: PackedFloat32Array) -> void:
	_tubes.append([spine, radii])
	_later()


## Waits for what is still being worked out and draws it now (tests and photographs).
func finish() -> void:
	if _queued:
		_start()
	_apply()


## Once every maker of the level's wood has said its part.
func _later() -> void:
	if not _queued:
		_queued = true
		_start.call_deferred()


func _start() -> void:
	if not _queued:
		return
	_apply()
	_queued = false
	_share = clampf(float(Settings.values.grass_density), 0.0, 1.0)
	_task = WorkerThreadPool.add_task(_work, false, "tree ground")
	set_process(true)


func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_apply()


func _exit_tree() -> void:
	_wait()


## A level freed without ever standing in the tree: the worker still reads its ground.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_wait()


func _wait() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _apply() -> void:
	if _task >= 0:
		_wait()
		_outlines.merge(_known)
		for key: Array in _made:
			_instance(key[1], _look, _made[key], SEEN)
		_made.clear()
		for key: String in _stilts:
			# The bark the piece wears now: the planet has dressed its level by this time.
			var wood: Array = _known[key][2]
			if not wood.is_empty():
				_instance(_stilt, (wood[0] as Mesh).surface_get_material(wood[1]), _stilts[key], 0.0)
		_stilts.clear()
		_pieces.clear()
		_tubes.clear()
		_raw.clear()
		_woods.clear()
		_known.clear()
		_gaps.clear()
	set_process(false)


## The worker's part: nothing here touches the tree of nodes.
func _work() -> void:
	for key: String in _raw:
		var meshes: Array = _raw[key]
		_known[key] = [_outline(meshes), _feet(meshes), _lowest_wood(meshes)]
	var contacts: Array = []
	for entry: Array in _pieces:
		_piece_contacts(contacts, _known[entry[0]][0], entry[1], entry[2])
		if not entry[2]:
			_piece_stilts(entry[0], _known[entry[0]][1], entry[1])
	for tube: Array in _tubes:
		_tube_contacts(contacts, tube[0], tube[1])
	_cover(contacts)


func _piece_contacts(contacts: Array, slices: Array, place: Transform3D, draped: bool) -> void:
	for k in slices.size():
		var h := LOWEST + k * STEP
		if draped and absf(h) > STEP * 0.5:
			continue
		var spots: PackedFloat32Array = slices[k]
		for i in range(0, spots.size(), SPAN):
			var at := place * Vector3(spots[i], h, spots[i + 1])
			var over := 0.0
			if not draped:
				over = at.y - _surface(at.x, at.z)
				var reach := float(_style.hanging)
				if Vector2(spots[i + 2], spots[i + 3]).length_squared() > 2.0:
					reach = minf(reach, STONE_HANGS)
				if over < -STEP * 0.5 or over > (reach if spots[i + 4] > 0.5 else STEP * 0.5):
					continue
			var out := place.basis * Vector3(spots[i + 2], 0.0, spots[i + 3])
			contacts.append(Vector4(at.x, at.z, out.x, out.z))
			# What hangs high over its ground is met by growth that reaches up to it.
			if over > STEP:
				_gaps[Vector2i((Vector2(at.x, at.z) / SPOT).floor())] = over


func _tube_contacts(contacts: Array, spine: PackedVector3Array, radii: PackedFloat32Array) -> void:
	for i in spine.size() - 1:
		var a := spine[i]
		var b := spine[i + 1]
		var along := b - a
		var side := Vector2(-along.z, along.x).normalized()
		var steps := maxi(ceili(Vector2(along.x, along.z).length() / SPOT), 1)
		for s in steps:
			var t := float(s) / steps
			var at := a.lerp(b, t)
			var radius := lerpf(radii[i], radii[i + 1], t)
			var deep := _surface(at.x, at.z) - at.y
			if absf(deep) >= radius:
				continue
			var half := sqrt(radius * radius - deep * deep)
			# A limb that stands is met all round.
			if absf(along.y) > Vector2(along.x, along.z).length():
				var around := maxi(ceili(TAU * half / SPOT), 6)
				for k in around:
					var out := Vector2.from_angle(TAU * k / around)
					contacts.append(Vector4(at.x + out.x * half, at.z + out.y * half, out.x, out.y))
				break
			for way: float in [-1.0, 1.0]:
				contacts.append(Vector4(at.x + side.x * half * way, at.z + side.y * half * way, side.x * way, side.y * way))


func _prepare(planet: String) -> void:
	_style = PLAIN.merged(styles.get(planet, STYLES.get(planet, {})), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x47524F55
	for v in 2:
		_skirts.append(_skirt_mesh(rng, _style.tuft, _style.drift))
	# One kind at stone, where little grows: every kind is a node in every square.
	_low.append(_skirt_mesh(rng, "straw" if _style.tuft == "straw" else "grass", _style.drift))
	_stilt = _stilt_mesh()
	_look = _material()
	if _level._view:
		_slabs = _level._view.splat_b
	PlantBend.watch(_look)


func _material() -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = load("res://mods/core/tree_ground.gdshader")
	GroundColors.apply(made)
	GroundBlend.register(made)
	if _level.air.has("soil_color"):
		made.set_shader_parameter("ground_soil", _level.air.soil_color)
	made.set_shader_parameter("tip_light", _style.tip)
	made.set_shader_parameter("own_color", _style.tint)
	made.set_shader_parameter("own", _style.own)
	made.set_shader_parameter("cover_color", _style.cover)
	made.set_shader_parameter("covered", _style.covered)
	made.set_shader_parameter("crumbs", _style.whole)
	made.set_shader_parameter("grain_depth", _style.grain)
	made.set_shader_parameter("shade", _style.shade)
	made.set_shader_parameter("lean", _style.lean)
	made.set_shader_parameter("sway", _style.sway)
	made.set_shader_parameter("seen", SEEN)
	return made


## Where the eye sees wood meet the land at (x, z): the ground, or the water over it.
func _surface(x: float, z: float) -> float:
	var ground := _level.layout.terrain_at(x, z)
	if _level.layout.is_water(x, z):
		return maxf(ground, _level.water_surface(x, z))
	# The planet's own sheet of water (warm_mire) stands over whatever lies lower than it.
	return float(_style.water) if ground < float(_style.water) - 0.05 else ground


## A skirt for every SEG metres of the line, on each side of the wood it goes round.
func _cover(contacts: Array) -> void:
	var layout := _level.layout
	var reeds: bool = _style.tuft == "reed"
	# [square of the line, side] -> [sum of places, sum of ways out, how many, air under the wood, sum of squares]
	var lines: Dictionary = {}
	for spot: Vector4 in contacts:
		var at := Vector2(spot.x, spot.y)
		var out := Vector2(spot.z, spot.w).normalized()
		var side := posmod(roundi(out.angle() / (TAU / 4.0)), 4)
		var key := Vector3i(floori(at.x / SEG), floori(at.y / SEG), side)
		var line: Array = lines.get(key, [Vector2.ZERO, Vector2.ZERO, 0, 0.0, 0.0, 0])
		line[0] += at
		line[1] += out
		line[2] += 1
		line[3] = maxf(line[3], float(_gaps.get(Vector2i((at / SPOT).floor()), 0.0)))
		line[4] += at.length_squared()
		line[5] += 1 if Vector2(spot.z, spot.w).length_squared() > 2.0 else 0
		lines[key] = line
	var groups: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	for key: Vector3i in lines:
		var line: Array = lines[key]
		var at: Vector2 = line[0] / float(line[2])
		if layout.is_void(at.x, at.y) or (layout.target_rect.size != Vector2.ZERO and layout.target_rect.has_point(at)):
			continue
		rng.seed = hash(key)
		if rng.randf() >= _share * minf(float(MOST) / lines.size(), 1.0):
			continue
		# Nothing but a weed here and there is left against a wall that stands on paving.
		var paved := _paved(at)
		var stone := int(line[5]) * 2 > int(line[2])
		if stone and rng.randf() < paved * 0.93:
			continue
		var wet := _surface(at.x, at.y) > layout.terrain_at(at.x, at.y)
		if wet and (not reeds or int(line[5]) > 0):
			continue
		var out: Vector2 = (line[1] as Vector2).normalized()
		# High in one place and low in the next, or it is a collar round every trunk.
		var thick := clampf((LevelNoise.fbm(at.x, at.y, 2.6, 2, 771) - 0.25) * 2.0, 0.0, 1.0)
		var bank := float(_style.high) * lerpf(0.55, 1.35, thick) * rng.randf_range(0.8, 1.2)
		var grown := float(_style.tall) * lerpf(0.6, 1.25, thick) * rng.randf_range(0.8, 1.2)
		# Less gathers at the foot of a wall than of a tree, and least where the ground is paved.
		var bare := 0.6 * paved
		bank *= 1.0 - bare
		if stone:
			grown = minf(grown, STONE_TALL * lerpf(0.55, 1.25, thick) * rng.randf_range(0.8, 1.2)) * (1.0 - 0.5 * bare)
		if rng.randf() >= float(_style.many) * (1.0 - bare):
			grown = 0.0
		var gap := minf(float(line[3]), GAP)
		if wet:
			# A reed stands in its water as high over it as another out of it; no earth lies on water.
			bank = 0.0
			gap = 0.0
			grown += _surface(at.x, at.y) - layout.terrain_at(at.x, at.y) if grown > 0.0 else 0.0
		# As long as the piece of line it stands for, and a bit over, to meet the next.
		var spread := sqrt(maxf(float(line[4]) / float(line[2]) - (line[0] / float(line[2]) as Vector2).length_squared(), 0.0))
		var long := clampf(spread * 3.5 + 0.7, 0.9, SEG * 1.4) * rng.randf_range(0.9, 1.15)
		var wide := float(_style.wide) * rng.randf_range(0.75, 1.35)
		var at_square := Vector2i((at / CELL).floor())
		var kinds := _low if stone else _skirts
		var group := [at_square, kinds[rng.randi() % kinds.size()]]
		if not groups.has(group):
			groups[group] = PackedFloat32Array()
		var buffer: PackedFloat32Array = groups[group]
		# Across: along the line; forward: out from the wood.
		var turn := rng.randf_range(-0.15, 0.15)
		var way := out.rotated(turn)
		buffer.append_array(PackedFloat32Array([way.y * long, 0.0, way.x * wide, at.x,
				0.0, 1.0, 0.0, layout.terrain_at(at.x, at.y),
				-way.x * long, 0.0, way.y * wide, at.y,
				bank, grown, gap, 1.0 if stone else 0.0]))
		groups[group] = buffer
	_made = groups


## How much of the ground at a spot is slabs, 0 to 1.
func _paved(at: Vector2) -> float:
	var n := _level.layout.samples()
	var origin := _level.layout.outer_half() + 0.5
	var x := clampi(floori(at.x + origin), 0, n - 1)
	var z := clampi(floori(at.y + origin), 0, n - 1)
	return _slabs[(z * n + x) * 4 + 2] / 255.0 if not _slabs.is_empty() else 0.0


## Roots under the feet of a piece that hang over the ground or the bed of the water.
func _piece_stilts(key: String, feet: PackedVector4Array, place: Transform3D) -> void:
	var layout := _level.layout
	for foot: Vector4 in feet:
		var at := place * Vector3(foot.x, foot.y, foot.z)
		if layout.is_void(at.x, at.z):
			continue
		var bed := layout.terrain_at(at.x, at.z) - 0.3
		if at.y - bed < HANGS + 0.3:
			continue
		var thick := foot.w
		var tall := at.y + 0.25 - bed
		var yaw := fposmod(at.x * 2.3 + at.z * 3.1, TAU)
		var c := cos(yaw) * thick
		var s := sin(yaw) * thick
		var buffer: PackedFloat32Array = _stilts.get(key, PackedFloat32Array())
		buffer.append_array(PackedFloat32Array([c, 0.0, s, at.x, 0.0, tall, 0.0, bed, -s, 0.0, c, at.z,
				0.0, 0.0, 0.0, 0.0]))
		_stilts[key] = buffer


func _instance(mesh: ArrayMesh, look: Material, buffer: PackedFloat32Array, seen: float) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = buffer.size() / STRIDE
	many.buffer = buffer
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	if keep_buffers:
		node.set_meta("buffer", buffer)
	node.material_override = look
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The skirts are raised to their ground by the shader: the box of the flat mesh is not where they end up.
	node.extra_cull_margin = 2.5
	add_child(node)
	# The range is measured to the middle of the box: its own reach is added, so nothing near is dropped.
	if seen > 0.0:
		node.visibility_range_end = seen + CELL * 0.75


# --- Outlines of the models ---------------------------------------------------

## The meshes of what of a model stands on the ground, in its own space: [vertices, normals, index, mesh, surface, whether
## it is wood] each.
func _meshes(glb: String, decor_only: bool) -> Array:
	var found: Array = []
	var scene := ModFiles.scene(glb)
	if scene == null:
		return found
	var root := scene.instantiate() as Node3D
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh == null or instance.name == "terrain" or String(instance.name).ends_with("_leaves") \
				or (decor_only and not String(instance.name).ends_with("_decor")):
			continue
		var place := instance.transform
		var up := instance.get_parent() as Node3D
		while up != null and up != root:
			place = up.transform * place
			up = up.get_parent() as Node3D
		for i in instance.mesh.get_surface_count():
			var material := instance.mesh.surface_get_material(i)
			# (Of small things lying about only wood: a bank would bury the stones.)
			if _is_wood(material) or _style.stones and _stands(material) and not String(instance.name).ends_with("_decor"):
				var arrays := instance.mesh.surface_get_arrays(i)
				found.append([place * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array),
						Transform3D(place.basis, Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array),
						arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(),
						instance.mesh, i, _is_wood(material)])
	root.free()
	return found


## The line round the wood of these meshes at every height of LOWEST..HIGHEST: for each a PackedFloat32Array, SPAN
## a spot.
static func _outline(meshes: Array) -> Array:
	var slices: Array = []
	var seen: Dictionary = {}
	for k in roundi((HIGHEST - LOWEST) / STEP) + 1:
		slices.append(PackedFloat32Array())
	for mesh: Array in meshes:
		_slice(slices, seen, mesh[0], mesh[1], mesh[2], 1.0 if mesh[5] else 2.0)
	# Where nothing stands lower, the line may hang over the ground and is still its foot.
	for spot: Vector3i in seen:
		if not seen.has(spot - Vector3i(0, 1, 0)):
			var list: PackedFloat32Array = slices[spot.y]
			list[int(seen[spot]) + 4] = 1.0
			slices[spot.y] = list
	return slices


## Where the wood of a model rests on the ground, metre by metre: (x, height, z, thickness of a root there).
static func _feet(all: Array) -> PackedVector4Array:
	var meshes := all.filter(func(mesh: Array) -> bool: return mesh[5])
	var lowest: Dictionary = {}
	for mesh: Array in meshes:
		for v: Vector3 in mesh[0]:
			var key := Vector2i(floori(v.x), floori(v.z))
			if not lowest.has(key) or v.y < (lowest[key] as Vector3).y:
				lowest[key] = v
	var cells: Dictionary = {}
	for mesh: Array in meshes:
		for v: Vector3 in mesh[0]:
			var key := Vector2i(floori(v.x), floori(v.z))
			var foot := (lowest[key] as Vector3).y
			if foot <= RESTS and v.y < foot + 0.3:
				var box: AABB = cells.get(key, AABB(v, Vector3.ZERO))
				cells[key] = box.expand(v)
	var out := PackedVector4Array()
	for key: Vector2i in cells:
		var box: AABB = cells[key]
		var at := box.get_center()
		var across := maxf(box.size.x, box.size.z)
		if across > 0.15:
			out.append(Vector4(at.x, box.position.y, at.z, clampf(across * 0.35, 0.1, 0.35)))
	return out


## [mesh, surface] of the wood that stands lowest; empty without wood.
static func _lowest_wood(meshes: Array) -> Array:
	var best: Array = []
	var lowest := INF
	for mesh: Array in meshes:
		if not mesh[5]:
			continue
		for v: Vector3 in mesh[0]:
			if v.y < lowest:
				lowest = v.y
				best = [mesh[3], mesh[4]]
	return best


static func _stands(material: Material) -> bool:
	if material == null:
		return false
	if _is_wood(material):
		return true
	if _loose == null:
		_loose = RegEx.create_from_string(LOOSE)
	return material.resource_name != "" and _loose.search(material.resource_name) == null


static func _is_wood(material: Material) -> bool:
	if material == null:
		return false
	var drawn := material as ShaderMaterial
	if drawn:
		return drawn.shader.resource_path.ends_with("tree_bark.gdshader")
	return material.resource_name in [TreeView.BARK, TreeView.DEAD, TreeView.END, "bark", "deadwood"]


static func _slice(slices: Array, seen: Dictionary, vertices: PackedVector3Array, normals: PackedVector3Array,
		index: PackedInt32Array, reach: float) -> void:
	var count := index.size() if not index.is_empty() else vertices.size()
	for first in range(0, count - 2, 3):
		var ia := index[first] if not index.is_empty() else first
		var ib := index[first + 1] if not index.is_empty() else first + 1
		var ic := index[first + 2] if not index.is_empty() else first + 2
		var a := vertices[ia]
		var b := vertices[ib]
		var c := vertices[ic]
		var low := minf(a.y, minf(b.y, c.y))
		var high := maxf(a.y, maxf(b.y, c.y))
		if high < LOWEST or low > HIGHEST:
			continue
		var from := maxi(ceili((low - LOWEST) / STEP), 0)
		var to := mini(floori((high - LOWEST) / STEP), slices.size() - 1)
		if from > to:
			continue
		var normal := (normals[ia] + normals[ib] + normals[ic]).normalized()
		if absf(normal.y) > FLAT:
			continue
		var out := Vector2(normal.x, normal.z).normalized() * reach
		for k in range(from, to + 1):
			var h := LOWEST + k * STEP
			var cut := PackedVector3Array()
			for edge: Array in [[a, b], [b, c], [c, a]]:
				var p: Vector3 = edge[0]
				var q: Vector3 = edge[1]
				if (p.y < h) != (q.y < h):
					cut.append(p.lerp(q, (h - p.y) / (q.y - p.y)))
			if cut.size() < 2:
				continue
			var steps := maxi(ceili(cut[0].distance_to(cut[1]) / SPOT), 1)
			for s in steps:
				var at := cut[0].lerp(cut[1], (s + 0.5) / steps)
				var spot := Vector3i(floori(at.x / SPOT), k, floori(at.z / SPOT))
				if not seen.has(spot):
					var list: PackedFloat32Array = slices[k]
					seen[spot] = list.size()
					list.append_array(PackedFloat32Array([at.x, at.z, out.x, out.y, 0.0]))
					slices[k] = list


# --- Meshes -------------------------------------------------------------------

## A skirt: a bank one unit along x and one out along z, with blades growing out of it. It is flat: the shader puts
## it on the ground and raises it. UV.x: how far up a blade, or how deep in the bank (1 at the wood, 0 at its rim);
## UV.y: its own tone, plus 1 on a blade; UV2: how much of the bank's height and of the growth's a point stands at.
static func _skirt_mesh(rng: RandomNumberGenerator, kind: String, drift: bool) -> ArrayMesh:
	var verts := PackedVector3Array()
	var marks := PackedVector2Array()
	var lifts := PackedVector2Array()
	var index := PackedInt32Array()
	# The bank: rows from inside the wood out to its rim, sunk under the ground.
	var rows := [[-0.3, 1.0, 1.0], [0.2, 0.85, 0.75], [0.6, 0.45, 0.45], [1.0, -0.12, 0.0]]
	var columns := 5
	var ragged := 0.25 if drift else 1.0
	for i in rows.size():
		for k in columns + 1:
			var x := float(k) / columns - 0.5
			# The ends run out into the ground, or a bank ends in a flat wedge of itself.
			var ends := 1.0 - 0.75 * pow(absf(x) * 2.0, 2.0)
			var out: float = float(rows[i][0]) * (1.0 + (rng.randf_range(-0.3, 0.3) * ragged if i > 1 else 0.0)) * ends
			var up: float = float(rows[i][1]) * (1.0 + rng.randf_range(-0.35, 0.35) * ragged) * ends
			verts.append(Vector3(x, 0.0, out))
			marks.append(Vector2(float(rows[i][2]) * ends, rng.randf()))
			lifts.append(Vector2(up, 0.0))
	for i in rows.size() - 1:
		for k in columns:
			var a := i * (columns + 1) + k
			var b := a + columns + 1
			index.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))
	# The growth: long blades in clumps against the wood, short ones between them and out over the bank.
	var long_blades := 10 if kind == "reed" else 14
	var short_blades := 6 if kind == "reed" else 14
	var middle := Vector2.ZERO
	for blade in long_blades + short_blades:
		var tall := blade < long_blades
		if tall and blade % 3 == 0:
			middle = Vector2((blade / 3 + rng.randf_range(0.1, 0.9)) / ceilf(long_blades / 3.0) - 0.5, rng.randf_range(0.0, 0.3))
		var yaw := rng.randf_range(-0.4, PI + 0.4)
		var lean := Vector2(cos(yaw), sin(yaw))
		var root := middle + Vector2(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.03, 0.08)) if tall \
				else Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(0.0, 0.65))
		# (An instance stretches the mesh about twice along the line: widths are told in its own units.)
		var across := Vector2(-lean.y / 1.9, lean.x / 0.9) * (0.022 if kind == "reed" else 0.03) * rng.randf_range(0.8, 1.25)
		var height := rng.randf_range(0.55, 1.35) if tall else rng.randf_range(0.25, 0.55)
		var bend: float = rng.randf_range(0.08, 0.28) * {"grass": 1.0, "reed": 0.4, "straw": 1.3}.get(kind, 1.0)
		var tone := rng.randf()
		var bank := 0.75 * clampf(1.0 - root.y * 1.4, 0.1, 1.0)
		var first := verts.size()
		# A short blade is one triangle; a long one bends.
		var segments := 2 if tall else 1
		for k in segments + 1:
			var t := float(k) / segments
			var mid := root + lean * bend * t * t
			var half := across * (1.0 - 0.8 * t * t)
			var row: Array[Vector2] = [mid]
			if k < segments:
				row = [mid - half, mid + half]
			for p in row:
				verts.append(Vector3(p.x, 0.0, p.y))
				marks.append(Vector2(t, 1.0 + tone))
				lifts.append(Vector2(bank, height * (t - 0.18 * t * t)))
		if tall:
			index.append_array(PackedInt32Array([first, first + 1, first + 3, first, first + 3, first + 2,
					first + 2, first + 3, first + 4]))
		else:
			index.append_array(PackedInt32Array([first, first + 1, first + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = marks
	arrays[Mesh.ARRAY_TEX_UV2] = lifts
	arrays[Mesh.ARRAY_INDEX] = index
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made


## A root one metre tall and one thick at its foot, for wood that hangs over its ground.
static func _stilt_mesh() -> ArrayMesh:
	var sides := 6
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var marks := PackedVector2Array()
	var colours := PackedColorArray()
	var index := PackedInt32Array()
	var rings := [[0.0, 1.25, Vector2(0.25, 0.1)], [0.35, 0.8, Vector2(0.1, -0.1)], [0.7, 0.9, Vector2(-0.12, 0.05)],
		[1.0, 0.7, Vector2.ZERO]]
	for i in rings.size():
		for k in sides + 1:
			var a := TAU * k / sides
			var lobe: float = float(rings[i][1]) * (1.0 + 0.18 * sin(a * 3.0 + i * 1.7))
			var off: Vector2 = rings[i][2]
			verts.append(Vector3(cos(a) * lobe + off.x, rings[i][0], sin(a) * lobe + off.y))
			normals.append(Vector3(cos(a), 0.0, sin(a)))
			marks.append(Vector2(float(k) / sides, float(rings[i][0]) * 0.7))
			colours.append(Color(0.8, 0.55, 0.45))
	for i in rings.size() - 1:
		for k in sides:
			var a := i * (sides + 1) + k
			var b := a + sides + 1
			index.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = marks
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = index
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
