class_name ItemTriggers
extends RefCounted
## Server: what items with behaviour do. An item names what it reacts to in `ItemDef.triggers`; this class listens to
## the game's hooks once and calls those of the items a body carries, players and enemies alike. Triggers (the keys):
##
## - "damage_bonus" func(t) -> float: more damage for this hit of the owner's, as a share (0.2 = +20%). The shares of
##   all items add up. The extra damage is credited to the item on the end screen.
## - "hit" func(t): an attack of the owner's (Combat proc above 0) has hurt somebody.
## - "kill" func(t): the owner (a player) has killed an enemy. Runs on the next tick, never inside the blow.
## - "ability" func(t): the owner (a player) has used an ability.
## - "land" func(t): the owner (a player) has come down after at least AIR_LAND seconds off the ground.
## - "tick" func(t): every TICK seconds while the owner lives.
## - "dying" func(t) -> bool: the owner (a player) is about to die; true keeps them alive (t.hp is what they keep).
## - "hurt" func(t): somebody's blow has hurt the owner and he lives (t.target is who, t.amount how much). Not damage over
##   time, nor what another body's items deal.
## - "guard" func(t) -> float: such a blow is about to land, armor already counted: the share of it to take off, 1 for all
##   of it. The strongest of the items counts.
## - "loot" func(t): the owner (a player) has got an item out of a chest or an altar (t.loot is "object.used").
## - "heal_bonus" func(t) -> float: more healing for the owner, as a share, or less below 0. The shares of all items add
##   up. Neither this nor "heal" hears of the health that comes back by itself (the stat "health_regen").
## - "heal" func(t): the owner is healed (t.amount), and t.over of it found no room.
## - "afflict" func(t) -> bool: another body is about to put a harmful status effect on the owner (t.effect, t.target is
##   who); true keeps it off.
##
## `t` is a Trigger. Endless loops are ruled out here, not in the items: whatever an item deals has proc 0, so it sets
## off no "hit", and damage that began with a kill carries how many kills led to it (`chain`); each of them weakens it
## (CHAIN_FALLOFF), and past MAX_CHAIN the damaging calls (deal, area) do nothing.
##
## Hook "item.trigger" (`world, owner, item, trigger, stacks, cancel`) lets a mod see or stop any of them.

const TICK := 0.25
## The ticks come a frame early or late: what is due by then is due, or a thing of every half a second would often wait
## for the tick after.
const EARLY := 0.02
## Kills handled a tick: a horde dying at once is worked through over the next ticks.
const KILLS_PER_TICK := 12
const MAX_KILLS_QUEUED := 256
## Effects drawn and damage numbers shown a tick for items: the rest still happens, unseen.
const MAX_VISUALS := 8
const MAX_NUMBERS := 6
## How many kills may set each other off, and what is left of an item's strength after each of them: a horde goes
## up in one go and the fire dies on the way.
const MAX_CHAIN := 3
const CHAIN_FALLOFF := 0.6
## Seconds off the ground before landing counts, and how long sliding and flying still count after they end: a throw
## made in the air lands on its target a moment later.
const AIR_LAND := 0.4
const GRACE := 0.6
## A body is in the air after this long off the ground, so that a step down a slope is not a flight.
const AIR_AFTER := 0.15
## Faster than walking by this factor counts as moving fast.
const FAST := 1.3
## Things an item has sent on their way (Trigger.seek) at once, all owners together; past it they are not launched.
const MAX_SEEKING := 160
## The enemies are sorted into squares of this side (metres) once a tick for the items that look round a point. A look
## wider than INDEX_REACH goes through them all, which is cheaper by then.
const INDEX_CELL := 4.0
const INDEX_ROW := 8192
const INDEX_REACH := 12.0
## How far one may have been moved since they were sorted, metres.
const INDEX_SLACK := 1.0


