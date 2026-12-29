extends Node3D
## The look of the great chest (frozen_chest.gd): a pale fire standing over it that sinks as its time runs out, rime
## climbing it and ice growing round it, and in the end the block of ice with what was inside. All of it is drawn from
## the run's clock and the object's state, the same for everyone.

const Chest := preload("frozen_chest.gd")
const View := preload("frozen_view.gd")
const RimeShader := preload("frozen_rime.gdshader")
const BeamShader := preload("frozen_beam.gdshader")

const WARM := Color(1.0, 0.62, 0.32)
const COLD := Color(0.45, 0.7, 1.0)
const BEAM_HIGH := 70.0
## How high the rime has to climb to cover the chest, metres.
const CHEST_HIGH := 2.7
const CRYSTALS := 16

var _state: Dictionary = {}
var _used := false
var _rime: ShaderMaterial
var _beam: MeshInstance3D
var _glow: ShaderMaterial
var _lamp: OmniLight3D
var _crystals: Array[MeshInstance3D] = []
var _sizes: PackedVector3Array = []
var _block: Node3D
var _was_frozen := false
var _seen := false


## MapObjectDef.update: the node gets its frost on the first call, the object's state on every one.
static func update(node: Node3D, object: Dictionary) -> void:
	var frost := node.get_node_or_null("Frost")
	if frost:
		frost.show_object(object)
		return
	frost = new()
	frost.name = "Frost"
	# Known before it enters the tree: one who joins late must not hear a chest freeze that froze long ago.
	frost.show_object(object)
	node.add_child(frost)


func show_object(object: Dictionary) -> void:
	_state = object.state
	_used = object.used
	_draw()


func _ready() -> void:
	var own := View.materials()
	_rime = ShaderMaterial.new()
	_rime.shader = RimeShader
	for path: String in ["Model", "Model/Lid"]:
		var mi := get_parent().get_node_or_null(path) as MeshInstance3D
		if mi:
			mi.material_overlay = _rime
	_glow = ShaderMaterial.new()
	_glow.shader = BeamShader
	var pillar := CylinderMesh.new()
	pillar.top_radius = 1.5
	pillar.bottom_radius = 0.75
	pillar.height = 1.0
	pillar.radial_segments = 24
	pillar.cap_top = false
	pillar.cap_bottom = false
	_beam = _mesh(pillar, _glow)
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0.0, 3.4, 0.0)
	_lamp.omni_range = 13.0
	add_child(_lamp)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var shape := View.splinter(12, 5)
	for k in CRYSTALS:
		var a := TAU * (k + rng.randf_range(-0.3, 0.3)) / CRYSTALS
		var crystal := _mesh(shape, own.ice)
		crystal.position = Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(2.3, 3.0)
		# Leaning in over the chest, as if to close on it.
		crystal.rotation = Vector3(-sin(a), 0.0, cos(a)) * rng.randf_range(0.12, 0.4)
		_crystals.append(crystal)
		_sizes.append(Vector3(rng.randf_range(0.28, 0.55), rng.randf_range(1.1, 2.9), rng.randf_range(0.0, 0.7)))
	_draw()


func _process(_delta: float) -> void:
	_draw()


func _draw() -> void:
	if _rime == null or not is_inside_tree():
		return
	var world := get_parent().get_parent() as World
	var time := world.run_time if world else 0.0
	var frozen := not _used and Chest.frozen(_state, time)
	var cold := 1.0 if frozen else clampf(1.0 - Chest.left(_state, time) / Chest.SPAN, 0.0, 1.0)
	_rime.set_shader_parameter("amount", 0.0 if _used else cold)
	_rime.set_shader_parameter("base_y", global_position.y)
	_rime.set_shader_parameter("high", CHEST_HIGH)
	for k in _crystals.size():
		var size := _sizes[k]
		# Each begins in its own time and has grown full when the chest is taken.
		var grown := 0.0 if _used else clampf((cold - size.z) / (1.0 - size.z), 0.0, 1.0)
		_crystals[k].visible = grown > 0.01
		_crystals[k].scale = Vector3(size.x, size.y, size.x) * (0.25 + 0.75 * grown)
	# The fire sinks and dims; in the last minute it gutters.
	var alive := 0.0 if _used or frozen else 1.0 - cold
	var seconds := Chest.left(_state, time)
	if alive > 0.0 and seconds < 60.0:
		alive *= 0.55 + 0.45 * absf(sin(time * 7.0) * sin(time * 2.3))
	_beam.visible = alive > 0.0
	var high := BEAM_HIGH * (0.25 + 0.75 * (1.0 - cold))
	_beam.scale = Vector3(1.0, high, 1.0)
	_beam.position.y = 2.2 + high * 0.5
	var tint := WARM.lerp(COLD, cold)
	_glow.set_shader_parameter("color", tint)
	_glow.set_shader_parameter("strength", 0.2 + 0.85 * alive)
	_lamp.light_color = COLD if frozen else tint
	_lamp.light_energy = 0.0 if _used else (0.5 if frozen else 0.3 + 2.4 * alive)
	if frozen and not _was_frozen:
		# One who comes and finds it frozen hears nothing: only those who see it happen.
		if _seen:
			Sfx.play_at("frost_chest_freeze", global_position)
		var voice := get_parent().get_node_or_null("Voice")
		if voice:
			voice.queue_free()
	_was_frozen = frozen
	_seen = world != null
	if frozen and _block == null:
		_block = _ice_block()
	if _block:
		_block.visible = frozen


## The block of ice over it, with what nobody will have turning slowly inside.
func _ice_block() -> Node3D:
	var block := Node3D.new()
	add_child(block)
	var own := View.materials()
	var prism := CylinderMesh.new()
	prism.radial_segments = 7
	prism.rings = 1
	prism.top_radius = 1.7
	prism.bottom_radius = 2.4
	prism.height = 4.4
	var ice := MeshInstance3D.new()
	ice.mesh = _flat(prism)
	ice.material_override = own.ice
	ice.position.y = 2.2
	block.add_child(ice)
	var def: ItemDef = Content.items.get(str(_state.get("item", "")))
	if def == null:
		return block
	var color := Content.rarity_color(def.rarity)
	var tex := HudStyle.icon(def.mod_id, def.id)
	if tex:
		var sign := Sprite3D.new()
		sign.texture = tex
		sign.modulate = Color.WHITE if HudStyle.is_picture(tex) else color
		sign.pixel_size = 1.1 / tex.get_width()
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.position.y = 3.2
		block.add_child(sign)
	var shine := OmniLight3D.new()
	shine.light_color = color
	shine.light_energy = 1.2
	shine.omni_range = 4.0
	shine.position = Vector3(0.0, 3.2, 0.0)
	block.add_child(shine)
	return block


## The mesh with a flat face to every side, as cut ice.
static func _flat(source: PrimitiveMesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	var arrays := source.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		st.set_color(Color.WHITE)
		st.add_vertex(points[i])
	st.generate_normals()
	return st.commit()


func _mesh(mesh: Mesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi
