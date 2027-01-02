extends RefCounted
## Client: what the Frozen Reach (planet_frozen_reach.gd) is drawn with beyond its pieces and ground: the ice of its
## lakes and of its river (frozen_lake.gdshader, laid where frozen_geography.gd sank them), the cornices and slabs of
## its walls, and the materials of its own models, by their names: "ice", "snow", "shade" and "eye" (tools/blender/frozen_blocks.py).

const Geography := preload("frozen_geography.gd")
const TreeDress := preload("tree_dress.gd")
const IceShader := preload("frozen_ice.gdshader")
const LakeShader := preload("frozen_lake.gdshader")

## The wood of the trees the frost killed (tree_dress.gd): black, cold, no moss on it.
const TREES := {"bark": {"tint": Vector3(0.64, 0.7, 0.86), "colour_kept": 0.3, "moss_amount": 0.0, "normal_depth": 1.6}}

## How far under the edge of the land the ice reaches (metres), and how far over the floor of the lake it lies.
const UNDER := 1.5
const OVER := 0.04
const SIDES := 120


static func register(api: ModApi, planet: String) -> void:
	TreeDress.register(api, planet, TREES)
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


## A splinter of ice: a broken pointed mass of radius 1 and height 1, its foot at 0 (the great chest's crystals).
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


## How far the level top of a wall reaches from its line, metres: into the wind, where its foot is wider, further.
const TOP := 0.9
const TOP_WIND := 1.6
## The walls as the wind has left them: a cornice of snow curling over the lee side of every crest, longer in one place
## and gone in another, icicles under it where it hangs furthest, and slabs of rock breaking through in its gaps and at
## the ends of a wall, all leaning one way. {"snow": ArrayMesh, "icicles": [Transform3D], "slabs": [Transform3D]}, the
## same for a seed.
static func crests_of(layout: LevelGenerator.Layout, walls: Array, wind: Vector2) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = walls.size() * 7919 + 17
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var icicles := []
	var slabs := []
	var ridge: PackedFloat32Array = layout.get_meta(Geography.RIDGE, PackedFloat32Array())
	var n := layout.samples()
	var half := layout.outer_half()
	for chain: PackedVector2Array in _chains(walls):
		var line := _along(chain, 1.0)
		var long := line.size()
		var tops := _tops(layout, line)
		var before := []
		for k in long:
			var at := line[k]
			var way := (line[mini(k + 3, long - 1)] - line[maxi(k - 3, 0)]).normalized()
			var lee := way.orthogonal()
			if lee.dot(wind) < 0.0:
				lee = -lee
			# How much of a cornice there is here: it thins to nothing at the ends and into its gaps.
			var much := LevelNoise.smooth(0.34, 0.66, LevelNoise.value(at.x / 15.0, at.y / 15.0, 7)) \
				* LevelNoise.smooth(0.0, 6.0, minf(k, long - 1 - k))
			# Only on a wall that stands: where the land has cut it low a cornice would lie on the ground like a rail.
			var cell := clampi(roundi(at.y + half), 0, n - 1) * n + clampi(roundi(at.x + half), 0, n - 1)
			if not ridge.is_empty():
				much *= LevelNoise.smooth(2.0, 4.5, ridge[cell])
			var over := 0.15 + 1.5 * much * (0.6 + 0.4 * LevelNoise.value(at.x / 5.0, at.y / 5.0, 11))
			var thick := 0.34 * LevelNoise.smooth(0.0, 0.5, much)
			var crest := tops[k]
			var ring := []
			# Into the wind the snow runs down the face, further here and less there: the rock's edge under it is the
			# ground's grid, a row of small even teeth.
			var down := 0.4 + 0.9 * LevelNoise.value(at.x / 3.5, at.y / 3.5, 13) + 0.5 * LevelNoise.value(at.x / 9.0, at.y / 9.0, 15)
			# The lip hangs past the level top of the wall, or its rock would stand up through the snow.
			for edge: Vector2 in [Vector2(-TOP_WIND - 0.5 - 0.6 * down, -down / 0.34), Vector2(-TOP_WIND, 0.55), Vector2(0.0, 1.0), Vector2(TOP + over * 0.7, 0.85),
					Vector2(TOP + over, 0.05), Vector2(TOP + over * 0.75, -0.6), Vector2(TOP + 0.3, -1.5), Vector2(0.6, -3.0)]:
				var p := at + lee * edge.x
				# Under its lip it goes back into the wall.
				var y := edge.y * thick + 0.05
				ring.append(Vector3(p.x, crest + y - (1.0 - LevelNoise.smooth(0.0, 0.12, much)) * 0.7, p.y))
			if not before.is_empty() and much > 0.001:
				_band(st, before, ring)
			before = ring
			if much > 0.55 and k % 2 == 0 and rng.randf() < 0.3:
				var p := at + lee * (TOP + over - 0.25) + way * rng.randf_range(-0.4, 0.4)
				var hang := Basis(Vector3.RIGHT, PI).rotated(Vector3.UP, rng.randf() * TAU)
				icicles.append(Transform3D(hang.scaled_local(Vector3(0.1, rng.randf_range(0.5, 1.5), 0.1)),
					Vector3(p.x, crest - 0.6 * thick, p.y)))
			elif much < 0.05 and k % 5 == 0 and rng.randf() < 0.25:
				slabs.append(_slab(layout, at, wind, rng.randf_range(0.9, 1.6), rng, 0.7))
		# Where a way through begins, rocks that have broken off lie at the foot of the wall.
		for end: int in [0, long - 1]:
			var out := (line[end] - line[end + (4 if end == 0 else -4)]).normalized() if long > 4 else Vector2.RIGHT
			for i in 3:
				var at := line[end] + out * (Geography.FOOT_WIND + 1.0 + i * 0.9) + out.orthogonal() * rng.randf_range(-2.0, 2.0)
				slabs.append(_slab(layout, at, wind, rng.randf_range(1.4, 1.9) if i == 0 else rng.randf_range(0.5, 1.0), rng,
					0.4))
	st.generate_normals()
	return {"snow": st.commit(), "icicles": icicles, "slabs": slabs}