## What one trigger call is about. Fields that a trigger does not fill in keep their zeros.
class Trigger:
	var world: World
	var triggers: ItemTriggers
	## Body reference of the carrier, its copies of the item, and the item.
	var owner: Dictionary
	var stacks := 1
	var item: ItemDef
	## "hit", "damage_bonus": the body hit, the damage and type, crits, and how strongly chances count (the weapon's
	## proc, weaker along a chain of lightning).
	var target: Dictionary = {"kind": "none", "id": 0}
	var amount := 0.0
	var type := "physical"
	var crits := 0
	var coef := 1.0
	var killed := false
	## "hit", "damage_bonus": what the blow is made with, an item's or an ability's id ("source" of Combat.deal's tags).
	var source := ""
	## "damage_bonus": whether it is damage over time.
	var dot := false
	## "heal": what of t.amount was over the owner's full health; what it was ("heal", "lifesteal", a mod's own).
	var over := 0.0
	var reason := ""
	## "afflict": the EffectDef id.
	var effect := ""
	## "kill": where the enemy died, its full health, the stacks of the effects on it (id -> stacks), its elite id.
	var position := Vector3.ZERO
	var victim_health := 0.0
	var victim_effects: Dictionary = {}
	var elite := ""
	## "kill": the EnemyDef id of the dead, "" for a player.
	var victim := ""
	## "loot": the context of "object.used".
	var loot: Dictionary = {}
	## How many kills led here (see MAX_CHAIN), and whether this call is about a kill.
	var chain := 0
	var after_kill := false
	## Set by a trigger whose damage must feed nothing: it steals no life, and what it kills sets off no item (the tag
	## "feeds_nothing" of Combat.deal). For an item whose blows would otherwise bring on more of them.
	var feeds_nothing := false
	## "ability": the ability's id.
	var ability := ""
	## "land": seconds that were spent in the air.
	var air_time := 0.0
	## "dying": the health left if the trigger saves its owner.
	var hp := 1.0

	## A behaviour number of the item for these copies (ItemDef.value).
	func value(name: String) -> float:
		if owner.kind == "player" and item.levels:
			var p: Player = world.players.get(owner.id)
			if p and p.raised.has(item.id):
				return item.value(name, p.item_level(item.id, name))
		return item.value(name, stacks)

	## How many times a chance comes true: above 100% it is certain once and tried for more. Luck helps.
	func times(chance: float) -> int:
		var whole := floorf(chance)
		return int(whole) + (1 if Combat.roll(world, owner, chance - whole) else 0)

	func is_player() -> bool:
		return owner.kind == "player"

	## What the item's damage and effects are multiplied by: enemies' items hit players far softer than a player's hit
	## enemies (rule "item_proc_enemy_share"), and what a chain of kills set off is weaker (CHAIN_FALLOFF).
	func strength() -> float:
		return (1.0 if owner.kind == "player" else Dials.of("item_proc_enemy_share")) * pow(CHAIN_FALLOFF, chain)

	func health_share() -> float:
		return health_share_of(owner)

	## The share of its health a body has left, 0 for one that is gone.
	func health_share_of(body: Dictionary) -> float:
		if not world.ref_alive(body):
			return 0.0
		var hp_now: float
		match body.kind:
			"player":
				hp_now = world.players[body.id].hp
			"entity":
				hp_now = float(world.entities.info(body.id).health)
			_:
				hp_now = world.enemies.hp[body.id]
		return clampf(hp_now / maxf(world.ref_max_health(body), 1.0), 0.0, 1.0)

	## The health a body has left, in points.
	func health_left(body: Dictionary) -> float:
		return health_share_of(body) * world.ref_max_health(body) if world.ref_alive(body) else 0.0

	## The living players of the owner's side within `radius` of a point, the owner among them.
	func friends(at: Vector3, radius: float) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		var team := world.teams.of_body(owner)
		for p: Player in world.players.values():
			if p.alive and p.position.distance_to(at) <= radius and not Teams.apart(team, world.teams.team_of(p.peer_id)):
				out.append({"kind": "player", "id": p.peer_id})
		return out

	## Gives the owner (a player) `gold` gold of the first planet, on later ones as much more as the pay step is
	## (MapObjects.card_gold); the dial "gold" does not touch it. `from`: where it is seen to come from, if it is to be
	## seen.
	func pay(gold: float, from: Vector3 = Vector3.INF) -> void:
		if not is_player():
			return
		var sum := MapObjects.card_gold(gold, world)
		(world.players[owner.id] as Player).gold += sum
		if from.is_finite():
			world.announce_gain("", from, sum, [owner.id])

	func sliding() -> bool:
		return is_player() and triggers.recent(owner.id, "slid")

	func airborne() -> bool:
		return is_player() and triggers.recent(owner.id, "flew")

	func moving_fast() -> bool:
		return is_player() and triggers.recent(owner.id, "fast")

	## Seconds the owner has stood on one spot.
	func still_for() -> float:
		if not is_player():
			return 0.0
		return world.run_time - float((triggers._moves.get(owner.id, {}) as Dictionary).get("moved", world.run_time))

	## What the item keeps for this owner between calls, yours to fill; empty again on the next level.
	func notes() -> Dictionary:
		return triggers._notes.get_or_add([world.encode_ref(owner), item.id], {})

	## Sends something on its way to a body and calls `landed.call(at: Vector3, body: Dictionary)` when it is there, after
	## `seconds`: where the body is by then, or where it was last, with `body` {"kind": "none"}, if it is gone. Only the
	## launch is sent: each client flies `vfx` (an effect of Fx; "" for nothing to see) after the body by itself, with
	## `look` and "to", "enemy" (the slot, -1 for none) and "seconds" in its arguments; with nobody to follow `look` may
	## say "to" itself. False: too many are under way.
	func seek(vfx: String, from: Vector3, body: Dictionary, seconds: float, landed: Callable, look: Dictionary = {}) -> bool:
		if triggers._seeking >= MAX_SEEKING:
			return false
		var there := world.ref_alive(body)
		var at := world.ref_pos(body) if there else from
		var code := world.encode_ref(body) if there else 0
		if vfx != "" and triggers.take_visual():
			var args := {"to": at, "enemy": body.id if there and body.kind == "enemy" else -1, "seconds": seconds}
			args.merge(look, true)
			world.push_event(["vfx", vfx, from, args])
		triggers._seeking += 1
		var begun := triggers._round
		world.after(seconds, func() -> void:
			if triggers._round != begun:
				return
			triggers._seeking -= 1
			if not world.ref_alive(owner):
				return
			var now := world.decode_ref(code)
			if world.ref_alive(now):
				landed.call(world.ref_pos(now), now)
			else:
				landed.call(at, {"kind": "none", "id": 0}))
		return true

	## Damage of the item's own: it crits and sets off nothing, and counts for the item on the end screen.
	func deal(body: Dictionary, p_amount: float, dtype: String = "magical") -> Dictionary:
		if chain >= MAX_CHAIN:
			return {}
		var tags := {"source": item.id, "chain_depth": chain + 1}
		if not triggers.take_number():
			tags["quiet"] = true
		if feeds_nothing:
			tags["feeds_nothing"] = true
		return Combat.deal(world, owner, body, p_amount * strength(), dtype, 0.0, tags)

	## A share of the hit that set this off, as damage of the item's own: what made the hit stronger (the damage
	## bonus, the items' shares) is in it already and does not count a second time.
	func deal_share(body: Dictionary, share: float) -> Dictionary:
		if chain >= MAX_CHAIN:
			return {}
		var bonus := 1.0 + float(world.ref_stats(owner).get("damage_pct", 0.0)) / 100.0
		var dial := Dials.of("player_damage" if owner.kind == "player" else "enemy_damage")
		var tags := {"source": item.id, "chain_depth": chain + 1, "no_bonus": true}
		if not triggers.take_number():
			tags["quiet"] = true
		return Combat.deal(world, owner, body, amount * share / maxf(bonus * dial, 0.001) * strength(), type, 0.0, tags)

	## The bodies the owner fights within `radius` of a point, nearest or not, at most `most`.
	func foes(at: Vector3, radius: float, most: int = 12, skip: Array = []) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		# An ally's items reach what a player's do.
		if is_player() or world.enemies.sides.fights_for_players(owner):
			var e := world.enemies
			var r2 := radius * radius
			var team := world.teams.of_body(owner)
			var peer: int = owner.id if is_player() else 0
			for i: int in world.item_triggers.slots_near(at, radius):
				if e.alive[i] == 1 and e.hp[i] > 0.0 and e.pos[i].distance_squared_to(at) <= r2:
					var theirs := e.sides.team_id(i)
					if theirs == team if team != "" and theirs != "" else e.sides.spared(i, peer):
						continue
					var body := {"kind": "enemy", "id": i}
					if body not in skip:
						out.append(body)
						if out.size() >= most:
							break
			# Players of other teams are foes too.
			if team != "":
				for p: Player in world.players.values():
					var body := {"kind": "player", "id": p.peer_id}
					if p.alive and Teams.apart(team, world.teams.team_of(p.peer_id)) \
							and p.position.distance_to(at) <= radius and body not in skip and out.size() < most:
						out.append(body)
		else:
			for p: Player in world.players.values():
				var body := {"kind": "player", "id": p.peer_id}
				if p.alive and p.position.distance_to(at) <= radius and body not in skip and out.size() < most:
					out.append(body)
			var sides := world.enemies.sides
			if sides.sided > 0:
				for body in sides.around(sides.team_of(owner), at, radius):
					if body not in skip and out.size() < most:
						out.append(body)
		if world.entities.targetable > 0:
			for body in world.entities.around(at, radius, world.enemies.sides.team_of(owner), true,
					world.teams.of_body(owner)):
				if body not in skip and out.size() < most:
					out.append(body)
		return out

	## Damages everybody round a point; returns them.
	func area(at: Vector3, radius: float, p_amount: float, dtype: String = "magical", most: int = 12,
			skip: Array = []) -> Array[Dictionary]:
		if chain >= MAX_CHAIN:
			return []
		var out := foes(at, radius, most, skip)
		for body in out:
			deal(body, p_amount, dtype)
		return out

	## A status effect of this item on a body. power: damage over time is this many times the effect's own. What a kill
	## puts on others counts as a link of the chain: if it kills them, that kill is one deeper.
	func apply(body: Dictionary, effect: String, power: float = 1.0, p_stacks: int = 1, duration: float = -1.0) -> bool:
		if after_kill and chain >= MAX_CHAIN:
			return false
		var done := Effects.apply(world, owner, body, effect, duration, power * strength(), p_stacks, item.id)
		if done and after_kill:
			triggers.mark(body, chain + 1)
		return done

	## Keeps a buff on the owner at `p_stacks` stacks for `duration` more seconds. A larger pile, another item's, is left
	## to run out in its own time: a small buff that is renewed all the time must not keep a great one up for good.
	func buff(effect: String, p_stacks: int, duration: float) -> void:
		var have := Effects.stacks(world, owner, effect)
		if have > p_stacks:
			return
		if have == p_stacks:
			Effects.prolong(world, owner, effect, duration)
		else:
			Effects.apply(world, owner, owner, effect, duration, 1.0, p_stacks - have, item.id)

	## A barrier on the owner that items do not pile up past `cap`.
	func barrier(p_amount: float, duration: float, cap: float) -> void:
		var room := cap - Barriers.amount(world, owner, "any")
		if minf(p_amount, room) > 0.0:
			Barriers.add(world, owner, minf(p_amount, room), "any", duration)

	func heal(p_amount: float) -> void:
		if world.ref_alive(owner):
			world.ref_heal(owner, p_amount, owner)

	## Draws an effect of the game on every client (Fx.play: thinned in a busy fight), a few a tick. With `important` in
	## its arguments always: for what stands there for a while or tells where it is dangerous.
	func show(vfx: String, at: Vector3, args: Dictionary = {}) -> void:
		if args.get("important", false) or triggers.take_visual():
			world.push_event(["vfx", vfx, at, args])

	## Lightning from a point to other bodies.
	func arcs(from: Vector3, bodies: Array[Dictionary]) -> void:
		if not bodies.is_empty() and triggers.take_visual():
			world.push_event(["arcs", from, bodies.map(func(b: Dictionary) -> Vector3: return world.ref_pos(b))])


