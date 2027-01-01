extends RefCounted
## The one material of what is not stone on the Barren Fields: the wood and the cloth of the mill and the landing's
## paving (barren_fields_thing.gdshader), put on the models of a level of that planet in the place of the plain one
## they were exported with. And the stone of the ancients, which is paler and warmer here than elsewhere, dried by the
## wind, and shows its courses; the mill's rough stone, every block of which takes another piece of the drawing; and the
## dry grass lying under the wheat, whose blades can be seen.

const ThingShader := preload("barren_fields_thing.gdshader")
const MATERIAL := "bf_thing"
const WOOD := "res://mods/core/level/barren_fields/things/wood_"
const FIELDSTONE := "bf_fieldstone"
const BOULDER := "bf_boulder"
const STONE := Color(1.1, 1.09, 1.07)
const STONE_DRAWN := 0.85
const STONE_RELIEF := 0.55
const ROUGH_RELIEF := 0.2
const STONE_MOSS := 0.3
const EARTH_DRAWN := 0.9

static var _made: ShaderMaterial


static func material() -> ShaderMaterial:
	if _made == null:
		_made = ShaderMaterial.new()
		_made.shader = ThingShader
		_made.set_shader_parameter("wood_albedo", load(WOOD + "albedo.png"))
		_made.set_shader_parameter("wood_normal", load(WOOD + "normal.png"))
	return _made


static func register(api: ModApi, planet: String) -> void:
	RelicMaterials.add(BOULDER, ["rock", STONE, 0.0, STONE_MOSS, 0.0, STONE_DRAWN])
	RelicMaterials.add(FIELDSTONE, ["rock", STONE, 0.0, STONE_MOSS, 0.0, STONE_DRAWN])
	api.on("level.dressed", func(ctx: Dictionary) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		var level: Level = ctx.level
		if ctx.materials.terrain is ShaderMaterial:
			(ctx.materials.terrain as ShaderMaterial).set_shader_parameter("detail", EARTH_DRAWN)
			(ctx.materials.terrain as ShaderMaterial).set_shader_parameter("colourful", 1.0)
		var stone := RelicMaterials.of("native_stone")
		if stone:
			stone.set_shader_parameter("tint", STONE)
			stone.set_shader_parameter("detail", STONE_DRAWN)
			stone.set_shader_parameter("normal_strength", STONE_RELIEF)
			stone.set_shader_parameter("colourful", 1.0)
			stone.set_shader_parameter("moss", STONE_MOSS)
		for name: String in [FIELDSTONE, BOULDER]:
			var rough := RelicMaterials.of(name)
			if rough:
				rough.set_shader_parameter("normal_strength", ROUGH_RELIEF)
				rough.set_shader_parameter("colourful", 1.0)
				rough.set_shader_parameter("shuffle", 1.0 if name == FIELDSTONE else 0.0)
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
