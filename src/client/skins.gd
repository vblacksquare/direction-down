class_name Skins
## Puts a SkinDef on a character's model: the colours of its surfaces, by their material's name.


## The glowing material a model is built with (Models.player).
static func neon(skin: SkinDef) -> Material:
	return Palette.glow(skin.neon if skin and skin.neon.a > 0.0 else Palette.PLAYER_NEON, 2.5)


static func paint(model: Node, skin: SkinDef) -> void:
	if model == null or skin == null:
		return
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i)
			if base == null or not skin.colors.has(base.resource_name):
				continue
			var had := mi.get_surface_override_material(i)
			var own := (had if had else base).duplicate() as ShaderMaterial
			if own:
				own.set_shader_parameter("albedo", skin.colors[base.resource_name])
				mi.set_surface_override_material(i, own)
