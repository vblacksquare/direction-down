class_name GroundBlend
extends RefCounted
## Client: tells the materials of what stands on the ground (structures, rocks, containers) how high the terrain is
## and what it is made of at every spot, so the ground can climb up their feet (ground_blend.gdshaderinc).

static var _params: Dictionary = {}
static var _known: Array[WeakRef] = []


## The level that is shown now: every material made before and after reads it.
static func use(layout: LevelGenerator.Layout, view: TerrainView) -> void:
	var n := layout.samples()
	var height := Image.create_from_data(n, n, false, Image.FORMAT_RF, layout.terrain.to_byte_array())
	_params = {"ground_height": ImageTexture.create_from_image(height), "ground_a": view.splat_texture(view.splat_a),
		"ground_b": view.splat_texture(view.splat_b), "ground_origin": layout.outer_half() + 0.5, "ground_size": float(n)}
	var tex := LevelTextures.terrain()
	if not tex.is_empty():
		_params.merge({"ground_tex": tex.albedo, "ground_tiles": tex.tiles})
	_params.merge(GroundColors.all(), true)
	look({"ground_detail": null, "ground_hues": null, "ground_plain": null})
	var alive: Array[WeakRef] = []
	for ref in _known:
		var m := ref.get_ref() as ShaderMaterial
		if m:
			alive.append(ref)
			_give(m)
	_known = alive


## What a planet gives the shader of its terrain (terrain.gdshader), so that the ground at the foot of things is the same.
static func look_of(ground: Dictionary) -> void:
	var values := {"ground_detail": ground.get("detail"), "ground_hues": ground.get("colourful")}
	for parameter: String in GroundColors.PARAMS:
		if ground.has(parameter):
			values[parameter] = ground[parameter]
	look(values)


## How the planet draws its ground, where it is not as every planet does (PlanetLook): parameters of
## ground_blend.gdshaderinc; null is the usual.
static func look(values: Dictionary) -> void:
	_params.merge(values, true)
	for ref in _known:
		var m := ref.get_ref() as ShaderMaterial
		if m:
			for key: String in values:
				m.set_shader_parameter(key, values[key])


## A material whose shader includes ground_blend.gdshaderinc.
static func register(m: ShaderMaterial) -> void:
	_known.append(weakref(m))
	_give(m)


static func _give(m: ShaderMaterial) -> void:
	for key: String in _params:
		m.set_shader_parameter(key, _params[key])
