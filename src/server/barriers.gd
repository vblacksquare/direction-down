class_name Barriers
## Barriers soak up damage before health. A "physical" barrier takes only physical damage, a "magical"
## one only magical, an "any" one every type, pure included; damage hits its own type first, then "any".
## A body has one pool per type: adding stacks the amount and keeps the longer of the two times.
## Server only. Players keep theirs in Player.barrier, enemies in EnemyWorld.barrier.
##
## Hook: "barrier.add" (may change amount / duration or cancel).

const TYPES: Array[String] = ["physical", "magical", "any"]
const ANY := 2
## Default lifetime, seconds.
const DURATION := 10.0


## Gives `target` a barrier. Returns false if nothing was added.
static func add(world: World, target: Dictionary, amount: float, type: String = "any",
		duration: float = DURATION) -> bool:
	if TYPES.find(type) < 0 or amount <= 0.0 or target.kind == "entity" or not world.ref_alive(target):
		return false
	var ctx := {"world": world, "target": target, "type": type, "amount": amount, "duration": duration,
		"cancel": false}
	Hooks.emit("barrier.add", ctx)
	var k := TYPES.find(str(ctx.type))
	if ctx.cancel or k < 0 or float(ctx.amount) <= 0.0 or float(ctx.duration) <= 0.0:
		return false
	if target.kind == "player":
		(world.players[target.id] as Player).add_barrier(k, float(ctx.amount), float(ctx.duration))
	else:
		world.enemies.add_barrier(target.id, k, float(ctx.amount), float(ctx.duration))
	return true


## What is left of the body's barrier of one type, or of all of them when `type` is "".
static func amount(world: World, body: Dictionary, type: String = "") -> float:
	# Entities have no barriers.
	if body.kind == "entity" or not world.ref_alive(body):
		return 0.0
	var pools: Array = world.players[body.id].barrier if body.kind == "player" \
		else world.enemies.barriers_of(body.id)
	var k := TYPES.find(type)
	if k >= 0:
		return pools[k]
	return pools[0] + pools[1] + pools[2]


## Takes `amount` of `dtype` damage out of the target's barriers; returns how much they soaked up.
static func absorb(world: World, target: Dictionary, dtype: String, amount: float) -> float:
	if target.kind == "entity":
		return 0.0
	var def: DamageTypeDef = Content.damage_types.get(dtype)
	var own := TYPES.find(def.barrier if def else dtype)
	var order: Array[int] = [ANY]
	if own >= 0 and own != ANY:
		order.push_front(own)
	if target.kind == "player":
		return (world.players[target.id] as Player).absorb_barrier(order, amount)
	return world.enemies.absorb_barrier(target.id, order, amount)
