class_name MapObjectView
## The node of a map object: its model in the definition's colours, its price above it, and how it opens.

const NEON_ENERGY := 1.8
const BURST_ENERGY := 5.0
const IRON := Color(0.035, 0.035, 0.05)
const SOIL := Color(0.18, 0.17, 0.15)
## Seconds: the shudder before it opens, the lid falling open, the light dying.
const WINDUP := 0.18
const SWING := 0.75
const FADE := 1.1
## A structure, or anything higher than this (metres), has its price at the height of the eyes, on the side of the viewer.
const TALL := 3.0
const PRICE_HEIGHT := 2.1
## The sign over a structure (the node "emblem" of its model): how it hovers, metres and radians a second.
const EMBLEM_SWAY := 0.12
const EMBLEM_PACE := 1.3
## The light that burns in a structure (MapObjectDef.lamp): how bright, at its flash too, and from how far it is lit, metres.
const LAMP_ENERGY := 0.4
const LAMP_FLASH := 2.5
const LAMP_FAR := 45.0

static var _soil_texture: ImageTexture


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
			var sign := Models.part(def.model, "emblem")
			_dress(model, mesh, def, neon, top)
			if not sign.is_empty():
				var emblem := Emblem.new()
				emblem.name = "Emblem"
				emblem.rest = sign.origin
				emblem.position = sign.origin
				model.add_child(emblem)
				_dress(emblem, sign.mesh, def, neon, top)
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
	root.add_child(_soil(def.scale))
	if def.lamp != Vector3.ZERO:
		root.add_child(_lamp(def))
	if def.cost > 0.0:
		var label := _price_label(top, def)
		label.name = "Cost"
		label.modulate = HudStyle.GOLD
		root.add_child(label)
	if def.health_cost > 0.0:
		var price := _price_label(top, def)
		price.name = "Price"
		price.modulate = Palette.DANGER
		price.text = Describe.t("OBJECT_HEALTH_PRICE") % roundi(def.health_cost * 100.0)
		root.add_child(price)
	return root


static func _lamp(def: MapObjectDef) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.position = def.lamp * def.scale
	lamp.light_color = _glow_color(def)
	lamp.light_energy = LAMP_ENERGY
	lamp.omni_range = def.lamp_reach
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = LAMP_FAR
	lamp.distance_fade_length = LAMP_FAR * 0.3
	return lamp


static func _price_label(top: float, def: MapObjectDef) -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.006
	label.font = HudStyle.display()
	label.font_size = 48
	label.outline_size = 7
	label.outline_modulate = Color(Ink.INK, 0.9)
	label.position.y = top + 0.5
	if top > TALL or def.upright:
		label.position.y = PRICE_HEIGHT
		label.set_meta("out", def.footprint() + 0.4)
	return label


## Prices on something tall go round it with the viewer: over it they would be out of sight for whoever stands there.
static func face_prices(node: Node3D, eye: Vector3) -> void:
	for path: String in ["Cost", "Price"]:
		var label := node.get_node_or_null(path) as Label3D
		if label and label.visible and label.has_meta("out"):
			var way := eye - node.global_position
			way.y = 0.0
			label.global_position = node.global_position + way.normalized() * float(label.get_meta("out")) \
				+ Vector3.UP * PRICE_HEIGHT


## An object that is still in use: its health price as it stands, and its light while it is awake.
static func show_state(node: Node3D, def: MapObjectDef, object: Dictionary) -> void:
	var price := node.get_node_or_null("Price") as Label3D
	if price:
		price.text = Describe.t("OBJECT_HEALTH_PRICE") % roundi(MapObjects.health_share(object) * 100.0)
	var awake: bool = object.get("state", {}).get("awake", false)
	var glow := Palette.glow(Palette.DANGER, BURST_ENERGY * 0.6) if awake else Palette.glow(_glow_color(def), NEON_ENERGY)
	for mi in _meshes(node):
		_set_neon(mi, glow)
	var lamp := node.get_node_or_null("Lamp") as OmniLight3D
	if lamp:
		lamp.light_color = Palette.DANGER if awake else _glow_color(def)


## A try: the stone shudders and sparks burst out.
static func pulse(node: Node3D, def: MapObjectDef) -> void:
	var model := node.get_node_or_null("Model") as Node3D
	if model == null or not node.is_inside_tree():
		return
	var full := Vector3.ONE * def.scale
	var shudder := model.create_tween()
	for k in 3:
		shudder.tween_property(model, "scale", full * Vector3(1.025, 0.965, 1.025), WINDUP / 6.0)
		shudder.tween_property(model, "scale", full, WINDUP / 6.0)
	shudder.tween_callback(func() -> void:
		Fx.treasure(node, _burst_at(node, Vector3(0.0, def.body_size.y * 0.7, 0.0)), _glow_color(def), EffectLoad.shine([node.global_position])))


