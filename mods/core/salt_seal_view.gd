extends RefCounted
## The looks of the Salt Waste's sealed work and its plates (salt_seal.gd), on clients. Nothing is written on any of
## it; the stone says it. A plate sinks under a hero and lights the carving of the two stones beside it; the light
## runs off along a groove cut in the salt to the work, where one of its two eyes opens. Left alone, the light drains
## out of the stones and the groove, and that is how long there is left. With both eyes lit the leaves fall open.

const Seal := preload("salt_seal.gd")
## This file itself: what the classes below share.
const View := preload("salt_seal_view.gd")
const DIR := "res://mods/core/level/salt_waste/props/"
## The ancients' light: cold.
const LIGHT := Color(0.5, 0.72, 0.94)
const DARK := Color(0.2, 0.22, 0.27)
## Seconds the light takes to run from a plate to the work, and the leaves to fall.
const RUN := 1.6
const FALL := 2.6
## The leaves: how many, how far out their hinges stand, how they lean when shut and lie when open (radians).
const LEAVES := 6
const HINGE := 3.4
const SHUT := -0.29
const FALLEN := 1.54
## The channel from a plate to the work: lengths of its stones (props/channel_*.glb) this long, and the light lying in
## it, this wide and this far above the ground, following it in steps of PIECE (metres).
const CHANNEL: Array[String] = ["channel_a", "channel_b", "channel_c", "channel_b", "channel_a", "channel_b", "channel_c"]
const LENGTH := 2.0
const LINE := 0.3
const LIFT := 0.05
const PIECE := 0.5
## The channel begins this far from the middle of a plate and ends this far short of the middle of the work.
const FROM_PLATE := 2.2
const FROM_WORK := 4.7
## The channel goes round whatever stands this high over the ground, keeping this much room from its middle to either
## side. The way round is looked for on a grid this fine, reaching this far beyond the straight line.
const IN_WAY := 0.3
const ROOM := 0.7
const GRID := 1.0
const ROUND := 40.0
## Under a stone of the channel the ground may fall away, or rise into it, this far; over more, two shorter ones are
## laid.
const HANG := 0.07
const SHORTEST := 0.4

## The ways of the channels of the level being played, searched once on a worker thread: "from>to" -> {"level": the
## level's instance id, "task", "way": [] until the task is done, then [the points]}.
static var _ways := {}
## How many searches have been made, and how many of them on the main thread, where one costs hundreds of
## milliseconds of a frame (salt_stone checks both).
static var searches := 0
static var searches_in_frame := 0
static var _count := Mutex.new()


## What a channel's way is looked for on: the level's ground and what stands on it, copied, so that a worker thread
## can read it while the level goes on, or goes away.
class Ground:
	extends RefCounted
	var heights: PackedFloat32Array
	var side := 0
	var half := 0.0
	var wall := 0.0
	var layout: LevelGenerator.Layout

	func _init(level: Level) -> void:
		heights = level.heights.duplicate()
		side = level.cells_on_side()
		half = level.outer_half
		wall = level.outer_wall_height()
		layout = level.layout

	func height_at(x: float, z: float) -> float:
		var cx := floori((x + half) / Level.HCELL)
		var cz := floori((z + half) / Level.HCELL)
		if cx < 0 or cz < 0 or cx >= side or cz >= side:
			return wall
		return heights[cz * side + cx]


static func plate(entity: Dictionary) -> Node3D:
	var out := Plate.new()
	out.entity_id = int(entity.id)
	return out


static func seal(entity: Dictionary, open: bool) -> Node3D:
	var out := Work.new()
	out.entity_id = int(entity.id)
	out.open = open
	return out


## How much light a plate shows: 1 while stood on (and once the seal is open), then less and less until it rises.
static func share(state: Dictionary, time: float) -> float:
	if bool(state.get("held", false)) or bool(state.get("open", false)):
		return 1.0
	return clampf((float(state.get("until", 0.0)) - time) / maxf(float(state.get("linger", 1.0)), 1.0), 0.0, 1.0)


