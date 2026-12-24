class_name EnemyHunt
extends RefCounted
## How a melee climber gets at a player that cannot be walked to: hanging on a wall (as the Walker does), in the air,
## under an overhang, or perched high. Where it wants to go is decided here (plan); its body is moved as any climber's by
## EnemyWorld, except while it clings beside its prey (cling) or leaps at it (fly).
##
## Not all of a pack goes up: the "enemy_climb_share" rule says how many of them do, the rest wait at the foot. One above
## its prey drops onto it. How far one leaps is EnemyDef.pounce.

## What the player is: within walking reach; hanging by a wall; hanging by nothing; perched high on something; under
## an overhang, which the height map knows only the top of.
enum Prey { STANDING, ON_WALL, IN_AIR, PERCHED, UNDER }
## What the enemy does about it: its own way; straight at it, whatever the path says; stays at the foot; clings to the
## wall by its prey.
enum Way { GO, STRAIGHT, WAIT, CLING }

## A player whose feet are this far over the ground below does not stand on it, metres.
const HANG := 1.2
## For one under an overhang, which the path goes round, a climber heads straight from this near, flat metres.
const HEAD_IN := 20.0
## One this far over the ground that far round it is perched.
const PERCH := 3.0
const PERCH_OUT: Array[float] = [1.5, 3.0]
## How near the wall under its prey a climber is before it goes up to cling, flat metres, how far along the wall one
## already on it keeps to it, and how far below its prey it stops.
const NEAR := 1.6
const ALONG := 8.0
const CLING_BELOW := 0.1
## One that waits comes this near, flat metres.
const WAIT_NEAR := 3.5
## A leap: its speed along the way (m/s), the shortest and longest it lasts, and seconds before the next.
const LEAP_SPEED := 9.0
const LEAP_MIN := 0.35
const LEAP_MAX := 0.9
## It always springs up this fast at least (m/s), so that one dropping off a top clears its rim.
const LEAP_UP := 3.0
const LEAP_PAUSE := 3.0
const AROUND: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0),
	Vector2(0.707, 0.707), Vector2(-0.707, 0.707), Vector2(0.707, -0.707), Vector2(-0.707, -0.707)]

## Per enemy slot: seconds of a leap left (0: not leaping), whether it is or was last under an overhang, and when (the
## enemies' clock) it may leap again.
var flight := PackedFloat64Array()
var under := PackedByteArray()
var _leap_at := PackedFloat64Array()
## The players (peer -> true) that are not simply walked to, found once a step (look). A climber with any other has
## nothing to plan unless it is high above it, so a level fight costs nothing here.
var off_ground := {}
## What plan() found: the way to its prey, and the direction of the wall it clings to.
var wall := Vector2.ZERO

var _world: World
var _enemies: EnemyWorld
## peer -> [Prey, wall direction], as of this step.
var _prey := {}


func _init(world: World, enemies: EnemyWorld) -> void:
	_world = world
	_enemies = enemies


func add_slot() -> void:
	flight.append(0.0)
	under.append(0)
	_leap_at.append(0.0)


func reset(i: int) -> void:
	flight[i] = 0.0
	under[i] = 0
	_leap_at[i] = 0.0


## Looks at every player [peer, position] at the start of a step.
func look(targets: Array) -> void:
	_prey.clear()
	off_ground.clear()
	for t: Array in targets:
		var found := _look_at(t[1])
		_prey[t[0]] = found
		if found[0] != Prey.STANDING:
			off_ground[t[0]] = true


## Whether enemy i is one of those that go up after their prey.
func hunts(i: int) -> bool:
	return fposmod((i + 1) * 0.618034 + _enemies.gen[i] * 0.381966, 1.0) < Dials.of("enemy_climb_share")


