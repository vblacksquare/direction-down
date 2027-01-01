extends Node3D
## Client: hides the hard line where wood goes into the ground. Along everything of the tree kit's wood that meets the
## terrain (trunks, roots, stumps, fallen logs, the great roots grown by roots_view.gd) it sets tufts of grass, reeds
## or dry straw and low mounds of moss, earth, ash or snow, in the colour of the ground under them; the bark itself
## takes that colour at its foot (tree_bark.gdshader). Drawn only: nothing here is walked into, and neither the
## enemies' grid nor the places of chests know of it.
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
## Metres between two spots of an outline, and between two mounds.
const SPOT := 0.5
## Wood that lies flatter than this (the y of its normal) has no line where it meets the ground: it is a floor.
const FLAT := 0.85
const MOUND_APART := 1.15
## Floats of one spot of an outline: x, z, the way out (x, z), 1 where no wood stands lower.
const SPAN := 5
## The side of a square of ground whose tufts are drawn as one, metres, and how far they are seen.
const CELL := 20.0
const SEEN := 45.0

## What grows at the foot of the wood. tuft: "grass", "reed" or "straw"; many: tufts tried per spot of outline;
## tall: metres; tip: how much lighter than the ground the blades end; tint, own: a colour of their own and how much
## of it they take; cover, covered: the colour of the mounds beside the ground's, and how much of it; high, wide:
## metres of a mound (0: none); whole: how little a mound's rim breaks into crumbs (0..1); grain, shade: how
## mottled and how light a mound is; lean: where the wind has laid the blades; sway: how much they stir; hanging:
## how far over the ground the lowest line of a model may be and still be met, the gap being filled with growth.
const PLAIN := {"tuft": "grass", "many": 1.2, "tall": 0.6, "tip": 1.65, "tint": Color(0.4, 0.44, 0.24), "own": 0.15,
	"cover": Color(0.14, 0.19, 0.11), "covered": 0.35, "high": 0.18, "wide": 0.75, "whole": 0.0, "grain": 0.36,
	"shade": 0.9, "lean": Vector2.ZERO, "sway": 0.09, "hanging": 0.6, "drift": false}
const STYLES := {
	"": {"many": 1.5, "tall": 0.7, "tip": 1.95},
	"great_roots": {"many": 0.8, "tall": 0.75, "tip": 1.35, "cover": Color(0.12, 0.2, 0.09), "covered": 0.5, "high": 0.22},
	"warm_mire": {"tuft": "reed", "many": 0.9, "tall": 1.05, "tip": 1.7, "tint": Color(0.54, 0.52, 0.27), "own": 0.5,
		"cover": Color(0.11, 0.15, 0.08), "covered": 0.5, "high": 0.12, "hanging": 1.3},
	"frozen_reach": {"tuft": "straw", "many": 0.25, "tall": 0.42, "tint": Color(0.5, 0.45, 0.34), "own": 0.8,
		"cover": Color(0.5, 0.56, 0.68), "covered": 0.15, "high": 0.32, "wide": 0.85, "whole": 0.9, "grain": 0.06,
		"shade": 0.74, "drift": true},
	"barren_fields": {"tuft": "straw", "many": 1.2, "tall": 0.48, "tip": 1.7, "tint": Color(0.56, 0.43, 0.23),
		"own": 0.65, "cover": Color(0.2, 0.17, 0.15), "covered": 0.45, "high": 0.13},
	"storm_roost": {"many": 1.1, "tall": 0.55, "tip": 1.75, "tint": Color(0.56, 0.56, 0.38), "own": 0.4, "high": 0.12,
		"lean": Vector2(0.55, 0.3), "sway": 0.2},
	"native_city": {"many": 1.1, "tall": 0.4, "tint": Color(0.33, 0.47, 0.26), "own": 0.75,
		"cover": Color(0.14, 0.22, 0.1), "covered": 0.75, "high": 0.16},
	"ashen_coast": {"tuft": "straw", "many": 1.0, "tall": 0.55, "tip": 1.7, "tint": Color(0.64, 0.58, 0.48), "own": 0.75,
		"cover": Color(0.16, 0.16, 0.17), "covered": 0.55, "high": 0.15},
	"hollow": {"many": 0.7, "tall": 0.35, "tint": Color(0.3, 0.42, 0.4), "own": 0.65,
		"cover": Color(0.1, 0.17, 0.14), "covered": 0.6, "high": 0.12},
}

