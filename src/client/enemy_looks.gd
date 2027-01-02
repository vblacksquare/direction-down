class_name EnemyLooks
extends Node3D
## Client: the glow and the hung models of looks on the enemies of EnemyView's MultiMeshes. The tint and the size go
## with the instances themselves; a glow is one more MultiMesh per type and colour, drawn over the bodies.

## Models are hung on the enemies this near the camera, this many at most.
const RANGE := 45.0
const MAX_HUNG := 64

## "type|colour" -> [MultiMeshInstance3D, instances this frame].
var _layers: Dictionary = {}
## Enemy slot -> [generation, look key, holder, frame].
var _hung: Dictionary = {}
var _frame := 0


func begin() -> void:
	_frame += 1
	for entry: Array in _layers.values():
		entry[1] = 0


func end() -> void:
	for entry: Array in _layers.values():
		(entry[0] as MultiMeshInstance3D).multimesh.visible_instance_count = entry[1]
	for slot: int in _hung.keys():
		if _hung[slot][3] != _frame:
			(_hung[slot][2] as Node).queue_free()
			_hung.erase(slot)


func clear() -> void:
	for entry: Array in _layers.values():
		(entry[0] as Node).queue_free()
	for entry: Array in _hung.values():
		(entry[2] as Node).queue_free()
	_layers.clear()
	_hung.clear()


## The glow of one body of `source`'s type: `at` and `data` are those of its instance.
func glow(type: int, look: LookView.Merged, source: MultiMeshInstance3D, at: Transform3D, data: Color) -> void:
	if look.glow.a <= 0.0:
		return
	var key := "%d|%s" % [type, look.glow]
	var entry: Variant = _layers.get(key)
	if entry == null:
		entry = [_layer(source, look.glow), 0]
		_layers[key] = entry
	var mm := (entry[0] as MultiMeshInstance3D).multimesh
	var n: int = entry[1]
	if n >= mm.instance_count:
		mm.instance_count *= 2
	mm.set_instance_transform(n, at)
	mm.set_instance_custom_data(n, data)
	entry[1] = n + 1


## The models of one body, `size` times as big as its type, standing at `at` (feet and facing, unscaled).
func hang(world: Node, slot: int, gen: int, look: LookView.Merged, at: Transform3D, size: float, def: EnemyDef) -> void:
	var entry: Variant = _hung.get(slot)
	if look.hung.is_empty():
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera and camera.global_position.distance_squared_to(at.origin) > RANGE * RANGE:
		return
	if entry != null and (entry[0] != gen or entry[1] != look.key):
		(entry[2] as Node).queue_free()
		_hung.erase(slot)
		entry = null
	if entry == null:
		if _hung.size() >= MAX_HUNG:
			return
		var holder := Node3D.new()
		add_child(holder)
		for one: LookDef in look.hung:
			var node := LookView.hang(one, world, {"slot": slot, "enemy": def.id})
			if node:
				node.position = LookView.point_offset(one.point, def.height)
				holder.add_child(node)
		entry = [gen, look.key, holder, _frame]
		_hung[slot] = entry
	entry[3] = _frame
	(entry[2] as Node3D).transform = Transform3D(at.basis.scaled(Vector3.ONE * size), at.origin)


func _layer(source: MultiMeshInstance3D, color: Color) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = source.multimesh.mesh
	mm.instance_count = 16
	mm.visible_instance_count = 0
	var mat := ShaderMaterial.new()
	mat.shader = LookView.GLOW
	mat.set_shader_parameter("glow_color", color)
	var ink := source.get_meta("ink") as ShaderMaterial
	if ink and ink.get_shader_parameter("vat_texture") != null:
		mat.set_shader_parameter("use_vat", true)
		for name: String in ["vat_texture", "vat_ids_per_row", "vat_rows_per_frame", "vat_grounded"]:
			mat.set_shader_parameter(name, ink.get_shader_parameter(name))
	var out := MultiMeshInstance3D.new()
	out.multimesh = mm
	out.material_override = mat
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(out)
	return out
