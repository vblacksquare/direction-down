extends RefCounted
## A boss of the tests that walks up to its target, with what the Rotten Tree grew out of: two swings of its arms, a blow
## with a wave, vines that throw, three lumps thrown at whoever is out of reach, and chains from one to the next. What is
## checked on it (BossMind, the shape "volley") is there for every boss, whatever becomes of the game's own.
## Load after the mods and before the World is made. Its ids are its own (walker*).

const ID := "walker"


static func install() -> void:
	var info := ModInfo.new()
	info.id = "test"
	info.dir = "res://mods/core"
	var api := ModApi.new(info)
	api.projectile({"id": "walker_clod", "speed": 27.0, "gravity": 7.0, "radius": 0.55, "life": 6.0, "splash_radius": 1.6,
		"color": Color(0.3, 0.27, 0.2), "shape": "rock", "glow": 0.0, "hit_sound": "boulder_impact", "mark": "crater"})
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "boss_warning", "hit_sound": "boss_slam", "mark": "crater", "shove": true})
		api.enemy_attack(d)
	attack.call({"id": "walker_arrival", "shape": "circle", "radius": 6.0, "damage": 20.0, "windup": 3.6, "recover": 1.6})
	for side: String in ["right", "left"]:
		attack.call({"id": "walker_swipe_" + side, "shape": "cone", "reach": 8.5, "angle": 75.0, "damage": 25.0,
			"windup": 0.95, "recover": 0.75, "cooldown": 3.0, "max_range": 7.0, "knock": 14.0, "knock_up": 7.0})
	attack.call({"id": "walker_slam", "shape": "wave", "reach": 4.2, "radius": 4.5, "damage": 32.0, "wave_damage": 22.0,
		"length": 20.0, "width": 1.2, "height": 0.8, "duration": 1.5, "windup": 1.35, "recover": 0.7, "cooldown": 8.0,
		"max_range": 14.0, "knock": 15.0, "knock_up": 8.0})
	attack.call({"id": "walker_throw", "shape": "circle", "radius": 3.0, "damage": 8.0, "windup": 0.9, "recover": 0.6,
		"knock": 12.0, "knock_up": 6.0})
	attack.call({"id": "walker_vines", "shape": "vines", "radius": 24.0, "count": 3, "duration": 1.8,
		"summon": {"spider": 2}, "throws": "walker_throw", "windup": 1.5, "recover": 0.7, "cooldown": 14.0, "min_range": 5.0,
		"max_range": 60.0, "shove": false})
	attack.call({"id": "walker_spit", "shape": "volley", "projectile": "walker_clod", "salvos": [3], "spread": 7.0,
		"muzzle": Vector3(0.0, 4.9, -3.9), "damage": 10.0, "windup": 1.25, "recover": 0.95, "cooldown": 6.0, "min_range": 9.0,
		"max_range": 70.0, "knock": 11.0, "knock_up": 5.0, "shove": false, "moves": 0.75})
	api.item({"id": "walker_limbs", "rarity": "yellow", "hidden": true,
		"enemy_attacks": ["walker_swipe_right", "walker_swipe_left", "walker_slam", "walker_spit", "walker_vines"]})
	api.enemy({"id": ID, "health": 3850.0, "speed": 2.7, "behavior": _walk, "attack_range": 4.0, "radius": 2.4, "height": 10.6,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0}, "cost": 0.0, "weight": 0.0, "control_resist": 80.0,
		"warband": false, "color": Color(0.35, 0.42, 0.36), "model": "models/golem.glb",
		"boss": {"planets": ["nowhere"], "arrival": "walker_arrival",
			"phases": [{"below": 1.0, "items": {"walker_limbs": 1}}],
			"chains": {"walker_swipe_right": ["walker_swipe_left", "walker_slam"],
				"walker_swipe_left": ["walker_swipe_right", "walker_slam"],
				"walker_vines": ["walker_spit", "walker_slam"],
				"walker_spit": ["walker_vines", "walker_slam"]}}})


static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true