## Planet id -> style, over STYLES: what a mod sets.
static var styles: Dictionary = {}
## For tests: every MultiMeshInstance3D keeps its floats as the meta "buffer" (a headless run cannot read them back).
static var keep_buffers := false
## Model path (with "|decor" when only its decor stands) -> its outline (_outline).
static var _outlines: Dictionary = {}

var _level: Level
var _style: Dictionary
## What is taken already: a spot of outline, and the neighbourhood of a mound.
var _spots: Dictionary = {}
var _mounds: Dictionary = {}
## Spot -> metres of air under the wood there.
var _gaps: Dictionary = {}
var _tufts: Array[ArrayMesh] = []
var _heaps: Array[ArrayMesh] = []
var _tuft_look: ShaderMaterial
var _mound_look: ShaderMaterial
## What is still to be covered: pieces as [outline key, place, draped], the meshes of the outlines not known yet as
## key -> [[vertices, normals, index], ...], the outlines known, and limbs as [spine, radii].
var _pieces: Array = []
var _raw: Dictionary = {}
var _known: Dictionary = {}
var _tubes: Array = []
var _share := 1.0
var _task := -1
var _queued := false
## What the worker made: [square, mesh, look] -> floats of the instances.
var _made: Dictionary = {}


static func register(api: ModApi) -> void:
	var view: Script = load("res://mods/core/tree_ground.gd")
	api.on("level.dressed", func(ctx: Dictionary) -> void: view.of(ctx.level).cover_pieces())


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


## How many tufts and mounds it drew (for tests).
func count() -> int:
	var total := 0
	for node: Node in get_children():
		total += (node as MultiMeshInstance3D).multimesh.instance_count
	return total


## At the foot of the wood of every piece standing on the level.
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
		var key := piece.glb + ("" if pl.props else "|decor")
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
			_instance(key[1], key[2], _made[key])
		_made.clear()
		_pieces.clear()
		_tubes.clear()
		_raw.clear()
		_known.clear()
		_gaps.clear()
	set_process(false)


## The worker's part: nothing here touches the tree of nodes.
func _work() -> void:
	for key: String in _raw:
		_known[key] = _outline(_raw[key])
	var contacts: Array = []
	for entry: Array in _pieces:
		_piece_contacts(contacts, _known[entry[0]], entry[1], entry[2])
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
				if over < -STEP * 0.5 or over > (float(_style.hanging) if spots[i + 4] > 0.5 else STEP * 0.5):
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
	for v in 3:
		_tufts.append(_tuft_mesh(rng, _style.tuft))
		_heaps.append(_mound_mesh(rng, _style.drift))
	_tuft_look = _material(0.0)
	_mound_look = _material(1.0)
	PlantBend.watch(_tuft_look)


func _material(mound: float) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = load("res://mods/core/tree_ground.gdshader")
	GroundColors.apply(made)
	GroundBlend.register(made)
	if _level.air.has("soil_color"):
		made.set_shader_parameter("ground_soil", _level.air.soil_color)
	made.set_shader_parameter("mound", mound)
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
	return maxf(ground, _level.water_surface(x, z)) if _level.layout.is_water(x, z) else ground


