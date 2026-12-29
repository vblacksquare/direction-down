extends RefCounted
## The first planet's boss, the Rotten Tree: a treant four and a half golems tall. Its attacks, the items that carry them (so another
## enemy given one fights that way too) and the enemy itself. Registered like any mod's content.
## Whatever it hits is flung far away; its own kind too, but that does not hurt them. It has a single phase.
## Health and blows are counted in docs/rebalance/bosses.md.

const TreantFx := preload("treant_fx.gd")

## Its maw as it spits, metres from its feet (the socket "spit" of its model).
const SPIT_FROM := Vector3(0.0, 4.9, -3.9)

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_projectiles()
	_attacks()
	_items()
	_treant()
	TreantFx.register(api)


## Made by tools/sounds/make_sounds.py.
func _sounds() -> void:
	var roars := ["sounds/boss/boss_roar_01.wav", "sounds/boss/boss_roar_02.wav", "sounds/boss/boss_roar_03.wav"]
	var slams := ["sounds/boss/boss_slam_01.wav", "sounds/boss/boss_slam_02.wav", "sounds/boss/boss_slam_03.wav"]
	# What is coming: the call of a boss, then a cue of its own for each kind of attack, so that it can be learnt.
	api.sound({"id": "boss_call", "subtitle": "CAPTION_BOSS_CALL", "files": ["sounds/boss/boss_call_01.wav", "sounds/boss/boss_call_02.wav"],
		"volume_db": -0.5, "pitch_random": 0.02, "max_voices": 1, "priority": 1, "max_distance": 200.0})
	var blows := ["sounds/boss/boss_warning_01.wav", "sounds/boss/boss_warning_02.wav", "sounds/boss/boss_warning_03.wav"]
	api.sound({"id": "boss_warning", "subtitle": "CAPTION_BOSS_WARNING", "files": blows, "volume_db": 1.5,
		"pitch_random": 0.03, "max_voices": 3, "min_interval": 0.1, "priority": 1, "max_distance": 80.0})
	api.sound({"id": "treant_warn_wave", "subtitle": "CAPTION_TREANT_WAVE", "files": ["sounds/boss/treant_warn_wave_01.wav",
		"sounds/boss/treant_warn_wave_02.wav"], "volume_db": 3.5, "pitch_random": 0.02, "max_voices": 2, "min_interval": 0.1,
		"priority": 1, "max_distance": 90.0})
	api.sound({"id": "treant_warn_vines", "subtitle": "CAPTION_TREANT_VINES", "files": ["sounds/boss/treant_warn_vines_01.wav",
		"sounds/boss/treant_warn_vines_02.wav"], "volume_db": 0.0, "pitch_random": 0.03, "max_voices": 2, "min_interval": 0.1,
		"priority": 1, "max_distance": 90.0})
	api.sound({"id": "treant_warn_spit", "subtitle": "CAPTION_TREANT_SPIT", "files": ["sounds/boss/treant_warn_spit_01.wav",
		"sounds/boss/treant_warn_spit_02.wav"], "volume_db": 1.0, "pitch_random": 0.03, "max_voices": 2, "min_interval": 0.1,
		"priority": 1, "max_distance": 110.0})
	api.sound({"id": "treant_spit", "files": ["sounds/boss/treant_spit_01.wav", "sounds/boss/treant_spit_02.wav",
		"sounds/boss/treant_spit_03.wav"], "volume_db": 0.0, "pitch_random": 0.05, "max_voices": 2, "min_interval": 0.1,
		"priority": 1, "max_distance": 110.0})
	api.sound({"id": "boss_roar", "subtitle": "CAPTION_BOSS_ROAR", "files": roars, "volume_db": -1.0, "pitch_random": 0.05, "priority": 1})
	api.sound({"id": "boss_slam", "subtitle": "CAPTION_BOSS_SLAM", "files": slams, "volume_db": 1.0, "max_voices": 3,
		"min_interval": 0.1, "priority": 1, "max_distance": 80.0})
	api.sound({"id": "boss_death", "files": ["sounds/boss/boss_death_01.wav"], "volume_db": 0.0, "pitch_random": 0.0,
		"priority": 1, "max_distance": 150.0})
	var swings := ["sounds/boss/treant_swing_01.wav", "sounds/boss/treant_swing_02.wav", "sounds/boss/treant_swing_03.wav"]
	api.sound({"id": "treant_swing", "subtitle": "CAPTION_BOSS_SWING", "files": swings, "volume_db": 0.0, "pitch_random": 0.05, "max_voices": 2,
		"min_interval": 0.1, "priority": 1, "max_distance": 80.0})
	api.sound({"id": "treant_vines", "subtitle": "CAPTION_VINES", "files": ["sounds/boss/treant_vines_01.wav", "sounds/boss/treant_vines_02.wav"],
		"volume_db": 0.0, "pitch_random": 0.04, "max_voices": 2, "min_interval": 0.1, "priority": 1, "max_distance": 90.0})
	# The Rotten Tree itself (tools/sounds/recorded.py): [id, files, subtitle, volume, voices, how far it carries].
	for own: Array in [["step", 3, "", -1.0, 3, 90.0], ["creak", 3, "", 1.0, 2, 90.0],
			["rumble", 2, "CAPTION_TREANT_RUMBLE", 1.0, 2, 320.0], ["erupt", 3, "", 1.5, 4, 220.0],
			["ridge", 2, "", 0.5, 2, 110.0], ["roar", 3, "CAPTION_BOSS_ROAR", 0.5, 2, 320.0],
			["roar_wounded", 2, "CAPTION_BOSS_ROAR", 1.0, 2, 320.0]]:
		var files: Array = []
		for i in int(own[1]):
			files.append("sounds/boss/treant_%s_%02d.wav" % [own[0], i + 1])
		var sound := {"id": "treant_" + str(own[0]), "files": files, "volume_db": own[3], "pitch_random": 0.04,
			"max_voices": own[4], "min_interval": 0.06, "priority": 1, "max_distance": own[5]}
		if own[2] != "":
			sound.subtitle = own[2]
		api.sound(sound)


