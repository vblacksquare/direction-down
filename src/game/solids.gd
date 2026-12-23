class_name Solids
extends Node
## Boxes put into a level while the run goes on (walls, doors, roofs, bridges), the node World/Solids. The server decides
## and tells everybody, late joiners too; every side gives each one the same body and writes it on the same ground
## (LevelStamps), so that the clients' prediction runs into it too. Clients draw them.
##
## Hooks (client): "solid.draw" {world, solid, node, cancel}, "solid.changed" {world, solid, node, open, cancel}.

const MAX_SIZE := 200.0
## Seconds a door takes to sink or rise (looks only: it blocks or lets by at once).
const MOVE_TIME := 0.5
## Whoever stands less deep than this under a new solid's top goes up onto it, else out to its side (players, metres);
## enemies use EnemyWorld.STEP_UP.
const PLAYER_STEP := 1.0

var world: World
## Id -> {id, center, size, yaw, color, model, walkable, players, open, data; body and node where there are}.
var list: Dictionary = {}
var _next := 0


func _init(p_world: World) -> void:
	name = "Solids"
	world = p_world


## Server: puts a solid box into the level; returns its id, -1 if `d` is not one. `d`: center, size (Vector3); yaw
## (radians); color, or model (a .glb whose origin is the middle of the box's floor); walkable (true: the ground, false:
## overhead); players (false: no body, players, hitscan and the camera pass it); open (true: not there yet); data (plain
## values of the mod, the clients get them).
func add(d: Dictionary) -> int:
	if not world.is_server:
		return -1
	var center: Variant = d.get("center")
	var size: Variant = d.get("size")
	var yaw := float(d.get("yaw", 0.0))
	if not (center is Vector3 and size is Vector3) or not (center as Vector3).is_finite() or not (size as Vector3).is_finite() \
			or not is_finite(yaw) or (size as Vector3)[(size as Vector3).min_axis_index()] <= 0.0 \
			or (size as Vector3)[(size as Vector3).max_axis_index()] > MAX_SIZE:
		push_warning("[solids] not a solid: center and size must be Vector3, size above 0 and at most %d" % MAX_SIZE)
		return -1
	var s := {"id": _next, "center": center, "size": size, "yaw": yaw, "color": d.get("color", Color(0.36, 0.37, 0.4)),
		"model": str(d.get("model", "")), "walkable": bool(d.get("walkable", true)), "players": bool(d.get("players", true)),
		"open": bool(d.get("open", false)), "data": (d.get("data", {}) as Dictionary).duplicate(true)}
	_next += 1
	list[s.id] = s
	if not s.open:
		_raise(s)
	for peer: int in world.ready_peers:
		_s_add.rpc_id(peer, _pack(s))
	if not s.open:
		_make_room(s)
	return s.id


## Server: takes a solid away.
func remove(id: int) -> void:
	if not world.is_server or not list.has(id):
		return
	_drop(id)
	for peer: int in world.ready_peers:
		_s_remove.rpc_id(peer, id)


## Server: a door: open lets everybody by and is not the ground, closed stands again.
func open(id: int, is_open_now: bool = true) -> void:
	var s: Dictionary = list.get(id, {})
	if not world.is_server or s.is_empty() or s.open == is_open_now:
		return
	_set_open(s, is_open_now)
	for peer: int in world.ready_peers:
		_s_open.rpc_id(peer, id, is_open_now)
	if not is_open_now:
		_make_room(s)


func is_open(id: int) -> bool:
	return bool(list.get(id, {}).get("open", false))


## Everything goes: another level, or another run.
func clear() -> void:
	for id: int in list.keys():
		_drop(id)


## Server: what a peer that looks at the level needs.
func send_to(peer: int) -> void:
	_s_all.rpc_id(peer, list.values().map(_pack))


func _pack(s: Dictionary) -> Array:
	return [s.id, s.center, s.size, s.yaw, s.color, s.model, s.walkable, s.players, s.open, s.data]


static func _key(id: int) -> String:
	return "solid:%d" % id


## Its body (players, shots and the camera stop at it) and its place on the ground.
func _raise(s: Dictionary) -> void:
	world.level.put_box(_key(s.id), s.center, s.size, s.yaw, s.walkable)
	if not s.players:
		return
	var box := BoxShape3D.new()
	box.size = s.size
	var shape := CollisionShape3D.new()
	shape.shape = box
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(shape)
	body.position = s.center
	body.rotation.y = s.yaw
	world.level.add_child(body)
	s["body"] = body


func _lower(s: Dictionary) -> void:
	world.level.take_box(_key(s.id))
	if s.has("body") and is_instance_valid(s.body):
		# Out of the space at once: a replay of the same frame must not meet it.
		s.body.get_parent().remove_child(s.body)
		s.body.queue_free()
	s.erase("body")


func _drop(id: int) -> void:
	var s: Dictionary = list[id]
	_lower(s)
	if s.has("node") and is_instance_valid(s.node):
		s.node.queue_free()
	list.erase(id)


func _set_open(s: Dictionary, is_open_now: bool) -> void:
	s.open = is_open_now
	if is_open_now:
		_lower(s)
	else:
		_raise(s)
	_move_view(s)


# --- Making room (server) -------------------------------------------------------

## Server: whoever stands inside a solid that has just appeared goes out of it, or up onto it.
func _make_room(s: Dictionary) -> void:
	make_room(s.center, s.size, s.yaw, s.walkable, s.players)


