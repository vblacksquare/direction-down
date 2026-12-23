class_name PlatformRiders
extends RefCounted
## What else moving platforms take along: the server's enemies stand on them and do not walk through them, and items lying
## on one go with it on both sides.

## A platform's top this much over an enemy's feet is stepped onto, a higher one pushes aside (EnemyWorld.STEP_UP).
const STEP_UP := 1.0

var _movers: Platforms
## Slot -> [generation, platform id, where on it, where it was put].
var _enemies: Dictionary = {}
## Pickup id -> [platform id, where on it].
var _held: Dictionary = {}


func _init(movers: Platforms) -> void:
	_movers = movers


func clear() -> void:
	_enemies.clear()
	_held.clear()


func pack() -> Array:
	return _held.keys().map(func(id: int) -> Array: return [id, _held[id][0], _held[id][1]])


func apply(entries: Array) -> void:
	for e: Array in entries:
		hold(e[0], e[1], e[2])


func hold(pickup: int, platform: int, local: Vector3) -> void:
	_held[pickup] = [platform, local]


func server_tick() -> void:
	_pickups()
	var world := _movers.world
	if world.tick % NetConst.ENEMY_TICK_EVERY == 0 and world.enemies:
		_step_enemies(world.enemies)


## Client: the held items go with their platforms.
func client_tick() -> void:
	_move_pickups()


func _pickups() -> void:
	var world := _movers.world
	for id: int in world.pickups.list:
		if _held.has(id):
			continue
		var entry: Dictionary = world.pickups.list[id]
		# One still flying lands first.
		if float(entry.get("lands_at", 0.0)) > world.run_time:
			continue
		var on := _movers.under(entry.pos, 0.3, 0.0)
		if on < 0:
			continue
		var local := _movers.pose(on).affine_inverse() * (entry.pos as Vector3)
		hold(id, on, local)
		for rp: int in world.ready_peers:
			_movers._s_hold.rpc_id(rp, id, on, local)
	_move_pickups()


func _move_pickups() -> void:
	var list: Dictionary = _movers.world.pickups.list
	for id: int in _held.keys():
		var entry: Dictionary = list.get(id, {})
		var platform: int = _held[id][0]
		if not _movers.list.has(platform):
			_held.erase(id)
			continue
		if entry.is_empty():
			# On a client the item may arrive after the word that it is held.
			if _movers.world.is_server:
				_held.erase(id)
			continue
		entry.pos = (_movers.list[platform].posed as Transform3D) * (_held[id][1] as Vector3)
		if entry.has("node") and is_instance_valid(entry.node):
			entry.node.position = entry.pos


func _step_enemies(enemies: EnemyWorld) -> void:
	for i: int in _enemies.keys():
		var ride: Array = _enemies[i]
		if i >= enemies.size or enemies.alive[i] == 0 or enemies.gen[i] != ride[0] or not _movers.list.has(ride[1]) \
				or enemies.hold_time[i] > 0.0 or enemies.tossed[i] != 0:
			_enemies.erase(i)
			continue
		# Its own walk this step, on top of where the platform has taken its spot.
		var walked: Vector3 = enemies.pos[i] - (ride[3] as Vector3)
		walked.y = 0.0
		var s: Dictionary = _movers.list[ride[1]]
		var at: Vector3 = (s.posed as Transform3D) * (ride[2] as Vector3) + walked
		var local := (s.posed as Transform3D).affine_inverse() * at
		if not Platforms.in_footprint(s, local, 0.1):
			enemies.pos[i] = at
			_enemies.erase(i)
			continue
		_stand(enemies, i, s, local)
	for s: Dictionary in _movers.list.values():
		var reach: float = s.size.length() * 0.5 + 2.0
		var center: Vector3 = (s.posed as Transform3D).origin
		var back := (s.posed as Transform3D).affine_inverse()
		var half: Vector3 = s.size * 0.5
		for i in enemies.size:
			if enemies.alive[i] == 0 or _enemies.has(i):
				continue
			var p := enemies.pos[i]
			if absf(p.x - center.x) > reach or absf(p.z - center.z) > reach:
				continue
			var local := back * p
			var radius := enemies.radius_of(i)
			if not Platforms.in_footprint(s, local, radius) or local.y > half.y + 0.3 \
					or local.y + enemies.height_of(i) <= -half.y:
				continue
			var flies := enemies.defs[enemies.etype[i]].fly_height > 0.0
			if not flies and half.y - local.y <= STEP_UP and enemies.vel[i].y <= 0.0 and enemies.tossed[i] == 0 \
					and Platforms.in_footprint(s, local, 0.1):
				_stand(enemies, i, s, local)
			elif flies and local.y > 0.0:
				enemies.pos[i] = (s.posed as Transform3D) * Vector3(local.x, half.y + 0.1, local.z)
			elif local.y < half.y - 0.05:
				_push_aside(enemies, i, s, local, radius)


func _stand(enemies: EnemyWorld, i: int, s: Dictionary, local: Vector3) -> void:
	local.y = s.size.y * 0.5
	var at: Vector3 = (s.posed as Transform3D) * local
	# Not under the ground, when the platform goes down into it.
	if at.y < _movers.world.level.height_at(at.x, at.z):
		_enemies.erase(i)
		return
	enemies.pos[i] = at
	enemies.vel[i].y = 0.0
	_enemies[i] = [enemies.gen[i], s.id, local, at]


func _push_aside(enemies: EnemyWorld, i: int, s: Dictionary, local: Vector3, radius: float) -> void:
	var level := _movers.world.level
	for side: Vector3 in PlatformRide._sides(s, local, radius + 0.05):
		var at: Vector3 = (s.posed as Transform3D) * side
		if level.height_at(at.x, at.z) <= enemies.pos[i].y + STEP_UP:
			enemies.pos[i] = Vector3(at.x, maxf(enemies.pos[i].y, level.height_at(at.x, at.z)), at.z)
			return