## Used some time ago (a player who joins late): open, dark, no price; or gone.
static func set_used(node: Node3D, def: MapObjectDef) -> void:
	if def.remove_on_use:
		node.visible = false
		return
	for label: String in ["Cost", "Price"]:
		if node.has_node(label):
			node.get_node(label).visible = false
	for lit: String in ["Strip", "Lamp"]:
		if node.has_node(lit):
			node.get_node(lit).visible = false
	var dark := _spent(def)
	for mi in _meshes(node):
		_set_neon(mi, dark)
		_drain(mi, def)
	var emblem := node.get_node_or_null("Model/Emblem") as Node3D
	if emblem:
		emblem.visible = false
	var lid := node.get_node_or_null("Model/Lid") as Node3D
	if lid:
		lid.position += def.lid_move
		lid.quaternion = _turned(def, 1.0)


## Used right now: the stone shudders, the heavy lid falls open, light and sparks burst out, the light dies.
static func open(node: Node3D, def: MapObjectDef) -> void:
	var model := node.get_node_or_null("Model") as Node3D
	if def.remove_on_use or model == null or not node.is_inside_tree():
		set_used(node, def)
		return
	for label: String in ["Cost", "Price"]:
		if node.has_node(label):
			node.get_node(label).visible = false
	var color := _glow_color(def)
	# Its own copy of the glow: the shared one lights every other object too.
	var neon := Palette.glow(color, NEON_ENERGY).duplicate() as ShaderMaterial
	for mi in _meshes(node):
		_set_neon(mi, neon)
		_drain(mi, def, WINDUP + FADE)
	var full := Vector3.ONE * def.scale
	var shudder := model.create_tween()
	for k in 3:
		shudder.tween_property(model, "scale", full * Vector3(1.025, 0.965, 1.025), WINDUP / 6.0)
		shudder.tween_property(model, "scale", full, WINDUP / 6.0)
	var lid := model.get_node_or_null("Lid") as Node3D
	if lid:
		var from := lid.position
		var swing := lid.create_tween()
		swing.tween_interval(WINDUP)
		swing.tween_method(func(t: float) -> void:
			lid.quaternion = _turned(def, t)
			# A lid that comes off hops over the rim on its way.
			var hop := sin(clampf(t, 0.0, 1.0) * PI) * 0.12 if def.lid_move != Vector3.ZERO else 0.0
			lid.position = from + def.lid_move * t + Vector3(0.0, hop, 0.0),
			0.0, 1.0, SWING).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
	var emblem := model.get_node_or_null("Emblem") as Node3D
	if emblem:
		var gone := emblem.create_tween()
		gone.tween_interval(WINDUP)
		gone.tween_property(emblem, "scale", Vector3.ONE * 1.25, 0.15)
		gone.tween_property(emblem, "scale", Vector3.ONE * 0.01, FADE).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
		gone.tween_callback(emblem.hide)
	var lamp := node.get_node_or_null("Lamp") as OmniLight3D
	if lamp:
		var dying := lamp.create_tween()
		dying.tween_interval(WINDUP)
		dying.tween_property(lamp, "light_energy", LAMP_FLASH, 0.15)
		dying.tween_property(lamp, "light_energy", 0.0, FADE)
		dying.tween_callback(lamp.hide)
	var fade := node.create_tween()
	fade.tween_interval(WINDUP)
	fade.tween_callback(func() -> void:
		Fx.treasure(node, _burst_at(node, Vector3(0.0, 0.55 * def.scale, 0.0)), color, EffectLoad.shine([node.global_position])))
	fade.tween_method(func(e: float) -> void: neon.set_shader_parameter("emission_energy", e), NEON_ENERGY, BURST_ENERGY, 0.15)
	fade.tween_method(func(t: float) -> void:
		neon.set_shader_parameter("emission_energy", BURST_ENERGY * (1.0 - t))
		neon.set_shader_parameter("albedo", color.lerp(def.color.darkened(0.35), t)), 0.0, 1.0, FADE)
	fade.tween_callback(func() -> void:
		for mi in _meshes(node):
			_set_neon(mi, _spent(def)))


## Where the light bursts out: from the sign over it, where that is seen from afar too, or from where its light burns.
static func _burst_at(node: Node3D, otherwise: Vector3) -> Vector3:
	var emblem := node.get_node_or_null("Model/Emblem") as Node3D
	if emblem:
		return emblem.position * (node.get_node("Model") as Node3D).scale
	var lamp := node.get_node_or_null("Lamp") as Node3D
	return lamp.position if lamp else otherwise


static func update_cost(node: Node3D, cost: int, currency: CurrencyDef = null) -> void:
	var label := node.get_node_or_null("Cost") as Label3D
	if label and label.visible:
		label.text = str(cost) if currency else "$%d" % cost
		if currency:
			label.modulate = currency.color


