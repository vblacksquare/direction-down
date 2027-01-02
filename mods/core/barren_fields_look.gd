extends RefCounted
## The one material of what is not stone on the Barren Fields: the wood and the cloth of the mill and the landing's
## paving (barren_fields_thing.gdshader), put on the models of a level of that planet in the place of the plain one
## they were exported with. And the stone of the ancients, which is paler and warmer here than elsewhere, dried by the
## wind, and shows its courses; the mill's rough stone, every block of which takes another piece of the drawing; and the
## dry grass lying under the wheat, whose blades can be seen.

const PlanetLook := preload("planet_look.gd")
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
	var rough := {"normal_strength": ROUGH_RELIEF, "colourful": 1.0}
	PlanetLook.register(api, planet, {"detail": EARTH_DRAWN, "colourful": 1.0}, {
		"native_stone": {"tint": STONE, "detail": STONE_DRAWN, "normal_strength": STONE_RELIEF, "colourful": 1.0, "moss": STONE_MOSS},
		FIELDSTONE: rough.merged({"shuffle": 1.0}), BOULDER: rough})
	api.on("level.dressed", func(ctx: Dictionary) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		var level: Level = ctx.level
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
