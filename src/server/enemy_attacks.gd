class_name EnemyAttacks
extends RefCounted
## Server: telegraphed attacks of enemies (EnemyAttackDef). An enemy carrying an item with `enemy_attacks`
## uses them on cooldown: the players get the telegraph, and `windup` seconds later the server checks who
## still stands in it. Cooldowns run at the enemy's attack speed; a stun holds them, but an attack under way
## lands all the same.
##
## An enemy also uses the abilities of its items that are made for it (AbilityDef.enemy_range), one or the other at a
## time.
##
## A boss does not pick at random: BossMind says what comes next, and at whom.
##
## The pauses between attacks are rules (Dials.RULES): "enemy_attack_pause", "enemy_attack_first_delay",
## "enemy_beam_rehit".
##
## A telegraph may carry "safe": [[position, radius], ...], circles nobody standing in them is hit in (a shape's `aim`
## puts them there), and "current": [speed, radius] (EnemyAttackDef.current).
##
## Hooks: "enemy.telegraph" (change or cancel what is shown and hit), "enemy.strike".

## Half the width of a player, and their height, for hit checks.
const PLAYER_RADIUS := 0.4
const PLAYER_HEIGHT := 1.7
## A blow on the ground does not reach a player this far above or below it.
const REACH_Y := 3.0
## Vines: how fast an enemy they throw flies at least from afar, m/s, how far from the caster's side it is held, metres,
## and how high, a share of the caster's height.
const THROW_SPEED := 30.0
const VINE_SIDE := 2.6
const VINE_HEIGHT := 0.75
## Where in its turn (0..1) a throw leaves.
const THROW_AT := 0.25
## Volley: a target that has got this many times farther than `max_range` since the attack began is let go.
const VOLLEY_SLACK := 1.25
## Volley: how high on a body its shots are aimed, metres for one of ordinary size.
const CHEST := 1.0
## How far behind a box of a telegraph's "lee" its current does not reach, metres.
const LEE_REACH := 9.0

var world: World
## slot -> {"gen", "cooldowns": {attack id: seconds}, "abilities": {ability id: seconds}, "wait": seconds, "busy": seconds}
var carriers: Dictionary = {}
## Attacks under way: {"def", "slot" (-1: nobody's), "gen", "time": seconds to the strike, "left": seconds a
## beam still burns, "telegraph", "hits": {peer: seconds}, "shoved": {slot: true} by a wave, "flown": the attack is the
## enemy in "slot" itself, flying, "struck": the blow has landed}
var casts: Array[Dictionary] = []
## Those who walk on while they attack (EnemyAttackDef.moves): slot -> [gen, seconds left, share of their speed].
var _striding: Dictionary = {}
## What bosses choose by.
var boss_mind: BossMind
var _next_id := 0
## Where the targets of the attack that is being cast will be as it lands ([[code, feet], ...]); empty: where they are.
var _foreseen: Array = []
## The enemy using an ability right now, and where it aims (World.ref_aim).
var _aiming := -1
var _aim := Vector3.FORWARD


func _init(p_world: World) -> void:
	world = p_world
	boss_mind = BossMind.new(self)


## Looks at a new enemy, or one that gained items: does it carry attacks?
func watch(slot: int) -> void:
	var ids := attacks_of(slot)
	var abilities := abilities_of(slot)
	var gen := int(world.enemies.gen[slot])
	var c: Dictionary = carriers.get(slot, {})
	if c.is_empty() or c.gen != gen:
		if ids.is_empty() and abilities.is_empty():
			carriers.erase(slot)
			return
		c = {"gen": gen, "cooldowns": {}, "abilities": {}, "wait": Dials.of("enemy_attack_first_delay"), "busy": 0.0}
		carriers[slot] = c
	for id: String in ids:
		if not c.cooldowns.has(id):
			c.cooldowns[id] = 0.0
	for id: String in abilities:
		if not c.abilities.has(id):
			c.abilities[id] = 0.0


## The abilities the enemy's items give it that an enemy can use: id -> copies.
func abilities_of(slot: int) -> Dictionary:
	var out := Abilities.owned(world.enemies.items[slot])
	for id: String in out.keys():
		var def: AbilityDef = Content.abilities[id]
		if def.enemy_range <= 0.0 or not def.use.is_valid():
			out.erase(id)
	return out


## Enemy `slot` uses an ability at a player standing at `feet`, `size` times as big as an ordinary one.
func use_ability(def: AbilityDef, slot: int, feet: Vector3, size: float = 1.0) -> void:
	var e := world.enemies
	var from := e.center_of(slot)
	var to := feet + Vector3(0.0, 1.1 * size, 0.0) - from
	if Vector2(to.x, to.z).length_squared() > 0.0001:
		e.yaw[slot] = atan2(-to.x, -to.z)
	e.attack_count[slot] = (e.attack_count[slot] + 1) % 256  # clients play the attack animation
	var me := {"kind": "enemy", "id": slot}
	var stacks := int(Abilities.owned(e.items[slot]).get(def.id, 1))
	_aiming = slot
	_aim = to.normalized() if to.length_squared() > 0.0001 else Vector3.FORWARD
	def.use.call(world, me, stacks)
	world.push_event(["ability", 0, Abilities.index_of(def.id), e.pos[slot], 0])
	Hooks.emit("ability.used", {"world": world, "caster": me, "ability": def.id, "stacks": stacks})
	_aiming = -1


## Where an enemy aims: at its target while it uses an ability, the way it faces otherwise.
func aim_of(slot: int) -> Vector3:
	return _aim if slot == _aiming else PlayerMotor.aim_dir(world.enemies.yaw[slot], 0.0)


## The attacks the enemy's items give it.
func attacks_of(slot: int) -> Array[String]:
	var out: Array[String] = []
	var given: Variant = world.boss_fight.attacks_for(slot) if world.boss_fight else null
	if given != null:
		for id: Variant in given as Array:
			if Content.enemy_attacks.has(str(id)):
				out.append(str(id))
		return out
	for item_id: String in world.enemies.items[slot]:
		var item: ItemDef = Content.items.get(item_id)
		if item == null:
			continue
		for id: Variant in item.enemy_attacks:
			if Content.enemy_attacks.has(str(id)) and str(id) not in out:
				out.append(str(id))
	return out


