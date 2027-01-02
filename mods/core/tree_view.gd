extends RefCounted
## Client: draws the wood and leaves of the tree kit (tools/blender/tree_kit.py) on the pieces of a planet. The kit's
## models name their materials; here those names get the shaders, with the planet's own tints.
##
## A planet dresses its level once it is built:
##
##     var drawn := TreeView.materials({"leaf": {"leaf_lit": Color(0.5, 0.4, 0.2)}, "bark": {"moss_amount": 0.2}})
##     api.on("level.dressed", func(ctx: Dictionary) -> void: TreeView.dress(ctx.level, drawn))
##
## The keys of a look are "bark", "dead", "end" and "leaf"; each holds uniforms of tree_bark.gdshader or
## tree_leaf.gdshader that differ from the ones here.

const DIR := "res://mods/core/level/trees/"
const MOSS := "res://mods/core/level/great_roots/textures/moss_albedo.png"

## The materials of the kit's models.
const BARK := "tree_bark"
const DEAD := "tree_dead"
const END := "tree_end"
const LEAF := "tree_leaf"

## What sets the bleached wood and the wood of a break apart from living bark.
const DEAD_LOOK := {"tint": Vector3(1.7, 1.62, 1.5), "colour_kept": 0.45, "moss_amount": 0.12}
const END_LOOK := {"tint": Vector3(0.6, 0.57, 0.54), "moss_amount": 0.22, "normal_depth": 0.0}


static func bark_material(look: Dictionary = {}) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = load("res://mods/core/tree_bark.gdshader")
	made.set_shader_parameter("bark_albedo", load(DIR + "bark_albedo.png"))
	made.set_shader_parameter("bark_normal", load(DIR + "bark_normal.png"))
	made.set_shader_parameter("moss_albedo", load(MOSS))
	for key: String in look:
		made.set_shader_parameter(key, look[key])
	GroundBlend.register(made)
	return made


static func leaf_material(look: Dictionary = {}) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = load("res://mods/core/tree_leaf.gdshader")
	made.set_shader_parameter("atlas", load(DIR + "leaves.png"))
	for key: String in look:
		made.set_shader_parameter(key, look[key])
	return made


## The material's name in a model -> what it is drawn with.
static func materials(look: Dictionary = {}) -> Dictionary:
	var bark := bark_material(look.get("bark", {}))
	var dead := bark_material(DEAD_LOOK.merged(look.get("dead", {}), true))
	var end := bark_material(END_LOOK.merged(look.get("end", {}), true))
	end.set_shader_parameter("bark_albedo", load(DIR + "wood_albedo.png"))
	return {BARK: bark, DEAD: dead, END: end, LEAF: leaf_material(look.get("leaf", {}))}


## Gives every surface under `level` whose material is named in `drawn` that material. `only`: the path of one model, to
## dress its surfaces and no others (before the rest: a surface is dressed once).
static func dress(level: Node, drawn: Dictionary, only: String = "") -> void:
	var done := {}
	for node: Node in level.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh:
			mesh = (node as MultiMeshInstance3D).multimesh.mesh
		# Not the far scenery: its trunks are the size of hills, and seen through haze.
		if mesh == null or done.has(mesh) or not mesh.resource_path.begins_with(only) \
				or mesh.get_aabb().get_longest_axis_size() > 150.0:
			continue
		done[mesh] = true
		for i in mesh.get_surface_count():
			var material := mesh.surface_get_material(i)
			if material and drawn.has(material.resource_name):
				mesh.surface_set_material(i, drawn[material.resource_name])
