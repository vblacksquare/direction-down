extends ModBase
## Base game content. Registered exactly like a user mod: it is also the reference example.

## The spearman gathers speed: seconds from a standstill to the walk, and as many from the walk to the run.
const NAVIJ_SPEED_UP := 0.3
const KNIFE_KILL_MANA := 5.0

# Weapons. Placeholders until balancing.
const PISTOL_DAMAGE := 12.0
const PISTOL_RANGE := 120.0
const PISTOL_COOLDOWN := 0.2
const KNIFE_DAMAGE := 30.0
const KNIFE_REACH := 2.6
const KNIFE_ANGLE := 60.0
const KNIFE_COOLDOWN := 0.45
## Each enemy the spear hits gives back this much mana: it feeds the ghost arm.
const SPEAR_HIT_MANA := 6.0
const SPEAR_HIT_MANA_LEVELS := [SPEAR_HIT_MANA, 0.625]
## Holding the throw back for this many times its ordinary wind-up charges it fully: it flies this many times as fast,
## and ghost lightning strikes the first body it hits.
const SPEAR_THROW_TIME := 0.4
const SPEAR_CHARGE := 3.0
const SPEAR_CHARGE_SPEED := 2.0
const SPEAR_DAMAGE := 60.0
const SPEAR_RELOAD := 3.0
const BOLT_DAMAGE := 40.0
## What grows with a level: [at level 1, each further copy, unit, where it stops]. The hand's lightning and that of a
## charged spear begin the same and grow apart.
const BOLT_LEVELS := [BOLT_DAMAGE, 3.0]
const CHARGED_LEVELS := [BOLT_DAMAGE, 5.0]
const CHAIN_LEVELS := [BOLT_DAMAGE * InnatePack.CHAIN_DAMAGE, 4.0]
## The spear's chain jumps too seldom for a level of it to be worth anything: no level raises it.
const SPEAR_CHAIN_LEVELS := [BOLT_DAMAGE * InnatePack.CHAIN_DAMAGE, 0.0]
const BOLT_RANGE := 80.0
const BOLT_MANA := 8.0
const BOLT_MANA_LEVELS := [BOLT_MANA, -0.4, "", 4.8]
## Metres beside an enemy at which the bolt still catches it.
const BOLT_WIDE := 0.4
const BOLT_COOLDOWN := 0.5
const GRASP_MANA := 20.0
const GRASP_COOLDOWN := 20.0
## How far from the caster the hand can be called, metres.
const GRASP_REACH := 40.0
## Whom the hand takes: up to this far above and below the place, metres.
const GRASP_REACH_Y := 9.0
## Of this many of them everybody sees the liquid that drags them in.
const GRASP_SHOWN := 16
## The enemies in its fist are packed this close round its middle, metres: a spear through it meets nearly all.
const GRASP_PACK := 0.75

## How the blows that are not a weapon's own feel (Impact): the lightning running on, and the knives' last one.
const CHAIN_IMPACT := {"push": 0.0, "lift": 0.0, "force": "normal", "stop": 0.0}
const KNIFE_FINISHER := {"push": 6.0, "lift": 3.5, "force": "heavy"}

## A hit has to deal more than this to leave a stack of ghostliness.
const GHOSTLY_MIN_DAMAGE := 1.0

const DASH_SPEED := 30.0
const DASH_TIME := 0.18
const DASH_COOLDOWN := 3.0
const DASH_LEVELS := [DASH_SPEED * DASH_TIME, 1.5, "UNIT_METRES", 11.4]
const DASH_WINDUP := 0.12  # the push off the right leg before the hero takes off

## Where the first planet's pieces live, relative to this mod.
const LEVEL_DIR := "level/planet1"
const BossContent := preload("boss.gd")
const MoodContent := preload("moods.gd")
const EliteContent := preload("elites.gd")
const ArmyContent := preload("army.gd")
const CampContent := preload("camps.gd")
const CoastFauna := preload("coast_fauna.gd")
const Creatures := preload("creatures.gd")
const CreatureRange := preload("creature_range.gd")
const BasePack := preload("base_pack.gd")
const HarvestPack := preload("harvest_pack.gd")
const BrinkPack := preload("brink_pack.gd")
const ArsenalPack := preload("arsenal_pack.gd")
const RequiemPack := preload("requiem_pack.gd")
const BastionPack := preload("bastion_pack.gd")
const RelicsPack := preload("relics_pack.gd")
const VowsPack := preload("vows_pack.gd")
const ChanceryPack := preload("chancery_pack.gd")
const SideshowPack := preload("sideshow_pack.gd")
const ClockworkPack := preload("clockwork_pack.gd")
const CardBoosts := preload("card_boosts.gd")
const PropLooks := preload("prop_looks.gd")
const Worn := preload("worn.gd")
const Seekers := preload("seekers.gd")
const CardLooks := preload("card_looks.gd")
const InnatePack := preload("innate_pack.gd")
const Hex := preload("hex.gd")
const Toll := preload("toll.gd")
const Ruda := preload("ruda.gd")
const DeadStar := preload("dead_star.gd")
const Weather := preload("weather.gd")
const TreeDress := preload("tree_dress.gd")
const TreeGround := preload("tree_ground.gd")
const Ambience := preload("ambience.gd")
const Life := preload("life.gd")
const Altars := preload("altars.gd")
const Trade := preload("trade.gd")
const GroundMarkKinds := preload("ground_marks.gd")
const RunOptionsContent := preload("run_options.gd")
const Warband := preload("warband/warband.gd")
const Threats := preload("threats.gd")
const AshenCoast := preload("planet_ashen_coast.gd")
const AshenCoastLook := preload("ashen_coast_look.gd")
const NativeCity := preload("planet_native_city.gd")
const Hollow := preload("planet_hollow.gd")
const SaltWaste := preload("planet_salt_waste.gd")
const FrozenReach := preload("planet_frozen_reach.gd")
const StormRoost := preload("planet_storm_roost.gd")
const GreatRoots := preload("planet_great_roots.gd")
const WarmMire := preload("planet_warm_mire.gd")
const BarrenFields := preload("planet_barren_fields.gd")
const Threshold := preload("planet_threshold.gd")
const VoidAltar := preload("void_altar.gd")
const PlanetFirst := preload("planet_first.gd")
const PlanetMoods := preload("planet_moods.gd")
const Hints := preload("hints.gd")
const KeeperContent := preload("keeper.gd")
const GuardianContent := preload("guardian.gd")
const UnlockContent := preload("unlocks.gd")
const JournalContent := preload("journal.gd")
const PingKinds := preload("pings.gd")
const Phrases := preload("phrases.gd")
const Endings := preload("endings.gd")
## Kept: its hook handlers live only as long as it does.
var _elite_content: EliteContent
var _keeper_content: KeeperContent
var _guardian_content: GuardianContent
var _run_options_content: RunOptionsContent
var _warband: Warband
var _army_content: ArmyContent
var _camp_content: CampContent
var _coast_fauna: CoastFauna
var _creatures: Creatures
var _hex: Hex
var _ruda: Ruda
var _toll: Toll
var _dead_star: DeadStar


func _mod_init() -> void:
	api.intro({"lines": [["INTRO_LINE_ALIVE", 4.0], ["INTRO_LINE_ORDERS", 4.5], ["INTRO_LINE_DOWN", 3.5]]})
	Endings.register(api)
	_register_sounds()
	_register_music()
	_register_stats()
	_register_rarities()
	_register_effects()
	_register_abilities()
	_register_items()
	_register_characters()
	_hex = Hex.new(api)
	_hex.register()
	_ruda = Ruda.new(api)
	_ruda.register()
	_dead_star = DeadStar.new(api, self, _ruda, _hex, _toll)
	_register_map_objects()
	Altars.register(api)
	Trade.register(api)
	_register_projectiles()
	MoodContent.new(api)
	_register_enemies()
	_army_content = ArmyContent.new(api)
	_army_content.register()
	_camp_content = CampContent.new(api)
	_camp_content.register()
	_coast_fauna = CoastFauna.new(api)
	_coast_fauna.register()
	_creatures = Creatures.new(api)
	_creatures.register()
	CreatureRange.register(api)
	BossContent.new(api).register()
	_keeper_content = KeeperContent.new(api)
	_keeper_content.register()
	_guardian_content = GuardianContent.new(api)
	_guardian_content.register()
	# After every boss: it has attacks made of theirs.
	_warband = Warband.new(api)
	_warband.register()
	_elite_content = EliteContent.new(api)
	_elite_content.register()
	_register_level()
	Weather.register(api)
	Ambience.register(api)
	Life.register(api)
	AshenCoast.register(api)  # after them: it is made of their sounds
	AshenCoastLook.register(api)
	NativeCity.register(api)
	Hollow.register(api)
	SaltWaste.register(api)
	FrozenReach.register(api)
	StormRoost.register(api)
	GreatRoots.register(api)
	WarmMire.register(api)
	BarrenFields.register(api)
	Threshold.register(api)
	PlanetMoods.register(api)
	GroundMarkKinds.register(api)
	Hints.register(api)
	# After the other map objects: the stone takes its place once theirs are taken.
	JournalContent.new(api).register()
	VoidAltar.register(api)
	CardBoosts.register()
	PingKinds.register(api)
	Phrases.register(api)
	# Knife kills restore a bit of mana.
	api.on("enemy.killed", _on_enemy_killed)
	api.on("damage.after", _on_damage_after)
	api.on("projectile.hit", _on_projectile_hit)
	api.on("ability.used", _on_ability_used)
	api.on("damage.before", _on_damage_before)
	api.on("run.tick", _on_run_tick)


