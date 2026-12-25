class_name EnemyTactics
extends RefCounted
## Server: how enemies behave on their way to a player and round them. Only the choice of where to go, how fast an attack
## comes round and whether it is started is made here; EnemyWorld walks the body there, past walls and others, as ever.
##
## An enemy on its own is in a mood (MoodDef) for a few seconds, then picks another by weight, each on its own clock. A
## player who runs straight at it may send it off for a moment.
##
## With many round one player ("enemy_swarm_from") they stop deciding alone and go by one plan: each has a role (press
## straight in, go round the sides and back, hold off), and waves of attack take turns with short lulls in which all draw
## back and circle the same way. A change of plan spreads from one of them to the rest.
##
## With very many after one player ("enemy_horde_from") there are no tactics at all: the horde rushes straight in. No
## moods, roles or waves, and next to no work: what this costs does not grow with the crowd (`horde`, SAMPLE).
##
## An enemy is left alone by all this if it is a boss, has tactics "none" (EnemyDef.tactics) or a behaviour that takes
## the update (EnemyDef.behavior), goes round something by the path, or hunts a player on a wall or a height (EnemyHunt).
##
## A decision is made a few times a second (THINK) and kept as a turn off the line to the target (`mix`), so that a step
## costs next to nothing.
##
## Hooks: "enemy.mood", "enemy.swarm".

## Enemy steps between two decisions of one enemy, and between two looks at who makes up a swarm.
const THINK := 12
const PLAN_EVERY := 15
## Farther than this from its target an enemy simply closes in, and one as far above or below it too, metres.
const AWARE := 32.0
const LEVEL_DY := 1.5
## Faster than this a player did not move there, m/s.
const TELEPORT := 40.0
## A player moving at one faster than this (m/s) from this near charges it; no enemy is scared again this soon (s).
const CHARGE_SPEED := 3.5
const CHARGE_NEAR := 7.0
const SCARE_PAUSE := 5.0
## Who counts towards a swarm: this near its player, metres, level. It breaks up below this share of what makes one.
const SWARM_RANGE := 22.0
const SWARM_KEEP := 0.7
## A horde breaks up below this share of what makes one.
const HORDE_KEEP := 0.75
## Enemy steps till one of a horde is looked at again, and one too far off to have tactics (AWARE).
const HORDE_THINK := 90
const FAR_THINK := 30
## The most slots one plan looks at. With more enemies than this it counts a sample of them, a different one each time.
const SAMPLE := 400
## A change of the swarm's plan spreads at this speed, m/s.
const RIPPLE := 14.0
## A melee enemy whose bite is ready goes straight in from within this many times its reach: on its own in a mood that
## strikes, and pressing or going round in a swarm's wave. (In a lull only from within its reach.)
const LUNGE := 2.5
const WAVE_LUNGE := 1.7
## In a wave the bites of a melee one come round this many times as fast: it makes up for the lulls.
const WAVE_HASTE := 1.75
## In a lull a melee enemy draws back to its reach and this, metres.
const LULL_BACK := 2.8
## Flankers go round to this far off the side the crowd is on (radians), at this distance, metres.
const FLANK_ANGLE := 2.5
const FLANK_RING := 3.2
## Those who hold stay this far off in a wave, metres (a ranged one at its own range).
const HOLD_RING := 6.0
## How crooked the paths are: the most sideways for a straight way forward, fading out near the target.
const BEND := 0.45
## What an enemy that names none of its own has: how its swarm splits, by kind.
const ROLES := {
	"melee": {"press": 0.6, "flank": 0.35, "hold": 0.05},
	"ranged": {"press": 0.2, "flank": 0.3, "hold": 0.5},
	"flyer": {"press": 0.0, "flank": 0.5, "hold": 0.5},
}
const ROLE_NAMES: Array[String] = ["press", "flank", "hold"]
## Fields of EnemyDef.tactics.
const FIELDS: Array[String] = ["moods", "flee", "swarm", "roles", "bend", "time"]