## How high the top of a wall stands at each metre of its line: over its highest points round about, then evened out.
## Read sample by sample, the ground's grid gave the cornice an edge like a saw, and rock stuck up through its snow.
static func _tops(layout: LevelGenerator.Layout, line: PackedVector2Array) -> PackedFloat32Array:
	var peaks := PackedFloat32Array()
	for k in line.size():
		var across := (line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]).normalized().orthogonal()
		var high := -INF
		for off: float in [-0.9, 0.0, 0.9]:
			high = maxf(high, layout.terrain_at(line[k].x + across.x * off, line[k].y + across.y * off))
		peaks.append(high)
	var raised := PackedFloat32Array()
	for k in peaks.size():
		var high := -INF
		for i in range(maxi(k - 2, 0), mini(k + 2, peaks.size() - 1) + 1):
			high = maxf(high, peaks[i])
		raised.append(high)
	var out := PackedFloat32Array()
	for k in raised.size():
		var sum := 0.0
		var from := maxi(k - 3, 0)
		var to := mini(k + 3, raised.size() - 1)
		for i in range(from, to + 1):
			sum += raised[i]
		out.append(sum / (to - from + 1))
	return out


## The segments of the walls joined end to end into their lines.
static func _chains(walls: Array) -> Array:
	var out := []
	for k in walls.size():
		var a: Vector2 = walls[k].a
		if k == 0 or (walls[k - 1].b as Vector2).distance_to(a) > 0.5:
			out.append(PackedVector2Array([a]))
		var chain: PackedVector2Array = out[out.size() - 1]
		chain.append(walls[k].b)
		out[out.size() - 1] = chain
	return out


