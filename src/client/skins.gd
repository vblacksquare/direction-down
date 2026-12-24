class_name Skins
## Puts a SkinDef on a character's model: the colours of its surfaces, by their material's name.


## The glowing material a model is built with (Models.player).
static func neon(skin: SkinDef) -> Material:
	return Palette.glow(skin.neon if skin and skin.neon.a > 0.0 else Palette.PLAYER_NEON, 2.5)


## Also remembers the skin on the model, for the parts put on it later (WalkerRig's turrets).
static func paint(model: Node, skin: SkinDef) -> void:
	if model == null or skin == null:
		return
	model.set_meta("skin", skin)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i)
			if base == null:
				continue
			var params: Dictionary = skin.surfaces.get(base.resource_name, {})
			if skin.colors.has(base.resource_name):
				params = params.merged({"albedo": skin.colors[base.resource_name]})
			if params.is_empty():
				continue
			var had := mi.get_surface_override_material(i)
			var own := (had if had else base).duplicate() as ShaderMaterial
			if own:
				for key: String in params:
					own.set_shader_parameter(key, params[key])
				mi.set_surface_override_material(i, own)


## The skin a model wears, null for its usual colours.
static func of(model: Node) -> SkinDef:
	return model.get_meta("skin") as SkinDef if model.has_meta("skin") else null
