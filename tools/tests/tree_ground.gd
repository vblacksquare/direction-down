extends Node
## The skirts where trees, stones and walls meet the ground (mods/core/tree_ground.gd): they are there on every planet
## with such things, drawn and nothing else, every one stands on the ground under it, there are not too many of them nor of their nodes, and
## grass_density thins them.
## And what stands on the ground knows its colours (ground_blend.gd): those of the terrain of that planet.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/tree_ground.gd

const TIME_LIMIT := 300.0
const TreeGround := preload("res://mods/core/tree_ground.gd")
## Planets looked at ("" is the first one).
const PLANETS: Array[String] = ["", "great_roots", "warm_mire", "frozen_reach", "storm_roost", "native_city",
	"salt_waste", "ashen_coast", "barren_fields"]
## The most skirts and stilts a level may have, their triangles and their nodes (great_roots, the most wooded).
const MOST := 40000
const MOST_TRIANGLES := 3000000
const MOST_NODES := 700
## How far an instance's origin may be from its ground, metres.
const OFF := 0.15

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	TreeGround.keep_buffers = true
	_run()


func _run() -> void:
	var density := float(Settings.values.grass_density)
	for planet: String in PLANETS:
		var level := await _level(planet)
		var growth := level.get_node_or_null("TreeGround")
		var called := planet if planet != "" else "plains"
		_check("%s has skirts" % called, growth != null, true)
		if growth:
			_check("%s: it is the planet asked for" % called, PlanetDef.current == Content.planets.get(planet), true)
			var count: int = growth.count()
			var triangles := 0
			for node: MultiMeshInstance3D in growth.get_children():
				triangles += node.multimesh.instance_count * node.multimesh.mesh.surface_get_array_index_len(0) / 3
			print("[test] tree_ground: %s %d instances, %d triangles, %d nodes" % [called, count, triangles, growth.get_child_count()])
			_check("%s: something lies there (%d)" % [called, count], count > 50, true)
			_check("%s: not too much (%d)" % [called, count], count <= MOST, true)
			_check("%s: not too many triangles (%d)" % [called, triangles], triangles <= MOST_TRIANGLES, true)
			_check("%s: not too many nodes (%d)" % [called, growth.get_child_count()], growth.get_child_count() <= MOST_NODES, true)
			_check("%s: it is drawn only" % called, growth.find_children("*", "CollisionObject3D", true, false).size(), 0)
			_check_standing(called, level, growth)
			_check_colours(called, level)
			if planet == "great_roots":
				level.free()
				Settings.values.grass_density = 0.3
				level = await _level(planet)
				var thin: int = level.get_node("TreeGround").count()
				_check("grass_density thins them (%d of %d)" % [thin, count], thin < count * 0.4, true)
				Settings.values.grass_density = density
		level.free()
	print("[test] tree_ground: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _level(planet: String) -> Level:
	var level := Level.new()
	add_child(level)
	await level.build(1, true, {"planet": planet} if planet != "" else {})
	var growth := level.get_node_or_null("TreeGround")
	if growth:
		growth.finish()
	return level


func _check_colours(called: String, level: Level) -> void:
	var ground := (level._view as TerrainView).terrain_material() as ShaderMaterial
	var wanted := {"ground_detail": ground.get_shader_parameter("detail"), "ground_hues": ground.get_shader_parameter("colourful")}
	for parameter: String in GroundColors.PARAMS:
		wanted[parameter] = ground.get_shader_parameter(parameter)
	var looked := 0
	var off: Dictionary = {}
	for ref: WeakRef in GroundBlend._known:
		var material := ref.get_ref() as ShaderMaterial
		if material == null:
			continue
		looked += 1
		for parameter: String in wanted:
			if material.get_shader_parameter(parameter) != wanted[parameter]:
				off[parameter] = "%s, %s, want %s" % [material.shader.resource_path.get_file(), material.get_shader_parameter(parameter), wanted[parameter]]
	_check("%s: materials that meet the ground were looked at (%d)" % [called, looked], looked > 2, true)
	_check("%s: they know the colours of its ground (not: %s)" % [called, off], off.size(), 0)


func _check_standing(called: String, level: Level, growth: Node) -> void:
	var looked := 0
	var off := 0
	for node: MultiMeshInstance3D in growth.get_children():
		var floats: PackedFloat32Array = node.get_meta("buffer", PackedFloat32Array())
		# Sixteen floats an instance, the origin in the fourth, the eighth and the twelfth. A stilt stands in the bed.
		for i in range(0, floats.size(), 16 * 7):
			looked += 1
			var above := floats[i + 7] - level.layout.terrain_at(floats[i + 3], floats[i + 11])
			if absf(above) > OFF and absf(above + 0.3) > OFF:
				off += 1
	_check("%s: instances were looked at (%d)" % [called, looked], looked > 10, true)
	_check("%s: all stand on their ground (%d of %d do not)" % [called, off, looked], off, 0)


func _check(label: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("FAIL %s: got %s, want %s" % [label, got, want])
