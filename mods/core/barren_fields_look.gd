extends RefCounted
## The one material of what is not stone on the Barren Fields: the wood and the cloth of the mill and the landing's
## paving (barren_fields_thing.gdshader), put on the models of a level of that planet in the place of the plain one
## they were exported with. And the stone of the ancients, which is paler and warmer here than elsewhere, dried by the
## wind, and shows its courses.

const ThingShader := preload("barren_fields_thing.gdshader")
const MATERIAL := "bf_thing"
const STONE := Color(2.1, 2.03, 1.9)
const STONE_DRAWN := 0.42

static var _made: ShaderMaterial


static func material() -> ShaderMaterial:
	if _made == null:
		_made = ShaderMaterial.new()
		_made.shader = ThingShader
	return _made


static func register(api: ModApi, planet: String) -> void:
	api.on("level.dressed", func(ctx: Dictionary) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		var level: Level = ctx.level
		var stone := RelicMaterials.of("native_stone")
		if stone:
			stone.set_shader_parameter("tint", STONE)
			stone.set_shader_parameter("detail", STONE_DRAWN)
			stone.set_shader_parameter("normal_strength", STONE_DRAWN)
		var done := {}
		for node: Node in level.find_children("*", "GeometryInstance3D", true, false):
			var mesh: Mesh = null
			if node is MeshInstance3D:
				mesh = (node as MeshInstance3D).mesh
			elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh:
				mesh = (node as MultiMeshInstance3D).multimesh.mesh
			if mesh == null:
				continue
			if not done.has(mesh):
				done[mesh] = false
				for i in mesh.get_surface_count():
					var plain := mesh.surface_get_material(i)
					if plain and plain.resource_name == MATERIAL:
						mesh.surface_set_material(i, material())
						done[mesh] = true
			elif not done[mesh]:
				continue)
