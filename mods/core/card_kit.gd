extends RefCounted
## What cards of several packs ask and do alike. `t` is ItemTriggers.Trigger.

## As many foes as a search for the nearest or the strongest looks at: more than ever stand together.
const MOST_LOOKED_AT := 1024
const NOBODY := {"kind": "none", "id": 0}


## A spell: neither a dash nor what a character strikes with.
static func is_spell(t: ItemTriggers.Trigger) -> bool:
	var def: AbilityDef = Content.abilities.get(t.ability)
	return def != null and not def.movement and not def.weapon and not def.attack


static func is_dash(t: ItemTriggers.Trigger) -> bool:
	var def: AbilityDef = Content.abilities.get(t.ability)
	return def != null and def.movement


static func is_primary(t: ItemTriggers.Trigger) -> bool:
	var def: AbilityDef = Content.abilities.get(t.ability)
	return def != null and def.primary


## The player who carries the item, null for an enemy.
static func player(t: ItemTriggers.Trigger) -> Player:
	return t.world.players.get(t.owner.id) if t.is_player() else null


## A stationary thing's cooldown: whether `seconds` are over since it last said yes. Unlike ItemTriggers.ready() it is
## asked for with a name, so that one card may have several.
static func rested(t: ItemTriggers.Trigger, what: String, seconds: float) -> bool:
	if t.world.run_time + ItemTriggers.EARLY < float(t.notes().get(what, 0.0)):
		return false
	t.notes()[what] = t.world.run_time + seconds
	return true


## Keeps an effect on a body, a teammate or a foe, at `stacks` stacks for `seconds` more.
static func keep(t: ItemTriggers.Trigger, body: Dictionary, effect: String, stacks: int, seconds: float) -> void:
	var have := Effects.stacks(t.world, body, effect)
	if have >= stacks:
		Effects.prolong(t.world, body, effect, seconds)
	else:
		# In the body's own name: a buff is only for one's own, and some of these reach the other side.
		Effects.apply(t.world, body, body, effect, seconds, 1.0, stacks - have, t.item.id)


## Ends an effect on a player with his next step.
static func strip(p: Player, effect: String) -> void:
	var held: Array = p.effects.get(Effects.index_of(effect), [])
	if not held.is_empty():
		held[0] = 0.0


## Charges for the abilities that are coming back, the weapons aside: all of them, or one each. Whether there were any.
static func give_back(p: Player, one := false) -> bool:
	var back := false
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		var s: Array = p.ability_state[id]
		if def.weapon == null and int(s[0]) < int(s[2]):
			s[0] = int(s[0]) + 1 if one else int(s[2])
			if int(s[0]) >= int(s[2]):
				s[1] = 0.0
			back = true
	return back


## Takes `seconds` off every ability that is coming back; weapons reload by themselves.
static func hasten(p: Player, seconds: float) -> void:
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		var s: Array = p.ability_state[id]
		if def.weapon or int(s[0]) >= int(s[2]):
			continue
		s[1] = float(s[1]) - seconds
		if s[1] <= 0.0:
			s[0] = int(s[0]) + 1
			s[1] = Abilities.recharge_length(s, def) if s[0] < s[2] else 0.0


## The ability that was just used goes off again by itself after `seconds`, free. Whether it could: not a dash (it is the
## client's own movement) and not a thrown weapon (there is one spear to throw).
static func again(t: ItemTriggers.Trigger, seconds: float) -> bool:
	var def: AbilityDef = Content.abilities.get(t.ability)
	if def == null or def.movement or not def.use.is_valid() or (def.weapon and def.weapon.kind == "throwing"):
		return false
	var world := t.world
	var owner := t.owner
	var copies := int(Abilities.owned(world.players[owner.id].items).get(def.id, 1))
	world.after(seconds, func() -> void:
		if world.ref_alive(owner):
			def.use.call(world, owner, copies))
	return true


## A share of the hit that set this off, dealt once more after `seconds`: to the same body, or, if it is gone by then, to
## the nearest foe within `reach` of where it stood.
static func echo(t: ItemTriggers.Trigger, share: float, seconds: float, reach: float, color: Color) -> void:
	var code := t.world.encode_ref(t.target)
	var at := t.world.ref_pos(t.target)
	t.world.after(seconds, func() -> void:
		if t.world.ref_alive(t.owner):
			strike_or_next(t, code, at, share, reach, color))


## A share of t.amount to the body of that code, or to the nearest foe within `reach` of `at` if it is gone.
static func strike_or_next(t: ItemTriggers.Trigger, code: int, at: Vector3, share: float, reach: float, color: Color) -> void:
	var body := t.world.decode_ref(code)
	if not t.world.ref_alive(body):
		var next := nearest(t, at, reach, 1)
		if next.is_empty():
			return
		body = next[0]
	t.show("burst", t.world.ref_pos(body), {"color": color})
	t.deal_share(body, share)