## The trodden, damp earth it has stood on for ages: a decal on the terrain alone.
## The patch of bare earth round an object, painted once: MatchPrep has the pixels made on a worker thread while the
## first level loads and hands them in.
static func soil_texture(image: Image = null) -> ImageTexture:
	if _soil_texture == null:
		_soil_texture = ImageTexture.create_from_image(image if image else soil_image())
	return _soil_texture


## Arithmetic alone: on any thread.
static func soil_image() -> Image:
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	for j in 128:
		for i in 128:
			var p := Vector2(i - 63.5, j - 63.5) / 63.5
			var ragged := LevelNoise.value(i * 0.07, j * 0.07, 91) * 0.6 + LevelNoise.value(i * 0.21, j * 0.21, 92) * 0.4
			img.set_pixel(i, j, Color(SOIL, 1.0 - LevelNoise.smooth(0.42, 0.72, p.length() + (ragged - 0.5) * 0.5)))
	img.generate_mipmaps()
	return img


static func _soil(size: float) -> Decal:
	var decal := Decal.new()
	decal.name = "Soil"
	decal.texture_albedo = soil_texture()
	decal.albedo_mix = 0.7
	decal.size = Vector3(2.9, 1.2, 2.6) * size
	decal.cull_mask = TerrainView.DECAL_LAYER
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 45.0
	decal.distance_fade_length = 15.0
	return decal


static func _glow_color(def: MapObjectDef) -> Color:
	return Content.rarity_color(def.rarity) if def.rarity != "" else def.glow


## What glowed, once it is used: the lining, a deep tone of the body.
static func _spent(def: MapObjectDef) -> Material:
	return Palette.vessel(def.color.darkened(0.35), 1.0, 0.0)


static func _turned(def: MapObjectDef, t: float) -> Quaternion:
	return Quaternion.from_euler(def.lid_turn * (PI / 180.0) * t)


## The mesh and, by the names of its surfaces, the stone of the definition. No ink outline: it belongs to the world, not
## to those who walk in it.
static func _dress(mi: MeshInstance3D, mesh: Mesh, def: MapObjectDef, neon: Material, height: float) -> void:
	mi.mesh = mesh
	# The lid is up in the air once open, the sign always: nothing grows on them.
	var moss := 0.0 if mi.name in ["Lid", "Emblem"] else 1.0
	for i in mi.mesh.get_surface_count():
		match _surface(mi, i):
			"body":
				mi.set_surface_override_material(i, Palette.vessel(def.color, height, moss))
			"plate":
				mi.set_surface_override_material(i, Palette.vessel(def.trim, height, moss))
			"iron":
				mi.set_surface_override_material(i, Palette.vessel(IRON, height, 0.0))
			"neon":
				mi.set_surface_override_material(i, neon)
			"weeds":
				mi.set_surface_override_material(i, Palette.weeds())
			var other when def.paints.has(other):
				var paint: Color = def.paints[other]
				mi.set_surface_override_material(i, Palette.still(paint) if paint.a < 1.0 else Palette.vessel(paint, height, moss))


static func _surface(mi: MeshInstance3D, i: int) -> String:
	var m := mi.mesh.surface_get_material(i)
	return m.resource_name if m else ""


static func _set_neon(mi: MeshInstance3D, material: Material) -> void:
	for i in mi.mesh.get_surface_count():
		if _surface(mi, i) == "neon":
			mi.set_surface_override_material(i, material)


## The water that stands in it (a paint with an alpha below 1) runs out: at once, or in so many seconds.
static func _drain(mi: MeshInstance3D, def: MapObjectDef, seconds := 0.0) -> void:
	for i in mi.mesh.get_surface_count():
		var paint: Color = def.paints.get(_surface(mi, i), Color.WHITE)
		if paint.a == 1.0:
			continue
		var none := Color(paint, 0.0)
		if seconds == 0.0:
			mi.set_surface_override_material(i, Palette.still(none))
			continue
		var left := Palette.still(paint).duplicate() as ShaderMaterial
		mi.set_surface_override_material(i, left)
		mi.create_tween().tween_property(left, "shader_parameter/albedo", none, seconds)


static func _meshes(node: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for path: String in ["Model", "Model/Lid", "Model/Emblem"]:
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


## The sign over a structure: hovers, and is always turned to the camera, so that its shape is read from any side.
class Emblem extends MeshInstance3D:
	var rest := Vector3.ZERO
	var _time := 0.0

	func _process(delta: float) -> void:
		_time += delta
		position.y = rest.y + sin(_time * EMBLEM_PACE) * EMBLEM_SWAY
		var camera := get_viewport().get_camera_3d()
		if camera:
			var way := camera.global_position - global_position
			if Vector2(way.x, way.z).length_squared() > 0.01:
				global_rotation = Vector3(0.0, atan2(way.x, way.z), 0.0)
