class_name BeamView
extends Node3D
## Client: the beams players hold (WeaponDef "beam"), each a glowing shaft from the hand to where it ends. A beam is a
## row of pulses; it is drawn for a little longer than the time to the next one, so it looks unbroken. The local
## player's follows the aim every frame, the others' glide to where the server's last pulse ended.

## Seconds a beam outlives the time to its next pulse: late packets do not make it flicker.
const LINGER := 0.12
const RADIUS := 0.035
const FOLLOW := 20.0  # 1/s

var world: World
## Peer id -> Beam.
var _beams: Dictionary = {}


class Beam:
	var player: Player
	var reach := 0.0
	var end := Vector3.ZERO
	var goal := Vector3.ZERO
	var left := 0.0
	var node: MeshInstance3D
	var mark := ""  # what it burns into the ground


func pulse(p: Player, def: AbilityDef, end: Vector3) -> void:
	var b: Beam = _beams.get(p.peer_id)
	if b == null:
		b = Beam.new()
		b.player = p
		b.end = end
		b.node = MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = RADIUS
		mesh.bottom_radius = RADIUS
		mesh.height = 1.0
		mesh.radial_segments = 6
		mesh.rings = 0
		b.node.mesh = mesh
		b.node.material_override = Palette.glow(def.color, 6.0)
		b.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b.node)
		if def.weapon.loop_sound != "":
			Sfx.loop(def.weapon.loop_sound, b.node)
		_beams[p.peer_id] = b
	b.reach = def.weapon.reach
	b.mark = def.weapon.mark
	b.goal = end
	b.left = def.weapon.interval / p.attack_speed() + LINGER
	_place(b)


## Another level: no beam of the last one goes on into it.
func level_changed() -> void:
	for b: Beam in _beams.values():
		b.node.queue_free()
	_beams.clear()


func shown(peer: int) -> bool:
	return _beams.has(peer)


func _process(delta: float) -> void:
	for peer: int in _beams.keys():
		var b: Beam = _beams[peer]
		b.left -= delta
		if b.left <= 0.0 or not is_instance_valid(b.player) or not b.player.alive:
			b.node.queue_free()
			_beams.erase(peer)
			continue
		if b.player.is_local:
			b.end = world.fx_beam_end(b.player, b.reach)
		else:
			b.end = b.end.lerp(b.goal, 1.0 - exp(-FOLLOW * delta))
		_place(b)
		if world.tracks:
			world.tracks.beam(peer, b.mark, b.end)


func _place(b: Beam) -> void:
	var from := b.player.hand_position(PlayerMotor.aim_origin(b.player.position, b.player.yaw,
		b.player.size_scale()))
	var way := b.end - from
	b.node.visible = way.length() > 0.05
	if b.node.visible:
		var turn := ThrownView.facing(way)
		b.node.global_transform = Transform3D(Basis(turn.x, turn.y * way.length(), turn.z), from + way * 0.5)
