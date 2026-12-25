extends RefCounted
## The pack of inborn abilities: what a character starts a run with. Movement skills are given to everyone, weapons
## to the characters that name them (CharacterDef.items). Enemies never have them, and a chest gives only further copies,
## to whoever has the first (ItemDef.duplicates): each is a level, and a level only makes numbers better. Attacks and
## movement come as white ones, passives and heavy abilities as green ones, the special as a red one.
## A growing number is [at level 1, each further level, unit, where it stops]; the ability and its card share it.

const PACK := "innate"
const RARITY := "innate"
const COLOR := Color(0.45, 0.7, 1.0)

## The spearman's ghostliness: percentage points of physical resistance an enemy loses per stack, the most stacks,
## and how long they last, seconds.
const GHOSTLY_RESIST := 10.0
const GHOSTLY_STACKS := 3
const GHOSTLY_TIME := 20.0
const GHOSTLY_RESIST_LEVELS := [GHOSTLY_RESIST, 2.0, "%", 20.0]
const GHOSTLY_TIME_LEVELS := [GHOSTLY_TIME, 2.0, "UNIT_SECONDS", 40.0]
## The share of his mana below which ghost_tide turns into a penalty.
const TIDE_NEUTRAL := 0.3

## Ghost lightning runs on from what it hit: to how many enemies, how far each jump may be (metres), what part of the
## damage they take, and what part of the strength its effects still have on the last of them.
const CHAIN_JUMPS := 3
const CHAIN_REACH := 8.0
const CHAIN_DAMAGE := 0.5
const CHAIN_EFFECT := 0.5
const CHAIN_REACH_LEVELS := [CHAIN_REACH, 1.0, "UNIT_METRES", 16.0]

## The ghost grasp: a giant ghost hand falls where the caster chose and takes everyone within GRASP_RADIUS of the place
## (metres) into its fist, for GRASP_TIME seconds.
const GRASP_RADIUS := 14.0
const GRASP_TIME := 5.0
const GRASP_RADIUS_LEVELS := [GRASP_RADIUS, 1.5, "UNIT_METRES", 26.0]
const GRASP_TIME_LEVELS := [GRASP_TIME, 0.5, "UNIT_SECONDS", 8.0]

## Copies of a movement skill one player can have: it changes how fast and how far he goes, which has to have an end.
const MOST_MOVEMENT := 11

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


## `dash_distance`: how far the strafe carries, metres, by its level.
func register(dash_distance: Array) -> void:
	api.pack({"id": PACK, "always": true, "weight": 100.0, "color": COLOR})
	_skill({"id": "skill_sprint", "stats": {"sprint": 1.0}, "growth": {"sprint": 0.0, "sprint_pct": 5.0},
		"values": {"speed": [(PlayerMotor.SPRINT_MULT - 1.0) * 100.0, 0.0, "%"],
		"delay": [PlayerMotor.AUTO_RUN_DELAY, 0.0, "UNIT_SECONDS"]}})
	_skill({"id": "skill_jump", "stats": {"jump_height": PlayerMotor.DEFAULT_JUMP_HEIGHT}, "growth": {"jump_height": 0.3}})
	_skill({"id": "skill_slide", "stats": {"slide": 1.0}, "growth": {"slide": 0.0, "slide_duration_pct": 15.0}, "values": {
		"min_speed": [PlayerMotor.SLIDE_MIN_SPEED, 0.0, "UNIT_METRES_PER_SECOND"],
		"max_speed": [PlayerMotor.SLIDE_MAX_SPEED, 0.0, "UNIT_METRES_PER_SECOND"]}})
	_skill({"id": "skill_dash", "ability": "dash", "values": {"distance": dash_distance}})
	_weapon("spear", "spear_throw", PACK, {}, "white")
	_weapon("ghost_hand", "hand_bolt", PACK, {"jumps": CHAIN_JUMPS, "reach": CHAIN_REACH_LEVELS,
		"share": [CHAIN_DAMAGE * 100.0, 0.0, "%"], "effect": [CHAIN_EFFECT * 100.0, 0.0, "%"]}, "white")
	_weapon("ghost_grasp", "ghost_grasp", PACK, {"radius": GRASP_RADIUS_LEVELS,
		"time": GRASP_TIME_LEVELS, "stacks": GHOSTLY_STACKS}, "red")
	_passive({"id": "ghost_tide", "mana_neutral": TIDE_NEUTRAL, "hit_effects": {"ghostly": 1},
		"mana_stats": {"move_speed_pct": 25.0, "attack_speed_pct": 25.0, "crit_chance": 30.0},
		"growth": {"move_speed_pct": 4.0, "attack_speed_pct": 5.0, "crit_chance": 6.0},
		"values": {"neutral": [TIDE_NEUTRAL * 100.0, 0.0, "%"]}})
	_passive({"id": "ghostliness", "values": {"resist": GHOSTLY_RESIST_LEVELS, "stacks": GHOSTLY_STACKS,
		"time": GHOSTLY_TIME_LEVELS}})
	# No character that can be picked starts with these, so the player is not told about them.
	_weapon("shotgun", "shotgun_blast", "")
	_weapon("bow", "bow_shot", "")
	_weapon("heat_ray", "heat_beam", "")
	_weapon("pistol", "pistol_shot", "")
	_weapon("arm_knives", "knife_combo", "")


func _skill(d: Dictionary) -> void:
	d.merge({"pack": PACK, "rarity": RARITY, "hidden": true, "innate": true, "duplicates": "white", "max_copies": MOST_MOVEMENT})
	api.item(d)


## Works by itself, for the characters that name it.
func _passive(d: Dictionary) -> void:
	d.merge({"pack": PACK, "rarity": RARITY, "hidden": true, "duplicates": "green"})
	api.item(d)


## `duplicates`: the rarity its further copies are drawn by, "" for a weapon that does not grow.
func _weapon(id: String, ability: String, pack := PACK, values := {}, duplicates := "") -> void:
	api.item({"id": id, "ability": ability, "pack": pack, "rarity": RARITY, "hidden": true, "values": values,
		"duplicates": duplicates})
