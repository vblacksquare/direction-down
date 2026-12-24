extends Node3D
## The moment before a spell of the mage breaks out: a sigil opens under her, sparks stream from all round to her hand, or
## blood to her breast, and gather there; as it does the sigil is blown out and the blood bursts out of her again. It goes
## with her while she flies. Clients only.
## args: player, seconds (until the spell), blood (or fire), size.

const MageFx := preload("mage_fx.gd")
const STREAMS := preload("mage_gather.gdshader")

## Strips that fly to the hand, and seconds what is left takes to fade.
const COUNT := 60
const FADES := 0.38
## Seconds the blood flies that bursts out of her.
const BURSTS := 0.95
const RADIUS := 1.5

var _player: Player
var _seconds := 0.3
var _blood := false
var _size := 1.0
var _time := 0.0
var _sigil: MeshInstance3D
var _streams: ShaderMaterial
var _glow: MeshInstance3D
var _light: OmniLight3D
var _burst: MeshInstance3D


static func play(parent: Node3D, args: Dictionary) -> Node:
	var gather := new()
	gather._player = args.get("player")
	gather._seconds = maxf(float(args.get("seconds", 0.3)), 0.05)
	gather._blood = bool(args.get("blood", false))
	gather._size = float(args.get("size", 1.0))
	gather.position = args.position
	parent.add_child(gather)
	return gather


func _ready() -> void:
	if _blood:
		_sigil = MageFx.sigil(self, RADIUS, Color(0.55, 0.002, 0.014), Color(1.9, 0.10, 0.10))
	else:
		_sigil = MageFx.sigil(self, RADIUS, Color(0.95, 0.10, 0.0), Color(2.6, 0.85, 0.05))
	_sigil.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	_streams = ShaderMaterial.new()
	_streams.shader = STREAMS
	_streams.set_shader_parameter("noise", MageFx.NOISE)
	_streams.set_shader_parameter("blood", 1.0 if _blood else 0.0)
	_streams.set_shader_parameter("wide_from", 2.7 * _size)
	_streams.set_shader_parameter("share", clampf(Graphics.particles(100) / 100.0, 0.35, 1.0))
	var streams := MageFx.part(self, MageFx.strips_mesh(COUNT, 6), _streams)
	streams.custom_aabb = AABB(Vector3(-4.0, -2.0, -4.0) * _size, Vector3(8.0, 6.0, 8.0) * _size)
	_glow = MageFx.glow(self, Color(0.55, 0.0, 0.01) if _blood else Color(1.0, 0.17, 0.01), 1.0 if _blood else 0.55, 0 if _blood else 7)
	_light = MageFx.lamp(self, Color(1.0, 0.12, 0.1) if _blood else Color(1.0, 0.45, 0.14), 5.0)
	_follow()
	# Her arm gets its pose after _process, and it is fast: what gathers in the hand would trail behind it by a frame.
	if is_instance_valid(_player) and _player.skeleton():
		_player.skeleton().skeleton_updated.connect(_gather)


## With her, and where her hand is drawn now.
func _follow() -> void:
	if is_instance_valid(_player):
		global_position = _player.visual.global_position if _player.visual and _player.visual.is_inside_tree() else _player.position
	_gather()


func _gather() -> void:
	# Her skeleton goes on posing while the match is taken off the screen, with all of this out of the tree.
	if not is_inside_tree():
		return
	var at := Vector3(0.0, 1.4, 0.0)
	if is_instance_valid(_player):
		at = (_breast() if _blood else _player.hand_position(_player.middle())) - global_position
	_streams.set_shader_parameter("to", at)
	_glow.position = at
	_light.position = at


func _breast() -> Vector3:
	var sk := _player.skeleton()
	var bone := sk.find_bone("chest") if sk else -1
	return sk.global_transform * sk.get_bone_global_pose(bone).origin if bone >= 0 and sk.is_inside_tree() else _player.middle()


func _process(delta: float) -> void:
	_time += delta
	if _time >= _seconds + (BURSTS if _blood else FADES):
		queue_free()
		return
	_follow()
	if _blood and _time >= _seconds:
		if _burst == null:
			_burst = MageFx.spray(self, Vector3i(30, 60, 6), {"spread": 1.05, "speed": 8.0, "gravity": 12.0, "size": 1.2, "slow": 2.0, "old": 0.4})
			_burst.top_level = true
			_burst.global_position = _glow.global_position
		(_burst.material_override as ShaderMaterial).set_shader_parameter("time", _time - _seconds)
	var k := clampf(_time / _seconds, 0.0, 1.0)
	var gone := clampf((_time - _seconds) / FADES, 0.0, 1.0)
	var opened := ease(minf(k * 1.5, 1.0), 0.4)
	var size := _size * (0.75 + 0.25 * opened) * (1.0 + 1.5 * ease(gone, 0.35))
	_sigil.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * size), Vector3.UP * 0.06)
	var look := _sigil.material_override as ShaderMaterial
	look.set_shader_parameter("drawn", opened)
	look.set_shader_parameter("turn", 2.2 * k * k + 1.4 * gone)
	look.set_shader_parameter("strength", (0.8 + 1.1 * k * k) * (1.0 - smoothstep(0.15, 1.0, gone)))
	_streams.set_shader_parameter("drawn_in", k)
	(_glow.material_override as ShaderMaterial).set_shader_parameter("strength", (0.25 + 1.5 * k * k) * (1.0 - smoothstep(0.0, 0.5, gone)))
	_light.light_energy = (0.5 + 3.5 * k * k) * (1.0 - gone) * Access.flash()
