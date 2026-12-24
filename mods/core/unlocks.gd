extends RefCounted
## What the base game lets a player earn, and what that opens: other starting kits, colours for the heroes and twists
## of a run. The characters, their usual kits and every card are open from
## the start, and nothing here is stronger than what is: each thing opened is another way to play.

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_kits()
	_skins()
	_modifiers()
	_achievements()


func _kits() -> void:
	# No grasp to pull them close; a harder blow and a thinner body from the first second instead.
	api.kit({"id": "spearman_hollow", "character": "spearman",
		"items": {"spear": 1, "ghost_hand": 1, "ghost_tide": 1, "ghostliness": 1, "vow_glass": 1}})
	# The weapons the ship still had in its hold.
	api.kit({"id": "cyborg_salvaged", "character": "cyborg", "items": {"pistol": 1, "arm_knives": 1}})
	# The ghost hand traded for the beam.
	api.kit({"id": "archer_cold", "character": "archer", "items": {"bow": 1, "heat_ray": 1}})
	# The mortar traded for a second leap and a charge left wherever it leaps from: it lures and runs.
	api.kit({"id": "walker_trapper", "character": "walker", "items": {"walker_guns": 1, "walker_rail": 1, "walker_leap": 2,
		"surface_grip": 1, "hot_swap": 1, "walker_overrun": 1, "tripwire": 1}})
	# No mana gathered from the burnt; her blood and fire feed her health instead, of which she has less.
	api.kit({"id": "mage_thirst", "character": "mage", "items": {"mage_fire": 1, "mage_beam": 1, "mage_levitation": 1,
		"mage_defilement": 1, "mage_sea": 1, "vow_blood": 1}})


func _skins() -> void:
	# Every character's: the surfaces of all of them.
	var mourning := {"id": "mourning", "neon": Color(0.75, 0.78, 0.82), "colors": {
		"tank": Color(0.035, 0.035, 0.04), "jeans": Color(0.03, 0.03, 0.035), "shoe": Color(0.05, 0.05, 0.055),
		"belt": Color(0.12, 0.12, 0.13), "hair": Color(0.55, 0.56, 0.58),
		"robot_plate": Color(0.17, 0.17, 0.19), "robot_frame": Color(0.36, 0.35, 0.34)},
		"surfaces": {"robot_glow": _lamp(Color(0.92, 0.93, 0.95))}}
	mourning.surfaces.merge(_mage(
		{"tone": Color(0.015, 0.015, 0.018, 0.9), "brightness": 1.0},
		{"tone": Color(0.06, 0.06, 0.07, 0.75), "brightness": 0.55, "shine": 0.45},
		[Color(0.3, 0.31, 0.34), Color(0.62, 0.65, 0.7), Color(0.92, 0.94, 0.97)]))
	api.skin(mourning)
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
	# The machine's plates, joints and lamps. Bone that has lain in the sun; then what grows on a wall in the shade.
	api.skin({"id": "walker_bleached", "character": "walker", "colors": {
		"robot_plate": Color(0.96, 0.83, 0.61), "robot_frame": Color(0.22, 0.13, 0.1)},
		"surfaces": {"robot_glow": _lamp(Color(0.97, 0.9, 0.68))}})
	api.skin({"id": "walker_lichen", "character": "walker", "colors": {
		"robot_plate": Color(0.4, 0.43, 0.22), "robot_frame": Color(0.17, 0.13, 0.09)},
		"surfaces": {"robot_glow": _lamp(Color(0.78, 0.88, 0.48))}})
	# The mage's cloak, metal and the light of her runes. A pale shroud over black iron; then black cloth over silver
	# that burns cold.
	api.skin({"id": "mage_shroud", "character": "mage", "surfaces": _mage(
		{"tone": Color(0.83, 0.77, 0.66, 0.78), "brightness": 1.25},
		{"tone": Color(0.08, 0.07, 0.07, 0.65), "brightness": 0.5, "shine": 0.7},
		[Color(0.45, 0.43, 0.38), Color(0.86, 0.84, 0.72), Color(1.0, 0.98, 0.9)])})
	api.skin({"id": "mage_coldfire", "character": "mage", "surfaces": _mage(
		{"tone": Color(0.02, 0.02, 0.03, 0.85), "brightness": 1.0},
		{"tone": Color(0.45, 0.52, 0.64, 0.5), "brightness": 0.85, "shine": 1.2, "occlusion": 0.8, "relief": 0.9, "glow": 7.0},
		[Color(0.02, 0.2, 0.8), Color(0.1, 0.45, 1.0), Color(0.65, 0.88, 1.0)])})


## A glowing surface of a flat colour (the lamps of the six-legged machine).
static func _lamp(color: Color) -> Dictionary:
	return {"albedo": color, "emission": color}


## The mage's two textured surfaces (CharacterDef.surfaces, toon_textured.gdshader): what is given for her cloak and her
## metal, and the colours of her runes and of the fire in her hem, from the faintest to the hottest.
static func _mage(cloth: Dictionary, steel: Dictionary, glow: Array) -> Dictionary:
	var runes := {"glow_low": glow[0], "glow_mid": glow[1], "glow_high": glow[2]}
	return {"mage_cloth": cloth.merged(runes), "mage_steel": steel.merged(runes)}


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
	_achievement("first_planet", "planets", 1, [])
	_achievement("two_planets", "planets_run", 2, [["modifier", "giants"]], {"per_run": true})
	_achievement("five_planets", "planets", 5, [])
	_achievement("stage_four", "stage", 4, [], {"per_run": true})
	_achievement("win_spearman", "win:spearman", 1, [["kit", "spearman_hollow"], ["skin", "deep"]])
	_achievement("win_walker", "win:walker", 1, [["kit", "walker_trapper"], ["skin", "walker_bleached"]],
		{"needs": {"characters": ["walker"]}})
	# What only the one that climbs can do, counted in walker.gd.
	_achievement("walker_heights", "core:walker_high_kills", 75, [["skin", "walker_lichen"]],
		{"needs": {"characters": ["walker"]}})
	_achievement("walker_line", "core:walker_rail_line", 1, [], {"needs": {"characters": ["walker"]}})
	_achievement("win_mage", "win:mage", 1, [["kit", "mage_thirst"], ["skin", "mage_shroud"]],
		{"needs": {"characters": ["mage"]}})
	# What only she can do, counted in mage.gd.
	_achievement("mage_pyre", "core:mage_pyre", 1, [["skin", "mage_coldfire"]], {"needs": {"characters": ["mage"]}})
	_achievement("mage_harvest", "core:mage_hoard", 40, [], {"per_run": true, "needs": {"characters": ["mage"]}})
	_achievement("win_cyborg", "win:cyborg", 1, [["kit", "cyborg_salvaged"], ["skin", "bone"]],
		{"needs": {"characters": ["cyborg"]}})
	_achievement("win_archer", "win:archer", 1, [["kit", "archer_cold"], ["skin", "dusk"]],
		{"needs": {"characters": ["archer"]}})
	_achievement("win_all", "characters_won", 3, [["modifier", "haste"]])
	_achievement("win_hard", "win_difficulty:hard", 1, [])
	_achievement("win_merciless", "win_difficulty:merciless", 1, [["skin", "ash"]])
	_achievement("win_twisted", "win_modifiers", 2, [["modifier", "swarm"]], {"per_run": true})
	_achievement("win_deathless", "deathless_win", 1, [])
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
