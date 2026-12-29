extends RefCounted
## The pack of inborn abilities: what a character starts a run with. Movement skills are given to everyone, weapons
## to the characters that name them (CharacterDef.items). No chest or enemy gives them: the pack has no weight and
## its cards are hidden, so they are kept apart from the items a player finds. A further copy is a level, chosen as the
## hero gains one (ItemDef.levels, Experience), and a level only makes numbers better.
## A growing number is [at level 1, each further copy, unit, where it stops]; the ability and its card share it.
## A copy is half a level (docs/rebalance/levels.md).

const PACK := "innate"
const RARITY := "innate"
const COLOR := Color(0.45, 0.7, 1.0)

## What each is worth at its first level (ItemDef.power), from the value tables of docs/rebalance/heroes.md and
## docs/balance-units.md. The spear's 16.2 is the throw itself and the mana it brings back (11.5 + 4.7).
const POWER := {
	"skill_sprint": 3.6, "skill_jump": 1.3, "skill_slide": 1.3, "skill_dash": 9.0,
	"spear": 16.2, "ghost_hand": 4.4, "ghost_grasp": 11.9, "ghost_tide": 2.1, "ghostliness": 3.0,
	# Those of the characters that can't be picked are in no table: a minute of damage to one enemy with every hit
	# landing, by their numbers, over 150.
	"shotgun": 39.5, "bow": 26.1, "heat_ray": 26.7, "pistol": 24.0, "arm_knives": 26.7
}

## The spearman's ghostliness: percentage points of physical resistance an enemy loses per stack, the most stacks,
## and how long they last, seconds.
const GHOSTLY_RESIST := 10.0
const GHOSTLY_STACKS := 3
## The most stacks its levels get to: what the effects hold.
const GHOSTLY_MOST := 5
const GHOSTLY_TIME := 20.0
const GHOSTLY_RESIST_LEVELS := [GHOSTLY_RESIST, 1.5, "%", 19.0]
const GHOSTLY_STACKS_LEVELS := [GHOSTLY_STACKS, 0.5, "#", GHOSTLY_MOST]
## Percentage points of magic resistance and percent of speed a stack takes besides: nothing until raised.
const GHOSTLY_MAGIC_LEVELS := [0.0, 1.5, "%", 12.0]
const GHOSTLY_SLOW_LEVELS := [0.0, 2.0, "%", 16.0]
## No level raises it: it outlasts a fight as it is.
const GHOSTLY_TIME_LEVELS := [GHOSTLY_TIME, 0.0, "UNIT_SECONDS"]
## The share of his mana below which ghost_tide turns into a penalty.
const TIDE_NEUTRAL := 0.3
const TIDE_NEUTRAL_LEVELS := [TIDE_NEUTRAL * 100.0, -7.5, "%", 0.0]

## Ghost lightning runs on from what it hit: to how many enemies, how far each jump may be (metres), what part of the
## damage they take, and what part of the strength its effects still have on the last of them.
const CHAIN_JUMPS := 3
const CHAIN_JUMPS_LEVELS := [CHAIN_JUMPS, 1.0, "#", 9.0]
const CHAIN_REACH := 8.0
const CHAIN_DAMAGE := 0.5
const CHAIN_EFFECT := 0.5
## No level raises it: a longer leap would be worth next to nothing (docs/rebalance/heroes.md).
const CHAIN_REACH_LEVELS := [CHAIN_REACH, 0.0, "UNIT_METRES"]

## The ghost grasp: a giant ghost hand falls where the caster chose and takes everyone within GRASP_RADIUS of the place
## (metres) into its fist, for GRASP_TIME seconds.
const GRASP_RADIUS := 14.0
const GRASP_TIME := 5.0
const GRASP_RADIUS_LEVELS := [GRASP_RADIUS, 2.5, "UNIT_METRES", 24.0]
const GRASP_TIME_LEVELS := [GRASP_TIME, 0.3, "UNIT_SECONDS", 8.0]
## The mana a use of the grasp and of the strafe costs, in every working of them.
const GRASP_MANA_LEVELS := [20.0, -4.0, "", 4.0]
const DASH_MANA_LEVELS := [10.0, -1.0, "", 4.0]
## What every strafe can get besides its own: a cheaper use, a barrier and a faster run after it, seconds each.
const DASH_UPGRADES := {"mana_cost": DASH_MANA_LEVELS, "dash_shield": [0.0, 5.0], "dash_speed": [0.0, 17.5, "%", 175.0]}
const DASH_SHIELD_TIME := 3.0
const DASH_SPEED_TIME := 2.0
## The run speed a stack of the effect "dash_haste" adds, percent: one copy of "dash_speed".
const DASH_HASTE_STEP := 17.5

## A movement skill stops by its numbers, each at its own end (ItemDef.ends and the ends of `values`): it changes how
## fast and how far one goes, so what goes on for ever is what does not.
const SPRINT_ENDS := {"sprint_pct": 100.0}
## The jump's height ends this far over what the first copy gives, metres.
const JUMP_END := 4.8
const JUMP_GROWTH := {"jump_height": 0.6, "extra_jumps": 0.5, "air_speed_pct": 17.5}
const JUMP_ENDS := {"extra_jumps": 2.0, "air_speed_pct": 105.0}
const SLIDE_SPEED_STEP := 0.75
const SLIDE_SPEED_END := 16.5
## The slide's length ends this far over what the first copy gives, percent.
const SLIDE_LENGTH_END := 350.0
## What running gets besides speed, and a slide besides length: armor while it lasts, mana a second on the run.
const RUN_VALUES := {"armor_run": [0.0, 3.0], "mana_run": [0.0, 0.4, "UNIT_PER_SECOND"]}
const SLIDE_VALUES := {"armor_slide": [0.0, 5.0]}

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


