extends ModBase
## Base game content. Registered exactly like a user mod: it is also the reference example.

const KNIFE_KILL_MANA := 5.0

const DASH_SPEED := 30.0
const DASH_TIME := 0.18
const SLIDE_SPEED := 12.0
const SLIDE_TIME := 0.7
const SLIDE_TIME_PER_COPY := 0.25
const IGNITE_CHANCE_PER_COPY := 0.1
const IGNITE_POWER_PER_COPY := 0.1
const ARC_CHANCE := 0.15
const ARC_TARGETS := 3
const ARC_TARGETS_PER_COPY := 2
const ARC_DAMAGE := 10.0
const ARC_RANGE := 10.0


func _mod_init() -> void:
	_register_stats()
	_register_rarities()
	_register_effects()
	_register_abilities()
	_register_items()
	_register_projectiles()
	_register_enemies()
	# Character passive: knife kills restore a bit of mana.
	api.on("enemy.killed", _on_enemy_killed)
	api.on("damage.after", _on_hit)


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
	api.stat({"id": "control_resist", "default": 0.0, "min": 0.0, "max": 100.0, "percent": true})


## Strengths are per stack and are placeholders until balancing.
func _register_effects() -> void:
	api.effect({"id": "burn", "color": Color(1.0, 0.42, 0.05), "priority": 50, "duration": 3.0,
		"max_stacks": 5, "damage_per_second": 4.0, "damage_type": "magical"})
	api.effect({"id": "poison", "color": Color(0.75, 0.15, 0.9), "priority": 40, "duration": 5.0,
		"max_stacks": 10, "damage_per_second": 2.0, "damage_type": "magical"})
	api.effect({"id": "bleed", "color": Color(0.8, 0.02, 0.1), "priority": 30, "duration": 4.0,
		"max_stacks": 5, "damage_per_second": 3.0, "damage_type": "pure"})
	api.effect({"id": "slow", "color": Color(0.15, 0.3, 1.0), "priority": 20, "duration": 2.0,
		"max_stacks": 3, "control": true, "move_speed_pct": -20.0, "attack_speed_pct": -15.0})
	api.effect({"id": "freeze", "color": Color(0.5, 0.95, 1.0), "priority": 70, "duration": 1.5,
		"control": true, "stuns": true})
	api.effect({"id": "stun", "color": Color(1.0, 0.95, 0.3), "priority": 60, "duration": 1.0,
		"control": true, "stuns": true})
	api.effect({"id": "armor_break", "color": Color(0.55, 0.55, 0.65), "priority": 10, "duration": 4.0,
		"max_stacks": 5, "armor": -4.0})


func _register_abilities() -> void:
	api.ability({"id": "dash", "mana_cost": 10.0, "cooldown": 3.0, "charges_per_extra_copy": 1,
		"color": Color(0.2, 0.95, 1.0), "predict": _predict_dash})
	api.ability({"id": "slide", "mana_cost": 8.0, "cooldown": 5.0,
		"color": Color(0.7, 0.5, 1.0), "predict": _predict_slide})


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
	# Active abilities are for players only: enemies don't have the AI to use them yet.
	api.item({"id": "dash_accelerator", "rarity": "green", "ability": "dash", "enemy_allowed": false})
	api.item({"id": "knee_pads", "rarity": "green", "ability": "slide", "enemy_allowed": false})
	api.item({"id": "incendiary_rounds", "rarity": "green"})
	api.item({"id": "chain_discharger", "rarity": "red"})
	api.item({"id": "blood_circuit", "rarity": "red", "stats": {"lifesteal": 10.0}})


