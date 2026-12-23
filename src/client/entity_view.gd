class_name EntityView
## Client: how an entity (Entities) looks: EntityDef.view, else its model, else a plain cylinder. The hook "entity.view"
## {world, entity, node, cancel} may dress the node itself and cancel.


static func make(world: World, def: EntityDef, entity: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.name = "Entity%d" % entity.id
	node.position = entity.position
	node.rotation.y = entity.yaw
	var ctx := {"world": world, "entity": entity, "node": node, "cancel": false}
	if Hooks.has_handlers("entity.view") and Hooks.emit("entity.view", ctx).cancel:
		return node
	var look: Node3D = null
	if def.view.is_valid():
		look = def.view.call(def, entity) as Node3D
	elif def.model != "":
		var scene: PackedScene = ModFiles.scene(def.model)
		if scene:
			look = scene.instantiate() as Node3D
			look.scale = Vector3.ONE * def.scale
	if look == null:
		look = _plain(def)
	node.add_child(look)
	return node


static func _plain(def: EntityDef) -> Node3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = def.radius
	mesh.bottom_radius = def.radius
	mesh.height = def.height
	mesh.radial_segments = 16
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.y = def.height * 0.5
	mi.material_override = Palette.solid(def.color)
	return mi