## Per slot, read by EnemyWorld.step. on: 1 if tactics apply to it at all. think_at: the step to decide anew at. use: 0
## it goes its own way, 1 by `mix`, 2 by `mix` looking at its target. mix: how much of its way is towards the target and
## how much to its side. near: closer than this it does not press forward. haste: of its basic attack. quiet: it starts no
## basic attack until this (EnemyWorld.clock). lunge: nearer than this, with its attack ready, it goes its own way, straight
## in. lift: metres a flyer is over or under its height.
var on := PackedByteArray()
var think_at := PackedInt32Array()
var use := PackedByteArray()
var mix := PackedVector2Array()
var near := PackedFloat32Array()
var lunge := PackedFloat32Array()
var haste := PackedFloat32Array()
var quiet := PackedFloat64Array()
var lift := PackedFloat32Array()
## Per slot: the mood (-1: none), when it began and ends, which side it goes round (-1 or 1), the drift of its path, when
## it may be scared again, its health and attacks at the last decision, and in a swarm its role and the wave it got it in.
var mood := PackedInt32Array()
var mood_from := PackedFloat64Array()
var mood_until := PackedFloat64Array()
var side := PackedFloat32Array()
var bend := PackedFloat32Array()
var role := PackedByteArray()
var wave := PackedInt32Array()
var _scare_at := PackedFloat64Array()
var _hp := PackedFloat32Array()
var _shots := PackedByteArray()

## The moods there are, and per enemy type its kind and what it goes by (null: nothing).
var moods: Array[MoodDef] = []
var _setups: Array = []
## Peer -> the plan of the swarm round that player: {"active", "count", "wave", "lull", "spin", "since", "until",
## "origin", "front" (radians), and "was_wave", "was_lull", "was_spin" for those the change has not reached yet}.
var plans: Dictionary = {}
## Peer -> true while the enemies after that player are a horde; only those players are in it. Decided once a plan.
## For an enemy going for one of them `use`, `lunge`, `haste`, `quiet`, `lift`, `mood` and `wave` mean nothing.
var horde: Dictionary = {}
var _looked := 0
## Peer -> [position, velocity] of each living player.
var _moving: Dictionary = {}

var _world: World
var _enemies: EnemyWorld
var _turn := EnemyTurn.new()
var _wait := 0
## Rules, read once a step.
var _mood_time := 1.0
var _flee := 0.12
var _swarm_from := 8.0
var _horde_from := 40.0


func _init(world: World, enemies: EnemyWorld) -> void:
	_world = world
	_enemies = enemies
	for def: MoodDef in Content.moods.values():
		moods.append(def)
	for def: EnemyDef in enemies.defs:
		_setups.append(_setup_of(def))


## What EnemyDef.tactics says, filled in: null for none.
func _setup_of(def: EnemyDef) -> Variant:
	if not def.boss.is_empty() or (def.tactics is String and def.tactics == "none") or (def.tactics is bool and not def.tactics):
		return null
	var own: Dictionary = def.tactics if def.tactics is Dictionary else {}
	var kind := "flyer" if def.fly_height > 0.0 else "melee" if def.projectile == "" else "ranged"
	var weights := PackedFloat32Array()
	var on_charge := PackedByteArray()
	var named: Dictionary = own.get("moods", {})
	for m in moods:
		var w := float(named.get(m.id, 0.0)) if own.has("moods") else float(m.weights.get(kind, 0.0))
		# What sends it off when charged need not be named among its moods.
		if m.on_charge and not named.has(m.id):
			w = float(m.weights.get(kind, 0.0))
		weights.append(maxf(w, 0.0))
		on_charge.append(1 if m.on_charge else 0)
	var shares: Dictionary = own.get("roles", ROLES[kind])
	var roles := PackedFloat32Array()
	var total := 0.0
	for name in ROLE_NAMES:
		total += maxf(float(shares.get(name, 0.0)), 0.0)
		roles.append(total)
	return {"kind": kind, "weights": weights, "on_charge": on_charge, "roles": roles if total > 0.0 else PackedFloat32Array([1.0, 1.0, 1.0]),
		"flee": float(own.get("flee", -1.0)), "swarm": clampf(float(own.get("swarm", 1.0)), 0.0, 1.0),
		"bend": maxf(float(own.get("bend", 1.0)), 0.0), "time": maxf(float(own.get("time", 1.0)), 0.0)}


