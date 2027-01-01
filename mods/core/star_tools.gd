extends RefCounted
## What the variations of the inborn abilities (dead_star.gd) are written with. `t` is an ItemTriggers.Trigger, which a
## variation of an ability is told as well: whose it is, of what level (t.value of the item's numbers), and what it can do
## to those round it. A blow of an ability is an attack (proc above 0): it crits and sets off what items do on a hit. What
## a passive deals of itself is t.deal, which sets off nothing.

const CardKit := preload("card_kit.gd")
const Prices := preload("star_prices.gd")

const NOBODY := {"kind": "none", "id": 0}
## The light of a dead star.
const STAR := Color("#b7a4f5")
## Numbers that are the player's damage: told with his bonuses.
const BLOWS: Array[String] = ["damage", "blast", "shot"]
## Effects that are always drawn: they tell where it is dangerous, or are what the ability is seen by.
const SEEN := {"important": true}

static var api: ModApi


## A variation of an ability. numbers: name -> [at level 1, each further level, unit, where it stops]; they are its
## upgrades, its facts and what its text may name. ability: what is different from the original; its `use` is func(t),
## its "upgrades" and "facts" come on top of `numbers` (what every working of an ability keeps).
## `play` left out: the ring of an ability without a look of its own.
static func ability(of: String, id: String, numbers: Dictionary, d: Dictionary, item: Dictionary = {}) -> ItemDef:
	var own := d.duplicate()
	var weapon: bool = own.get("weapon") is Dictionary
	var more: Dictionary = own.get("upgrades", {})
	own["upgrades"] = numbers
	own["facts"] = []
	for name: String in numbers:
		if name in ["cooldown", "reload", "mana_cost", "mana_share"] or weapon and name in ["damage", "range"]:
			continue
		var n: Array = numbers[name]
		own.facts.append({"name": name, "value": n[0], "unit": n[2] if n.size() > 2 and n[2] != "#" else "", "damage": name in BLOWS})
	if numbers.has("cooldown"):
		own["cooldown"] = numbers.cooldown[0]
	if numbers.has("mana_cost"):
		own["mana_cost"] = numbers.mana_cost[0]
	if numbers.has("range") and not own.has("reach"):
		own["reach"] = numbers.range[0]
	if weapon:
		if numbers.has("damage"):
			own.weapon["damage"] = numbers.damage[0]
		if numbers.has("reload"):
			own.weapon["reload_time"] = numbers.reload[0]
		if numbers.has("range"):
			own.weapon["reach"] = numbers.range[0]
			own.upgrades = numbers.merged({"reach": numbers.range})
			own.upgrades.erase("range")
	own["upgrades"] = own.upgrades.merged(more)
	own.facts.append_array(d.get("facts", []))
	if own.has("use"):
		var fn: Callable = own.use
		own["use"] = func(world: World, caster: Dictionary, level: int) -> void: fn.call(world.ref_trigger(caster, id, level))
	own.merge({"play": Callable(), "predict": Callable(), "effects": {}, "impact": {}, "vfx": {}})
	return api.variation(of, {"id": id, "ability": own, "values": numbers}.merged(item, true).merged(Prices.of(id)))


## A variation of what works by itself.
static func passive(of: String, id: String, numbers: Dictionary, item: Dictionary) -> ItemDef:
	return api.variation(of, {"id": id, "values": numbers}.merged(item, true).merged(Prices.of(id)))


# --- Blows -------------------------------------------------------------------

static func hit(t: ItemTriggers.Trigger, body: Dictionary, amount: float, type := "magical", proc := 1.0,
		tags: Dictionary = {}) -> Dictionary:
	return Combat.deal(t.world, t.owner, body, amount, type, proc, {"source": t.item.id}.merged(tags, true))


## Everybody round a point; returns them.
static func blow(t: ItemTriggers.Trigger, at: Vector3, radius: float, amount: float, type := "magical", proc := 0.5,
		most := 40) -> Array[Dictionary]:
	var met := t.foes(at, radius, most)
	for body in met:
		hit(t, body, amount, type, proc, {"explosion": true})
	return met


## What stands where the caster looks: World.shot_ray's answer, with "at", the body's middle or where the ray ended.
static func aimed(t: ItemTriggers.Trigger, reach: float, wide := 0.5) -> Dictionary:
	var aim := t.world.ref_aim(t.owner)
	t.world.counters.shots += 1
	var out := t.world.shot_ray(t.owner, aim.origin, aim.dir, reach, wide)
	t.world.objects.strike_ray(CardKit.player(t), aim.origin, out.position)
	out["at"] = t.world.ref_pos(out.body) if out.body.kind != "none" else out.position
	return out


