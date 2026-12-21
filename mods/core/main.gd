extends ModBase
## Base game content. Registered exactly like a user mod: it is also the reference example.

const KNIFE_KILL_MANA := 5.0

const DASH_SPEED := 30.0
const DASH_TIME := 0.18
const SLIDE_SPEED := 12.0
const SLIDE_TIME := 0.7
const SLIDE_TIME_PER_COPY := 0.25
const ARC_RANGE := 10.0


func _mod_init() -> void:
	_register_stats()
	_register_rarities()
	_register_effects()
	_register_abilities()
	_register_items()
	_register_enemies()
	# Character passive: knife kills restore a bit of mana.
	api.on("enemy.killed", _on_enemy_killed)
	api.on("damage.after", _on_hit)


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
	# > 0 unlocks sprinting; the base character can only walk.
	api.stat({"id": "sprint", "default": 0.0, "min": 0.0, "flag": true})
	# Metres the feet rise. 0 takes jumping away (a difficulty modifier can do that).
	api.stat({"id": "jump_height", "default": PlayerMotor.DEFAULT_JUMP_HEIGHT, "min": 0.0, "unit": "UNIT_METRES"})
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


## Stat bonuses describe themselves; texts only explain behaviour, with {name} for each of `values`.
func _register_items() -> void:
	api.item({"id": "leg_servos", "rarity": "white", "stats": {"sprint": 1.0, "move_speed_pct": 15.0}})
	api.item({"id": "jump_implant", "rarity": "white", "stats": {"extra_jumps": 1.0}})
	api.item({"id": "armor_plate", "rarity": "white", "stats": {"armor": 10.0}})
	api.item({"id": "nanobots", "rarity": "white", "stats": {"health_regen": 1.0}})
	api.item({"id": "targeting_module", "rarity": "white", "stats": {"crit_chance": 10.0}})
	# Active abilities are for players only: enemies don't have the AI to use them yet.
	api.item({"id": "dash_accelerator", "rarity": "green", "ability": "dash", "enemy_allowed": false})
	api.item({"id": "knee_pads", "rarity": "green", "ability": "slide", "enemy_allowed": false,
		"values": {"time": [SLIDE_TIME, SLIDE_TIME_PER_COPY, "UNIT_SECONDS"]}})
	api.item({"id": "incendiary_rounds", "rarity": "green",
		"values": {"chance": [10.0, 10.0, "%"], "power": [100.0, 10.0, "%"]}})
	api.item({"id": "chain_discharger", "rarity": "red",
		"values": {"chance": [15.0, 0.0, "%"], "targets": [3.0, 2.0], "damage": [10.0, 0.0]}})
	api.item({"id": "blood_circuit", "rarity": "red", "stats": {"lifesteal": 10.0, "spell_lifesteal": 10.0}})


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


func _predict_dash(motor: Dictionary, frame: Array, _stats: Dictionary, _stacks: int) -> void:
	PlayerMotor.burst(motor, PlayerMotor.move_direction(frame), DASH_SPEED, DASH_TIME, true)


func _predict_slide(motor: Dictionary, frame: Array, _stats: Dictionary, stacks: int) -> void:
	# Read from the item, so a mod that changes its values changes the slide and its text together.
	var time := (Content.items["knee_pads"] as ItemDef).value("time", stacks)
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
	if rounds > 0 and not ctx.killed:
		var def: ItemDef = Content.items["incendiary_rounds"]
		if world.rng.randf() < def.value("chance", rounds) / 100.0 * ctx.proc:
			Effects.apply(world, attacker, target, "burn", -1.0, def.value("power", rounds) / 100.0)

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
		Combat.deal(world, attacker, v, damage, "magical", 0.0)