## The ground at `at`, or the brine lying on it, which the channel crosses on top.
static func floor_of(level: Level, at: Vector2) -> float:
	return _floor(level.layout, at)


static func _floor(layout: LevelGenerator.Layout, at: Vector2) -> float:
	return maxf(layout.terrain_at(at.x, at.y), layout.water_at(at.x, at.y))


static func _stone(ground: Ground, at: Vector2) -> bool:
	return ground.height_at(at.x, at.y) - _floor(ground.layout, at) > IN_WAY


static func _crowded(ground: Ground, at: Vector2, room: float) -> bool:
	return _stone(ground, at) or _stone(ground, at + Vector2(room, 0.0)) or _stone(ground, at - Vector2(room, 0.0)) \
			or _stone(ground, at + Vector2(0.0, room)) or _stone(ground, at - Vector2(0.0, room))


## Whether a channel can run straight from p to q.
static func _clear(ground: Ground, p: Vector2, q: Vector2) -> bool:
	var steps := maxi(ceili(p.distance_to(q) / 0.5), 1)
	var side := (q - p).normalized().orthogonal() * ROOM
	for i in steps + 1:
		var at := p.lerp(q, float(i) / steps)
		for share: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			if _stone(ground, at + side * share):
				return false
	return true


## The middle line of the channel from a plate at `from` to the work at `to`, as points on the ground plane: straight
## where nothing stands between, round the stone where something does. The channel is the one thing that says where a
## plate leads, so it is never lost inside a rock.
static func route(ground: Ground, from: Vector3, to: Vector3) -> PackedVector2Array:
	_count.lock()
	searches += 1
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		searches_in_frame += 1
	_count.unlock()
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var way := (b - a) / maxf(a.distance_to(b), 0.01)
	var start := a + way * FROM_PLATE
	var end := start + way * maxf(a.distance_to(b) - FROM_PLATE - FROM_WORK, 1.0)
	if _clear(ground, start, end):
		return PackedVector2Array([start, end])
	var low := Vector2i(((start.min(end) - Vector2.ONE * ROUND) / GRID).floor())
	var high := Vector2i(((start.max(end) + Vector2.ONE * ROUND) / GRID).ceil())
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(low, high - low + Vector2i.ONE)
	grid.cell_size = Vector2.ONE * GRID
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for j in range(low.y, high.y + 1):
		for i in range(low.x, high.x + 1):
			var at := Vector2(i, j) * GRID
			if _crowded(ground, at, ROOM):
				grid.set_point_solid(Vector2i(i, j))
			elif _crowded(ground, at, ROOM * 2.5):
				# A little way off the stone where there is the choice.
				grid.set_point_weight_scale(Vector2i(i, j), 1.6)
	var first := Vector2i((start / GRID).round())
	var last := Vector2i((end / GRID).round())
	grid.set_point_solid(first, false)
	grid.set_point_solid(last, false)
	var path := grid.get_point_path(first, last)
	if path.is_empty():
		return PackedVector2Array([start, end])
	var points := PackedVector2Array([start])
	points.append_array(path.slice(1, path.size() - 1))
	points.append(end)
	# The grid's steps pulled tight: from each corner to the farthest point it sees.
	var out := PackedVector2Array([start])
	var at := 0
	while at < points.size() - 1:
		var next := points.size() - 1
		while next > at + 1 and not _clear(ground, points[at], points[next]):
			next -= 1
		out.append(points[next])
		at = next
	return out


## The way from `from` to `to` on this level, or nothing while it is still being searched for. The search takes a few
## hundred milliseconds, so it is a worker thread's, made once: the seal that opens asks again and has it at once.
static func way_of(level: Level, from: Vector3, to: Vector3) -> PackedVector2Array:
	var id := level.get_instance_id()
	var key := "%d %s>%s" % [id, Vector2(from.x, from.z), Vector2(to.x, to.z)]
	if not _ways.has(key):
		# Those of the levels that are gone.
		for old: String in _ways.keys():
			if _ways[old].level != id and _done(_ways[old]):
				_ways.erase(old)
		var ground := Ground.new(level)
		var way: Array[PackedVector2Array] = []
		_ways[key] = {"level": id, "way": way, "task": WorkerThreadPool.add_task(
				func() -> void: way.append(route(ground, from, to)), false, "salt seal channel")}
	var entry: Dictionary = _ways[key]
	return entry.way[0] if _done(entry) else PackedVector2Array()


