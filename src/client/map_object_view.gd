class_name MapObjectView
## The node of a map object: its model in the definition's colours, its price above it, and how it opens.

const NEON_ENERGY := 3.0
const IRON := Color(0.035, 0.035, 0.05)
## Seconds: the crouch before it opens, the lid swinging, the light dying.
const WINDUP := 0.1
const SWING := 0.45
const FADE := 1.1


static func make(def: MapObjectDef) -> Node3D:
	var root := Node3D.new()
	var neon := Palette.glow(_glow_color(def), NEON_ENERGY)
	var top := 1.0
	if def.look.is_valid():
		var own: Node3D = def.look.call(def)
		if own:
			own.name = "Look"
			root.add_child(own)
	else:
		var mesh := Models.mesh(def.model) if def.model != "" else null
		if mesh:
			var model := MeshInstance3D.new()
			model.name = "Model"
			model.scale = Vector3.ONE * def.scale
			root.add_child(model)
			top = mesh.get_aabb().end.y
			var lid := Models.part(def.model, "lid")
			if not lid.is_empty():
				top = maxf(top, lid.origin.y + (lid.mesh as Mesh).get_aabb().end.y)
			_dress(model, mesh, def, neon, top)
			if not lid.is_empty():
				var mi := MeshInstance3D.new()
				mi.name = "Lid"
				mi.position = lid.origin
				model.add_child(mi)
				_dress(mi, lid.mesh, def, neon, top)
			top *= def.scale
		else:
			var body := Palette.solid(def.color)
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
	return root


## Used some time ago (a player who joins late): open, dark, no price; or gone.
static func set_used(node: Node3D, def: MapObjectDef) -> void:
	if def.remove_on_use:
		node.visible = false
		return
	if node.has_node("Cost"):
		node.get_node("Cost").visible = false
	if node.has_node("Strip"):
		node.get_node("Strip").visible = false
	var dark := _spent(def)
	for mi in _meshes(node):
		_set_neon(mi, dark)
	var lid := node.get_node_or_null("Model/Lid") as Node3D
	if lid:
		lid.position += def.lid_move
		lid.quaternion = _turned(def, 1.0)


## Used right now: it crouches, the lid flies open, light and sparks (or coins) burst out, the light dies.
static func open(node: Node3D, def: MapObjectDef) -> void:
	var model := node.get_node_or_null("Model") as Node3D
	if def.remove_on_use or model == null or not node.is_inside_tree():
		set_used(node, def)
		return
	if node.has_node("Cost"):
		node.get_node("Cost").visible = false
	var color := _glow_color(def)
	# Its own copy of the glow: the shared one lights every other object too.
	var neon := Palette.glow(color, NEON_ENERGY).duplicate() as ShaderMaterial
	for mi in _meshes(node):
		_set_neon(mi, neon)
	var full := Vector3.ONE * def.scale
	var squash := model.create_tween()
	squash.tween_property(model, "scale", full * Vector3(1.1, 0.8, 1.1), WINDUP).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	squash.tween_property(model, "scale", full * Vector3(0.92, 1.16, 0.92), 0.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	squash.tween_property(model, "scale", full, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
	var lid := model.get_node_or_null("Lid") as Node3D
	if lid:
		var from := lid.position
		var swing := lid.create_tween()
		swing.tween_interval(WINDUP)
		swing.tween_method(func(t: float) -> void:
			lid.quaternion = _turned(def, t)
			# A lid that comes off hops over the rim on its way.
			var hop := sin(clampf(t, 0.0, 1.0) * PI) * 0.45 if def.lid_move != Vector3.ZERO else 0.0
			lid.position = from + def.lid_move * t + Vector3(0.0, hop, 0.0),
			0.0, 1.0, SWING).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var fade := node.create_tween()
	fade.tween_interval(WINDUP)
	fade.tween_callback(func() -> void:
		Fx.treasure(node, Vector3(0.0, 0.55 * def.scale, 0.0), color, def.gold > 0.0, EffectLoad.shine([node.global_position])))
	fade.tween_method(func(e: float) -> void: neon.set_shader_parameter("emission_energy", e), NEON_ENERGY, 7.0, 0.12)
	fade.tween_method(func(t: float) -> void:
		neon.set_shader_parameter("emission_energy", 7.0 * (1.0 - t))
		neon.set_shader_parameter("albedo", color.lerp(def.color.darkened(0.6), t)), 0.0, 1.0, FADE)
	fade.tween_callback(func() -> void:
		for mi in _meshes(node):
			_set_neon(mi, _spent(def)))


static func update_cost(node: Node3D, cost: int) -> void:
	var label := node.get_node_or_null("Cost") as Label3D
	if label and label.visible:
		label.text = "$%d" % cost


static func _glow_color(def: MapObjectDef) -> Color:
	return Content.rarity_color(def.rarity) if def.rarity != "" else def.glow


## What glowed, once it is used: the lining, a deep tone of the body.
static func _spent(def: MapObjectDef) -> Material:
	return Palette.lacquer(def.color.darkened(0.6), 1.0)


static func _turned(def: MapObjectDef, t: float) -> Quaternion:
	return Quaternion.from_euler(def.lid_turn * (PI / 180.0) * t)


## The mesh with an ink outline and, by the names of its surfaces, the paint of the definition.
static func _dress(mi: MeshInstance3D, mesh: Mesh, def: MapObjectDef, neon: Material, height: float) -> void:
	mi.mesh = Models.with_outline_normals(mesh)
	mi.material_overlay = Palette.outline(true)
	for i in mi.mesh.get_surface_count():
		match _surface(mi, i):
			"body":
				mi.set_surface_override_material(i, Palette.lacquer(def.color, height))
			"plate":
				mi.set_surface_override_material(i, Palette.lacquer(def.trim, height, 1.0))
			"iron":
				mi.set_surface_override_material(i, Palette.lacquer(IRON, height, 0.5))
			"neon":
				mi.set_surface_override_material(i, neon)


static func _surface(mi: MeshInstance3D, i: int) -> String:
	var m := mi.mesh.surface_get_material(i)
	return m.resource_name if m else ""


static func _set_neon(mi: MeshInstance3D, material: Material) -> void:
	for i in mi.mesh.get_surface_count():
		if _surface(mi, i) == "neon":
			mi.set_surface_override_material(i, material)


static func _meshes(node: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for path: String in ["Model", "Model/Lid"]:
		var mi := node.get_node_or_null(path) as MeshInstance3D
		if mi:
			out.append(mi)
	return out


static func _box(size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	return mi
