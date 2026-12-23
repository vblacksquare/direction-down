extends Node
## The client side of the level, built headless (docs/level-blocks.md): the terrain and water meshes, the scatter,
## the planet environment and the fog round the map. Nothing may error or hang, and the pieces must exist.
## (A script run with --script directly cannot name the game's classes: the autoloads do not exist yet while it
## compiles, so it fails and never quits. Tests go through run.gd, which loads them afterwards.)
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/level_visuals.gd

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	var level := Level.new()
	add_child(level)
	var t := Time.get_ticks_msec()
	level.build(7, true)
	print("[test] level_visuals: client build took %d ms" % (Time.get_ticks_msec() - t))
	call_deferred("_run", level)


func _run(level: Level) -> void:
	# Shaders compile in the headless run too (the renderer exists, only the window does not): one that does not
	# lists no uniforms and prints a SHADER ERROR, which run_all.sh does not treat as an error by itself.
	for path: String in ["terrain", "water", "grass", "plant", "relic", "relic_seam", "sky", "border_fog"]:
		var shader := load("res://src/client/%s.gdshader" % path) as Shader
		_check("%s.gdshader compiles" % path, shader != null and not shader.get_shader_uniform_list().is_empty(), true)
	var terrain_chunks := 0
	var water_meshes := 0
	var view := level.get_node_or_null("Terrain")
	_check("the terrain view exists", view != null, true)
	if view:
		for c in view.get_children():
			if c is MeshInstance3D and c.name == "Water":
				water_meshes += 1
			elif c is MeshInstance3D:
				terrain_chunks += 1
	var side := ceili(level.layout.outer_half() * 2.0 / TerrainView.CHUNK)
	_check("terrain chunks cover the world", [terrain_chunks, side >= 12], [side * side, true])
	var textures := LevelTextures.terrain()
	_check("the terrain textures were packed (the core mod brings them)", textures.is_empty(), false)
	if not textures.is_empty():
		_check("... one layer of albedo, normal and ORM per set", [textures.albedo.get_layers(), textures.normal.get_layers(),
			textures.orm.get_layers()], [LevelTextures.LAYERS.size(), LevelTextures.LAYERS.size(), LevelTextures.LAYERS.size()])
		var chunk: MeshInstance3D = view.get_child(0)
		_check("... and the terrain draws with the blending shader", chunk.material_override is ShaderMaterial, true)
		_check("... that has a splat map of the world", view.splat_a.size(), view.get_n() * view.get_n() * 4)
	_check("the water textures were found", LevelTextures.water().has("normal_large") and LevelTextures.water().has("foam"), true)
	_check("the rivers have a flow", view.flow.size() == view.get_n() * view.get_n() and not _flow_is_zero(view), true)
	_check("there is water", water_meshes, 1)
	_check_shore(level)
	var fog: ShaderMaterial = level.get_node("BorderFog").material_override
	_check("the border fog lies round this map", fog.get_shader_parameter("map_half"), level.map_half)
	_check("... drawn over the water, under the rest", Level.WATER_PRIORITY < fog.render_priority and fog.render_priority < 0, true)
	_check("a world environment", _has_env(level), true)
	# Volumetric fog is off without a renderer, so build the patchy mist over the world by hand.
	var mist := level._ground_mist()
	_check("the ground mist covers the world", mist.size.x >= level.outer_half * 2.0, true)
	mist.free()
	level.update_outside(0.0, 0.1)
	level.update_outside(30.0, 0.1)
	level.fill_scatter(Vector3(0.0, 0.0, 0.0))
	_check("scatter near the spawn", level.scatter_count() > 1000, true)
	_check_relics(level)
	_check("grass has levels of detail: only part of the instances show at once",
		level._scatter.visible_count(Vector3.ZERO) < level.scatter_count() * 0.6, true)
	_check("... and the dense near layer is in range at the player", level._scatter.visible_count(Vector3.ZERO) > 1000, true)
	_check_without_textures()
	print("[test] level_visuals: %d scatter instances at the spawn" % level.scatter_count())
	print("[test] level_visuals: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The water's mesh covers all the server has wet and reaches under its banks; the shaders know the ground under it, and a
## river runs faster in its middle than at its edges.
func _check_shore(level: Level) -> void:
	var view: TerrainView = level.get_node("Terrain")
	var layout := level.layout
	var mesh: Mesh = (view.get_node("Water") as MeshInstance3D).mesh
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var n := view.get_n()
	var half := layout.outer_half()
	var covered := PackedByteArray()
	covered.resize(n * n)
	for v in verts:
		covered[roundi(v.z + half) * n + roundi(v.x + half)] = 1
	var bare := 0
	var under_bank := 0
	var flooded := 0
	for v in verts:
		var k := roundi(v.z + half) * n + roundi(v.x + half)
		if layout.water[k] <= LevelGenerator.WATER_NONE:
			under_bank += 1
			# Where the server has no water and the ground is low, the mesh goes under the ground.
			if layout.terrain[k] < v.y - 0.03:
				flooded += 1
	for j in range(1, n - 1):
		for i in range(1, n - 1):
			var k := j * n + i
			var w := layout.water[k]
			if w > LevelGenerator.WATER_NONE and layout.terrain[k] < w - 0.05 and covered[k] == 0:
				bare += 1
	_check("every wet sample is under the mesh", bare, 0)
	_check("... which reaches under the banks", under_bank > 100, true)
	_check("... and shows no water where the server has none", flooded, 0)
	for material: ShaderMaterial in [view.water_material(), view.terrain_material()]:
		_check("the ground under the water is known to %s" % material.shader.resource_path.get_file(),
			[material.get_shader_parameter("shore_half"), material.get_shader_parameter("shore_tex") != null], [half, true])
	var river: Dictionary = layout.rivers[0]
	var mid := (river.points as PackedVector2Array).size() / 2
	var at: Vector2 = river.points[mid]
	var side: Vector2 = (river.points[mid + 1] - at).orthogonal().normalized() * float(river.half[mid])
	var speeds: Array[float] = []
	for p: Vector2 in [at, at + side]:
		speeds.append(view.flow[roundi(p.y + half) * n + roundi(p.x + half)].length())
	_check("a river runs faster in its middle than at its edge", speeds[0] > speeds[1] + 0.2, true)


## The structures wear the textured materials of the ancients, and old paving shows in the ground round them.
func _check_relics(level: Level) -> void:
	var dressed := 0
	var plain := 0
	for mi: MeshInstance3D in level.find_children("*", "MeshInstance3D", true, false):
		if not String(mi.name).ends_with("_props"):
			continue
		for i in mi.mesh.get_surface_count():
			if mi.get_surface_override_material(i) is ShaderMaterial:
				dressed += 1
			else:
				plain += 1
	_check("props wear the relic materials", dressed > 50, true)
	_check("... all of them", plain, 0)
	var view: TerrainView = level.get_node("Terrain")
	var paved := 0
	for k in range(2, view.splat_b.size(), 4):
		if view.splat_b[k] > 128:
			paved += 1
	_check("old paving shows in the ground", paved > 500, true)
	_check("... and does not cover it", paved < view.get_n() * view.get_n() / 5, true)


## A mod list without textures: the terrain keeps its vertex colours and the water its procedural waves.
func _check_without_textures() -> void:
	var saved := Content.level_textures.duplicate(true)
	Content.level_textures.clear()
	LevelTextures.reset()
	var level := Level.new()
	add_child(level)
	level.build(11, true)
	var view: Node = level.get_node("Terrain")
	var chunk: MeshInstance3D = view.get_child(0)
	_check("without textures the terrain is plain vertex colours", chunk.material_override is StandardMaterial3D, true)
	var water: MeshInstance3D = view.get_node_or_null("Water")
	if water:
		_check("... and the water still has its shader", (water.material_override as ShaderMaterial).get_shader_parameter("use_maps"), false)
	level.free()
	Content.level_textures = saved
	LevelTextures.reset()


func _flow_is_zero(view: Node) -> bool:
	for f: Vector2 in view.flow:
		if f != Vector2.ZERO:
			return false
	return true


func _has_env(level: Level) -> bool:
	for c in level.get_children():
		if c is WorldEnvironment:
			return true
	return false


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("FAILED %s (got %s, want %s)" % [what, str(got), str(want)])
