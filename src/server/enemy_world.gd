class_name EnemyWorld
extends RefCounted
## Server-side enemy simulation. Enemies are rows in packed arrays, not scene nodes:
## one loop per tick updates all of them, and the network sends them as one compact byte buffer.
## The hot loop is kept inside this class so it can move to Rust (gdext) later
## without touching the rest of the game.
##
## Movement uses the level height map instead of physics rays: low ledges are climbed,
## walls block and the enemy slides along them. Enemies far from every player think less often.
## Ranged enemies keep their distance and fire projectiles (ProjectileWorld); flyers hold a height
## above the ground and rise over walls; climbers walk up and down walls of any height.
## An attack lands when its animation strikes: an animated model's socket says when, and where a
## projectile leaves from (EnemyAnim.attack_socket).
## Not yet: swarms with shared pathfinding (flow fields), so enemies can still get stuck in corners.

## Neighbour grid cell, metres.
const CELL := 1.0
## Highest ledge a ground enemy steps onto.
const STEP_UP := 0.7
const GRAVITY := 20.0
## Beyond this distance from the nearest player an enemy updates every LOD_EVERY ticks.
const FAR := 45.0
const LOD_EVERY := 3
## Separation looks at no more than this many neighbours (keeps dense crowds linear).
const MAX_NEIGHBORS := 8
## Ranged enemies: how far off their preferred range they may drift, metres; how hard they circle
## the target; how often they switch the circling direction; and how soon they look for a shot
## again when they had none.
const RANGE_SLACK := 1.5
const STRAFE := 0.5
const STRAFE_SWITCH_TICKS := 90
const NO_SHOT_RETRY := 0.4
## Flyers look this far ahead for walls, keep this clear of what is under them, and climb/sink
## towards their height at these rates.
const FLY_LOOKAHEAD := 1.5
const FLY_CLEARANCE := 0.2
const FLY_CLIMB_RATE := 3.0
const FLY_MAX_CLIMB := 6.0
const FLY_MAX_SINK := 4.0
## A melee hit still lands if the target has stepped this much past the attack range while it swung.
const MELEE_SLACK := 0.5
var world: World
var defs: Array[EnemyDef] = []
var type_of: Dictionary = {}  # def id -> type index (same order on server and clients)
var size := 0
var alive_count := 0
var alive := PackedByteArray()
var gen := PackedByteArray()
var etype := PackedInt32Array()
var pos := PackedVector3Array()
var vel := PackedVector3Array()
var yaw := PackedFloat32Array()
var hp := PackedFloat32Array()
var max_hp := PackedFloat32Array()
var attack_cd := PackedFloat32Array()
## Counts attacks as they start, so clients know when to play the animation (EnemyCodec sends it mod 4).
var attack_count := PackedByteArray()
## Seconds until the attack under way strikes (< 0: none), whom it is aimed at and where they last were.
var strike_wait := PackedFloat32Array()
var strike_peer := PackedInt32Array()
var strike_at := PackedVector3Array()
## Cached from stats at spawn so the hot loop doesn't read dictionaries.
var speed := PackedFloat32Array()
var regen := PackedFloat32Array()
## Time skipped by level-of-detail, applied on the next update.
var lod_dt := PackedFloat32Array()
var stats: Array[Dictionary] = []
var items: Array[Dictionary] = []
## Status effects. fx_mask has bit e set while effect e is active on the enemy; the per-effect
## arrays are indexed by i * _fx_n + e. The other fx_* arrays cache what the mask adds up to.
var fx_mask := PackedInt64Array()
var fx_time := PackedFloat32Array()
var fx_power := PackedFloat32Array()
var fx_stacks := PackedByteArray()
var fx_source := PackedInt64Array()
var fx_speed := PackedFloat32Array()
var fx_attack := PackedFloat32Array()
var fx_armor := PackedFloat32Array()
var fx_stun := PackedByteArray()
var fx_dot_timer := PackedFloat32Array()
var _fx_n := 0
## Barriers (see Barriers): amount and seconds left per pool, at i * 3 + Barriers.TYPES index.
## has_barrier[i] is 1 while any pool of enemy i holds something, so the hot loop skips the rest.
var barrier := PackedFloat32Array()
var barrier_time := PackedFloat32Array()
var has_barrier := PackedByteArray()
var _free: Array[int] = []
var _grid_w := 0
## Half the side of the world the grid covers (the map and the ring round it), metres.
var _half := 0.0
## Neighbour grid as linked lists: _head[cell] -> first enemy, _next[enemy] -> next in that cell.
var _head := PackedInt32Array()
var _next := PackedInt32Array()
var _step_count := 0
## Per type: how long after its start an attack strikes, and the attack socket in the enemy's own space
## (scaled; facing -Z), or a NAN x for none: then a projectile leaves from the enemy's centre.
var _strike_delay := PackedFloat32Array()
var _strike_offset := PackedVector3Array()


func _init(p_world: World) -> void:
	world = p_world
	defs = EnemyWorld.type_table()
	for i in defs.size():
		type_of[defs[i].id] = i
		var delay := 0.0
		var offset := Vector3(NAN, 0.0, 0.0)
		var anim := EnemyAnim.of(defs[i].model)
		var socket := anim.attack_socket() if anim else {}
		if not socket.is_empty():
			delay = socket.time
			if anim.height > 0.0:
				offset = socket.position * (defs[i].height / anim.height)
		_strike_delay.append(delay)
		_strike_offset.append(offset)
	_half = world.level.outer_half
	_grid_w = int(_half * 2.0 / CELL) + 1
	_head.resize(_grid_w * _grid_w)
	_fx_n = Effects.defs().size()


## Enemy types in a stable order, identical wherever the same mods are loaded.
static func type_table() -> Array[EnemyDef]:
	var out: Array[EnemyDef] = []
	for def: EnemyDef in Content.enemies.values():
		out.append(def)
	return out


func spawn(def_id: String, at: Vector3, item_stacks: Dictionary, hp_mult: float) -> int:
	var t: int = type_of.get(def_id, -1)
	if t < 0:
		push_error("[enemies] unknown enemy '%s'" % def_id)
		return -1
	var def := defs[t]
	var i: int
	if _free.is_empty():
		i = size
		size += 1
		alive.append(0)
		gen.append(0)
		etype.append(0)
		pos.append(Vector3.ZERO)
		vel.append(Vector3.ZERO)
		yaw.append(0.0)
		hp.append(0.0)
		max_hp.append(0.0)
		attack_cd.append(0.0)
		attack_count.append(0)
		strike_wait.append(-1.0)
		strike_peer.append(0)
		strike_at.append(Vector3.ZERO)
		speed.append(0.0)
		regen.append(0.0)
		lod_dt.append(0.0)
		stats.append({})
		items.append({})
		fx_mask.append(0)
		fx_speed.append(1.0)
		fx_attack.append(1.0)
		fx_armor.append(0.0)
		fx_stun.append(0)
		fx_dot_timer.append(0.0)
		has_barrier.append(0)
		barrier.resize(size * 3)
		barrier_time.resize(size * 3)
		fx_time.resize(size * _fx_n)
		fx_power.resize(size * _fx_n)
		fx_stacks.resize(size * _fx_n)
		fx_source.resize(size * _fx_n)
	else:
		i = _free.pop_back()
	alive[i] = 1
	gen[i] = (gen[i] + 1) % 256
	etype[i] = t
	at.y = world.level.height_at(at.x, at.z) + def.fly_height
	pos[i] = at
	vel[i] = Vector3.ZERO
	yaw[i] = 0.0
	_clear_effects(i)
	_clear_barriers(i)
	attack_cd[i] = def.attack_cooldown
	strike_wait[i] = -1.0
	items[i] = item_stacks
	var s := StatBlock.compute({
		"max_health": def.health * hp_mult,
		"move_speed": def.speed,
		"health_regen": 0.0,
		"max_mana": 0.0,
		"mana_regen": 0.0,
		"control_resist": def.control_resist,
	}, item_stacks)
	stats[i] = s
	_refresh_effects(i)
	max_hp[i] = s["max_health"]
	hp[i] = max_hp[i]
	speed[i] = float(s["move_speed"]) * (1.0 + float(s["move_speed_pct"]) / 100.0)
	regen[i] = float(s["health_regen"])
	lod_dt[i] = 0.0
	alive_count += 1
	Hooks.emit("enemy.spawned", {"world": world, "enemy": i, "def_id": def_id, "items": item_stacks})
	return i


func kill(i: int) -> void:
	if alive[i] == 0:
		return
	alive[i] = 0
	_clear_effects(i)
	_clear_barriers(i)
	alive_count -= 1
	_free.append(i)


func clear() -> void:
	for i in size:
		if alive[i] == 1:
			kill(i)


func step(dt: float) -> void:
	_step_count += 1
	_rebuild_grid()
	var targets := world.alive_player_targets()
	var level := world.level
	var far2 := FAR * FAR
	for i in size:
		if alive[i] == 0:
			continue
		var p := pos[i]

		var best_peer := -1
		var best_d2 := INF
		var target_pos := Vector3.ZERO
		for t: Array in targets:
			var d2 := p.distance_squared_to(t[1])
			if d2 < best_d2:
				best_d2 = d2
				best_peer = t[0]
				target_pos = t[1]

		# Level of detail: far enemies update every LOD_EVERY ticks with the accumulated time.
		if best_d2 > far2 and (i + _step_count) % LOD_EVERY != 0:
			lod_dt[i] += dt
			continue
		var edt := dt + lod_dt[i]
		lod_dt[i] = 0.0

		if fx_mask[i] != 0:
			_step_effects(i, edt)
			if alive[i] == 0:
				continue
		if has_barrier[i] == 1:
			_step_barriers(i, edt)
		var stunned := fx_stun[i] == 1

		var def := defs[etype[i]]
		if regen[i] != 0.0:
			hp[i] = minf(hp[i] + regen[i] * edt, max_hp[i])

		var desired := Vector3.ZERO
		var facing := Vector3.ZERO
		attack_cd[i] -= edt * fx_attack[i]
		# The attack under way strikes when its animation does; a stun interrupts it.
		if strike_wait[i] >= 0.0:
			if stunned:
				strike_wait[i] = -1.0
			else:
				strike_wait[i] -= edt
				if strike_wait[i] < 0.0:
					_strike(i, def, targets)
					if alive[i] == 0:
						continue
		if best_peer >= 0 and not stunned:
			var to := target_pos - p
			to.y = 0.0
			var dist := to.length()
			if def.projectile != "":
				desired = _ranged(i, def, to, dist, best_peer, target_pos)
				facing = to
			else:
				if dist > def.attack_range * 0.7:
					desired = to / maxf(dist, 0.001)
				if dist <= def.attack_range and absf(target_pos.y - p.y) < 2.0 and attack_cd[i] <= 0.0 \
						and strike_wait[i] < 0.0:
					attack_cd[i] = def.attack_cooldown
					_begin_attack(i, def, best_peer, target_pos, targets)
					facing = to
			if alive[i] == 0:
				continue

		var steer := Vector3.ZERO
		var v := vel[i]
		if stunned:
			v = Vector3(0.0, v.y, 0.0)
		else:
			steer = (desired + _separation(i, p, def.radius) * 1.5).limit_length(1.0) * speed[i] * fx_speed[i]
		var hv := Vector2(v.x, v.z).lerp(Vector2(steer.x, steer.z), clampf(edt * 8.0, 0.0, 1.0))
		var np := Vector3(p.x + hv.x * edt, p.y, p.z + hv.y * edt)
		if def.fly_height > 0.0:
			_fly(i, def, p, np, hv, edt)
			if facing != Vector3.ZERO:
				yaw[i] = atan2(-facing.x, -facing.z)
			continue
		if def.climbs:
			_climb(i, p, np, hv, speed[i] * fx_speed[i] * (0.0 if stunned else 1.0), edt, facing)
			continue

		# Walls: a step higher than STEP_UP blocks; try sliding along one axis.
		# Water stops them too (unless they are in it already): they walk round the river and the ponds.
		var h := level.height_at(np.x, np.z)
		if _blocked(level, p, np.x, np.z, h):
			var hx := level.height_at(np.x, p.z)
			var hz := level.height_at(p.x, np.z)
			if not _blocked(level, p, np.x, p.z, hx):
				np.z = p.z
				hv.y = 0.0
				h = hx
			elif not _blocked(level, p, p.x, np.z, hz):
				np.x = p.x
				hv.x = 0.0
				h = hz
			else:
				np.x = p.x
				np.z = p.z
				hv = Vector2.ZERO
				h = level.height_at(p.x, p.z)

		# Ground: step up instantly, fall with gravity.
		var vy := v.y
		if np.y > h + 0.01:
			vy -= GRAVITY * edt
			np.y = maxf(np.y + vy * edt, h)
			if np.y <= h:
				vy = 0.0
		else:
			np.y = h
			vy = 0.0
		pos[i] = np
		vel[i] = Vector3(hv.x, vy, hv.y)
		if facing != Vector3.ZERO:
			yaw[i] = atan2(-facing.x, -facing.z)
		elif hv.length_squared() > 0.01:
			yaw[i] = atan2(-hv.x, -hv.y)


## True when a ground enemy at `p` cannot step to (x, z): too high a step, or into water from dry land.
func _blocked(level: Level, p: Vector3, x: float, z: float, h: float) -> bool:
	if h - p.y > STEP_UP:
		return true
	return level.is_wet(x, z) and not level.is_wet(p.x, p.z)


## Ranged AI: keeps its distance, circles the target and starts an attack when it has a shot; the
## projectile leaves when the attack strikes (_strike). Returns the wanted move direction (length up to ~1).
func _ranged(i: int, def: EnemyDef, to: Vector3, dist: float, peer: int, target_pos: Vector3) -> Vector3:
	var keep := def.preferred_range if def.preferred_range > 0.0 else def.attack_range * 0.7
	var dir := to / maxf(dist, 0.001)
	var desired := Vector3.ZERO
	if dist > keep + RANGE_SLACK:
		desired = dir
	elif dist < keep - RANGE_SLACK:
		desired = -dir
	# Circle the target; each enemy switches direction every few seconds.
	var side := 1.0 if (i + _step_count / STRAFE_SWITCH_TICKS) % 2 == 0 else -1.0
	desired += Vector3(-dir.z, 0.0, dir.x) * side * STRAFE
	if attack_cd[i] > 0.0 or dist > def.attack_range or strike_wait[i] >= 0.0:
		return desired
	var t: int = world.projectiles.type_of.get(def.projectile, -1)
	if t < 0:
		return desired
	# Checked from the centre: where the shot will leave from is only known once the enemy faces the target.
	if _shot(center_of(i), target_pos, world.projectiles.defs[t]) == Vector3.ZERO:
		# No shot from here: look again soon and close in.
		attack_cd[i] = NO_SHOT_RETRY
		return dir + desired * 0.5
	attack_cd[i] = def.attack_cooldown
	_begin_attack(i, def, peer, target_pos, [])
	return desired