## For a new run.
func clear() -> void:
	end_casts()
	carriers.clear()
	_striding.clear()


## Whether enemy `slot` is in an attack it walks on in.
func is_striding(slot: int) -> bool:
	return _striding.has(slot) and _striding[slot][0] == world.enemies.gen[slot]


## The share of its speed enemy `slot` has while it attacks; 1 when it is in no such attack.
func stride(slot: int) -> float:
	return _striding[slot][2] if is_striding(slot) else 1.0


func _step_striding(dt: float) -> void:
	var e := world.enemies
	for slot: int in _striding.keys():
		_striding[slot][1] -= dt * e.time_of(slot)
		if _striding[slot][1] <= 0.0 or e.alive[slot] == 0 or not is_striding(slot):
			_striding.erase(slot)


## The size of the target standing at `feet`.
func _size_at(feet: Vector3, targets: Array) -> float:
	for t: Array in targets:
		if t[1] == feet:
			return world.enemies.sides.size_of(t[0])
	return 1.0


## Calls off the attacks under way; the enemies keep theirs for later.
func end_casts() -> void:
	_end(casts)
	for c in casts:
		_let_go(c)
	casts.clear()


## Calls off the attacks of the enemy in `slot`, or with `id` >= 0 the one telegraph of that id.
func end_casts_of(slot: int, id: int = -1) -> void:
	var over: Array = []
	for i in range(casts.size() - 1, -1, -1):
		var c := casts[i]
		if (c.telegraph.id == id) if id >= 0 else c.slot == slot:
			over.append(c)
			casts.remove_at(i)
			_let_go(c)
	_end(over)


func step(dt: float) -> void:
	_step_casts(dt)
	if not _striding.is_empty():
		_step_striding(dt)
	var targets := world.alive_player_targets()
	var e := world.enemies
	for slot: int in carriers.keys():
		var c: Dictionary = carriers[slot]
		if e.alive[slot] == 0 or e.gen[slot] != c.gen:
			carriers.erase(slot)
			continue
		var own_dt := dt * e.time_of(slot)
		var rate := e.fx_attack[slot]
		for id: String in c.cooldowns:
			c.cooldowns[id] -= own_dt * rate
		for id: String in c.abilities:
			c.abilities[id] -= own_dt * rate
		c.busy -= own_dt
		c.wait -= own_dt * rate
		if c.busy > 0.0 or c.wait > 0.0 or e.fx_stun[slot] == 1 or e.appearing[slot] > 0.0 or e.hold_time[slot] > 0.0 or e.tossed[slot] != 0 \
				or targets.is_empty() or own_dt <= 0.0:
			continue
		# Whom this one may go for: the players, or what its side says.
		var foes := e.sides.aimed(slot, targets)
		if foes.is_empty():
			continue
		var nearest: Vector3 = foes[0][1] if e.sides.active else _nearest(e.pos[slot], foes)
		var dist := Vector2(nearest.x - e.pos[slot].x, nearest.z - e.pos[slot].z).length()
		if e.sides.active:
			dist = maxf(dist - e.sides.extra_reach(foes[0][0]), 0.0)
		if not e.defs[e.etype[slot]].boss.is_empty():
			_step_boss(slot, c, foes, nearest, dist)
			continue
		# Whoever hangs right over it is far from it all the same, for what reaches up there.
		var flies := is_up(nearest)
		var away := maxf(dist, nearest.y - e.pos[slot].y) if flies else dist
		var ready: Array[String] = []
		var high: Array[String] = []
		for id: String in c.cooldowns:
			var def: EnemyAttackDef = Content.enemy_attacks[id]
			if c.cooldowns[id] <= 0.0 and (away if def.air else dist) >= def.min_range * grown(def, slot) \
					and dist <= def.max_range * grown(def, slot):
				ready.append(id)
				if def.air:
					high.append(id)
		if flies and not high.is_empty():
			ready = high
		var attacks := ready.size()
		for id: String in c.abilities:
			if c.abilities[id] <= 0.0 and dist <= (Content.abilities[id] as AbilityDef).enemy_range:
				ready.append(id)
		if ready.is_empty():
			continue
		var at := world.rng.randi() % ready.size()
		var pick: String = ready[at]
		if at >= attacks:
			_use(pick, slot, c, nearest, foes)
			continue
		var def: EnemyAttackDef = Content.enemy_attacks[pick]
		c.cooldowns[pick] = def.cooldown
		cast(def, slot, e.pos[slot])


## A boss is free to attack: with what and at whom is its mind's choice, but for the abilities of its cards, which take
## their turn among the attacks by chance. `nearest`: the feet of the nearest target, `dist` metres off.
func _step_boss(slot: int, c: Dictionary, foes: Array, nearest: Vector3, dist: float) -> void:
	var pick := boss_mind.choose(slot, c, foes)
	var able: Array = c.abilities.keys().filter(func(id: String) -> bool:
		return c.abilities[id] <= 0.0 and dist <= (Content.abilities[id] as AbilityDef).enemy_range)
	if not able.is_empty() and (pick.is_empty() or world.rng.randf() < able.size() / (able.size() + 2.0)):
		_use(able[world.rng.randi() % able.size()], slot, c, nearest, foes)
		return
	if pick.is_empty():
		return
	var def: EnemyAttackDef = Content.enemy_attacks[pick[0]]
	c.cooldowns[def.id] = def.cooldown
	if cast(def, slot, world.enemies.pos[slot], 1.0, pick[1]):
		boss_mind.begun(slot, c, def.id)


func _use(id: String, slot: int, c: Dictionary, feet: Vector3, foes: Array) -> void:
	var ability: AbilityDef = Content.abilities[id]
	c.abilities[id] = ability.cooldown
	c.wait = Dials.of("enemy_attack_pause")
	use_ability(ability, slot, feet, _size_at(feet, foes))


