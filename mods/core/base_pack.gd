extends RefCounted
## The base pack: cards that only raise the standard stats. Balanced after Risk of Rain 2, per copy and
## stacking linearly: a white card is about +10-25% of one thing, a green one is worth about three whites,
## an epic one six and a legendary one eighteen (docs/balance-units.md).
## The red (legendary) ones tie one stat to another (LINKS): still only stats, but each asks for a build of its own.
## Enemies are given none of them, nor any other pack's legendary card: they carry no legendary card at all, and
## the director's weight of that rarity goes to the others.
## Cards nobody notices having, and those that are only another card's stat with a bigger number, are in the archive.

const PACK := "base"
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-1.md.
## The jump implant, the luck cards and the archived ones have none there: counted by the ruler.
const POWER := {
	"reflex_booster": 1.0, "leg_servos": 1.0, "power_cell": 1.0, "targeting_module": 1.0, "vitality_gel": 1.0,
	"armor_plate": 1.0, "heat_sink": 1.0, "tall_boots": 1.0, "combat_stimulant": 3.0, "quick_pulse": 3.0,
	"weakness_scanner": 3.0, "leech_filter": 3.0, "jump_implant": 1.3, "lucky_chip": 3.0, "clear_head": 6.0,
	"reaper_optics": 6.0, "executioner_eye": 6.0, "blood_circuit": 6.0, "fate_core": 6.0, "nanobots": 1.0,
	"insulation": 1.0, "phase_lining": 1.0, "mana_cell": 1.0, "mana_condenser": 1.0, "overload_coil": 2.0,
	"living_tissue": 3.1, "star_reactor": 4.0, "titan_heart": 7.0, "kinetic_heart": 18.1, "heavy_blood": 18.0,
	"mirror_nerves": 18.2, "hundred_faces": 18.3
}

## The cards that make one stat out of another. Their numbers are ItemDef.values; _link() applies them on the server and
## on every client, to enemies as well.
const FACES := "hundred_faces"
const BLOOD := "heavy_blood"
const NERVES := "mirror_nerves"
const KINETIC := "kinetic_heart"

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	api.pack({"id": PACK, "always": true})
	_white()
	_green()
	_epic()
	_red()
	_archive()
	# After other mods' handlers: what they make of the stats counts for the links too.
	api.on("stats.compute", _link, 100)


## `growth`: what each copy after the first adds where that is not the first copy's number (ItemDef.growth).
func _card(id: String, rarity: String, stats: Dictionary, enemy_allowed := true, archived := false,
		growth: Dictionary = {}) -> void:
	api.item({"id": id, "pack": PACK, "rarity": rarity, "stats": stats, "growth": growth, "enemy_allowed": enemy_allowed,
		"archived": archived, "power": POWER.get(id, -1.0)})


## Not for enemies: mana, luck and extra jumps do nothing for them, and flat health made for a hero of 100
## would more than double a spider.
func _white() -> void:
	_card("reflex_booster", "white", {"attack_speed_pct": 10.0})
	_card("leg_servos", "white", {"move_speed_pct": 14.0})
	_card("power_cell", "white", {"damage_pct": 10.0})
	_card("targeting_module", "white", {"crit_chance": 10.0})
	_card("vitality_gel", "white", {"max_health": 25.0}, false)
	# About +24% effective health for the first copy.
	_card("armor_plate", "white", {"armor": 4.0})
	_card("heat_sink", "white", {"cooldown_pct": -8.0}, false)
	_card("tall_boots", "white", {"jump_height": 0.6, "move_speed_pct": 7.0}, false)


func _green() -> void:
	_card("combat_stimulant", "green", {"attack_speed_pct": 22.0, "move_speed_pct": 11.0})
	# One's own clock runs faster: steps, swings and rests alike.
	_card("quick_pulse", "green", {"time_pct": 10.0}, false)
	# The bit of crit chance keeps the first copy from being a dead card.
	# The crit multiplier is not for enemies: on blows that grow with the difficulty it kills at one stroke.
	_card("weakness_scanner", "green", {"crit_chance": 15.0, "crit_mult": 1.0}, false, false, {"crit_mult": 0.1})
	# The armor is there because lifesteal has an end a second (the rule "lifesteal_cap").
	_card("leech_filter", "green", {"lifesteal": 8.0, "spell_lifesteal": 8.0, "armor": 4.0})
	_card("jump_implant", "green", {"extra_jumps": 1.0}, false)
	_card("lucky_chip", "green", {"luck": 0.45}, false)