## The ends of the jump's numbers for one whose first copy lifts it `height` metres.
static func jump_ends(height: float) -> Dictionary:
	return JUMP_ENDS.merged({"jump_height": height + JUMP_END})


## `dash_distance`: how far the strafe carries, metres, by its level. `chain_damage`: of the hand's lightning.
func register(dash_distance: Array, chain_damage: Array) -> void:
	api.pack({"id": PACK, "weight": 0.0, "color": COLOR})
	_skill({"id": "skill_sprint", "stats": {"sprint": 1.0}, "growth": {"sprint": 0.0, "sprint_pct": 5.0},
		"ends": SPRINT_ENDS, "values": {"speed": [(PlayerMotor.SPRINT_MULT - 1.0) * 100.0, 0.0, "%"],
		"delay": [PlayerMotor.AUTO_RUN_DELAY, 0.0, "UNIT_SECONDS"]}.merged(RUN_VALUES)})
	_skill({"id": "skill_jump", "stats": {"jump_height": PlayerMotor.DEFAULT_JUMP_HEIGHT}, "growth": JUMP_GROWTH,
		"ends": jump_ends(PlayerMotor.DEFAULT_JUMP_HEIGHT), "whole": ["extra_jumps"]})
	_skill({"id": "skill_slide", "stats": {"slide": 1.0, "slide_speed": PlayerMotor.SLIDE_MIN_SPEED},
		"growth": {"slide": 0.0, "slide_duration_pct": 35.0, "slide_speed": SLIDE_SPEED_STEP},
		"ends": {"slide_speed": SLIDE_SPEED_END, "slide_duration_pct": SLIDE_LENGTH_END}, "values": {
		"min_speed": [PlayerMotor.SLIDE_MIN_SPEED, SLIDE_SPEED_STEP, "UNIT_METRES_PER_SECOND", SLIDE_SPEED_END]}.merged(SLIDE_VALUES)})
	_skill({"id": "skill_dash", "ability": "dash", "values": {"distance": dash_distance}})
	_weapon("spear", "spear_throw", PACK, {}, true)
	_weapon("ghost_hand", "hand_bolt", PACK, {"jumps": CHAIN_JUMPS_LEVELS, "reach": CHAIN_REACH_LEVELS,
		"chain_damage": chain_damage, "effect": [CHAIN_EFFECT * 100.0, 0.0, "%"]}, true)
	_weapon("ghost_grasp", "ghost_grasp", PACK, {"radius": GRASP_RADIUS_LEVELS, "time": GRASP_TIME_LEVELS}, true)
	_passive({"id": "ghost_tide", "mana_neutral": TIDE_NEUTRAL, "hit_effects": {"ghostly": 1},
		"mana_stats": {"move_speed_pct": 25.0, "attack_speed_pct": 25.0, "crit_chance": 30.0},
		"growth": {"move_speed_pct": 10.0, "attack_speed_pct": 7.5, "crit_chance": 7.5, "max_mana": 10.0},
		"values": {"mana_neutral": TIDE_NEUTRAL_LEVELS}})
	_passive({"id": "ghostliness", "values": {"resist": GHOSTLY_RESIST_LEVELS, "stacks": GHOSTLY_STACKS_LEVELS,
		"time": GHOSTLY_TIME_LEVELS, "magic": GHOSTLY_MAGIC_LEVELS, "slow": GHOSTLY_SLOW_LEVELS}})
	# No character that can be picked starts with these, so the player is not told about them.
	_weapon("shotgun", "shotgun_blast", "")
	_weapon("bow", "bow_shot", "")
	_weapon("heat_ray", "heat_beam", "")
	_weapon("pistol", "pistol_shot", "")
	_weapon("arm_knives", "knife_combo", "")


func _skill(d: Dictionary) -> void:
	d.merge({"pack": PACK, "rarity": RARITY, "hidden": true, "innate": true, "levels": true, "power": POWER[d.id]})
	api.item(d)


## Works by itself, for the characters that name it.
func _passive(d: Dictionary) -> void:
	d.merge({"pack": PACK, "rarity": RARITY, "hidden": true, "levels": true, "power": POWER[d.id]})
	api.item(d)


func _weapon(id: String, ability: String, pack := PACK, values := {}, levels := false) -> void:
	api.item({"id": id, "ability": ability, "pack": pack, "rarity": RARITY, "hidden": true, "values": values,
		"levels": levels, "power": POWER[id]})


## In the `predict` of a strafe: the faster run its level brings (the effect "dash_haste"), or a client would learn of it
## a trip later and be set right after every strafe. id: the strafe's own ability.
static func predict_dash_haste(motor: Dictionary, id: String, level: int) -> void:
	var def: AbilityDef = Content.abilities[id]
	var stacks := roundi(def.at("dash_speed", Abilities.predicted_level(id, "dash_speed", level), 0.0) / DASH_HASTE_STEP)
	if stacks <= 0:
		return
	# As the server sums it (Player._sync_motor_effects): what is on him stays, a strafe only fills its own stacks up.
	var move := stacks * DASH_HASTE_STEP
	var time := DASH_SPEED_TIME
	var held: Dictionary = Abilities.predicting.effects if Abilities.predicting else {}
	for effect: EffectDef in Content.effects.values():
		var e := Effects.index_of(effect.id)
		if not held.has(e):
			continue
		if effect.id == "dash_haste":
			move += maxi(int(held[e][1]) - stacks, 0) * DASH_HASTE_STEP
		elif effect.move_speed_pct != 0.0:
			move += effect.move_speed_pct * int(held[e][1])
			time = minf(time, held[e][0])
	motor["slow_mult"] = clampf(1.0 + move / 100.0, 0.1, 3.0)
	motor["slow_time"] = time
