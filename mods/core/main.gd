extends ModBase
## Base game content. Registered exactly like a user mod: it is also the reference example.

const KNIFE_KILL_MANA := 5.0

# Weapons. Placeholders until balancing.
const PISTOL_DAMAGE := 12.0
const PISTOL_RANGE := 120.0
const PISTOL_COOLDOWN := 0.2
const KNIFE_DAMAGE := 30.0
const KNIFE_REACH := 2.6
const KNIFE_ANGLE := 60.0
const KNIFE_COOLDOWN := 0.45
## The spear is only ever thrown. It goes through what it kills and sticks in the first body that lives, or in
## the ground; until it is back in the hand the spearman has nothing to strike with (ThrownWeapons).
const SPEAR_DAMAGE := 60.0
## How hard it shoves what it hits, m/s (EnemyWorld.knock).
const SPEAR_KNOCK := 8.0
## How far away the test bot throws it; it flies farther.
const SPEAR_REACH := 25.0
## Only shown: a throw at a few metres, there and back. The real time depends on how far it flew.
const SPEAR_COOLDOWN := 1.0
## Each enemy it hits gives back this much mana: the spear feeds the ghost arm.
const SPEAR_HIT_MANA := 6.0
const BOLT_DAMAGE := 25.0
const BOLT_RANGE := 80.0
const BOLT_MANA := 8.0
const BOLT_COOLDOWN := 0.5

const DASH_SPEED := 30.0
const DASH_TIME := 0.18
const DASH_WINDUP := 0.12  # the push off the right leg before the hero takes off
const ARC_RANGE := 10.0

## Where the first planet's pieces live, relative to this mod.
const LEVEL_DIR := "level/planet1"
const BossContent := preload("boss.gd")
const EliteContent := preload("elites.gd")
## Kept: its hook handlers live only as long as it does.
var _elite_content: EliteContent


func _mod_init() -> void:
	_register_sounds()
	_register_music()
	_register_stats()
	_register_rarities()
	_register_effects()
	_register_abilities()
	_register_items()
	_register_characters()
	_register_map_objects()
	_register_projectiles()
	_register_enemies()
	BossContent.new(api).register()
	_elite_content = EliteContent.new(api)
	_elite_content.register()
	_register_level()
	# Character passive: knife kills restore a bit of mana.
	api.on("enemy.killed", _on_enemy_killed)
	api.on("damage.after", _on_hit)


## The music, composed by tools/music/compose.py (which has the same tempos and lengths). The run's
## layers come in one by one as more goes on (Music.intensity).
func _register_music() -> void:
	var m := func(id: String, track: String, file: String, bpm: float, beats: int, intensity := 0.0) -> void:
		api.music({"id": id, "track": track, "file": "sounds/music/%s.ogg" % file, "bpm": bpm, "beats": beats,
			"intensity": intensity, "volume_db": -6.0})
	m.call("music_menu", "menu", "menu", 96.0, 48)
	m.call("music_layer_atmo", "run", "run_atmo", 120.0, 64)
	m.call("music_layer_rhythm", "run", "run_rhythm", 120.0, 64, 0.12)
	m.call("music_layer_synth", "run", "run_synth", 120.0, 64, 0.4)
	m.call("music_layer_perc", "run", "run_perc", 120.0, 64, 0.65)
	m.call("music_boss", "boss", "boss", 150.0, 64)