## Rotten wood and wet earth out of its trunk: a lump of it bursts where it hits.
func _projectiles() -> void:
	api.projectile({"id": "treant_clod", "speed": 27.0, "gravity": 7.0, "radius": 0.55, "life": 6.0, "splash_radius": 1.6,
		"color": Color(0.3, 0.27, 0.2), "shape": "rock", "glow": 0.0, "hit_sound": "boulder_impact", "mark": "crater"})


## Windups and recoveries are those of its clips (tools/blender/treant_anim.py).
func _attacks() -> void:
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "boss_warning", "hit_sound": "boss_slam", "mark": "crater", "shove": true})
		api.enemy_attack(d)
	# The blow it arrives with.
	attack.call({"id": "treant_arrival", "anim": "arrival", "shape": "circle", "radius": 6.0, "damage": 20.0,
		"windup": 3.6, "recover": 1.6, "knock": 14.0, "knock_up": 8.0, "warn_sound": "boss_call", "hit_sound": "treant_erupt",
		"warn_view": TreantFx.emerge, "strike_view": TreantFx.arrival})
	# The common blow: an arm swept wide in front of it, the right one or the left.
	for side: String in ["right", "left"]:
		attack.call({"id": "treant_swipe_" + side, "anim": "swipe_" + side, "shape": "cone", "reach": 8.5, "angle": 75.0,
			"damage": 25.0, "windup": 0.95, "recover": 0.75, "cooldown": 3.0, "max_range": 7.0, "knock": 14.0,
			"knock_up": 7.0, "hit_sound": "treant_swing", "mark": "", "warn_view": TreantFx.gather,
			"strike_view": TreantFx.swipe})
	# Both fists on the ground, and a wave running out from there, to be jumped over.
	attack.call({"id": "treant_slam", "anim": "slam", "shape": "wave", "reach": 4.2, "radius": 4.5, "damage": 32.0,
		"wave_damage": 22.0, "length": 20.0, "width": 1.2, "height": 0.8, "duration": 1.5, "windup": 1.35, "recover": 0.7,
		"cooldown": 8.0, "max_range": 14.0, "knock": 15.0, "knock_up": 8.0, "warn_sound": "treant_warn_wave",
		"warn_view": TreantFx.gather, "strike_view": TreantFx.slam, "wave_view": TreantFx.ridge})
	# Vines seize those of its kind that are near, or pull spiders out of the ground, and throw them one by one.
	attack.call({"id": "treant_vines", "anim": "vines", "shape": "vines", "radius": 24.0, "count": 3, "duration": 1.8,
		"summon": {"spider": 2}, "throws": "treant_throw", "windup": 1.5, "recover": 0.7, "cooldown": 14.0, "min_range": 5.0,
		"max_range": 60.0, "hit_sound": "treant_vines", "mark": "", "shove": false, "warn_sound": "treant_warn_vines",
		"warn_view": TreantFx.gather, "strike_view": TreantFx.rooting})
	# For whoever its arms do not reach, up in the air or far off: three lumps side by side out of its maw, thrown ahead of
	# one who moves.
	attack.call({"id": "treant_spit", "anim": "spit", "shape": "volley", "projectile": "treant_clod", "salvos": [3],
		"spread": 7.0, "muzzle": SPIT_FROM, "damage": 10.0, "windup": 1.25, "recover": 0.95, "cooldown": 6.0, "min_range": 9.0,
		"max_range": 70.0, "knock": 11.0, "knock_up": 5.0, "hit_sound": "treant_spit", "mark": "", "shove": false,
		"warn_sound": "treant_warn_spit", "warn_view": TreantFx.gather})
	attack.call({"id": "treant_throw", "shape": "circle", "radius": 3.0, "damage": 8.0, "windup": 0.9, "recover": 0.6,
		"knock": 12.0, "knock_up": 6.0, "warn_sound": ""})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "treant_limbs", "enemy_attacks": ["treant_swipe_right", "treant_swipe_left", "treant_slam", "treant_spit"]})
	item.call({"id": "treant_vines", "enemy_attacks": ["treant_vines"]})


