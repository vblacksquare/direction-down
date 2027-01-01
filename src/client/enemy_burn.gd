class_name EnemyBurn
## Client: how a dead enemy goes unless it has a death of its own (EnemyDef.death): it burns away in pieces like
## paper. EnemyView draws the burning bodies of a type with one MultiMesh of their own, whose materials copy the
## living enemy's into a shader that can burn (enemy_burn.gdshader). A body on that layer that is not burnt at all looks
## as on its own: so are the living drawn that hide the hero (EnemyVeil).

const SHADER := preload("res://src/client/enemy_burn.gdshader")
const OUTLINE := preload("res://src/client/outline_burn.gdshader")
## Seconds a body burns: TIME and TIME_PER_METRE for every metre of its height, no more than MAX_TIME.
const TIME := 1.0
const TIME_PER_METRE := 0.25
const MAX_TIME := 2.4
## BURN_SCALE in paper_burn.gdshaderinc.
const DATA_SCALE := 0.49


static func duration(height: float) -> float:
	return minf(TIME + TIME_PER_METRE * height, MAX_TIME)


## The last component of the instance data: the elite index and how much has burnt, 0..1.
static func data(elite: int, burnt: float) -> float:
	return elite + clampf(burnt, 0.0, 1.0) * DATA_SCALE


## A layer for the burning bodies of the enemies drawn by `living`, which are `height` metres tall.
static func layer(living: MultiMeshInstance3D, height: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = living.multimesh.mesh
	var out := MultiMeshInstance3D.new()
	if living.material_override:
		out.material_override = material(living.material_override, height)
	elif mm.mesh is ArrayMesh:
		var copy := mm.mesh.duplicate() as ArrayMesh
		copy.custom_aabb = (mm.mesh as ArrayMesh).custom_aabb
		for i in copy.get_surface_count():
			copy.surface_set_material(i, material(copy.surface_get_material(i), height))
		mm.mesh = copy
	mm.instance_count = 8
	mm.visible_instance_count = 0
	out.multimesh = mm
	var ink := living.material_overlay.duplicate() as ShaderMaterial
	ink.shader = OUTLINE
	ink.set_shader_parameter("burn_size", height)
	out.material_overlay = ink
	return out


## The burning counterpart of a living enemy's material. One it does not know turns out plain dark.
static func material(from: Material, height: float) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = SHADER
	out.set_shader_parameter("burn_size", height)
	var values := {"albedo": Color(0.1, 0.1, 0.1)}
	if from is BaseMaterial3D:
		var base := from as BaseMaterial3D
		values = {"albedo": base.albedo_color, "use_color": base.vertex_color_use_as_albedo}
		if base.albedo_texture:
			values.albedo_texture = base.albedo_texture
		if base.emission_enabled:
			values.emission = base.emission
			values.emission_energy = base.emission_energy_multiplier
	elif from is ShaderMaterial:
		var source := from as ShaderMaterial
		var albedo: Variant = source.get_shader_parameter("albedo")
		if albedo is float:  # EnemyView's own: shares of the instance's colour
			values = {"albedo": Color.WHITE, "albedo_strength": albedo, "use_color": true, "emission": Color.WHITE,
				"emission_energy": source.get_shader_parameter("glow"), "emission_use_color": true}
			values.elite_colors = source.get_shader_parameter("elite_colors")
			values.elite_edges = values.elite_colors != null
		elif albedo is Color:  # toon.gdshader and toon_vat.gdshader
			values = {"albedo": albedo}
			for name: String in ["emission", "emission_energy"]:
				values[name] = source.get_shader_parameter(name)
			values.use_color = source.get_shader_parameter("use_vertex_color")
			values.charged = source.get_shader_parameter("charged")
		for name: String in ["use_vat", "vat_texture", "vat_ids_per_row", "vat_rows_per_frame", "vat_grounded", "rim_light",
				"rim_strength", "half_band"]:
			values[name] = source.get_shader_parameter(name)
		if values.vat_texture:
			values.use_vat = true
	for name: String in values:
		if values[name] != null:
			out.set_shader_parameter(name, values[name])
	return out