## How many times farther an attack reaches for the size of enemy `slot`: one struck out of its own body does, one
## that comes down on the players does not.
func grown(def: EnemyAttackDef, slot: int) -> float:
	if slot < 0 or not def.grows or def.shape in ["leap", "dive", "summon", "vines", "volley"] or def.at != "self":
		return 1.0
	return world.enemies.scale_of(slot)


## How fast the attack of enemy `slot` (-1: nobody's) runs.
func _rate(slot: int) -> float:
	return world.enemies.time_of(slot) if slot >= 0 else Dials.of("enemy_time")


## Starts an attack of enemy `slot` (-1: nobody's) standing at `from`: shows the telegraph now and strikes
## after the windup. Returns false if a hook cancelled it. `size`: how big the one is that nobody's attack stands for (a boss
## on its way); an enemy's own is that of its body. `foe`: the code of the target it is meant for, and then
## it goes where they and the others will be as it lands (BossMind); 0: for the nearest, where they stand.
func cast(def: EnemyAttackDef, slot: int, from: Vector3, size: float = 1.0, foe: int = 0) -> bool:
	var sides := world.enemies.sides
	var targets := sides.aimed(slot, world.alive_player_targets())
	var nearest := from + Vector3.FORWARD
	# A volley leads its targets by itself, shot by shot.
	if foe != 0 and def.shape != "volley":
		targets = boss_mind.foresee(targets, boss_mind.looks_ahead(def), from)
	var meant := targets.filter(func(t: Array) -> bool: return t[0] == foe) if foe != 0 else []
	if not meant.is_empty():
		nearest = meant[0][1]
	elif not targets.is_empty():
		nearest = targets[0][1] if sides.active else _nearest(from, targets)
	var to := nearest - from
	var yaw := atan2(-to.x, -to.z) if Vector2(to.x, to.z).length_squared() > 0.0001 else 0.0
	var big := world.enemies.scale_of(slot) if slot >= 0 else size
	if not def.grows:
		big = 1.0
	_next_id += 1
	var t := {"id": _next_id, "attack": def.id, "enemy": slot, "shape": def.shape, "points": [_on_ground(from)],
		"yaw": yaw, "radius": def.radius * big, "reach": def.reach * big, "angle": def.angle, "count": def.count,
		"length": def.length * big, "width": def.width * big, "spin": deg_to_rad(def.spin), "beam_height": def.beam_height, "values": def.values.duplicate(true),
		"windup": def.windup, "active": 0.0, "sound": def.warn_sound, "size": big}
	# An ally's attack hurts no player: clients show it as theirs.
	if slot >= 0 and sides.is_ally(slot):
		t.friendly = true
	if def.current > 0.0:
		t.current = [def.current, def.current_radius]
	var pulled: Array = []  # [enemy id, point] of those vines pull out of the ground
	var own: AttackShapeDef = Content.attack_shapes.get(def.shape)
	match def.shape if own == null else "circle":
		"circle":
			if def.at == "players":
				var points: Array = []
				for target: Array in targets.slice(0, maxi(def.count, 0)):
					points.append(_on_ground(target[1]))
				if points.is_empty():
					return false
				t.points = points
			elif def.at == "target":
				if targets.is_empty():
					return false
				t.points = [_on_ground(nearest)]
		"leap":
			t.points = [_on_ground(nearest)]
		"dive":
			# At one high in the air where it is, not at the ground far below it.
			var under := _on_ground(nearest)
			t.points = [nearest if nearest.y - under.y > REACH_Y else under]
		"beams":
			t.active = def.duration
			t.yaw = world.rng.randf() * TAU
			t.spin = t.spin * (1.0 if world.rng.randf() < 0.5 else -1.0)
			if not meant.is_empty():
				_cut_off(t, from, foe, yaw)
		"summon":
			t.summon = _summon_list(def, from)
			if t.summon.is_empty():
				return false
			t.points = t.summon.map(func(s: Array) -> Vector3: return s[1])
			t.radius = 1.0
		"wave":
			t.points = [_on_ground(from + PlayerMotor.aim_dir(yaw, 0.0) * float(t.reach))]
			t.active = def.duration
			t.height = def.height
			t.from = t.radius
		"vines":
			t.held = _seize(def, slot, from, float(t.radius))
			pulled = _summon_list(def, from).slice(0, maxi(_throws_of(def) - (t.held as Array).size(), 0))
			var n := (t.held as Array).size() + pulled.size()
			var thrown: EnemyAttackDef = Content.enemy_attacks.get(def.throws)
			if n == 0 or slot < 0 or thrown == null or thrown.shape != "circle":
				return false
			t.active = def.duration * n / maxi(def.count, 1)
		"volley":
			if targets.is_empty() or not Content.projectiles.has(def.projectile):
				return false
			t.active = def.duration
			t.muzzle = from + Basis(Vector3.UP, yaw) * def.muzzle * big
			if def.pickup.is_finite():
				t.pickup = from + Basis(Vector3.UP, yaw) * def.pickup * big
	if def.lob != "" and slot >= 0:
		t.muzzle = world.enemies.center_of(slot) + Vector3(0.0, world.enemies.height_of(slot) * 0.5, 0.0)
	if _is_held(def):
		t.active = def.duration
	if own and own.aim.is_valid():
		_foreseen = targets if foe != 0 else []
		own.aim.call(world, t)
		_foreseen = []
	var ctx := {"world": world, "enemy": slot, "attack": def.id, "telegraph": t, "cancel": false}
	Hooks.emit("enemy.telegraph", ctx)
	if ctx.cancel:
		return false
	if def.shape == "vines":
		_lift(t, slot, pulled)
	_begin(def, slot, t)
	return true


## Beams meant for somebody start beside them and turn the way that meets them: against their run.
func _cut_off(t: Dictionary, from: Vector3, foe: int, yaw: float) -> void:
	var to := PlayerMotor.aim_dir(yaw, 0.0)
	var v := velocity_of(foe)
	# Above 0 they run round the caster the way a yaw grows.
	var run := to.z * v.x - to.x * v.z
	var way := signf(run) if absf(run) > 1.0 else -signf(float(t.spin))
	t.yaw = yaw + way * PI / maxi(int(t.count), 1) * 0.8
	t.spin = -way * absf(float(t.spin))


