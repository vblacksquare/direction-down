extends Node
## The first planet's own ground and stone (mods/core/planet_first.gd): they stand in for the common sets on its levels
## only, the other planets, the ship and the menu keep the common ones, and a set another mod has brought stays.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/first_planet_surfaces.gd

const OWN := "level/planet1/surfaces/"
const COMMON := "level/planet1/textures/"

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	call_deferred("_run")


func _run() -> void:
	_check("at rest the common sets are the old ones", [_from("grass"), _from("hull")], [COMMON, COMMON])
	var level := Level.new()
	add_child(level)
	level.build(1, true)
	_check("a level of the first planet has its own sets", [_from("grass"), _from("hull"), _from("relic"), _from("rock")],
		[OWN, OWN, OWN, OWN])
	_check("... what it draws nothing for stays common", [_from("alloy"), _from("bone")], [COMMON, COMMON])
	_check("... and they pack into the terrain's arrays", LevelTextures.terrain().albedo.get_layers(), LevelTextures.LAYERS.size())
	var ground: ShaderMaterial = level._view.terrain_material()
	_check("... its ground shows the drawing", ground.get_shader_parameter("detail"), 0.7)
	_check("... and its stone its courses", RelicMaterials.of("native_stone").get_shader_parameter("detail"), 0.85)
	level.free()

	_enter("hollow")
	_check("another planet gets the common sets back", [_from("grass"), _from("hull"), _from("relic"), _from("rock")],
		[COMMON, COMMON, COMMON, COMMON])
	_check("... and stone made anew of them", RelicMaterials.of("native_stone").get_shader_parameter("detail"), 0.14)
	_enter("")
	_check("back on the first planet, its own again", [_from("grass"), _from("hull")], [OWN, OWN])

	_enter("hollow")
	var sets: Dictionary = Content.level_textures.terrain
	sets["grass"] = {"albedo": "res://mods/other/grass.png", "normal": "", "orm": "", "tile": 4.0}
	_enter("")
	_check("a set another mod brought stays its own", [sets["grass"].albedo, _from("hull")], ["res://mods/other/grass.png", OWN])

	print("[test] first_planet_surfaces: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## What a level of `planet` ("": the first) says before it is dressed.
func _enter(planet: String) -> void:
	Hooks.emit("level.atmosphere", {"level": null, "air": {}, "seed": 1, "stage": 0, "planet": planet, "mood": "", "data": {}})


## Which folder the common set of a layer comes from now.
func _from(layer: String) -> String:
	var path := str(Content.level_textures.terrain[layer].albedo)
	return OWN if OWN in path else COMMON if COMMON in path else path


func _check(what: String, got: Variant, want: Variant) -> void:
	var same: bool = is_equal_approx(got, want) if want is float and got is float else got == want
	print("  %s %s" % ["ok  " if same else "FAIL", what])
	if not same:
		_failed += 1
		print("      got %s, want %s" % [got, want])
