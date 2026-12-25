class_name ShotFlights
extends MultiMeshInstance3D
## Client: the glowing shots of one type in flight, for ProjectileView. Each is written once, when it is launched or
## sent on from a hit, and the graphics card flies it from then on (shot_flight.gdshader), so that a crowd that keeps
## hundreds in the air costs script time only as they come and go. The clock they fly by is the view's.

const SHADER: Shader = preload("res://src/client/shot_flight.gdshader")
const FIRST := 64
## They are placed by their shader: the box that keeps them from being culled.
const ANYWHERE := AABB(Vector3.ONE * -4096.0, Vector3.ONE * 8192.0)

## The shots by instance: their ids, and what is written of each.
var ids := PackedInt32Array()
var _written: Array[Transform3D] = []
var _index: Dictionary = {}  # id -> instance
var _look: ShaderMaterial


func _init(def: ProjectileDef) -> void:
	name = "Flights_" + def.id.validate_node_name()
	_look = ProjectileLook.glowing(def, def.radius)
	_look.shader = SHADER
	_look.set_shader_parameter("draw_scale", ProjectileView.DRAW_SCALE)
	_look.set_shader_parameter("stretch", ProjectileView.STRETCH_PER_SPEED)
	material_override = _look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = ANYWHERE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = ProjectileLook.mesh(def, def.radius)
	multimesh.instance_count = FIRST
	multimesh.visible_instance_count = 0
	visible = false


## Whether the graphics card can fly shots of this type: a ball of light that nothing follows and nothing but its own
## speed and weight moves.
static func can_fly(def: ProjectileDef) -> bool:
	return def.glow > 0.0 and def.shape == "ball" and def.trail_vfx == "" and not def.view.is_valid()


## Shot `id` sets out from `from` at `born` on the clock and stops `ends` seconds later. Again for one that is here
## already: it goes on from there.
func put(id: int, from: Vector3, velocity: Vector3, gravity: float, size: float, born: float, ends: float) -> void:
	var placed := Transform3D(Basis(velocity, Vector3(gravity, size, born), Vector3(ends, id % 512 * 17.13, 0.0)), from)
	var i: int = _index.get(id, -1)
	if i < 0:
		i = ids.size()
		ids.append(id)
		_written.append(placed)
		_index[id] = i
		if i >= multimesh.instance_count:
			# A new count empties the buffer: all of them are written again.
			multimesh.instance_count *= 2
			for k in i:
				multimesh.set_instance_transform(k, _written[k])
		multimesh.visible_instance_count = i + 1
		visible = true
	_written[i] = placed
	multimesh.set_instance_transform(i, placed)


## It is over. The last one moves into its place.
func take(id: int) -> void:
	var i: int = _index.get(id, -1)
	if i < 0:
		return
	var last := ids.size() - 1
	if i != last:
		ids[i] = ids[last]
		_written[i] = _written[last]
		_index[ids[i]] = i
		multimesh.set_instance_transform(i, _written[i])
	ids.resize(last)
	_written.resize(last)
	_index.erase(id)
	multimesh.visible_instance_count = last
	visible = last > 0


func set_clock(now: float) -> void:
	_look.set_shader_parameter("now", now)
