class_name BeamView
extends Node3D
## Client: the beams players hold (WeaponDef "beam"), each a glowing shaft from the hand to where it ends, or what the
## ability draws in its place (AbilityDef.vfx "beam"). A beam is a
## row of pulses; it is drawn for a little longer than the time to the next one, so it looks unbroken. The local
## player's follows the aim every frame, the others' glide to where the server's last pulse ended.

## Seconds a beam outlives the time to its next pulse: late packets do not make it flicker.
const LINGER := 0.12
const RADIUS := 0.035
const FOLLOW := 20.0  # 1/s
## Where the skin of a body is, a share of its radius from the middle.
const SKIN := 0.8

var world: World
## Peer id -> Beam.
var _beams: Dictionary = {}


class Beam:
	var player: Player
	var reach := 0.0
	var end := Vector3.ZERO
	var goal := Vector3.ZERO
	var left := 0.0
	var node: Node3D
	var own_view := false  # node is of the weapon's beam_view
	var mark := ""  # what it burns into the ground


func pulse(p: Player, def: AbilityDef, end: Vector3) -> void:
	var b: Beam = _beams.get(p.peer_id)
	if b == null:
		b = Beam.new()
		b.player = p
		b.end = end
		if def.weapon.beam_view.is_valid():
			b.node = ViewNodes.make(def.weapon.beam_view, world, {"kind": "beam", "def_id": def.id,
				"color": def.color, "player": p.peer_id})
			b.own_view = b.node != null
		if b.own_view:
			add_child(b.node)
		else:
			b.node = _draw(p, def)
		if def.weapon.loop_sound != "":
			Sfx.loop(def.weapon.loop_sound, b.node)
		_beams[p.peer_id] = b
	b.reach = def.weapon_reach(p.level_of(def.id, "reach"))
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
			if b.node.has_method("let_go"):
				b.node.let_go()
			else:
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


## A metre of beam along Y round the origin: _place stretches it from the hand to the end. What an ability draws in its place
## may have two members. A property `sunk`: metres of the beam that are inside the body it ends in (it ends in the middle of
## one), 0 on the ground and in the air, set every frame. A method `let_go()`: called when the beam ends; the node goes by
## itself then.
func _draw(p: Player, def: AbilityDef) -> Node3D:
	var own := p.vfx_id("beam", def)
	if Content.vfx.has(own):
		var drawn := Fx.show(own, self, {"color": def.color, "player": p, "reach": def.weapon_reach(p.level_of(def.id, "reach"))}) as Node3D
		if drawn:
			return drawn
	var shaft := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = RADIUS
	mesh.bottom_radius = RADIUS
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 0
	shaft.mesh = mesh
	shaft.material_override = Palette.glow(def.color, 6.0)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)
	return shaft


## A mod's beam stands at the hand and looks at the end with -Z; on_beam(from, to) stretches it, or else it is
## scaled along -Z to the length, so that a model a metre long reaches.
func _place(b: Beam) -> void:
	var from := b.player.hand_position(b.player.eye())
	var way := b.end - from
	b.node.visible = way.length() > 0.05
	if b.node.visible and b.own_view:
		var told: bool = b.node.get_child(0).has_method(&"on_beam")
		var basis_to := ShotNodes.along(way)
		b.node.global_transform = Transform3D(basis_to if told else basis_to * Basis.from_scale(
			Vector3(1.0, 1.0, way.length())), from)
		if told:
			ViewNodes.tell(b.node, &"on_beam", [from, b.end])
	elif b.node.visible:
		if "sunk" in b.node:
			b.node.set("sunk", _sunk(b))
		var turn := ThrownView.facing(way)
		b.node.global_transform = Transform3D(Basis(turn.x, turn.y * way.length(), turn.z), from + way * 0.5)


func _sunk(b: Beam) -> float:
	if world.enemy_view == null:
		return 0.0
	var eye := b.player.eye()
	var slot: int = world.enemy_view.ray_hit(eye, b.end + eye.direction_to(b.end) * 0.1)[1]
	return world.enemy_view.radius_of(slot) * SKIN if slot >= 0 else 0.0
