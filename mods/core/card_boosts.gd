extends RefCounted
## Which abilities the behaviour of a card makes stronger (ItemDef.boosts), for the cards whose triggers do not tell it
## or tell it wrong. Only for the power shown at the abilities.

const BOOSTS := {
	# What sets them off is a hit or an ability, but they give neither anything.
	"loyal_drone": [], "beggars_crown": [], "brickwork": [], "sick_leave": [],
	# More damage, by what the hero has or has done.
	"vow_silence": ["damage"], "vow_arena": ["damage"], "kinetic_heart": ["damage"], "heavy_blood": ["damage"],
	"strongman": ["damage"], "watchmakers_hand": ["damage"], "trade_union": ["damage"], "cotton_candy": ["damage"],
	"black_ribbon": ["damage"],
	# Strikes of what bosses leave behind.
	"pillar_last_support": ["damage"], "salt_ring": ["damage"], "mire_hermit_window": ["damage"],
	"keeper_chain": ["damage"], "guardian_clapper": ["damage"],
	"fever_valve": ["attack"], "tea_break": ["attack"], "wound_up": ["attack"], "borrowed_minute": ["attack"],
	"return_spring": ["cooldown"], "ash_pouch": ["cooldown"], "time_loan": ["cooldown"], "mirror_nerves": ["cooldown"],
	"perpetual_motion": ["attack", "cooldown", "speed"],
	"dash_ward": ["movement"], "tripwire": ["movement"], "afterburner": ["movement"], "banana_peel": ["movement"],
	"blood_price": ["paid"], "steel_star": ["primary"], "echo_coil": ["cast", "shot"],
	# Several things at once: a part each.
	"oath_banner": {"damage": 0.5, "attack": 0.5}, "slot_machine": {"damage": 0.5, "attack": 0.5},
	"open_throttle": {"cooldown": 0.5, "attack": 0.5}, "winding_key": {"speed": 0.5, "attack": 0.5},
	"ovation": {"damage": 0.6, "attack": 0.25, "cooldown": 0.15}, "vow_ecstasy": {"damage": 0.8, "speed": 0.2},
	"crooked_die": {"damage": 0.34, "attack": 0.33, "speed": 0.33},
	"hundred_faces": {"damage": 0.34, "attack": 0.33, "speed": 0.33},
	"wheel_of_fortune": {"damage": 0.2, "attack": 0.2, "speed": 0.2},
}


## After every item of the game has been registered.
static func register() -> void:
	for id: String in BOOSTS:
		(Content.items[id] as ItemDef).boosts = BOOSTS[id]