## What enemy i, at `p`, does about a player `peer` at `at`. `reach_y`: how far up and down it bites. It may start a
## leap (then flight[i] is above 0).
func plan(i: int, def: EnemyDef, p: Vector3, peer: int, at: Vector3, reach_y: float) -> Way:
	var prey: Array = _prey.get(peer, [])
	if prey.is_empty():
		return Way.GO
	var up := at.y - p.y
	var dist := Vector2(at.x - p.x, at.z - p.z).length()
	var ready := def.pounce > 0.0 and dist <= def.pounce and _enemies._clock >= _leap_at[i] \
			and _enemies.attack_cd[i] <= 0.0 and _enemies.strike_wait[i] < 0.0
	if prey[0] == Prey.UNDER:
		# Got at only from below what is over it, by leaping in under it; over the top there is no way down to it.
		if def.pounce <= 0.0 or up > def.pounce or p.y > _world.level.height_at(at.x, at.z) - 0.5:
			return Way.GO
		# All go in after one that could be walked to; after one hanging there, those that hunt.
		if ready and (up < reach_y or hunts(i)) and (under[i] == 0 or up >= reach_y * 0.5):
			_leap(i, def, p, peer, at)
			return Way.GO
		if under[i] == 0 and dist <= def.pounce:
			return Way.WAIT
		return Way.STRAIGHT if dist <= HEAD_IN else Way.GO
	# Down onto one below it, or at one that hangs within its leap.
	if ready and (-up >= reach_y
			or (prey[0] == Prey.IN_AIR and up >= reach_y * 0.5 and up <= def.pounce and hunts(i))):
		_leap(i, def, p, peer, at)
		return Way.GO
	if prey[0] == Prey.STANDING:
		return Way.GO
	if up > reach_y and not hunts(i):
		return Way.WAIT
	wall = prey[1]
	if prey[0] == Prey.ON_WALL and dist <= ALONG and hunts(i) and _at_the_wall(p, at, dist):
		return Way.CLING
	return Way.GO  # gdlint: ignore=max-returns


## Whether it goes by the wall from here: at its foot under the prey, or up on it already.
func _at_the_wall(p: Vector3, at: Vector3, dist: float) -> bool:
	var level := _world.level
	if dist <= NEAR and level.height_at(p.x + wall.x, p.z + wall.y) > at.y - EnemyWorld.STEP_UP:
		return true
	return p.y > level.height_at(p.x, p.z) + EnemyWorld.STEP_UP \
			and level.height_at(p.x + wall.x * Level.HCELL, p.z + wall.y * Level.HCELL) > p.y


## Whether one that waits at the foot stays where it is rather than goes on `toward` its prey `dist` flat metres off.
func stays(p: Vector3, toward: Vector3, dist: float) -> bool:
	return dist <= WAIT_NEAR or _world.level.height_at(p.x + toward.x, p.z + toward.z) > p.y + EnemyWorld.STEP_UP


## [Prey, the direction of the wall it hangs by] for a player at `at`.
func _look_at(at: Vector3) -> Array:
	var level := _world.level
	var ground := level.height_at(at.x, at.z)
	var out := [Prey.STANDING, Vector2.ZERO]
	if at.y < ground - 0.5:
		out[0] = Prey.UNDER
	elif at.y - ground > HANG:
		out[0] = Prey.IN_AIR
		# A wall beside it that reaches it: the nearest, along x or z first.
		for r: float in [0.75, 1.25]:
			for d in AROUND:
				var x := at.x + d.x * r
				var z := at.z + d.y * r
				# (Not the wall round the level, which the height map puts outside the square.)
				if level.height_at(x, z) >= at.y - 0.3 and maxf(absf(x), absf(z)) < level.outer_half:
					out = [Prey.ON_WALL, d]
					break
			if out[0] == Prey.ON_WALL:
				break
	else:
		for r in PERCH_OUT:
			for d in AROUND:
				if at.y - level.height_at(at.x + d.x * r, at.z + d.y * r) > PERCH:
					out[0] = Prey.PERCHED
	return out