## For a mod's shape (AttackShapeDef.aim): the living players as [[peer, feet], ...], where they will be as the blow lands
## when a boss means it so, where they stand otherwise.
func aims_at() -> Array:
	if _foreseen.is_empty():
		return world.alive_player_targets()
	return _foreseen.filter(func(t: Array) -> bool: return t[0] > 0)


## An attack is under way: the caster stands and plays it, and the players see its telegraph.
func _begin(def: EnemyAttackDef, slot: int, t: Dictionary, flown: bool = false) -> void:
	var gen := 0
	if slot >= 0:
		var e := world.enemies
		gen = e.gen[slot]
		var busy := float(t.windup) + float(t.active) + def.recover
		var c: Dictionary = carriers.get(slot, {})
		if not c.is_empty():
			c.busy = busy
			c.wait = busy + Dials.of("enemy_attack_pause")
		# One thrown is in the air until it lands: that time does not count for it.
		if def.moves > 0.0 and not flown:
			_striding[slot] = [gen, busy, def.moves]
		else:
			e.rooted[slot] = def.recover if flown else busy
		e.strike_wait[slot] = -1.0
		e.attack_cd[slot] = maxf(e.attack_cd[slot], busy)
		if not flown:
			if Content.attack_shapes.has(def.shape) or def.at == "target" \
						or def.shape in ["cone", "leap", "dive", "wave", "vines", "volley"]:
				e.yaw[slot] = t.yaw
			# Clients play the attack animation.
			e.attack_count[slot] = (e.attack_count[slot] + 1) % 256
	casts.append({"def": def, "slot": slot, "gen": gen, "time": float(t.windup), "left": float(t.active),
		"telegraph": t, "hits": {}, "shoved": {}, "flown": flown, "thrown": 0, "struck": false})
	for rp: int in world.ready_peers:
		if world._reachable(rp):
			world._s_telegraph.rpc_id(rp, t)


## The attacks under way as a player joining now should see them.
func telegraphs() -> Array:
	var out: Array = []
	for c: Dictionary in casts:
		var t: Dictionary = c.telegraph.duplicate()
		t.windup = maxf(c.time, 0.0)
		if t.shape == "beams":
			t.active = c.left
			# Where the beams have turned to meanwhile.
			t.yaw = float(t.yaw) + float(t.spin) * (float(c.telegraph.active) - float(c.left))
		elif t.shape == "wave":
			t.active = c.left
			t.from = wave_radius(c.telegraph, float(c.telegraph.active) - float(c.left))
		elif t.shape == "vines":
			t.active = c.left
			t.held = (t.held as Array).slice(int(c.thrown))
		elif t.shape == "volley":
			t.active = c.left
			t.fired = c.thrown
		elif _is_held(c.def):
			t.active = c.left
		out.append(t)
	return out


func _step_casts(dt: float) -> void:
	var done: Array = []
	var i := 0
	while i < casts.size():
		var c: Dictionary = casts[i]
		var e := world.enemies
		if c.slot >= 0 and (e.alive[c.slot] == 0 or e.gen[c.slot] != c.gen):
			done.append(c)
			casts.remove_at(i)
			_let_go(c)
			continue
		if c.flown and e.tossed[c.slot] != EnemyWorld.THROWN and c.time > dt * 2.0:
			done.append(c)  # caught in the air
			casts.remove_at(i)
			continue
		var finished := false
		var own_dt := dt * _rate(c.slot)
		if c.time > 0.0:
			c.time -= own_dt
			if c.def.shape == "dive" and c.slot >= 0 and c.time <= c.def.duration and not c.has("swooped"):
				_swoop(c)
			if c.time <= 0.0:
				finished = not _strike(c) or (c.def.shape not in ["beams", "wave", "vines", "volley"] and not _is_held(c.def))
		else:
			c.left -= own_dt
			match c.def.shape:
				"wave":
					_roll(c, own_dt)
				"vines":
					_throw(c)
				"volley":
					_fire(c)
				"beams":
					_burn(c, own_dt)
				_:
					_hold(c, own_dt)
			finished = c.left <= 0.0
		# A strike can end the run, and a new run clears the list.
		if i >= casts.size() or casts[i] != c:
			return
		if finished:
			done.append(c)
			casts.remove_at(i)
			_let_go(c)
		else:
			i += 1
	_end(done)


## Tells the clients that these casts are over, and which of them had landed their blow: a client whose own clock has
## not got there yet shows it then. One called off shows none.
func _end(over: Array) -> void:
	if over.is_empty():
		return
	var ids := over.map(func(c: Dictionary) -> int: return c.telegraph.id)
	var struck := over.filter(func(c: Dictionary) -> bool: return c.struck).map(
		func(c: Dictionary) -> int: return c.telegraph.id)
	for rp: int in world.ready_peers:
		if world._reachable(rp):
			world._s_telegraph_end.rpc_id(rp, ids, struck)


## Whether an attack goes on after its blow because its shape, a mod's, says so (AttackShapeDef.hold).
static func _is_held(def: EnemyAttackDef) -> bool:
	var own: AttackShapeDef = Content.attack_shapes.get(def.shape)
	return own != null and own.hold.is_valid()


## One tick of an attack that a mod's shape keeps up. Let go early, the caster is free that much sooner.
func _hold(c: Dictionary, dt: float) -> void:
	var own: AttackShapeDef = Content.attack_shapes.get(c.def.shape)
	if own == null or not own.hold.is_valid():
		c.left = 0.0  # reloaded without it
	elif not own.hold.call(world, c.telegraph, c.slot, dt):
		if c.slot >= 0 and c.left > 0.0:
			var e := world.enemies
			var rest: float = c.def.recover
			e.rooted[c.slot] = minf(e.rooted[c.slot], rest)
			if is_striding(c.slot):
				_striding[c.slot][1] = minf(_striding[c.slot][1], rest)
			e.attack_cd[c.slot] = minf(e.attack_cd[c.slot], rest)
			if carriers.has(c.slot):
				carriers[c.slot].busy = minf(carriers[c.slot].busy, rest)
				carriers[c.slot].wait = minf(carriers[c.slot].wait, rest + Dials.of("enemy_attack_pause"))
		c.left = 0.0