## Enemy shots. Strengths are placeholders until balancing.
func _register_projectiles() -> void:
	# Lobbed acid: bursts where it lands and poisons everyone in the puddle.
	api.projectile({"id": "acid", "speed": 15.0, "gravity": 14.0, "radius": 0.25, "life": 4.0,
		"damage_type": "physical", "splash_radius": 1.6, "effect": "poison", "effect_stacks": 2,
		"color": Color(0.6, 1.0, 0.15)})
	# Straight energy bolt: fast, single target, magical.
	api.projectile({"id": "energy_bolt", "speed": 24.0, "radius": 0.18, "life": 2.5,
		"damage_type": "magical", "color": Color(1.0, 0.5, 0.15)})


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
	# Fauna, ranged: slow, keeps its distance and lobs poisonous acid.
	api.enemy({
		"id": "spitter",
		"health": 60.0,
		"speed": 3.0,
		"damage": 9.0,
		"attack_range": 20.0,
		"preferred_range": 13.0,
		"attack_cooldown": 2.4,
		"projectile": "acid",
		"spread": 3.0,
		"radius": 0.6,
		"height": 0.9,
		"cost": 12.0,
		"gold": 9.0,
		"weight": 0.6,
		"color": Color(0.95, 0.9, 0.2),
	})
	# Native army, flying: shows up as difficulty grows, hovers out of knife reach and shoots.
	api.enemy({
		"id": "drone",
		"health": 45.0,
		"speed": 5.5,
		"damage": 7.0,
		"attack_range": 26.0,
		"preferred_range": 15.0,
		"attack_cooldown": 1.6,
		"projectile": "energy_bolt",
		"spread": 2.0,
		"fly_height": 4.5,
		"radius": 0.5,
		"height": 0.5,
		"cost": 16.0,
		"gold": 12.0,
		"min_difficulty": 2.0,
		"weight": 0.5,
		"color": Color(1.0, 0.5, 0.15),
	})


func _on_enemy_killed(ctx: Dictionary) -> void:
	if not ctx.tags.get("knife", false):
		return
	var attacker: Dictionary = ctx.attacker
	if attacker.kind == "player":
		var world: World = ctx.world
		world.restore_mana(attacker, KNIFE_KILL_MANA)


func _predict_dash(motor: Dictionary, frame: Array, _stats: Dictionary, _stacks: int) -> void:
	PlayerMotor.burst(motor, PlayerMotor.move_direction(frame), DASH_SPEED, DASH_TIME, true)


func _predict_slide(motor: Dictionary, frame: Array, _stats: Dictionary, stacks: int) -> void:
	var time := SLIDE_TIME + SLIDE_TIME_PER_COPY * (stacks - 1)
	PlayerMotor.burst(motor, PlayerMotor.move_direction(frame), SLIDE_SPEED, time)
	motor["invuln_time"] = time


## On-hit items. Only real attacks (proc > 0) trigger them.
func _on_hit(ctx: Dictionary) -> void:
	if ctx.proc <= 0.0:
		return
	var world: World = ctx.world
	var attacker: Dictionary = ctx.attacker
	var target: Dictionary = ctx.target

	var rounds := world.ref_stacks(attacker, "incendiary_rounds")
	if rounds > 0 and not ctx.killed and world.rng.randf() < IGNITE_CHANCE_PER_COPY * rounds * ctx.proc:
		Effects.apply(world, attacker, target, "burn", -1.0, 1.0 + IGNITE_POWER_PER_COPY * (rounds - 1))

	var coils := world.ref_stacks(attacker, "chain_discharger")
	if coils > 0 and world.rng.randf() < ARC_CHANCE * ctx.proc:
		_discharge(world, attacker, target, ARC_TARGETS + ARC_TARGETS_PER_COPY * (coils - 1))


## Lightning from the body that was hit to the attacker's opponents nearest to it.
func _discharge(world: World, attacker: Dictionary, target: Dictionary, count: int) -> void:
	var from := world.ref_pos(target)
	var victims: Array[Dictionary] = []
	if attacker.kind == "player":
		var exclude: Array = [target.id] if target.kind == "enemy" else []
		for i in world.enemies.nearest(from, ARC_RANGE, count, exclude):
			victims.append({"kind": "enemy", "id": i})
	else:
		for t: Array in world.alive_player_targets():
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
		Combat.deal(world, attacker, v, ARC_DAMAGE, "magical", 0.0)
