extends RefCounted
## Enemies with a name: bigger and tougher than their kind, with their name, health and place on every screen. One that is
## nearly beaten runs; if the players let it get away it comes back later, stronger, for the one who hurt it most.

const Orders := preload("orders.gd")
const Report := preload("report.gd")
const Treasury := preload("treasury.gd")

const MOST := 3
const NAME_LENGTH := 32
## So many times the price of an ordinary one.
const PRICE := 6.0
const SIZE := 1.5
const HEALTH := 4.0
## More health and damage for every time it has got away.
const HEALTH_MORE := 1.5
const DAMAGE := 25.0
const DAMAGE_MORE := 20.0
const RUNS_AT := 0.25
const RUNS_FOR := 10.0
const BACK_IN := [45.0, 90.0]
const EVERY := 0.25
const COLOR := Color(0.93, 0.36, 0.3)


class Champion:
	extends RefCounted
	var number := 0
	var name := ""
	var kind := ""
	var slot := -1
	var gen := 0
	## How often it can still get away, and how often it has.
	var lives := 0
	var escapes := 0
	## Run seconds: until when it runs, and when it is back; 0 for neither.
	var runs_until := 0.0
	var back_at := 0.0
	## Peer id -> the damage done to it.
	var hurt_by := {}
	## Whom it is after when it comes back.
	var grudge := 0
	var grudge_name := ""


var world: World
var orders: Orders
var report: Report
var treasury: Treasury
var happened := Callable()
## func(near: Player) -> Vector3: a place out of sight.
var place := Callable()
var list: Array[Champion] = []

var _numbers := 0
var _wait := 0.0


func _init(p_world: World, p_orders: Orders, p_report: Report, p_treasury: Treasury) -> void:
	world = p_world
	orders = p_orders
	report = p_report
	treasury = p_treasury


static func price(def: EnemyDef) -> float:
	return def.cost * PRICE


## Makes the enemy in `slot` one.
func name_it(slot: int, name: String, lives: int) -> Champion:
	var one := Champion.new()
	_numbers += 1
	one.number = _numbers
	one.name = name
	one.kind = world.enemies.defs[world.enemies.etype[slot]].id
	one.lives = lives
	list.append(one)
	_take(one, slot)
	return one


func by_name(name: String) -> Champion:
	for one in list:
		if one.name.to_lower() == name.to_lower():
			return one
	return null


static func squad(one: Champion) -> String:
	return "champion%d" % one.number


func there(one: Champion) -> bool:
	return one.slot >= 0 and world.enemies.alive[one.slot] == 1 and world.enemies.gen[one.slot] == one.gen


## Another planet: they come after the players.
func level_changed() -> void:
	for one in list:
		if one.back_at == 0.0:
			one.back_at = world.run_time + BACK_IN[0]
		one.slot = -1
		one.runs_until = 0.0


func forget() -> void:
	for one in list:
		world.objectives.remove(_id(one))
	list.clear()


## The hook "damage.after".
func hurt(ctx: Dictionary) -> void:
	if list.is_empty() or ctx.target.get("kind", "") != "enemy" or ctx.attacker.get("kind", "") != "player":
		return
	for one in list:
		if one.slot == int(ctx.target.id) and there(one):
			var peer := int(ctx.attacker.id)
			one.hurt_by[peer] = float(one.hurt_by.get(peer, 0.0)) + float(ctx.amount)


## The hook "enemy.killed".
func killed(slot: int) -> void:
	for one: Champion in list.duplicate():
		if one.slot == slot and world.enemies.gen[slot] == one.gen:
			list.erase(one)
			world.objectives.remove(_id(one))
			treasury.reward({"gold": treasury.most_gold() / 2}, world.players.values())
			report.tell("your champion %s has fallen for good" % one.name, true)
			happened.call("champion_died", {"champion": one.name})


