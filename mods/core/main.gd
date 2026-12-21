extends ModBase
## Base game content. Registered exactly like a user mod: it is also the reference example.

const KNIFE_KILL_MANA := 5.0


func _mod_init() -> void:
	_register_stats()
	_register_rarities()
	_register_items()
	_register_enemies()
	# Character passive: knife kills restore a bit of mana.
	api.on("enemy.killed", _on_enemy_killed)


func _register_stats() -> void:
	api.stat({"id": "max_health", "default": 100.0, "min": 1.0})
	api.stat({"id": "health_regen", "default": 1.0})
	api.stat({"id": "max_mana", "default": 50.0, "min": 0.0})
	api.stat({"id": "mana_regen", "default": 1.0})
	api.stat({"id": "armor", "default": 0.0})
	api.stat({"id": "magic_resist", "default": 0.0, "max": 90.0, "percent": true})
	# Defensive caps are placeholders until balancing (spec section 18).
	api.stat({"id": "evasion", "default": 0.0, "min": 0.0, "max": 75.0, "percent": true})
	# No cap: above 100% the attack crits twice.
	api.stat({"id": "crit_chance", "default": 0.0, "min": 0.0, "percent": true})
	api.stat({"id": "crit_mult", "default": 2.0, "min": 1.0})
	api.stat({"id": "lifesteal", "default": 0.0, "min": 0.0, "percent": true})
	api.stat({"id": "damage_pct", "default": 0.0, "min": -90.0, "percent": true})
	api.stat({"id": "move_speed", "default": 5.0, "min": 0.0})
	api.stat({"id": "move_speed_pct", "default": 0.0, "min": -90.0, "percent": true})
	# > 0 unlocks sprinting; the base character can only walk.
	api.stat({"id": "sprint", "default": 0.0, "min": 0.0})
	api.stat({"id": "extra_jumps", "default": 0.0, "min": 0.0})


func _register_rarities() -> void:
	api.rarity({"id": "white", "color": Color(0.92, 0.92, 0.95), "weight": 80.0})
	api.rarity({"id": "green", "color": Color(0.35, 1.0, 0.45), "weight": 18.0})
	api.rarity({"id": "red", "color": Color(1.0, 0.3, 0.35), "weight": 2.0})
	api.rarity({"id": "yellow", "color": Color(1.0, 0.85, 0.25), "weight": 0.0})


func _register_items() -> void:
	api.item({"id": "leg_servos", "rarity": "white", "stats": {"sprint": 1.0, "move_speed_pct": 15.0}})
	api.item({"id": "jump_implant", "rarity": "white", "stats": {"extra_jumps": 1.0}})
	api.item({"id": "armor_plate", "rarity": "white", "stats": {"armor": 10.0}})
	api.item({"id": "nanobots", "rarity": "white", "stats": {"health_regen": 1.0}})
	api.item({"id": "targeting_module", "rarity": "white", "stats": {"crit_chance": 10.0}})
	api.item({"id": "blood_circuit", "rarity": "red", "stats": {"lifesteal": 10.0}})


func _register_enemies() -> void:
	api.enemy({
		"id": "crawler",
		"health": 40.0,
		"speed": 6.0,
		"damage": 6.0,
		"attack_range": 1.5,
		"attack_cooldown": 0.9,
		"radius": 0.45,
		"height": 0.6,
		"cost": 6.0,
		"gold": 5.0,
		"color": Color(0.45, 1.0, 0.2),
	})


func _on_enemy_killed(ctx: Dictionary) -> void:
	if not ctx.tags.get("knife", false):
		return
	var attacker: Dictionary = ctx.attacker
	if attacker.kind == "player":
		var world: World = ctx.world
		world.restore_mana(attacker, KNIFE_KILL_MANA)