## Launch velocity of a shot from `from` at a body standing at `target_pos`, Vector3.ZERO if there is none.
## Lobbed shots splash at the feet; straight ones go for the chest and need a clear line.
func _shot(from: Vector3, target_pos: Vector3, pdef: ProjectileDef) -> Vector3:
	var aim_at := target_pos + (Vector3(0.0, 0.1, 0.0) if pdef.gravity > 0.0 else Vector3(0.0, 1.1, 0.0))
	var v := ProjectileMotion.aim(from, aim_at, pdef.speed, pdef.gravity)
	if v == Vector3.ZERO or (pdef.gravity <= 0.0 and not _line_clear(from, aim_at)):
		return Vector3.ZERO
	return v


## Starts an attack: clients play it from now on, and it strikes after the type's delay
## (at once for a model without an attack socket).
func _begin_attack(i: int, def: EnemyDef, peer: int, target_pos: Vector3, targets: Array) -> void:
	attack_count[i] = (attack_count[i] + 1) % 256
	strike_peer[i] = peer
	strike_at[i] = target_pos
	strike_wait[i] = _strike_delay[etype[i]]
	if strike_wait[i] <= 0.0:
		strike_wait[i] = -1.0
		_strike(i, def, targets)


## The moment an attack lands: a melee hit on its target if still in reach, or the projectile leaving the
## socket towards where the target is now (where it was last seen if it is gone).
func _strike(i: int, def: EnemyDef, targets: Array) -> void:
	var peer := strike_peer[i]
	var target_pos := strike_at[i]
	var found := false
	for t: Array in targets:
		if t[0] == peer:
			target_pos = t[1]
			found = true
			break
	var p := pos[i]
	var me := {"kind": "enemy", "id": i}
	if def.projectile == "":
		var flat := Vector2(target_pos.x - p.x, target_pos.z - p.z)
		if found and flat.length() <= def.attack_range + MELEE_SLACK and absf(target_pos.y - p.y) < 2.0:
			Combat.deal(world, me, {"kind": "player", "id": peer}, def.damage, "physical")
		return
	var t: int = world.projectiles.type_of.get(def.projectile, -1)
	if t < 0:
		return
	var offset := _strike_offset[etype[i]]
	var muzzle := center_of(i) if is_nan(offset.x) else p + Basis(Vector3.UP, yaw[i]) * offset
	var v := _shot(muzzle, target_pos, world.projectiles.defs[t])
	if v == Vector3.ZERO:
		return
	if def.spread > 0.0:
		var rng := world.rng
		var s := deg_to_rad(def.spread)
		var side := Vector3(v.z, 0.0, -v.x).normalized()
		v = v.rotated(Vector3.UP, rng.randf_range(-s, s))
		if side != Vector3.ZERO:
			v = v.rotated(side, rng.randf_range(-s, s) * 0.5)
	world.projectiles.spawn(def.projectile, me, muzzle, v, def.damage)


## Nothing of the level between the two points (sampled every metre).
func _line_clear(a: Vector3, b: Vector3) -> bool:
	var n := ceili(a.distance_to(b))
	var level := world.level
	for k in range(1, n):
		var q := a.lerp(b, float(k) / n)
		if level.height_at(q.x, q.z) > q.y:
			return false
	return true


