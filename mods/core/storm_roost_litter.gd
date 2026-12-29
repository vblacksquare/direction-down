extends RefCounted
## Client: draws the Storm Roost's paving, the sheets of sticks, feathers and bones the plan marks "litter" in the
## layout. They have no boxes and are not pieces to the level: each is laid over the relief by its own shader.

const Shade := preload("storm_roost_litter.gdshader")
const DIR := "res://mods/core/level/storm_roost/"


static func build(layout: LevelGenerator.Layout) -> Node3D:
	var root := Node3D.new()
	root.name = "Litter"
	var side := layout.samples()
	var ground := ImageTexture.create_from_image(
		Image.create_from_data(side, side, false, Image.FORMAT_RF, layout.terrain.to_byte_array()))
	var scenes := {}
	var looks := {}
	for placement: Dictionary in layout.placements:
		if placement.kind != "litter":
			continue
		if not scenes.has(placement.id):
			scenes[placement.id] = ModFiles.scene(DIR + str(placement.id) + ".glb")
		if scenes[placement.id] == null:
			continue
		var node := (scenes[placement.id] as PackedScene).instantiate() as Node3D
		node.position = Vector3(placement.center.x, 0.02, placement.center.z)
		node.rotation.y = int(placement.rot) * LevelPieceDef.QUARTER
		for found: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mesh := found as MeshInstance3D
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# The shader moves it far up or down from where its box says it is.
			mesh.extra_cull_margin = 40.0
			for i in mesh.mesh.get_surface_count():
				var own := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				var colour := own.albedo_color if own else Color.WHITE
				if not looks.has(colour):
					var look := ShaderMaterial.new()
					look.shader = Shade
					look.set_shader_parameter("ground", ground)
					look.set_shader_parameter("outer_half", layout.outer_half())
					look.set_shader_parameter("colour", colour)
					looks[colour] = look
				mesh.set_surface_override_material(i, looks[colour])
		root.add_child(node)
	return root
