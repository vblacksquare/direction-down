extends RefCounted
## What surrounds the Storm Roost on a client: there is no land beyond its edge, only a floor of cloud far below, with
## lightning that lights it from inside and now and then stands up beside the shelves, and far off something very large
## going round. Looks only: nothing here is the same on two clients, and nothing needs to be.

const Cloud := preload("storm_roost_cloud.gdshader")
const Cliffs := preload("storm_roost_cliffs.gd")
const Weather := preload("storm_roost_weather.gd")
const Litter := preload("storm_roost_litter.gd")

## The floor of cloud under the shelves, the sea it rises to past the border of the map and the rags that drift through
## the gullies and over the sea, metres. The gullies' floors lie at -9: whoever goes down there wades in cloud.
const FLOOR_Y := -24.0
const SEA_Y := -7.6
const RAGS_Y := -6.6
const REACH := 7000.0
## How high the heaps of the floor stand, metres.
const SWELL := 17.0
const SWELL_REACH := 2300.0


static func register(api: ModApi, planet: String) -> void:
	api.on("level.dressed", func(ctx: Dictionary) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		var level: Level = ctx.level
		# The hills beyond the edge would stand in the sea of cloud.
		var land := level.get_node_or_null("FarGround") as Node3D
		if land:
			land.visible = false
		var sky := _Sky.new()
		sky.map_half = level.layout.map_half()
		sky.air_color = level.air.fog_color
		level.add_child(sky)
		Cliffs.shade_pieces(level)
		level.add_child(Cliffs.build(level.layout))
		level.add_child(Litter.build(level.layout))
		level.add_child(Weather.spray(level.layout, level.air.fog_color)))