static func _done(entry: Dictionary) -> bool:
	if entry.task >= 0:
		if not WorkerThreadPool.is_task_completed(entry.task):
			return false
		WorkerThreadPool.wait_for_task_completion(entry.task)
		entry.task = -1
	return true


## The stones of a channel along `line`: [from, to] of each, short where the ground under it is not even.
static func stones_of(level: Level, line: PackedVector2Array) -> Array[Array]:
	var out: Array[Array] = []
	for k in line.size() - 1:
		var count := ceili(line[k].distance_to(line[k + 1]) / LENGTH)
		for i in count:
			_stones(level, line[k].lerp(line[k + 1], float(i) / count), line[k].lerp(line[k + 1], float(i + 1) / count), out)
	return out


static func _stones(level: Level, a: Vector2, b: Vector2, out: Array[Array]) -> void:
	var low := floor_of(level, a)
	var high := floor_of(level, b)
	var middle := (a + b) * 0.5
	if a.distance_to(b) > SHORTEST * 2.0:
		for share: float in [0.25, 0.5, 0.75]:
			if absf(lerpf(low, high, share) - floor_of(level, a.lerp(b, share))) > HANG:
				_stones(level, a, middle, out)
				_stones(level, middle, b, out)
				return
	out.append([Vector3(a.x, low, a.y), Vector3(b.x, high, b.y)])


static func _world_of(node: Node) -> World:
	while node != null and not node is World:
		node = node.get_parent()
	return node as World


static func _model(name: String) -> Node3D:
	var scene: PackedScene = ModFiles.scene(DIR + name + ".glb")
	var node: Node3D = scene.instantiate() if scene else Node3D.new()
	RelicMaterials.dress(node)
	return node


