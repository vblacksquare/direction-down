class_name Effects
## Status effects, server side. Players keep theirs in Player.effects, enemies in the packed
## arrays of EnemyWorld; this class is the one entry point for both, plus the hooks.
##
## Hooks: "effect.apply" (may change duration/power/stacks or cancel), "effect.tick"
## (damage over time; may change damage or cancel), "effect.expire".

## Seconds between damage-over-time ticks.
const TICK := 0.5
## Cap on floating numbers sent for damage over time, per physics tick.
const MAX_DOT_NUMBERS := 6

static var _defs: Array[EffectDef] = []
static var _index: Dictionary = {}
## Whether any effect changes stats (EffectDef.stats): without one, nobody has to watch for it.
static var any_stats := false


## Call once after mods are loaded.
static func build_table() -> void:
	_defs.clear()
	_index.clear()
	any_stats = false
	for def: EffectDef in Content.effects.values():
		if _defs.size() >= 63:
			push_error("[effects] too many effects, '%s' ignored" % def.id)
			continue
		_index[def.id] = _defs.size()
		_defs.append(def)
		any_stats = any_stats or not def.stats.is_empty()


static func defs() -> Array[EffectDef]:
	return _defs


static func index_of(id: String) -> int:
	return _index.get(id, -1)


## Applies `stacks` of an effect. `power` scales damage over time; `duration` < 0 uses the default.
## `item` names the item behind it, so its damage over time counts for it (RunStats). Returns false if
## nothing was applied.
static func apply(world: World, source: Dictionary, target: Dictionary, id: String,
		duration: float = -1.0, power: float = 1.0, stacks: int = 1, item: String = "") -> bool:
	var e := index_of(id)
	if e < 0 or not world.ref_alive(target) or world.ref_invulnerable(target):
		return false
	var def := _defs[e]
	# Harmful ones are kept from allies as damage is (EnemySides.blocks).
	if not def.buff and (world.enemies.sides.allies > 0 or world.teams.active or target.kind == "entity"
			or source.get("kind") == "entity") and world.teams.spares(source, target):
		return false
	# Buffs, like heals, are for one's own.
	if def.buff and world.teams.withholds(source, target):
		return false
	var ctx := {
		"world": world, "source": source, "target": target, "effect": id,
		"duration": def.duration if duration < 0.0 else duration,
		"power": power, "stacks": stacks, "item": item, "cancel": false,
	}
	Hooks.emit("effect.apply", ctx)
	if ctx.cancel:
		return false
	var time := lasting(world, target, id, float(ctx.duration))
	if time < 0.05 or int(ctx.stacks) <= 0:
		return false
	if target.kind == "player":
		var p: Player = world.players[target.id]
		p.add_effect(e, time, int(ctx.stacks), float(ctx.power), world.encode_ref(source))
	elif target.kind == "entity":
		if not world.entities.add_effect(target.id, e, time, int(ctx.stacks), float(ctx.power), world.encode_ref(source)):
			return false
	else:
		world.enemies.add_effect(target.id, e, time, int(ctx.stacks), float(ctx.power), world.encode_ref(source))
	world.counters.effects[id] = int(world.counters.effects.get(id, 0)) + 1
	return true


## How long `duration` seconds of an effect last on that body: control is cut by its "control_resist".
static func lasting(world: World, target: Dictionary, id: String, duration: float) -> float:
	var e := index_of(id)
	if e >= 0 and _defs[e].control:
		return duration * (1.0 - float(world.ref_stats(target).get("control_resist", 0.0)) / 100.0)
	return duration


## The strength summed over a pile of stacks after `stacks` more of `power` each: it had `had` of them with `sum` between
## them. A stronger application raises the whole pile; of damage over time it raises only as many stacks as it brings,
## those that do not fit under the cap taking the place of weaker ones: each adds what it has over their mean.
static func piled(def: EffectDef, had: int, sum: float, stacks: int, power: float) -> float:
	var added := mini(stacks, def.max_stacks - had)
	var now := sum + power * added
	if not def.hurts():
		return maxf(now, power * (had + added))
	var over := stacks - added
	var mean := sum / had if had > 0 else 0.0
	if over <= 0 or power <= mean:
		return now
	return minf(now + (power - mean) * over, maxf(now, power * (had + added)))


## Whether that application makes the pile last from now: of damage over time, one that adds no stack and is weaker than
## the pile's mean does not. No stacks at all is prolong().
static func lasts(def: EffectDef, had: int, sum: float, stacks: int, power: float) -> bool:
	if stacks <= 0 or had < def.max_stacks or not def.hurts():
		return true
	var mean := sum / had
	return power >= mean or is_equal_approx(power, mean)


## Lets the stacks an effect already has on a body last at least `duration` more seconds.
static func prolong(world: World, target: Dictionary, id: String, duration: float) -> void:
	var e := index_of(id)
	if e < 0 or stacks(world, target, id) == 0:
		return
	if target.kind == "player":
		var p: Player = world.players[target.id]
		p.add_effect(e, duration, 0, 0.0, p.effects[e][3])
	elif target.kind == "entity":
		world.entities.add_effect(target.id, e, duration, 0, 0.0, world.entities.effect(target.id, e)[3])
	else:
		var k := int(target.id) * Effects.defs().size() + e
		world.enemies.add_effect(target.id, e, duration, 0, 0.0, world.enemies.fx_source[k])


static func stacks(world: World, body: Dictionary, id: String) -> int:
	var e := index_of(id)
	if e < 0 or not world.ref_alive(body):
		return 0
	if body.kind == "player":
		var s: Variant = (world.players[body.id] as Player).effects.get(e)
		return 0 if s == null else int(s[1])
	if body.kind == "entity":
		var held := world.entities.effect(body.id, e)
		return 0 if held.is_empty() else int(held[1])
	return world.enemies.effect_stacks(body.id, e)


## The power summed over the stacks of an effect on a body (piled), 0 without it.
static func power_on(world: World, body: Dictionary, id: String) -> float:
	if stacks(world, body, id) == 0:
		return 0.0
	var e := index_of(id)
	if body.kind == "player":
		return float((world.players[body.id] as Player).effects[e][2])
	if body.kind == "entity":
		return float(world.entities.effect(body.id, e)[2])
	return world.enemies.fx_power[int(body.id) * _defs.size() + e]


## [effect index, stacks, ...] of those of a player's effects that change stats, to see when they do.
static func stat_key(effects: Dictionary) -> Array:
	var out: Array = []
	for e: int in effects:
		if not _defs[e].stats.is_empty():
			out.append(e)
			out.append(effects[e][1])
	return out


static func expired(world: World, target: Dictionary, e: int) -> void:
	Hooks.emit("effect.expire", {"world": world, "target": target, "effect": _defs[e].id})


## One damage-over-time tick: `power` is the sum over all stacks, `dt` the covered time.
static func tick_damage(world: World, source_code: int, target: Dictionary, e: int,
		n_stacks: int, power: float, dt: float) -> void:
	var def := _defs[e]
	var per_second := def.damage_per_second
	if def.damage_percent_per_second > 0.0:
		per_second += def.damage_percent_per_second / 100.0 * world.ref_max_health(target)
	var ctx := {"world": world, "target": target, "effect": def.id, "stacks": n_stacks,
		"damage": per_second * power * dt, "cancel": false}
	Hooks.emit("effect.tick", ctx)
	if ctx.cancel or ctx.damage <= 0.0:
		return
	Combat.deal(world, world.decode_ref(source_code), target, ctx.damage, def.damage_type, 0.0, {"dot": true, "effect": def.id})
