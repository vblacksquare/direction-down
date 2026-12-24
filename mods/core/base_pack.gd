extends RefCounted
## The base pack: cards that only raise the standard stats. Balanced after Risk of Rain 2, per copy and
## stacking linearly: a white card is about +10-25% of one thing, a green one is worth about two whites,
## a red one about four or something no white card gives. Weights of the rarities are the usual ones.
## Cards nobody notices having, and those that are only another card's stat with a bigger number, are in the archive.

const PACK := "base"

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	api.pack({"id": PACK, "always": true})
	_white()
	_green()
	_red()
	_archive()


func _card(id: String, rarity: String, stats: Dictionary, enemy_allowed := true, archived := false) -> void:
	api.item({"id": id, "pack": PACK, "rarity": rarity, "stats": stats, "enemy_allowed": enemy_allowed,
		"archived": archived})


## Not for enemies: mana, luck and extra jumps do nothing for them, and flat health made for a hero of 100
## would more than double a spider.
func _white() -> void:
	_card("reflex_booster", "white", {"attack_speed_pct": 15.0})
	_card("leg_servos", "white", {"move_speed_pct": 14.0})
	_card("power_cell", "white", {"damage_pct": 10.0})
	_card("targeting_module", "white", {"crit_chance": 10.0})
	_card("vitality_gel", "white", {"max_health": 25.0}, false)
	# About +24% effective health for the first copy.
	_card("armor_plate", "white", {"armor": 4.0})


func _green() -> void:
	_card("combat_stimulant", "green", {"attack_speed_pct": 20.0, "move_speed_pct": 10.0})
	# One's own clock runs faster: steps, swings and rests alike.
	_card("quick_pulse", "green", {"time_pct": 10.0}, false)
	# The bit of crit chance keeps the first copy from being a dead card.
	_card("weakness_scanner", "green", {"crit_chance": 5.0, "crit_mult": 0.3})
	_card("leech_filter", "green", {"lifesteal": 4.0, "spell_lifesteal": 4.0})
	_card("jump_implant", "green", {"extra_jumps": 1.0}, false)
	_card("lucky_chip", "green", {"luck": 0.3}, false)


func _red() -> void:
	_card("executioner_eye", "red", {"crit_chance": 10.0, "crit_mult": 1.0})
	_card("blood_circuit", "red", {"lifesteal": 10.0, "spell_lifesteal": 10.0})
	_card("fate_core", "red", {"luck": 1.0}, false)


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