func _epic() -> void:
	_card("clear_head", "epic", {"cooldown_pct": -20.0, "mana_cost_pct": -20.0, "mana_regen": 1.3}, false)
	# Not for enemies: with this many crits a blow of twice the strength takes a whole hero late in a run.
	_card("reaper_optics", "epic", {"crit_chance": 40.0, "lifesteal": 8.0, "spell_lifesteal": 8.0}, false)
	_card("executioner_eye", "epic", {"crit_chance": 25.0, "crit_mult": 1.4}, false, false, {"crit_mult": 0.1})
	# Lifesteal has an end a second (the rule "lifesteal_cap", a share of full health): health and armor come with it.
	_card("blood_circuit", "epic", {"lifesteal": 10.0, "spell_lifesteal": 10.0, "max_health": 25.0, "armor": 8.0})
	_card("fate_core", "epic", {"luck": 1.4}, false)


func _red() -> void:
	_linked(KINETIC, {"move_speed_pct": 40.0}, {"per": [3.8, 0.0, "%"]})
	_linked(BLOOD, {"max_health": 200.0, "size_pct": 15.0}, {"step": [10.0, 0.0], "over": [100.0, 0.0], "per": [5.0, 0.0, "%"]})
	_linked(NERVES, {"attack_speed_pct": 115.0}, {"per": [1.0, 1.0, "%"]})
	# Its damage and attack speed multiply each other, so a later copy adds half as much per card.
	_linked(FACES, {"damage_pct": 20.0}, {"per": [3.0, 1.5, "%"], "most": [40.0, 0.0]})


## Not for enemies: what one of them turns into damage can take a third of a hero with one blow.
func _linked(id: String, stats: Dictionary, values: Dictionary) -> void:
	api.item({"id": id, "pack": PACK, "rarity": "red", "stats": stats, "values": values, "enemy_allowed": false,
		"power": POWER.get(id, -1.0)})


static func _link(ctx: Dictionary) -> void:
	var items: Dictionary = ctx.items
	var stats: Dictionary = ctx.stats
	if items.has(FACES):
		var share := _per(FACES, items) * mini(_kinds(items), int((Content.items[FACES] as ItemDef).value("most", 1)))
		StatBlock.add(stats, {"damage_pct": share, "attack_speed_pct": share, "move_speed_pct": share})
	if items.has(BLOOD):
		var def: ItemDef = Content.items[BLOOD]
		var over := maxf(float(stats.max_health) - def.value("over", 1), 0.0)
		StatBlock.add(stats, {"damage_pct": floorf(over / def.value("step", 1)) * _per(BLOOD, items)})
	if items.has(KINETIC):
		StatBlock.add(stats, {"damage_pct": maxf(float(stats.move_speed_pct), 0.0) * _per(KINETIC, items)})
	if items.has(NERVES):
		var quicker := 1.0 + maxf(float(stats.attack_speed_pct), 0.0) * _per(NERVES, items) / 100.0
		stats["cooldown_pct"] = (100.0 + float(stats.cooldown_pct)) / quicker - 100.0


static func _per(id: String, items: Dictionary) -> float:
	return (Content.items[id] as ItemDef).value("per", int(items[id]))


## The different cards among the items, whatever pack they are of; what everybody has from the start is none.
static func _kinds(items: Dictionary) -> int:
	var n := 0
	for id: String in items:
		var def: ItemDef = Content.items.get(id)
		n += 1 if def and def.pack != "" and def.chest_allowed and not def.hidden else 0
	return n


## Out of the game but not deleted (ItemDef.archived): to bring one back, move its line up without the last argument.
func _archive() -> void:
	_card("nanobots", "white", {"health_regen": 1.0}, true, true)
	_card("insulation", "white", {"magic_resist": 8.0}, true, true)
	_card("phase_lining", "white", {"evasion": 5.0}, true, true)
	_card("mana_cell", "white", {"max_mana": 20.0}, false, true)
	_card("mana_condenser", "white", {"mana_regen": 0.5}, false, true)
	_card("overload_coil", "green", {"damage_pct": 20.0}, true, true)
	_card("living_tissue", "green", {"max_health": 40.0, "health_regen": 1.5}, false, true)
	_card("star_reactor", "red", {"damage_pct": 40.0}, true, true)
	_card("titan_heart", "red", {"max_health": 100.0, "health_regen": 3.0}, false, true)
