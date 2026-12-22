class_name MapObjectView
## The node of a map object: its model in the definition's colours, and its price above it.


static func make(def: MapObjectDef) -> Node3D:
	var root := Node3D.new()
	var glow_color := Content.rarity_color(def.rarity) if def.rarity != "" else def.glow
	var neon := Palette.glow(glow_color, 3.0)
	var body := Palette.solid(def.color)
	var top := 1.0
	if def.look.is_valid():
		var own: Node3D = def.look.call(def)
		if own:
			own.name = "Look"
			root.add_child(own)
	else:
		var model := Models.instance(def.model, body, neon) if def.model != "" else null
		if model:
			model.name = "Model"
			model.scale = Vector3.ONE * def.scale
			root.add_child(model)
			top = model.mesh.get_aabb().end.y * def.scale
		else:
			var box := _box(Vector3(1.2, 0.7, 0.8) * def.scale, body)
			box.position.y = 0.35 * def.scale
			root.add_child(box)
			var strip := _box(Vector3(1.24 * def.scale, 0.08, 0.84 * def.scale), neon)
			strip.position.y = 0.52 * def.scale
			strip.name = "Strip"
			root.add_child(strip)
			top = 0.7 * def.scale
	if def.cost > 0.0:
		var label := Label3D.new()
		label.name = "Cost"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.006
		label.font = HudStyle.display()
		label.font_size = 48
		label.outline_size = 7
		label.outline_modulate = Color(Ink.INK, 0.9)
		label.modulate = HudStyle.GOLD
		label.position.y = top + 0.5
		root.add_child(label)
	root.set_meta("neon", neon)
	root.set_meta("body", body)
	return root


## Gone, or gone dark: the glowing parts take the body colour and the price goes.
static func set_used(node: Node3D, def: MapObjectDef) -> void:
	if def.remove_on_use:
		node.visible = false
		return
	var model := node.get_node_or_null("Model") as MeshInstance3D
	if model:
		Models.set_materials(model, node.get_meta("body"), Palette.solid(def.color.lightened(0.15)))
	elif node.has_node("Strip"):
		node.get_node("Strip").visible = false
	if node.has_node("Cost"):
		node.get_node("Cost").visible = false


static func update_cost(node: Node3D, cost: int) -> void:
	var label := node.get_node_or_null("Cost") as Label3D
	if label and label.visible:
		label.text = "$%d" % cost


static func _box(size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	return mi