var world: World
## [chain, encoded owner, t fields] of the kills not handled yet.
var _kills: Array[Array] = []
## Peer id -> {"slid"/"flew"/"fast": run time it last was so, "air": seconds off the ground}.
var _moves: Dictionary = {}
## [peer id, item id] -> run time from which the item may act again, for items with a cooldown.
var _ready_at: Dictionary = {}
## Peer id and item id -> a number an item keeps between calls (a kill count).
var _memory: Dictionary = {}
## The same -> what an item keeps for itself (Trigger.notes).
var _notes: Dictionary = {}
## How many are on their way (Trigger.seek), and which count they belong to: clear() begins another.
var _seeking := 0
## Trigger -> item id -> its definition (_with), and how many items there were when it was made.
var _by_trigger: Dictionary = {}
var _known := -1
## Square -> the living enemies in it, and EnemyWorld.born when they were sorted (-1: not this tick).
var _near: Dictionary = {}
var _indexed := -1
var _round := 0
## Enemy slot -> [generation, chain] of the enemies a kill has put something on: their own deaths go on the chain.
var _marked: Dictionary = {}
var _tick_left := 0.0
var _visuals := 0
var _numbers := 0


func _init(p_world: World) -> void:
	world = p_world
	# Before other mods' handlers of the same hooks: they see the damage with the items' share in it.
	Hooks.on("damage.before", _on_damage_before, -100)
	Hooks.on("damage.after", _on_damage_after)
	# After other mods' handlers: what they leave of the blow is what is warded off.
	Hooks.on("damage.apply", _on_damage_apply, 100)
	Hooks.on("effect.apply", _on_effect, 100)
	Hooks.on("object.used", _on_loot)
	Hooks.on("enemy.killed", _on_kill)
	Hooks.on("player.killed", _on_player_killed)
	Hooks.on("ability.used", _on_ability)
	Hooks.on("player.dying", _on_dying)
	Hooks.on("run.tick", _on_tick)
	Hooks.on("run.started", _forget)
	Hooks.on("level.changed", _forget)


