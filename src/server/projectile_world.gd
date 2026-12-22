class_name ProjectileWorld
extends RefCounted
## Server-side projectiles, kept in packed arrays like EnemyWorld.
##
## Clients get one "proj" event at launch and fly the projectile themselves (ProjectileMotion),
## then a "pend" event where it stopped. A projectile hits the opponents of whoever fired it:
## players for enemies, enemies for players. Invulnerable players (sliding) are flown through.
##
## Mods and items can fire their own: world.projectiles.spawn("id", owner, from, velocity, damage).

const MAX_COUNT := 512
## Longest distance flown in one collision check, metres (keeps fast shots from tunnelling).
const SUBSTEP := 0.5
## Player hit shape: a capsule from feet + PLAYER_LOW to feet + PLAYER_HIGH, PLAYER_RADIUS thick.
const PLAYER_RADIUS := 0.4
const PLAYER_LOW := 0.4
const PLAYER_HIGH := 1.4

var world: World
var defs: Array[ProjectileDef] = []
var type_of: Dictionary = {}
var count := 0
var ptype := PackedInt32Array()
var pid := PackedInt32Array()
var pos := PackedVector3Array()
var vel := PackedVector3Array()
var age := PackedFloat32Array()
var damage := PackedFloat32Array()
## World.encode_ref of the shooter: stays valid (as "none") after it dies.
var owner := PackedInt64Array()
## 1 = fired by a player (hits enemies), 0 = fired by an enemy (hits players).
var by_player := PackedByteArray()
var _next_id := 0


func _init(p_world: World) -> void:
	world = p_world
	defs = ProjectileMotion.type_table()
	for i in defs.size():
		type_of[defs[i].id] = i


## Returns the projectile's network id, or -1 if the type is unknown or the cap is reached.
func spawn(def_id: String, shooter: Dictionary, from: Vector3, velocity: Vector3, p_damage: float) -> int:
	var t: int = type_of.get(def_id, -1)
	if t < 0:
		push_error("[projectiles] unknown projectile '%s'" % def_id)
		return -1
	if count >= MAX_COUNT:
		return -1
	var id := _next_id
	_next_id = (_next_id + 1) % 65536
	ptype.append(t)
	pid.append(id)
	pos.append(from)
	vel.append(velocity)
	age.append(0.0)
	damage.append(p_damage)
	owner.append(world.encode_ref(shooter))
	by_player.append(1 if shooter.get("kind", "") == "player" else 0)
	count += 1
	world.counters.projectiles += 1
	world.push_event(["proj", id, t, from, velocity])
	return id


func clear() -> void:
	ptype.clear()
	pid.clear()
	pos.clear()
	vel.clear()
	age.clear()
	damage.clear()
	owner.clear()
	by_player.clear()
	count = 0


func step(dt: float) -> void:
	var targets := world.alive_player_targets()
	var level := world.level
	var i := 0
	while i < count:
		var def := defs[ptype[i]]
		age[i] += dt
		var steps := maxi(1, ceili(vel[i].length() * dt / SUBSTEP))
		var sdt := dt / steps
		var p := pos[i]
		var v := vel[i]
		var hit := {}
		var ground := false
		for s in steps:
			var m := ProjectileMotion.advance(p, v, def.gravity, sdt)
			p = m[0]
			v = m[1]
			hit = _body_at(i, p, def.radius, targets)
			if not hit.is_empty():
				break
			if ProjectileMotion.blocked(level, p):
				ground = true
				break
		pos[i] = p
		vel[i] = v
		if not hit.is_empty() or ground:
			_impact(i, def, p, hit)
			_remove(i)
		elif age[i] >= def.life:
			world.push_event(["pend", pid[i], p, 0.0])
			_remove(i)
		else:
			i += 1


func _body_at(i: int, p: Vector3, r: float, targets: Array) -> Dictionary:
	if by_player[i] == 0:
		for t: Array in targets:
			var feet: Vector3 = t[1]
			var axis_y := clampf(p.y, feet.y + PLAYER_LOW, feet.y + PLAYER_HIGH)
			var reach := r + PLAYER_RADIUS
			if p.distance_squared_to(Vector3(feet.x, axis_y, feet.z)) <= reach * reach:
				var body := {"kind": "player", "id": t[0]}
				if not world.ref_invulnerable(body):
					return body
		return {}
	for body in FriendlyFire.around(world, world.decode_ref(owner[i]), p, r):
		if not world.ref_invulnerable(body):
			return body
	# Linear scan over enemies: fine while players fire few projectiles. Against each body's own size: the
	# guardian's centre is metres above its feet.
	var enemies := world.enemies
	var best := -1
	var best_gap := 0.0
	for e in enemies.size:
		if enemies.alive[e] == 0:
			continue
		var gap := enemies.center_of(e).distance_to(p) - r - enemies.defs[enemies.etype[e]].radius * 1.2
		if gap <= best_gap:
			best = e
			best_gap = gap
	return {} if best < 0 else {"kind": "enemy", "id": best}


func _impact(i: int, def: ProjectileDef, at: Vector3, hit: Dictionary) -> void:
	var shooter := world.decode_ref(owner[i])
	var ctx := {"world": world, "projectile": def.id, "owner": shooter,
		"target": hit if not hit.is_empty() else {"kind": "none", "id": 0},
		"position": at, "damage": damage[i], "splash": def.splash_radius, "cancel": false}
	Hooks.emit("projectile.hit", ctx)
	world.push_event(["pend", pid[i], at, float(ctx.splash)])
	if ctx.cancel:
		return
	var victims: Array[Dictionary] = []
	if float(ctx.splash) > 0.0:
		victims = _in_radius(at, float(ctx.splash), by_player[i] == 1)
		if by_player[i] == 1:
			victims.append_array(FriendlyFire.around(world, shooter, at, float(ctx.splash)))
		# The body it flew into is hurt even if the splash, measured to its feet, would not reach it.
		if not hit.is_empty() and hit not in victims:
			victims.append(hit)
	elif not hit.is_empty():
		victims.append(hit)
	world.counters.projectile_hits += victims.size()
	for v in victims:
		var res := Combat.deal(world, shooter, v, float(ctx.damage), def.damage_type, 1.0, {"projectile": def.id})
		if def.effect != "" and not res.is_empty() and not res.evaded and not res.killed:
			Effects.apply(world, shooter, v, def.effect, def.effect_duration, 1.0, def.effect_stacks)


func _in_radius(at: Vector3, radius: float, hits_enemies: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if hits_enemies:
		for e in world.enemies.nearest(at, radius, 64):
			out.append({"kind": "enemy", "id": e})
		return out
	for t: Array in world.alive_player_targets():
		var feet: Vector3 = t[1]
		var axis_y := clampf(at.y, feet.y, feet.y + PLAYER_HIGH)
		if at.distance_to(Vector3(feet.x, axis_y, feet.z)) <= radius + PLAYER_RADIUS:
			out.append({"kind": "player", "id": t[0]})
	return out


## Swap-remove: order doesn't matter.
func _remove(i: int) -> void:
	var last := count - 1
	if i != last:
		ptype[i] = ptype[last]
		pid[i] = pid[last]
		pos[i] = pos[last]
		vel[i] = vel[last]
		age[i] = age[last]
		damage[i] = damage[last]
		owner[i] = owner[last]
		by_player[i] = by_player[last]
	ptype.resize(last)
	pid.resize(last)
	pos.resize(last)
	vel.resize(last)
	age.resize(last)
	damage.resize(last)
	owner.resize(last)
	by_player.resize(last)
	count = last