## Climbing movement: a wall of any height is walked up, a drop of any depth walked down, at walking pace
## and without falling; on a wall the enemy faces it going up and faces away from it going down
## (EnemyView turns it onto the wall). The outer walls of the level still block.
func _climb(i: int, p: Vector3, np: Vector3, hv: Vector2, pace: float, dt: float, facing: Vector3) -> void:
	var level := world.level
	if absf(np.x) > _half - 0.5 or absf(np.z) > _half - 0.5:
		np.x = p.x
		np.z = p.z
		hv = Vector2.ZERO
	# Water stops climbers too (unless they are in it already): they slide along the bank as walkers do.
	if level.is_wet(np.x, np.z) and not level.is_wet(p.x, p.z):
		if not level.is_wet(np.x, p.z):
			np.z = p.z
			hv.y = 0.0
		elif not level.is_wet(p.x, np.z):
			np.x = p.x
			hv.x = 0.0
		else:
			np.x = p.x
			np.z = p.z
			hv = Vector2.ZERO
	var here := level.height_at(p.x, p.z)
	var ahead := level.height_at(np.x, np.z)
	var face := Vector2.ZERO  # where the enemy looks while on a wall
	if ahead > p.y + STEP_UP:
		# A wall: up it, staying where it met it.
		face = _wall_dir(p, p.y)
		np = Vector3(p.x, minf(p.y + pace * dt, ahead), p.z)
	elif ahead >= p.y - STEP_UP:
		# Ground within a step, also the top of a wall it has climbed.
		np.y = ahead
	elif p.y > here + STEP_UP:
		# On a wall, going down it.
		face = -_wall_dir(p, p.y)
		np = Vector3(p.x, maxf(p.y - pace * dt, here), p.z)
	else:
		# Over an edge: onto the wall below, at the height it was.
		np.y = p.y
	pos[i] = np
	vel[i] = Vector3(hv.x, (np.y - p.y) / maxf(dt, 0.001), hv.y)
	if face != Vector2.ZERO:
		yaw[i] = atan2(-face.x, -face.y)
	elif facing != Vector3.ZERO:
		yaw[i] = atan2(-facing.x, -facing.z)
	elif hv.length_squared() > 0.01:
		yaw[i] = atan2(-hv.x, -hv.y)


## Direction (along x or z: walls are box sides) to the highest neighbouring height cell that rises above
## `above`, or ZERO if none does.
func _wall_dir(p: Vector3, above: float) -> Vector2:
	var level := world.level
	var best := Vector2.ZERO
	var top := above
	for d: Vector2 in [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]:
		var h := level.height_at(p.x + d.x * Level.HCELL, p.z + d.y * Level.HCELL)
		if h > top:
			top = h
			best = d
	return best


## Flying movement: holds fly_height above the ground ahead, rises over walls, never falls.
func _fly(i: int, def: EnemyDef, p: Vector3, np: Vector3, hv: Vector2, dt: float) -> void:
	var level := world.level
	var ground := level.height_at(np.x, np.z)
	if hv.length_squared() > 0.01:
		var ahead := Vector2(np.x, np.z) + hv.normalized() * FLY_LOOKAHEAD
		ground = maxf(ground, level.height_at(ahead.x, ahead.y))
	# A wall higher than the flyer blocks it until it has climbed.
	if level.height_at(np.x, np.z) > p.y - FLY_CLEARANCE:
		np.x = p.x
		np.z = p.z
		hv = Vector2.ZERO
	var vy := clampf((ground + def.fly_height - p.y) * FLY_CLIMB_RATE, -FLY_MAX_SINK, FLY_MAX_CLIMB)
	np.y = p.y + vy * dt
	pos[i] = np
	vel[i] = Vector3(hv.x, vy, hv.y)
	if hv.length_squared() > 0.01:
		yaw[i] = atan2(-hv.x, -hv.y)


func add_effect(i: int, e: int, time: float, stacks: int, power: float, source: int) -> void:
	var def := Effects.defs()[e]
	var k := i * _fx_n + e
	var bit := 1 << e
	if fx_mask[i] & bit == 0:
		if def.damage_per_second > 0.0 and fx_dot_timer[i] <= 0.0:
			fx_dot_timer[i] = Effects.TICK
		fx_mask[i] |= bit
		fx_stacks[k] = 0
		fx_power[k] = 0.0
		fx_time[k] = 0.0
	var added := mini(stacks, def.max_stacks - fx_stacks[k])
	fx_stacks[k] += added
	# Power is the sum over stacks; at the cap a stronger application still counts.
	fx_power[k] += power * added
	fx_power[k] = maxf(fx_power[k], power * fx_stacks[k])
	fx_time[k] = maxf(fx_time[k], time)
	fx_source[k] = source
	_refresh_effects(i)