func _cover(contacts: Array) -> void:
	var layout := _level.layout
	var reeds: bool = _style.tuft == "reed"
	var groups: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	for spot: Vector4 in contacts:
		var at := Vector2(spot.x, spot.y)
		var key := Vector2i((at / SPOT).floor())
		if _spots.has(key):
			continue
		_spots[key] = true
		if layout.is_void(at.x, at.y) or (layout.target_rect.size != Vector2.ZERO and layout.target_rect.has_point(at)):
			continue
		var out := Vector2(spot.z, spot.w).normalized()
		rng.seed = hash(key)
		var wet := layout.is_water(at.x, at.y)
		if wet and not reeds:
			continue
		var near := Vector2i((at / MOUND_APART).floor())
		if float(_style.high) > 0.0 and not wet and not _mounds.has(near):
			_mounds[near] = true
			var size := rng.randf_range(0.65, 1.35)
			_put(groups, _heaps[rng.randi() % 3], _mound_look, at + out * rng.randf_range(-0.05, 0.25) * float(_style.wide),
					rng.randf() * TAU, float(_style.wide) * size, float(_style.high) * size * rng.randf_range(0.7, 1.3))
		# Thick in one place and bare in the next, or it is a collar round every trunk.
		var thick := LevelNoise.fbm(at.x, at.y, 2.6, 2, 771)
		var tries := float(_style.many) * clampf((thick - 0.25) * 3.0, 0.4, 1.6) * _share
		for k in 3:
			if rng.randf() >= tries - k:
				break
			var reach := rng.randf_range(-0.06, 0.25) if k < 2 else rng.randf_range(0.25, 0.8)
			var p := at + out * reach + Vector2(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2))
			var tall := float(_style.tall) * rng.randf_range(0.6, 1.3) * (1.0 if k < 2 else 0.65)
			if k < 2:
				tall += float(_gaps.get(key, 0.0))
			# A reed stands in its water as high over it as another out of it.
			if layout.is_water(p.x, p.y):
				if not reeds:
					continue
				tall += maxf(_level.water_surface(p.x, p.y) - layout.terrain_at(p.x, p.y), 0.0)
			_put(groups, _tufts[rng.randi() % 3], _tuft_look, p, rng.randf() * TAU, minf(tall, 1.0), tall)
	_made = groups


## One instance on the ground at `p`, turned by `yaw`, sheared to the slope under it.
func _put(groups: Dictionary, mesh: ArrayMesh, look: ShaderMaterial, p: Vector2, yaw: float, wide: float,
		tall: float) -> void:
	var layout := _level.layout
	var key := [Vector2i((p / CELL).floor()), mesh, look]
	if not groups.has(key):
		groups[key] = PackedFloat32Array()
	var reach := clampf(wide * 0.6, 0.2, 0.8)
	var gx := (layout.terrain_at(p.x + reach, p.y) - layout.terrain_at(p.x - reach, p.y)) / (reach * 2.0)
	var gz := (layout.terrain_at(p.x, p.y + reach) - layout.terrain_at(p.x, p.y - reach)) / (reach * 2.0)
	var c := cos(yaw) * wide
	var s := sin(yaw) * wide
	var buffer: PackedFloat32Array = groups[key]
	buffer.append_array(PackedFloat32Array([c, 0.0, s, p.x, gx * c - gz * s, tall, gx * s + gz * c,
			layout.terrain_at(p.x, p.y) - 0.02, -s, 0.0, c, p.y]))
	groups[key] = buffer


func _instance(mesh: ArrayMesh, look: ShaderMaterial, buffer: PackedFloat32Array) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = buffer.size() / 12
	many.buffer = buffer
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	if keep_buffers:
		node.set_meta("buffer", buffer)
	node.material_override = look
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	# The range is measured to the middle of the box: its own reach is added, so nothing near is dropped.
	node.visibility_range_end = SEEN + CELL * 0.75


# --- Outlines of the models ---------------------------------------------------

## The meshes of the wood of a model, in its own space: [vertices, normals, index] each.
static func _meshes(glb: String, decor_only: bool) -> Array:
	var found: Array = []
	var scene := ModFiles.scene(glb)
	if scene == null:
		return found
	var root := scene.instantiate() as Node3D
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh == null or instance.name == "terrain" \
				or (decor_only and not String(instance.name).ends_with("_decor")):
			continue
		var place := instance.transform
		var up := instance.get_parent() as Node3D
		while up != null and up != root:
			place = up.transform * place
			up = up.get_parent() as Node3D
		for i in instance.mesh.get_surface_count():
			if _is_wood(instance.mesh.surface_get_material(i)):
				var arrays := instance.mesh.surface_get_arrays(i)
				found.append([place * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array),
						Transform3D(place.basis, Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array),
						arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()])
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
		_slice(slices, seen, mesh[0], mesh[1], mesh[2])
	# Where nothing stands lower, the line may hang over the ground and is still its foot.
	for spot: Vector3i in seen:
		if not seen.has(spot - Vector3i(0, 1, 0)):
			var list: PackedFloat32Array = slices[spot.y]
			list[int(seen[spot]) + 4] = 1.0
			slices[spot.y] = list
	return slices


