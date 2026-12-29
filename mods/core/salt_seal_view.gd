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
const PIECE := 1.0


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
	## Per plate: {"id", "eye": Node3D, "line": ShaderMaterial, "shown": 0..1}.
	var _plates: Array[Dictionary] = []
	var _time := 0.0

	func _ready() -> void:
		_world = View._world_of(self)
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
			_channel(e.position)
			add_child(_groove(e.position, View.LINE, View.LIFT, line))
			_plates.append({"id": int(e.id), "eye": eye, "line": line, "shown": 0.0})

	## Where the channel from a plate runs: [from, to] on the ground plane, clear of the plate and of the leaves.
	func _run_of(from: Vector3) -> Array[Vector2]:
		var a := Vector2(from.x, from.z)
		var b := Vector2(global_position.x, global_position.z)
		var way := (b - a) / maxf(a.distance_to(b), 0.01)
		var start := a + way * 2.2
		return [start, start + way * maxf(a.distance_to(b) - 2.2 - 4.7, 1.0)]

	## The ground itself at `at`, or the brine lying on it, which the channel crosses on top: what stands there stands
	## over the channel, which never climbs it.
	func _floor(at: Vector2) -> float:
		return maxf(_world.level.layout.terrain_at(at.x, at.y), _world.level.layout.water_at(at.x, at.y))

	## The stones of the channel, each length laid along the ground under it.
	func _channel(from: Vector3) -> void:
		var run := _run_of(from)
		var count := ceili(run[0].distance_to(run[1]) / View.LENGTH)
		for i in count:
			var a := run[0].lerp(run[1], float(i) / count)
			var b := run[0].lerp(run[1], float(i + 1) / count)
			var low := Vector3(a.x, _floor(a), a.y)
			var high := Vector3(b.x, _floor(b), b.y)
			var stones := View._model(View.CHANNEL[i % View.CHANNEL.size()])
			var along := high - low
			stones.basis = Basis.looking_at(along.normalized(), Vector3.UP).scaled_local(
				Vector3(1.0, 1.0, along.length() / View.LENGTH))
			stones.position = (low + high) * 0.5 - global_position
			add_child(stones)

	## A strip over the ground from a plate to the foot of the work; its UV.x is the way along it, 0 at the plate.
	func _groove(from: Vector3, wide: float, lift: float, material: Material) -> MeshInstance3D:
		var here := global_position
		var run := _run_of(from)
		var length := run[0].distance_to(run[1])
		var way := (run[1] - run[0]) / maxf(length, 0.01)
		var side := Vector2(-way.y, way.x) * wide * 0.5
		var steps := ceili(length / View.PIECE)
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var index := PackedInt32Array()
		for i in steps + 1:
			var along := float(i) / steps
			var at := run[0] + way * (length * along)
			for s: float in [-1.0, 1.0]:
				var p := at + side * s
				verts.append(Vector3(p.x, _floor(p) + lift, p.y) - here)
				normals.append(Vector3.UP)
				uvs.append(Vector2(along, s * 0.5 + 0.5))
		for i in steps:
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
