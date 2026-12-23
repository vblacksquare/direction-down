class_name EnemyHordeView
extends Node3D
## Draws the enemies of a horde that have nothing going on (EnemyView): the graphics card moves each from where it was
## to where it was last heard of and plays its stride (crowd vertex code in vat.gdshaderinc), so that one costs script
## time only when a snapshot tells of it. One MultiMesh per type and square of ground, which the engine culls whole. An
## instance holds where it goes to and its slot; the rest of its motion is in a texture, by slot:
## (way back to where it comes from, turn back), (when it set out, for how long, clip * 8 + rate, phase).

## Metres a side of a square of ground with its own MultiMeshes.
const CHUNK := 32.0
## A body may be drawn this far out of its square: the way back to where it comes from (one carried on goes far).
const MARGIN := 18.0
const SLOTS_A_ROW := 256
const FLOATS := 8  # a slot: two texels
const FIRST_INSTANCES := 64


class Chunk:
	var node: MultiMeshInstance3D
	var type := 0
	var key := 0
	var slots := PackedInt32Array()  # by instance


class Kind:
	var mesh: ArrayMesh
	var ink: ShaderMaterial  # the outline, null for none
	var materials: Array[ShaderMaterial] = []
	var base: ShaderMaterial  # the outline of the type's own layer
	var chunks := 0


var _data := PackedFloat32Array()
var _image: Image
var _texture: ImageTexture
var _rows := 0
var _dirty := false
var _kinds: Dictionary = {}  # type -> Kind
var _chunks: Dictionary = {}  # type and square -> Chunk
var _spare: Dictionary = {}  # type -> Array[Chunk] emptied, to be taken again
var _chunk_of: Dictionary = {}  # slot -> Chunk
var _index: Dictionary = {}  # slot -> instance index
var _placed: Dictionary = {}  # slot -> Transform3D
var _colors: Dictionary = {}  # slot -> Color
## Seconds of Time.get_ticks_msec() / 1000 that the shader's clock counts from, so that a float keeps its precision.
var base := 0.0
var _outlined := true


func _init() -> void:
	base = Time.get_ticks_msec() / 1000.0
	_grow(4)


## Whether enemies of this type can be drawn here: its own layer is given to dress one like it.
func ready_type(type: int, layer: MultiMeshInstance3D, anim: EnemyAnim) -> void:
	if _kinds.has(type):
		return
	var kind := Kind.new()
	kind.mesh = layer.multimesh.mesh.duplicate() as ArrayMesh
	for i in kind.mesh.get_surface_count():
		var own := kind.mesh.surface_get_material(i) as ShaderMaterial
		if own:
			var mat := own.duplicate() as ShaderMaterial
			_dress(mat, anim)
			kind.mesh.surface_set_material(i, mat)
			kind.materials.append(mat)
	kind.base = layer.get_meta("ink") as ShaderMaterial
	if kind.base:
		kind.ink = kind.base.duplicate() as ShaderMaterial
		_dress(kind.ink, anim)
		kind.materials.append(kind.ink)
	_kinds[type] = kind


func _dress(mat: ShaderMaterial, anim: EnemyAnim) -> void:
	var run := anim.clip("run")
	var clips := PackedVector3Array()
	for clip: EnemyAnim.Clip in [anim.idle, anim.move, run if run else anim.move]:
		clips.append(Vector3(clip.start, clip.frames, clip.fps))
	mat.set_shader_parameter("horde", true)
	mat.set_shader_parameter("horde_clips", clips)
	mat.set_shader_parameter("horde_data", _texture)
	mat.set_shader_parameter("horde_overshoot", Vector3(EnemyView.SPARSE_STEP, EnemyView.MAX_OVERSHOOT,
		EnemyView.SPARSE_OVERSHOOT))


## The outlines as the graphics settings have them now (the types' own layers have been set up).
func apply_graphics(outlined: bool) -> void:
	_outlined = outlined
	for type: int in _kinds:
		var kind: Kind = _kinds[type]
		if kind.ink:
			for field: String in ["color", "width", "far_width"]:
				kind.ink.set_shader_parameter(field, kind.base.get_shader_parameter(field))
	for chunk: Chunk in _chunks.values():
		chunk.node.material_overlay = (_kinds[chunk.type] as Kind).ink if outlined else null


func has(slot: int) -> bool:
	return _chunk_of.has(slot)


func size() -> int:
	return _chunk_of.size()


## Its instance data: [clip, rate, phase], to go on from on the CPU.
func stride_of(slot: int) -> Array:
	var k := slot * FLOATS
	var clip := int(_data[k + 6] / 8.0)
	return [clip, _data[k + 6] - clip * 8.0, _data[k + 7]]


