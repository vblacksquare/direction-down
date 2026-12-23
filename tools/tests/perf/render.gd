extends Node
## What the GPU is asked to draw, counted without one: builds each planet as a client does, stands a camera where a
## player starts and by the boss point, and counts what is in its frustum: draw calls, triangles, materials, lights.
## Without a window no automatic mesh LOD, occlusion or overdraw is seen: the triangles are an upper bound.
##
## Usage: tools/tests/perf.sh render

const ASPECT := 16.0 / 9.0
const FOV := 80.0
const EYE := 1.6
## The sun's shadows reach this far (Level.SUN_SHADOW_DISTANCE) and are drawn in two splits.
const SHADOW_REACH := 140.0

var _triangles_of: Dictionary = {}  # Mesh -> [triangles, surfaces]


func _ready() -> void:
	Mods.load_all("client")
	_run()


func _run() -> void:
	var world := World.new()
	add_child(world)
	world.setup_server(12345)
	world.set_physics_process(false)
	var camera := Camera3D.new()
	camera.fov = FOV
	camera.far = 4000.0
	add_child(camera)
	camera.make_current()
	for stage in [1, 2]:
		var info := world.stages.choose("next", {"planet": Journey.planet_at(stage), "stage": stage})
		PlanetDef.current = Content.planets.get(info.planet)
		var level := Level.new()
		add_child(level)
		level.build(info.seed, true, info)
		print("[profile render] planet '%s', 16:9, %d degrees" % [info.planet, int(FOV)])
		print("  scatter instances round the start: %d" % _scattered(level, level.layout.spawn_rect.get_center()))
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var places := {"start": level.player_spawn_point(rng)}
		var site := level.layout.target_rect.get_center()
		places["boss site"] = Vector3(site.x, 0.0, site.y)
		for place: String in places:
			var eye: Vector3 = places[place]
			eye.y = level.height_at(eye.x, eye.z) + EYE
			var worst := {}
			var sum := {}
			for yaw in 4:
				camera.position = eye
				camera.rotation = Vector3(0.0, yaw * PI / 2.0, 0.0)
				level.fill_scatter(eye)
				await get_tree().process_frame
				var seen := _count(level, camera)
				for key: String in seen:
					sum[key] = sum.get(key, 0.0) + seen[key] / 4.0
					worst[key] = maxf(worst.get(key, 0.0), seen[key])
			for view: Array in [["mean of four ways", sum], ["heaviest", worst]]:
				var s: Dictionary = view[1]
				print("  %-10s %-17s draw calls %4.0f + %3.0f shadow · triangles %.2f + %.2f million shadow · materials %3.0f · lights %2.0f" % [
					place, view[0], s.calls, s.shadow_calls, s.triangles / 1e6, s.shadow_triangles / 1e6, s.materials, s.lights])
		_heaviest(level, camera)
		level.queue_free()
		await get_tree().process_frame
	_enemies()
	get_tree().quit(0)


func _scattered(level: Level, at: Vector2) -> int:
	level.fill_scatter(Vector3(at.x, level.height_at(at.x, at.y), at.y))
	return level.scatter_count()


func _mesh_cost(mesh: Mesh) -> Array:
	if not _triangles_of.has(mesh):
		var triangles := 0
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			var count: int = (indices as PackedInt32Array).size() if indices != null and not (indices as PackedInt32Array).is_empty() \
					else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			triangles += count / 3
		_triangles_of[mesh] = [triangles, mesh.get_surface_count()]
	return _triangles_of[mesh]


## Every visible thing under `root`: [node, mesh, instances].
func _drawn(root: Node) -> Array:
	var out: Array = []
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var g := node as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			out.append([g, (g as MeshInstance3D).mesh, 1])
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh and (g as MultiMeshInstance3D).multimesh.mesh:
			var mm := (g as MultiMeshInstance3D).multimesh
			var n := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			if n > 0:
				out.append([g, mm.mesh, n])
	return out


