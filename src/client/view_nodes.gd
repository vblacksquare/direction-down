class_name ViewNodes
## Client: the nodes mods draw things with (the `view` of a definition). The node a mod gives sits in a holder that the
## game places, turns, scales and frees, so the node's own transform stays as the mod set it. What happens to it is told
## by the methods it may have: on_state(clip, time), on_hit(), on_death(info), on_effect(effects), on_rate(rate).

## A node told of its death stays at most this long, seconds.
const MAX_REMAINS := 30.0

## Views already reported as giving no node, so that a broken one says so once.
static var _reported: Dictionary = {}


## A holder with the node of `view` in it, or null when it gave none.
static func make(view: Callable, world: Node, info: Dictionary) -> Node3D:
	var made: Variant = view.call(world, info)
	if not made is Node3D:
		if made is Node:
			(made as Node).free()
		var what := "%s %s" % [info.get("kind", ""), info.get("def_id", "")]
		if not _reported.has(what):
			_reported[what] = true
			push_warning("[view] %s: its view gave no Node3D" % what)
		return null
	var holder := Node3D.new()
	holder.add_child(made)
	return holder


## Calls `method` on the node in `holder`, if it has one; what it returned, else null.
static func tell(holder: Node3D, method: StringName, args: Array = []) -> Variant:
	if holder == null or holder.get_child_count() == 0:
		return null
	var node := holder.get_child(0)
	return node.callv(method, args) if node.has_method(method) else null


## The body is gone: the node is told (on_death) and stays for as many seconds as that returns, then goes.
static func die(holder: Node3D, info: Dictionary) -> void:
	var told: Variant = tell(holder, &"on_death", [info])
	var seconds := minf(float(told), MAX_REMAINS) if told is float or told is int else 0.0
	if seconds > 0.0 and holder.is_inside_tree():
		holder.process_mode = Node.PROCESS_MODE_INHERIT
		var wait := holder.create_tween()
		wait.tween_interval(seconds)
		wait.tween_callback(holder.queue_free)
	else:
		holder.queue_free()