static func _is_wood(material: Material) -> bool:
	if material == null:
		return false
	var drawn := material as ShaderMaterial
	if drawn:
		return drawn.shader.resource_path.ends_with("tree_bark.gdshader")
	return material.resource_name in [TreeView.BARK, TreeView.DEAD, TreeView.END, "bark", "deadwood"]


static func _slice(slices: Array, seen: Dictionary, vertices: PackedVector3Array, normals: PackedVector3Array,
		index: PackedInt32Array) -> void:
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
		var out := Vector2(normal.x, normal.z).normalized()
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

## A tuft one metre tall, its blades from one root. UV.x: how far up a blade, UV.y: its own tone.
static func _tuft_mesh(rng: RandomNumberGenerator, kind: String) -> ArrayMesh:
	var blades: int = {"grass": 18, "reed": 10, "straw": 13}.get(kind, 18)
	var segments := 2 if kind == "grass" else 3
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var marks := PackedVector2Array()
	var index := PackedInt32Array()
	for b in blades:
		var yaw := rng.randf() * TAU
		var lean := Vector3(cos(yaw), 0.0, sin(yaw))
		var root := lean * rng.randf_range(0.0, 0.3)
		var across := lean.cross(Vector3.UP) * (0.028 if kind == "reed" else 0.038) * rng.randf_range(0.8, 1.2)
		var height := rng.randf_range(0.55, 1.15)
		var bend: float = height * rng.randf_range(0.15, 0.55) * {"grass": 1.0, "reed": 0.45, "straw": 1.2}.get(kind, 1.0)
		var tone := rng.randf()
		var first := verts.size()
		for k in segments + 1:
			var t := float(k) / segments
			var mid := root + lean * bend * t * t + Vector3(0.0, height * (t - 0.18 * t * t), 0.0)
			var half := across * (1.0 - 0.8 * t * t)
			var row: Array[Vector3] = [mid]
			if k < segments:
				row = [mid - half, mid + half]
			for p in row:
				verts.append(p)
				normals.append(Vector3.UP)
				marks.append(Vector2(t, tone))
		for k in segments:
			var a := first + k * 2
			if k < segments - 1:
				index.append_array(PackedInt32Array([a, a + 1, a + 3, a, a + 3, a + 2]))
			else:
				index.append_array(PackedInt32Array([a, a + 1, a + 2]))
	return _mesh(verts, normals, marks, index)


## A low ragged mound one metre across its radius and one metre high, its rim sunk into the ground. UV.x: how deep
## inside it (1 the top, 0 the rim), UV.y: its own tone.
static func _mound_mesh(rng: RandomNumberGenerator, drift: bool) -> ArrayMesh:
	# A drift of snow is round and smooth; earth and moss are ragged.
	var sides := 16 if drift else 9
	var ragged := 0.25 if drift else 1.0
	var verts := PackedVector3Array([Vector3(0.0, 1.0, 0.0)])
	var normals := PackedVector3Array([Vector3.UP])
	var marks := PackedVector2Array([Vector2(1.0, rng.randf())])
	var index := PackedInt32Array()
	for ring: Array in [[0.55, 0.7, 0.55], [1.0, -0.2, 1.0]]:
		for k in sides:
			var a := TAU * k / sides + rng.randf_range(-0.2, 0.2) * ragged
			var far: float = float(ring[0]) * (1.0 + rng.randf_range(-0.35, 0.3) * ragged)
			var y: float = float(ring[1]) * (1.0 + rng.randf_range(-0.3, 0.25) * ragged)
			verts.append(Vector3(cos(a) * far, y, sin(a) * far))
			# Told gentler than it is: it is lit almost as the ground it joins.
			normals.append(Vector3(cos(a) * 0.35 * float(ring[2]), 1.0, sin(a) * 0.35 * float(ring[2])).normalized())
			marks.append(Vector2(0.5 if float(ring[0]) < 1.0 else 0.0, rng.randf()))
	for k in sides:
		var next := (k + 1) % sides
		index.append_array(PackedInt32Array([0, 1 + k, 1 + next]))
		index.append_array(PackedInt32Array([1 + k, 1 + sides + k, 1 + sides + next, 1 + k, 1 + sides + next, 1 + next]))
	return _mesh(verts, normals, marks, index)


static func _mesh(verts: PackedVector3Array, normals: PackedVector3Array, marks: PackedVector2Array,
		index: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = marks
	arrays[Mesh.ARRAY_INDEX] = index
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