func _box(g: GeometryInstance3D) -> AABB:
	var local: AABB = g.custom_aabb if g.custom_aabb.has_volume() else g.get_aabb()
	return g.global_transform * local


## Whether the box is in the camera's view (by its sides and near plane), within its visibility range.
func _sees(camera: Camera3D, g: GeometryInstance3D, box: AABB) -> bool:
	var at := camera.global_position
	var distance := at.distance_to(box.get_center())
	if g.visibility_range_end > 0.0 and distance > g.visibility_range_end + g.visibility_range_end_margin:
		return false
	if g.visibility_range_begin > 0.0 and distance < g.visibility_range_begin - g.visibility_range_begin_margin:
		return false
	var half_v := tan(deg_to_rad(camera.fov) * 0.5)
	var half_h := half_v * ASPECT
	var inverse := camera.global_transform.affine_inverse()
	var local := inverse * box
	# In camera space the view looks down -z; a box is out when it is wholly beyond one side.
	var near := -local.position.z - 0.0
	if near <= 0.0:
		return false
	var far_z := maxf(near, 0.0)
	return local.position.x <= half_h * far_z and local.end.x >= -half_h * far_z \
		and local.position.y <= half_v * far_z and local.end.y >= -half_v * far_z


func _count(level: Level, camera: Camera3D) -> Dictionary:
	var out := {"calls": 0.0, "shadow_calls": 0.0, "triangles": 0.0, "shadow_triangles": 0.0, "materials": 0.0, "lights": 0.0}
	var materials := {}
	for entry: Array in _drawn(level):
		var g: GeometryInstance3D = entry[0]
		var box := _box(g)
		var cost := _mesh_cost(entry[1])
		var seen := _sees(camera, g, box)
		var casts := g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
			and camera.global_position.distance_to(box.get_center()) - box.size.length() * 0.5 < SHADOW_REACH
		var passes := 2 if g.material_overlay else 1
		if seen:
			out.calls += cost[1] * passes
			out.triangles += cost[0] * entry[2] * passes
			for surface in (entry[1] as Mesh).get_surface_count():
				var m: Material = g.material_override if g.material_override else (entry[1] as Mesh).surface_get_material(surface)
				materials[m] = true
		if casts:
			out.shadow_calls += cost[1]
			out.shadow_triangles += cost[0] * entry[2]
	out.materials = materials.size()
	for node: Node in level.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if not light.is_visible_in_tree():
			continue
		if light is DirectionalLight3D or (light is OmniLight3D
				and camera.global_position.distance_to(light.global_position) < 80.0 + (light as OmniLight3D).omni_range):
			out.lights += 1
	return out


## The meshes that weigh most on the whole level, to know what is worth thinning.
func _heaviest(level: Level, _camera: Camera3D) -> void:
	var by := {}
	for entry: Array in _drawn(level):
		var g: GeometryInstance3D = entry[0]
		var name := str(g.get_parent().name) + "/" + str((entry[1] as Mesh).resource_name)
		if (entry[1] as Mesh).resource_name == "":
			name = str(g.get_parent().name) + "/" + str(g.name).rstrip("0123456789@")
		var row: Array = by.get_or_add(name, [0.0, 0, 0])
		row[0] += _mesh_cost(entry[1])[0] * entry[2]
		row[1] += entry[2]
		row[2] += 1
	var names := by.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return by[a][0] > by[b][0])
	print("  heaviest on the whole level (triangles, instances, nodes):")
	for name: String in names.slice(0, 12):
		print("    %-44s %9.2f million %7d %5d" % [name.left(44), by[name][0] / 1e6, by[name][1], by[name][2]])


func _enemies() -> void:
	print("  enemy models (triangles each, surfaces; drawn twice with the ink outline, again in shadow):")
	var ids := Content.enemies.keys()
	ids.sort()
	for id: String in ids:
		var def: EnemyDef = Content.enemies[id]
		var model := Models.mesh(def.model) if not def.model.is_empty() else null
		if model:
			var cost := _mesh_cost(model)
			print("    %-16s %6d triangles, %d surfaces" % [id, cost[0], cost[1]])
