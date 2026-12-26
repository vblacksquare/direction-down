extends RefCounted
## Client: what the Frozen Reach (planet_frozen_reach.gd) is drawn with beyond its pieces and ground: the ice of its
## lakes (frozen_lake.gdshader, laid where frozen_geography.gd sank them) and the materials of its own models, by
## their names: "ice", "snow", "shade" and "eye" (tools/blender/frozen_blocks.py).

const Geography := preload("frozen_geography.gd")
const IceShader := preload("frozen_ice.gdshader")
const LakeShader := preload("frozen_lake.gdshader")

## How far under the edge of the land the ice reaches (metres), and how far over the floor of the lake it lies.
const UNDER := 1.5
const OVER := 0.04
const SIDES := 120


static func register(api: ModApi, planet: String) -> void:
	var view := _View.new()
	view.planet = planet
	# A lambda, not the method itself: a method's callable would not keep the object alive.
	api.on("level.dressed", func(ctx: Dictionary) -> void: view.dress(ctx.level))


## The materials of the planet's models, made once: name of the model's material -> what is drawn.
static func materials() -> Dictionary:
	var ice := ShaderMaterial.new()
	ice.shader = IceShader
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.5, 0.57, 0.76)
	snow.roughness = 0.85
	snow.vertex_color_use_as_albedo = true
	var shade := StandardMaterial3D.new()
	shade.albedo_color = Color(0.012, 0.016, 0.03)
	shade.roughness = 1.0
	shade.metallic_specular = 0.05
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(0.6, 0.8, 0.95)
	eye.emission_enabled = true
	eye.emission = Color(0.55, 0.8, 1.0)
	eye.emission_energy_multiplier = 1.6
	return {"ice": ice, "snow": snow, "shade": shade, "eye": eye}


## A splinter of the wall of jagged rock or ice: a broken pointed mass of radius 1 and height 1, its foot at 0.
static func splinter(seed_value: int, sides: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var foot: Array[Vector3] = []
	var mid: Array[Vector3] = []
	for k in sides:
		var a := TAU * (k + rng.randf_range(-0.25, 0.25)) / sides
		foot.append(Vector3(cos(a), -0.15, sin(a)) * Vector3(rng.randf_range(0.8, 1.2), 1.0, rng.randf_range(0.8, 1.2)))
		mid.append(Vector3(cos(a) * 0.55, rng.randf_range(0.4, 0.72), sin(a) * 0.55))
	var tip := Vector3(rng.randf_range(-0.3, 0.3), 1.0, rng.randf_range(-0.3, 0.3))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)
	for k in sides:
		var next := (k + 1) % sides
		# Clockwise seen from outside, as Godot has its front faces.
		for p: Vector3 in [foot[k], foot[next], mid[next], foot[k], mid[next], mid[k], mid[k], mid[next], tip]:
			# Rime gathers on the upper part: the vertex colour whitens toward the tip.
			st.set_color(Color.WHITE if p == tip else (Color(0.3, 0.34, 0.45) if p.y > 0.3 else Color(0.14, 0.17, 0.27)))
			st.add_vertex(p)
	st.generate_normals()
	return st.commit()


