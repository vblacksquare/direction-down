extends RefCounted
## The first planet's boss, the planet guardian: its attacks, the items that carry them (one set per phase,
## so another enemy given one fights that way too) and the enemy itself. Registered like any mod's content.
## Numbers are placeholders until balancing.

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_attacks()
	_items()
	_guardian()


## Made by tools/sounds/make_sounds.py.
func _sounds() -> void:
	var roars := ["sounds/boss/boss_roar_01.wav", "sounds/boss/boss_roar_02.wav", "sounds/boss/boss_roar_03.wav"]
	var slams := ["sounds/boss/boss_slam_01.wav", "sounds/boss/boss_slam_02.wav", "sounds/boss/boss_slam_03.wav"]
	api.sound({"id": "boss_warning", "files": ["sounds/boss/boss_warning_01.wav"], "volume_db": -2.5,
		"pitch_random": 0.0, "max_voices": 3, "min_interval": 0.1, "priority": 1, "max_distance": 80.0})
	api.sound({"id": "boss_roar", "files": roars, "volume_db": -1.0, "pitch_random": 0.05, "priority": 1})
	api.sound({"id": "boss_slam", "files": slams, "volume_db": 1.0, "max_voices": 3,
		"min_interval": 0.1, "priority": 1, "max_distance": 80.0})
	api.sound({"id": "boss_death", "files": ["sounds/boss/boss_death_01.wav"], "volume_db": 0.0, "pitch_random": 0.0,
		"priority": 1, "max_distance": 150.0})


func _attacks() -> void:
	var warn := {"warn_sound": "boss_warning", "hit_sound": "boss_slam", "mark": "crater"}
	var attack := func(d: Dictionary) -> void:
		d.merge(warn)
		api.enemy_attack(d)
	# The blow it arrives with.
	attack.call({"id": "guardian_arrival", "anim": "arrival", "shape": "circle", "radius": 6.0, "damage": 20.0, "windup": 2.5})
	# Phase 1: a cone in front, a shockwave to jump over, rocks on every player, and a leap after those who
	# keep away.
	attack.call({"id": "guardian_slam", "anim": "slam", "shape": "cone", "reach": 9.0, "angle": 45.0, "damage": 35.0,
		"windup": 1.1, "cooldown": 6.0, "max_range": 9.0})
	attack.call({"id": "guardian_stomp", "anim": "stomp", "shape": "circle", "radius": 9.0, "height": 0.8, "damage": 28.0,
		"windup": 1.3, "cooldown": 9.0, "max_range": 10.0})
	attack.call({"id": "guardian_quake", "anim": "quake", "shape": "circle", "at": "players", "count": 8, "radius": 3.0,
		"damage": 25.0, "windup": 1.4, "cooldown": 11.0, "max_range": 60.0})
	attack.call({"id": "guardian_leap", "anim": "leap", "shape": "leap", "radius": 5.0, "damage": 30.0, "windup": 1.2,
		"cooldown": 8.0, "min_range": 12.0, "max_range": 80.0})
	# Phase 2: waves of spiders and wisps.
	attack.call({"id": "guardian_brood", "anim": "summon", "shape": "summon", "summon": {"spider": 5, "wisp": 2},
		"windup": 2.0, "cooldown": 22.0, "max_range": 80.0})
	# Phase 3: beams sweeping the arena, to be jumped over.
	attack.call({"id": "guardian_beams", "anim": "beams", "shape": "beams", "count": 3, "length": 30.0, "width": 1.2,
		"spin": 35.0, "duration": 6.0, "damage": 22.0, "damage_type": "magical", "windup": 1.8,
		"cooldown": 18.0, "max_range": 80.0})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "guardian_fists",
		"enemy_attacks": ["guardian_slam", "guardian_stomp", "guardian_quake", "guardian_leap"]})
	item.call({"id": "guardian_brood", "enemy_attacks": ["guardian_brood"]})
	item.call({"id": "guardian_rage", "stats": {"move_speed_pct": 40.0, "attack_speed_pct": 50.0}})
	item.call({"id": "guardian_eye", "enemy_attacks": ["guardian_beams"]})


func _guardian() -> void:
	api.enemy({
		"id": "planet_guardian",
		"tracks": "guardian_track",
		"health": 3000.0,
		"speed": 3.0,
		"damage": 20.0,
		"attack_range": 3.8,
		"attack_cooldown": 2.0,
		"radius": 2.0,
		"height": 5.5,
		"cost": 0.0,
		"weight": 0.0,
		"gold": 200.0,
		"control_resist": 80.0,
		"color": Color(1.0, 0.35, 0.2),
		# tools/blender/guardian.py; it stands as tall as modelled.
		"model": "models/guardian.glb",
		"death_sound": "boss_death",
		"boss": {
			"phases": [
				{"below": 1.0, "items": {"guardian_fists": 1}, "name_key": "BOSS_PHASE_GUARD"},
				{"below": 0.65, "items": {"guardian_brood": 1}, "name_key": "BOSS_PHASE_BROOD"},
				{"below": 0.3, "items": {"guardian_rage": 1, "guardian_eye": 1}, "name_key": "BOSS_PHASE_RAGE"},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 0.5,
			"arrival": "guardian_arrival",
			"director_rate": 0.25,
			# The numbers of the way off the planet: the rules evacuation_*.
			"finale": "evacuation",
		},
	})