## A line cut into points `step` metres apart.
static func _along(chain: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array([chain[0]])
	for k in range(1, chain.size()):
		var parts := maxi(roundi(chain[k - 1].distance_to(chain[k]) / step), 1)
		for i in range(1, parts + 1):
			out.append(chain[k - 1].lerp(chain[k], float(i) / parts))
	return out


## The faces between two cuts of a cornice: snow on top, blue ice under its lip.
static func _band(st: SurfaceTool, from: Array, to: Array) -> void:
	for i in from.size() - 1:
		for p: Array in [[from, i], [to, i], [to, i + 1], [from, i], [to, i + 1], [from, i + 1]]:
			var v: int = p[1]
			st.set_color(Color(0.98, 0.99, 1.0) if v <= 4 else (Color(0.7, 0.82, 0.97) if v <= 5 else Color(0.6, 0.68, 0.82)))
			st.add_vertex(p[0][v])


## A slab of rock: a broken slate, broad one way, its head cut aslant into an uneven edge and rimed; radius 1, height
## 1, its foot at 0.
static func slab(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rings: Array[Array] = [[], [], []]
	for k in 7:
		var a := TAU * (k + rng.randf_range(-0.3, 0.3)) / 7
		var out := Vector2(cos(a), sin(a) * 0.42) * rng.randf_range(0.7, 1.25)
		# The head falls from one end to the other, and no two points of it are level.
		var head := 0.42 + 0.5 * (cos(a) * 0.5 + 0.5) + rng.randf_range(-0.16, 0.16)
		rings[0].append(Vector3(out.x, -0.2, out.y))
		rings[1].append(Vector3(out.x * rng.randf_range(0.7, 0.95), head * rng.randf_range(0.45, 0.7), out.y * 0.85))
		rings[2].append(Vector3(out.x * rng.randf_range(0.3, 0.62), head, out.y * rng.randf_range(0.2, 0.55)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)
	var middle := Vector3.ZERO
	for p: Vector3 in rings[2]:
		middle += p / 7.0
	for k in 7:
		var next := (k + 1) % 7
		for r in 2:
			# Clockwise seen from outside, as Godot has its front faces.
			for p: Vector3 in [rings[r][k], rings[r][next], rings[r + 1][next], rings[r][k], rings[r + 1][next], rings[r + 1][k]]:
				st.set_color(Color(0.34, 0.37, 0.46) if p.y > 0.25 else Color(0.22, 0.25, 0.33))
				st.add_vertex(p)
		for p: Vector3 in [rings[2][k], rings[2][next], middle]:
			st.set_color(Color(0.66, 0.7, 0.8))
			st.add_vertex(p)
	st.generate_normals()
	return st.commit()


static func _slab(layout: LevelGenerator.Layout, at: Vector2, wind: Vector2, size: float,
		rng: RandomNumberGenerator, sunk: float) -> Transform3D:
	# Broad across the wind, and tipped along it.
	var turn := -wind.angle() + PI * 0.5 + rng.randf_range(-0.35, 0.35)
	var lean := Basis(Vector3(-wind.y, 0.0, wind.x).normalized(), -rng.randf_range(0.12, 0.34))
	var basis := lean * Basis(Vector3.UP, turn)
	return Transform3D(basis.scaled_local(Vector3(size, size * rng.randf_range(0.9, 1.6), size)),
		Vector3(at.x, layout.terrain_at(at.x, at.y) - sunk, at.y))


## A spike that hangs: radius 1, height 1, its root at 0, pointing up (turn it over).
static func icicle() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)
	for k in 5:
		var a := Vector3(cos(TAU * k / 5.0), 0.0, sin(TAU * k / 5.0))
		var b := Vector3(cos(TAU * (k + 1) / 5.0), 0.0, sin(TAU * (k + 1) / 5.0))
		for p: Vector3 in [a, b, Vector3.UP]:
			st.set_color(Color.WHITE)
			st.add_vertex(p)
	st.generate_normals()
	return st.commit()


## The ice of the river: a ribbon along its line, broken where something that stands there keeps its ground.
static func river_mesh(layout: LevelGenerator.Layout, river: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wide := Geography.RIVER_HALF + 1.0
	var sides: Array[Vector3] = []
	for k in river.size():
		var way := river[mini(k + 1, river.size() - 1)] - river[maxi(k - 1, 0)]
		sides.append(Vector3(-way.z, 0.0, way.x).normalized() * wide)
	for k in range(1, river.size()):
		var mid := (river[k - 1] + river[k]) * 0.5
		if layout.terrain_at(mid.x, mid.z) > mid.y + 0.25:
			continue
		var a := river[k - 1] - sides[k - 1]
		var b := river[k - 1] + sides[k - 1]
		var c := river[k] + sides[k]
		var d := river[k] - sides[k]
		for p: Vector3 in [a, b, c, a, c, d]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p + Vector3(0.0, OVER * 0.5, 0.0))
	return st.commit()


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
	var _river: ShaderMaterial
	var _rock: StandardMaterial3D
	var _drift: StandardMaterial3D

	func dress(level: Level) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		if _own.is_empty():
			_own = View.materials()
			_lake = ShaderMaterial.new()
			_lake.shader = View.LakeShader
			_river = _lake.duplicate()
			_river.set_shader_parameter("figures", 0.0)
			_river.set_shader_parameter("deep_color", Color(0.14, 0.24, 0.36))
			_river.set_shader_parameter("cloud_color", Color(0.33, 0.48, 0.62))
			_rock = StandardMaterial3D.new()
			_rock.albedo_color = Color(0.64, 0.68, 0.78)
			_rock.roughness = 0.8
			_rock.vertex_color_use_as_albedo = true
			_drift = StandardMaterial3D.new()
			_drift.albedo_color = Color(0.56, 0.61, 0.72)
			_drift.roughness = 0.85
			_drift.cull_mode = BaseMaterial3D.CULL_DISABLED
			_drift.vertex_color_use_as_albedo = true
		View.paint(level, _own)
		var land: Dictionary = level.layout.get_meta(View.Geography.META, {})
		var lakes: Array = land.get("lakes", [])
		for k in lakes.size():
			var lake: Dictionary = lakes[k]
			var material := _lake
			if k == 0:
				# Under the chest's lake, on the side one comes to it from, lies the one far too large.
				var to_landing := -(lake.at as Vector2).normalized()
				var at: Vector2 = lake.at + to_landing * float(lake.r) * 0.45
				material = _lake.duplicate()
				material.set_shader_parameter("giant", Vector4(at.x, at.y, to_landing.angle() + 2.2, 6.0))
			_sheet(level, "Ice", View.lake_mesh(lake), material,
				Vector3(lake.at.x, float(lake.y) + View.OVER, lake.at.y))
		var river: PackedVector3Array = land.get("river", PackedVector3Array())
		if river.size() > 1:
			_sheet(level, "River", View.river_mesh(level.layout, river), _river, Vector3.ZERO)
		var made := View.crests_of(level.layout, land.get("walls", []), land.get("wind", Vector2.RIGHT))
		_sheet(level, "Cornices", made.snow, _drift, Vector3.ZERO)
		_stand(level, "Slabs", View.slab(3), _rock, made.slabs)
		_stand(level, "Icicles", View.icicle(), _own.ice, made.icicles)

	func _sheet(level: Level, called: String, mesh: Mesh, material: Material, at: Vector3) -> void:
		var node := MeshInstance3D.new()
		node.name = called
		node.mesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = at
		level.add_child(node)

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