func clear() -> void:
	_kills.clear()
	_moves.clear()
	_ready_at.clear()
	_memory.clear()
	_marked.clear()
	_indexed = -1
	_notes.clear()
	_seeking = 0
	_round += 1


## The slots of the enemies that may be within `radius` of a point, some farther ones among them.
func slots_near(at: Vector3, radius: float) -> Array:
	var e := world.enemies
	if radius > INDEX_REACH:
		return range(e.size)
	if _indexed != e.born:
		_indexed = e.born
		_near.clear()
		for i in e.size:
			if e.alive[i] == 1:
				var q := e.pos[i]
				(_near.get_or_add(floori(q.z / INDEX_CELL) * INDEX_ROW + floori(q.x / INDEX_CELL), []) as Array).append(i)
	var out: Array = []
	var far := radius + INDEX_SLACK
	for cz in range(floori((at.z - far) / INDEX_CELL), floori((at.z + far) / INDEX_CELL) + 1):
		for cx in range(floori((at.x - far) / INDEX_CELL), floori((at.x + far) / INDEX_CELL) + 1):
			out.append_array(_near.get(cz * INDEX_ROW + cx, []))
	return out


func mark(body: Dictionary, chain: int) -> void:
	if body.kind == "enemy":
		_marked[body.id] = [world.enemies.gen[body.id], chain]


