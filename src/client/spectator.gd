class_name Spectator
extends RefCounted
## Client: what the local player sees while not alive: a living teammate, from behind, with the camera
## turned by the mouse and LMB / RMB switching between them. Also the camera's way there and back.

## Seconds the camera takes from one body to another.
const BLEND_TIME := 0.5

signal target_changed(peer_id: int)

var world: World
## Peer id of the watched player; 0: nobody (the local player is alive, or there is nobody to watch).
var target_id := 0
## The camera around the watched player.
var yaw := 0.0
var pitch := 0.0
## Whose camera was drawn last (a peer id, 0: the local player's own) and the way from the one before.
var _shown := 0
var _from := Transform3D.IDENTITY
var _blend := 1.0


func _init(p_world: World) -> void:
	world = p_world


## Whether the local player watches somebody.
func active() -> bool:
	return target() != null


## The watched player, null if none.
func target() -> Player:
	var me := world.local_player
	if me == null or me.alive:
		return null
	return world.players.get(target_id)


## Every physics tick: keeps a living teammate watched. One who dies or leaves hands over to the next.
func update() -> void:
	var me := world.local_player
	if me == null or me.alive:
		_set_target(0)
		return
	if me.farewell and not me.farewell.over():
		return
	var current: Player = world.players.get(target_id)
	if current == null or not current.alive:
		_set_target(_neighbour(target_id, 1))


## To the next living teammate (step 1) or the one before (-1).
func cycle(step: int) -> void:
	var me := world.local_player
	if me and not me.alive and me.farewell and not me.farewell.over():
		me.farewell.time = me.farewell.length  # seen enough
	elif active():
		_set_target(_neighbour(target_id, step))


## The mouse turns the camera.
func look(turn: float, tilt: float) -> void:
	yaw = wrapf(yaw + turn, -PI, PI)
	pitch = clampf(pitch + tilt, -1.4, 1.3)


## Puts the camera rig where it belongs: behind the watched player, else where `own` says (the local
## player's own camera), and on the way between the two after a change.
func place(rig: Node3D, own: Transform3D, delta: float) -> void:
	var watched := target()
	var shown := target_id if watched else 0
	if shown != _shown:
		# A player who joined late has no body to move away from.
		_blend = 1.0 if world.local_player.waiting and _shown == 0 else 0.0
		_from = rig.global_transform
		_shown = shown
	var want := own
	if watched:
		var at := watched.visual.global_position if watched.visual else watched.position
		want = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)),
			watched.eye(at, yaw))
	_blend = minf(_blend + delta / BLEND_TIME, 1.0)
	rig.global_transform = want if _blend >= 1.0 else _from.interpolate_with(want, smoothstep(0.0, 1.0, _blend))


## The living teammate `step` places from `from` in peer id order, 0 if there is none.
func _neighbour(from: int, step: int) -> int:
	var ids: Array = []
	var team := world.teams.team_of(world.local_player.peer_id) if world.local_player else ""
	var own: Array = []
	for p: Player in world.players.values():
		if p.alive and p != world.local_player:
			ids.append(p.peer_id)
			if team != "" and world.teams.team_of(p.peer_id) == team:
				own.append(p.peer_id)
	# Teammates first: another team is watched only with nobody of one's own left.
	if not own.is_empty():
		ids = own
	if ids.is_empty():
		return 0
	ids.sort()
	if from == 0:
		return ids[0]
	if step > 0:
		for id: int in ids:
			if id > from:
				return id
		return ids[0]
	for i in range(ids.size() - 1, -1, -1):
		if ids[i] < from:
			return ids[i]
	return ids[-1]


func _set_target(id: int) -> void:
	if id == target_id:
		return
	target_id = id
	var p: Player = world.players.get(id)
	if p:
		# Behind them, looking where they look.
		yaw = p.yaw if p.is_local or p.snaps.is_empty() else float(p.snaps[-1][2])
		pitch = clampf(p.pitch if p.snaps.is_empty() else float(p.snaps[-1][3]), -0.6, 0.3)
		print("[client] watching %s" % p.player_name)
	target_changed.emit(id)
