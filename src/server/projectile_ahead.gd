class_name ProjectileAhead
extends RefCounted
## Server, on more than one core (ServerCores): how the projectiles fly this tick, looked at before they step one after
## another. Most of them meet nothing, and are only put where they get to (ProjectileWorld._fly). One that comes near
## anybody or into the level goes the usual way, step by step, since what it does there is for the hooks and the damage
## to say, in their order.

## With fewer in the air it is not worth it.
const FROM := 8
## Metres. A way that passes somebody this close is left to the usual step, so that rounding decides nothing here.
const SLACK := 0.01
## Whom a shot may hurt, 0 for one that is not looked at (on its way back, or of another side).
const AT_PLAYERS := 1
const AT_ENEMIES := 2
const NOBODY := []

## Where the projectile that flies_on() said yes to gets to.
var at := Vector3.ZERO
var velocity := Vector3.ZERO
var _shots: ProjectileWorld
var _dt := 0.0
## False once something has changed that the look was at.
var _good := false
var _born := 0
## What they flew from, by their place when the tick began (ProjectileWorld.place).
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _gravity := PackedFloat32Array()
var _scale := PackedFloat32Array()
var _kinds := PackedInt32Array()
var _fair := PackedByteArray()
## By type: how wide a projectile is, how wide and tall an enemy.
var _radii := PackedFloat64Array()
var _enemy_radii := PackedFloat64Array()
var _enemy_heights := PackedFloat64Array()
## The players: feet and size.
var _feet := PackedVector3Array()
var _sizes := PackedFloat64Array()
## By the same place: 1 if nothing is in the way, and where that leads.
var _free := PackedByteArray()
var _to := PackedVector3Array()
var _to_vel := PackedVector3Array()


func _init(p_shots: ProjectileWorld) -> void:
	_shots = p_shots


## Looks at all of them, for a step of `dt`. `targets`: World.alive_player_targets().
func look(dt: float, targets: Array) -> void:
	_good = false
	var world := _shots.world
	if _shots.count < FROM or not world.cores.on() or not _simple():
		return
	_dt = dt
	_born = world.enemies.born
	if _shots.by_player.has(1):
		_shots.index_enemies()
	_pos = _shots.pos.duplicate()
	_vel = _shots.vel.duplicate()
	_gravity = _shots.gravity.duplicate()
	_scale = _shots.scale.duplicate()
	_kinds = _shots.ptype.duplicate()
	_fair.resize(_shots.count)
	for i in _shots.count:
		_fair[i] = 0 if _shots.returning[i] == 1 or _shots.team[i] > EnemySides.PLAYERS \
			else (AT_ENEMIES if _shots.by_player[i] == 1 else AT_PLAYERS)
	_radii.clear()
	for def in _shots.defs:
		_radii.append(def.radius)
	_enemy_radii.clear()
	_enemy_heights.clear()
	for def in world.enemies.defs:
		_enemy_radii.append(def.radius)
		_enemy_heights.append(def.height)
	_feet.clear()
	_sizes.clear()
	for t: Array in targets:
		_feet.append(t[1])
		_sizes.append(world.size_of_player(t[0]))
	var parts: Array = []
	parts.resize(world.cores.hands())
	world.cores.split(_shots.count, func(from: int, to: int, hand: int) -> void: parts[hand] = _look(from, to))
	_free.clear()
	_to.clear()
	_to_vel.clear()
	for part: Variant in parts:
		if part != null:
			_free.append_array(part[0])
			_to.append_array(part[1])
			_to_vel.append_array(part[2])
	for i in _shots.count:
		_shots.place[i] = i
	_good = _free.size() == _shots.count


## The ground has changed: what was looked at is no longer true.
func drop() -> void:
	_good = false


## Whether projectile `i` meets nothing this tick; then `at` and `velocity` are where it gets to.
func flies_on(i: int) -> bool:
	if not _good:
		return false
	var k := _shots.place[i]
	if k < 0 or _free[k] == 0:
		return false
	if _shots.world.enemies.born != _born or not _simple():
		_good = false  # somebody new in the way, or a body grown
		return false
	# A hook may have turned it since.
	if _shots.pos[i] != _pos[k] or _shots.vel[i] != _vel[k] or _shots.gravity[i] != _gravity[k] or _shots.scale[i] != _scale[k]:
		return false
	at = _to[k]
	velocity = _to_vel[k]
	return true


