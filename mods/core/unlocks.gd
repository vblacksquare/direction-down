extends RefCounted
## What the base game lets a player earn, and what that opens: trade-off cards, other starting kits, colours for the
## heroes and twists of a run. The characters, their usual kits and the cards of the other packs are open from the
## start, and nothing here is stronger than what is: each thing opened is another way to play.

## The pack of cards that each take something for what they give.
const PACK := "vows"

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_cards()
	_kits()
	_skins()
	_modifiers()
	_achievements()


func _cards() -> void:
	api.pack({"id": PACK, "weight": 30.0, "color": Color("#b08a6a")})
	_card("vow_weight", "white", {"armor": 10.0, "move_speed_pct": -10.0})
	_card("vow_fever", "white", {"attack_speed_pct": 30.0, "max_health": -20.0})
	_card("vow_glass", "green", {"damage_pct": 35.0, "max_health": -25.0})
	_card("vow_blood", "green", {"lifesteal": 8.0, "spell_lifesteal": 8.0, "max_health": -30.0})
	_card("vow_luck", "red", {"luck": 1.0, "damage_pct": -15.0})


## Not for enemies: what a card takes was weighed against a hero.
func _card(id: String, rarity: String, stats: Dictionary) -> void:
	api.item({"id": id, "pack": PACK, "rarity": rarity, "stats": stats, "enemy_allowed": false})


func _kits() -> void:
	# No grasp to pull them close; a harder blow and a thinner body from the first second instead.
	api.kit({"id": "spearman_hollow", "character": "spearman",
		"items": {"spear": 1, "ghost_hand": 1, "ghost_tide": 1, "ghostliness": 1, "vow_glass": 1}})
	# The weapons the ship still had in its hold.
	api.kit({"id": "cyborg_salvaged", "character": "cyborg", "items": {"pistol": 1, "arm_knives": 1}})
	# The ghost hand traded for the beam.
	api.kit({"id": "archer_cold", "character": "archer", "items": {"bow": 1, "heat_ray": 1}})


func _skins() -> void:
	api.skin({"id": "mourning", "neon": Color(0.75, 0.78, 0.82), "colors": {
		"tank": Color(0.035, 0.035, 0.04), "jeans": Color(0.03, 0.03, 0.035), "shoe": Color(0.05, 0.05, 0.055),
		"belt": Color(0.12, 0.12, 0.13), "hair": Color(0.55, 0.56, 0.58)}})
	api.skin({"id": "deep", "character": "spearman", "neon": Color(0.1, 0.85, 0.65), "colors": {
		"tank": Color(0.04, 0.12, 0.13), "jeans": Color(0.03, 0.08, 0.1), "hair": Color(0.05, 0.2, 0.2)}})
	api.skin({"id": "ash", "character": "spearman", "neon": Color(1.0, 0.45, 0.2), "colors": {
		"tank": Color(0.22, 0.2, 0.18), "jeans": Color(0.11, 0.1, 0.09), "belt": Color(0.3, 0.17, 0.08),
		"hair": Color(0.7, 0.68, 0.64)}})
	api.skin({"id": "bone", "character": "cyborg", "neon": Color(0.35, 0.65, 1.0), "colors": {
		"tank": Color(0.5, 0.47, 0.4), "jeans": Color(0.3, 0.28, 0.25), "steel": Color(0.6, 0.57, 0.5),
		"grip": Color(0.2, 0.18, 0.15)}})
	api.skin({"id": "rust", "character": "cyborg", "neon": Color(1.0, 0.55, 0.15), "colors": {
		"tank": Color(0.27, 0.11, 0.05), "jeans": Color(0.12, 0.09, 0.07), "steel": Color(0.33, 0.18, 0.1)}})
	api.skin({"id": "dusk", "character": "archer", "neon": Color(0.65, 0.4, 1.0), "colors": {
		"tank": Color(0.1, 0.06, 0.16), "jeans": Color(0.05, 0.04, 0.1), "hair": Color(0.28, 0.18, 0.42),
		"gold": Color(0.5, 0.4, 0.55)}})


func _modifiers() -> void:
	api.modifier({"id": "giants",
		"dials": {"enemy_size": 1.35, "enemy_health": 1.25, "enemy_speed": 0.85, "gold": 1.15}})
	api.modifier({"id": "swarm", "dials": {"spawn_rate": 1.7, "enemy_health": 0.65, "enemy_size": 0.85}})
	api.modifier({"id": "thin_air", "dials": {"gravity": 0.55}})
	api.modifier({"id": "haste", "dials": {"time": 1.25}})


func _achievement(id: String, fact: String, goal: float, rewards: Array, extra: Dictionary = {}) -> void:
	var d := {"id": id, "fact": fact, "goal": goal, "rewards": rewards, "order": _order}
	d.merge(extra, true)
	_order += 1
	api.achievement(d)


var _order := 0


func _achievements() -> void:
	_achievement("first_blood", "kills", 1, [])
	_achievement("first_planet", "planets", 1, [["item", "vow_weight"]])
	_achievement("two_planets", "planets_run", 2, [["modifier", "giants"]], {"per_run": true})
	_achievement("five_planets", "planets", 5, [["item", "vow_fever"]])
	_achievement("stage_four", "stage", 4, [["item", "vow_blood"]], {"per_run": true})
	_achievement("win_spearman", "win:spearman", 1, [["kit", "spearman_hollow"], ["skin", "deep"]])
	_achievement("win_cyborg", "win:cyborg", 1, [["kit", "cyborg_salvaged"], ["skin", "bone"]])
	_achievement("win_archer", "win:archer", 1, [["kit", "archer_cold"], ["skin", "dusk"]])
	_achievement("win_all", "characters_won", 3, [["modifier", "haste"]])
	_achievement("win_hard", "win_difficulty:hard", 1, [["item", "vow_glass"]])
	_achievement("win_merciless", "win_difficulty:merciless", 1, [["skin", "ash"]])
	_achievement("win_twisted", "win_modifiers", 2, [["modifier", "swarm"]], {"per_run": true})
	_achievement("win_deathless", "deathless_win", 1, [["item", "vow_luck"]])
	_achievement("win_together", "team_win", 1, [["skin", "rust"]])
	_achievement("revive", "revives", 1, [["modifier", "thin_air"]])
	_achievement("revive_many", "revives", 15, [])
	_achievement("elite_hunter", "elites", 25, [])
	_achievement("altar_bargains", "altars", 10, [])
	_achievement("greedy", "chests", 12, [], {"per_run": true})
	_achievement("collector", "items_found", 25, [])
	_achievement("dry_feet", "dry_planets", 1, [], {"needs": {"planets": ["ashen_coast"]}})
	_achievement("outpost", "camp:outpost", 1, [], {"needs": {"camps": ["outpost"]}})
	_achievement("nests", "camp:nest", 3, [], {"needs": {"camps": ["nest"]}})
	_achievement("hoarder", "items_carried", 30, [], {"per_run": true, "secret": true})
	_achievement("many_deaths", "deaths", 25, [["skin", "mourning"]], {"secret": true})
