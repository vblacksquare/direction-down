extends RefCounted
## A boss of the tests: three phases, and every shape of attack the game's own boss does without (cone, circles, leap,
## summon, beams), so that what mods may build on stays checked. Takes the place of the game's boss.
## Load after the mods and before the World is made. install(false) adds it beside the game's bosses instead.
## Its ids are its own (test_*): the game's bosses may rename theirs as they please.

var api: ModApi


static func install(replaces: bool = true) -> void:
	var info := ModInfo.new()
	info.id = "test"
	info.dir = "res://mods/core"
	if replaces:
		Content.enemies.erase("rotten_treant")
	var it := new()
	it.api = ModApi.new(info)
	it._attacks()
	it._items()
	it._boss()


func _attacks() -> void:
	var warn := {"warn_sound": "boss_warning", "hit_sound": "boss_slam", "mark": "crater"}
	var attack := func(d: Dictionary) -> void:
		d.merge(warn)
		api.enemy_attack(d)
	# The blow it arrives with.
	attack.call({"id": "test_arrival", "anim": "arrival", "shape": "circle", "radius": 6.0, "damage": 20.0, "windup": 2.5})
	# Phase 1: a cone in front, a shockwave to jump over, rocks on every player, and a leap after those who
	# keep away.
	attack.call({"id": "test_slam", "anim": "slam", "shape": "cone", "reach": 9.0, "angle": 45.0, "damage": 35.0,
		"windup": 1.1, "cooldown": 6.0, "max_range": 9.0})
	attack.call({"id": "test_stomp", "anim": "stomp", "shape": "circle", "radius": 9.0, "height": 0.8, "damage": 28.0,
		"windup": 1.3, "cooldown": 9.0, "max_range": 10.0})
	attack.call({"id": "test_quake", "anim": "quake", "shape": "circle", "at": "players", "count": 8, "radius": 3.0,
		"damage": 25.0, "windup": 1.4, "cooldown": 11.0, "max_range": 60.0})
	attack.call({"id": "test_leap", "anim": "leap", "shape": "leap", "radius": 5.0, "damage": 30.0, "windup": 1.2,
		"cooldown": 8.0, "min_range": 12.0, "max_range": 80.0})
	# Phase 2: waves of spiders and wisps.
	attack.call({"id": "test_brood", "anim": "summon", "shape": "summon", "summon": {"spider": 5, "wisp": 2},
		"windup": 2.0, "cooldown": 22.0, "max_range": 80.0})
	# Phase 3: beams sweeping the arena, to be jumped over.
	attack.call({"id": "test_beams", "anim": "beams", "shape": "beams", "count": 3, "length": 30.0, "width": 1.2,
		"spin": 35.0, "duration": 6.0, "damage": 22.0, "damage_type": "magical", "windup": 1.8,
		"cooldown": 18.0, "max_range": 80.0})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "test_fists",
		"enemy_attacks": ["test_slam", "test_stomp", "test_quake", "test_leap"]})
	item.call({"id": "test_brood", "enemy_attacks": ["test_brood"]})
	item.call({"id": "test_rage", "stats": {"move_speed_pct": 40.0, "attack_speed_pct": 50.0}})
	item.call({"id": "test_eye", "enemy_attacks": ["test_beams"]})


func _boss() -> void:
	api.enemy({
		"id": "test_boss",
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
		"model": "models/golem.glb",
		"death_sound": "boss_death",
		"boss": {
			"phases": [
				{"below": 1.0, "items": {"test_fists": 1}},
				{"below": 0.65, "items": {"test_brood": 1}},
				{"below": 0.3, "items": {"test_rage": 1, "test_eye": 1}},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 0.5,
			"arrival": "test_arrival",
			"director_rate": 0.25,
			# The numbers of the way off the planet: the rules evacuation_*.
			"finale": "evacuation",
		},
	})