## Nobody may be hit but enemies by the players' shots and players by the enemies'. The rest (sides, teams, entities,
## moving platforms) is rare and asks more than numbers.
func _simple() -> bool:
	var world := _shots.world
	return not world.friendly_fire and not world.teams.active and world.entities.targetable == 0 \
		and world.enemies.sides.sided == 0 and world.level.movers == null


## On any thread: [free, where to, velocity then] of the projectiles from .. to - 1, by the sums of ProjectileWorld._fly
## and ProjectileMotion, written out: threads that call the same functions all the time wait for each other. Where in
## doubt a way is not free.
func _look(from: int, to: int) -> Array:
	var free := PackedByteArray()
	var ends := PackedVector3Array()
	var ways := PackedVector3Array()
	var level := _shots.world.level
	var heights := level.heights
	var side := level._hsize
	var half := level.outer_half
	var roofed := not level.roofs.is_empty()
	# The vault of a cave, written out too (Level.in_roof).
	var vault := level.vault
	var vaulted := not vault.is_empty()
	var enemies := _shots.world.enemies
	var enemy_pos := enemies.pos
	var types := enemies.etype
	var grown := enemies.body_scale
	var widest := enemies.max_radius * EnemyBody.THICK + 0.01
	var near := _shots.near
	var cell := ProjectileWorld.INDEX_CELL
	var starts := _pos
	var speeds := _vel
	var pulls := _gravity
	var scales := _scale
	var kinds := _kinds
	var fair := _fair
	var radii := _radii
	var enemy_radii := _enemy_radii
	var enemy_heights := _enemy_heights
	var feet := _feet
	var sizes := _sizes
	# Those that lie stretched out, two ends each: a shot near one is left to ProjectileWorld.
	var lying := PackedVector3Array()
	var thick := PackedFloat32Array()
	for laid: EnemyBody.Laid in enemies.laid.values():
		lying.append(laid.from)
		lying.append(laid.to)
		thick.append(laid.thick)
	for i in range(from, to):
		var p := starts[i]
		var v := speeds[i]
		var open := fair[i] != 0
		var steps := maxi(1, ceili(v.length() * _dt / ProjectileWorld.SUBSTEP)) if open else 0
		var sdt := _dt / maxi(steps, 1)
		var r := radii[kinds[i]] * scales[i]
		var far := r + widest
		for s in steps:
			var then := Vector3(v.x, v.y - pulls[i] * sdt, v.z)
			p = p + (v + then) * 0.5 * sdt
			v = then
			var cx := floori((p.x + half) / Level.HCELL)
			var cz := floori((p.z + half) / Level.HCELL)
			if cx < 0 or cz < 0 or cx >= side or cz >= side or p.y <= heights[cz * side + cx] \
					or (vaulted and p.y >= vault[cz * side + cx]) or (roofed and level.in_roof(p)):
				open = false
			elif fair[i] == AT_PLAYERS:
				for k in feet.size():
					var at_feet := feet[k]
					var size := sizes[k]
					var axis_y := clampf(p.y, at_feet.y + ProjectileWorld.PLAYER_LOW * size, at_feet.y + ProjectileWorld.PLAYER_HIGH * size)
					if p.distance_to(Vector3(at_feet.x, axis_y, at_feet.z)) <= r + ProjectileWorld.PLAYER_RADIUS * size + SLACK:
						open = false
						break
			else:
				for k in thick.size():
					if Geometry3D.get_closest_point_to_segment(p, lying[k * 2], lying[k * 2 + 1]).distance_to(p) <= r + thick[k] + SLACK:
						open = false
				for z in range(floori((p.z - far) / cell), floori((p.z + far) / cell) + 1):
					for x in range(floori((p.x - far) / cell), floori((p.x + far) / cell) + 1):
						for e: int in near.get(z * ProjectileWorld.INDEX_ROW + x, NOBODY):
							var q := enemy_pos[e]
							if absf(q.x - p.x) > far or absf(q.z - p.z) > far:
								continue
							# EnemyBody.core: the point of its axis at the shot's height.
							var wide := enemy_radii[types[e]] * grown[e] * EnemyBody.THICK
							var tall := enemy_heights[types[e]] * grown[e] * 0.5
							var room := maxf(tall - wide, 0.0)
							var y := clampf(p.y, q.y + tall - room, q.y + tall + room)
							if p.distance_to(Vector3(q.x, y, q.z)) <= r + wide + SLACK:
								open = false
			if not open:
				break
		free.append(1 if open else 0)
		ends.append(p)
		ways.append(v)
	return [free, ends, ways]
