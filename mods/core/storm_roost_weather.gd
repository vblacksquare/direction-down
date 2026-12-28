extends RefCounted
## The storm as it is seen from the Storm Roost, on a client: curtains of rain far off with their clouds over them, spray
## that the wind tears off the gully lips and scud that runs past the shelves. Looks only.

const Rain := preload("storm_roost_rain.gdshader")
const Spray := preload("storm_roost_spray.gdshader")

## Where the curtains stand: the way from the middle of the map (turns, 0 east, 0.25 south), how far, how wide, metres.
const CURTAINS := [[0.69, 640.0, 300.0], [0.83, 1100.0, 420.0], [0.97, 520.0, 190.0], [0.18, 900.0, 340.0],
	[0.36, 620.0, 230.0], [0.52, 1300.0, 520.0]]
## The height of a curtain and of its foot, metres.
const TALL := 280.0
const FOOT := -14.0
## Spray: the most sites along the gully lips, how far apart, the puffs of one.
const SITES := 46
const APART := 19.0
const PUFFS := 7
const SCUD := 34


## The curtains; `looks` gets their materials, for the lightning, and `places` where they stand.
static func curtains(air: Color, looks: Array[ShaderMaterial], places: PackedVector2Array) -> Node3D:
	var root := Node3D.new()
	root.name = "RoostRain"
	for i in CURTAINS.size():
		var way: float = CURTAINS[i][0] * TAU
		var far: float = CURTAINS[i][1]
		var wide: float = CURTAINS[i][2]
		var look := ShaderMaterial.new()
		look.shader = Rain
		look.set_shader_parameter("colour", air * 0.72)
		look.set_shader_parameter("haze", air)
		look.set_shader_parameter("wide", wide)
		look.set_shader_parameter("tall", TALL)
		look.set_shader_parameter("seed", float(i) * 3.17)
		looks.append(look)
		places.append(Vector2.from_angle(way) * far)
		var mi := MeshInstance3D.new()
		mi.mesh = _arc(way, far, wide)
		mi.material_override = look
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


static func _arc(way: float, far: float, wide: float) -> ArrayMesh:
	const COLUMNS := 24
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	for k in COLUMNS:
		var corners: Array = []
		for end in 2:
			var u := float(k + end) / COLUMNS
			var flat := Vector2.from_angle(way + (u - 0.5) * wide / far) * far
			corners.append([Vector3(flat.x, FOOT, flat.y), Vector3(flat.x, FOOT + TALL, flat.y), u])
		for pick: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			var corner: Array = corners[pick[0]]
			verts.append(corner[pick[1]])
			uvs.append(Vector2(corner[2], float(pick[1])))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func spray(layout: LevelGenerator.Layout, air: Color) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x53707261
	var root := Node3D.new()
	root.name = "RoostSpray"
	var pale := Color(air.r * 1.9, air.g * 1.85, air.b * 1.75)
	var sites := _lips(layout, rng)
	var puffs: Array = []
	for site: Vector3 in sites:
		for k in PUFFS:
			var at := site + Vector3(rng.randf_range(-3.5, 3.5), rng.randf_range(-2.0, 0.8), rng.randf_range(-3.5, 3.5))
			puffs.append([at, Color(rng.randf(), rng.randf_range(0.1, 0.22), rng.randf_range(2.4, 5.0), rng.randf())])
	root.add_child(_cards(puffs, pale, Vector3(-8.0, 4.5, -3.2), 0.46, 190.0))
	var scud: Array = []
	for k in SCUD:
		var flat := Vector2.from_angle(TAU * (k + rng.randf()) / SCUD) * (layout.map_half() + rng.randf_range(35.0, 260.0))
		var at := Vector3(flat.x, rng.randf_range(-6.0, 12.0), flat.y)
		scud.append([at, Color(rng.randf(), rng.randf_range(0.012, 0.025), rng.randf_range(22.0, 48.0), rng.randf())])
	root.add_child(_cards(scud, pale, Vector3(-90.0, 4.0, -36.0), 0.2, 0.0))
	return root


## Points over the gullies beside the lips of the shelves, apart from one another.
static func _lips(layout: LevelGenerator.Layout, rng: RandomNumberGenerator) -> Array:
	var sites: Array = []
	var reach := layout.map_half() - 6.0
	for attempt in 5000:
		if sites.size() >= SITES:
			break
		var p := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
		var height := layout.terrain_at(p.x, p.y)
		if height < -1.0:
			continue
		var way := Vector2.from_angle(rng.randf() * TAU)
		if layout.terrain_at(p.x + way.x * 5.0, p.y + way.y * 5.0) > -5.0:
			continue
		var at := Vector3(p.x + way.x * 5.0, height - 2.5, p.y + way.y * 5.0)
		if sites.all(func(other: Vector3) -> bool: return other.distance_to(at) >= APART):
			sites.append(at)
	return sites


static func _cards(puffs: Array, colour: Color, carried: Vector3, opacity: float, seen: float) -> MultiMeshInstance3D:
	var look := ShaderMaterial.new()
	look.shader = Spray
	look.set_shader_parameter("colour", colour)
	look.set_shader_parameter("carried", carried)
	look.set_shader_parameter("opacity", opacity)
	var card := QuadMesh.new()
	card.size = Vector2(2.0, 2.0)
	card.material = look
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = card
	many.instance_count = puffs.size()
	var box := AABB()
	for k in puffs.size():
		var at: Vector3 = puffs[k][0]
		many.set_instance_transform(k, Transform3D(Basis.IDENTITY, at))
		many.set_instance_custom_data(k, puffs[k][1])
		box = AABB(at, Vector3.ZERO) if k == 0 else box.expand(at)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = many
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The cards are carried and grown in the shader, past what the engine would cull them by.
	mi.custom_aabb = box.grow(carried.length() + 60.0)
	if seen > 0.0:
		mi.visibility_range_end = seen + box.size.length() * 0.5
	return mi
