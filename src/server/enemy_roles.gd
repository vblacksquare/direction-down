class_name EnemyRoles
extends RefCounted
## Server: what some enemies do for the others, as data of their definition (EnemyDef).
##
## A guard (EnemyDef.guard) holds a shield in front of it: a direct hit of a player that comes from its front, at
## it or at an enemy close behind it, loses part of its damage. The shield turns with the guard, so hits from the
## side or behind are whole. Damage over time and what hits nobody in particular are never stopped, nor is a
## stunned or flung guard's cover worth anything.
##
## An aura (EnemyDef.aura) is a pulse every few seconds: the enemies round its owner are healed and given an effect.
##
## Water (EnemyDef.water): an enemy standing in it, or anywhere while the sea is coming and in, is under the effect named
## there, so that it is seen what the sea does to it.
##
## Hooks: "enemy.guard" (ctx.reduction, ctx.cancel), "enemy.aura" (ctx.targets, ctx.cancel).

## A shield covers enemies whose middle is no higher than this over the guard's head.
const COVER_ABOVE := 0.6
## The guard itself is covered this far ahead of its middle and behind it, metres.
const SELF_DEPTH := 0.4
## Seconds between two sparks of one shield.
const SPARK_EVERY := 0.15
## Seconds between two looks at who stands in water, and how long the effect it gives holds.
const SOAK_EVERY := 0.4
const SOAKED := 0.8

var world: World
## slot -> its generation, for the living enemies with a guard or an aura (dead ones are dropped when met).
var guards: Dictionary = {}
var auras: Dictionary = {}
var swimmers: Dictionary = {}
var _soak := 0.0
## slot -> seconds until its aura pulses, and until its shield may spark again.
var _wait: Dictionary = {}
var _spark: Dictionary = {}
var _clock := 0.0


func _init(p_world: World) -> void:
	world = p_world


## Looks at a new enemy.
func watch(slot: int) -> void:
	var e := world.enemies
	var def := e.defs[e.etype[slot]]
	guards.erase(slot)
	auras.erase(slot)
	swimmers.erase(slot)
	if str(def.water.get("effect", "")) != "":
		swimmers[slot] = e.gen[slot]
	if not def.guard.is_empty():
		guards[slot] = e.gen[slot]
		_spark[slot] = 0.0
	if not def.aura.is_empty():
		auras[slot] = e.gen[slot]
		# Not all of them at once.
		_wait[slot] = float(def.aura.get("every", 4.0)) * (0.5 + world.rng.randf() * 0.5)


func clear() -> void:
	guards.clear()
	auras.clear()
	swimmers.clear()
	_wait.clear()
	_spark.clear()


func step(dt: float) -> void:
	_clock += dt
	var e := world.enemies
	_soak -= dt
	if _soak <= 0.0 and not swimmers.is_empty():
		_soak = SOAK_EVERY
		_soak_all()
	for slot: int in auras.keys():
		if e.alive[slot] == 0 or e.gen[slot] != auras[slot]:
			auras.erase(slot)
			continue
		_wait[slot] -= dt * e.time_of(slot) * e.fx_attack[slot]
		# A guard of a sleeping camp keeps quiet too.
		if _wait[slot] > 0.0 or e.fx_stun[slot] == 1 or e.appearing[slot] > 0.0 or e.hold_time[slot] > 0.0 or e.tossed[slot] != 0 \
				or e.posts.has(slot):
			continue
		var aura := e.defs[e.etype[slot]].aura
		_wait[slot] = float(aura.get("every", 4.0))
		_pulse(slot, aura)


## Who stands in water, or has the sea on its side, is under its water effect.
func _soak_all() -> void:
	var e := world.enemies
	var tide: LevelTide = world.level.tide
	var coming := tide != null and tide.phase in [TideClock.RISING, TideClock.HIGH]
	for slot: int in swimmers.keys():
		if e.alive[slot] == 0 or e.gen[slot] != swimmers[slot]:
			swimmers.erase(slot)
			continue
		var water := e.defs[e.etype[slot]].water
		if (coming and water.get("tide", false)) or e.wet_at(e.pos[slot]):
			Effects.apply(world, {"kind": "enemy", "id": slot}, {"kind": "enemy", "id": slot}, str(water.effect), SOAKED)