## Takes an effect off a body at once, stacks and all: one put on it later in the same step begins anew. What it did to
## the body's stats goes with the next step.
static func shake_off(t: ItemTriggers.Trigger, body: Dictionary, effect: String) -> void:
	var index := Effects.index_of(effect)
	if index < 0 or Effects.stacks(t.world, body, effect) == 0:
		return
	if body.kind == "enemy":
		var e := t.world.enemies
		var k := int(body.id) * (e.fx_time.size() / e.size) + index
		e.fx_time[k] = 0.0
		e.fx_stacks[k] = 0
		e.fx_power[k] = 0.0
		return
	# [seconds left, stacks, power, who put it there]
	var held: Array = t.world.players[body.id].effects[index] if body.kind == "player" else t.world.entities.effect(body.id, index)
	held[0] = 0.0
	held[1] = 0
	held[2] = 0.0


## Whether a body can do nothing just now: held by an effect, or off its feet.
static func helpless(t: ItemTriggers.Trigger, body: Dictionary) -> bool:
	for effect: String in ["stun", "freeze", "grasped"]:
		if Effects.stacks(t.world, body, effect) > 0:
			return true
	var e := t.world.enemies
	return body.kind == "enemy" and t.world.ref_alive(body) and (e.tossed[body.id] > 0 or e.hold_time[body.id] > 0.0)


## The foes round a point, the nearest first.
static func nearest(t: ItemTriggers.Trigger, at: Vector3, radius: float, most: int, skip: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if most <= 0:
		return out
	# foes() takes them as they come, not by distance: look close by first, and there at all of them.
	var reach := minf(radius, 4.0)
	var found := t.foes(at, reach, MOST_LOOKED_AT, skip)
	while found.size() < most and reach < radius:
		reach = minf(reach * 2.0, radius)
		found = t.foes(at, reach, MOST_LOOKED_AT, skip)
	var far := PackedFloat32Array()
	for body in found:
		far.append(t.world.ref_pos(body).distance_squared_to(at))
	for k in mini(most, found.size()):
		var best := 0
		for i in far.size():
			if far[i] < far[best]:
				best = i
		out.append(found[best])
		far[best] = INF
	return out


## One more of what the item counts, and how many there were in the last `within` seconds, up to `most`.
static func tally(t: ItemTriggers.Trigger, within: float, most: int) -> int:
	var times: PackedFloat64Array = t.notes().get("tally", PackedFloat64Array())
	times.append(t.world.run_time)
	times = times.slice(-most)
	t.notes()["tally"] = times
	var recent := 0
	for at in times:
		recent += int(t.world.run_time - at <= within)
	return recent


## Whether the body is an elite or a boss.
static func is_great(t: ItemTriggers.Trigger, body: Dictionary) -> bool:
	if body.kind != "enemy":
		return false
	var e := t.world.enemies
	return e.elite_of(body.id) != null or not e.defs[e.etype[body.id]].boss.is_empty()


## Something of the item's own that goes on for a while where it was put: `beat.call(k)` every `every` seconds, for as
## long as its owner lives and the level lasts.
static func beat(t: ItemTriggers.Trigger, every: float, times: int, step: Callable) -> void:
	for k in times:
		t.world.after(every * k, func() -> void:
			if t.world.ref_alive(t.owner):
				step.call(k))


## The same call without the kill that led to it: for what a kill puts into the world and what then acts by itself.
static func unchained(t: ItemTriggers.Trigger) -> ItemTriggers.Trigger:
	var free := ItemTriggers.Trigger.new()
	free.world = t.world
	free.triggers = t.triggers
	free.owner = t.owner
	free.item = t.item
	free.stacks = t.stacks
	return free


## How far a thing flies from a point before the level stops it, at most `far` metres: the place.
static func flight_end(world: World, from: Vector3, way: Vector3, far: float) -> Vector3:
	var end := from + way * far
	var seen := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, end, 1))
	return end if seen.is_empty() else (seen.position as Vector3) - way * 0.3


## Drags enemies together round a point: each stops a step short of it, on its own side. Bosses and nests stay.
static func gather(t: ItemTriggers.Trigger, bodies: Array[Dictionary], at: Vector3, seconds: float = 0.35) -> void:
	for body in bodies:
		if body.kind != "enemy" or not t.world.ref_alive(body):
			continue
		var e := t.world.enemies
		var way := e.pos[body.id] - at
		way.y = 0.0
		var there := at + way.limit_length(1.2)
		e.hold(body.id, Vector3(there.x, maxf(t.world.level.height_at(there.x, there.z), e.pos[body.id].y), there.z), seconds, seconds * 0.8)
