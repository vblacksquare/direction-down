class_name PickupView
extends Node3D
## An item lying in the world: its picture cut out of a thick plate (or a shard, without one), slowly turning in a
## glow of its rarity's colour, with its name once the local player comes near. One thrown out of a container
## flies to its spot first (fly).

const NAME_DISTANCE := 7.0
const HEIGHT := 0.75
const BOB := 0.07
const BOB_SPEED := 1.6
## Radians per second.
const TURN := 0.9
## The plate: its side, its thickness and the layers it is made of.
const SIDE := 0.72
const THICKNESS := 0.07
const LAYERS := 9
## Top of the arc over the straight line, and where in the container it starts (metres).
const ARC := 1.5
const START_HEIGHT := 0.5

const GLOW := preload("res://src/client/pickup_glow.gdshader")

static var _plate: ArrayMesh
static var _glows: Dictionary = {}

var _world: World
var _body: Node3D
## A mod shows nothing of it ("pickup.show").
var _cancelled := false
## Settings.pickup_outline: a bright ring round the item, or null.
var _ring: MeshInstance3D
static var _ring_mesh: ArrayMesh
var _label: Label3D
var _time := 0.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
## Seconds since the container was used; negative: it lies on its spot.
var _flight := -1.0


func setup(world: World, def: ItemDef) -> void:
	_world = world
	var color := Content.rarity_color(def.rarity)
	var name := _name_of(def)
	var written := name
	var shown := {"world": world, "item": def.id, "node": self, "color": color, "name": name, "body": true,
		"glow": true, "light": true, "particles": true, "cancel": false}
	if Hooks.has_handlers("pickup.show") and not has_meta("warmup"):
		Hooks.emit("pickup.show", shown)
		color = shown.color
		name = str(shown.name)
		if shown.cancel:
			_cancelled = true
			name = ""
			for part: String in ["body", "glow", "light", "particles"]:
				shown[part] = false
	if not shown.body:
		_body = Node3D.new()
	elif def.view.is_valid():
		_body = ViewNodes.make(def.view, world, {"kind": "pickup", "def_id": def.id, "rarity": def.rarity,
			"color": color, "height": 0.6})
	if _body == null:
		var made := _make_body(def, color)
		made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body = made
	_body.position.y = HEIGHT
	add_child(_body)
	if shown.glow:
		_add_glow(color, false, Vector2(1.9, 1.9), 0.55, HEIGHT)
		_add_glow(color, true, Vector2(0.5, 2.6), 0.15, 1.3)
	if shown.light:
		_add_lamp(color)
	if shown.particles:
		_add_motes(color)
	_label = make_label(name, color)
	_label.position.y = HEIGHT + 0.65
	_label.visible = false
	add_child(_label)
	# A name a mod wrote instead stays; the game's own follows the language.
	Relang.watch(self, func() -> void:
		if _label.text == written:
			written = _name_of(def)
			_label.text = written)


static func _name_of(def: ItemDef) -> String:
	var out := Describe.label(def.name_key, def.id)
	if Access.marks():
		out += "\n" + Content.rarity_name(def.rarity).to_lower()
	return out


## It flies out of the container standing at `from` to where the node stands now.
func fly(from: Vector3) -> void:
	_from = from + Vector3(0.0, START_HEIGHT, 0.0)
	_to = position
	_flight = 0.0
	visible = false
	position = _from


func _process(delta: float) -> void:
	_time += delta
	if _flight < 0.0:
		scale = Vector3.ONE * Dials.of("pickup_size")
	if not _cancelled and bool(Settings.values.pickup_outline) != (_ring != null):
		_mark_out(_ring == null)
	_body.rotation.y = _time * TURN
	_body.position.y = HEIGHT + sin(_time * BOB_SPEED) * BOB
	if _flight >= 0.0:
		_fly_on(delta)
	var p := _world.local_player
	_label.visible = _flight < 0.0 and p != null and p.position.distance_to(position) < NAME_DISTANCE