## Enemy `slot` of `type` goes to `placed` (basis and origin of its instance), coming from `back` metres off it and
## `turn` radians round, since `since` (seconds of the shader's clock) over `spread` seconds; it plays clip `clip`
## (0 idle, 1 walk, 2 run) `rate` times as fast, `phase` seconds into it at the clock's zero.
func put(slot: int, type: int, placed: Transform3D, color: Color, back: Vector3, turn: float, since: float,
		spread: float, clip: int, rate: float, phase: float) -> void:
	var row := slot / SLOTS_A_ROW
	if row >= _rows:
		_grow(row + 1)
	var k := slot * FLOATS
	_data[k] = back.x
	_data[k + 1] = back.y
	_data[k + 2] = back.z
	_data[k + 3] = turn
	_data[k + 4] = since
	_data[k + 5] = spread
	_data[k + 6] = clip * 8.0 + clampf(rate, 0.0, 7.9)
	_data[k + 7] = phase
	_dirty = true
	var chunk: Chunk = _chunk_of.get(slot)
	var x := floori(placed.origin.x / CHUNK)
	var z := floori(placed.origin.z / CHUNK)
	var key := type * 0x100000 + (x + 512) * 1024 + z + 512
	if chunk and chunk.key != key:
		_take_out(slot, chunk)
		chunk = null
	_placed[slot] = placed
	_colors[slot] = color
	if chunk:
		var n: int = _index[slot]
		chunk.node.multimesh.set_instance_transform(n, placed)
		chunk.node.multimesh.set_instance_color(n, color)
		return
	chunk = _chunks.get(key)
	if chunk == null:
		chunk = _chunk(type, key, x, z)
	var mm := chunk.node.multimesh
	var n := chunk.slots.size()
	chunk.slots.append(slot)
	_chunk_of[slot] = chunk
	_index[slot] = n
	if n >= mm.instance_count:
		# A new count empties the buffer: everyone in the square is written again.
		mm.instance_count *= 2
		for i in chunk.slots.size():
			_write(mm, i, chunk.slots[i])
	else:
		_write(mm, n, slot)
	mm.visible_instance_count = chunk.slots.size()


func _write(mm: MultiMesh, n: int, slot: int) -> void:
	mm.set_instance_transform(n, _placed[slot])
	mm.set_instance_color(n, _colors[slot])
	mm.set_instance_custom_data(n, Color(slot, 0.0, 0.0, 0.0))


func remove(slot: int) -> void:
	var chunk: Chunk = _chunk_of.get(slot)
	if chunk:
		_take_out(slot, chunk)


## The last of the square moves into the place left.
func _take_out(slot: int, chunk: Chunk) -> void:
	var n: int = _index[slot]
	var last := chunk.slots.size() - 1
	var mm := chunk.node.multimesh
	if n != last:
		var moved := chunk.slots[last]
		chunk.slots[n] = moved
		_index[moved] = n
		_write(mm, n, moved)
	chunk.slots.resize(last)
	mm.visible_instance_count = last
	_chunk_of.erase(slot)
	_index.erase(slot)
	_placed.erase(slot)
	_colors.erase(slot)
	if last == 0:
		chunk.node.visible = false
		_chunks.erase(chunk.key)
		_spare.get_or_add(chunk.type, []).append(chunk)


func _chunk(type: int, key: int, x: int, z: int) -> Chunk:
	var kind: Kind = _kinds[type]
	var spare: Array = _spare.get_or_add(type, [])
	var chunk: Chunk
	if not spare.is_empty():
		chunk = spare.pop_back()
	else:
		chunk = Chunk.new()
		chunk.type = type
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = kind.mesh
		mm.instance_count = FIRST_INSTANCES
		mm.visible_instance_count = 0
		chunk.node = MultiMeshInstance3D.new()
		chunk.node.multimesh = mm
		chunk.node.material_overlay = kind.ink if _outlined else null
		add_child(chunk.node)
	chunk.key = key
	chunk.node.visible = true
	# Told the engine, which would else measure the whole MultiMesh again at every word of an enemy.
	chunk.node.multimesh.custom_aabb = AABB(Vector3(x * CHUNK - MARGIN, -100.0, z * CHUNK - MARGIN),
		Vector3(CHUNK + MARGIN * 2.0, 300.0, CHUNK + MARGIN * 2.0))
	_chunks[key] = chunk
	return chunk


func _grow(rows: int) -> void:
	_rows = maxi(rows, _rows * 2)
	_data.resize(_rows * SLOTS_A_ROW * FLOATS)
	_image = Image.create_from_data(SLOTS_A_ROW * 2, _rows, false, Image.FORMAT_RGBAF, _data.to_byte_array())
	_texture = ImageTexture.create_from_image(_image)
	for kind: Kind in _kinds.values():
		for mat in kind.materials:
			mat.set_shader_parameter("horde_data", _texture)
	_dirty = false


## Once a frame, after the changes: what the graphics card reads, at `now` (Time.get_ticks_msec() / 1000).
func flush(now: float) -> void:
	if _chunk_of.is_empty():
		return
	if _dirty:
		_dirty = false
		_image.set_data(SLOTS_A_ROW * 2, _rows, false, Image.FORMAT_RGBAF, _data.to_byte_array())
		_texture.update(_image)
	for kind: Kind in _kinds.values():
		for mat in kind.materials:
			mat.set_shader_parameter("horde_now", now - base)


func clear() -> void:
	for chunk: Chunk in _chunks.values():
		chunk.node.queue_free()
	for spare: Array in _spare.values():
		for chunk: Chunk in spare:
			chunk.node.queue_free()
	_chunks.clear()
	_spare.clear()
	_chunk_of.clear()
	_index.clear()
	_placed.clear()
	_colors.clear()