func _forget(ctx: Dictionary) -> void:
	if ctx.world == world:
		clear()


func take_visual() -> bool:
	_visuals += 1
	return _visuals <= MAX_VISUALS


func take_number() -> bool:
	_numbers += 1
	return _numbers <= MAX_NUMBERS


func recent(peer: int, what: String) -> bool:
	return world.run_time - float((_moves.get(peer, {}) as Dictionary).get(what, -INF)) <= GRACE


## Whether `seconds` have passed since this last said yes for the owner and item: a cooldown.
func ready(t: Trigger, seconds: float) -> bool:
	var key := [world.encode_ref(t.owner), t.item.id]
	if world.run_time + EARLY < float(_ready_at.get(key, 0.0)):
		return false
	_ready_at[key] = world.run_time + seconds
	return true


## Counts up a number the item keeps for its owner; returns it.
func count(t: Trigger, by: int = 1) -> int:
	var key := [world.encode_ref(t.owner), t.item.id]
	_memory[key] = int(_memory.get(key, 0)) + by
	return _memory[key]


func _items_of(owner: Dictionary) -> Dictionary:
	if owner.get("kind") == "player":
		var p: Player = world.players.get(owner.id)
		return p.items if p else {}
	if owner.get("kind") == "enemy" and owner.id < world.enemies.size:
		return world.enemies.items[owner.id]
	return {}