func _pulse(slot: int, aura: Dictionary) -> void:
	var e := world.enemies
	var radius := float(aura.get("radius", 8.0))
	# Those with an aura of their own are left out: a knot of bearers would keep itself alive.
	var targets := Array(e.nearest(e.pos[slot], radius, int(aura.get("count", 12)) + auras.size(), [slot], true)).filter(
		func(i: int) -> bool: return not auras.has(i) and e.defs[e.etype[i]].boss.is_empty() and not e.sides.opposed(slot, i))
	targets.resize(mini(targets.size(), int(aura.get("count", 12))))
	var ctx := {"world": world, "enemy": slot, "targets": targets, "cancel": false}
	Hooks.emit("enemy.aura", ctx)
	if ctx.cancel or (ctx.targets as Array).is_empty():
		return
	var heal := float(aura.get("heal", 0.0))
	var effect := str(aura.get("effect", ""))
	for i: int in ctx.targets:
		if e.alive[i] == 0:
			continue
		var ref := {"kind": "enemy", "id": i}
		if heal > 0.0 and e.hp[i] < e.max_hp[i]:
			world.ref_heal(ref, e.max_hp[i] * heal, {"kind": "enemy", "id": slot})
		if effect != "":
			Effects.apply(world, {"kind": "enemy", "id": slot}, ref, effect, float(aura.get("duration", -1.0)))
	# Clients play the attack animation: the banner is struck on the ground.
	e.attack_count[slot] = (e.attack_count[slot] + 1) % 256
	e.rooted[slot] = maxf(e.rooted[slot], float(aura.get("rooted", 0.6)))
	var sound := str(aura.get("sound", ""))
	if sound != "":
		world.push_event(["bosssfx", sound, e.center_of(slot)])
	var vfx := str(aura.get("vfx", ""))
	if vfx != "":
		var args: Dictionary = {"radius": radius}.merged(aura.get("look", {}))
		world.push_event(["vfx", vfx, e.pos[slot], args])


## Takes off ctx.amount (Combat.deal) what a shield stops of this hit.
func guard(ctx: Dictionary) -> void:
	if guards.is_empty():
		return
	var target: int = ctx.target.id
	var e := world.enemies
	var from := world.ref_pos(ctx.attacker)
	var at := e.pos[target]
	for slot: int in guards.keys():
		if e.alive[slot] == 0 or e.gen[slot] != int(guards[slot]):
			guards.erase(slot)
			continue
		var shield := e.defs[e.etype[slot]].guard
		if e.sides.opposed(slot, target) or e.fx_stun[slot] == 1 or e.appearing[slot] > 0.0 or e.tossed[slot] != 0 \
				or e.hold_time[slot] > 0.0 \
				or not covers(slot, shield, from, at, target == slot):
			continue
		var stop := {"world": world, "enemy": slot, "target": target, "attacker": ctx.attacker,
			"reduction": float(shield.get("reduction", 0.75)), "cancel": false}
		Hooks.emit("enemy.guard", stop)
		if stop.cancel:
			continue
		ctx.amount *= 1.0 - clampf(float(stop.reduction), 0.0, 1.0)
		ctx.guarded = slot
		_clank(slot, shield, from)
		return


## Whether the shield of enemy `slot` stands between a hit from `from` and an enemy at `at` (`own`: the guard itself).
func covers(slot: int, shield: Dictionary, from: Vector3, at: Vector3, own: bool) -> bool:
	var e := world.enemies
	var here := e.pos[slot]
	var ahead3 := PlayerMotor.aim_dir(e.yaw[slot], 0.0)
	var ahead := Vector2(ahead3.x, ahead3.z).normalized()
	var to_from := Vector2(from.x - here.x, from.z - here.z)
	var front := ahead.dot(to_from)
	if front <= 0.0:
		return false
	if own:
		return absf(ahead.angle_to(to_from)) <= deg_to_rad(float(shield.get("angle", 70.0)))
	if at.y - here.y > e.height_of(slot) + COVER_ABOVE:
		return false
	var to_at := Vector2(at.x - here.x, at.z - here.z)
	var behind := -ahead.dot(to_at)
	var big := e.scale_of(slot)
	if behind < SELF_DEPTH or behind > float(shield.get("reach", 4.0)) * big:
		return false
	# Where the line of the hit crosses the shield's plane.
	var cross := to_from.lerp(to_at, front / (front + behind))
	return absf(ahead.orthogonal().dot(cross)) <= float(shield.get("width", 3.0)) * 0.5 * big


func _clank(slot: int, shield: Dictionary, from: Vector3) -> void:
	if _clock - float(_spark.get(slot, 0.0)) < SPARK_EVERY:
		return
	_spark[slot] = _clock
	var e := world.enemies
	var at := e.center_of(slot)
	var out := from - at
	out.y = 0.0
	at += out.normalized() * e.radius_of(slot)
	var sound := str(shield.get("sound", ""))
	if sound != "":
		world.push_event(["bosssfx", sound, at])
	var vfx := str(shield.get("vfx", ""))
	if vfx != "":
		world.push_event(["vfx", vfx, at, shield.get("look", {})])


## The nearest living guard within `reach` metres of `p` that is not `but`, -1 for none: for those who shelter.
func guard_near(p: Vector3, reach: float, but: int = -1) -> int:
	var e := world.enemies
	var best := -1
	var best_d2 := reach * reach
	for slot: int in guards:
		if slot == but or e.alive[slot] == 0 or e.gen[slot] != int(guards[slot]):
			continue
		var d2 := e.pos[slot].distance_squared_to(p)
		if d2 < best_d2:
			best_d2 = d2
			best = slot
	return best