## Every sound of the base game, made by tools/sounds/make_sounds.py: id, folder (or folder/name when the files
## are named otherwise), how many variants (0: one file that loops), volume_db. The volumes put each sound
## at its place in the mix, from what tools/sounds/measure.py hears in the files (docs/sounds.md, Mix).
## Ids the game plays by itself are listed in docs/modding.md; the rest are named by the content below.
func _register_sounds() -> void:
	var s := func(id: String, folder: String, variants: int, volume_db: float, extra: Dictionary = {}) -> void:
		var path := "sounds/" + (folder if folder.contains("/") else folder + "/" + id)
		var files: Array = [path + "_loop.wav"] if variants == 0 else []
		for i in variants:
			files.append("%s_%02d.wav" % [path, i + 1])
		var d := {"id": id, "files": files, "volume_db": volume_db, "loop": variants == 0}
		d.merge(extra)
		api.sound(d)
	# Weapons and abilities (AbilityDef.sound).
	s.call("pistol_shot", "weapons", 5, -4.0, {"max_voices": 5})
	s.call("knife_swing", "weapons", 4, -7.5)
	s.call("spear_swing", "weapons", 4, -10.0)
	s.call("spear_hit", "weapons", 4, -3.0, {"max_voices": 3, "min_interval": 0.05, "priority": 1, "max_distance": 70.0})
	s.call("bolt_cast", "weapons", 4, -9.5)
	s.call("dash", "weapons", 3, -8.0)
	s.call("ability_denied", "weapons", 1, -8.0, {"pitch_random": 0.0, "min_interval": 0.25})
	s.call("slide", "weapons", 0, -13.0)
	# Played by the game: the local player's hits and what happens to the players. The notes in hit_crit, kill
	# and the pickups are in the music's key, so their pitch stays put.
	s.call("hit", "hits", 6, -2.5, {"max_voices": 3, "min_interval": 0.05, "pitch_random": 0.1})
	s.call("hit_crit", "hits", 4, -2.5, {"max_voices": 3, "min_interval": 0.05, "pitch_random": 0.0})
	s.call("kill", "hits", 2, -8.5, {"max_voices": 2, "min_interval": 0.07, "pitch_random": 0.0, "priority": 1})
	s.call("hurt", "hits", 4, -0.5, {"max_voices": 2, "min_interval": 0.15, "priority": 1})
	s.call("low_health", "hits", 0, -3.5, {"pitch_random": 0.0})
	s.call("player_died", "hits", 1, 0.0, {"priority": 1})
	s.call("player_revived", "hits", 1, -5.5, {"pitch_random": 0.0, "priority": 1})
	s.call("barrier_gain", "hits", 1, -9.5)
	s.call("barrier_hit", "hits", 3, -5.0, {"max_voices": 2, "min_interval": 0.08})
	s.call("barrier_break", "hits", 1, -6.0, {"priority": 1})
	# Status effects (EffectDef.sound) and item procs. Hordes: few voices each.
	s.call("chain_arc", "effects", 4, -8.0, {"max_voices": 2, "min_interval": 0.08})
	s.call("burn", "effects", 2, -13.0, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("poison", "effects", 2, -15.0, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("bleed", "effects", 2, -13.5, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("slow", "effects", 1, -11.5, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("freeze", "effects", 2, -12.0, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("stun", "effects", 1, -11.0, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("armor_break", "effects", 2, -9.5, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	# The local player's movement.
	s.call("step", "movement", 8, -17.0, {"pitch_random": 0.1, "min_interval": 0.1})
	s.call("jump", "movement", 3, -15.5, {"min_interval": 0.15})
	s.call("jump_double", "movement", 2, -12.0)
	s.call("land", "movement", 4, -10.5, {"min_interval": 0.2})
	# Enemies (EnemyDef.attack_sound, death_sound, ProjectileDef.hit_sound). Hordes: few voices each.
	s.call("spider_attack", "enemies", 4, -4.5, {"max_voices": 3, "min_interval": 0.08, "max_distance": 25.0})
	s.call("spider_death", "enemies", 5, -6.0, {"max_voices": 4, "min_interval": 0.05})
	s.call("golem_throw", "enemies", 3, -4.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 50.0})
	s.call("boulder_impact", "enemies", 4, -3.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 50.0})
	s.call("golem_death", "enemies", 3, -3.0, {"max_voices": 3, "max_distance": 60.0})
	s.call("wisp_shot", "enemies", 4, -8.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 50.0})
	s.call("fireball_impact", "enemies", 4, -5.0, {"max_voices": 3, "min_interval": 0.08})
	s.call("wisp_death", "enemies", 3, -4.0, {"max_voices": 3, "max_distance": 60.0})
	# World, items, HUD.
	s.call("chest_open", "world", 3, -4.0)
	s.call("barrel_break", "world", 3, -2.5, {"min_interval": 0.08})
	s.call("crate_break", "world", 3, -6.0, {"min_interval": 0.08})
	s.call("item_drop", "world", 2, -8.0, {"min_interval": 0.1})
	s.call("gold", "world", 4, -14.0, {"pitch_random": 0.0, "max_voices": 3, "min_interval": 0.12})
	s.call("pickup_white", "world", 1, -6.0, {"pitch_random": 0.0, "priority": 1})
	s.call("pickup_green", "world", 1, -6.0, {"pitch_random": 0.0, "priority": 1})
	s.call("pickup_red", "world", 1, -4.5, {"pitch_random": 0.0, "priority": 1})
	s.call("pickup_yellow", "world", 1, -2.5, {"pitch_random": 0.0, "priority": 1})
	s.call("hud_message", "world/chest_denied", 1, -4.5, {"pitch_random": 0.0, "min_interval": 0.3, "priority": 1})
	s.call("ally_died", "hud", 1, -2.0, {"pitch_random": 0.0, "priority": 1})
	s.call("toast", "hud", 1, -10.0, {"pitch_random": 0.0, "min_interval": 0.2})
	s.call("countdown_tick", "hud", 1, -1.5, {"pitch_random": 0.0, "priority": 1})
	s.call("pause", "hud", 1, -3.5, {"pitch_random": 0.0, "priority": 1})
	s.call("run_won", "hud", 1, -0.5, {"pitch_random": 0.0, "priority": 1})
	s.call("run_lost", "hud", 1, -1.0, {"pitch_random": 0.0, "priority": 1})
	# Menus: every button and slider (Sfx).
	s.call("ui_hover", "ui", 1, -12.5, {"pitch_random": 0.0, "min_interval": 0.05, "priority": 1})
	s.call("ui_click", "ui", 2, -6.5, {"pitch_random": 0.02, "priority": 1})
	s.call("ui_back", "ui", 1, -7.5, {"pitch_random": 0.0, "priority": 1})
	s.call("ui_slider", "ui", 1, -11.0, {"pitch_random": 0.0, "min_interval": 0.06, "priority": 1})
	s.call("ui_error", "ui", 1, -6.5, {"pitch_random": 0.0, "priority": 1})
	# Ambience (loops): the planet everywhere, a hum near each glowing crystal.
	s.call("amb_planet", "ambience", 0, -19.0, {"pitch_random": 0.0, "volume_random_db": 0.0})
	s.call("amb_pillar", "ambience", 0, -19.0, {"max_distance": 10.0, "pitch_random": 0.03})


## The pieces of the first planet: the ones built by tools/blender/level_blocks.py (level/planet1/blocks.json),
## or, when there are none, the built-in procedural ones, so the game always has a level to run on. A planet
## needs water, a structure and a megastructure: when blocks.json has none of a kind, the built-in one fills in.
func _register_level() -> void:
	api.level_scatter(LEVEL_DIR + "/scatter")
	api.level_vista(LEVEL_DIR + "/vista")
	api.level_textures(LEVEL_DIR + "/textures")
	if api.level_blocks(LEVEL_DIR) == 0:
		api.log("no pieces in %s, using the built-in ones" % LEVEL_DIR)
		for def in LevelBuiltinPieces.all():
			Content.register_level_piece(def)
		return
	var has := {"water": false, "structure": false, "mega": false}
	for def in Content.level_piece_list():
		has.water = has.water or def.has_water() or def.has_tag(LevelPieceDef.TAG_WATER)
		has.mega = has.mega or def.is_mega()
		has.structure = has.structure or (def.is_structure() and not def.is_mega())
	for def in LevelBuiltinPieces.all():
		var kind := ""
		if def.has_water():
			kind = "water"
		elif def.is_mega():
			kind = "mega"
		elif def.has_tag(LevelPieceDef.TAG_STRUCTURE):
			kind = "structure"
		if kind != "" and not has[kind]:
			Content.register_level_piece(def)


## The order here is the order of the character sheet.
func _register_stats() -> void:
	api.stat({"id": "max_health", "default": 100.0, "min": 1.0})
	api.stat({"id": "health_regen", "default": 1.0, "unit": "UNIT_PER_SECOND"})
	api.stat({"id": "max_mana", "default": 50.0, "min": 0.0})
	api.stat({"id": "mana_regen", "default": 1.0, "unit": "UNIT_PER_SECOND"})
	api.stat({"id": "armor", "default": 0.0})
	api.stat({"id": "magic_resist", "default": 0.0, "max": 90.0, "percent": true})
	# Defensive caps are placeholders until balancing (spec section 18).
	api.stat({"id": "evasion", "default": 0.0, "min": 0.0, "max": 75.0, "percent": true})
	api.stat({"id": "damage_pct", "default": 0.0, "min": -90.0, "percent": true})
	api.stat({"id": "attack_speed_pct", "default": 0.0, "min": -90.0, "percent": true})
	# No cap: above 100% the attack crits twice.
	api.stat({"id": "crit_chance", "default": 0.0, "min": 0.0, "percent": true})
	api.stat({"id": "crit_mult", "default": 2.0, "min": 1.0})
	# Healing from attack damage / from all other damage (abilities, item effects, damage over time).
	api.stat({"id": "lifesteal", "default": 0.0, "min": 0.0, "percent": true})
	api.stat({"id": "spell_lifesteal", "default": 0.0, "min": 0.0, "percent": true})
	api.stat({"id": "move_speed", "default": 5.0, "min": 0.0, "unit": "UNIT_METRES_PER_SECOND"})
	api.stat({"id": "move_speed_pct", "default": 0.0, "min": -90.0, "percent": true})
	# Movement the game gives every character through hidden items (_register_items): without them a body
	# can only walk. > 0 unlocks sprinting.
	api.stat({"id": "sprint", "default": 0.0, "min": 0.0, "flag": true})
	# > 0: landing with crouch held turns into a slide (PlayerMotor).
	api.stat({"id": "slide", "default": 0.0, "min": 0.0, "flag": true})
	# Makes a slide take this much longer to lose its speed.
	api.stat({"id": "slide_duration_pct", "default": 0.0, "min": -90.0, "percent": true})
	# > 0: invulnerable while sliding (PlayerMotor, which also spaces such slides out).
	api.stat({"id": "slide_invulnerable", "default": 0.0, "min": 0.0, "flag": true})
	# Metres the feet rise. 0 takes jumping away (a difficulty modifier can do that).
	api.stat({"id": "jump_height", "default": 0.0, "min": 0.0, "unit": "UNIT_METRES"})
	api.stat({"id": "extra_jumps", "default": 0.0, "min": 0.0})
	api.stat({"id": "control_resist", "default": 0.0, "min": 0.0, "max": 100.0, "percent": true})


## Strengths are per stack and are placeholders until balancing.
func _register_effects() -> void:
	api.effect({"id": "burn", "sound": "burn", "color": Color(1.0, 0.42, 0.05), "priority": 50, "duration": 3.0,
		"max_stacks": 5, "damage_per_second": 4.0, "damage_type": "magical", "flames": true})
	api.effect({"id": "poison", "sound": "poison", "color": Color(0.75, 0.15, 0.9), "priority": 40, "duration": 5.0,
		"max_stacks": 10, "damage_per_second": 2.0, "damage_type": "magical"})
	api.effect({"id": "bleed", "sound": "bleed", "color": Color(0.8, 0.02, 0.1), "priority": 30, "duration": 4.0,
		"max_stacks": 5, "damage_per_second": 3.0, "damage_type": "pure"})
	api.effect({"id": "slow", "sound": "slow", "color": Color(0.15, 0.3, 1.0), "priority": 20, "duration": 2.0,
		"max_stacks": 3, "control": true, "move_speed_pct": -20.0, "attack_speed_pct": -15.0})
	api.effect({"id": "freeze", "sound": "freeze", "color": Color(0.5, 0.95, 1.0), "priority": 70, "duration": 1.5,
		"control": true, "stuns": true})
	api.effect({"id": "stun", "sound": "stun", "color": Color(1.0, 0.95, 0.3), "priority": 60, "duration": 1.0,
		"control": true, "stuns": true})
	api.effect({"id": "armor_break", "sound": "armor_break", "color": Color(0.55, 0.55, 0.65), "priority": 10, "duration": 4.0,
		"max_stacks": 5, "armor": -4.0})


func _register_abilities() -> void:
	# Weapons: abilities like any other, given by the characters' starting items.
	api.ability({"id": "spear_throw", "attack": true, "swing": true, "thrown": true, "hold": true, "bind": "mouse_left",
		"cooldown": SPEAR_COOLDOWN, "reach": SPEAR_REACH, "color": Color(0.95, 0.75, 0.3),
		"use": _use_spear, "play": _play_spear, "preview": "throw", "sound": "spear_swing"})
	api.ability({"id": "hand_bolt", "armed": true, "hold": true, "bind": "mouse_right", "mana_cost": BOLT_MANA,
		"cooldown": BOLT_COOLDOWN, "reach": BOLT_RANGE, "color": Color(0.2, 0.95, 1.0),
		"use": _use_bolt, "play": _play_bolt, "preview": "cast", "sound": "bolt_cast"})
	api.ability({"id": "pistol_shot", "attack": true, "hold": true, "bind": "mouse_left",
		"cooldown": PISTOL_COOLDOWN, "reach": PISTOL_RANGE, "color": Color(0.2, 0.95, 1.0),
		"use": _use_pistol, "play": _play_pistol, "preview": "", "sound": "pistol_shot"})
	api.ability({"id": "knife_combo", "attack": true, "swing": true, "hold": true, "bind": "mouse_right",
		"cooldown": KNIFE_COOLDOWN, "reach": KNIFE_REACH, "color": Color(0.2, 0.95, 1.0),
		"use": _use_knives, "play": _play_knives, "predict": _predict_knives, "sound": "knife_swing"})
	# The strafe: every character has it (skill_dash), each dash_accelerator adds a charge.
	api.ability({"id": "dash", "mana_cost": 10.0, "cooldown": 3.0, "charges_per_extra_copy": 1, "bind": "Q",
		"movement": true, "color": Color(0.2, 0.95, 1.0), "predict": _predict_dash, "sound": "dash"})


func _register_rarities() -> void:
	api.rarity({"id": "white", "color": Color(0.92, 0.92, 0.95), "weight": 80.0, "pickup_sound": "pickup_white"})
	api.rarity({"id": "green", "color": Color(0.35, 1.0, 0.45), "weight": 18.0, "pickup_sound": "pickup_green"})
	api.rarity({"id": "red", "color": Color(1.0, 0.3, 0.35), "weight": 2.0, "pickup_sound": "pickup_red"})
	api.rarity({"id": "yellow", "color": Color(1.0, 0.85, 0.25), "weight": 0.0, "pickup_sound": "pickup_yellow"})


## Stat bonuses describe themselves; texts only explain behaviour, with {name} for each of `values`.
func _register_items() -> void:
	# Movement skills: the game gives one of each to every character and never shows them as items.
	var skill := {"rarity": "white", "hidden": true, "innate": true}
	api.item(_with(skill, {"id": "skill_sprint", "stats": {"sprint": 1.0}}))
	api.item(_with(skill, {"id": "skill_jump", "stats": {"jump_height": PlayerMotor.DEFAULT_JUMP_HEIGHT}}))
	api.item(_with(skill, {"id": "skill_slide", "stats": {"slide": 1.0}}))
	api.item(_with(skill, {"id": "skill_dash", "ability": "dash"}))
	# The characters' own weapons: they start with them, chests and enemies never get them.
	var weapon := {"rarity": "white", "chest_allowed": false, "enemy_allowed": false}
	api.item(_with(weapon, {"id": "spear", "ability": "spear_throw"}))
	api.item(_with(weapon, {"id": "ghost_hand", "ability": "hand_bolt"}))
	api.item(_with(weapon, {"id": "pistol", "ability": "pistol_shot"}))
	api.item(_with(weapon, {"id": "arm_knives", "ability": "knife_combo"}))
	api.item({"id": "leg_servos", "rarity": "white", "mounts": ["greave", "thigh"], "stats": {"move_speed_pct": 15.0}})
	# Enemies never jump by pressing a key, so an extra jump would do nothing for them.
	api.item({"id": "jump_implant", "rarity": "white", "mounts": ["ankle", "heel"], "enemy_allowed": false, "stats": {"extra_jumps": 1.0}})
	api.item({"id": "armor_plate", "rarity": "white", "mounts": ["cuirass", "chest"], "stats": {"armor": 10.0}})
	api.item({"id": "nanobots", "rarity": "white", "mounts": ["back_of_head", "nape"], "stats": {"health_regen": 1.0}})
	api.item({"id": "targeting_module", "rarity": "white", "mounts": ["temple.R", "temple.L"], "stats": {"crit_chance": 10.0}})
	# Active abilities are for players only: enemies don't have the AI to use them yet. Every character
	# already has the dash (skill_dash): each accelerator is one more copy of it, so one more charge.
	api.item({"id": "dash_accelerator", "rarity": "green", "mounts": ["shoulder_blade", "lower_back"], "ability": "dash", "enemy_allowed": false,
		"values": {"charges": [1.0, 1.0]}})
	# Enemies don't slide. "rest" is only for the description: the pause PlayerMotor keeps between slides.
	api.item({"id": "sliding_kneepads", "rarity": "green", "mounts": ["knee_pad", "knee"], "enemy_allowed": false,
		"stats": {"slide_invulnerable": 1.0, "slide_duration_pct": 30.0},
		"values": {"rest": [PlayerMotor.SLIDE_REST, 0.0, "UNIT_SECONDS"]}})
	api.item({"id": "incendiary_rounds", "rarity": "green", "mounts": ["blade_flat", "blade_back"],
		"particles": ["blade_edge"], "particle_color": Color(1.0, 0.42, 0.05),
		"values": {"chance": [10.0, 10.0, "%"], "power": [100.0, 10.0, "%"]}})
	api.item({"id": "chain_discharger", "rarity": "red", "mounts": ["socket", "shaft_upper"],
		"particles": ["shaft"], "particle_color": Color(0.35, 0.8, 1.0),
		"values": {"chance": [15.0, 0.0, "%"], "targets": [3.0, 2.0], "damage": [10.0, 0.0]}})
	api.item({"id": "blood_circuit", "rarity": "red", "mounts": ["wrist.L", "forearm.L"], "stats": {"lifesteal": 10.0, "spell_lifesteal": 10.0}})


## The first one is the default.
func _register_characters() -> void:
	api.character({"id": "spearman", "items": {"spear": 1, "ghost_hand": 1}})
	api.character({"id": "cyborg", "color": Color(0.6, 0.5, 1.0), "items": {"pistol": 1, "arm_knives": 1}})


## Chests, barrels and crates. Prices and currency are those at difficulty 1.
func _register_map_objects() -> void:
	api.map_object_group({"id": "chest", "count": 36})
	var chest := {"group": "chest", "placement": "mixed", "high_share": 0.35, "model": "models/chest.glb",
		"mark": "chest", "sound": "chest_open"}
	api.map_object(_with(chest, {"id": "chest_small", "roll_tier": "small", "weight": 70.0, "cost": 25.0,
		"rarity": "white", "rarities": {"white": 80.0, "green": 18.0, "red": 2.0}}))
	api.map_object(_with(chest, {"id": "chest_large", "roll_tier": "large", "weight": 22.0, "cost": 50.0,
		"rarity": "green", "scale": 1.25, "rarities": {"green": 80.0, "red": 20.0}}))
	api.map_object(_with(chest, {"id": "chest_rare", "roll_tier": "rare", "weight": 8.0, "cost": 100.0,
		"rarity": "red", "scale": 1.25, "rarities": {"red": 100.0}}))
	api.map_object({"id": "barrel", "count": 30, "gold": 6.0, "breakable": true, "hit_radius": 0.55,
		"remove_on_use": true, "model": "models/barrel.glb", "color": Color(0.3, 0.17, 0.12), "sound": "barrel_break"})
	api.map_object({"id": "crate", "count": 24, "gold": 9.0, "remove_on_use": true, "model": "models/crate.glb",
		"color": Color(0.17, 0.2, 0.19), "sound": "crate_break"})


func _with(base: Dictionary, extra: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(extra, true)
	return d


## The thrown spear and the enemies' shots. Strengths are placeholders until balancing.
func _register_projectiles() -> void:
	api.projectile({"id": "spear", "speed": 38.0, "gravity": 10.0, "radius": 0.3, "life": 3.0, "stick_time": 0.45,
		"return_speed": 45.0, "damage_type": "physical", "color": Color(0.95, 0.75, 0.3), "hit_sound": "spear_hit"})
	# Thrown rock: lobbed, bursts where it lands and hurts everyone close by.
	api.projectile({"id": "boulder", "speed": 17.0, "gravity": 14.0, "radius": 0.45, "life": 4.0,
		"damage_type": "physical", "splash_radius": 2.2, "color": Color(0.55, 0.45, 0.35), "hit_sound": "boulder_impact"})
	# A ball of the wisp's own fire: straight, single target, sets it alight.
	api.projectile({"id": "fireball", "speed": 18.0, "radius": 0.25, "life": 2.5,
		"damage_type": "magical", "effect": "burn", "effect_stacks": 1, "color": Color(1.0, 0.45, 0.08), "hit_sound": "fireball_impact"})


## Fauna of the worlds. Each model's animation times its attack (the bite, the throw, the spit), see
## tools/blender/ANIMATION.md.
func _register_enemies() -> void:
	# Melee pack hunter. Climbs: walks up walls of any height, so a platform is no refuge from it, and
	# scrambles over the pack (and up golems) when the way is jammed, so a horde piles up on its prey.
	api.enemy({
		"id": "spider",
		"health": 40.0,
		"speed": 4.0,
		"damage": 6.0,
		"attack_range": 1.5,
		"attack_cooldown": 0.9,
		"radius": 0.55,
		"height": 0.7,
		"cost": 6.0,
		"gold": 5.0,
		"color": Color(1.0, 0.45, 0.06),
		"model": "models/spider.glb",
		"climbs": true,
		"attack_sound": "spider_attack",
		"death_sound": "spider_death",
	})
	# Flying, ranged: hovers out of reach and spits balls of its own fire.
	api.enemy({
		"id": "wisp",
		"health": 45.0,
		"speed": 5.0,
		"damage": 7.0,
		"attack_range": 24.0,
		"preferred_range": 14.0,
		"attack_cooldown": 1.8,
		"projectile": "fireball",
		"spread": 2.0,
		"fly_height": 3.5,
		"radius": 0.45,
		"height": 1.0,
		"cost": 14.0,
		"gold": 10.0,
		"min_difficulty": 1.5,
		"weight": 0.6,
		"color": Color(1.0, 0.5, 0.1),
		"model": "models/wisp.glb",
		"attack_sound": "wisp_shot",
		"death_sound": "wisp_death",
	})
	# Heavy, ranged: slow and tough, keeps its distance and throws boulders that burst on landing.
	api.enemy({
		"id": "golem",
		"health": 220.0,
		"speed": 2.2,
		"damage": 16.0,
		"attack_range": 20.0,
		"preferred_range": 13.0,
		"attack_cooldown": 3.2,
		"projectile": "boulder",
		"spread": 3.0,
		"radius": 1.1,
		"height": 2.4,
		"cost": 24.0,
		"gold": 18.0,
		"min_difficulty": 2.0,
		"weight": 0.35,
		"control_resist": 50.0,
		"color": Color(0.95, 0.6, 0.2),
		"model": "models/golem.glb",
		"attack_sound": "golem_throw",
		"death_sound": "golem_death",
	})


func _on_enemy_killed(ctx: Dictionary) -> void:
	if not ctx.tags.get("knife", false):
		return
	var attacker: Dictionary = ctx.attacker
	if attacker.kind == "player":
		var world: World = ctx.world
		world.restore_mana(attacker, KNIFE_KILL_MANA)


# --- Weapons -----------------------------------------------------------------
# use: server only (damage). play: clients only (animation, effects), see AbilityDef.play.

## The spear leaves the hand a moment after the click, aimed where the player looks then. A dash or a stun in
## between does not stop it.
func _use_spear(world: World, caster: Dictionary, _stacks: int) -> void:
	world.after(ThrowLayer.RELEASE, func() -> void:
		if not world.ref_alive(caster):
			return
		world.thrown.launch(world.players[caster.id], "spear_throw", "spear", func(body: Dictionary, dir: Vector3) -> Dictionary:
			var hit := Combat.deal(world, caster, body, SPEAR_DAMAGE, "physical", 1.0, {"spear": true, "source": "spear"})
			if body.kind == "enemy" and not hit.is_empty() and not hit.evaded:
				world.restore_mana(caster, SPEAR_HIT_MANA)
				if not hit.killed:
					world.enemies.knock(body.id, dir * SPEAR_KNOCK)
			return hit))


func _use_knives(world: World, caster: Dictionary, _stacks: int) -> void:
	_when_blade_lands(world, caster, KNIFE_COOLDOWN, func(p: Player, _step: int) -> void:
		for body in world.melee_bodies(p, KNIFE_REACH, KNIFE_ANGLE):
			Combat.deal(world, caster, body, KNIFE_DAMAGE, "physical", 1.0,
				{"melee": true, "knife": true, "source": "arm_knives"}))


## Runs blow(player, combo step) at the moment the blade is seen to land, unless the player has died or been
## stunned by then, or has dashed or slid out of the blow (his animation lets go of it too).
func _when_blade_lands(world: World, caster: Dictionary, period: float, blow: Callable) -> void:
	var p: Player = world.players.get(caster.id)
	if p == null:
		return
	var step := int(p.motor["combo"])
	world.after(SwingLayer.hit_delay(step, period, p.attack_speed()), func() -> void:
		# Looked up again, not captured: the player may have left and its node be freed by then.
		var now: Player = world.players.get(caster.id)
		if now == null or not now.alive or float(now.motor["stun_time"]) > 0.0 or PlayerMotor.carried(now.motor):
			return
		blow.call(now, step))


## Weapons are attacks (proc 1): they crit and trigger on-hit items, unlike ability damage.
func _use_pistol(world: World, caster: Dictionary, _stacks: int) -> void:
	world.counters.shots += 1
	var aim := world.ref_aim(caster)
	var hit := world.shot_ray(caster, aim.origin, aim.dir, PISTOL_RANGE)
	world.objects.strike_ray(world.players.get(caster.id), aim.origin, hit.position)
	world.push_event(["shot", caster.id, aim.origin, hit.position])
	if hit.body.kind != "none":
		Combat.deal(world, caster, hit.body, PISTOL_DAMAGE, "physical", 1.0,
			{"source": "pistol"})


## Ghost lightning: it leaves the hand at the cast's release, aimed where the player looks at that moment.
func _use_bolt(world: World, caster: Dictionary, _stacks: int) -> void:
	world.after(CastLayer.RELEASE, func() -> void:
		if not world.ref_alive(caster):
			return
		world.counters.shots += 1
		var aim := world.ref_aim(caster)
		var hit := world.shot_ray(caster, aim.origin, aim.dir, BOLT_RANGE)
		world.objects.strike_ray(world.players.get(caster.id), aim.origin, hit.position)
		world.push_event(["bolt", caster.id, aim.origin, hit.position])
		if hit.body.kind != "none":
			Combat.deal(world, caster, hit.body, BOLT_DAMAGE, "magical", 1.0,
				{"source": "ghost_hand"}))


func _play_spear(p: Player) -> void:
	p.play_throw()
	if p.is_local:  # the others draw the server's "throw"
		var release := p.create_tween()
		release.tween_interval(ThrowLayer.RELEASE)
		release.tween_callback(func() -> void:
			if p.alive:
				p.world.fx_throw(p, "spear"))


func _play_knives(p: Player) -> void:
	p.play_swing(KNIFE_COOLDOWN, KNIFE_REACH, KNIFE_ANGLE, "hit")


func _play_pistol(p: Player) -> void:
	if p.is_local:  # the others draw the server's "shot"
		p.world.fx_shot(p, PISTOL_RANGE)


func _play_bolt(p: Player) -> void:
	p.play_cast()
	if p.is_local:  # the others draw the server's "bolt"
		# A tween of the player's own, not a timer: it goes with the player when the world is left.
		var release := p.create_tween()
		release.tween_interval(CastLayer.RELEASE)
		release.tween_callback(func() -> void:
			if p.alive:
				p.world.fx_bolt(p, BOLT_RANGE))


func _predict_dash(motor: Dictionary, frame: Array, _stats: Dictionary, _stacks: int) -> void:
	PlayerMotor.burst(motor, PlayerMotor.move_direction(frame), DASH_SPEED, DASH_TIME, true, DASH_WINDUP)


func _predict_knives(motor: Dictionary, _frame: Array, _stats: Dictionary, _stacks: int) -> void:
	PlayerMotor.next_blow(motor, 3)



## On-hit items. Only real attacks (proc > 0) trigger them.
func _on_hit(ctx: Dictionary) -> void:
	if ctx.proc <= 0.0:
		return
	var world: World = ctx.world
	var attacker: Dictionary = ctx.attacker
	var target: Dictionary = ctx.target

	var rounds := world.ref_stacks(attacker, "incendiary_rounds")
	if rounds > 0 and not ctx.killed:
		var def: ItemDef = Content.items["incendiary_rounds"]
		if world.rng.randf() < def.value("chance", rounds) / 100.0 * ctx.proc:
			Effects.apply(world, attacker, target, "burn", -1.0, def.value("power", rounds) / 100.0, 1, "incendiary_rounds")

	var coils := world.ref_stacks(attacker, "chain_discharger")
	if coils > 0:
		var def: ItemDef = Content.items["chain_discharger"]
		if world.rng.randf() < def.value("chance", coils) / 100.0 * ctx.proc:
			_discharge(world, attacker, target, int(def.value("targets", coils)), def.value("damage", coils))


## Lightning from the body that was hit to the attacker's opponents nearest to it.
func _discharge(world: World, attacker: Dictionary, target: Dictionary, count: int, damage: float) -> void:
	var from := world.ref_pos(target)
	var victims: Array[Dictionary] = []
	if attacker.kind == "player":
		var exclude: Array = [target.id] if target.kind == "enemy" else []
		for i in world.enemies.nearest(from, ARC_RANGE, count, exclude):
			victims.append({"kind": "enemy", "id": i})
		for body in FriendlyFire.around(world, attacker, from, ARC_RANGE):
			if victims.size() < count and not (target.kind == "player" and target.id == body.id):
				victims.append(body)
	else:
		var near := world.alive_player_targets()
		near.sort_custom(func(a: Array, b: Array) -> bool:
			return from.distance_squared_to(a[1]) < from.distance_squared_to(b[1]))
		for t: Array in near:
			if victims.size() >= count:
				break
			var player := {"kind": "player", "id": t[0]}
			if not (target.kind == "player" and target.id == t[0]) and from.distance_to(world.ref_pos(player)) <= ARC_RANGE:
				victims.append(player)
	if victims.is_empty():
		return
	var ends: Array = victims.map(func(v: Dictionary) -> Vector3: return world.ref_pos(v))
	world.counters.arcs += 1
	world.push_event(["arcs", from, ends])
	for v in victims:
		Combat.deal(world, attacker, v, damage, "magical", 0.0, {"source": "chain_discharger"})