## Item id -> its definition, of those that have the trigger: a full bag is looked through many times a tick.
func _with(trigger: String) -> Dictionary:
	if _known != Content.items.size():
		_known = Content.items.size()
		_by_trigger.clear()
	if not _by_trigger.has(trigger):
		_by_trigger[trigger] = {}
		for def: ItemDef in Content.items.values():
			if def.triggers.has(trigger):
				_by_trigger[trigger][def.id] = def
	return _by_trigger[trigger]


## Calls `fn(t)` for every item of the owner with the trigger. `fill` fills in the rest of t.
func _each(owner: Dictionary, trigger: String, fill: Callable, fn: Callable = Callable()) -> void:
	var items := _items_of(owner)
	if items.is_empty():
		return
	var with := _with(trigger)
	for item_id: String in items:
		var def: ItemDef = with.get(item_id)
		if def == null or int(items[item_id]) <= 0:
			continue
		var t := Trigger.new()
		t.world = world
		t.triggers = self
		t.owner = owner
		t.item = def
		t.stacks = int(items[item_id])
		if fill.is_valid():
			fill.call(t)
		if Hooks.has_handlers("item.trigger") and Hooks.emit("item.trigger", {"world": world, "owner": owner,
				"item": item_id, "trigger": trigger, "stacks": t.stacks, "cancel": false}).cancel:
			continue
		var handler: Callable = def.triggers[trigger]
		if fn.is_valid():
			fn.call(handler, t)
		else:
			handler.call(t)


func _fill_hit(t: Trigger, ctx: Dictionary) -> void:
	t.target = ctx.target
	t.amount = float(ctx.amount)
	t.type = str(ctx.type)
	t.crits = int(ctx.crits)
	t.coef = float(ctx.proc) * float(ctx.tags.get("effect_power", 1.0))
	t.dot = ctx.tags.get("dot", false)
	t.source = str(ctx.tags.get("source", ""))
	t.chain = int(ctx.tags.get("chain_depth", 0))


