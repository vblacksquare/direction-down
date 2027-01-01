extends Node
## The growth at the foot of the trees (mods/core/tree_ground.gd): it is there on every planet with wood, it is drawn
## and nothing else, every tuft and mound stands on the ground or the water under it, and there are not too many.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/tree_ground.gd

const TIME_LIMIT := 300.0
const TreeGround := preload("res://mods/core/tree_ground.gd")
## Planets looked at ("" is the first one).
const PLANETS: Array[String] = ["", "great_roots", "warm_mire", "frozen_reach", "storm_roost", "barren_fields",
	"native_city"]
## The most instances a level may have (great_roots, the most wooded, has about 54 000).
const MOST := 70000
## How far an instance's origin may be from its ground, metres.
const OFF := 0.15

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	TreeGround.keep_buffers = true
	_run()


func _run() -> void:
	for planet: String in PLANETS:
		PlanetDef.current = Content.planets.get(planet)
		var level := Level.new()
		add_child(level)
		await level.build(1, true)
		await get_tree().process_frame
		var growth := level.get_node_or_null("TreeGround")
		var called := planet if planet != "" else "plains"
		_check("%s has growth at its trees" % called, growth != null, true)
		if growth:
			growth.finish()
			var count: int = growth.count()
			_check("%s: something grows (%d)" % [called, count], count > 50, true)
			_check("%s: not too much grows (%d)" % [called, count], count <= MOST, true)
			_check("%s: it is drawn only" % called, growth.find_children("*", "CollisionObject3D", true, false).size(), 0)
			_check_standing(called, level, growth)
		level.free()
	print("[test] tree_ground: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_standing(called: String, level: Level, growth: Node) -> void:
	var looked := 0
	var off := 0
	for node: MultiMeshInstance3D in growth.get_children():
		var floats: PackedFloat32Array = node.get_meta("buffer", PackedFloat32Array())
		# Twelve floats an instance, the origin in the fourth, the eighth and the twelfth.
		for i in range(0, floats.size(), 12 * 7):
			looked += 1
			if absf(floats[i + 7] - level.layout.terrain_at(floats[i + 3], floats[i + 11])) > OFF:
				off += 1
	_check("%s: instances were looked at (%d)" % [called, looked], looked > 10, true)
	_check("%s: all stand on their ground (%d of %d do not)" % [called, off, looked], off, 0)


func _check(label: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("FAIL %s: got %s, want %s" % [label, got, want])