func _fly_on(delta: float) -> void:
	_flight += delta
	var t := (_flight - Pickups.LAUNCH_DELAY) / Pickups.FLIGHT
	if t < 0.0:
		return
	visible = true
	if t < 1.0:
		position = _from.lerp(_to, t) + Vector3(0.0, ARC * 4.0 * t * (1.0 - t), 0.0)
		scale = Vector3.ONE * lerpf(0.3, 1.0, minf(t * 2.5, 1.0)) * Dials.of("pickup_size")
		return
	_flight = -1.0
	position = _to
	scale = Vector3.ONE
	Sfx.play_at("item_drop", _to)


static func make_label(text: String, color: Color) -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = text
	label.pixel_size = 0.005
	label.font = HudStyle.display()
	label.font_size = 44
	label.outline_size = 7
	label.outline_modulate = Color(Ink.INK, 0.9)
	label.modulate = color
	return label


func _mark_out(on: bool) -> void:
	if not on:
		_ring.queue_free()
		_ring = null
		return
	_ring = MeshInstance3D.new()
	_ring.mesh = _outline_ring()
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position.y = HEIGHT
	add_child(_ring)


## A white ring between two of ink, facing the camera: it reads over dark and bright ground alike.
static func _outline_ring() -> ArrayMesh:
	if _ring_mesh:
		return _ring_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band: Array in [[0.40, 0.44, Ink.INK], [0.44, 0.49, Color.WHITE], [0.49, 0.53, Ink.INK]]:
		for i in 32:
			var a := Vector2.from_angle(TAU * i / 32.0)
			var b := Vector2.from_angle(TAU * (i + 1) / 32.0)
			for c: Vector2 in [a * band[0], a * band[1], b * band[1], a * band[0], b * band[1], b * band[0]]:
				st.set_color(band[2])
				st.add_vertex(Vector3(c.x, c.y, 0.0))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	_ring_mesh = st.commit()
	return _ring_mesh


static func _make_body(def: ItemDef, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tex := HudStyle.icon(def.mod_id, def.id)
	if tex == null:
		var shard := SphereMesh.new()
		shard.radius = 0.24
		shard.height = 0.62
		shard.radial_segments = 4
		shard.rings = 1
		mi.mesh = shard
		mi.material_override = Palette.glow(color, 2.0)
		return mi
	mi.mesh = _plate_mesh()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	# A picture keeps its own colours, a white sign takes the rarity's.
	m.albedo_color = Color.WHITE if HudStyle.is_picture(tex) else color
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	return mi


## Layers of the picture one behind another, which read as one thick piece; those inside are dark, like its rim.
static func _plate_mesh() -> ArrayMesh:
	if _plate:
		return _plate
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := SIDE * 0.5
	for i in LAYERS:
		var z := (float(i) / (LAYERS - 1) - 0.5) * THICKNESS
		var tone := 1.0 if i == 0 or i == LAYERS - 1 else 0.35
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_color(Color(tone, tone, tone))
			st.set_normal(Vector3.BACK)
			st.set_uv(c)
			st.add_vertex(Vector3(lerpf(-h, h, c.x), lerpf(h, -h, c.y), z))
	_plate = st.commit()
	return _plate


func _add_glow(color: Color, beam: bool, size: Vector2, strength: float, height: float) -> void:
	var key := "%s%s" % [color.to_html(), beam]
	if not _glows.has(key):
		var m := ShaderMaterial.new()
		m.shader = GLOW
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("beam", beam)
		m.set_shader_parameter("size", size)
		m.set_shader_parameter("strength", strength)
		_glows[key] = m
	var mi := MeshInstance3D.new()
	mi.mesh = QuadMesh.new()
	mi.material_override = _glows[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader turns the quad to the camera, past the bounds of its mesh.
	mi.extra_cull_margin = size.y
	mi.position.y = height
	add_child(mi)


## Colours the ground round it.
func _add_lamp(color: Color) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = 0.5
	lamp.omni_range = 2.6
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 25.0
	lamp.distance_fade_length = 10.0
	lamp.position.y = HEIGHT
	add_child(lamp)


## A few sparks drifting up.
func _add_motes(color: Color) -> void:
	var p := CPUParticles3D.new()
	p.amount = Graphics.particles(6)
	p.lifetime = 2.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35
	var mote := BoxMesh.new()
	mote.size = Vector3.ONE * 0.022
	p.mesh = mote
	p.material_override = Palette.glow(color, 1.6)
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.45
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.25, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position.y = 0.4
	add_child(p)