func effect_stacks(i: int, e: int) -> int:
	return fx_stacks[i * _fx_n + e] if fx_mask[i] & (1 << e) != 0 else 0


func _clear_effects(i: int) -> void:
	fx_mask[i] = 0
	fx_speed[i] = 1.0
	fx_attack[i] = 1.0
	fx_armor[i] = 0.0
	fx_stun[i] = 0
	fx_dot_timer[i] = 0.0


func _step_effects(i: int, dt: float) -> void:
	fx_dot_timer[i] -= dt
	var tick := fx_dot_timer[i] <= 0.0
	if tick:
		fx_dot_timer[i] += Effects.TICK
	var effect_defs := Effects.defs()
	var changed := false
	var mask := fx_mask[i]
	var generation := gen[i]
	for e in _fx_n:
		if mask & (1 << e) == 0:
			continue
		var k := i * _fx_n + e
		if tick and effect_defs[e].damage_per_second > 0.0:
			Effects.tick_damage(world, fx_source[k], {"kind": "enemy", "id": i}, e, fx_stacks[k], fx_power[k], Effects.TICK)
			if alive[i] == 0 or gen[i] != generation:
				return
		fx_time[k] -= dt
		if fx_time[k] <= 0.0:
			fx_mask[i] &= ~(1 << e)
			changed = true
			Effects.expired(world, {"kind": "enemy", "id": i}, e)
	if changed:
		_refresh_effects(i)


func _refresh_effects(i: int) -> void:
	var effect_defs := Effects.defs()
	var move := 0.0
	var attack := 0.0
	var armor := 0.0
	var stun := 0
	for e in _fx_n:
		if fx_mask[i] & (1 << e) == 0:
			continue
		var def := effect_defs[e]
		var n := fx_stacks[i * _fx_n + e]
		move += def.move_speed_pct * n
		attack += def.attack_speed_pct * n
		armor += def.armor * n
		if def.stuns:
			stun = 1
	fx_speed[i] = clampf(1.0 + move / 100.0, 0.1, 3.0)
	# The attack speed stat (items) and effects add up, as for players.
	attack += float(stats[i].get("attack_speed_pct", 0.0))
	fx_attack[i] = 0.0 if stun == 1 else clampf(1.0 + attack / 100.0, 0.1, Player.MAX_ATTACK_SPEED)
	fx_armor[i] = armor
	fx_stun[i] = stun


func add_barrier(i: int, k: int, amount: float, duration: float) -> void:
	barrier[i * 3 + k] += amount
	barrier_time[i * 3 + k] = maxf(barrier_time[i * 3 + k], duration)
	has_barrier[i] = 1


## Takes `amount` out of enemy i's pools in `order`; returns how much they soaked up.
func absorb_barrier(i: int, order: Array[int], amount: float) -> float:
	if has_barrier[i] == 0:
		return 0.0
	var left := amount
	for k in order:
		var take := minf(barrier[i * 3 + k], left)
		barrier[i * 3 + k] -= take
		left -= take
	return amount - left


func barriers_of(i: int) -> Array[float]:
	return [barrier[i * 3], barrier[i * 3 + 1], barrier[i * 3 + 2]]


func _clear_barriers(i: int) -> void:
	has_barrier[i] = 0
	for k in 3:
		barrier[i * 3 + k] = 0.0
		barrier_time[i * 3 + k] = 0.0


func _step_barriers(i: int, dt: float) -> void:
	var left := 0
	for k in 3:
		var j := i * 3 + k
		if barrier[j] <= 0.0:
			continue
		barrier_time[j] -= dt
		if barrier_time[j] <= 0.0:
			barrier[j] = 0.0
		else:
			left = 1
	has_barrier[i] = left


