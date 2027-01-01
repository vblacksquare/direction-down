extends RefCounted
## How much of the drawn surfaces shows on one planet, where it is more than the calm share every planet has: the ground
## (terrain.gdshader) and the named materials of what stands on it (RelicMaterials, relic.gdshader).


## `ground`: parameter of the terrain's shader -> value; `things`: name of a material -> {parameter of relic.gdshader ->
## value}. Both are set on the planet's own materials whenever a level of it has been dressed.
static func register(api: ModApi, planet: String, ground: Dictionary, things: Dictionary) -> void:
	api.on("level.dressed", func(ctx: Dictionary) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		if ctx.materials.terrain is ShaderMaterial:
			_give(ctx.materials.terrain, ground)
			GroundBlend.look({"ground_detail": ground.get("detail"), "ground_hues": ground.get("colourful")})
		for name: String in things:
			_give(RelicMaterials.of(name), things[name]))


static func _give(material: ShaderMaterial, values: Dictionary) -> void:
	if material == null:
		return
	for parameter: String in values:
		material.set_shader_parameter(parameter, values[parameter])