## Everything the sky of the roost moves.
class _Sky:
	extends Node3D
	## Seconds between two strokes under the cloud, and between two bolts beside the shelves.
	const UNDER := Vector2(2.0, 7.0)
	const BESIDE := Vector2(9.0, 24.0)
	## How long a stroke under the cloud glows.
	const GLOW := 0.9
	## The great shape: how far out and how high it goes round, metres, and the seconds of one round.
	const CIRCLE := 520.0
	const CIRCLE_HEIGHT := 95.0
	const ROUND := 110.0
	const SPAN := 46.0

	## The colour of the air of this run.
	var air_color := Color(0.24, 0.29, 0.38)
	## Half the side of the map: past it the sea of cloud begins.
	var map_half := 0.0
	var _materials: Array[ShaderMaterial] = []
	## Where the curtains of rain stand, x and z.
	var _rain := PackedVector2Array()
	var _strokes: Array[Dictionary] = [{}, {}, {}]
	var _next_under := 1.0
	var _next_beside := 6.0
	var _rng := RandomNumberGenerator.new()
	var _age := 0.0
	var _shape: Node3D
	var _wings: Array[Node3D] = []

	func _ready() -> void:
		name = "RoostSky"
		_rng.randomize()
		# The heaps of the floor near by, the flat floor out to the horizon under them, and the rags over both.
		_add_cloud(0.0, SWELL_REACH, FLOOR_Y, SWELL)
		_add_cloud(0.0, REACH, FLOOR_Y - 1.0, 0.0)
		_add_cloud(1.0, REACH, RAGS_Y, 0.0)
		add_child(Weather.curtains(air_color, _materials, _rain))
		_build_shape()

	## One sheet of cloud, `reach` metres each way; with a swell it has a corner every 20 m to raise into heaps.
	func _add_cloud(top: float, reach: float, height: float, swell: float) -> void:
		var look := ShaderMaterial.new()
		look.shader = _rags_shader() if top > 0.5 else Cloud
		look.set_shader_parameter("top", top)
		# The sea takes the colour of the air over it, whatever the mood of the run.
		look.set_shader_parameter("haze", air_color)
		look.set_shader_parameter("deep", air_color * 0.84)
		look.set_shader_parameter("crest", Color(air_color.r * 1.95, air_color.g * 1.88, air_color.b * 1.76))
		look.set_shader_parameter("swell", swell)
		look.set_shader_parameter("map_half", map_half)
		look.set_shader_parameter("rise", SEA_Y - FLOOR_Y if swell > 0.0 else 0.0)
		_materials.append(look)
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * reach * 2.0
		var cuts := int(reach * 2.0 / 20.0) if swell > 0.0 else 0
		plane.subdivide_width = cuts
		plane.subdivide_depth = cuts
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = look
		mi.position.y = height
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The heaps stand above the flat plane the engine would cull it by.
		mi.extra_cull_margin = swell
		add_child(mi)

	static func _rags_shader() -> Shader:
		var rags := Shader.new()
		rags.code = Cloud.code.replace("shader_type spatial;", "shader_type spatial;\n#define RAGS")
		return rags

	func _process(delta: float) -> void:
		_age += delta
		var camera := get_viewport().get_camera_3d()
		var eye := camera.global_position if camera else Vector3.ZERO
		_next_under -= delta
		if _next_under <= 0.0:
			_next_under = _rng.randf_range(UNDER.x, UNDER.y)
			_light_under(eye)
		_next_beside -= delta
		if _next_beside <= 0.0:
			_next_beside = _rng.randf_range(BESIDE.x, BESIDE.y)
			_bolt_beside(eye)
		var shine := float(Settings.values.get("effects_intensity", 1.0))
		for k in 3:
			var s: Dictionary = _strokes[k]
			var value := Vector4.ZERO
			if not s.is_empty():
				s.age += delta
				if s.age < GLOW:
					# Twice in quick succession, then gone.
					var beat := LightningStroke.beat(s.age * LightningStroke.LIFE / GLOW)
					value = Vector4(s.at.x, s.at.y, s.reach, beat * s.power * shine)
				else:
					_strokes[k] = {}
			for look in _materials:
				look.set_shader_parameter(["flash_a", "flash_b", "flash_c"][k], value)
		_fly()

	## A stroke somewhere under the cloud: near enough to see it, far enough not to be under the shelves.
	func _light_under(eye: Vector3) -> void:
		for k in 3:
			if _strokes[k].is_empty():
				var a := _rng.randf() * TAU
				var far := _rng.randf_range(60.0, 800.0)
				var at := Vector2(eye.x, eye.z) + Vector2.from_angle(a) * far
				# Every other one runs in the cloud of a curtain of rain.
				if _rng.randf() < 0.5 and not _rain.is_empty():
					at = _rain[_rng.randi() % _rain.size()] + Vector2.from_angle(a) * 60.0
				_strokes[k] = {"age": 0.0, "at": at,
					"reach": _rng.randf_range(60.0, 210.0), "power": _rng.randf_range(0.5, 1.3)}
				return

	## A bolt that stands up out of the cloud beside the land.
	func _bolt_beside(eye: Vector3) -> void:
		var at := Vector2(eye.x, eye.z) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(340.0, 580.0)
		LightningStroke.strike(self, Vector3(at.x, SEA_Y, at.y), eye, _rng.randi(),
			float(Settings.values.get("effects_intensity", 1.0)))
		for k in 3:
			if _strokes[k].is_empty():
				_strokes[k] = {"age": 0.0, "at": at, "reach": 130.0, "power": 1.4}
				break

	## Two long wings and a body, dark against the cloud: only ever seen far off.
	func _build_shape() -> void:
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.025, 0.032, 0.05)
		dark.roughness = 1.0
		dark.metallic_specular = 0.0
		dark.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shape = Node3D.new()
		add_child(_shape)
		# The body lies along -z, the way it flies.
		_shape.add_child(_sheet([Vector3(0, 0, -11), Vector3(2.2, 0, -3), Vector3(1.4, 0, 6), Vector3(3.2, 0, 14),
			Vector3(0, 0, 11), Vector3(-3.2, 0, 14), Vector3(-1.4, 0, 6), Vector3(-2.2, 0, -3)], dark))
		for side: float in [-1.0, 1.0]:
			var wing := Node3D.new()
			var half := SPAN * 0.5
			wing.add_child(_sheet([Vector3(0, 0, -4), Vector3(side * half * 0.45, 0, -7.5), Vector3(side * half, 0, -1),
				Vector3(side * half * 0.94, 0, 2.5), Vector3(side * half * 0.82, 0, 1.6), Vector3(side * half * 0.76, 0, 5),
				Vector3(side * half * 0.62, 0, 3.8), Vector3(side * half * 0.52, 0, 7), Vector3(side * half * 0.3, 0, 5.4),
				Vector3(0, 0, 5)], dark))
			_shape.add_child(wing)
			_wings.append(wing)

	## A flat polygon fanned from the middle of its corners.
	func _sheet(corners: Array, look: Material) -> MeshInstance3D:
		var middle := Vector3.ZERO
		for c: Vector3 in corners:
			middle += c / corners.size()
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		for i in corners.size():
			verts.append_array(PackedVector3Array([middle, corners[i], corners[(i + 1) % corners.size()]]))
			for j in 3:
				normals.append(Vector3.UP)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = look
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi

	func _fly() -> void:
		var a := _age / ROUND * TAU + 1.9
		var around := Vector3(cos(a), 0.0, sin(a))
		_shape.position = around * CIRCLE + Vector3(0.0, CIRCLE_HEIGHT + 22.0 * sin(a * 2.0), 0.0)
		# Nose along the way round, leaning into the turn.
		_shape.rotation = Vector3(0.0, -a, 0.0)
		_shape.rotate_object_local(Vector3.BACK, -0.2)
		# Long glides, and now and then a few slow beats.
		var beating := smoothstep(0.55, 0.9, sin(_age * 0.33))
		var lift := 0.16 + sin(_age * 2.1) * 0.42 * beating
		for k in 2:
			_wings[k].rotation.z = lift * (-1.0 if k == 0 else 1.0)