func step(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or list.is_empty():
		return
	_wait += EVERY
	for one: Champion in list.duplicate():
		if one.back_at > 0.0:
			if world.run_time >= one.back_at and not world.in_flight() and not world.run_over:
				_return(one)
		elif not there(one):
			# Taken off the map by somebody else.
			_away(one)
		else:
			_watch(one)


func _watch(one: Champion) -> void:
	var share := world.enemies.hp[one.slot] / maxf(world.enemies.max_hp[one.slot], 1.0)
	if one.runs_until > 0.0:
		if world.run_time >= one.runs_until:
			world.enemies.kill(one.slot)
			one.lives -= 1
			one.escapes += 1
			_remember(one)
			_away(one)
			report.tell("%s got away and will be back%s" % [one.name, " for " + report.name_of(one.grudge) if one.grudge != 0 else ""], true)
			happened.call("champion_escaped", {"champion": one.name})
			return
	elif share <= RUNS_AT and one.lives > 0:
		one.runs_until = world.run_time + RUNS_FOR
		orders.give(squad(one), "fall_back", RUNS_FOR + 1.0, 0, null, [], 60.0)
		report.tell("%s is beaten and runs: %d s to finish it" % [one.name, int(RUNS_FOR)], true)
	_show(one, share)


func _remember(one: Champion) -> void:
	var most := 0.0
	for peer: int in one.hurt_by:
		if one.hurt_by[peer] > most and world.players.has(peer):
			most = one.hurt_by[peer]
			one.grudge = peer
			one.grudge_name = world.players[peer].player_name


func _away(one: Champion) -> void:
	one.slot = -1
	one.runs_until = 0.0
	one.back_at = world.run_time + world.rng.randf_range(BACK_IN[0], BACK_IN[1])
	world.objectives.remove(_id(one))


func _return(one: Champion) -> void:
	var after: Player = world.players.get(one.grudge)
	if after == null or not after.alive:
		var alive := world.alive_player_targets()
		if alive.is_empty():
			return
		after = world.players[alive[0][0]]
	var slot := world.director.put(one.kind, place.call(after))
	if slot < 0:
		one.back_at = world.run_time + 5.0
		return
	one.back_at = 0.0
	one.hurt_by.clear()
	_take(one, slot)
	orders.give(squad(one), "attack", 90.0, after.peer_id)
	report.tell("%s is back, after %s" % [one.name, report.name_of(after.peer_id)], true)
	happened.call("champion_back", {"champion": one.name, "player": after.peer_id})


func _take(one: Champion, slot: int) -> void:
	one.slot = slot
	one.gen = world.enemies.gen[slot]
	var ref := {"kind": "enemy", "id": slot}
	world.set_body(ref, {"size": SIZE + 0.2 * one.escapes})
	world.set_modifier(ref, "claude_director", {
		"max_health": world.enemies.max_hp[slot] * (HEALTH - 1.0 + HEALTH_MORE * one.escapes),
		"damage_pct": DAMAGE + DAMAGE_MORE * one.escapes, "control_resist": 50.0})
	orders.regroup(squad(one), [slot])
	_show(one, 1.0)


func _show(one: Champion, share: float) -> void:
	world.objectives.set_objective(_id(one), {"text": "{0}", "values": [one.name], "progress": share,
		"position": world.enemies.pos[one.slot].round(), "color": COLOR, "order": 0.0})


static func _id(one: Champion) -> String:
	return "claude_champion_%d" % one.number


func told() -> Array:
	return list.map(func(one: Champion) -> Dictionary:
		var out := {"name": one.name, "kind": one.kind, "squad": squad(one), "can_still_get_away": one.lives, "got_away": one.escapes}
		if one.back_at > 0.0:
			out["back_in_seconds"] = maxi(int(one.back_at - world.run_time), 0)
		elif there(one):
			out["health_percent"] = int(100.0 * world.enemies.hp[one.slot] / maxf(world.enemies.max_hp[one.slot], 1.0))
			out["runs"] = one.runs_until > 0.0
		if one.grudge != 0:
			out["grudge_against"] = one.grudge
		return out)