## A diving enemy leaves its height: it comes down into the circle as it strikes, and stays there while it recovers.
func _swoop(c: Dictionary) -> void:
	c.swooped = true
	var seconds := maxf(float(c.time), 0.05)
	world.enemies.hold(c.slot, c.telegraph.points[0], seconds + (c.def as EnemyAttackDef).recover, seconds)


## The moment a telegraphed attack lands. False if a hook cancelled it.
func _strike(c: Dictionary) -> bool:
	var def: EnemyAttackDef = c.def
	var t: Dictionary = c.telegraph
	var ctx := {"world": world, "enemy": c.slot, "attack": def.id, "telegraph": t, "cancel": false}
	Hooks.emit("enemy.strike", ctx)
	if ctx.cancel:
		return false
	c.struck = true  # set before anything below that may end the attack
	match def.shape:
		"beams":
			return true
		"vines":
			if def.hit_sound != "":
				world.push_event(["bosssfx", def.hit_sound, t.points[0]])
			return true
		"volley":
			_fire(c)
			return true
		"summon":
			_summon(t)
		"leap":
			if c.slot >= 0:
				var at: Vector3 = t.points[0]
				at.y += world.enemies.defs[world.enemies.etype[c.slot]].fly_height
				world.enemies.pos[c.slot] = at
				world.enemies.vel[c.slot] = Vector3.ZERO
	if def.hit_sound != "":
		world.push_event(["bosssfx", def.hit_sound, t.points[0]])
	if def.shape == "summon":
		return true
	var sides := world.enemies.sides
	for target: Array in sides.victims(c.slot, world.alive_player_targets()):
		# (A mod's shape may have met somebody on its way down.)
		if not c.hits.has(target[0]) and _inside(def, t, target[1], sides.width_of(target[0])):
			_hit(c, target[0])
			c.hits[target[0]] = INF  # a wave that follows passes it by
	if def.shove:
		_shove(c)
	var own: AttackShapeDef = Content.attack_shapes.get(def.shape)
	if own and own.strike.is_valid():
		own.strike.call(world, t, c.slot if c.slot >= 0 and world.enemies.alive[c.slot] == 1 else -1)
	return true


## Whether a body this wide standing at `feet` is in a circle, a cone or a mod's shape.
func _inside(def: EnemyAttackDef, t: Dictionary, feet: Vector3, radius: float) -> bool:
	var own: AttackShapeDef = Content.attack_shapes.get(def.shape)
	if is_safe(t, feet):
		return false
	for point: Vector3 in t.points:
		# A long shape lies on the ground as it goes up and down; the others are as level as where they are.
		var rise := feet.y - (world.level.ground_along(point, feet.x, feet.z) if own and own.drape else point.y)
		if rise < -REACH_Y or rise > def.reach_up or (def.height > 0.0 and def.shape != "wave" and rise > def.height):
			continue
		var d := Vector2(feet.x - point.x, feet.z - point.z)
		if own:
			if own.touches(t, point, feet, radius):
				return true
		elif def.shape == "cone":
			if d.length() > float(t.reach) + radius:
				continue
			var ahead := Vector2(-sin(t.yaw), -cos(t.yaw))
			if d.length() < 1.0 or absf(ahead.angle_to(d)) <= deg_to_rad(t.angle):
				return true
		elif d.length() <= float(t.radius) + radius:
			return true
	return false


