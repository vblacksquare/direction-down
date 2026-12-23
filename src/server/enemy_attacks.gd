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
## The pauses between attacks are rules (Dials.RULES): "enemy_attack_pause", "enemy_attack_first_delay",
## "enemy_beam_rehit".
##
## Hooks: "enemy.telegraph" (change or cancel what is shown and hit), "enemy.strike".

## Half the width of a player, and their height, for hit checks.
const PLAYER_RADIUS := 0.4
const PLAYER_HEIGHT := 1.7
## A blow on the ground does not reach a player this far above or below it.
const REACH_Y := 3.0

var world: World
## slot -> {"gen", "cooldowns": {attack id: seconds}, "abilities": {ability id: seconds}, "wait": seconds, "busy": seconds}
var carriers: Dictionary = {}
## Attacks under way: {"def", "slot" (-1: nobody's), "gen", "time": seconds to the strike, "left": seconds a
## beam still burns, "telegraph", "hits": {peer: seconds}}
var casts: Array[Dictionary] = []
var _next_id := 0
## The enemy using an ability right now, and where it aims (World.ref_aim).
var _aiming := -1
var _aim := Vector3.FORWARD


func _init(p_world: World) -> void:
	world = p_world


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


## The size of the target standing at `feet`.
func _size_at(feet: Vector3, targets: Array) -> float:
	for t: Array in targets:
		if t[1] == feet:
			return world.size_of_player(t[0])
	return 1.0


## Calls off the attacks under way; the enemies keep theirs for later.
func end_casts() -> void:
	_end(casts.map(func(c: Dictionary) -> int: return c.telegraph.id))
	casts.clear()


func step(dt: float) -> void:
	_step_casts(dt)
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
		if c.busy > 0.0 or c.wait > 0.0 or e.fx_stun[slot] == 1 or e.hold_time[slot] > 0.0 or targets.is_empty() \
				or own_dt <= 0.0:
			continue
		var nearest := _nearest(e.pos[slot], targets)
		var dist := Vector2(nearest.x - e.pos[slot].x, nearest.z - e.pos[slot].z).length()
		var ready: Array[String] = []
		for id: String in c.cooldowns:
			var def: EnemyAttackDef = Content.enemy_attacks[id]
			if c.cooldowns[id] <= 0.0 and dist >= def.min_range * _grown(def, slot) \
					and dist <= def.max_range * _grown(def, slot):
				ready.append(id)
		var attacks := ready.size()
		for id: String in c.abilities:
			if c.abilities[id] <= 0.0 and dist <= (Content.abilities[id] as AbilityDef).enemy_range:
				ready.append(id)
		if ready.is_empty():
			continue
		var at := world.rng.randi() % ready.size()
		var pick: String = ready[at]
		if at >= attacks:
			var ability: AbilityDef = Content.abilities[pick]
			c.abilities[pick] = ability.cooldown
			c.wait = Dials.of("enemy_attack_pause")
			use_ability(ability, slot, nearest, _size_at(nearest, targets))
			continue
		var def: EnemyAttackDef = Content.enemy_attacks[pick]
		c.cooldowns[pick] = def.cooldown
		cast(def, slot, e.pos[slot])


## How many times farther an attack reaches for the size of enemy `slot`: one struck out of its own body does, one
## that comes down on the players does not.
func _grown(def: EnemyAttackDef, slot: int) -> float:
	if slot < 0 or def.shape in ["leap", "summon"] or def.at == "players":
		return 1.0
	return world.enemies.scale_of(slot)


## How fast the attack of enemy `slot` (-1: nobody's) runs.
func _rate(slot: int) -> float:
	return world.enemies.time_of(slot) if slot >= 0 else Dials.of("enemy_time")


## Starts an attack of enemy `slot` (-1: nobody's) standing at `from`: shows the telegraph now and strikes
## after the windup. Returns false if a hook cancelled it.
func cast(def: EnemyAttackDef, slot: int, from: Vector3) -> bool:
	var targets := world.alive_player_targets()
	var nearest := _nearest(from, targets) if not targets.is_empty() else from + Vector3.FORWARD
	var to := nearest - from
	var yaw := atan2(-to.x, -to.z) if Vector2(to.x, to.z).length_squared() > 0.0001 else 0.0
	var big := world.enemies.scale_of(slot) if slot >= 0 else 1.0
	_next_id += 1
	var t := {"id": _next_id, "attack": def.id, "enemy": slot, "shape": def.shape, "points": [_on_ground(from)],
		"yaw": yaw, "radius": def.radius * big, "reach": def.reach * big, "angle": def.angle, "count": def.count,
		"length": def.length * big, "width": def.width * big, "spin": deg_to_rad(def.spin), "beam_height": def.beam_height, "values": def.values.duplicate(true),
		"windup": def.windup, "active": 0.0, "sound": def.warn_sound}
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
		"leap":
			t.points = [_on_ground(nearest)]
		"beams":
			t.active = def.duration
			t.yaw = world.rng.randf() * TAU
			t.spin = t.spin * (1.0 if world.rng.randf() < 0.5 else -1.0)
		"summon":
			t.summon = _summon_list(def, from)
			if t.summon.is_empty():
				return false
			t.points = t.summon.map(func(s: Array) -> Vector3: return s[1])
			t.radius = 1.0
	if own and own.aim.is_valid():
		own.aim.call(world, t)
	var ctx := {"world": world, "enemy": slot, "attack": def.id, "telegraph": t, "cancel": false}
	Hooks.emit("enemy.telegraph", ctx)
	if ctx.cancel:
		return false
	var gen := 0
	if slot >= 0:
		var e := world.enemies
		gen = e.gen[slot]
		var busy := float(t.windup) + float(t.active) + def.recover
		var c: Dictionary = carriers.get(slot, {})
		if not c.is_empty():
			c.busy = busy
			c.wait = busy + Dials.of("enemy_attack_pause")
		e.rooted[slot] = busy
		e.strike_wait[slot] = -1.0
		e.attack_cd[slot] = maxf(e.attack_cd[slot], busy)
		if own or def.shape in ["cone", "leap"]:
			e.yaw[slot] = t.yaw
		# Clients play the attack animation.
		e.attack_count[slot] = (e.attack_count[slot] + 1) % 256
	casts.append({"def": def, "slot": slot, "gen": gen, "time": float(t.windup), "left": float(t.active),
		"telegraph": t, "hits": {}})
	for rp: int in world.ready_peers:
		if world._reachable(rp):
			world._s_telegraph.rpc_id(rp, t)
	return true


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
		out.append(t)
	return out


