class_name EnemyShoves
extends RefCounted
## Server: what blows do to enemies besides damage (EnemyWorld.shoves). Weight against weight: a push is
## divided by the body's mass (EnemyDef.mass), so spiders fly and golems hardly notice; bosses are never
## moved. A heavy enough blow lifts a light body off its feet (EnemyWorld.BLOWN) and breaks off the attack of a
## light one that is neither elite nor boss, each no more often than every LAUNCH_GAP and INTERRUPT_GAP
## seconds, so a crowd cannot be held in the air. Whoever is thrown down from a height or against a wall takes
## a little. Numbers are placeholders until balancing.

## What a body as big as this (metres) and smaller weighs when its definition says nothing: 1.
const UNIT_RADIUS := 0.55
## Bodies up to this mass are light: a heavy blow lifts them and interrupts their attack.
const LIGHT_MASS := 2.5
## Seconds after being lifted or interrupted until the same can happen again.
const LAUNCH_GAP := 2.5
const INTERRUPT_GAP := 3.0
## The least upward speed (m/s) that lifts a body; less only pushes it along the ground.
const LIFT_MIN := 2.0
## No push adds up to more speed than this, m/s.
const MAX_SPEED := 11.0
## Seconds a body that was lifted takes to get up (EnemyWorld.toss takes TOSS_STAGGER).
const LAND_STAGGER := 0.15
## A push slides a body about its speed times this many seconds (EnemyWorld._walk eases it off).
const SLIDE_SECONDS := 0.125
## A slide that would end this much lower than it began throws the body off the edge.
const LEDGE_DROP := 1.5
## Against a wall at this speed or faster: WALL_DAMAGE, a share of full health.
const WALL_SPEED := 4.0
const WALL_DAMAGE := 0.05
## A fall beyond SAFE_FALL metres takes FALL_DAMAGE of full health for every further metre, FALL_MOST at most.
const SAFE_FALL := 2.0
const FALL_DAMAGE := 0.05
const FALL_MOST := 0.25

var enemies: EnemyWorld
## slot -> {"gen", "launch_at", "interrupt_at": times of EnemyWorld's clock when it may happen again,
## "by": peer of whoever pushed it last, "top": the highest it has been on this flight, "walled": bool}
var _state: Dictionary = {}


func _init(p_enemies: EnemyWorld) -> void:
	enemies = p_enemies


func forget(i: int) -> void:
	_state.erase(i)


## How hard enemy i is to move: 1 a spider; INF for a boss.
func mass_of(i: int) -> float:
	var def := enemies.defs[enemies.etype[i]]
	if not def.boss.is_empty():
		return INF
	var size := enemies.scale_of(i)
	if def.mass > 0.0:
		return def.mass * size * size
	var wide := enemies.radius_of(i) / UNIT_RADIUS
	return maxf(wide * wide, 1.0)


## Whether a blow may break off what enemy i is doing or lift it: light, and neither elite nor boss.
func light(i: int) -> bool:
	return enemies.elite[i] == 0 and enemies.defs[enemies.etype[i]].boss.is_empty() and mass_of(i) <= LIGHT_MASS


## The share of a push that moves enemy i: its mass and control resistance against it, and the "knockback" dial.
func give(i: int) -> float:
	var resist := clampf(float(enemies.stats[i]["control_resist"]) / 100.0, 0.0, 1.0)
	return Dials.of("knockback") * (1.0 - resist) / mass_of(i)


## Combat.deal's: a direct hit on enemy i. Pushes it, and returns the code of the blow for the "dmg" event
## (Impact), 0 for one that says nothing.
func hit(attacker: Dictionary, i: int, ctx: Dictionary) -> int:
	var tags: Dictionary = ctx.tags
	if tags.get("impact_done", false) or tags.get("slam", false):
		return 0
	var profile := Impact.of(tags)
	var flags := Impact.MELEE if tags.get("melee", false) else 0
	if ctx.killed:
		return Impact.code(profile, flags)
	var world := enemies.world
	var dir: Vector3 = tags.get("dir", Vector3.ZERO)
	if dir == Vector3.ZERO and attacker.get("kind", "none") != "none" and world.ref_alive(attacker):
		dir = enemies.pos[i] - world.ref_pos(attacker)
	dir.y = 0.0
	dir = dir.normalized()
	var about := {"world": world, "enemy": i, "attacker": attacker, "dir": dir, "push": profile.push,
		"lift": profile.lift, "force": profile.force, "interrupt": profile.interrupt, "tags": tags, "cancel": false}
	if Hooks.has_handlers("enemy.push"):
		Hooks.emit("enemy.push", about)
		if about.cancel:
			return Impact.code(profile, flags)
	var peer: int = attacker.id if attacker.get("kind") == "player" else 0
	if about.interrupt and interrupt(i):
		flags |= Impact.INTERRUPTED
	if (float(about.push) > 0.0 or float(about.lift) > 0.0) and push(i, about.dir, about.push, about.lift, peer):
		flags |= Impact.LAUNCHED
	return Impact.code(profile, flags)


