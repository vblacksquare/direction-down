extends Node3D
## The mage's beam of arterial blood as it is drawn (AbilityDef.vfx "beam"): a sigil opens at her palm, strands of blood wind
## out of it into a stream that races to where she looks and swells with every beat of a heart; where it ends it bursts into
## sheets and drops. Let go of, it breaks up and falls. BeamView stretches this node along Y from her hand to the end of the
## beam; what is seen stands by itself at those two places, or it would be stretched too.

const MageFx := preload("mage_fx.gd")
const SHADER := preload("mage_beam.gdshader")

## The stream: rows along it, corners round it, and the strands that wind round it with fewer.
const ROWS := 96
const SIDES := 10
const STRANDS := 4
const STRAND_SIDES := 5
## How fast the first blood flies, m/s, and seconds a beam that was let go takes to fall apart (ROWS and FALLS: the same as in
## mage_beam.gdshader).
const FLIES := 90.0
const FALLS := 0.62
## A beat of the heart, seconds: the same as in the clip "channel" and in mage_beam.gdshader.
const BEAT := 1.0 / 1.5
## The sigils: how far before the palm, metres, their radius and which way they turn.
const SIGILS := [[0.12, 0.40, 1.0], [0.45, 0.22, -1.6]]
const SCARLET := Color(1.0, 0.1, 0.09)
## The splash stands this much before the point that is hit, metres.
const BACK := 0.12
## Nearer to the end of its reach than this the beam ends in the air.
const IN_AIR := 0.4

static var _stream_mesh: ArrayMesh

## Metres of the beam inside the body it ends in (set by BeamView).
var sunk := 0.0
var _player: Player
var _reach := 30.0
var _time := 0.0
var _gone := -1.0  # seconds since it was let go
var _front := 0.0
var _stream: MeshInstance3D
var _sigils: Array[MeshInstance3D] = []
var _splash: MeshInstance3D
var _drops: MeshInstance3D
var _hand_light: OmniLight3D
var _end_light: OmniLight3D
var _hand_glow: MeshInstance3D
var _end_glow: MeshInstance3D
var _knocked := -1


static func play(parent: Node3D, args: Dictionary) -> Node:
	var beam := new()
	beam._player = args.get("player")
	beam._reach = float(args.get("reach", 30.0))
	parent.add_child(beam)
	return beam


func _ready() -> void:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("noise", MageFx.NOISE)
	material.set_shader_parameter("strands", float(STRANDS))
	_stream = MageFx.part(self, stream_mesh(), material)
	_stream.custom_aabb = AABB(Vector3(-1.0, -1.0, -1.0), Vector3(2.0, _reach * 1.5 + 2.0, 2.0))
	for s: Array in SIGILS:
		_sigils.append(MageFx.sigil(self, float(s[1]), Color(0.8, 0.003, 0.02), Color(2.4, 0.16, 0.14)))
	_splash = MageFx.spray(self, Vector3i(30, 54, 7), {"cycle": 0.34, "spread": 0.95, "speed": 6.8, "gravity": 13.0, "size": 1.3, "slow": 1.3})
	_drops = MageFx.spray(self, Vector3i(0, 30, 0), {"cycle": 0.55, "spread": 0.09, "speed": 21.0, "gravity": 5.0})
	_hand_light = MageFx.lamp(self, SCARLET, 4.0)
	_end_light = MageFx.lamp(self, SCARLET, 6.0)
	_hand_glow = MageFx.glow(self, Color(0.3, 0.0, 0.006), 0.55)
	_end_glow = MageFx.glow(self, Color(0.55, 0.0, 0.01), 1.3)
	for node: Node3D in [_stream, _splash, _drops, _hand_light, _end_light, _hand_glow, _end_glow] + _sigils:
		node.top_level = true


## It ends (BeamView): the blood that is under way falls apart, then this goes.
func let_go() -> void:
	_gone = 0.0
	for sound in find_children("*", "AudioStreamPlayer3D", true, false):
		sound.queue_free()