func _on_damage_before(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.attacker.kind == "none" or ctx.attacker == ctx.target \
			or ctx.tags.get("no_bonus", false):
		return
	var shares := {}
	_each(ctx.attacker, "damage_bonus", _fill_hit.bind(ctx), func(handler: Callable, t: Trigger) -> void:
		var share := float(handler.call(t))
		if share > 0.0:
			shares[t.item.id] = share)
	if shares.is_empty():
		return
	var total := 1.0
	for share: float in shares.values():
		total += share
	ctx.amount *= total
	var credit: Dictionary = ctx.get("credit", {})
	for item_id: String in shares:
		credit[item_id] = float(credit.get(item_id, 0.0)) + float(shares[item_id]) / total
	ctx["credit"] = credit


## Whether a hit is somebody's blow at another: what the owner's items answer to and ward off.
static func _is_blow(ctx: Dictionary) -> bool:
	return ctx.attacker.kind != "none" and ctx.attacker != ctx.target and float(ctx.amount) > 0.0 \
		and not ctx.tags.get("dot", false) and int(ctx.tags.get("chain_depth", 0)) == 0


func _on_damage_apply(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.cancel or not _is_blow(ctx):
		return
	# In a dictionary: a lambda keeps its own copy of a number.
	var best := {"share": 0.0}
	_each(ctx.target, "guard", _fill_blow.bind(ctx), func(handler: Callable, t: Trigger) -> void:
		if best.share < 1.0:
			best.share = maxf(best.share, float(handler.call(t))))
	if best.share >= 1.0:
		ctx.cancel = true
	elif best.share > 0.0:
		ctx.amount *= 1.0 - best.share


func _fill_blow(t: Trigger, ctx: Dictionary) -> void:
	t.target = ctx.attacker
	t.amount = float(ctx.amount)
	t.type = str(ctx.type)
	t.crits = int(ctx.crits)


## World.ref_heal's: what the items of whoever is healed make of it. Returns the health to give.
func healed(body: Dictionary, source: Dictionary, reason: String, amount: float) -> float:
	if amount <= 0.0 or not world.ref_alive(body) or _items_of(body).is_empty():
		return amount
	# In a dictionary: a lambda keeps its own copy of a number.
	var sum := {"share": 1.0}
	var fill := func(t: Trigger) -> void:
		t.target = source if not source.is_empty() else t.target
		t.reason = reason
		t.amount = amount
	_each(body, "heal_bonus", fill, func(handler: Callable, t: Trigger) -> void: sum.share += float(handler.call(t)))
	amount *= maxf(sum.share, 0.0)
	if amount > 0.0:
		var room := world.ref_max_health(body) * (1.0 - _health_share(body))
		_each(body, "heal", func(t: Trigger) -> void:
			fill.call(t)
			t.amount = amount
			t.over = maxf(amount - room, 0.0))
	return amount


func _health_share(body: Dictionary) -> float:
	var t := Trigger.new()
	t.world = world
	return t.health_share_of(body)


func _on_effect(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.cancel or ctx.source.get("kind", "none") == "none" or ctx.source == ctx.target \
			or _items_of(ctx.target).is_empty() or Effects.defs()[Effects.index_of(ctx.effect)].buff:
		return
	var fill := func(t: Trigger) -> void:
		t.target = ctx.source
		t.effect = ctx.effect
	_each(ctx.target, "afflict", fill, func(handler: Callable, t: Trigger) -> void:
		if not ctx.cancel and handler.call(t):
			ctx.cancel = true)


func _on_loot(ctx: Dictionary) -> void:
	if ctx.world != world or str(ctx.get("item", "")) == "" or not ctx.get("won", true):
		return
	_each(ctx.player, "loot", func(t: Trigger) -> void:
		t.loot = ctx
		t.position = ctx.position)


func _on_damage_after(ctx: Dictionary) -> void:
	if ctx.world == world and not ctx.killed and not ctx.evaded and _is_blow(ctx):
		_each(ctx.target, "hurt", _fill_blow.bind(ctx))
	if ctx.world != world or float(ctx.proc) <= 0.0 or ctx.evaded or float(ctx.amount) <= 0.0 \
			or ctx.attacker.kind == "none" or ctx.attacker == ctx.target:
		return
	_each(ctx.attacker, "hit", func(t: Trigger) -> void:
		_fill_hit(t, ctx)
		t.killed = ctx.killed)


## Remembers the kill: the enemy is gone by the time it is handled.
func _on_kill(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.attacker.kind != "player" or _kills.size() >= MAX_KILLS_QUEUED \
			or (ctx.tags as Dictionary).get("feeds_nothing", false):
		return
	var items := _items_of(ctx.attacker)
	if not items.keys().any(func(id: String) -> bool:
			return Content.items.has(id) and (Content.items[id] as ItemDef).triggers.has("kill")):
		return
	var slot: int = ctx.enemy
	var chain := int((ctx.tags as Dictionary).get("chain_depth", 0))
	var link: Array = _marked.get(slot, [])
	if not link.is_empty() and link[0] == world.enemies.gen[slot]:
		chain = maxi(chain, link[1])
		_marked.erase(slot)
	var effects := {}
	# Most die carrying none: not worth asking about every effect there is, with hundreds dead at once.
	if world.enemies.fx_mask[slot] != 0:
		for def in Effects.defs():
			var n := Effects.stacks(world, {"kind": "enemy", "id": slot}, def.id)
			if n > 0:
				effects[def.id] = n
	_kills.append([chain, ctx.attacker.id, ctx.position,
		world.enemies.max_hp[slot], effects, str(ctx.elite), str(ctx.def_id)])


## A player brought down counts for the kill triggers only where the teams are enemies.
func _on_player_killed(ctx: Dictionary) -> void:
	if ctx.world != world or _kills.size() >= MAX_KILLS_QUEUED or ctx.attacker.kind != "player" \
			or not Teams.apart(world.teams.team_of(ctx.attacker.id), world.teams.team_of(ctx.player.id)) \
			or (ctx.tags as Dictionary).get("feeds_nothing", false):
		return
	var victim: Player = world.players[ctx.player.id]
	_kills.append([int((ctx.tags as Dictionary).get("chain_depth", 0)), ctx.attacker.id, victim.middle(),
		float(victim.stats["max_health"]), ctx.effects, "", ""])


func _on_ability(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	_each(ctx.caster, "ability", func(t: Trigger) -> void: t.ability = ctx.ability)


func _on_dying(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.cancel:
		return
	_each(ctx.player, "dying", Callable(), func(handler: Callable, t: Trigger) -> void:
		if not ctx.cancel and handler.call(t):
			ctx.cancel = true
			ctx.hp = t.hp)


func _on_tick(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	_visuals = 0
	_numbers = 0
	_indexed = -1
	var delta: float = ctx.delta
	for p: Player in world.players.values():
		if p.alive:
			_watch(p, delta)
	_tick_left -= delta
	if _tick_left <= 0.0:
		_tick_left += TICK
		for p: Player in world.players.values():
			if p.alive:
				_each({"kind": "player", "id": p.peer_id}, "tick", Callable())
		var e := world.enemies
		for i in e.size:
			if e.alive[i] == 1 and not e.items[i].is_empty():
				_each({"kind": "enemy", "id": i}, "tick", Callable())
	for k in mini(_kills.size(), KILLS_PER_TICK):
		var kill: Array = _kills.pop_front()
		_each({"kind": "player", "id": kill[1]}, "kill", func(t: Trigger) -> void:
			t.chain = kill[0]
			t.after_kill = true
			t.position = kill[2]
			t.victim_health = kill[3]
			t.victim_effects = kill[4]
			t.elite = kill[5]
			t.victim = kill[6])


## Keeps what the items ask about a player's movement, and tells of a landing.
func _watch(p: Player, delta: float) -> void:
	var m: Dictionary = _moves.get_or_add(p.peer_id, {})
	var grounded: bool = p.motor.get("grounded", true)
	if p.motor.get("slide_vel", Vector3.ZERO) != Vector3.ZERO:
		m["slid"] = world.run_time
	var air := 0.0 if grounded else float(m.get("air", 0.0)) + delta
	if air >= AIR_AFTER:
		m["flew"] = world.run_time
	var walk := float(p.stats.get("move_speed", 5.0)) * (1.0 + float(p.stats.get("move_speed_pct", 0.0)) / 100.0) \
		* Dials.of("player_speed")
	if not m.has("moved") or p.velocity.length() > 0.5:
		m["moved"] = world.run_time
	if Vector2(p.velocity.x, p.velocity.z).length() > walk * FAST:
		m["fast"] = world.run_time
	var landed := float(m.get("air", 0.0))
	m["air"] = air
	if grounded and landed >= AIR_LAND:
		_each({"kind": "player", "id": p.peer_id}, "land", func(t: Trigger) -> void: t.air_time = landed)
