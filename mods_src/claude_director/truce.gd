extends RefCounted
## Who may not strike for a while: everybody, a kind or a squad. They go on moving, by an order or by their own heads. Bosses
## are left out, and so is who fights for the players.
##
## Held in three places: their basic attack stays on its cooldown, a telegraphed one is stopped before it is shown, and
## what lands all the same (a shot in the air, a bite begun before) does nothing.

const Orders := preload("orders.gd")
const EVERY := 0.25
## Kept on their cooldowns, seconds: longer than EVERY for the hastiest too.
const KEPT := 1.5

var world: World
var orders: Orders
## The keys of Orders.key_of -> run seconds.
var until := {}
## Run seconds until which the players have paid for peace (deals.gd): no word of Claude's ends it sooner.
var sworn := 0.0

var _wait := 0.0


func _init(p_world: World, p_orders: Orders) -> void:
	world = p_world
	orders = p_orders


func call_it(who: String, seconds: float) -> void:
	until[Orders.key_of(who)] = maxf(world.run_time + seconds, sworn if who == Orders.ALL else 0.0)
	_keep()


func swear(seconds: float) -> void:
	sworn = world.run_time + seconds
	call_it(Orders.ALL, seconds)


## Whether the players have paid for a peace that still holds.
func is_sworn() -> bool:
	return world.run_time < sworn


## The level or the run is over.
func forget() -> void:
	until.clear()
	sworn = 0.0


## "all" ends every one, but not a peace that was paid for.
func end(who: String) -> void:
	if who == Orders.ALL:
		until.clear()
		if is_sworn():
			until[Orders.ALL] = sworn
	else:
		until.erase(Orders.key_of(who))


func binds(i: int) -> bool:
	if until.is_empty() or i < 0 or i >= world.enemies.size:
		return false
	var e := world.enemies
	var def := e.defs[e.etype[i]]
	if e.alive[i] == 0 or not def.boss.is_empty() or e.side_of(i) != "":
		return false
	return until.has(Orders.ALL) or until.has("kind:" + def.id) or until.has("squad:" + orders.squad_of(i))


func step(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or until.is_empty():
		return
	_wait = EVERY
	for key: String in until.keys():
		if world.run_time >= until[key]:
			until.erase(key)
			orders.tell.call("the truce of %s is over" % key.get_slice(":", key.get_slice_count(":") - 1), false)
	_keep()


func _keep() -> void:
	var e := world.enemies
	for i in e.size:
		if binds(i):
			e.attack_cd[i] = maxf(e.attack_cd[i], KEPT)
			var carrier: Dictionary = world.enemy_attacks.carriers.get(i, {})
			if not carrier.is_empty():
				carrier.wait = maxf(float(carrier.wait), KEPT)


## The hook "enemy.telegraph".
func telegraph(ctx: Dictionary) -> void:
	if ctx.world == world and binds(int(ctx.enemy)):
		ctx.cancel = true


## The hook "damage.before".
func damage(ctx: Dictionary) -> void:
	if ctx.world == world and ctx.attacker.get("kind", "") == "enemy" and binds(int(ctx.attacker.id)):
		ctx.cancel = true


func list() -> Array:
	return until.keys().map(func(key: String) -> Dictionary:
		return {"who": key.get_slice(":", key.get_slice_count(":") - 1), "seconds_left": int(until[key] - world.run_time)})