static func _glow(energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = LIGHT * energy
	return m


static func _matte(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	return m


static func _box(size: Vector3, material: Material, at: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.material_override = material
	out.position = at
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## A plate, its collar and the carving of the two standing stones beside it (the stones themselves are the piece's).
class Plate:
	extends Node3D
	var entity_id := 0
	var _world: World
	var _disc: Node3D
	var _rings: Array[MeshInstance3D] = []
	var _carving: Array[MeshInstance3D] = []
	var _down := -1.0

	func _ready() -> void:
		_world = View._world_of(self)
		_disc = View._model("plate")
		add_child(_disc)
		var lit := View._glow(1.0)
		for r: float in [1.25, 0.62]:
			var torus := TorusMesh.new()
			torus.inner_radius = r - 0.07
			torus.outer_radius = r + 0.07
			torus.rings = 32
			torus.ring_segments = 6
			var ring := MeshInstance3D.new()
			ring.mesh = torus
			ring.material_override = lit
			ring.position.y = 0.34
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_disc.add_child(ring)
			_rings.append(ring)
		var dark := View._matte(View.DARK)
		for side: float in [-1.0, 1.0]:
			# A slot up the face that looks at the plate, and the light that stands in it.
			add_child(View._box(Vector3(0.08, 3.7, 0.34), dark, Vector3(side * 3.02, 2.35, 0.0)))
			var light := View._box(Vector3(0.1, 1.0, 0.2), lit, Vector3(side * 3.0, 0.5, 0.0))
			add_child(light)
			_carving.append(light)

	func _process(delta: float) -> void:
		if _world == null or not _world.entities.list.has(entity_id):
			return
		var state: Dictionary = _world.entities.list[entity_id].state
		var share := View.share(state, _world.run_time)
		var down := 1.0 if share > 0.0 else 0.0
		_down = down if _down < 0.0 else move_toward(_down, down, delta * 3.0)
		_disc.position.y = -0.22 * _down
		for ring in _rings:
			ring.visible = share > 0.0
		for light in _carving:
			light.visible = share > 0.0
			var tall := maxf(3.6 * share, 0.02)
			light.scale.y = tall
			light.position.y = 0.55 + tall * 0.5


## The sealed work: the floor it stands on, its six leaves, the two eyes and the grooves that run to it from the
## plates.
class Work:
	extends Node3D
	var entity_id := 0
	var open := false
	var _world: World
	var _hinges: Array[Node3D] = []
	## Per plate: {"id", "eye": Node3D, "line": ShaderMaterial, "shown": 0..1, "from": where it stands, "laid":
	## whether its channel is there yet}.
	var _plates: Array[Dictionary] = []
	## The channel stones' scenes, held: a scene nobody holds is read from the disk again for every stone.
	var _stone_scenes: Array[PackedScene] = []
	var _time := 0.0

	func _ready() -> void:
		_world = View._world_of(self)
		for name: String in View.CHANNEL:
			_stone_scenes.append(ModFiles.scene(View.DIR + name + ".glb"))
		add_child(View._model("floor"))
		for i in View.LEAVES:
			var hinge := Node3D.new()
			var way := Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, TAU * i / View.LEAVES)
			hinge.position = way * View.HINGE
			hinge.rotation.y = TAU * i / View.LEAVES
			var leaf := View._model("shutter")
			leaf.name = "Leaf"
			hinge.add_child(leaf)
			leaf.rotation.x = View.FALLEN if open and _long_open() else View.SHUT
			add_child(hinge)
			_hinges.append(leaf)

	## Whether it opened before this one came to see it.
	func _long_open() -> bool:
		if _world == null or not _world.entities.list.has(entity_id):
			return true
		return _world.run_time - float(_world.entities.list[entity_id].state.get("at", 0.0)) > View.FALL + 1.0

	func _process(delta: float) -> void:
		if _world == null or _world.level == null or _world.level.layout == null:
			return
		if _plates.is_empty():
			_lay()
		_lay_channel()
		_time += delta
		var filled := 0.0
		for p: Dictionary in _plates:
			filled += float(p.shown) * 0.5
		for p: Dictionary in _plates:
			# The fuller the seal, the brighter the light in both channels.
			(p.line as ShaderMaterial).set_shader_parameter("power", 0.75 + 0.65 * filled)
			if not _world.entities.list.has(p.id):
				continue
			var share := View.share(_world.entities.list[p.id].state, _world.run_time)
			# The light runs from the plate to the work, and draws back the same way.
			p.shown = move_toward(float(p.shown), share, delta / View.RUN)
			(p.line as ShaderMaterial).set_shader_parameter("fill", p.shown)
			var eye: Node3D = p.eye
			eye.visible = float(p.shown) >= 0.98 or (share > 0.0 and float(p.shown) >= share - 0.001)
			eye.scale = Vector3(1.0, maxf(share, 0.12), 1.0)
		if open and not _long_open():
			var at := float(_world.entities.list[entity_id].state.get("at", 0.0))
			var t := clampf((_world.run_time - at) / View.FALL, 0.0, 1.0)
			# Heavy stone: slow to start, fast at the end, and a small jolt as it lands.
			var k := t * t * t
			for leaf in _hinges:
				leaf.rotation.x = lerpf(View.SHUT, View.FALLEN, k) - (0.05 * sin((t - 0.9) * 31.4) if t > 0.9 else 0.0)

	## The grooves and the eyes, once the plates are there to lead to.
	func _lay() -> void:
		var found: Array[Dictionary] = []
		for e: Dictionary in _world.entities.list.values():
			if e.def == Seal.PLATE:
				found.append(e)
		if found.size() < 2:
			return
		found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
		var taken := -1
		for e: Dictionary in found:
			var to: Vector3 = (e.position as Vector3) - global_position
			var leaf := posmod(roundi(atan2(to.x, to.z) / (TAU / View.LEAVES)), View.LEAVES)
			if leaf == taken:
				leaf = (leaf + 1) % View.LEAVES
			taken = leaf
			var eye := Node3D.new()
			eye.position = Vector3(0.0, 2.7, 0.24)
			var disc := MeshInstance3D.new()
			var mesh := SphereMesh.new()
			mesh.radius = 0.42
			mesh.height = 0.84
			disc.mesh = mesh
			disc.scale.z = 0.3
			disc.material_override = View._glow(1.15)
			eye.add_child(disc)
			eye.visible = false
			_hinges[leaf].add_child(eye)
			var line := ShaderMaterial.new()
			line.shader = View.line_shader()
			line.set_shader_parameter("light", View.LIGHT * 0.95)
			_plates.append({"id": int(e.id), "eye": eye, "line": line, "shown": 0.0, "from": e.position, "laid": false})

	## A channel as soon as its way is known, one a frame.
	func _lay_channel() -> void:
		for p: Dictionary in _plates:
			if p.laid:
				continue
			var way := View.way_of(_world.level, p.from, global_position)
			if way.is_empty():
				continue
			p.laid = true
			_channel(way)
			add_child(_groove(way, View.LINE, View.LIFT, p.line))
			return

	## The stones of the channel, each length laid along the ground under it.
	func _channel(line: PackedVector2Array) -> void:
		var laid := 0
		for ends: Array in View.stones_of(_world.level, line):
			var low: Vector3 = ends[0]
			var high: Vector3 = ends[1]
			var scene := _stone_scenes[laid % _stone_scenes.size()]
			var stones: Node3D = scene.instantiate() if scene else Node3D.new()
			RelicMaterials.dress(stones)
			laid += 1
			var along := high - low
			stones.basis = Basis.looking_at(along.normalized(), Vector3.UP).scaled_local(
				Vector3(1.0, 1.0, along.length() / View.LENGTH))
			stones.position = (low + high) * 0.5 - global_position
			add_child(stones)

	## A strip over the ground along the channel; its UV.x is the way along it, 0 at the plate.
	func _groove(line: PackedVector2Array, wide: float, lift: float, material: Material) -> MeshInstance3D:
		var here := global_position
		var points := PackedVector2Array([line[0]])
		for k in line.size() - 1:
			var count := ceili(line[k].distance_to(line[k + 1]) / View.PIECE)
			for i in count:
				points.append(line[k].lerp(line[k + 1], float(i + 1) / count))
		var length := 0.0
		for i in points.size() - 1:
			length += points[i].distance_to(points[i + 1])
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var index := PackedInt32Array()
		var gone := 0.0
		for i in points.size():
			if i > 0:
				gone += points[i - 1].distance_to(points[i])
			# At a corner, halfway between the ways in and out of it.
			var way := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
			var side := way.orthogonal() * wide * 0.5
			for s: float in [-1.0, 1.0]:
				var p := points[i] - side * s
				verts.append(Vector3(p.x, View.floor_of(_world.level, p) + lift, p.y) - here)
				normals.append(Vector3.UP)
				uvs.append(Vector2(gone / maxf(length, 0.01), s * 0.5 + 0.5))
		for i in points.size() - 1:
			var k := i * 2
			index.append_array([k, k + 2, k + 1, k + 1, k + 2, k + 3])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = index
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var out := MeshInstance3D.new()
		out.mesh = mesh
		out.material_override = material
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return out


static var _line: Shader


## The light in a groove: there from the plate as far as `fill` of the way.
static func line_shader() -> Shader:
	if _line == null:
		_line = Shader.new()
		# Bright along the middle of the bed and dim against the stones: light lying in a cut, not a painted stripe.
		_line.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nuniform vec3 light : source_color;\n" \
			+ "uniform float fill = 0.0;\nuniform float power = 1.0;\nvoid fragment() {\n\tif (UV.x > fill) {\n" \
			+ "\t\tdiscard;\n\t}\n\tfloat off = abs(UV.y - 0.5) * 2.0;\n\tALBEDO = light * power * mix(1.0, 0.22, off * off);\n}\n"
	return _line