## The music, made by tools/music/cold_flame.py (which has the same tempos, 72, 66 and 82, and lengths: a beat there is
## a whole number of samples, hence the fractions). The run's layers come in one by one as more goes on (Music.intensity).
## They play as loud as they were mastered, but the run's atmosphere, which is heard alone in its quiet part and is raised
## by 2 dB for that: all four layers of the run together peak at -0.9 dB.
func _register_music() -> void:
	var m := func(id: String, track: String, file: String, bpm: float, beats: int, intensity := 0.0, db := 0.0) -> void:
		api.music({"id": id, "track": track, "file": "sounds/music/%s.ogg" % file, "bpm": bpm, "beats": beats,
			"intensity": intensity, "volume_db": db})
	m.call("music_menu", "menu", "menu", 71.99608, 96)
	m.call("music_layer_atmo", "run", "run_atmo", 81.99058, 160, 0.0, 2.0)
	m.call("music_layer_rhythm", "run", "run_rhythm", 81.99058, 160, 0.12)
	m.call("music_layer_guitar", "run", "run_guitar", 81.99058, 160, 0.4)
	m.call("music_layer_perc", "run", "run_perc", 81.99058, 160, 0.65)
	m.call("music_ship", "ship", "ship", 66.00479, 64)
	m.call("music_boss", "boss", "boss", 81.99058, 144)
	# The last boss of the chapter has a track of its own, from his second riff.
	m.call("music_holder", "holder", "holder", 89.00700, 160)


