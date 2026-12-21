class_name EnemyView
extends Node3D
## Client side of EnemyWorld: decodes snapshots and draws every enemy of a type
## with one MultiMesh (one draw call per type), moving smoothly between two snapshots.

const FLASH_TIME := 0.08

## Extrapolate this far past the last update when the next one is late.
const MAX_OVERSHOOT := 1.25
## Longest time one step is spread over.
const MAX_STEP_TIME := 0.25

## slot -> [gen, type, position, yaw, health, from position, from yaw, start time, duration, tick]
## Enemies are updated at different rates, so each one moves from where it is drawn now to its
## newest position over the time between its last two updates.
var cur: Dictionary = {}
var _level: Level
var _mask_tick := -1
var _paused := false
var _visuals := true
var _defs: Array[EnemyDef] = []
var _layers: Array[MultiMeshInstance3D] = []
var _flash: Dictionary = {}  # slot -> seconds left
var _effects: Dictionary = {}  # slot -> [gen, effect index]

static var _shader: Shader


func setup(with_visuals: bool, level: Level) -> void:
	_level = level
	_visuals = with_visuals
	_defs = EnemyWorld.type_table()
	if not _visuals:
		return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
// Kept low on purpose: hundreds of enemies on screen must not wash the picture out with bloom.
// Hit flash passes a colour above 1.0, so it still stands out.
uniform float glow = 0.35;
void fragment() {
	ALBEDO = COLOR.rgb * 0.25;
	EMISSION = COLOR.rgb * glow;
}
"""
	for def in _defs:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _mesh_for(def)
		mm.instance_count = 64
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var mat := ShaderMaterial.new()
		mat.shader = _shader
		mmi.material_override = mat
		add_child(mmi)
		_layers.append(mmi)


## One enemy packet (see EnemyCodec). Packets may arrive late, out of order or not at all.
func push(b: PackedByteArray, tick: int, now: float) -> void:
	var t := Perf.begin()
	var packet := EnemyCodec.decode(_level, b)
	if packet.has_mask and tick > _mask_tick:
		_mask_tick = tick
		var mask: PackedByteArray = packet.mask
		for slot: int in cur.keys():
			if cur[slot][9] < tick and ((slot >> 3) >= mask.size() or not mask[slot >> 3] & (1 << (slot & 7))):
				cur.erase(slot)
	for r: Array in packet.records:
		var slot: int = r[0]
		var old: Variant = cur.get(slot)
		if old == null:
			if tick >= _mask_tick:
				cur[slot] = [r[1], r[2], r[3], r[4], r[5], r[3], r[4], now, 1.0 / 30.0, tick]
		elif tick > old[9]:
			if old[0] != r[1]:
				cur[slot] = [r[1], r[2], r[3], r[4], r[5], r[3], r[4], now, 1.0 / 30.0, tick]
				continue
			var a := _progress(old, now)
			var from: Vector3 = (old[5] as Vector3).lerp(old[2], a)
			var from_yaw := lerp_angle(old[6], old[3], a)
			var duration := clampf((tick - int(old[9])) * NetConst.PHYS_DT, 1.0 / 30.0, MAX_STEP_TIME)
			cur[slot] = [r[1], r[2], r[3], r[4], r[5], from, from_yaw, now, duration, tick]
	Perf.end("enemy_decode", t)


func set_paused(value: bool) -> void:
	_paused = value


func _progress(c: Array, now: float) -> float:
	return clampf((now - float(c[7])) / float(c[8]), 0.0, 1.0 if _paused else MAX_OVERSHOOT)


## Replaces the tinted enemies (EnemyWorld.encode_effects).
func set_effects(b: PackedByteArray) -> void:
	_effects.clear()
	for o in range(0, b.size() - 3, 4):
		_effects[b.decode_u16(o)] = [b[o + 2], b[o + 3]]


func flash(slot: int) -> void:
	_flash[slot] = FLASH_TIME


func _process(delta: float) -> void:
	if not _visuals:
		return
	var t0 := Perf.begin()
	var counts: Array[int] = []
	counts.resize(_layers.size())
	for slot in _flash.keys():
		_flash[slot] -= delta
		if _flash[slot] <= 0.0:
			_flash.erase(slot)
	var now := Time.get_ticks_msec() / 1000.0
	for slot in cur:
		var c: Array = cur[slot]
		var t: int = c[1]
		if t >= _layers.size():
			continue
		var a := _progress(c, now)
		var p: Vector3 = (c[5] as Vector3).lerp(c[2], a)
		var y := lerp_angle(c[6], c[3], a)
		var mm := _layers[t].multimesh
		var n := counts[t]
		if n >= mm.instance_count:
			mm.instance_count = mm.instance_count * 2
		var def := _defs[t]
		mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, y), p + Vector3(0.0, def.height * 0.5, 0.0)))
		var color := def.color
		var fx: Variant = _effects.get(slot)
		if fx != null and fx[0] == c[0]:
			# Brighter than the body so the tint reads through the glow, with a slow pulse.
			color = Effects.defs()[fx[1]].color * (1.8 + 0.6 * sin(now * 12.0 + slot))
		mm.set_instance_color(n, Color(4.0, 4.0, 4.0) if _flash.has(slot) else color)
		counts[t] = n + 1
	for t in _layers.size():
		_layers[t].multimesh.visible_instance_count = counts[t]
	Perf.end("enemy_render", t0)


func _mesh_for(def: EnemyDef) -> Mesh:
	var m := PrismMesh.new()
	m.size = Vector3(def.radius * 1.8, def.height, def.radius * 2.6)
	return m
