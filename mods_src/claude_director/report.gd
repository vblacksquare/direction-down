extends RefCounted
## What Claude sees of the match: how it stands now (look) and what has happened since it was last told (events).
## Names of players are other people's words, so they are cut short and stand only where a name stands.

const Orders := preload("orders.gd")
const Purse := preload("purse.gd")
const Truce := preload("truce.gd")

const MOST_EVENTS := 30
const NAME_LENGTH := 24
## A player below this share of health is worth a word, and again only after having been above the second.
const LOW := 0.3
const WELL := 0.6
const CHECK_EVERY := 0.5

var world: World
var orders: Orders
var purse: Purse
var truce: Truce
## Something has happened that is worth an answer at once.
var urgent := false

var _events: Array[String] = []
var _killed := {}
var _hurt := {}
## Peer id -> {enemy id: damage}, of the whole run.
var _taken := {}
var _low := {}
var _was_at := {}
var _speed := {}
var _wait := 0.0


func _init(p_world: World, p_orders: Orders, p_purse: Purse) -> void:
	world = p_world
	orders = p_orders
	purse = p_purse


func tell(text: String, is_urgent: bool = false) -> void:
	_events.append("%ds: %s" % [int(world.run_time), text])
	if _events.size() > MOST_EVENTS:
		_events.pop_front()
	urgent = urgent or is_urgent


func killed(def_id: String) -> void:
	_killed[def_id] = int(_killed.get(def_id, 0)) + 1


## `ctx` of "damage.after": which kinds get through to the players.
func hurt(ctx: Dictionary) -> void:
	if ctx.target.get("kind", "") != "player" or ctx.attacker.get("kind", "") != "enemy" or float(ctx.amount) <= 0.0:
		return
	var slot := int(ctx.attacker.id)
	if slot >= 0 and slot < world.enemies.size:
		var id := world.enemies.defs[world.enemies.etype[slot]].id
		_hurt[id] = float(_hurt.get(id, 0.0)) + float(ctx.amount)
		var whole: Dictionary = _taken.get_or_add(int(ctx.target.id), {})
		whole[id] = float(whole.get(id, 0.0)) + float(ctx.amount)


func taken_by(peer: int) -> Dictionary:
	return _rounded(_taken.get(peer, {}))