func _process(delta: float) -> void:
	_time += delta
	_front += FLIES * delta
	if _gone >= 0.0:
		_gone += delta
		if _gone >= FALLS:
			queue_free()
			return
	var way := global_basis.y
	var far := way.length()
	if far < 0.05:
		return
	var dir := way / far
	var from := global_position - way * 0.5
	far = maxf(far - sunk, 0.3)  # it bleeds where the beam meets the skin, not in the middle of the body
	var to := from + dir * far
	var loss := clampf(_gone / FALLS, 0.0, 1.0)
	var held := 1.0 - smoothstep(0.0, 0.3, loss)
	var swell := swell_at(_time)
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	_stream.global_transform = Transform3D(Basis(side, dir, side.cross(dir)), from)
	var flows := _time - 0.8 * maxf(_gone, 0.0)  # what was let go no longer races, nor winds
	_tell(_stream, {"length_m": far, "front": minf(_front, far), "time": flows, "beat": flows, "loss": loss})
	for i in _sigils.size():
		var plan: Array = SIGILS[i]
		var open := ease(clampf((_time - 0.06 * i) / 0.2, 0.0, 1.0), 0.35)
		var size := (0.55 + 0.45 * open) * (1.0 + 0.10 * swell) * (1.0 + 0.6 * loss)
		_sigils[i].global_transform = Transform3D(Basis(side, side.cross(dir), -dir).scaled(Vector3.ONE * size), from + dir * float(plan[0]))
		_tell(_sigils[i], {"drawn": open, "turn": _time * float(plan[2]) * 1.3, "strength": (0.62 + 0.6 * swell) * held})
	var there := smoothstep(0.0, 0.06, _time - far / FLIES) * held
	var solid := far < _reach - IN_AIR
	_splash.global_position = to - dir * BACK
	_tell(_splash, {"time": maxf(_time - far / FLIES, 0.0), "axis": (Vector3.UP * 0.65 - dir).normalized() if solid else dir,
		"spread": 0.85 if solid else 0.35, "strength": there * (0.7 + 0.5 * swell_at(_time - far / 34.0)) * (1.0 if solid else 0.55)})
	_drops.global_position = from + dir * 0.3
	_tell(_drops, {"time": _time, "axis": dir, "strength": held * (0.5 + 0.6 * swell)})
	_hand_light.global_position = from + dir * 0.35
	_hand_light.light_energy = held * (0.9 + 1.3 * swell)
	_end_light.global_position = to - dir * 0.7 + Vector3.UP * 0.3
	_end_light.light_energy = there * (0.35 + 0.9 * swell_at(_time - far / 34.0)) * (1.0 if solid else 0.3)
	_hand_glow.global_position = from + dir * 0.12
	_tell(_hand_glow, {"strength": held * (0.55 + 0.7 * swell)})
	_end_glow.global_position = to - dir * 0.2
	_tell(_end_glow, {"strength": there * (0.7 + 0.8 * swell_at(_time - far / 34.0)) * (1.0 if solid else 0.3)})
	# The heart is felt.
	var knock := floori(_time / BEAT)
	if knock != _knocked and _gone < 0.0:
		_knocked = knock
		if is_instance_valid(_player) and _player.is_local:
			_player.kick_camera(Vector3(-3.5, 0.0, 0.0))


static func _tell(mi: MeshInstance3D, values: Dictionary) -> void:
	var material := mi.material_override as ShaderMaterial
	for key: String in values:
		material.set_shader_parameter(key, values[key])


## How strong the pulse is t seconds after the first beat, as in mage_beam.gdshader.
static func swell_at(t: float) -> float:
	if t < 0.0:
		return 0.0
	t = fmod(t, BEAT)
	return smoothstep(0.0, 0.04, t) * exp(-t * 9.0) + 0.65 * smoothstep(0.17, 0.21, t) * exp(-maxf(t - 0.17, 0.0) * 10.0)


## Tubes of radius 1 along Y, their rows and corners in UV (the turn round, how far along); UV2.x: 0 the stream, 1 and more
## the strands round it. The shader gives them their place.
static func stream_mesh() -> ArrayMesh:
	if _stream_mesh:
		return _stream_mesh
	var uvs := PackedVector2Array()
	var parts := PackedVector2Array()
	var points := PackedVector3Array()
	var indices := PackedInt32Array()
	for tube in STRANDS + 1:
		var sides := SIDES if tube == 0 else STRAND_SIDES
		var first := points.size()
		for row in ROWS + 1:
			for corner in sides + 1:
				var turn := float(corner) / sides
				points.append(Vector3(cos(turn * TAU), float(row) / ROWS, sin(turn * TAU)))
				uvs.append(Vector2(turn, float(row) / ROWS))
				parts.append(Vector2(tube, 0.0))
		for row in ROWS:
			for corner in sides:
				var a := first + row * (sides + 1) + corner
				var b := a + sides + 1
				indices.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = parts
	arrays[Mesh.ARRAY_INDEX] = indices
	_stream_mesh = ArrayMesh.new()
	_stream_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _stream_mesh
