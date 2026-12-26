class_name StatBlock
extends RefCounted
## Computes final stats from defaults, per-body base values and item stacks.
## Used for players and enemies alike.


## `raised`: the levels that raised one number alone (Player.raised).
## `enemy`: the body is an enemy's, which hooks may treat otherwise (a player's base holds only what its character has
## of its own). `extra`: stat id -> what comes on top of the items (status effects, World.set_modifier). `body` (a body
## reference) and `world`: for the hook, where they are known.
static func compute(base: Dictionary, items: Dictionary, enemy: bool = false, extra: Dictionary = {},
		body: Dictionary = {}, world: World = null, raised: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {}
	for def: StatDef in Content.stats.values():
		out[def.id] = def.default_value
	for id in base:
		out[id] = float(base[id])
	for item_id in items:
		var def: ItemDef = Content.items.get(item_id)
		if def == null:
			continue
		var stacks := int(items[item_id])
		for stat_id: String in def.plain_stats():
			var at := StatLevels.level(stacks, raised[item_id], stat_id) if raised.has(item_id) else stacks
			out[stat_id] = float(out.get(stat_id, 0.0)) + def.gain(stat_id, at)
	add(out, extra)
	Hooks.emit("stats.compute", {"stats": out, "base": base, "items": items, "enemy": enemy, "body": body, "world": world})
	for id in out:
		var def: StatDef = Content.stats.get(id)
		if def:
			out[id] = clampf(out[id], def.min_value, def.max_value)
	return out


## Adds `times` of the numbers of `more` to those of `into`.
static func add(into: Dictionary, more: Dictionary, times: int = 1) -> void:
	for id: String in more:
		into[id] = float(into.get(id, 0.0)) + float(more[id]) * times


## `base` with what an enemy's definition adds of its own (EnemyDef.stats): on top of what `base` names, else of the
## stat's default. A character's own stats stand instead of the defaults (CharacterDef.stats).
static func with_own(base: Dictionary, own: Dictionary) -> Dictionary:
	for id: String in own:
		var def: StatDef = Content.stats.get(id)
		base[id] = float(base.get(id, def.default_value if def else 0.0)) + float(own[id])
	return base


## Fraction of physical damage blocked by armor (Dota 2 formula; negative armor amplifies).
static func armor_reduction(armor: float) -> float:
	var strength := Dials.of("armor_strength")
	return (strength * armor) / (1.0 + strength * absf(armor))
