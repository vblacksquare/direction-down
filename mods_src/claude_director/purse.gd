extends RefCounted
## What Claude buys enemies with, instead of the game's own director. It earns what the director would have earned, no
## more, and pays the same prices for the same enemies; only when, which and from where is its own to decide.
## What was bought comes one by one, a tick each, so that a big wave makes no long tick.

const Orders := preload("orders.gd")

## The purse holds the income of so many seconds: enough for one great wave, not for ten saved minutes.
const HOLDS := 120.0
const HOLDS_LEAST := 60.0
const MOST_AT_ONCE := 80
## So many elites may be there however few the enemies are.
const ELITES_LEAST := 2
const TRIES := 24
## Half the width of a side, degrees.
const SIDE_WIDTH := 35.0
## Turned from where the player looks, degrees to the left.
const SIDES := {"front": 0.0, "left": 90.0, "behind": 180.0, "right": -90.0}

var world: World
var orders: Orders
var on := false
var money := 0.0
## A second, at present.
var income := 0.0
## [EnemyDef, elite id, squad, middle of the group, metres round it, price], in the order they come.
var _coming: Array[Array] = []
## The elite of the one that is being placed: `Director.put` takes none, the hook "director.spawn" does.
var _elite := ""
var _placing := false


func _init(p_world: World, p_orders: Orders) -> void:
	world = p_world
	orders = p_orders


func take() -> void:
	if on:
		return
	on = true
	money = 0.0
	income = 0.0


## The game's director goes on with what is left.
func give_back() -> void:
	if not on:
		return
	_refund()
	world.director.credits += money
	on = false
	money = 0.0
	income = 0.0


## Another level: nothing saved up, as for the director.
func forget() -> void:
	_coming.clear()
	money = 0.0


func holds() -> float:
	return maxf(income * HOLDS, HOLDS_LEAST)


func coming() -> int:
	return _coming.size()


## The hook "director.rate", after everybody else: the director earns nothing, what it would have had comes here. Alarms
## and leftovers of a wave go through its credits, below zero too.
func rate(ctx: Dictionary) -> void:
	if not on or ctx.world != world:
		return
	var waves := world.director.waves
	income = maxf(float(ctx.rate), 0.0) * (Dials.of("calm_rate") if waves.calm() else waves.growth())
	ctx.rate = 0.0
	money += world.director.credits
	world.director.credits = 0.0


## The hook "director.spawn": one of ours becomes the elite that was paid for.
func dress(ctx: Dictionary) -> void:
	if _placing and ctx.world == world:
		ctx.elite = _elite


func step(delta: float) -> void:
	if not on:
		return
	if world.in_flight() or world.alive_player_count() == 0:
		return
	money = minf(money + income * delta, maxf(money, holds()))
	if not _coming.is_empty():
		_place(_coming.pop_front())


## Why an enemy cannot be bought now, "" if it can.
func refusal(def: EnemyDef) -> String:
	if not def.bought() or world.director.weight(def) <= 0.0:
		return "does not live on this planet"
	if def.min_difficulty > world.difficulty:
		return "comes from difficulty %s on" % snappedf(def.min_difficulty, 0.1)
	if not world.director.alarms.allows(def):
		return "its faction has not been woken yet"
	return ""


func elite_refusal(id: String) -> String:
	var elite: EliteDef = Content.elites.get(id)
	if elite == null or elite.weight <= 0.0:
		return "no such elite"
	if elite.min_difficulty > world.difficulty:
		return "comes from difficulty %s on" % snappedf(elite.min_difficulty, 0.1)
	return ""


## How many elites more may come: they stay as rare as the game wants them (the rule "elite_chance_max").
func elites_left() -> int:
	var e := world.enemies
	var elites := 0
	for i in e.size:
		if e.alive[i] == 1 and e.elite_of(i) != null and e.side_of(i) == "":
			elites += 1
	for one in _coming:
		elites += 1 if one[1] != "" else 0
	var most := maxi(ELITES_LEAST, int((e.hostile_count() + _coming.size()) * Dials.of("elite_chance_max")))
	return maxi(most - elites, 0)


func price(def: EnemyDef, elite: String) -> float:
	return def.cost * ((Content.elites[elite] as EliteDef).cost_mult if elite != "" else 1.0)


