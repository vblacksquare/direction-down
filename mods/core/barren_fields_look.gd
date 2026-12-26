extends RefCounted
## The one material of everything the settlers of the Barren Fields made (barren_fields_thing.gdshader), put on the
## models of a level of that planet in the place of the plain one they were exported with.

const ThingShader := preload("barren_fields_thing.gdshader")
const MATERIAL := "bf_thing"


static func register(api: ModApi, planet: String) -> void:
	var made := ShaderMaterial.new()
	made.shader = ThingShader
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
					var material := mesh.surface_get_material(i)
					if material and material.resource_name == MATERIAL:
						mesh.surface_set_material(i, made)
						done[mesh] = true
			elif not done[mesh]:
				continue)