## Where the splinters of the walls stand: crags along every crest and shards of ice on the flanks, the tallest at the
## ends of a wall, where a way through begins. {"rock": [Transform3D], "ice": [Transform3D]}, the same for a seed.
static func splinters_of(layout: LevelGenerator.Layout, walls: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = walls.size() * 7919 + 17
	var out := {"rock": [], "ice": []}
	for k in walls.size():
		var a: Vector2 = walls[k].a
		var b: Vector2 = walls[k].b
		var side := (b - a).normalized().orthogonal()
		var along := 0.0
		while along < a.distance_to(b):
			var at := a.move_toward(b, along) + side * rng.randf_range(-0.6, 0.6)
			# Crags come in heads and saddles, not as the teeth of a comb.
			var head := LevelNoise.smooth(0.3, 0.75, LevelNoise.value(at.x / 11.0, at.y / 11.0, 5))
			if rng.randf() < 0.25 + 0.7 * head:
				out.rock.append(_stood(layout, at, rng.randf_range(1.0, 1.8) + head, rng.randf_range(0.5, 1.4) + 3.2 * head,
					rng.randf() * TAU, 0.22, rng))
			if rng.randf() < 0.3:
				var flank := at + side * (2.4 if rng.randf() < 0.5 else -2.4)
				out.ice.append(_stood(layout, flank, rng.randf_range(0.35, 0.8), rng.randf_range(1.6, 3.8), rng.randf() * TAU, 0.3, rng))
			along += rng.randf_range(1.8, 3.4)
		var starts := k == 0 or (walls[k - 1].b as Vector2).distance_to(a) > 0.5
		var ends := k == walls.size() - 1 or (walls[k + 1].a as Vector2).distance_to(b) > 0.5
		for end: Array in [[starts, a], [ends, b]]:
			if end[0]:
				out.ice.append(_stood(layout, end[1], 1.2, rng.randf_range(4.0, 6.0), rng.randf() * TAU, 0.14, rng))
	return out


static func _stood(layout: LevelGenerator.Layout, at: Vector2, wide: float, high: float, turn: float, lean: float,
		rng: RandomNumberGenerator) -> Transform3D:
	var basis := Basis(Vector3.UP, turn).rotated(Vector3(1, 0, 0), rng.randf_range(-lean, lean)) \
		.rotated(Vector3(0, 0, 1), rng.randf_range(-lean, lean))
	return Transform3D(basis.scaled_local(Vector3(wide, high, wide)), Vector3(at.x, layout.terrain_at(at.x, at.y) - 0.5, at.y))


## Puts the planet's materials on every mesh under `root` that asks for them by name.
static func paint(root: Node, own: Dictionary) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var made: Material = own.get(src.resource_name if src else "")
			if made:
				mi.set_surface_override_material(i, made)


## The ice of one lake: a fan from its middle to a little past its shore, under the land there.
static func lake_mesh(lake: Dictionary) -> ArrayMesh:
	var verts := PackedVector3Array([Vector3.ZERO])
	var normals := PackedVector3Array([Vector3.UP])
	var index := PackedInt32Array()
	for k in SIDES:
		var a := TAU * k / SIDES
		var r: float = float(lake.r) * Geography.shore(lake, a) + UNDER
		verts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		normals.append(Vector3.UP)
		index.append_array([0, 1 + k, 1 + (k + 1) % SIDES])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


class _View:
	extends RefCounted
	const View := preload("frozen_view.gd")
	var planet := ""
	var _own: Dictionary = {}
	var _lake: ShaderMaterial
	var _crag: StandardMaterial3D

	func dress(level: Level) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		if _own.is_empty():
			_own = View.materials()
			_lake = ShaderMaterial.new()
			_lake.shader = View.LakeShader
			_crag = StandardMaterial3D.new()
			_crag.albedo_color = Color(0.45, 0.55, 0.75)
			_crag.roughness = 0.75
			_crag.vertex_color_use_as_albedo = true
		View.paint(level, _own)
		var land: Dictionary = level.layout.get_meta(View.Geography.META, {})
		for lake: Dictionary in land.get("lakes", []):
			var sheet := MeshInstance3D.new()
			sheet.name = "Ice"
			sheet.mesh = View.lake_mesh(lake)
			sheet.material_override = _lake
			sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sheet.position = Vector3(lake.at.x, float(lake.y) + View.OVER, lake.at.y)
			level.add_child(sheet)
		var stood := View.splinters_of(level.layout, land.get("walls", []))
		_stand(level, "Crags", View.splinter(3, 6), _crag, stood.rock)
		_stand(level, "Shards", View.splinter(8, 5), _own.ice, stood.ice)

	## One mesh drawn at every one of `spots`.
	func _stand(level: Level, called: String, mesh: Mesh, material: Material, spots: Array) -> void:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = spots.size()
		for k in spots.size():
			many.set_instance_transform(k, spots[k])
		var node := MultiMeshInstance3D.new()
		node.name = called
		node.multimesh = many
		node.material_override = material
		level.add_child(node)
