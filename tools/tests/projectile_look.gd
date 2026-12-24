extends Node
## How projectiles look (ProjectileDef.shape and glow): shots of light stay glowing balls stretched along the flight,
## a solid one is lit like the world, outlined and casts a shadow, a rock is a faceted stone that tumbles.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/projectile_look.gd

var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_check_defs()
	_check_rock()
	_check_view()
	_check_lob()
	print("[test] projectile_look: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_defs() -> void:
	var plain := ProjectileDef.new({"id": "t_plain"})
	_check("a projectile is a glowing ball unless it says otherwise", [plain.shape, plain.glow], ["ball", 8.0])
	var boulder: ProjectileDef = Content.projectiles["boulder"]
	_check("the golem's boulder is a matte rock", [boulder.shape, boulder.glow], ["rock", 0.0])
	_check("the mortar's shell is a matte ball", _look_of("mortar_shell"), ["ball", 0.0])
	for id: String in ["fireball", "arrow", "army_shell", "coast_brine"]:
		_check("%s still glows" % id, _look_of(id), ["ball", 8.0])
	var api := ModApi.new(Mods.loaded[0])
	api.projectile({"id": "bad_look", "shape": "rok", "glow": -1.0})
	_check("an unknown shape is reported", "\n".join(Mods.check()).contains("unknown shape \"rok\""), true)
	_check("... and drawn as a ball; glow is not below nothing", _look_of("bad_look"), ["ball", 0.0])


func _check_rock() -> void:
	var mesh := ProjectileLook.rock(0.45)
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	_check("a rock is low-poly", verts.size() <= 240, true)
	var near := INF
	var far := 0.0
	var inward := 0
	var clockwise := 0
	for i in range(0, verts.size(), 3):
		var middle := (verts[i] + verts[i + 1] + verts[i + 2]) / 3.0
		if normals[i].dot(middle) <= 0.0:
			inward += 1
		if (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i]).dot(middle) > 0.0:
			clockwise += 1
		for v in 3:
			near = minf(near, verts[i + v].length())
			far = maxf(far, verts[i + v].length())
	_check("its faces look outwards", [inward, clockwise], [0, verts.size() / 3])
	_check("it is irregular, about its radius (%.2f to %.2f m)" % [near, far], far - near > 0.12 and near > 0.25 and far < 0.65,
		true)
	_check("the same stone is built once", ProjectileLook.rock(0.45) == mesh, true)


func _check_view() -> void:
	var view := ProjectileView.new()
	add_child(view)
	var level := Level.new()
	view.setup(level)
	var ids := view._defs.map(func(d: ProjectileDef) -> String: return d.id)
	var rock: MultiMeshInstance3D = view._layers[ids.find("boulder")]
	_check("a rock casts a shadow", rock.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_check("... does not shine", _emission(rock), 0.0)
	_check("... has its ink outline, as the settings say", rock.material_overlay != null, bool(Settings.values.outlines))
	var fire: MultiMeshInstance3D = view._layers[ids.find("fireball")]
	var flames := fire.material_override as ShaderMaterial
	_check("a fireball shines, at the brightness of its glow",
		[flames.shader == ProjectileLook.GLOW, flames.get_shader_parameter("bright")], [true, 1.0])
	_check("... with no shadow and no outline", fire.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and fire.material_overlay == null, true)

	var outlines: bool = Settings.values.outlines
	Settings.values.outlines = not outlines
	Settings.graphics_revision += 1
	view._process(0.0)
	_check("outlines follow the setting in a match", rock.material_overlay != null, not outlines)
	Settings.values.outlines = outlines
	Settings.graphics_revision += 1

	# Headless keeps no MultiMesh transforms: the pose itself is checked. Straight up:
	# an empty level has no width.
	var from := Vector3(0.0, 300.0, 0.0)
	for id: String in ["boulder", "fireball"]:
		view.launch(ids.find(id), ids.find(id), from, Vector3(0.0, 20.0, 0.0), 0.0, 3.0, -1)
	var stone: ProjectileView.Shot = view._flying[ids.find("boulder")]
	var flame: ProjectileView.Shot = view._flying[ids.find("fireball")]
	view._process(0.05)
	var first := view._pose(stone, view._defs[stone.type])
	_check("a rock is not stretched along the flight",
		first.get_scale().is_equal_approx(Vector3.ONE * ProjectileView.DRAW_SCALE), true)
	var long := view._pose(flame, view._defs[flame.type]).get_scale()
	_check("a glowing shot is", long.z > long.x * 2.0, true)
	view._process(0.05)
	_check("a rock tumbles", view._pose(stone, view._defs[stone.type]).is_equal_approx(first), false)
	view.queue_free()
	level.free()


func _check_lob() -> void:
	for id: String in ["army_shell", "boulder"]:
		var lob := LobView.new()
		add_child(lob)
		lob.setup(Vector3.ZERO, Vector3(10.0, 0.0, 0.0), 1.0, Content.projectiles[id])
		_check("a lobbed %s" % id, lob.get_child_count(), LobView.TRAIL if id == "army_shell" else 1)
		lob.queue_free()


func _look_of(id: String) -> Array:
	var def: ProjectileDef = Content.projectiles[id]
	return [def.shape, def.glow]


func _emission(layer: MultiMeshInstance3D) -> float:
	var energy: Variant = (layer.material_override as ShaderMaterial).get_shader_parameter("emission_energy")
	return 0.0 if energy == null else float(energy)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