## Server: the same for any box put into the level (an obstacle map object). `ground`: it is the ground, so it moves
## enemies and items too; `players`: it has a body.
func make_room(center: Vector3, size: Vector3, yaw: float, ground: bool, players: bool) -> void:
	if not world.is_server:
		return
	if players:
		for p: Player in world.players.values():
			var scale := p.size_scale()
			var out: Variant = _way_out(center, size, yaw, p.position, 0.4 * scale, 1.8 * scale, PLAYER_STEP)
			if out != null and not p.waiting:
				p.teleport(out)
	if not ground:
		return
	var enemies := world.enemies
	if enemies:
		for i in enemies.size:
			if enemies.alive[i] == 0:
				continue
			var at := enemies.pos[i]
			var out: Variant = _way_out(center, size, yaw, at, enemies.radius_of(i), enemies.height_of(i), EnemyWorld.STEP_UP)
			if out == null:
				continue
			# A flyer rises over it.
			if enemies.defs[enemies.etype[i]].fly_height > 0.0:
				out = Vector3(at.x, center.y + size.y * 0.5 + 0.1, at.z)
			enemies.pos[i] = out
			enemies.vel[i] = Vector3.ZERO
	for entry: Dictionary in world.pickups.list.values():
		var out: Variant = _way_out(center, size, yaw, entry.pos, 0.2, 0.4, PLAYER_STEP)
		if out != null:
			world.pickups.shift(entry.id, out)


## Where a body (feet at `at`) goes if it is inside the box, or null if it is not: onto its top if it is not deep under
## it, else out of the nearest side where there is room, else onto the top after all.
func _way_out(center: Vector3, size: Vector3, yaw: float, at: Vector3, radius: float, tall: float, step: float) -> Variant:
	var half := size * 0.5
	var top := center.y + half.y
	var local := (at - center).rotated(Vector3.UP, -yaw)
	if absf(local.x) >= half.x + radius or absf(local.z) >= half.z + radius or at.y >= top - 0.05 \
			or at.y + tall <= center.y - half.y:
		return null
	var up := Vector3(at.x, top + 0.02, at.z)
	if top - at.y <= step:
		return up
	var clear := radius + 0.1
	var sides: Array[Vector3] = [Vector3(half.x + clear, 0.0, local.z), Vector3(-half.x - clear, 0.0, local.z),
		Vector3(local.x, 0.0, half.z + clear), Vector3(local.x, 0.0, -half.z - clear)]
	sides.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return Vector2(a.x - local.x, a.z - local.z).length_squared() < Vector2(b.x - local.x, b.z - local.z).length_squared())
	for side in sides:
		var spot := center + side.rotated(Vector3.UP, yaw)
		var floor_y := world.level.height_at(spot.x, spot.z)
		if floor_y <= at.y + step and world.level.distance_outside(spot) <= 0.0:
			spot.y = maxf(at.y, floor_y)
			return spot
	return up


# --- Client ----------------------------------------------------------------------

func apply(entries: Array) -> void:
	clear()
	for e: Array in entries:
		_take_in(e)


func _take_in(e: Array) -> void:
	if list.has(e[0]):
		_drop(e[0])
	var s := {"id": e[0], "center": e[1], "size": e[2], "yaw": e[3], "color": e[4], "model": e[5], "walkable": e[6],
		"players": e[7], "open": e[8], "data": e[9]}
	list[s.id] = s
	if not s.open:
		_raise(s)
	if not world.is_bot:
		_make_view(s)


func _make_view(s: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "Solid%d" % s.id
	node.position = s.center
	node.rotation.y = s.yaw
	world.level.add_child(node)
	s["node"] = node
	if not Hooks.emit("solid.draw", {"world": world, "solid": s, "node": node, "cancel": false}).cancel:
		var scene: PackedScene = ModFiles.scene(s.model) if s.model != "" else null
		if scene:
			var model := scene.instantiate() as Node3D
			model.position.y = -s.size.y * 0.5
			node.add_child(model)
		else:
			var mesh := BoxMesh.new()
			mesh.size = s.size
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = Palette.solid(s.color)
			node.add_child(mi)
	if s.open:
		node.position.y -= s.size.y + 0.1
		node.visible = false


## A door sinks into the ground it stands on, or rises out of it.
func _move_view(s: Dictionary) -> void:
	if not s.has("node") or not is_instance_valid(s.node):
		return
	var node: Node3D = s.node
	if Hooks.emit("solid.changed", {"world": world, "solid": s, "node": node, "open": s.open, "cancel": false}).cancel:
		return
	node.visible = true
	var tween := node.create_tween()
	tween.tween_property(node, "position:y", s.center.y - (s.size.y + 0.1 if s.open else 0.0), MOVE_TIME)
	if s.open:
		tween.tween_callback(node.hide)


## In the order and after the delay the snapshots come in (--sim-lag).
func _arrived(action: Callable) -> void:
	if world.net_sim:
		world.net_sim.delay(action)
	else:
		action.call()


@rpc("authority", "reliable")
func _s_all(entries: Array) -> void:
	_arrived(apply.bind(entries))


@rpc("authority", "reliable")
func _s_add(entry: Array) -> void:
	_arrived(_take_in.bind(entry))


@rpc("authority", "reliable")
func _s_remove(id: int) -> void:
	_arrived(func() -> void:
		if list.has(id):
			_drop(id))


@rpc("authority", "reliable")
func _s_open(id: int, is_open_now: bool) -> void:
	_arrived(func() -> void:
		var s: Dictionary = list.get(id, {})
		if not s.is_empty() and s.open != is_open_now:
			_set_open(s, is_open_now))
