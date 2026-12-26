extends RefCounted
## What each player is made of, for Claude: hero, levels, abilities, cards, the numbers that matter, and which enemies have
## got through to them so far.

const Report := preload("report.gd")
const STATS: Array[String] = ["max_health", "health_regen", "armor", "magic_resist", "evasion", "damage_pct", "attack_speed_pct",
	"cooldown_pct", "crit_chance", "lifesteal", "spell_lifesteal", "move_speed", "move_speed_pct", "extra_jumps"]
const MOST_CARDS := 40


static func of(world: World, report: Report) -> Dictionary:
	var out := []
	for p: Player in world.players.values():
		var stats := {}
		for id in STATS:
			if p.stats.has(id) and not is_zero_approx(p.stats[id]):
				stats[id] = snappedf(p.stats[id], 0.1)
		var hero := Content.character(p.character)
		out.append({"id": p.peer_id, "name": Report.short(p.player_name), "hero": tr_or(hero.name_key if hero else "", p.character),
			"level": p.hero_level, "alive": p.alive, "gold": int(p.gold), "flies": float(p.stats.get("flight", 0.0)) > 0.0,
			"stats": stats, "abilities": _abilities(p), "cards": _cards(p),
			"damage_taken_by_kind": report.taken_by(p.peer_id)})
	return {"players": out}


static func _abilities(p: Player) -> Array:
	var out := []
	for id: String in p.items:
		var item: ItemDef = Content.items.get(id)
		if item != null and item.ability != "":
			out.append({"name": tr_or(item.name_key, id), "level": int(p.items[id]), "does": tr_or(item.short_key, "")})
	return out


## The rarest first.
static func _cards(p: Player) -> Array:
	var out := []
	for id: String in p.items:
		var item: ItemDef = Content.items.get(id)
		if item != null and item.ability == "" and not item.hidden:
			out.append({"name": tr_or(item.name_key, id), "count": int(p.items[id]), "rarity": item.rarity, "does": tr_or(item.short_key, "")})
	var order: Array = ["red", "epic", "green"]
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x := order.find(a.rarity) if a.rarity in order else order.size()
		var y := order.find(b.rarity) if b.rarity in order else order.size()
		return x < y if x != y else a.count > b.count)
	return out.slice(0, MOST_CARDS)


static func tr_or(key: String, fallback: String) -> String:
	return fallback if key == "" else str(TranslationServer.translate(key))