## The enemies on the way from one point to another, within `wide` metres of it.
static func on_line(t: ItemTriggers.Trigger, from: Vector3, to: Vector3, wide: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var e := t.world.enemies
	var way := from.direction_to(to)
	var far := from.distance_to(to)
	if far < 0.01:
		return out
	for i in e.size:
		if e.alive[i] == 1 and not e.spared(i) and e.ray_at(i, from, way, far, wide) > 0.0:
			out.append({"kind": "enemy", "id": i})
	return out


## For `t.foes`: everybody there is, so that nobody is lost in a crowd.
const ANY := 100000


## Who is in a jet from `from` along `dir`, `half` radians to each side and `reach` metres long. A body is measured at its
## point level with the line of aim and with its thickness, so that an aim at a tall boss meets it. Within 2 m all are in.
static func in_jet(t: ItemTriggers.Trigger, from: Vector3, dir: Vector3, half: float, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var e := t.world.enemies
	var level := maxf(Vector2(dir.x, dir.z).length(), 0.01)
	# (Wider than the jet: foes are found by their feet.)
	for body in t.foes(from, reach + 8.0, ANY):
		var at := t.world.ref_pos(body)
		var thick := 0.0
		if body.kind == "enemy":
			at = e.body_at(body.id, from + dir / level * Vector2(at.x - from.x, at.z - from.z).length()) if e.laid.has(body.id) else \
				e.core_at(body.id, from.y + dir.y / level * Vector2(at.x - from.x, at.z - from.z).length())
			thick = e.thick_of(body.id)
		var way := at - from
		var far := way.length()
		if far < 2.0 or (far - thick <= reach and way.angle_to(dir) <= half + asin(minf(thick / far, 1.0))):
			out.append(body)
	return out


## Where a straight way from the caster's eye ends: at the level, or after so many metres.
static func way_end(t: ItemTriggers.Trigger, far: float) -> Vector3:
	var aim := t.world.ref_aim(t.owner)
	return CardKit.flight_end(t.world, aim.origin, aim.dir, far)


## The caster's middle.
static func me(t: ItemTriggers.Trigger) -> Vector3:
	return t.world.ref_pos(t.owner)


## The ground under a point.
static func ground(world: World, at: Vector3) -> Vector3:
	return Vector3(at.x, world.level.height_at(at.x, at.z), at.z)


## Where the caster looks, along the ground.
static func ahead(t: ItemTriggers.Trigger) -> Vector3:
	var dir: Vector3 = t.world.ref_aim(t.owner).dir
	dir.y = 0.0
	return dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD


static func stun(t: ItemTriggers.Trigger, body: Dictionary, seconds: float) -> void:
	t.apply(body, "stun", 1.0, 1, seconds)


## Throws the enemies away from a point, up by `lift` m/s.
static func toss(t: ItemTriggers.Trigger, bodies: Array[Dictionary], at: Vector3, speed: float, lift: float) -> void:
	for body in bodies:
		if body.kind == "enemy" and t.world.ref_alive(body):
			var way := (t.world.enemies.pos[body.id] - at) * Vector3(1.0, 0.0, 1.0)
			t.world.enemies.toss(body.id, way.normalized() * speed + Vector3.UP * lift)


static func burn(t: ItemTriggers.Trigger, body: Dictionary, stacks: int, power := 1.0) -> void:
	if t.world.ref_alive(body):
		t.apply(body, "burn", power, stacks)


## Makes an enemy fight for the caster for so long, after which it falls. No boss, and `most` of them at once.
static func turn(t: ItemTriggers.Trigger, body: Dictionary, seconds: float, most: int) -> bool:
	var e := t.world.enemies
	if body.kind != "enemy" or not t.is_player() or not e.movable(body.id) or e.sides.side_of(body.id) != "" \
			or servants(t).size() >= most or not e.set_side(body.id, "players", t.owner):
		return false
	_serve(t, body, seconds)
	return true


## Raises a dead enemy beside a point, to fight for the caster for so long.
static func raise(t: ItemTriggers.Trigger, enemy: String, at: Vector3, seconds: float, most: int) -> bool:
	if enemy == "" or servants(t).size() >= most:
		return false
	var slot := t.world.spawn_ally(enemy, at, t.owner)
	if slot < 0:
		return false
	_serve(t, {"kind": "enemy", "id": slot}, seconds)
	return true


static func servants(t: ItemTriggers.Trigger) -> Array:
	return (t.notes().get("servants", []) as Array).filter(func(code: int) -> bool:
		return t.world.ref_alive(t.world.decode_ref(code)))


static func _serve(t: ItemTriggers.Trigger, body: Dictionary, seconds: float) -> void:
	var world := t.world
	var code := world.encode_ref(body)
	t.notes()["servants"] = servants(t) + [code]
	Effects.apply(world, t.owner, body, "risen", seconds + 1.0, 1.0, 1, t.item.id)
	t.show("shockwave", world.enemies.pos[body.id], {"radius": 2.5, "color": STAR, "duration": 1.6})
	world.after(seconds, func() -> void:
		var now := world.decode_ref(code)
		if world.ref_alive(now) and world.enemies.sides.is_ally(now.id):
			world.enemies.sides.ally_died(NOBODY, now.id))


# --- Time --------------------------------------------------------------------

## Runs fn after so many seconds, if the caster is alive then.
static func later(t: ItemTriggers.Trigger, seconds: float, fn: Callable) -> void:
	t.world.after(seconds, func() -> void:
		if t.world.ref_alive(t.owner):
			fn.call())


## fn(k) every so many seconds, the first at once, for as long as it returns true, `times` at most and the caster lives.
static func going(t: ItemTriggers.Trigger, every: float, times: int, fn: Callable, k := 0) -> void:
	if k >= times or not t.world.ref_alive(t.owner) or not fn.call(k):
		return
	t.world.after(every, func() -> void: going(t, every, times, fn, k + 1))


## Stats of the caster's own, `share` (0 to 1) of what is said, in steps of a tenth: they are sent only as they change.
static func lean(t: ItemTriggers.Trigger, stats: Dictionary, share: float) -> void:
	var step := roundi(clampf(share, 0.0, 1.0) * 10.0)
	var key := [step, t.stacks]
	if t.notes().get("leans") == key:
		return
	t.notes()["leans"] = key
	var own := {}
	if step > 0:
		for stat: String in stats:
			own[stat] = snappedf(float(stats[stat]) * step / 10.0, 0.01)
	t.world.set_modifier(t.owner, t.item.id, own)


## Stats of the caster's own for so long; told again, they go on.
static func boost(t: ItemTriggers.Trigger, stats: Dictionary, seconds: float) -> void:
	var until := t.world.run_time + seconds
	t.notes()["until"] = until
	t.world.set_modifier(t.owner, t.item.id, stats)
	t.world.after(seconds + 0.02, func() -> void:
		if float(t.notes().get("until", 0.0)) <= until:
			t.world.set_modifier(t.owner, t.item.id, {}))


## The enemies lose sight of the caster, or find him again. Asked for only as it changes: they all look anew.
static func hide(t: ItemTriggers.Trigger, on: bool) -> void:
	if bool(t.notes().get("hidden", false)) != on:
		t.notes()["hidden"] = on
		t.world.set_targeting(t.owner, {"hidden": true} if on else {}, t.item.id)


# --- Looks -------------------------------------------------------------------

## An effect that is always drawn (star_fx.gd, card_looks.gd).
static func show(t: ItemTriggers.Trigger, id: String, at: Vector3, args: Dictionary = {}) -> void:
	t.world.push_event(["vfx", id, at, SEEN.merged(args)])


## A flash of light between two points.
static func line(t: ItemTriggers.Trigger, from: Vector3, to: Vector3, color: Color, width := 0.06, seconds := 0.25) -> void:
	show(t, "star_line", from, {"to": to, "color": color, "width": width, "seconds": seconds})


## One of the owner's shots that aims by itself.
static func dart(t: ItemTriggers.Trigger, from: Vector3, body: Dictionary, amount: float, color: Color, type := "physical",
		proc := 0.4) -> void:
	t.show("sentry_shot", from, {"to": t.world.ref_pos(body), "color": color})
	hit(t, body, amount, type, proc)


## Something of the caster's lies on the ground until an enemy comes within `reach` of it, for so long; then
## went.call(at). `look`: the star_totem's kind. With more than `most` of them the oldest is gone.
static func trap(t: ItemTriggers.Trigger, at: Vector3, reach: float, seconds: float, most: int, look: Dictionary, went: Callable) -> void:
	var laid: Array = t.notes().get_or_add("laid", [])
	var mine := {"at": at}
	laid.append(mine)
	while laid.size() > most:
		show(t, "star_gone", laid.pop_front().at)
	show(t, "star_totem", at, {"seconds": seconds, "radius": reach}.merged(look))
	going(t, 0.2, int(seconds / 0.2), func(k: int) -> bool:
		if not laid.any(func(other: Dictionary) -> bool: return is_same(other, mine)):
			return false
		if k > 1 and not t.foes(at, reach, 1).is_empty():
			laid.erase(mine)
			show(t, "star_gone", at)
			went.call(at)
			return false
		if k == int(seconds / 0.2) - 1:
			laid.erase(mine)
		return true)


## Burning, freezing or whatever else ground: `each.call(body)` every `every` seconds for those who stand on it.
static func patch(t: ItemTriggers.Trigger, at: Vector3, radius: float, seconds: float, every: float, color: Color, each: Callable,
		kind := "zone") -> void:
	show(t, "star_zone", at, {"radius": radius, "seconds": seconds, "color": color, "kind": kind})
	going(t, every, int(seconds / every) + 1, func(_k: int) -> bool:
		for body in t.foes(at, radius, 24):
			each.call(body)
		return true)