func _step_casts(dt: float) -> void:
	var done: Array = []
	var i := 0
	while i < casts.size():
		var c: Dictionary = casts[i]
		var e := world.enemies
		if c.slot >= 0 and (e.alive[c.slot] == 0 or e.gen[c.slot] != c.gen):
			done.append(c.telegraph.id)
			casts.remove_at(i)
			continue
		var finished := false
		var own_dt := dt * _rate(c.slot)
		if c.time > 0.0:
			c.time -= own_dt
			if c.time <= 0.0:
				finished = not _strike(c) or c.def.shape != "beams"
		else:
			c.left -= own_dt
			_burn(c, own_dt)
			finished = c.left <= 0.0
		# A strike can end the run, and a new run clears the list.
		if i >= casts.size() or casts[i] != c:
			return
		if finished:
			done.append(c.telegraph.id)
			casts.remove_at(i)
		else:
			i += 1
	_end(done)


func _end(ids: Array) -> void:
	if ids.is_empty():
		return
	for rp: int in world.ready_peers:
		if world._reachable(rp):
			world._s_telegraph_end.rpc_id(rp, ids)


## The moment a telegraphed attack lands. False if a hook cancelled it.
func _strike(c: Dictionary) -> bool:
	var def: EnemyAttackDef = c.def
	var t: Dictionary = c.telegraph
	var ctx := {"world": world, "enemy": c.slot, "attack": def.id, "telegraph": t, "cancel": false}
	Hooks.emit("enemy.strike", ctx)
	if ctx.cancel:
		return false
	match def.shape:
		"beams":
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
	for target: Array in world.alive_player_targets():
		if _inside(def, t, target[1], world.size_of_player(target[0])):
			_hit(c, target[0])
	var own: AttackShapeDef = Content.attack_shapes.get(def.shape)
	if own and own.strike.is_valid():
		own.strike.call(world, t, c.slot if c.slot >= 0 and world.enemies.alive[c.slot] == 1 else -1)
	return true


## Whether a player standing at `feet` is in a circle, a cone or a mod's shape.
func _inside(def: EnemyAttackDef, t: Dictionary, feet: Vector3, size: float = 1.0) -> bool:
	var radius := PLAYER_RADIUS * size
	var own: AttackShapeDef = Content.attack_shapes.get(def.shape)
	for point: Vector3 in t.points:
		var rise := feet.y - point.y
		if absf(rise) > REACH_Y or (def.height > 0.0 and rise > def.height):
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
	for target: Array in world.alive_player_targets():
		var feet: Vector3 = target[1]
		var body := world.size_of_player(target[0])
		if c.hits.has(target[0]) or feet.y > beam_y + 0.2 or feet.y + PLAYER_HEIGHT * body < beam_y:
			continue
		var d := Vector2(feet.x - origin.x, feet.z - origin.z)
		for k in int(t.count):
			var a := turned + TAU * k / int(t.count)
			var dir := Vector2(-sin(a), -cos(a))
			var along := d.dot(dir)
			if along >= 0.0 and along <= float(t.length) and absf(d.cross(dir)) <= float(t.width) * 0.5 + PLAYER_RADIUS * body:
				c.hits[target[0]] = Dials.of("enemy_beam_rehit")
				_hit(c, target[0])
				break


func _hit(c: Dictionary, peer: int) -> void:
	var attacker := {"kind": "enemy", "id": c.slot} if c.slot >= 0 and world.enemies.alive[c.slot] == 1 \
		else {"kind": "none", "id": 0}
	Combat.deal(world, attacker, {"kind": "player", "id": peer}, c.def.damage, c.def.damage_type, 1.0,
		{"enemy_attack": c.def.id})


## [[enemy id, point], ...]: who will appear where, in a ring round the caster. Fixed at the telegraph.
func _summon_list(def: EnemyAttackDef, from: Vector3) -> Array:
	var out: Array = []
	var players := maxi(world.run_player_count(), 1)
	var room := world.director.max_enemies - world.enemies.alive_count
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
	for s: Array in t.summon:
		if world.enemies.alive_count >= world.director.max_enemies:
			return
		world.enemies.spawn(s[0], s[1], {}, 1.0 + (world.difficulty - 1.0) * Dials.of("enemy_health_per_difficulty"))


func _on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


func _nearest(from: Vector3, targets: Array) -> Vector3:
	var best: Vector3 = targets[0][1]
	for t: Array in targets:
		if from.distance_squared_to(t[1]) < from.distance_squared_to(best):
			best = t[1]
	return best