## The leap at a player: a throw that arrives where it is now, biting on the way in.
func _leap(i: int, def: EnemyDef, p: Vector3, peer: int, at: Vector3) -> void:
	var to := at - p
	var t := clampf(to.length() / LEAP_SPEED, LEAP_MIN, LEAP_MAX)
	var pull := EnemyWorld.GRAVITY * Dials.of("gravity")
	var rise := to.y / t + 0.5 * pull * t
	if rise < LEAP_UP and pull > 0.0:
		rise = LEAP_UP
		t = (rise + sqrt(maxf(rise * rise - 2.0 * pull * to.y, 0.0))) / pull
	_enemies.vel[i] = Vector3(to.x / t, rise, to.z / t)
	flight[i] = t * 2.0
	under[i] = 1 if _world.level.height_at(at.x, at.z) > at.y + 0.5 else 0
	_leap_at[i] = _enemies._clock + LEAP_PAUSE
	_enemies.attack_cd[i] = def.attack_cooldown
	_enemies.attack_count[i] = (_enemies.attack_count[i] + 1) % 256
	_enemies.strike_peer[i] = peer
	_enemies.strike_at[i] = at
	_enemies.strike_wait[i] = t * 0.9
	if to.x != 0.0 or to.z != 0.0:
		_enemies.yaw[i] = atan2(-to.x, -to.z)


## One step of a leap: thrown, stopped by a wall (but not by an overhang it leaps in under), down when it lands.
func fly(i: int, p: Vector3, dt: float) -> void:
	var level := _world.level
	var v := _enemies.vel[i]
	v.y -= EnemyWorld.GRAVITY * Dials.of("gravity") * dt
	var np := p + v * dt
	var floor_y := level.height_at(np.x, np.z)
	if under[i] == 1 and floor_y > np.y:
		floor_y = level.layout.terrain_at(np.x, np.z)
	elif floor_y > np.y + EnemyWorld.STEP_UP:
		np.x = p.x
		np.z = p.z
		v.x = 0.0
		v.z = 0.0
		floor_y = level.height_at(p.x, p.z)
	flight[i] -= dt
	if np.y <= floor_y:
		np.y = floor_y
		v = Vector3.ZERO
		flight[i] = 0.0
	elif flight[i] <= 0.0:
		flight[i] = 0.0
	_enemies.pos[i] = np
	_enemies.vel[i] = v


## One step on the wall beside its prey: along it to the player, up or down it to just under its feet, and there it
## stays, facing the wall.
func cling(i: int, p: Vector3, at: Vector3, pace: float, dt: float) -> void:
	var level := _world.level
	var side := Vector2(-wall.y, wall.x)
	var along := clampf(Vector2(at.x - p.x, at.z - p.z).dot(side), -pace * dt, pace * dt)
	var x := p.x + side.x * along
	var z := p.z + side.y * along
	if level.height_at(x, z) > p.y + EnemyWorld.STEP_UP:
		x = p.x
		z = p.z
	var here := level.height_at(x, z)
	var face := level.height_at(x + wall.x * Level.HCELL, z + wall.y * Level.HCELL)
	if face <= here + EnemyWorld.STEP_UP:  # not against it yet
		var nx := x + wall.x * pace * dt
		var nz := z + wall.y * pace * dt
		if level.height_at(nx, nz) <= p.y + EnemyWorld.STEP_UP:
			x = nx
			z = nz
			face = level.height_at(x + wall.x * Level.HCELL, z + wall.y * Level.HCELL)
	var want := maxf(minf(at.y - CLING_BELOW, face), level.height_at(x, z))
	var np := _enemies._along_face(Vector3(x, p.y, z), move_toward(p.y, want, pace * dt), wall)
	_enemies.pos[i] = np
	_enemies.vel[i] = (np - p) / maxf(dt, 0.001)
	_enemies.yaw[i] = atan2(-wall.x, -wall.y)


## A climber that leapt in under an overhang walks the ground there, not the top of what is over it. False: it is out.
func walk_under(i: int, p: Vector3, np: Vector3, hv: Vector2) -> bool:
	if under[i] == 0:
		return false
	var level := _world.level
	if level.height_at(p.x, p.z) <= p.y + EnemyWorld.STEP_UP:
		under[i] = 0
		return false
	np.y = level.layout.terrain_at(np.x, np.z)
	_enemies.pos[i] = np
	_enemies.vel[i] = Vector3(hv.x, 0.0, hv.y)
	if hv.length_squared() > 0.01:
		_enemies.yaw[i] = atan2(-hv.x, -hv.y)
	return true
