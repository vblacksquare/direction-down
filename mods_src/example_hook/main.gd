extends ModBase
## Example mod: a grappling hook, a way to move the game does not have. Hold the key: the hook bites into what the
## crosshair is on and pulls the player there until the key is let go.

const REACH := 40.0
const SPEED := 20.0
## This near the hook the player just hangs, metres.
const NEAR := 1.5
const ROPE_WIDTH := 0.04

## Client: peer id -> the rope drawn for that player.
var _ropes: Dictionary = {}


func _mod_init() -> void:
	api.action({"id": "hook", "bind": "X", "hold": true})
	api.motor_state({"hooked": false, "hook_at": Vector3.ZERO})
	api.on("move.velocity", _pull)
	api.on("client.tick", _draw)


## Runs on the server and in the owning client's prediction, which repeats steps after a correction: so everything it has
## to remember is in `motor`.
func _pull(ctx: Dictionary) -> void:
	var motor: Dictionary = ctx.motor
	var body: CharacterBody3D = ctx.body
	if not ActionDef.pressed(ctx.frame, "hook") or motor.stun_time > 0.0:
		motor.hooked = false
		return
	if not motor.hooked:
		var from := PlayerMotor.aim_origin(body.position, ctx.frame[3], body.size_scale())
		var ray := PhysicsRayQueryParameters3D.create(from, from + PlayerMotor.aim_dir(ctx.frame[3], ctx.frame[4]) * REACH, 1)
		var hit := body.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return
		motor.hooked = true
		motor.hook_at = hit.position
	var chest := body.position + Vector3.UP
	ctx.velocity = chest.direction_to(motor.hook_at) * SPEED if chest.distance_to(motor.hook_at) > NEAR else Vector3.ZERO


func _draw(ctx: Dictionary) -> void:
	var world: World = ctx.world
	for id: int in _ropes.keys():
		if not world.players.has(id) or not is_instance_valid(_ropes[id]):
			if is_instance_valid(_ropes[id]):
				_ropes[id].queue_free()
			_ropes.erase(id)
	for p: Player in world.players.values():
		if p.visual == null:
			continue
		var hooked: bool = p.motor.hooked and p.alive
		if hooked and not _ropes.has(p.peer_id):
			_ropes[p.peer_id] = _rope(world)
		if not _ropes.has(p.peer_id):
			continue
		var rope: MeshInstance3D = _ropes[p.peer_id]
		var from := p.visual.global_position + Vector3.UP
		var length := from.distance_to(p.motor.hook_at)
		rope.visible = hooked and length > 0.1
		if rope.visible:
			var way: Vector3 = p.motor.hook_at - from
			var up := Vector3.UP if absf(way.normalized().y) < 0.99 else Vector3.RIGHT
			rope.global_transform = Transform3D(Basis.looking_at(way, up).scaled_local(Vector3(1.0, 1.0, length)), from + way * 0.5)


func _rope(world: World) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3(ROPE_WIDTH, ROPE_WIDTH, 1.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.7, 0.75, 0.8)
	box.material = material
	var out := MeshInstance3D.new()
	out.mesh = box
	world.add_child(out)
	return out