## One tick of burning beams.
func _burn(c: Dictionary, dt: float) -> void:
	var def: EnemyAttackDef = c.def
	var t: Dictionary = c.telegraph
	for peer: int in c.hits.keys():
		c.hits[peer] -= dt
		if c.hits[peer] <= 0.0:
			c.hits.erase(peer)
	var turned := float(t.yaw) + float(t.spin) * (float(t.active) - float(c.left))
	var origin: Vector3 = t.points[0]
	var beam_y := origin.y + float(t.beam_height)
	var sides := world.enemies.sides
	for target: Array in sides.victims(c.slot, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		var body := sides.size_of(target[0])
		if c.hits.has(target[0]) or feet.y > beam_y + 0.2 or feet.y + PLAYER_HEIGHT * body < beam_y:
			continue
		var d := Vector2(feet.x - origin.x, feet.z - origin.z)
		for k in int(t.count):
			var a := turned + TAU * k / int(t.count)
			var dir := Vector2(-sin(a), -cos(a))
			var along := d.dot(dir)
			if along >= 0.0 and along <= float(t.length) and absf(d.cross(dir)) <= float(t.width) * 0.5 + sides.width_of(target[0]):
				# Whoever stands behind cover (a telegraph's "cover") is in its shadow.
				if d.length() > beam_reach(t.get("cover", []), origin, d.normalized(), float(t.length), beam_y) + 0.3:
					continue
				c.hits[target[0]] = Dials.of("enemy_beam_rehit")
				_hit(c, target[0])
				break


## How far a beam from `origin` along `dir` (flat, of length 1) runs at height `beam_y` before cover stops it: a
## telegraph's "cover" is boxes [centre, size, yaw], usually the solids raised for that attack.
## `length` when nothing is in the way. The client draws the beam this long (BossView).
static func beam_reach(cover: Array, origin: Vector3, dir: Vector2, length: float, beam_y: float) -> float:
	var reach := length
	for box: Array in cover:
		var center: Vector3 = box[0]
		var half: Vector3 = (box[1] as Vector3) * 0.5
		if absf(beam_y - center.y) > half.y:
			continue
		# the ray against the box, in the box's own frame
		var from := Vector2(origin.x - center.x, origin.z - center.z).rotated(float(box[2]))
		var way := dir.rotated(float(box[2]))
		var enter := 0.0
		var leave := reach
		for axis in 2:
			var side := half.x if axis == 0 else half.z
			if absf(way[axis]) < 0.0001:
				if absf(from[axis]) > side:
					leave = -1.0
				continue
			var a := (-side - from[axis]) / way[axis]
			var b := (side - from[axis]) / way[axis]
			enter = maxf(enter, minf(a, b))
			leave = minf(leave, maxf(a, b))
		if enter <= leave:
			reach = enter
	return reach


## Flings the enemies in a circle, a cone or a mod's shape out of it.
func _shove(c: Dictionary) -> void:
	var e := world.enemies
	for i in e.size:
		if e.alive[i] == 1 and i != c.slot and _inside(c.def, c.telegraph, _feet(i), e.radius_of(i)):
			c.shoved[i] = true
			e.toss(i, _push(c, e.pos[i]))


## Where the feet of an enemy are, or would be if it did not fly.
func _feet(i: int) -> Vector3:
	return world.enemies.pos[i] - Vector3(0.0, world.enemies.defs[world.enemies.etype[i]].fly_height, 0.0)


## How the attack flings a body at `at`: away from where it landed, and up.
func _push(c: Dictionary, at: Vector3) -> Vector3:
	var t: Dictionary = c.telegraph
	var from: Vector3 = t.points[0]
	for p: Vector3 in t.points:
		if p.distance_squared_to(at) < from.distance_squared_to(at):
			from = p
	var away := Vector3(at.x - from.x, 0.0, at.z - from.z)
	var dir := away.normalized() if away.length_squared() > 0.01 else PlayerMotor.aim_dir(t.yaw, 0.0)
	return dir * c.def.knock + Vector3(0.0, c.def.knock_up, 0.0)


## Whether `feet` stand in one of the circles the telegraph leaves dry ("safe").
static func is_safe(t: Dictionary, feet: Vector3) -> bool:
	for safe: Array in t.get("safe", []):
		if Vector2(feet.x - (safe[0] as Vector3).x, feet.z - (safe[0] as Vector3).z).length() <= float(safe[1]):
			return true
	return false


## Where the current of one telegraph carries whoever has its feet at `feet`, m/s. Server and clients.
static func current_of(t: Dictionary, feet: Vector3) -> Vector3:
	var current: Array = t.get("current", [])
	# An ally's attack drags no player.
	if current.is_empty() or t.get("friendly", false):
		return Vector3.ZERO
	var to: Vector3 = (t.points[0] as Vector3) - feet
	var flat := Vector3(to.x, 0.0, to.z)
	var away := flat.length()
	# Nothing right at the middle, so nobody shakes about there.
	if away > float(current[1]) or away < 1.0:
		return Vector3.ZERO
	var way := flat / away
	# "within": [middle, radius]: it carries nobody farther than that from the middle.
	var within: Array = t.get("within", [])
	if not within.is_empty() and Vector2(feet.x - (within[0] as Vector3).x,
			feet.z - (within[0] as Vector3).z).length() > float(within[1]):
		return Vector3.ZERO
	# "lee": boxes [centre, size, yaw] that shelter whoever stands just behind one of them, down the current.
	var lee: Array = t.get("lee", [])
	if not lee.is_empty() \
			and beam_reach(lee, feet, Vector2(way.x, way.z), LEE_REACH, feet.y + 1.0) < LEE_REACH:
		return Vector3.ZERO
	# "aloft": [height, times]: that much harder on whoever is so high above where it leads.
	var aloft: Array = t.get("aloft", [])
	var high := not aloft.is_empty() and feet.y - (t.points[0] as Vector3).y > float(aloft[0])
	return way * float(current[0]) * (float(aloft[1]) if high else 1.0)


## The currents of the attacks under way at `feet`.
func current_at(feet: Vector3) -> Vector3:
	var out := Vector3.ZERO
	var kinds := {}
	for c: Dictionary in casts:
		out += current_share(c.telegraph, feet, kinds)
	return out


## What the current of `t` adds to those counted already. The currents of one "current_kind" do not add up: the
## strongest of them counts, and `kinds` holds it. Server and clients.
static func current_share(t: Dictionary, feet: Vector3, kinds: Dictionary) -> Vector3:
	var one := current_of(t, feet)
	var kind: String = t.get("current_kind", "")
	if kind == "":
		return one
	var strongest: Vector3 = kinds.get(kind, Vector3.ZERO)
	if one.length_squared() <= strongest.length_squared():
		return Vector3.ZERO
	kinds[kind] = one
	return one - strongest


## How far from its middle a wave is `seconds` after the blow. Server and clients.
static func wave_radius(t: Dictionary, seconds: float) -> float:
	return lerpf(float(t.from), maxf(t.length, t.from), clampf(seconds / maxf(t.active, 0.01), 0.0, 1.0))


## Whether a wave runs over ground this high: it does not get up on a cliff or down one. Server and clients.
static func wave_reaches(t: Dictionary, ground: float) -> bool:
	return absf(ground - (t.points[0] as Vector3).y) <= REACH_Y


## One tick of the ring running out: each body once, if it has its feet near the ground.
func _roll(c: Dictionary, dt: float) -> void:
	var def: EnemyAttackDef = c.def
	var t: Dictionary = c.telegraph
	var gone := float(t.active) - float(c.left)
	var half := float(t.width) * 0.5
	var inner := wave_radius(t, gone - dt) - half
	var outer := wave_radius(t, gone) + half
	var origin: Vector3 = t.points[0]
	var meets := func(feet: Vector3, radius: float) -> bool:
		var d := Vector2(feet.x - origin.x, feet.z - origin.z).length()
		if d < inner - radius or d > outer + radius:
			return false
		var ground := world.level.height_at(feet.x, feet.z)
		return wave_reaches(t, ground) and (def.height <= 0.0 or feet.y - ground <= def.height)
	for target: Array in world.enemies.sides.victims(c.slot, world.alive_player_targets()):
		if not c.hits.has(target[0]) and meets.call(target[1], world.enemies.sides.width_of(target[0])):
			c.hits[target[0]] = INF
			_hit(c, target[0], def.damage if def.wave_damage < 0.0 else def.wave_damage)
	if not def.shove:
		return
	var e := world.enemies
	for i in e.size:
		if e.alive[i] == 1 and i != c.slot and not c.shoved.has(i) and meets.call(_feet(i), e.radius_of(i)):
			c.shoved[i] = true
			e.toss(i, _push(c, e.pos[i]))


## How many enemies vines throw.
func _throws_of(def: EnemyAttackDef) -> int:
	return roundi(def.count * (1.0 + def.per_player * (maxi(world.run_player_count(), 1) - 1)))


## The enemies vines take, nearest first: [[slot, generation], ...]. None that something holds in the air already.
func _seize(def: EnemyAttackDef, slot: int, from: Vector3, radius: float) -> Array:
	var e := world.enemies
	var out: Array = []
	for i in e.nearest(from, radius, e.size, [slot], true):
		if out.size() >= _throws_of(def):
			break
		if e.sides.opposed(i, slot):
			continue
		if e.defs[e.etype[i]].boss.is_empty() and e.appearing[i] <= 0.0 and e.hold_time[i] <= 0.0 and e.tossed[i] == 0:
			out.append([i, e.gen[i]])
	return out


## The vines draw their enemies up to the caster's sides, where they hang until they are thrown.
func _lift(t: Dictionary, slot: int, pulled: Array) -> void:
	var e := world.enemies
	for s: Array in pulled:
		var i := e.spawn(s[0], s[1], {}, _summoned_health())
		if i >= 0:
			e.sides.inherit(i, slot)
			t.held.append([i, e.gen[i]])
	var middle := e.pos[slot]
	var out := e.radius_of(slot) + VINE_SIDE * e.scale_of(slot)
	for k: int in (t.held as Array).size():
		# By turns on its right and on its left, the later ones further round.
		var a := float(t.yaw) + (-1.0 if k % 2 == 0 else 1.0) * (0.9 + 0.55 * (k >> 1))
		var at := middle + PlayerMotor.aim_dir(a, 0.0) * out
		at.y = maxf(middle.y + e.height_of(slot) * VINE_HEIGHT, world.level.height_at(at.x, at.z) + 1.0)
		e.pull_out(t.held[k][0], at, float(t.windup) + float(t.active) + 5.0, t.windup)
		t.held[k].append(at)


## Whether the vines still have the enemy: alive, and nobody else has taken it out of them.
func _has(held: Array) -> bool:
	var e := world.enemies
	return e.alive[held[0]] == 1 and e.gen[held[0]] == held[1] and e.hold_time[held[0]] > 0.0 \
		and e.hold_at[held[0]].is_equal_approx(held[2])


## Throws whoever's turn has come at a player, a different one each time.
func _throw(c: Dictionary) -> void:
	var held: Array = c.telegraph.held
	var each := float(c.telegraph.active) / maxi(held.size(), 1)
	while int(c.thrown) < held.size() \
			and float(c.telegraph.active) - float(c.left) >= (int(c.thrown) + THROW_AT) * each:
		var h: Array = held[c.thrown]
		c.thrown += 1
		var targets := world.enemies.sides.aimed(c.slot, world.alive_player_targets())
		if targets.is_empty() or not _has(h):
			continue
		_throw_one(Content.enemy_attacks[c.def.throws], h[0], (targets[(int(c.thrown) - 1) % targets.size()] as Array)[1])


## Enemy i flies at `at` and comes down there as the attack `def`.
func _throw_one(def: EnemyAttackDef, i: int, at: Vector3) -> void:
	var e := world.enemies
	at = _on_ground(world.level.clamp_inside(at))
	_next_id += 1
	var to := at - e.pos[i]
	var t := {"id": _next_id, "attack": def.id, "enemy": i, "shape": "circle", "points": [at],
		"yaw": atan2(-to.x, -to.z), "radius": def.radius, "windup": maxf(def.windup, Vector2(to.x, to.z).length() / THROW_SPEED),
		"active": 0.0, "sound": def.warn_sound, "flown": true, "values": def.values.duplicate(true)}
	var ctx := {"world": world, "enemy": i, "attack": def.id, "telegraph": t, "cancel": false}
	Hooks.emit("enemy.telegraph", ctx)
	if ctx.cancel:
		e.hold_time[i] = 0.0
		return
	if e.throw_at(i, t.points[0], t.windup):
		_begin(def, i, t, true)


## The salvos of a volley whose turn has come.
func _fire(c: Dictionary) -> void:
	var def: EnemyAttackDef = c.def
	var active := float(c.telegraph.active)
	var each := active / maxi(def.salvos.size() - 1, 1)
	while int(c.thrown) < def.salvos.size() and active - float(c.left) >= int(c.thrown) * each - 0.0001:
		c.thrown += 1
		_salvo(c, int(def.salvos[c.thrown - 1]))


## `shots` side by side at every target in reach, wherever each is by now.
func _salvo(c: Dictionary, shots: int) -> void:
	var def: EnemyAttackDef = c.def
	var shot: ProjectileDef = Content.projectiles.get(def.projectile)
	if shot == null:
		return
	var from: Vector3 = c.telegraph.muzzle
	if def.moves > 0.0 and c.slot >= 0:
		var e := world.enemies
		from = e.pos[c.slot] + Basis(Vector3.UP, e.yaw[c.slot]) * def.muzzle * e.scale_of(c.slot)
	var shooter := {"kind": "enemy", "id": c.slot} if c.slot >= 0 else {"kind": "none", "id": 0}
	var fired := false
	for target: Array in world.enemies.sides.aimed(c.slot, world.alive_player_targets()):
		if from.distance_to(target[1]) > def.max_range * VOLLEY_SLACK:
			continue
		var way := _towards(from, _ahead(target[0], target[1], from, shot, def.lead), target[0], shot)
		# Side by side as they fly, also when they go straight up.
		var across := way.cross(Vector3.UP)
		var axis := across.cross(way).normalized() if across.length_squared() > 0.01 else Vector3.FORWARD
		for k in shots:
			world.projectiles.spawn(def.projectile, shooter, from,
				way.rotated(axis, deg_to_rad(def.spread) * (k - (shots - 1) * 0.5)), def.damage,
				{"knock": Vector2(def.knock, def.knock_up), "tags": {"enemy_attack": def.id}})
		fired = true
	if fired and def.hit_sound != "":
		world.push_event(["bosssfx", def.hit_sound, from])


## Whether feet are too high over the ground for a blow on it.
func is_up(feet: Vector3) -> bool:
	return feet.y - world.level.height_at(feet.x, feet.z) > REACH_Y


## How fast a target goes, m/s.
func velocity_of(code: int) -> Vector3:
	var body := world.enemies.sides.body(code)
	if body.kind == "player":
		return (world.players[body.id] as Player).velocity
	return world.enemies.vel[body.id] if body.kind == "enemy" else Vector3.ZERO


## Where the feet of a target will be when a shot from `from` gets there, going on as it does; `lead` is the share of
## that way it is aimed ahead. A jump does not count as going up.
func _ahead(code: int, feet: Vector3, from: Vector3, shot: ProjectileDef, lead: float) -> Vector3:
	var velocity := velocity_of(code)
	if not is_up(feet):
		velocity.y = 0.0
	var at := feet
	for k in 4:
		at = feet + velocity * lead * _flight(from, at, shot)
	at.y = maxf(at.y, world.level.height_at(at.x, at.z))
	return world.level.clamp_inside(at)


## Seconds a shot takes from one point to another: one that is lobbed loses speed on its way up.
func _flight(from: Vector3, to: Vector3, shot: ProjectileDef) -> float:
	var gravity := shot.gravity * Dials.of("gravity")
	var time := from.distance_to(to) / maxf(shot.speed, 1.0)
	var way := ProjectileMotion.aim(from, to, shot.speed, gravity) if gravity > 0.0 else Vector3.ZERO
	var flat := Vector2(way.x, way.z).length()
	if flat > 1.0:
		time = Vector2(to.x - from.x, to.z - from.z).length() / flat
	return time / maxf(Dials.of("projectile_time"), 0.01)


## Launch velocity of a shot at a body with its feet at `feet`. One lobbed at somebody on the ground comes down at the
## feet, where it splashes.
func _towards(from: Vector3, feet: Vector3, code: int, shot: ProjectileDef) -> Vector3:
	var at := feet + Vector3(0.0, 0.1 if shot.gravity > 0.0 and not is_up(feet) else CHEST * world.enemies.sides.size_of(code), 0.0)
	var way := ProjectileMotion.aim(from, at, shot.speed, shot.gravity * Dials.of("gravity"))
	return way if way != Vector3.ZERO else from.direction_to(at) * shot.speed


## Vines that end, or lose their caster, drop those they still hold.
func _let_go(c: Dictionary) -> void:
	if c.def.shape != "vines":
		return
	for h: Array in (c.telegraph.held as Array).slice(int(c.thrown)):
		if _has(h):
			world.enemies.hold_time[h[0]] = 0.0


## damage: less than 0 for the attack's own.
func _hit(c: Dictionary, peer: int, damage: float = -1.0) -> void:
	var attacker := {"kind": "enemy", "id": c.slot} if c.slot >= 0 and world.enemies.alive[c.slot] == 1 \
		else {"kind": "none", "id": 0}
	var p: Player = world.players.get(peer)
	var push := _push(c, p.position) if p and (c.def.knock != 0.0 or c.def.knock_up != 0.0) else Vector3.ZERO
	var body := world.enemies.sides.body(peer)
	var hit := Combat.deal(world, attacker, body, c.def.damage if damage < 0.0 else damage,
		c.def.damage_type, 1.0, {"enemy_attack": c.def.id, "knock": push})
	# What is dodged, or stopped by invulnerability, does not fling either.
	if p and not hit.is_empty() and not hit.cancel and not hit.evaded and not hit.killed:
		p.knock(hit.tags.get("knock", Vector3.ZERO))
	if c.def.effect != "" and not hit.is_empty() and not hit.cancel and not hit.evaded and not hit.killed:
		Effects.apply(world, attacker, body, c.def.effect, c.def.effect_time if c.def.effect_time > 0.0 else -1.0)


## [[enemy id, point], ...]: who will appear where, in a ring round the caster. Fixed at the telegraph.
func _summon_list(def: EnemyAttackDef, from: Vector3) -> Array:
	var out: Array = []
	var players := maxi(world.run_player_count(), 1)
	var room := world.director.max_enemies - world.enemies.hostile_count()
	for enemy_id: String in def.summon:
		if not Content.enemies.has(enemy_id):
			continue
		for k in roundi(int(def.summon[enemy_id]) * (1.0 + def.per_player * (players - 1))):
			if out.size() >= room:
				return out
			var a := world.rng.randf() * TAU
			var p := from + Vector3(cos(a), 0.0, sin(a)) * world.rng.randf_range(5.0, 10.0)
			out.append([enemy_id, _on_ground(world.level.clamp_inside(p))])
	return out


func _summon(t: Dictionary) -> void:
	var e := world.enemies
	var parent: int = t.enemy
	var ally := parent >= 0 and e.sides.is_ally(parent)
	for s: Array in t.summon:
		if (not e.sides.has_room()) if ally else e.hostile_count() >= world.director.max_enemies:
			return
		var i := e.spawn(s[0], s[1], {}, _summoned_health())
		if i >= 0:
			e.sides.inherit(i, parent)


func _summoned_health() -> float:
	return Dials.enemy_health_growth(world.difficulty)


func _on_ground(p: Vector3) -> Vector3:
	p = world.level.into_open(p, 2.0)
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


func _nearest(from: Vector3, targets: Array) -> Vector3:
	var best: Vector3 = targets[0][1]
	for t: Array in targets:
		if from.distance_squared_to(t[1]) < from.distance_squared_to(best):
			best = t[1]
	return best