## What is wrong with an enemy's "tactics", for the mod's author.
static func problems(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value == null or (value is String and value == "none") or (value is bool and not value):
		return out
	if not value is Dictionary:
		out.append("tactics must be a dictionary or \"none\"")
		return out
	for key: Variant in value:
		if str(key) not in FIELDS:
			out.append("unknown field of tactics \"%s\"%s" % [key, ModCheck.hint(str(key), FIELDS)])
	for key: Variant in (value as Dictionary).get("roles", {}):
		if str(key) not in ROLE_NAMES:
			out.append("unknown role \"%s\"%s" % [key, ModCheck.hint(str(key), ROLE_NAMES)])
	return out


func add_slot() -> void:
	on.append(0)
	think_at.append(0)
	use.append(0)
	mix.append(Vector2.ZERO)
	near.append(0.0)
	lunge.append(0.0)
	haste.append(1.0)
	quiet.append(0.0)
	lift.append(0.0)
	mood.append(-1)
	mood_from.append(0.0)
	mood_until.append(0.0)
	side.append(1.0)
	bend.append(0.0)
	role.append(0)
	wave.append(-1)
	_scare_at.append(0.0)
	_hp.append(0.0)
	_shots.append(0)


func reset(i: int) -> void:
	on[i] = 0 if _setups[_enemies.etype[i]] == null else 1
	# Not all of them decide in the same step.
	think_at[i] = _enemies._step_count + 1 + i % THINK
	use[i] = 0
	lunge[i] = 0.0
	haste[i] = 1.0
	quiet[i] = 0.0
	lift[i] = 0.0
	mood[i] = -1
	mood_until[i] = 0.0
	side[i] = 1.0 if _share(i, 0.5698) < 0.5 else -1.0
	bend[i] = 0.0
	wave[i] = -1
	_scare_at[i] = 0.0
	_hp[i] = 0.0
	_shots[i] = 0


## A number of its own for the enemy in a slot, 0 to 1.
func _share(i: int, salt: float) -> float:
	return fposmod((i + 1) * 0.754878 + _enemies.gen[i] * salt, 1.0)


## Enemy i is going up a wall: it goes its own way till it is over, not off to a side.
func climbing(i: int) -> void:
	use[i] = 0
	think_at[i] = _enemies._step_count + THINK


## The role of enemy i in its wave as a number (ROLE_NAMES), 0 ("press") with no wave.
func role_of_slot(i: int) -> int:
	return role[i] if wave[i] >= 0 else 0


## Whether a change of a swarm's plan has spread to `p`.
func heard(plan: Dictionary, p: Vector3) -> bool:
	var origin: Vector3 = plan.origin
	return plan.was_wave < 0 \
		or _enemies.clock() - plan.since >= Vector2(p.x - origin.x, p.z - origin.z).length() / RIPPLE


## The bites of enemy i in a swarm with one mind (SwarmMind), by the plan of the waves round its player: its role in the
## wave, how fast its attack comes round and from how near it goes straight in.
func wave_bite(i: int, plan: Dictionary) -> void:
	var reached := heard(plan, _enemies.pos[i])
	var lull: bool = plan.lull if reached else plan.was_lull
	_take_role(i, _setups[_enemies.etype[i]], plan.wave if reached else plan.was_wave)
	var ranged := _enemies.defs[_enemies.etype[i]].projectile != ""
	haste[i] = 1.0 if lull or ranged else WAVE_HASTE
	if not ranged:
		var reach := _enemies.attack_range_of(i)
		lunge[i] = reach if lull else 0.0 if role[i] == 2 else reach * WAVE_LUNGE


func _take_role(i: int, setup: Dictionary, number: int) -> void:
	if wave[i] == number:
		return
	wave[i] = number
	var roll := fposmod(_share(i, 0.618) + number * 0.381966, 1.0)
	var roles: PackedFloat32Array = setup.roles
	roll *= roles[2]
	role[i] = 0 if roll < roles[0] else 1 if roll < roles[1] else 2


## The id of the mood enemy i is in, "" for none.
func mood_of(i: int) -> String:
	return moods[mood[i]].id if mood[i] >= 0 else ""


## "press", "flank" or "hold" while enemy i goes by a swarm's plan, "" otherwise.
func role_of(i: int) -> String:
	return ROLE_NAMES[role[i]] if wave[i] >= 0 else ""


## Puts enemy i into a mood for so many seconds (0 or less: as long as it usually lasts). False if there is no such mood.
func set_mood(i: int, id: String, seconds: float = 0.0) -> bool:
	for k in moods.size():
		if moods[k].id == id:
			_enter(i, k, seconds if seconds > 0.0 else _lasting(i, k))
			return true
	return false


## Once a step, before the enemies move: who moves where, and the plans of the swarms.
func step(targets: Array, dt: float) -> void:
	_mood_time = Dials.of("enemy_mood_time")
	_flee = Dials.of("enemy_flee_chance")
	_swarm_from = Dials.of("enemy_swarm_from")
	_horde_from = Dials.of("enemy_horde_from")
	var moving := {}
	for t: Array in targets:
		var was: Variant = _moving.get(t[0])  # [position, velocity]
		var v := Vector3.ZERO
		if was != null:
			var moved: Vector3 = ((t[1] as Vector3) - (was[0] as Vector3)) / maxf(dt, 0.001)
			# Put somewhere else (revived, carried off) is not running there.
			if moved.length_squared() < TELEPORT * TELEPORT:
				v = (was[1] as Vector3).lerp(moved, 0.3)
		moving[t[0]] = [t[1], v]
	_moving = moving
	_wait -= 1
	if _wait <= 0:
		_wait = PLAN_EVERY
		_plan(targets)


## Who is round each player: a horde, a swarm (and whether it presses or draws back) or too few for either.
func _plan(targets: Array) -> void:
	if (_swarm_from <= 0.0 and _horde_from <= 0.0) or targets.is_empty():
		plans.clear()
		horde.clear()
		return
	# peer -> [near enough for a swarm, sum of the ways from the player to them, one of them, all that are after it]
	var found := {}
	var e := _enemies
	var rng := _world.rng
	for t: Array in targets:
		found[t[0]] = [0, Vector2.ZERO, t[1], 0]
	# Where enemies pick their own targets (EnemySides), only those that picked a player are after one.
	var picking := e.sides.active
	var stride := maxi(ceili(e.size / float(SAMPLE)), 1)
	_looked += 1
	for i in range(_looked % stride, e.size, stride):
		if e.alive[i] == 0 or e.posts.has(i):
			continue
		var p := e.pos[i]
		var best := -1
		var best_d2 := AWARE * AWARE
		var from := Vector2.ZERO
		var height := 0.0
		var picked := 0
		if picking:
			picked = e.sides.pick[i]
			if picked <= 0 or e.sides.side[i] == EnemySides.PLAYERS:
				continue
		for t: Array in targets:
			if picked != 0 and t[0] != picked:
				continue
			var at: Vector3 = t[1]
			var off := Vector2(p.x - at.x, p.z - at.z)
			var d2 := off.length_squared()
			if d2 < best_d2:
				best = t[0]
				best_d2 = d2
				from = off
				height = p.y - at.y
		if best < 0:
			continue
		var f: Array = found[best]
		f[3] += 1
		if best_d2 >= SWARM_RANGE * SWARM_RANGE or on[i] == 0 or e.appearing[i] > 0.0 \
				or e.defs[e.etype[i]].behavior.is_valid() or absf(height - e.defs[e.etype[i]].fly_height) >= 3.0:
			continue
		f[0] += 1
		f[1] += from.normalized()
		if rng.randi() % int(f[0]) == 0:  # each as likely as any to be the one a change starts at
			f[2] = p
	var now := e.clock()
	for peer: int in plans.keys():
		if not found.has(peer):
			plans.erase(peer)
	for peer: int in horde.keys():
		if not found.has(peer):
			horde.erase(peer)
	for t: Array in targets:
		var peer: int = t[0]
		var f: Array = found[peer]
		var all: int = f[3] * stride
		if _horde_from > 0.0 and all >= _horde_from * (HORDE_KEEP if horde.has(peer) else 1.0):
			if not horde.has(peer):
				horde[peer] = true
				_stand_down()
			plans.erase(peer)
			continue
		horde.erase(peer)
		if _swarm_from <= 0.0:
			plans.erase(peer)
			continue
		var count: int = f[0] * stride
		var plan: Dictionary = plans.get(peer, {})
		if plan.is_empty():
			plan = {"active": false, "count": 0, "wave": 0, "lull": false, "spin": 1.0, "since": 0.0, "until": 0.0,
				"origin": t[1], "front": 0.0, "was_wave": -1, "was_lull": false, "was_spin": 1.0}
			plans[peer] = plan
		plan.count = count
		var crowd: Vector2 = f[1]
		if crowd.length_squared() > 0.25 * f[0] * f[0]:  # they come from one side
			plan.front = crowd.angle()
		if not plan.active:
			if count >= _swarm_from:
				plan.active = true
				_turn_plan(peer, plan, false, f[2], now)
				plan.was_wave = -1
		elif count < _swarm_from * SWARM_KEEP:
			plan.active = false
		elif now >= plan.until:
			var lull: bool = not plan.lull and Dials.of("enemy_lull_time") > 0.0
			_turn_plan(peer, plan, lull, f[2], now)


## As a horde forms everybody is put at rest: its members are not looked at for a while, and nothing of an old mood or
## role may be left on them. (Enemies of another player's small crowd simply decide again at their next look.)
func _stand_down() -> void:
	use.fill(0)
	lunge.fill(0.0)
	haste.fill(1.0)
	quiet.fill(0.0)
	lift.fill(0.0)
	mood.fill(-1)
	wave.fill(-1)


## The swarm round a player changes its mind, starting at `origin`.
func _turn_plan(peer: int, plan: Dictionary, lull: bool, origin: Vector3, now: float) -> void:
	var rng := _world.rng
	plan.was_wave = plan.wave
	plan.was_lull = plan.lull
	plan.was_spin = plan.spin
	var seconds := Dials.of("enemy_lull_time" if lull else "enemy_wave_time") * rng.randf_range(0.8, 1.2)
	if not lull:
		plan.wave += 1
		plan.spin = 1.0 if rng.randf() < 0.5 else -1.0
	if Hooks.has_handlers("enemy.swarm"):
		var ctx := {"world": _world, "peer": peer, "count": plan.count, "lull": lull, "seconds": seconds}
		Hooks.emit("enemy.swarm", ctx)
		lull = bool(ctx.lull)
		seconds = float(ctx.seconds)
	plan.lull = lull
	plan.since = now
	plan.until = now + seconds
	plan.origin = origin


## The decision of enemy i, at `p`, about the player `peer` at `target_pos`, `dist` metres away level; `desired` is where
## the game would take it. Sets use, mix, near, haste, quiet and lift.
func think(i: int, def: EnemyDef, p: Vector3, peer: int, target_pos: Vector3, dist: float, desired: Vector3) -> void:
	var e := _enemies
	if horde.has(peer):
		# One of a horde: straight on, and not another thought for a while.
		think_at[i] = e._step_count + HORDE_THINK
		use[i] = 0
		lunge[i] = 0.0
		haste[i] = 1.0
		quiet[i] = 0.0
		lift[i] = 0.0
		mood[i] = -1
		wave[i] = -1
		return
	think_at[i] = e._step_count + THINK
	# One that fights for the players does as it is told, not as the mood takes it.
	if e.sides.side[i] == EnemySides.PLAYERS:
		quiet[i] = 0.0
		haste[i] = 1.0
		use[i] = 0
		lunge[i] = 0.0
		lift[i] = 0.0
		mood[i] = -1
		wave[i] = -1
		return
	var setup: Dictionary = _setups[e.etype[i]]
	use[i] = 0
	lunge[i] = 0.0
	haste[i] = 1.0
	lift[i] = 0.0
	var hurt := e.hp[i] < _hp[i]
	_hp[i] = e.hp[i]
	# A flyer is as high as it hangs above whoever it is after.
	if dist > AWARE or dist < 0.001 or absf(target_pos.y - p.y + def.fly_height) >= LEVEL_DY + def.fly_height * 0.5 \
			or e.hunt.off_ground.has(peer) or e.posts.has(i):
		wave[i] = -1
		if dist > AWARE:
			think_at[i] = e._step_count + FAR_THINK
		return
	# A new shot: between shots it moves the other way.
	if _shots[i] != e.attack_count[i]:
		_shots[i] = e.attack_count[i]
		if def.projectile != "":
			side[i] = -side[i]
	var plan: Dictionary = plans.get(peer, {})
	if not plan.is_empty() and plan.active and dist <= SWARM_RANGE and _share(i, 0.3819) < setup.swarm:
		quiet[i] = 0.0
		mood[i] = -1
		_swarm(i, def, setup, plan, p, target_pos, dist)
		return
	wave[i] = -1
	if _mood_time <= 0.0 or setup.time <= 0.0:
		quiet[i] = 0.0
		return
	var now := e.clock()
	if hurt and mood[i] >= 0 and not moods[mood[i]].strikes and not moods[mood[i]].on_charge:
		mood_until[i] = now  # it is not there to be shot at
	_scared(i, setup, p, peer, target_pos, dist, now)
	if mood[i] < 0 or now >= mood_until[i]:
		var pick := _pick(i, setup)
		if pick < 0:
			mood[i] = -1
			return
		var seconds := _lasting(i, pick)
		if Hooks.has_handlers("enemy.mood"):
			var ctx := {"world": _world, "enemy": i, "was": mood_of(i), "mood": moods[pick].id, "seconds": seconds}
			Hooks.emit("enemy.mood", ctx)
			seconds = float(ctx.seconds)
			for k in moods.size():
				if moods[k].id == str(ctx.mood):
					pick = k
					break
		_enter(i, pick, seconds)
	var def_mood := moods[mood[i]]
	if def_mood.strikes and def.projectile == "":
		lunge[i] = e.attack_range_of(i) * LUNGE
	# Only bites come round faster: a shot more is a shot more at any range.
	haste[i] = def_mood.haste if def.projectile == "" else 1.0
	_turn.world = _world
	_turn.enemy = i
	_turn.delta = THINK / 30.0
	_turn.target = peer
	_turn.target_position = target_pos
	_turn.distance = dist
	_turn.memory = e.memories[i]
	_turn.direction = desired
	_turn.facing = Vector3.ZERO
	_turn.side = side[i]
	_turn.lift = 0.0
	_turn.position = p
	_turn.yaw = e.yaw[i]
	_turn.reach = e.attack_range_of(i)
	_turn.pace = e.fx_speed[i]
	_turn.keep = 0.0 if def.projectile == "" else (def.preferred_range if def.preferred_range > 0.0 else def.attack_range * 0.7)
	_turn.mood_time = now - mood_from[i]
	_turn._targets = [[peer, target_pos]]
	var life := e.gen[i]
	if def_mood.steer.is_valid():
		def_mood.steer.call(_turn)
		if e.alive[i] == 0 or e.gen[i] != life:
			return
	side[i] = 1.0 if _turn.side >= 0.0 else -1.0
	lift[i] = maxf(_turn.lift, minf(1.2 - def.fly_height, 0.0))
	var way := Vector2(_turn.direction.x, _turn.direction.z).limit_length(1.0)
	var faces := _turn.facing != Vector3.ZERO
	_steer(i, def, setup, p, target_pos, dist, way, faces)


## Keeps `way` (flat, world) as a turn off the line to the target: with the drift of the path, and not into a wall.
func _steer(i: int, def: EnemyDef, setup: Dictionary, p: Vector3, target_pos: Vector3, dist: float, way: Vector2,
		faces: bool) -> void:
	var e := _enemies
	var toward := Vector2(target_pos.x - p.x, target_pos.z - p.z).normalized()
	var aside := Vector2(-toward.y, toward.x)
	var m := Vector2(way.dot(toward), way.dot(aside))
	var reach := e.attack_range_of(i) if def.projectile == "" else 3.0
	# The path bends and jinks, less so the nearer it gets.
	bend[i] = clampf(bend[i] * 0.3 + _world.rng.randf_range(-1.0, 1.0), -1.0, 1.0)
	if m.x > 0.3:
		m.y += bend[i] * BEND * setup.bend * clampf((dist - reach - 1.0) / 4.0, 0.0, 1.0)
		m = m.limit_length(1.0)
	if def.fly_height <= 0.0 and absf(m.y) > 0.3:
		var ahead := toward * m.x + aside * m.y
		ahead = ahead.normalized() * 1.5
		if _world.level.height_at(p.x + ahead.x, p.z + ahead.y) - p.y > EnemyWorld.STEP_UP:
			side[i] = -side[i]
			bend[i] = -bend[i]
			m.y = -m.y
	mix[i] = m
	near[i] = e.attack_range_of(i) * 0.7 if def.projectile == "" else 0.0
	# Not after getting closer: that is not being lost (EnemyWorld._stalled).
	if m.x < 0.7:
		e._since[i] = e.clock()
	use[i] = 2 if faces or (absf(m.y) > m.x and dist < 10.0) else 1


## A player who runs straight at it may send it off.
func _scared(i: int, setup: Dictionary, p: Vector3, peer: int, target_pos: Vector3, dist: float, now: float) -> void:
	if dist > CHARGE_NEAR or now < _scare_at[i]:
		return
	var v: Vector3 = _moving.get(peer, [Vector3.ZERO, Vector3.ZERO])[1]
	if (v.x * (p.x - target_pos.x) + v.z * (p.z - target_pos.z)) / dist < CHARGE_SPEED:
		return
	# One chance for one charge.
	_scare_at[i] = now + SCARE_PAUSE
	var chance: float = _flee if setup.flee < 0.0 else setup.flee
	if _world.rng.randf() >= chance:
		return
	var pick := _weighted(setup, true, false)
	if pick >= 0:
		_enter(i, pick, _lasting(i, pick))


## The next mood of enemy i, -1 for none: by weight. It comes at its player striking first, and never takes two moods in a
## row in which it does not.
func _pick(i: int, setup: Dictionary) -> int:
	return _weighted(setup, false, mood[i] < 0 or not moods[mood[i]].strikes)


func _weighted(setup: Dictionary, charged: bool, must_strike: bool) -> int:
	var weights: PackedFloat32Array = setup.weights
	var on_charge: PackedByteArray = setup.on_charge
	var total := 0.0
	for k in moods.size():
		if (on_charge[k] == 1) == charged and (moods[k].strikes or not must_strike):
			total += weights[k]
	if total <= 0.0:
		return -1
	var roll := _world.rng.randf() * total
	for k in moods.size():
		if (on_charge[k] == 1) == charged and (moods[k].strikes or not must_strike):
			roll -= weights[k]
			if roll < 0.0 and weights[k] > 0.0:
				return k
	return -1


func _lasting(i: int, k: int) -> float:
	var setup: Variant = _setups[_enemies.etype[i]]
	var long := moods[k].seconds
	return _world.rng.randf_range(long.x, maxf(long.x, long.y)) * _mood_time * (1.0 if setup == null else float(setup.time))


func _enter(i: int, k: int, seconds: float) -> void:
	var now := _enemies.clock()
	mood[i] = k
	mood_from[i] = now
	mood_until[i] = now + seconds
	quiet[i] = 0.0 if moods[k].strikes else mood_until[i]
	haste[i] = moods[k].haste if _enemies.defs[_enemies.etype[i]].projectile == "" else 1.0
	side[i] = 1.0 if _world.rng.randf() < 0.5 else -1.0


## Enemy i goes by its swarm's plan.
func _swarm(i: int, def: EnemyDef, setup: Dictionary, plan: Dictionary, p: Vector3, target_pos: Vector3,
		dist: float) -> void:
	var e := _enemies
	var reached := heard(plan, p)
	var number: int = plan.wave if reached else plan.was_wave
	var lull: bool = plan.lull if reached else plan.was_lull
	var spin: float = plan.spin if reached else plan.was_spin
	_take_role(i, setup, number)
	var ranged := def.projectile != ""
	var keep := 0.0
	if ranged:
		keep = def.preferred_range if def.preferred_range > 0.0 else def.attack_range * 0.7
	var reach := e.attack_range_of(i)
	var toward := Vector2(target_pos.x - p.x, target_pos.z - p.z) / dist
	var aside := Vector2(-toward.y, toward.x)
	var forward := 1.0
	var sideways := 0.0
	var faces := ranged
	haste[i] = 1.0 if lull or ranged else WAVE_HASTE
	if not ranged:
		lunge[i] = reach if lull else 0.0 if role[i] == 2 else reach * WAVE_LUNGE
	if lull:
		var ring := keep if ranged else reach + LULL_BACK
		forward = clampf((dist - ring) * 0.7, -1.0, 1.0)
		# All the same way round.
		sideways = -spin * 0.85
		faces = true
	elif role[i] == 0:
		if ranged:
			forward = clampf((dist - keep * 0.7) * 0.5, -0.6, 1.0)
			sideways = -spin * 0.35
		elif dist <= reach * 1.3 and e.attack_cd[i] > 0.0:
			sideways = -spin * 0.4
			forward = 0.5
	elif role[i] == 1:
		# Round to the far side of the crowd's front, the shorter way, then in.
		var mine := atan2(p.z - target_pos.z, p.x - target_pos.x)
		var goal: float = plan.front + side[i] * FLANK_ANGLE
		var off := angle_difference(mine, goal)
		if absf(off) > 0.9 and dist > (keep if ranged else reach) * 1.1:
			forward = clampf((dist - (keep if ranged else FLANK_RING)) * 0.5, -0.6, 0.7)
			sideways = -signf(off)
		elif ranged:
			forward = clampf((dist - keep) * 0.5, -0.8, 1.0)
			sideways = -spin * 0.7
	else:
		var ring := keep if ranged else HOLD_RING
		forward = clampf((dist - ring) * 0.5, -0.8, 1.0)
		sideways = -spin * 0.7
		faces = true
	if def.fly_height > 0.0 and not lull:
		# Flyers dip towards the ground as the wave comes on.
		lift[i] = maxf(-1.5, minf(1.2 - def.fly_height, 0.0))
	var way := (toward * forward + aside * sideways).limit_length(1.0)
	_steer(i, def, setup, p, target_pos, dist, way, faces)
