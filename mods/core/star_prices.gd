extends RefCounted
## What a variation of an inborn ability (dead_star.gd) takes in return for what it gives: stats of its owner's, the same at
## every level (ItemDef.price), told in its text by themselves. Those are not here that give something up already, and say
## so: tide_blood is paid for with health, lev_ground cannot rise, grip_heavy is slow, field_mire and field_close hold shots
## worse or nearer, the defilement of every def_* is weaker, debt_eye heals no more. Nor are the abilities that are another weapon, not a better one.

const OF := {
	# The tide.
	"tide_ebb": {"armor": -10.0},
	"tide_storm": {"cooldown_pct": 10.0},
	"tide_still": {"move_speed_pct": -14.0},
	"tide_undertow": {"armor": -10.0},
	# Ghostliness.
	"ghost_doom": {"attack_speed_pct": -10.0},
	"ghost_leak": {"damage_pct": -10.0},
	"ghost_weight": {"cooldown_pct": 10.0},
	"ghost_plague": {"attack_speed_pct": -10.0},
	"ghost_army": {"max_health": -25.0},
	# Running.
	"sprint_rush": {"armor": -4.0},
	"sprint_fire": {"max_mana": -20.0},
	"sprint_ghost": {"max_health": -25.0},
	"sprint_ram": {"attack_speed_pct": -10.0},
	"sprint_battery": {"cooldown_pct": 10.0},
	# Jumping.
	"jump_double": {"max_health": -25.0},
	"jump_slam": {"move_speed_pct": -14.0},
	"jump_glide": {"armor": -4.0},
	"jump_rocket": {"max_health": -25.0},
	"jump_ghost": {"damage_pct": -10.0},
	# Sliding.
	"slide_ice": {"attack_speed_pct": -10.0},
	"slide_blades": {"max_mana": -20.0},
	"slide_shield": {"damage_pct": -10.0},
	"slide_reload": {"mana_cost_pct": 25.0},
	"slide_magnet": {"armor": -10.0},
	# Levitation.
	"lev_comet": {"cooldown_pct": 10.0},
	"lev_storm": {"move_speed_pct": -14.0},
	"lev_wings": {"mana_cost_pct": 25.0},
	"lev_anchor": {"move_speed_pct": -15.0},
	# The hoard.
	"hoard_life": {"damage_pct": -10.0},
	"hoard_spend": {"mana_cost_pct": 25.0},
	"hoard_shard": {"attack_speed_pct": -10.0},
	"hoard_servants": {"max_mana": -20.0},
	"hoard_gold": {"max_health": -25.0},
	# The field.
	"field_return": {"move_speed_pct": -14.0},
	"field_tithe": {"damage_pct": -10.0},
	"field_limit": {"cooldown_pct": 10.0},
	# The grip.
	"grip_ambush": {"max_health": -25.0},
	"grip_web": {"cooldown_pct": 10.0},
	"grip_sprinter": {"armor": -12.0},
	"grip_magnet": {"attack_speed_pct": -12.0},
	# The hot swap.
	"swap_double": {"mana_cost_pct": 25.0},
	"swap_cooling": {"damage_pct": -10.0},
	"swap_shield": {"attack_speed_pct": -10.0},
	"swap_rain": {"move_speed_pct": -14.0},
	"swap_inverse": {"cooldown_pct": 12.0},
	# Toll's sword that finds its way itself: the blows are those he was born with.
	"blade_leap": {"armor": -10.0},
	# His ghost run.
	"run_reap": {"armor": -10.0},
	"run_bell": {"attack_speed_pct": -10.0},
	"run_shroud": {"max_health": -25.0},
	"run_ambush": {"max_mana": -20.0},
	"run_rest": {"damage_pct": -10.0},
	# The debt.
	"debt_pledge": {"move_speed_pct": -14.0},
	"debt_respite": {"max_health": -25.0},
	"debt_collector": {"attack_speed_pct": -10.0},
	"debt_anger": {"armor": -4.0},
	"debt_usury": {"max_health": -25.0},
	"debt_install": {"armor": -4.0},
	"debt_ash": {"move_speed_pct": -14.0},
	# The levy.
	"levy_chalice": {"damage_pct": -10.0},
	"levy_toll": {"attack_speed_pct": -10.0},
	# The one ultimate that is nothing but strength.
	"overrun_overload": {"max_health": -25.0},
}


static func of(id: String) -> Dictionary:
	return {"price": OF[id]} if OF.has(id) else {}