func _treant() -> void:
	api.enemy({
		"id": "rotten_treant",
		"tracks": "treant_track",
		"health": 3850.0,
		"speed": 2.7,
		"behavior": _walk,
		"attack_range": 4.0,  # how near it comes
		"radius": 2.4,
		"height": 10.6,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 200.0,
		"control_resist": 80.0,
		"color": Color(0.35, 0.42, 0.36),
		# tools/blender/treant.py, made as tall as `height`.
		"model": "models/treant.glb",
		"death_sound": "boss_death",
		"death_view": TreantFx.dies,
		# Worn down it tears further open and stands worse (the "@2" and "@3" clips), and the light in it grows.
		"bearings": [0.66, 0.33],
		"charge": {"rest": [0.4, 1.2, 2.2], "peak": 3.2},
		"boss": {
			# Slow, long arms, and the forest obeys it: it drives the hero together with roots and slams.
			"nature": {"extra": ["warband_roots", "warband_boulders"], "stance": 5.0,
				"chains": {"warband_roots": ["treant_slam", "treant_vines"], "treant_vines": ["warband_roots", "treant_slam"],
					"treant_slam": ["treant_swipe_left", "treant_swipe_right"], "treant_swipe_right": ["treant_swipe_left", "treant_slam"],
					"treant_swipe_left": ["treant_slam", "warband_roots"]},
				"against": {
					# The thrown ones come between him and his spear.
					"navij": {"treant_vines": 1.3, "treant_slam": 1.15},
					"hex": {"warband_roots": 1.35, "warband_boulders": 1.3},
					"ruda": {"warband_boulders": 1.4, "treant_vines": 0.8}}},
			# It stays the first planet's, though the last city borrows it.
			"default": true,
			"phases": [{"below": 1.0, "items": {"treant_limbs": 1, "treant_vines": 1}}],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"treant_swipe_right": ["treant_swipe_left", "treant_slam"],
				"treant_swipe_left": ["treant_swipe_right", "treant_slam"],
				"treant_vines": ["treant_slam", "treant_spit"],
				"treant_spit": ["treant_vines", "treant_slam"],
			},
			"arrival": "treant_arrival",
			"call": "boss_call",
			"roar": "treant_roar",
			"director_rate": 0.15,
			# The numbers of the way off the planet: the rules evacuation_*.
			"finale": "evacuation",
		},
	})


## It only walks up to its target: every blow of its is one of the attacks above, shown before it lands.
static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true
