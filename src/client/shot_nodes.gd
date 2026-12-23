class_name ShotNodes
extends Node3D
## Client: the projectiles drawn as nodes of their own (ProjectileDef.view), for ProjectileView. The node flies with
## -Z along its way. It is told on_hit(at) when it hit something and flies on, on_state("return", 0) when it turns back
## and on_death({position}) where it ended. At most `view_limit` of a type at once; the others are the game's ball.

var _counts: Dictionary = {}  # ProjectileDef id -> nodes out


## Puts the node of a shot at `at`, making it first. False: it is one for the ball (over the limit, or no node).
## `holder` is where the shot keeps it.
func place(world: Node, def: ProjectileDef, holder: Node3D, at: Transform3D) -> Node3D:
	if holder == null:
		if int(_counts.get(def.id, 0)) >= def.view_limit:
			return null
		holder = ViewNodes.make(def.view, world, {"kind": "projectile", "def_id": def.id, "radius": def.radius,
			"color": def.color})
		if holder == null:
			def.view = Callable()
			return null
		_counts[def.id] = int(_counts.get(def.id, 0)) + 1
		holder.set_meta("shot", def.id)
		add_child(holder)
	holder.transform = at
	return holder


## The shot is over at `at`; null holder: it had no node.
func end(holder: Node3D, at: Vector3) -> void:
	if holder == null:
		return
	_forget(holder)
	ViewNodes.die(holder, {"position": at})


## Gone without a word (another level, or its id taken anew).
func drop(holder: Node3D) -> void:
	if holder == null:
		return
	_forget(holder)
	holder.queue_free()


func _forget(holder: Node3D) -> void:
	var id: String = holder.get_meta("shot")
	_counts[id] = int(_counts.get(id, 1)) - 1


## A basis whose -Z goes along `velocity`.
static func along(velocity: Vector3) -> Basis:
	var speed := velocity.length()
	if speed < 0.01:
		return Basis()
	return Basis.looking_at(velocity / speed, Vector3.UP if absf(velocity.y) < speed * 0.99 else Vector3.RIGHT)