## Buys `count` of an enemy for a group that comes together round `middle`. Returns {"enemy", "bought"} and, if fewer than
## asked, "why".
func buy(id: String, count: int, elite: String, squad: String, middle: Vector3, room: float) -> Dictionary:
	var out := {"enemy": id, "bought": 0}
	var def: EnemyDef = Content.enemies.get(id)
	if def == null:
		out["why"] = "no such enemy; see bestiary"
		return out
	out["why"] = refusal(def)
	if out.why == "" and elite != "":
		out["why"] = elite_refusal(elite)
	if out.why == "" and def.is_mini() and elite != "":
		out["why"] = "a mini-boss is never elite"
	if out.why != "":
		return out
	var cost := price(def, elite)
	var elites := elites_left() if elite != "" else 0
	while out.bought < count:
		if world.enemies.hostile_count() + _coming.size() >= world.director.max_enemies:
			out["why"] = "the map is full"
			return out
		if _coming.size() >= MOST_AT_ONCE:
			out["why"] = "too many on their way already"
			return out
		if elite != "" and out.bought >= elites:
			out["why"] = "enough elites for so few enemies"
			return out
		if cost > money:
			out["why"] = "not enough budget: one costs %s" % snappedf(cost, 0.1)
			return out
		money -= cost
		_coming.append([def, elite, squad, middle, room, cost])
		out.bought += 1
	out.erase("why")
	return out


## A place for a group: at a side of a player, on dry ground, out of everybody's sight if there is such a one. `side` "any":
## anywhere round them; metres 0: as far off as the director would put them.
func place(player: Player, side: String, metres: float) -> Vector3:
	var near := Dials.of("enemy_spawn_near")
	var far := maxf(Dials.of("enemy_spawn_far"), near)
	if metres > 0.0:
		near = clampf(metres, near, far * 1.5)
		far = near + 4.0
	var fallback: Variant = null
	for attempt in TRIES:
		var turn := world.rng.randf() * TAU
		if SIDES.has(side):
			turn = deg_to_rad(SIDES[side] + world.rng.randf_range(-SIDE_WIDTH, SIDE_WIDTH))
		var dir := PlayerMotor.aim_dir(player.yaw + turn, 0.0)
		var p := _ground(player.position + dir * world.rng.randf_range(near, far))
		if world.level.is_water(p.x, p.z, 0.6):
			continue
		if SpawnSight.hidden(world, p, Dials.of("enemy_spawn_near")):
			return p
		if fallback == null and _clear(p):
			fallback = p
	if fallback != null:
		return fallback
	var anywhere: Variant = world.pick_enemy_spawn_point()
	return anywhere if anywhere != null else player.position


func _place(one: Array) -> void:
	var def: EnemyDef = one[0]
	var at: Vector3 = one[3]
	for attempt in 6:
		var off := Vector2.from_angle(world.rng.randf() * TAU) * sqrt(world.rng.randf()) * float(one[4])
		var p := _ground(at + Vector3(off.x, 0.0, off.y))
		if not world.level.is_water(p.x, p.z, 0.6) and _clear(p):
			at = p
			break
	# The players have moved since: not in their faces.
	if not _clear(at):
		var other: Variant = world.pick_enemy_spawn_point()
		if other != null:
			at = other
	_elite = one[1]
	_placing = true
	var slot := world.director.put(def.id, at)
	of_the_crowd(world, slot)
	_placing = false
	if slot < 0:
		money += float(one[5])
	elif one[2] != "":
		orders.enlist(one[2], slot)


func _refund() -> void:
	for one in _coming:
		money += float(one[5])
	_coming.clear()


func _ground(p: Vector3) -> Vector3:
	p = world.level.clamp_inside(p)
	p.y = world.level.height_at(p.x, p.z) + 2.0
	return world.level.under_roof(p, 2.0)


## Whether no living player is nearer than an enemy may appear.
func _clear(p: Vector3) -> bool:
	var least := Dials.of("enemy_spawn_near") * 0.8
	for target: Array in world.alive_player_targets():
		var to: Vector3 = target[1] - p
		if Vector2(to.x, to.z).length() < least:
			return false
	return true

## One the budget bought is of the crowd, as those the game's own waves send: its kill pays by the size of the crowd
## (mod API 1.32; older games pay the same for everybody).
static func of_the_crowd(world: World, slot: int) -> void:
	if slot >= 0 and "paced" in world.enemies:
		world.enemies.get("paced")[slot] = true