## Every sound of the base game, made by tools/sounds/make_sounds.py (run_won and run_lost by
## tools/music/cold_flame.py): id, folder (or folder/name when the files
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
	s.call("pistol_shot", "weapons", 5, -3.0, {"max_voices": 5})
	s.call("knife_swing", "weapons", 4, -8.5)
	s.call("spear_swing", "weapons", 4, -11.0)
	s.call("spear_charged", "weapons", 1, -7.0, {"pitch_random": 0.0, "priority": 1})
	s.call("spear_hit", "weapons", 4, -3.0, {"max_voices": 3, "min_interval": 0.05, "priority": 1, "max_distance": 70.0})
	s.call("shotgun_shot", "weapons", 4, -2.0, {"max_voices": 3, "priority": 1})
	s.call("bow_shot", "weapons", 4, -5.0)
	s.call("beam", "weapons", 0, -12.0)
	s.call("bolt_cast", "weapons", 4, -4.0)
	s.call("ghost_grasp", "weapons", 1, -2.0, {"priority": 1, "max_distance": 90.0})
	s.call("dash", "weapons", 3, -9.0)
	s.call("hex_shot", "hex", 4, -9.0, {"max_voices": 5})
	s.call("hex_rail", "hex", 2, -3.0, {"max_voices": 3, "priority": 1, "subtitle": "CAPTION_HEX_RAIL"})
	s.call("hex_mortar", "hex", 2, -3.5, {"max_voices": 3, "priority": 1, "subtitle": "CAPTION_HEX_MORTAR"})
	s.call("hex_leap", "hex", 2, -8.0, {"subtitle": "CAPTION_HEX_LEAP"})
	s.call("hex_overrun", "hex", 1, -3.0, {"priority": 1, "max_distance": 70.0, "subtitle": "CAPTION_HEX_OVERRUN"})
	s.call("hex_swap", "hex", 1, -6.0, {"subtitle": "CAPTION_HEX_SWAP"})
	s.call("hex_step", "hex", 6, -15.0, {"pitch_random": 0.08, "max_voices": 6})
	s.call("ruda_fire", "ruda", 3, -5.0, {"max_voices": 4, "subtitle": "CAPTION_RUDA_FIRE"})
	s.call("ruda_spread", "ruda", 2, -7.0, {"max_voices": 3})
	s.call("ruda_beam", "ruda", 0, -9.0)
	s.call("ruda_sea", "ruda", 1, -1.0, {"priority": 1, "max_distance": 80.0, "subtitle": "CAPTION_RUDA_SEA"})
	s.call("ability_denied", "weapons", 1, -8.0, {"pitch_random": 0.0, "min_interval": 0.25})
	s.call("slide", "weapons", 0, -13.0)
	# What the cards send (seekers.gd). The lyre's pitch is its note.
	s.call("rocket_launch", "weapons", 3, -9.0, {"max_voices": 4, "min_interval": 0.05})
	s.call("rocket_blast", "weapons", 3, -5.0, {"max_voices": 4, "min_interval": 0.05, "max_distance": 60.0})
	s.call("lyre", "weapons", 1, -6.0, {"max_voices": 5, "min_interval": 0.04, "pitch_random": 0.0})
	# Played by the game: the local player's hits and what happens to the players. The notes in hit_crit, kill
	# and the pickups are in the music's key, so their pitch stays put.
	s.call("hit", "hits", 6, -5.5, {"max_voices": 3, "min_interval": 0.05, "pitch_random": 0.1})
	s.call("hit_crit", "hits", 4, -4.5, {"max_voices": 3, "min_interval": 0.05, "pitch_random": 0.0})
	s.call("kill", "hits", 3, -5.5, {"max_voices": 2, "min_interval": 0.07, "pitch_random": 0.0, "priority": 1})
	s.call("hurt", "hits", 4, -2.5, {"max_voices": 2, "min_interval": 0.15, "priority": 1})
	s.call("low_health", "hits", 0, -3.5, {"pitch_random": 0.0})
	s.call("player_died", "hits", 1, -0.5, {"priority": 1})
	s.call("player_revived", "hits", 1, -5.5, {"pitch_random": 0.0, "priority": 1})
	s.call("barrier_gain", "hits", 1, -9.5)
	s.call("barrier_hit", "hits", 3, -6.0, {"max_voices": 2, "min_interval": 0.08})
	s.call("barrier_break", "hits", 1, -4.5, {"priority": 1, "subtitle": "CAPTION_BARRIER_BREAK"})
	# Status effects (EffectDef.sound) and item procs. Hordes: few voices each.
	s.call("chain_arc", "effects", 4, -5.0, {"max_voices": 2, "min_interval": 0.08})
	s.call("burn", "effects", 2, -14.0, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("poison", "effects", 2, -9.5, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("bleed", "effects", 2, -12.0, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("slow", "effects", 1, -11.5, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("freeze", "effects", 2, -3.5, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("stun", "effects", 1, -6.5, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	s.call("armor_break", "effects", 2, -5.0, {"max_voices": 2, "min_interval": 0.12, "max_distance": 25.0})
	# The local player's movement.
	s.call("step", "movement", 8, -11.5, {"pitch_random": 0.1, "min_interval": 0.1})
	s.call("jump", "movement", 3, -16.0, {"min_interval": 0.15})
	s.call("jump_double", "movement", 2, -12.0)
	s.call("land", "movement", 4, -7.0, {"min_interval": 0.2})
	s.call("water_splash", "movement", 4, -6.0, {"min_interval": 0.1, "max_voices": 3, "max_distance": 40.0})
	# Enemies (EnemyDef.attack_sound, death_sound, ProjectileDef.hit_sound). Hordes: few voices each.
	# How an enemy comes into the world (EnemyAppear): quiet, and few at once.
	s.call("enemy_rise", "enemies", 3, -13.0, {"max_voices": 3, "min_interval": 0.09, "max_distance": 35.0, "priority": -1})
	s.call("enemy_condense", "enemies", 3, -15.0, {"max_voices": 2, "min_interval": 0.09, "max_distance": 35.0, "priority": -1})
	s.call("spider_attack", "enemies", 4, -5.5, {"max_voices": 3, "min_interval": 0.08, "max_distance": 25.0, "subtitle": "CAPTION_CREATURE"})
	s.call("spider_death", "enemies", 5, -0.5, {"max_voices": 4, "min_interval": 0.05})
	s.call("golem_throw", "enemies", 3, -3.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 50.0, "subtitle": "CAPTION_GOLEM_THROW"})
	s.call("boulder_impact", "enemies", 4, -2.5, {"max_voices": 3, "min_interval": 0.08, "max_distance": 50.0, "subtitle": "CAPTION_BOULDER"})
	s.call("golem_death", "enemies", 3, 1.0, {"max_voices": 3, "max_distance": 60.0})
	s.call("wisp_shot", "enemies", 4, -4.5, {"max_voices": 3, "min_interval": 0.08, "max_distance": 50.0, "subtitle": "CAPTION_FIRE_SHOT"})
	s.call("fireball_impact", "enemies", 4, -7.0, {"max_voices": 3, "min_interval": 0.08})
	s.call("wisp_death", "enemies", 3, -4.0, {"max_voices": 3, "max_distance": 60.0})
	# World, items, HUD.
	s.call("chest_open", "world", 3, -5.0)
	s.call("barrel_break", "world", 3, -4.5, {"min_interval": 0.08})
	s.call("crate_break", "world", 3, -4.0, {"min_interval": 0.08})
	s.call("item_drop", "world", 2, -8.0, {"min_interval": 0.1, "subtitle": "CAPTION_ITEM_DROP"})
	s.call("gold", "world", 4, -14.0, {"pitch_random": 0.0, "max_voices": 3, "min_interval": 0.12})
	s.call("pickup_white", "world", 1, -6.0, {"pitch_random": 0.0, "priority": 1})
	s.call("pickup_green", "world", 1, -6.0, {"pitch_random": 0.0, "priority": 1})
	s.call("pickup_epic", "world", 1, -5.0, {"pitch_random": 0.0, "priority": 1})
	s.call("pickup_red", "world", 1, -4.5, {"pitch_random": 0.0, "priority": 1})
	s.call("pickup_yellow", "world", 1, -2.5, {"pitch_random": 0.0, "priority": 1})
	# A new level of the hero, and the ability chosen for it.
	s.call("level_up", "world/pickup_yellow", 1, -4.5, {"pitch_random": 0.0, "min_interval": 0.3, "priority": 1})
	s.call("dead_star", "world/altar_use", 2, -5.0, {"pitch_random": 0.0, "priority": 1})
	s.call("level_chosen", "world/pickup_green", 1, -6.0, {"pitch_random": 0.0, "priority": 1})
	s.call("hud_message", "world/chest_denied", 1, -4.5, {"pitch_random": 0.0, "min_interval": 0.3, "priority": 1})
	s.call("ally_died", "hud", 1, -2.0, {"pitch_random": 0.0, "priority": 1, "subtitle": "CAPTION_ALLY_DIED"})
	s.call("toast", "hud", 1, -10.0, {"pitch_random": 0.0, "min_interval": 0.2})
	s.call("chat_line", "hud", 1, -13.0, {"pitch_random": 0.0, "min_interval": 0.15})
	s.call("ping", "hud", 1, -8.0, {"pitch_random": 0.0, "min_interval": 0.1, "priority": 1, "subtitle": "CAPTION_PING"})
	s.call("ping_enemy", "hud", 1, -6.5, {"pitch_random": 0.0, "min_interval": 0.1, "priority": 1, "subtitle": "CAPTION_PING_ENEMY"})
	s.call("ping_claim", "hud", 1, -9.0, {"pitch_random": 0.0, "min_interval": 0.1})
	s.call("countdown_tick", "hud", 1, -1.5, {"pitch_random": 0.0, "priority": 1})
	s.call("pause", "hud", 1, -3.5, {"pitch_random": 0.0, "priority": 1})
	s.call("run_won", "hud", 1, -0.5, {"pitch_random": 0.0, "priority": 1})
	s.call("run_lost", "hud", 1, -1.0, {"pitch_random": 0.0, "priority": 1})
	# The way off the planet (EvacuationView).
	s.call("sight_part", "evacuation", 2, -4.5, {"pitch_random": 0.0, "max_distance": 120.0})
	s.call("orbital_charge", "evacuation", 1, -1.5, {"pitch_random": 0.0, "priority": 1, "max_distance": 300.0, "subtitle": "CAPTION_ORBITAL_CHARGE"})
	s.call("orbital_strike", "evacuation", 1, 0.0, {"priority": 1, "max_distance": 400.0, "subtitle": "CAPTION_ORBITAL_STRIKE"})
	s.call("evacuation_alarm", "evacuation", 1, -4.0, {"pitch_random": 0.0, "priority": 1, "subtitle": "CAPTION_EVACUATION_ALARM"})
	s.call("void_fog", "evacuation", 0, -7.0, {"pitch_random": 0.0, "volume_random_db": 0.0})
	# Aboard the ship (FlightView).
	s.call("ship_hum", "evacuation", 0, -13.0, {"pitch_random": 0.0, "volume_random_db": 0.0})
	s.call("hatch_open", "evacuation", 1, -2.5, {"pitch_random": 0.0, "priority": 1, "max_distance": 120.0, "subtitle": "CAPTION_HATCH_OPEN"})
	# Menus: every button and slider (Sfx).
	s.call("ui_hover", "ui", 1, -12.5, {"pitch_random": 0.0, "min_interval": 0.05, "priority": 1})
	s.call("ui_click", "ui", 2, -6.5, {"pitch_random": 0.02, "priority": 1})
	s.call("ui_back", "ui", 1, -7.5, {"pitch_random": 0.0, "priority": 1})
	s.call("ui_slider", "ui", 1, -11.0, {"pitch_random": 0.0, "min_interval": 0.06, "priority": 1})
	s.call("ui_error", "ui", 1, -6.5, {"pitch_random": 0.0, "priority": 1})
	s.call("ui_start", "ui", 1, -8.0, {"pitch_random": 0.0, "priority": 1})
	s.call("ui_tick", "ui", 1, -10.0, {"pitch_random": 0.0, "priority": 1})
	s.call("ui_open", "ui", 1, -19.0, {"pitch_random": 0.04, "min_interval": 0.1, "priority": 1})
	s.call("thunder", "world", 4, -1.0, {"max_voices": 3, "priority": 1, "pitch_random": 0.12, "bus": "Ambience"})
	# An ability ready again, and Blood Debt giving life back (PlayerSounds); a charge set on the ground (seekers.gd).
	s.call("ability_ready", "hud", 1, -10.0, {"pitch_random": 0.0, "volume_random_db": 0.0, "min_interval": 1.5})
	s.call("blood_debt", "hits", 2, -13.5, {"max_voices": 1, "min_interval": 3.0})
	s.call("mine_lay", "weapons", 2, -4.5, {"max_voices": 3, "min_interval": 0.15, "max_distance": 30.0})
	# The ship takes them off (EvacuationView).
	s.call("ship_strike", "evacuation", 2, 0.5, {"pitch_random": 0.02, "priority": 1, "subtitle": "CAPTION_SHIP_STRIKE"})
	s.call("ship_liftoff", "evacuation", 1, 0.0, {"pitch_random": 0.0, "priority": 1, "subtitle": "CAPTION_SHIP_LIFTOFF"})
	# The card pages (ItemBrowser) and the lobby.
	s.call("ui_card", "ui", 2, -11.5, {"pitch_random": 0.05, "priority": 1})
	s.call("lobby_join", "ui", 1, -10.0, {"pitch_random": 0.0, "min_interval": 0.3, "priority": 1})
	s.call("lobby_leave", "ui", 1, -11.5, {"pitch_random": 0.0, "min_interval": 0.3, "priority": 1})
	s.call("lobby_ready", "ui", 1, -8.5, {"pitch_random": 0.0, "min_interval": 0.15, "priority": 1})
	# The voices of the ancients' structures (MapObjectDef.voice): loops heard within a dozen metres.
	for voice: Array in [["voice_blood", -6.0], ["voice_chance", -6.5], ["voice_trial", -9.0], ["voice_terminal", -4.5],
			["voice_exchanger", -6.0], ["voice_stone", -9.0]]:
		api.sound({"id": voice[0], "files": ["sounds/world/%s_loop.ogg" % voice[0]], "volume_db": voice[1], "loop": true,
			"pitch_random": 0.0, "volume_random_db": 0.0, "max_distance": 14.0})


## The pieces of the first planet: the ones built by tools/blender/level_blocks.py (level/planet1/blocks.json),
## or, when there are none, the built-in procedural ones, so the game always has a level to run on. A planet
## needs water, a structure and a megastructure: when blocks.json has none of a kind, the built-in one fills in.
func _register_level() -> void:
	api.level_scatter(LEVEL_DIR + "/scatter")
	api.level_vista(LEVEL_DIR + "/vista")
	api.level_textures(LEVEL_DIR + "/textures")
	PlanetFirst.register(api, LEVEL_DIR + "/surfaces")
	if api.level_blocks(LEVEL_DIR) == 0:
		api.log("no pieces in %s, using the built-in ones" % LEVEL_DIR)
		for def in LevelBuiltinPieces.all():
			Content.register_level_piece(def)
		return
	api.level_blocks(LEVEL_DIR + "/scenes")
	# The dead trees of the common pieces: old grey wood with moss in its folds.
	TreeGround.register(api)
	TreeDress.register(api, "", {"bark": {"tint": Vector3(1.04, 1.06, 1.04), "colour_kept": 0.55, "moss_amount": 0.55}})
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
	api.mode({"id": GameModeDef.STORY, "tab": "story", "order": 0, "journey": true,
		"picture": "pictures/quiet_plains.webp"})
	api.stat({"id": "max_health", "group": "body", "headline": true, "default": 100.0, "min": 1.0})
	api.stat({"id": "health_regen", "group": "body", "default": 1.0, "unit": "UNIT_PER_SECOND"})
	api.stat({"id": "max_mana", "group": "body", "default": 50.0, "min": 0.0})
	api.stat({"id": "mana_regen", "group": "body", "default": 1.0, "unit": "UNIT_PER_SECOND"})
	api.stat({"id": "armor", "group": "body", "default": 0.0})
	api.stat({"id": "magic_resist", "group": "body", "default": 0.0, "max": 90.0, "percent": true})
	# Defensive caps are placeholders until balancing (spec section 18).
	api.stat({"id": "evasion", "group": "body", "default": 0.0, "min": 0.0, "max": 75.0, "percent": true})
	api.stat({"id": "damage_pct", "group": "attack", "headline": true, "default": 0.0, "min": -90.0, "percent": true})
	api.stat({"id": "attack_speed_pct", "group": "attack", "headline": true, "default": 0.0, "min": -90.0, "percent": true})
	# No cap: above 100% the attack crits twice.
	# At most four times as often: several cards bring it down, and each percent is worth more than the last.
	api.stat({"id": "cooldown_pct", "group": "attack", "default": 0.0, "min": -75.0, "percent": true})
	api.stat({"id": "mana_cost_pct", "group": "attack", "default": 0.0, "min": -100.0, "percent": true})
	# One more spear to throw, or the primary attack goes off once more by itself (AbilityDef.extra_round).
	api.stat({"id": "extra_rounds", "group": "attack", "default": 0.0, "min": 0.0})
	api.stat({"id": "crit_chance", "group": "attack", "default": 0.0, "min": 0.0, "percent": true})
	api.stat({"id": "crit_mult", "group": "attack", "default": 2.0, "min": 1.0})
	# How many more times a chance of the attacker is tried (Combat.roll); a fraction counts in part.
	api.stat({"id": "luck", "group": "attack", "default": 0.0, "min": 0.0})
	# Healing from attack damage / from all other damage (abilities, item effects, damage over time).
	api.stat({"id": "lifesteal", "group": "attack", "default": 0.0, "min": 0.0, "percent": true})
	api.stat({"id": "spell_lifesteal", "group": "attack", "default": 0.0, "min": 0.0, "percent": true})
	api.stat({"id": "move_speed", "group": "movement", "default": 5.0, "min": 0.0, "unit": "UNIT_METRES_PER_SECOND"})
	api.stat({"id": "move_speed_pct", "group": "movement", "headline": true, "default": 0.0, "min": -90.0, "percent": true})
	# Movement the game gives every character through hidden items (_register_items): without them a body
	# can only walk. > 0 unlocks sprinting.
	api.stat({"id": "sprint", "group": "movement", "default": 0.0, "min": 0.0, "flag": true})
	# Makes the run this much faster than it is anyway; the walk stays as it is.
	api.stat({"id": "sprint_pct", "group": "movement", "default": 0.0, "min": -90.0, "percent": true})
	# Seconds the body takes to gather its walking speed, and again to go from the walk to the run. 0: at once.
	api.stat({"id": "speed_up_time", "group": "movement", "default": 0.0, "min": 0.0, "unit": "UNIT_SECONDS"})
	# > 0: runs on walls and ceilings (SurfaceWalk).
	api.stat({"id": "surface_walk", "group": "movement", "default": 0.0, "min": 0.0, "flag": true})
	# > 0: hangs in the air instead of falling, jump held takes it up, crouch down (PlayerMotor).
	api.stat({"id": "flight", "group": "movement", "default": 0.0, "min": 0.0, "flag": true})
	# How high over the ground it gets, how fast it climbs and sinks (PlayerMotor.TUNING).
	api.stat({"id": "flight_ceiling", "group": "movement", "default": PlayerMotor.FLIGHT_CEILING, "min": 1.0, "unit": "UNIT_METRES"})
	# > 0: that height is counted from the highest ground of the map, not from what is under the body.
	api.stat({"id": "flight_over_land", "group": "movement", "default": 0.0, "min": 0.0, "flag": true})
	api.stat({"id": "flight_climb", "group": "movement", "default": PlayerMotor.FLIGHT_CLIMB, "min": 0.0, "unit": "UNIT_METRES_PER_SECOND"})
	api.stat({"id": "flight_sink", "group": "movement", "default": PlayerMotor.FLIGHT_SINK, "min": 0.0, "unit": "UNIT_METRES_PER_SECOND"})
	# > 0: landing with crouch held turns into a slide (PlayerMotor).
	api.stat({"id": "slide", "group": "movement", "default": 0.0, "min": 0.0, "flag": true})
	# What a slide from a standstill reaches, where levels raise it above PlayerMotor.SLIDE_MIN_SPEED; 0 means that.
	api.stat({"id": "slide_speed", "group": "movement", "default": 0.0, "min": 0.0, "unit": "UNIT_METRES_PER_SECOND"})
	# The keys carry this much faster off the ground.
	api.stat({"id": "air_speed_pct", "group": "movement", "default": 0.0, "min": -90.0, "percent": true})
	# Makes a slide take this much longer to lose its speed.
	api.stat({"id": "slide_duration_pct", "group": "movement", "default": 0.0, "min": -90.0, "percent": true})
	# > 0: invulnerable while sliding (PlayerMotor, which also spaces such slides out).
	api.stat({"id": "slide_invulnerable", "group": "movement", "default": 0.0, "min": 0.0, "flag": true})
	# Metres the feet rise. 0 takes jumping away (a difficulty modifier can do that).
	api.stat({"id": "jump_height", "group": "movement", "default": 0.0, "min": 0.0, "unit": "UNIT_METRES"})
	api.stat({"id": "extra_jumps", "group": "movement", "default": 0.0, "min": 0.0})
	# > 0: shots that could hurt the body are slower within so many metres of it (ProjectileWorld.FIELD), by so much.
	api.stat({"id": "shot_field", "group": "body", "default": 0.0, "min": 0.0, "max": 15.0, "unit": "UNIT_METRES"})
	api.stat({"id": "shot_field_slow", "group": "body", "default": 50.0, "min": 0.0, "max": 90.0, "percent": true})
	# By how much less such a shot deals if it ends there (ProjectileWorld.FIELD_LESS).
	api.stat({"id": "shot_field_less", "group": "body", "default": 0.0, "min": 0.0, "max": 90.0, "percent": true})
	api.stat({"id": "control_resist", "group": "body", "default": 0.0, "min": 0.0, "max": 100.0, "percent": true})
	# The body itself: how much bigger it is, to hit and to look at, and how much faster its own time runs.
	api.stat({"id": "size_pct", "group": "body", "default": 0.0, "min": -90.0, "max": 900.0, "percent": true})
	api.stat({"id": "time_pct", "group": "body", "default": 0.0, "min": -90.0, "max": 300.0, "percent": true})


## Strengths are per stack and are placeholders until balancing.
func _register_effects() -> void:
	api.effect({"id": "burn", "sound": "burn", "color": Color(1.0, 0.42, 0.05), "priority": 50, "duration": 3.0,
		"max_stacks": 5, "damage_per_second": 4.0, "damage_type": "magical", "flames": true, "mark": "singe"})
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
	# Left by the spearman's damage (_on_damage_after). The lowest priority: it lasts long and must not hide the others.
	api.effect({"id": "ghostly", "color": Color(0.35, 0.75, 0.85), "priority": 5, "duration": InnatePack.GHOSTLY_TIME,
		"max_stacks": InnatePack.GHOSTLY_MOST, "physical_resist": -InnatePack.GHOSTLY_RESIST})
	# What levels of ghostliness add to it (haunt). Magic resistance: a point per unit of power. Speed: a percent a
	# stack, so as many stacks as percents.
	api.effect({"id": "ghostly_magic", "color": Color(0.35, 0.75, 0.85), "priority": 4, "duration": InnatePack.GHOSTLY_TIME,
		"max_stacks": InnatePack.GHOSTLY_MOST, "magic_resist": -1.0})
	api.effect({"id": "ghostly_slow", "color": Color(0.35, 0.75, 0.85), "priority": 3, "duration": InnatePack.GHOSTLY_TIME,
		"max_stacks": InnatePack.GHOSTLY_MOST * int(InnatePack.GHOSTLY_SLOW_LEVELS[3]), "control": true,
		"move_speed_pct": -1.0})
	# The run after a strafe whose levels bring one.
	api.effect({"id": "dash_haste", "color": Color(0.2, 0.95, 1.0), "priority": 2, "duration": InnatePack.DASH_SPEED_TIME,
		"max_stacks": 255, "move_speed_pct": InnatePack.DASH_HASTE_STEP})
	# The void fog in the last minute of the evacuation: a stack every 10 seconds, each taking 5% of the full health
	# in that time and a tenth of the healing. It outlasts the wait for the next stack.
	api.effect({"id": "void_poison", "sound": "poison", "color": Color(0.5, 0.2, 1.0), "priority": 45, "duration": 12.0,
		"max_stacks": 10, "damage_percent_per_second": 0.5, "damage_type": "pure", "health_regen_pct": -10.0})
	# In the fist of the ghost grasp. Not control: the hand lets everyone go at once.
	api.effect({"id": "grasped", "color": Color(0.4, 0.9, 1.0), "priority": 65, "duration": InnatePack.GRASP_TIME,
		"stuns": true})


func _register_abilities() -> void:
	# Weapons: abilities like any other, given by the characters' starting items.
	# The spear goes through what it kills and sticks in the first body that lives, or in the ground; the reload
	# calls every one of them back (ThrownWeapons). Held back it gathers a charge (_on_spear_hit has what a full one does).
	api.ability({"id": "spear_throw", "swing": true, "bind": "mouse_left", "reach": 25.0,
		"color": Color(0.95, 0.75, 0.3), "preview": "throw", "sound": "spear_swing",
		"upgrades": {"damage": [SPEAR_DAMAGE, 3.0], "reload": [SPEAR_RELOAD, -0.125, "UNIT_SECONDS", 2.0],
			"charge_time": [SPEAR_THROW_TIME * SPEAR_CHARGE, -0.125, "UNIT_SECONDS", 0.45],
			"charged_damage": CHARGED_LEVELS, "chain_damage": SPEAR_CHAIN_LEVELS, "mana_hit": SPEAR_HIT_MANA_LEVELS},
		# The heaviest blow a hero has: it lifts what it does not kill.
		"impact": {"force": "heavy", "stop": 0.06, "kick": Vector3(-22.0, -7.0, -9.0)},
		"weapon": {"class": "throwing", "projectile": "spear", "damage": SPEAR_DAMAGE, "knock": 8.0, "lift": 4.5, "magazine": 1, "proc": 2.0,
			"draw_time": 0.8, "throw_time": SPEAR_THROW_TIME, "reload_time": SPEAR_RELOAD, "on_hit": _on_spear_hit,
			"charge_time": SPEAR_THROW_TIME * SPEAR_CHARGE, "charge_speed": SPEAR_CHARGE_SPEED,
			"charged_sound": "spear_charged"},
		"facts": [{"name": "charged_damage", "value": BOLT_DAMAGE, "damage": true},
			{"name": "chain_damage", "value": BOLT_DAMAGE * InnatePack.CHAIN_DAMAGE, "damage": true},
			{"name": "jumps", "value": InnatePack.CHAIN_JUMPS}, {"name": "mana_hit", "value": SPEAR_HIT_MANA}]})
	api.ability({"id": "shotgun_blast", "bind": "mouse_left", "reach": 12.0, "color": Color(1.0, 0.55, 0.25),
		"preview": "", "sound": "shotgun_shot",
		# Push and lift go by the pellets that met the body: up close it throws, far off it only nudges.
		"impact": {"force": "heavy", "stop": 0.045, "kick": Vector3(34.0, 8.0, 6.0)},
		"weapon": {"class": "shotgun", "damage": 9.0, "pellets": 10, "spread": 6.0, "reach": 30.0, "knock": 9.0, "lift": 4.5,
			"recoil": 5.0, "magazine": 4, "interval": 0.8, "reload_time": 0.45}})
	api.ability({"id": "bow_shot", "bind": "mouse_left", "reach": 40.0, "color": Color(0.55, 0.9, 0.7),
		"preview": "", "sound": "bow_shot",
		# By how far the bow was drawn.
		"impact": {"force": "heavy", "stop": 0.045, "kick": Vector3(15.0, 0.0, 0.0)},
		"weapon": {"class": "bow", "projectile": "arrow", "damage": 75.0, "knock": 7.0, "lift": 3.5, "charge_time": 0.9, "min_power": 0.25, "proc": 1.5,
			"pierce": 3, "charge_move": 0.6, "interval": 0.25}})
	api.ability({"id": "heat_beam", "bind": "mouse_right", "reach": 25.0, "color": Color(1.0, 0.35, 0.2),
		"preview": "",
		# A stream: it never stops anything.
		"impact": {"force": "light", "stop": 0.0},
		"weapon": {"class": "beam", "damage": 4.0, "damage_type": "magical", "proc": 0.25, "reach": 28.0,
			"interval": 0.1, "ramp_time": 2.0, "ramp_damage": 3.0, "heat_time": 4.0, "cool_time": 2.0,
			"loop_sound": "beam", "mark": "singe"}})
	# The other hand's: it needs no spear and only waits for the throw itself.
	api.ability({"id": "hand_bolt", "hold": true, "can_use": _can_bolt, "bind": "mouse_right", "mana_cost": BOLT_MANA,
		"cooldown": BOLT_COOLDOWN, "reach": BOLT_RANGE, "color": Color(0.2, 0.95, 1.0),
		"use": _use_bolt, "play": _play_bolt, "preview": "cast", "sound": "bolt_cast",
		"upgrades": {"damage": BOLT_LEVELS, "chain_damage": CHAIN_LEVELS, "chain_reach": InnatePack.CHAIN_REACH_LEVELS,
			"jumps": InnatePack.CHAIN_JUMPS_LEVELS, "mana_cost": BOLT_MANA_LEVELS},
		"facts": [{"name": "damage", "value": BOLT_DAMAGE},
			{"name": "chain_damage", "value": BOLT_DAMAGE * InnatePack.CHAIN_DAMAGE, "damage": true},
			{"name": "jumps", "value": InnatePack.CHAIN_JUMPS},
			{"name": "chain_reach", "value": InnatePack.CHAIN_REACH, "unit": "UNIT_METRES"},
			{"name": "range", "value": BOLT_RANGE, "unit": "UNIT_METRES"}],
		"impact": {"push": 4.0, "force": "normal"}})
	api.ability({"id": "ghost_grasp", "bind": "F", "mana_cost": GRASP_MANA, "cooldown": GRASP_COOLDOWN,
		"reach": GRASP_REACH, "zone": InnatePack.GRASP_RADIUS, "color": Color(0.35, 0.85, 1.0), "special": true,
		"effects": {"grasped": 1, "ghostly": InnatePack.GHOSTLY_STACKS},
		"use": _use_grasp, "play": _play_grasp, "preview": "cast",
		"upgrades": {"radius": InnatePack.GRASP_RADIUS_LEVELS, "time": InnatePack.GRASP_TIME_LEVELS,
			"cooldown": [GRASP_COOLDOWN, -0.75, "UNIT_SECONDS", 12.5], "mana_cost": InnatePack.GRASP_MANA_LEVELS,
			"crush": [0.0, 6.0]},
		"facts": [{"name": "range", "value": GRASP_REACH, "unit": "UNIT_METRES"},
			{"name": "radius", "value": InnatePack.GRASP_RADIUS, "unit": "UNIT_METRES"},
			{"name": "time", "value": InnatePack.GRASP_TIME, "unit": "UNIT_SECONDS"},
			{"name": "crush", "value": 0.0, "damage": true}]})
	api.ability({"id": "pistol_shot", "attack": true, "hold": true, "bind": "mouse_left",
		"cooldown": PISTOL_COOLDOWN, "reach": PISTOL_RANGE, "color": Color(0.2, 0.95, 1.0),
		"use": _use_pistol, "play": _play_pistol, "preview": "", "sound": "pistol_shot",
		"facts": [{"name": "damage", "value": PISTOL_DAMAGE}, {"name": "range", "value": PISTOL_RANGE, "unit": "UNIT_METRES"}],
		"impact": {"push": 1.5, "force": "light", "kick": Vector3(5.0, 0.0, 0.0)}})
	api.ability({"id": "knife_combo", "attack": true, "swing": true, "hold": true, "bind": "mouse_right",
		"cooldown": KNIFE_COOLDOWN, "reach": KNIFE_REACH, "color": Color(0.2, 0.95, 1.0),
		"use": _use_knives, "play": _play_knives, "predict": _predict_knives, "sound": "knife_swing",
		"facts": [{"name": "damage", "value": KNIFE_DAMAGE}, {"name": "range", "value": KNIFE_REACH, "unit": "UNIT_METRES"}],
		"impact": {"push": 3.0, "force": "normal"}})
	# The strafe: every character has it (skill_dash).
	api.ability({"id": "dash", "mana_cost": 10.0, "cooldown": DASH_COOLDOWN, "bind": "Q",
		"upgrades": {"distance": DASH_LEVELS}.merged(InnatePack.DASH_UPGRADES),
		"movement": true, "color": Color(0.2, 0.95, 1.0), "predict": _predict_dash,
		"facts": [{"name": "distance", "value": DASH_SPEED * DASH_TIME, "unit": "UNIT_METRES"},
			{"name": "dash_shield", "value": 0.0}, {"name": "dash_speed", "value": 0.0, "unit": "%"}],
		"play": _play_dash, "sound": "dash"})


func _register_rarities() -> void:
	# The weights are how often enemies carry a card of each (docs/rebalance/rarity.md). "power": what a card of the
	# rarity is worth on the balance ruler, for one that does not say (RarityDef.power).
	api.rarity({"id": "white", "power": 1.0, "color": Color(0.92, 0.92, 0.95), "weight": 263.0 / 3.0, "pickup_sound": "pickup_white",
		"mark": "square"})
	api.rarity({"id": "green", "power": 3.0, "color": Color(0.35, 1.0, 0.45), "weight": 28.0 / 3.0, "pickup_sound": "pickup_green",
		"mark": "triangle", "blind_colors": {"protan": Color("#3d9bff"), "deutan": Color("#3d9bff"), "tritan": Color("#2fbf7a")}})
	api.rarity({"id": "epic", "power": 6.0, "color": Color(0.78, 0.36, 0.85), "weight": 8.0 / 3.0, "pickup_sound": "pickup_epic",
		"mark": "cross", "blind_colors": {"protan": Color("#a03ea8"), "deutan": Color("#a03ea8"), "tritan": Color("#5a46c8")}})
	api.rarity({"id": "red", "power": 18.0, "color": Color(1.0, 0.3, 0.35), "weight": 1.0 / 3.0, "pickup_sound": "pickup_red",
		"mark": "diamond", "blind_colors": {"protan": Color("#ff8c1a"), "deutan": Color("#ff8c1a")}, "announce": true})
	api.rarity({"id": "yellow", "power": 6.0, "color": Color(1.0, 0.85, 0.25), "weight": 0.0, "pickup_sound": "pickup_yellow",
		"mark": "star", "blind_colors": {"protan": Color("#fff27a"), "deutan": Color("#fff27a"), "tritan": Color("#ff9ad5")}})
	# What a character has from the start: never rolled, so no weight and no pickup sound.
	api.rarity({"id": InnatePack.RARITY, "color": InnatePack.COLOR, "weight": 0.0, "mark": "hexagon", "power": 9.0})


## Stat bonuses describe themselves; texts only explain behaviour, with {name} for each of `values`.
func _register_items() -> void:
	BasePack.new(api).register()
	InnatePack.new(api).register(DASH_LEVELS, CHAIN_LEVELS)
	_run_options_content = RunOptionsContent.new(api)
	_run_options_content.register()
	Threats.register(api)
	HarvestPack.register(api)
	BrinkPack.register(api)
	Seekers.register(api)
	CardLooks.register(api)
	ArsenalPack.register(api)
	RequiemPack.register(api)
	BastionPack.register(api)
	RelicsPack.register(api)
	VowsPack.register(api)
	PropLooks.register(api)
	ChanceryPack.register(api)
	SideshowPack.register(api)
	ClockworkPack.register(api)
	Worn.register()
	UnlockContent.new(api).register()


## The first one is the default.
func _register_characters() -> void:
	api.character({"id": "navij", "items": {"spear": 1, "ghost_hand": 1, "ghost_grasp": 1,
		"ghost_tide": 1, "ghostliness": 1}, "stats": {"speed_up_time": NAVIJ_SPEED_UP},
		# The body with its jump counted apart (skill_jump): docs/balance-units.md, section 7.
		"power": CharacterDef.BODY_POWER})
	# Not offered for now. To bring them back drop "selectable" here and the empty pack of their weapons (InnatePack).
	api.character({"id": "cyborg", "selectable": false, "color": Color(0.6, 0.5, 1.0), "items": {"shotgun": 1, "heat_ray": 1}})
	api.character({"id": "archer", "selectable": false, "color": Color(0.45, 0.85, 0.65), "items": {"bow": 1, "ghost_hand": 1}})
	_toll = Toll.new(api)
	_toll.register()


## Chests, barrels and crates. Prices and currency are those at difficulty 1.
func _register_map_objects() -> void:
	api.map_object_group({"id": "chest", "count": 36, "per_player": 0.6})
	var chest := {"group": "chest", "placement": "mixed", "high_share": 0.35, "model": "models/chest.glb",
		"mark": "chest", "sound": "chest_open",
		# Dearer with every chest a player has bought (docs/rebalance/pace.md); odds and prices: rarity.md there.
		"price_curve": true, "body_size": Vector3(1.3, 1.05, 0.9), "color": Color(0.28, 0.285, 0.29), "trim": Color(0.43, 0.435, 0.43)}
	api.map_object(_with(chest, {"id": "chest_small", "roll_tier": "small", "weight": 85.0, "cost": 25.0,
		"rarity": "white", "rarities": {"white": 263.0 / 3.0, "green": 28.0 / 3.0, "epic": 8.0 / 3.0, "red": 1.0 / 3.0}}))
	api.map_object(_with(chest, {"id": "chest_large", "roll_tier": "large", "weight": 11.0, "cost": 90.0,
		"rarity": "green", "scale": 1.25, "color": Color(0.15, 0.29, 0.22), "trim": Color(0.44, 0.43, 0.38), "rarities": {"green": 68.0, "epic": 26.0, "red": 6.0}}))
	api.map_object(_with(chest, {"id": "chest_rare", "roll_tier": "rare", "weight": 4.0, "cost": 200.0,
		"rarity": "epic", "scale": 1.25, "color": Color(0.27, 0.12, 0.3), "trim": Color(0.44, 0.43, 0.38),
		"rarities": {"epic": 200.0 / 3.0, "red": 100.0 / 3.0}}))
	api.map_object({"id": "barrel", "count": 30, "gold": 6.0, "breakable": true, "hit_radius": 0.55,
		"body_size": Vector3(0.8, 1.05, 0.8), "model": "models/barrel.glb", "color": Color(0.27, 0.285, 0.29), "trim": Color(0.42, 0.43, 0.42),
		"lid_turn": Vector3(6.0, 25.0, -15.0), "lid_move": Vector3(0.21, 0.07, 0.05), "sound": "barrel_break"})
	api.map_object({"id": "crate", "count": 24, "gold": 9.0, "body_size": Vector3(1.0, 0.85, 1.0),
		"model": "models/crate.glb",
		"color": Color(0.3, 0.29, 0.28), "trim": Color(0.43, 0.43, 0.42), "sound": "crate_break"})


func _with(base: Dictionary, extra: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(extra, true)
	return d


## The thrown spear, the arrow and the enemies' shots. Strengths are placeholders until balancing.
func _register_projectiles() -> void:
	# No gravity: a lob is only right at the distance it was aimed for. With nothing under the crosshair that is
	# AIM_RANGE away, and the spear would pass metres above whatever stands closer.
	api.projectile({"id": "spear", "speed": 38.0, "gravity": 0.0, "radius": 0.3, "life": 3.0,
		"damage_type": "physical", "color": Color(0.95, 0.75, 0.3), "hit_sound": "spear_hit"})
	# At full draw; a weaker shot is slower and drops sooner.
	api.projectile({"id": "arrow", "speed": 60.0, "gravity": 9.0, "radius": 0.12, "life": 2.5,
		"damage_type": "physical", "color": Color(0.55, 0.9, 0.7), "hit_sound": "hit"})
	# Thrown rock: lobbed, bursts where it lands and hurts everyone close by.
	api.projectile({"id": "boulder", "speed": 17.0, "gravity": 14.0, "radius": 0.45, "life": 4.0,
		"damage_type": "physical", "splash_radius": 2.2, "color": Color(0.68, 0.65, 0.61), "hit_sound": "boulder_impact", "mark": "crater",
		"shape": "rock", "glow": 0.0})
	# A ball of the wisp's own fire: straight, single target, sets it alight.
	api.projectile({"id": "fireball", "speed": 18.0, "radius": 0.25, "life": 2.5,
		"damage_type": "magical", "effect": "burn", "effect_stacks": 1, "color": Color(1.0, 0.45, 0.08), "hit_sound": "fireball_impact",
		"mark": "scorch"})


## Fauna of the worlds. Each model's animation times its attack (the bite, the throw, the spit), see
## tools/blender/ANIMATION.md.
##
## Whoever flies or strikes from afar costs the director more than anyone who comes up on foot, here and in every other
## file of the fauna and the army (tools/tests/enemy_prices.gd). Its weight is as much lower: the director draws by
## weight and saves up for the one drawn, so a high price alone would only leave the planet empty.
func _register_enemies() -> void:
	# Melee pack hunter. Climbs: walks up walls of any height, so a platform is no refuge from it, and
	# scrambles over the pack (and up golems) when the way is jammed, so a horde piles up on its prey.
	api.enemy({
		"id": "spider",
		"faction": "fauna",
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
		"pounce": 3.5,
		# The swarm of swarms: most press, many go round.
		"warband": true,
		"tactics": {"roles": {"press": 0.55, "flank": 0.4, "hold": 0.05}, "bend": 1.2},
		"flock": true,  # a pack of them has one mind (SwarmMind)
		"attack_sound": "spider_attack",
		"death_sound": "spider_death",
		"tracks": "spider_track",
		"remains": "ashes",
	})
	# Flying, ranged: hovers out of reach and spits balls of its own fire.
	api.enemy({
		"id": "wisp",
		"faction": "fauna",
		"health": 45.0,
		"speed": 5.0,
		"damage": 7.0,
		"attack_range": 24.0,
		"preferred_range": 14.0,
		"attack_cooldown": 1.8,
		"projectile": "fireball",
		"spread": 2.0,
		"fly_height": 3.5,
		# Round and round their prey.
		"warband": true,
		"tactics": {"roles": {"flank": 0.5, "hold": 0.5}},
		"radius": 0.45,
		"height": 1.0,
		"cost": 42.0,
		"gold": 10.0,
		"min_difficulty": 1.5,
		"weight": 0.2,
		"color": Color(1.0, 0.5, 0.1),
		"model": "models/wisp.glb",
		"attack_sound": "wisp_shot",
		"death_sound": "wisp_death",
	})
	# Heavy, ranged: slow and tough, keeps its distance and throws boulders that burst on landing.
	api.enemy({
		"id": "golem",
		"faction": "fauna",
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
		"cost": 72.0,
		"gold": 18.0,
		"min_difficulty": 2.0,
		"weight": 0.117,
		"control_resist": 50.0,
		"mass": 6.0,
		# Too heavy to run or dance: it presses, and in a crowd they all come on.
		"warband": true,
		"tactics": {"moods": {"reposition": 4.0, "press": 3.0, "circle": 1.0}, "flee": 0.0, "bend": 0.3,
			"roles": {"press": 1.0}},
		"color": Color(0.95, 0.6, 0.2),
		"model": "models/golem.glb",
		"attack_sound": "golem_throw",
		"death_sound": "golem_death",
		"tracks": "golem_track",
		"remains": "ashes",
	})


func _on_enemy_killed(ctx: Dictionary) -> void:
	if not ctx.tags.get("knife", false):
		return
	var attacker: Dictionary = ctx.attacker
	if attacker.kind == "player":
		var world: World = ctx.world
		world.restore_mana(attacker, KNIFE_KILL_MANA)


## The spearman's passives: ghost_tide lets any damage of his, over time too, leave stacks on enemies; ghostliness is
## what they do, so without it there is nothing to leave.
func _on_damage_after(ctx: Dictionary) -> void:
	if ctx.killed or ctx.amount <= GHOSTLY_MIN_DAMAGE or ctx.target.kind != "enemy":
		return
	var world: World = ctx.world
	if world.ref_variation(ctx.attacker, "ghost_tide") != "" and world.ref_variation(ctx.attacker, "ghostliness") != "":
		haunt(world, ctx.attacker, ctx.target, 1, float(ctx.tags.get("effect_power", 1.0)))


## Stacks of ghostliness, as strong and as long as the passive's level makes them; or what a dead star has made of them.
func haunt(world: World, source: Dictionary, target: Dictionary, stacks: int, share := 1.0) -> void:
	var own := world.ref_variation(source, "ghostliness")
	if own not in ["", "ghostliness"]:
		_dead_star.navij.marked(world, source, target, mini(stacks, InnatePack.GHOSTLY_STACKS), own)
		return
	var time := _ghostly(world, source, "time")
	var most := int(_ghostly(world, source, "stacks"))
	_pile(world, source, target, "ghostly", stacks, most, time, share * _ghostly(world, source, "resist") / InnatePack.GHOSTLY_RESIST)
	var magic := _ghostly(world, source, "magic")
	if magic > 0.0:
		_pile(world, source, target, "ghostly_magic", stacks, most, time, share * magic)
	var slow := roundi(_ghostly(world, source, "slow") * share)
	if slow > 0:
		var want := Effects.stacks(world, target, "ghostly") * slow
		_pile(world, source, target, "ghostly_slow", want, want, time, 1.0)


## A number of the passive "ghostliness" as the levels of `source` have it.
func _ghostly(world: World, source: Dictionary, name: String) -> float:
	var def: ItemDef = Content.items.ghostliness
	return def.value(name, maxi(world.ref_stacks(source, def.id, name), 1))


## `stacks` more of an effect of ghostliness, up to the `most` this hero piles. A full pile lasts anew.
func _pile(world: World, source: Dictionary, target: Dictionary, id: String, stacks: int, most: int, time: float,
		power: float) -> void:
	var have := Effects.stacks(world, target, id)
	# What is refreshed goes past apply(), so it is cut down here as an application is.
	var lasts := Effects.lasting(world, target, id, time)
	if most > have:
		Effects.apply(world, source, target, id, time, power, mini(stacks, most - have), "ghostliness")
	elif have > 0 and target.kind == "enemy":
		# No stack more, but a stronger hand still raises the whole pile (Effects.piled).
		world.enemies.add_effect(target.id, Effects.index_of(id), lasts, 0, power, world.encode_ref(source))
	else:
		Effects.prolong(world, target, id, lasts)


# --- Levels that work beside an ability ----------------------------------------

## What a strafe of any working leaves behind: the barrier and the faster run its levels bring.
func _on_ability_used(ctx: Dictionary) -> void:
	var def: AbilityDef = Content.abilities.get(ctx.ability)
	if def == null or def.root() != "dash" or ctx.caster.kind != "player":
		return
	var world: World = ctx.world
	var shield := def.at("dash_shield", world.ref_level(ctx.caster, def.id, "dash_shield"), 0.0)
	if shield > 0.0:
		# One dash's shield and no more: the next fills it up. One that finds no room adds nothing and renews nothing.
		var room := shield - Barriers.amount(world, ctx.caster, "any")
		if room > 0.0:
			Barriers.add(world, ctx.caster, room, "any", InnatePack.DASH_SHIELD_TIME)
	var want := roundi(def.at("dash_speed", world.ref_level(ctx.caster, def.id, "dash_speed"), 0.0) / InnatePack.DASH_HASTE_STEP)
	if want > 0:
		var more := want - Effects.stacks(world, ctx.caster, "dash_haste")
		if more > 0:
			Effects.apply(world, ctx.caster, ctx.caster, "dash_haste", -1.0, 1.0, more, "skill_dash")
		Effects.prolong(world, ctx.caster, "dash_haste", InnatePack.DASH_SPEED_TIME)


## A number of what the player has in place of an inborn skill, at its level; 0 without the skill or the number.
static func _skill_value(p: Player, root: String, name: String) -> float:
	var id := p.variation_of(root)
	if id == "":
		return 0.0
	return (Content.items[id] as ItemDef).value(name, maxi(p.item_level(id, name), 1))


## Whether the player is at a run: long enough on the move, or with the sprint key.
static func _on_the_run(p: Player) -> bool:
	var running := int(p.last_frame[5]) & NetConst.BTN_SPRINT != 0 \
		or float(p.motor["run_time"]) >= PlayerMotor.tuned(p.stats, "auto_run_delay") - 0.001
	return running and not bool(p.motor["crouching"]) and Vector2(p.velocity.x, p.velocity.z).length() > 1.0


## The armor of a run and of a slide: it takes its share off a blow armor stops, as more armor would.
func _on_damage_before(ctx: Dictionary) -> void:
	if ctx.target.kind != "player":
		return
	var p: Player = (ctx.world as World).players.get(ctx.target.id)
	if p == null:
		return
	var more := 0.0
	if _on_the_run(p):
		more = _skill_value(p, "skill_sprint", "armor_run")
	if p.motor["slide_vel"] != Vector3.ZERO:
		more += _skill_value(p, "skill_slide", "armor_slide")
	var type: DamageTypeDef = Content.damage_types.get(ctx.type)
	if more <= 0.0 or (type.defence if type else str(ctx.type)) not in ["armor", "physical"]:
		return
	var had := float(p.stats.get("armor", 0.0)) + p.armor_from_effects()
	ctx.amount *= (1.0 - StatBlock.armor_reduction(had + more)) / (1.0 - StatBlock.armor_reduction(had))


## The mana a run brings.
func _on_run_tick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	for p: Player in world.players.values():
		if p.alive and _on_the_run(p):
			var mana := _skill_value(p, "skill_sprint", "mana_run")
			if mana > 0.0:
				world.restore_mana({"kind": "player", "id": p.peer_id}, mana * float(ctx.delta), {}, "regen")


# --- Weapons -----------------------------------------------------------------
# use: server only (damage). play: clients only (animation, effects), see AbilityDef.play.

func _on_spear_hit(world: World, caster: Dictionary, body: Dictionary, hit: Dictionary) -> void:
	if body.kind == "enemy":
		var spear: AbilityDef = Content.abilities.spear_throw
		world.restore_mana(caster, spear.upgrade("mana_hit", world.ref_level(caster, spear.id, "mana_hit")))
	if float(hit.get("charge", 0.0)) >= 1.0 and int(hit.nth) == 0:
		_strike_spear(world, caster, body, hit.position)


## Ghost lightning bursts out of the body a fully charged spear has hit, and runs on from it like the hand's own. It does so
## even if the spear has killed that one.
func _strike_spear(world: World, caster: Dictionary, body: Dictionary, at: Vector3) -> void:
	var way := (at - world.ref_pos(caster)) * Vector3(1.0, 0.0, 1.0)
	var spear: AbilityDef = Content.abilities.spear_throw
	var chain := world.chain_bodies(caster, at, InnatePack.CHAIN_REACH, InnatePack.CHAIN_JUMPS, [body])
	world.push_event(["spear_bolt", at, way.normalized()])
	if world.ref_alive(body):
		# The spear has done the pushing; this is the lightning in the body.
		Combat.deal(world, caster, body, spear.upgrade("charged_damage", world.ref_level(caster, spear.id, "charged_damage")), "magical", 1.0,
			{"source": "spear_throw", "charged": true, "impact": CHAIN_IMPACT})
	_chain_bolt(world, caster, at, chain, spear.upgrade("chain_damage", world.ref_level(caster, spear.id, "chain_damage")), "spear_throw")


func _use_knives(world: World, caster: Dictionary, _stacks: int) -> void:
	_when_blade_lands(world, caster, KNIFE_COOLDOWN, func(p: Player, step: int) -> void:
		for body in world.melee_bodies(p, KNIFE_REACH, KNIFE_ANGLE):
			var tags := {"melee": true, "knife": true, "source": "arm_knives", "ability": "knife_combo"}
			if step == 2:
				tags["impact"] = KNIFE_FINISHER
			Combat.deal(world, caster, body, KNIFE_DAMAGE, "physical", 1.0, tags))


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
			{"source": "pistol", "ability": "pistol_shot"})


## Ghost lightning: it leaves the hand at the cast's release, aimed where the player looks at that moment, and runs on
## from the body it hits.
func _use_bolt(world: World, caster: Dictionary, level: int) -> void:
	var bolt: AbilityDef = Content.abilities.hand_bolt
	world.after(CastLayer.RELEASE, func() -> void:
		if not world.ref_alive(caster):
			return
		world.counters.shots += 1
		var aim := world.ref_aim(caster)
		var hit := world.shot_ray(caster, aim.origin, aim.dir, BOLT_RANGE, BOLT_WIDE)
		world.objects.strike_ray(world.players.get(caster.id), aim.origin, hit.position)
		# At the body: the bolt may have passed beside it.
		var struck: Vector3 = hit.position if hit.body.kind == "none" else world.ref_pos(hit.body)
		world.push_event(["bolt", caster.id, aim.origin, struck])
		if hit.body.kind == "none":
			return
		var jumps := int(bolt.upgrade("jumps", world.stat_level(caster, bolt.id, "jumps", level)))
		var chain := world.chain_bodies(caster, struck, bolt.upgrade("chain_reach", world.stat_level(caster, bolt.id, "chain_reach", level)), jumps, [hit.body])
		Combat.deal(world, caster, hit.body, bolt.upgrade("damage", world.stat_level(caster, bolt.id, "damage", level)), "magical", 1.0,
			{"source": "ghost_hand", "ability": "hand_bolt"})
		_chain_bolt(world, caster, struck, chain, bolt.upgrade("chain_damage", world.stat_level(caster, bolt.id, "chain_damage", level)), "ghost_hand", jumps))


## The bolt on its way through `bodies`: `damage` to each, and effects that fade along a chain of `jumps`.
func _chain_bolt(world: World, caster: Dictionary, from: Vector3, bodies: Array[Dictionary], damage: float,
		source: String, jumps: int = InnatePack.CHAIN_JUMPS) -> void:
	if bodies.is_empty():
		return
	var points: Array = [from]
	for body in bodies:
		points.append(world.ref_pos(body))
	world.push_event(["chain", points])
	for k in bodies.size():
		Combat.deal(world, caster, bodies[k], damage, "magical", 1.0,
			{"source": source, "chain": k + 1, "impact": CHAIN_IMPACT,
				"effect_power": lerpf(1.0, InnatePack.CHAIN_EFFECT, float(k + 1) / jumps)})


## The ghost grasp: the hand falls on the place the caster chose, and whoever is round it when it lands is in its fist.
func _use_grasp(world: World, caster: Dictionary, level: int) -> void:
	var grasp: AbilityDef = Content.abilities.ghost_grasp
	var at := world.zone_point(caster, GRASP_REACH)
	var radius := grasp.upgrade("radius", world.stat_level(caster, grasp.id, "radius", level))
	var time := grasp.upgrade("time", world.stat_level(caster, grasp.id, "time", level))
	var crush := grasp.upgrade("crush", world.stat_level(caster, grasp.id, "crush", level))
	world.push_event(["grasp", at, radius, time, at])
	world.after(GhostGrasp.FALL, func() -> void: _seize(world, caster, at, radius, time, crush))


## Everyone round `at` turns as ghostly as can be and is packed into the fist over it. A boss is too big for it, and
## a nest or a beacon stays where it was built. `crush`: what each of them takes, once, as the fist closes.
func _seize(world: World, caster: Dictionary, at: Vector3, radius: float, seconds: float, crush := 0.0) -> void:
	var enemies := world.enemies
	var caught: Array[int] = []
	var crushed: Array[int] = []
	for i in enemies.size:
		var way := enemies.body_at(i, at) - at if enemies.alive[i] == 1 and not enemies.spared(i) else Vector3.INF
		if Vector2(way.x, way.z).length() > radius or absf(way.y) > GRASP_REACH_Y:
			continue
		haunt(world, caster, {"kind": "enemy", "id": i}, InnatePack.GHOSTLY_MOST)
		crushed.append(world.encode_ref({"kind": "enemy", "id": i}))
		if enemies.movable(i):
			caught.append(i)
	var time := GhostGrasp.CLOSE + seconds
	if not caught.is_empty():
		world.push_event(["seized", at, caught.slice(0, GRASP_SHOWN).map(func(i: int) -> Vector3: return enemies.center_of(i))])
	for k in caught.size():
		var i := caught[k]
		# Spread evenly over a ball: along a spiral from its top to its bottom.
		var y := 1.0 - 2.0 * (k + 0.5) / caught.size()
		var place := Vector3(0.0, y, sqrt(1.0 - y * y)).rotated(Vector3.UP, k * 2.4) * GRASP_PACK
		var feet := at + Vector3.UP * GhostGrasp.HEIGHT + place - (enemies.center_of(i) - enemies.pos[i])
		feet.y = maxf(feet.y, world.level.height_at(feet.x, feet.z))
		enemies.hold(i, feet, time, GhostGrasp.CLOSE)
		Effects.apply(world, caster, {"kind": "enemy", "id": i}, "grasped", time, 1.0, 1, "ghost_grasp")
	if crush > 0.0 and not crushed.is_empty():
		world.after(GhostGrasp.CLOSE, func() -> void:
			for code in crushed:
				var body := world.decode_ref(code)
				if world.ref_alive(body):
					Combat.deal(world, caster, body, crush, "magical", 0.0,
						{"source": "ghost_grasp", "ability": "ghost_grasp", "impact": CHAIN_IMPACT}))


## The spear flies on through whoever is in the fist, to reach them all.
func _on_projectile_hit(ctx: Dictionary) -> void:
	if ctx.projectile == "spear" and ctx.target.kind == "enemy" and Effects.stacks(ctx.world, ctx.target, "grasped") > 0:
		ctx.fly_on = true


func _play_grasp(p: Player) -> void:
	p.play_cast()


func _play_knives(p: Player) -> void:
	p.play_swing(KNIFE_COOLDOWN, KNIFE_REACH, KNIFE_ANGLE, "hit")


func _play_pistol(p: Player) -> void:
	if p.is_local:  # the others draw the server's "shot"
		p.world.fx_shot(p, PISTOL_RANGE)


func _can_bolt(p: Player, _stacks: int) -> bool:
	return not Abilities.throwing(p.ability_state)


func _play_bolt(p: Player) -> void:
	p.play_cast()
	if p.is_local:  # the others draw the server's "bolt"
		# A tween of the player's own, not a timer: it goes with the player when the world is left.
		var release := p.create_tween()
		release.tween_interval(CastLayer.RELEASE)
		release.tween_callback(func() -> void:
			if p.alive:
				p.world.fx_bolt(p, BOLT_RANGE, BOLT_WIDE))


## A level makes it faster, not longer: he has to land as long after the push as his animation does.
func _predict_dash(motor: Dictionary, frame: Array, _stats: Dictionary, level: int) -> void:
	var speed := (Content.abilities.dash as AbilityDef).upgrade("distance",
		Abilities.predicted_level("dash", "distance", level)) / DASH_TIME
	PlayerMotor.burst(motor, PlayerMotor.move_direction(frame), speed, DASH_TIME, true, DASH_WINDUP)
	InnatePack.predict_dash_haste(motor, "dash", level)


func _play_dash(p: Player) -> void:
	p.play_dash()


func _predict_knives(motor: Dictionary, _frame: Array, _stats: Dictionary, _stacks: int) -> void:
	PlayerMotor.next_blow(motor, 3)