## Tint of affected enemies for clients: u16 slot, u8 generation, u8 effect index.
func encode_effects() -> PackedByteArray:
	var b := PackedByteArray()
	var effect_defs := Effects.defs()
	var o := 0
	for i in size:
		var mask := fx_mask[i]
		if mask == 0 or alive[i] == 0:
			continue
		var best := -1
		for e in _fx_n:
			if mask & (1 << e) != 0 and (best < 0 or effect_defs[e].priority > effect_defs[best].priority):
				best = e
		b.resize(o + 4)
		b.encode_u16(o, i)
		b[o + 2] = gen[i]
		b[o + 3] = best
		o += 4
	return b


func center_of(i: int) -> Vector3:
	return pos[i] + Vector3(0.0, defs[etype[i]].height * 0.5, 0.0)


## Nearest enemy hit by a ray: [index, distance] or [].
func raycast(origin: Vector3, dir: Vector3, max_dist: float) -> Array:
	var best := -1
	var best_t := max_dist
	for i in size:
		if alive[i] == 0:
			continue
		var def := defs[etype[i]]
		var r := def.radius * 1.2
		var oc := center_of(i) - origin
		var t := oc.dot(dir)
		if t < 0.0 or t > best_t:
			continue
		if oc.length_squared() - t * t <= r * r:
			best = i
			best_t = t
	return [] if best < 0 else [best, best_t]


func in_cone(origin: Vector3, forward: Vector3, reach: float, cos_half_angle: float) -> Array[int]:
	var out: Array[int] = []
	var flat := Vector3(forward.x, 0.0, forward.z).normalized()
	for i in size:
		if alive[i] == 0:
			continue
		var d := center_of(i) - origin
		var dist := d.length()
		if dist > reach + defs[etype[i]].radius:
			continue
		var df := Vector3(d.x, 0.0, d.z)
		if dist < 0.8 or df.normalized().dot(flat) >= cos_half_angle:
			out.append(i)
	return out


## Up to `count` living enemies nearest to `p` within `radius`, excluding `exclude`.
func nearest(p: Vector3, radius: float, count: int, exclude: Array = []) -> Array[int]:
	var found: Array = []
	for i in size:
		if alive[i] == 0 or i in exclude:
			continue
		var d2 := pos[i].distance_squared_to(p)
		if d2 <= radius * radius:
			found.append([d2, i])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[int] = []
	for k in mini(count, found.size()):
		out.append(found[k][1])
	return out


func _rebuild_grid() -> void:
	_head.fill(-1)
	if _next.size() < size:
		_next.resize(size)
	for i in size:
		if alive[i] == 0:
			continue
		var c := _cell(pos[i])
		_next[i] = _head[c]
		_head[c] = i


func _cell(p: Vector3) -> int:
	var cx := clampi(floori((p.x + _half) / CELL), 0, _grid_w - 1)
	var cz := clampi(floori((p.z + _half) / CELL), 0, _grid_w - 1)
	return cz * _grid_w + cx


func _separation(i: int, p: Vector3, radius: float) -> Vector3:
	var push := Vector3.ZERO
	var cx := clampi(floori((p.x + _half) / CELL), 0, _grid_w - 1)
	var cz := clampi(floori((p.z + _half) / CELL), 0, _grid_w - 1)
	var checked := 0
	for z in range(maxi(cz - 1, 0), mini(cz + 2, _grid_w)):
		for x in range(maxi(cx - 1, 0), mini(cx + 2, _grid_w)):
			var j := _head[z * _grid_w + x]
			while j >= 0:
				if j != i:
					var d := p - pos[j]
					d.y = 0.0
					var l2 := d.length_squared()
					var min_d := radius + defs[etype[j]].radius
					if l2 < min_d * min_d and l2 > 0.0001:
						var l := sqrt(l2)
						push += d / l * (min_d - l) / min_d
					checked += 1
					if checked >= MAX_NEIGHBORS:
						return push
				j = _next[j]
	return push