func step(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = CHECK_EVERY
	for p: Player in world.players.values():
		var at: Vector3 = _was_at.get(p.peer_id, p.position)
		_speed[p.peer_id] = Vector2(p.position.x - at.x, p.position.z - at.z).length() / CHECK_EVERY
		_was_at[p.peer_id] = p.position
		var share := _health(p)
		if not p.alive or share > WELL:
			_low.erase(p.peer_id)
		elif share < LOW and not _low.has(p.peer_id):
			_low[p.peer_id] = true
			tell("%s is down to %d%% health" % [name_of(p.peer_id), int(share * 100.0)], true)


func name_of(peer: int) -> String:
	var p: Player = world.players.get(peer)
	return "player %d" % peer if p == null else "player %d (%s)" % [peer, short(p.player_name)]


## Everything at once. What has happened is told once.
func look() -> Dictionary:
	var info := world.level_info()
	var out := {
		"match": "over" if world.run_over else ("paused" if world.paused else ("in flight between planets" if world.in_flight() else "on")),
		"time": int(world.run_time),
		"planet": str(info.get("planet", "")) if str(info.get("planet", "")) != "" else "first",
		"stage": int(info.get("stage", 0)) + 1,
		"difficulty": snappedf(world.difficulty, 0.01),
		"calm_seconds_left": int(maxf(Dials.of("calm_time") - world.director.waves.time, 0.0)),
		"you_direct": purse.on,
		"players": _players(),
		"enemies": _enemies(),
		"squads": _squads(),
		"orders": orders.given.values().map(func(o: Orders.Order) -> Dictionary: return _order(o)),
		"since_last_look": {"killed": _killed, "damage_to_players": _rounded(_hurt), "events": _events},
	}
	if not truce.until.is_empty():
		out["truces"] = truce.list()
	if purse.on:
		out["budget"] = {"now": snappedf(purse.money, 0.1), "per_second": snappedf(purse.income, 0.01), "most": int(purse.holds())}
	var bosses: Array = world.boss_fight.fights().map(func(id: int) -> Dictionary:
		var f := world.boss_fight.fight(id)
		return {"boss": f.def_id, "stage": f.stage, "phase": f.phase,
			"health_percent": int(100.0 * float(f.hp) / maxf(float(f.max_hp), 1.0))})
	if not bosses.is_empty():
		out["bosses"] = bosses
	_killed = {}
	_hurt = {}
	_events = []
	urgent = false
	return out


## Everybody there is on this planet and what they cost, the ones to be had now first.
func bestiary() -> Dictionary:
	var now := []
	var later := []
	for def: EnemyDef in Content.enemies.values():
		if not def.bought() or world.director.weight(def) <= 0.0:
			continue
		var line := {"id": def.id, "name": tr(def.name_key), "cost": snappedf(def.cost, 0.1), "health": int(def.health),
			"speed": snappedf(def.speed, 0.1), "damage": snappedf(def.damage, 0.1), "reach": snappedf(def.attack_range, 0.1),
			"traits": _traits(def)}
		var why := purse.refusal(def)
		if why == "":
			now.append(line)
		else:
			line["not_yet"] = why
			later.append(line)
	var elites := []
	for def: EliteDef in Content.elites.values():
		if def.weight > 0.0:
			var line := {"id": def.id, "cost_times": def.cost_mult, "health_times": def.health_mult,
				"carries": def.items.keys()}
			if def.sized():
				line["size_times"] = [snappedf(def.scale * def.size_min, 0.1), snappedf(def.scale * def.size_max, 0.1)]
			var why := purse.elite_refusal(def.id)
			if why != "":
				line["not_yet"] = why
			elites.append(line)
	return {"difficulty": snappedf(world.difficulty, 0.01), "can_buy": now, "later": later, "elites": elites,
		"elites_you_may_add_now": purse.elites_left(),
		"note": "health also grows with difficulty, at no extra cost"}


func _traits(def: EnemyDef) -> Array[String]:
	var out: Array[String] = ["shooter" if def.projectile != "" else "melee"]
	if def.fly_height > 0.0:
		out.append("flies")
	if def.climbs:
		out.append("climbs walls")
	if orders.own_of(def).is_valid():
		out.append("has a way of its own to fight, which it keeps under orders")
	if not def.guard.is_empty():
		out.append("shields those behind it")
	if not def.aura.is_empty():
		out.append("strengthens those round it")
	if def.speed <= 0.0:
		out.append("does not move")
	if def.is_mini():
		out.append("mini-boss, takes orders only by its id or as boss")
	return out


func _players() -> Array:
	var out := []
	for p: Player in world.players.values():
		var look_at := PlayerMotor.aim_dir(p.yaw, 0.0)
		out.append({"id": p.peer_id, "name": short(p.player_name), "hero": p.character, "alive": p.alive, "gold": int(p.gold),
			"health_percent": int(_health(p) * 100.0), "at": _point(p.position),
			"looks_towards": [snappedf(look_at.x, 0.1), snappedf(look_at.z, 0.1)],
			"speed": snappedf(_speed.get(p.peer_id, 0.0), 0.1),
			"metres_above_ground": int(maxf(p.position.y - world.level.height_at(p.position.x, p.position.z), 0.0))})
	return out


func _enemies() -> Dictionary:
	var e := world.enemies
	var slots := {}
	var asleep := 0
	for i in e.size:
		if e.alive[i] == 1 and e.side_of(i) != EnemySides.PLAYERS_NAME:
			if e.posts.has(i) or e.defs[e.etype[i]].speed <= 0.0:
				asleep += 1
				continue
			var id := e.defs[e.etype[i]].id
			if not slots.has(id):
				slots[id] = []
			slots[id].append(i)
	var kinds := {}
	for id: String in slots:
		kinds[id] = _group(slots[id])
	return {"alive": e.hostile_count(), "of_them_asleep_in_camps": asleep, "on_their_way": purse.coming(),
		"limit": world.director.max_enemies, "kinds": kinds}


func _squads() -> Dictionary:
	var out := {}
	for squad_name: String in orders.squads:
		var squad: Orders.Squad = orders.squads[squad_name]
		var alive := squad.members.keys().filter(func(i: int) -> bool:
			return world.enemies.alive[i] == 1 and world.enemies.gen[i] == squad.members[i])
		if alive.is_empty():
			continue
		out[squad_name] = _group(alive)
		out[squad_name]["of"] = squad.formed
	return out


## How many, how far from the nearest player, on which side of that player, and how healthy.
func _group(slots: Array) -> Dictionary:
	var e := world.enemies
	var middle := Vector3.ZERO
	var health := 0.0
	var elites := 0
	for i: int in slots:
		middle += e.pos[i]
		health += e.hp[i] / maxf(e.max_hp[i], 1.0)
		elites += 1 if e.elite_of(i) != null else 0
	middle /= slots.size()
	var out := {"count": slots.size(), "health_percent": int(100.0 * health / slots.size())}
	if elites > 0:
		out["elites"] = elites
	var nearest: Player = null
	for p: Player in world.players.values():
		if p.alive and (nearest == null or p.position.distance_squared_to(middle) < nearest.position.distance_squared_to(middle)):
			nearest = p
	if nearest == null:
		return out
	var close := INF
	for i: int in slots:
		close = minf(close, e.pos[i].distance_to(nearest.position))
	out["near_player"] = nearest.peer_id
	out["middle_metres_off"] = int(middle.distance_to(nearest.position))
	out["closest_metres_off"] = int(close)
	out["side"] = _side(nearest, middle)
	return out


static func _side(p: Player, at: Vector3) -> String:
	var to := at - p.position
	var forward := PlayerMotor.aim_dir(p.yaw, 0.0)
	var turn := rad_to_deg(Vector2(forward.x, forward.z).angle_to(Vector2(to.x, to.z)))
	if absf(turn) <= 45.0:
		return "front"
	if absf(turn) >= 135.0:
		return "behind"
	return "right" if turn > 0.0 else "left"


## One enemy. Its id holds for it alone: whoever stands in its slot after it has another.
func one(i: int) -> Dictionary:
	var e := world.enemies
	var out := {"id": i * 256 + e.gen[i], "kind": e.defs[e.etype[i]].id, "at": _point(e.pos[i]),
		"health_percent": int(100.0 * e.hp[i] / maxf(e.max_hp[i], 1.0))}
	var elite := e.elite_of(i)
	if elite != null:
		out["elite"] = elite.id
	if orders.squad_of(i) != "":
		out["squad"] = orders.squad_of(i)
	var order := orders.order_of(i)
	if order != null:
		out["order"] = order.kind
	if truce.binds(i):
		out["may_not_strike"] = true
	return out


## -1 for one that is gone.
func slot_of(id: int) -> int:
	var i := id >> 8
	return i if id >= 0 and i < world.enemies.size and world.enemies.alive[i] == 1 and world.enemies.gen[i] == id & 255 else -1


func _order(o: Orders.Order) -> Dictionary:
	var out := {"who": o.who, "order": o.kind, "seconds_left": int(o.until - world.run_time)}
	if o.player != 0:
		out["player"] = o.player
	if o.place != null:
		out["at"] = _point(o.place)
	if not o.way.is_empty():
		out["points"] = o.way.map(_point)
	return out


static func _health(p: Player) -> float:
	return clampf(p.hp / maxf(float(p.stats.get("max_health", 100.0)), 1.0), 0.0, 1.0)


static func _point(p: Vector3) -> Array:
	return [int(p.x), int(p.z)]


static func _rounded(d: Dictionary) -> Dictionary:
	var out := {}
	for key: String in d:
		out[key] = int(d[key])
	return out


static func short(text: String) -> String:
	return text.replace("\n", " ").left(NAME_LENGTH)