## Breaks off the basic attack a light enemy is winding up, if it has not been broken off just now.
func interrupt(i: int) -> bool:
	if enemies.strike_wait[i] < 0.0 or not light(i):
		return false
	var state := _of(i)
	if enemies.clock() < float(state.interrupt_at):
		return false
	state.interrupt_at = enemies.clock() + INTERRUPT_GAP
	enemies.strike_wait[i] = -1.0
	return true


## Pushes enemy i along `dir` (level, length 1) with `along` m/s and lifts it with `up` m/s, both before its
## mass. peer: whose blow it is (it gets the kill if a wall or the fall finishes it). True if it left the ground.
func push(i: int, dir: Vector3, along: float, up: float, peer: int = 0) -> bool:
	if enemies.alive[i] == 0 or enemies.appearing[i] > 0.0 or enemies.hold_time[i] > 0.0 or enemies.tossed[i] != 0:
		return false
	var share := give(i)
	var speed := minf(along * share, MAX_SPEED)
	var lift := minf(up * share, MAX_SPEED)
	if speed < 0.2 and lift < LIFT_MIN:
		return false
	var def := enemies.defs[enemies.etype[i]]
	var level := enemies.world.level
	var p := enemies.pos[i]
	var v := enemies.vel[i] + dir * speed
	var flat := Vector2(v.x, v.z).limit_length(MAX_SPEED)
	# Not into the fog past the border: what would carry it further out is taken away.
	var ahead := p + Vector3(flat.x, 0.0, flat.y) * 0.5
	if level.distance_outside(ahead) > level.distance_outside(p):
		if absf(ahead.x) > level.map_half:
			flat.x = 0.0
		if absf(ahead.z) > level.map_half:
			flat.y = 0.0
	var state := _of(i)
	state.by = peer
	var end := p + Vector3(flat.x, 0.0, flat.y) * SLIDE_SECONDS
	var drop := 0.0 if def.fly_height > 0.0 else p.y - level.height_at(end.x, end.z)
	var may_launch := light(i) and def.fly_height <= 0.0 and enemies.clock() >= float(state.launch_at)
	if may_launch and (lift >= LIFT_MIN or drop >= LEDGE_DROP):
		state.launch_at = enemies.clock() + LAUNCH_GAP
		state.top = p.y
		state.walled = false
		enemies.launch_blown(i, Vector3(flat.x, maxf(lift, LIFT_MIN), flat.y))
		return true
	enemies.shoved[i] = EnemyWorld.SHOVED_TIME
	enemies.vel[i] = Vector3(flat.x, enemies.vel[i].y, flat.y)
	enemies.wake(i)
	# Against a wall: a slide is short, so it is judged at once.
	if def.fly_height <= 0.0 and not def.climbs and flat.length() >= WALL_SPEED \
			and level.height_at(end.x, end.z) - p.y > EnemyWorld.STEP_UP and enemies.clock() >= float(state.launch_at):
		state.launch_at = enemies.clock() + LAUNCH_GAP
		_slam(i, WALL_DAMAGE)
	return false


## EnemyWorld's, during a flight begun by push(): where it is now.
func flying(i: int, at: Vector3) -> void:
	var state: Variant = _state.get(i)
	if state != null:
		state.top = maxf(float(state.top), at.y)


## ... it met a wall at `speed` m/s.
func walled(i: int, speed: float) -> void:
	var state: Variant = _state.get(i)
	if state != null and not state.walled and speed >= WALL_SPEED:
		state.walled = true
		_slam(i, WALL_DAMAGE)


## ... it came down at `at`.
func landed(i: int, at: Vector3) -> void:
	var state: Variant = _state.get(i)
	if state == null:
		return
	var fall := float(state.top) - at.y - SAFE_FALL
	if fall > 0.0:
		_slam(i, minf(fall * FALL_DAMAGE, FALL_MOST))


func _slam(i: int, share: float) -> void:
	var world := enemies.world
	var peer := int(_of(i).by)
	var attacker := {"kind": "player", "id": peer} if world.players.has(peer) else {"kind": "none"}
	Combat.deal(world, attacker, {"kind": "enemy", "id": i}, enemies.max_hp[i] * share, "pure", 0.0, {"slam": true})


func _of(i: int) -> Dictionary:
	var state: Variant = _state.get(i)
	if state == null or state.gen != enemies.gen[i]:
		state = {"gen": enemies.gen[i], "launch_at": 0.0, "interrupt_at": 0.0, "by": 0, "top": enemies.pos[i].y,
			"walled": false}
		_state[i] = state
	return state
