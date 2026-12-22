extends RefCounted
## The pack of inborn abilities: what a character starts a run with. Movement skills are given to everyone, weapons
## to the characters that name them (CharacterDef.items). No chest or enemy gives them: the pack has no weight and
## its cards are hidden, so they are kept apart from the items a player finds.

const PACK := "innate"
const RARITY := "innate"
const COLOR := Color(0.45, 0.7, 1.0)

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


## `dash_distance`: how far the strafe carries, metres.
func register(dash_distance: float) -> void:
	api.pack({"id": PACK, "weight": 0.0, "color": COLOR})
	_skill({"id": "skill_sprint", "stats": {"sprint": 1.0},
		"values": {"speed": [(PlayerMotor.SPRINT_MULT - 1.0) * 100.0, 0.0, "%"]}})
	_skill({"id": "skill_jump", "stats": {"jump_height": PlayerMotor.DEFAULT_JUMP_HEIGHT}})
	_skill({"id": "skill_slide", "stats": {"slide": 1.0}, "values": {
		"min_speed": [PlayerMotor.SLIDE_MIN_SPEED, 0.0, "UNIT_METRES_PER_SECOND"],
		"max_speed": [PlayerMotor.SLIDE_MAX_SPEED, 0.0, "UNIT_METRES_PER_SECOND"]}})
	_skill({"id": "skill_dash", "ability": "dash", "values": {"distance": [dash_distance, 0.0, "UNIT_METRES"]}})
	_weapon("spear", "spear_throw")
	_weapon("ghost_hand", "hand_bolt")
	_weapon("shotgun", "shotgun_blast")
	_weapon("bow", "bow_shot")
	_weapon("heat_ray", "heat_beam")
	# No character starts with these two yet, so the player is not told about them.
	_weapon("pistol", "pistol_shot", "")
	_weapon("arm_knives", "knife_combo", "")


func _skill(d: Dictionary) -> void:
	d.merge({"pack": PACK, "rarity": RARITY, "hidden": true, "innate": true})
	api.item(d)


func _weapon(id: String, ability: String, pack := PACK) -> void:
	api.item({"id": id, "ability": ability, "pack": pack, "rarity": RARITY, "hidden": true})
