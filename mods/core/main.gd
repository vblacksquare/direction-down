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
const SPEAR_DAMAGE := 15.0
const SPEAR_REACH := 3.2
const SPEAR_ANGLE := 35.0
## The light polearm attack's length (hero_anim swing_a, swing_b): one sweep each, left and right in turn.
const SPEAR_COOLDOWN := 0.42
## The hero swings at a walk: this is how fast he may go for the length of a sweep.
const SPEAR_MOVE_SPEED := 1.8
## Each enemy a thrust hits gives back this much mana: the polearm feeds the ghost arm.
const SPEAR_HIT_MANA := 2.0
const BOLT_DAMAGE := 25.0
const BOLT_RANGE := 80.0
const BOLT_MANA := 8.0
const BOLT_COOLDOWN := 0.5

const DASH_SPEED := 30.0
const DASH_TIME := 0.18
const DASH_WINDUP := 0.12  # the push off the right leg before the hero takes off
const SLIDE_SPEED := 12.0
const SLIDE_TIME := 0.7
const SLIDE_TIME_PER_COPY := 0.25
const ARC_RANGE := 10.0

## Where the first planet's pieces live, relative to this mod.
const LEVEL_DIR := "level/planet1"


func _mod_init() -> void:
	_register_stats()
	_register_rarities()
	_register_effects()
	_register_abilities()
	_register_items()
	_register_characters()
	_register_projectiles()
	_register_enemies()
	_register_level()
	# Character passive: knife kills restore a bit of mana.
	api.on("enemy.killed", _on_enemy_killed)
	api.on("damage.after", _on_hit)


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
	# Weapons: abilities like any other, given by the characters' starting items.
	api.ability({"id": "spear_thrust", "attack": true, "hold": true, "bind": "mouse_left",
		"cooldown": SPEAR_COOLDOWN, "reach": SPEAR_REACH, "color": Color(0.95, 0.75, 0.3),
		"use": _use_spear, "play": _play_polearm, "predict": _predict_spear})
	api.ability({"id": "hand_bolt", "hold": true, "bind": "mouse_right", "mana_cost": BOLT_MANA,
		"cooldown": BOLT_COOLDOWN, "reach": BOLT_RANGE, "color": Color(0.2, 0.95, 1.0),
		"use": _use_bolt, "play": _play_bolt})
	api.ability({"id": "pistol_shot", "attack": true, "hold": true, "bind": "mouse_left",
		"cooldown": PISTOL_COOLDOWN, "reach": PISTOL_RANGE, "color": Color(0.2, 0.95, 1.0),
		"use": _use_pistol, "play": _play_pistol})
	api.ability({"id": "knife_combo", "attack": true, "hold": true, "bind": "mouse_right",
		"cooldown": KNIFE_COOLDOWN, "reach": KNIFE_REACH, "color": Color(0.2, 0.95, 1.0),
		"use": _use_knives, "play": _play_polearm})
	api.ability({"id": "dash", "mana_cost": 10.0, "cooldown": 3.0, "charges_per_extra_copy": 1, "bind": "Q",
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
	# The characters' own weapons: they start with them, chests and enemies never get them.
	var weapon := {"rarity": "white", "chest_allowed": false, "enemy_allowed": false}
	api.item(_with(weapon, {"id": "spear", "ability": "spear_thrust"}))
	api.item(_with(weapon, {"id": "ghost_hand", "ability": "hand_bolt"}))
	api.item(_with(weapon, {"id": "pistol", "ability": "pistol_shot"}))
	api.item(_with(weapon, {"id": "arm_knives", "ability": "knife_combo"}))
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


## The first one is the default.
func _register_characters() -> void:
	api.character({"id": "spearman", "items": {"spear": 1, "ghost_hand": 1, "dash_accelerator": 1}})
	api.character({"id": "cyborg", "items": {"pistol": 1, "arm_knives": 1}})


func _with(base: Dictionary, extra: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(extra, true)
	return d


## Enemy shots. Strengths are placeholders until balancing.
func _register_projectiles() -> void:
	# Thrown rock: lobbed, bursts where it lands and hurts everyone close by.
	api.projectile({"id": "boulder", "speed": 17.0, "gravity": 14.0, "radius": 0.45, "life": 4.0,
		"damage_type": "physical", "splash_radius": 2.2, "color": Color(0.55, 0.45, 0.35)})
	# A ball of the wisp's own fire: straight, single target, sets it alight.
	api.projectile({"id": "fireball", "speed": 18.0, "radius": 0.25, "life": 2.5,
		"damage_type": "magical", "effect": "burn", "effect_stacks": 1, "color": Color(1.0, 0.45, 0.08)})


## Fauna of the worlds. Each model's animation times its attack (the bite, the throw, the spit), see
## tools/blender/ANIMATION.md.
func _register_enemies() -> void:
	# Melee pack hunter. Climbs: walks up walls of any height, so a platform is no refuge from it.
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

func _use_spear(world: World, caster: Dictionary, _stacks: int) -> void:
	var p: Player = world.players.get(caster.id)
	if p == null:
		return
	for i in world.melee_targets(p, SPEAR_REACH, SPEAR_ANGLE):
		var hit := Combat.deal(world, caster, {"kind": "enemy", "id": i}, SPEAR_DAMAGE, "physical", 1.0,
			{"melee": true, "spear": true})
		if not hit.is_empty() and not hit.evaded:
			world.restore_mana(caster, SPEAR_HIT_MANA)


func _use_knives(world: World, caster: Dictionary, _stacks: int) -> void:
	var p: Player = world.players.get(caster.id)
	if p == null:
		return
	for i in world.melee_targets(p, KNIFE_REACH, KNIFE_ANGLE):
		Combat.deal(world, caster, {"kind": "enemy", "id": i}, KNIFE_DAMAGE, "physical", 1.0,
			{"melee": true, "knife": true})


## Weapons are attacks (proc 1): they crit and trigger on-hit items, unlike ability damage.
func _use_pistol(world: World, caster: Dictionary, _stacks: int) -> void:
	world.counters.shots += 1
	var aim := world.ref_aim(caster)
	var hit := world.aim_ray(aim.origin, aim.dir, PISTOL_RANGE)
	world.push_event(["shot", caster.id, aim.origin, hit.position])
	if hit.enemy >= 0:
		Combat.deal(world, caster, {"kind": "enemy", "id": hit.enemy}, PISTOL_DAMAGE, "physical")


## The bolt leaves the hand at the cast's release, aimed where the player looks at that moment.
func _use_bolt(world: World, caster: Dictionary, _stacks: int) -> void:
	world.after(CastLayer.RELEASE, func() -> void:
		if not world.ref_alive(caster):
			return
		world.counters.shots += 1
		var aim := world.ref_aim(caster)
		var hit := world.aim_ray(aim.origin, aim.dir, BOLT_RANGE)
		world.push_event(["bolt", caster.id, aim.origin, hit.position])
		if hit.enemy >= 0:
			Combat.deal(world, caster, {"kind": "enemy", "id": hit.enemy}, BOLT_DAMAGE, "magical"))


func _play_polearm(p: Player) -> void:
	p.play_attack(false)


func _play_pistol(p: Player) -> void:
	if p.is_local:  # the others draw the server's "shot"
		p.world.fx_shot(p, PISTOL_RANGE)


func _play_bolt(p: Player) -> void:
	p.play_cast()
	if p.is_local:  # the others draw the server's "bolt"
		p.get_tree().create_timer(CastLayer.RELEASE).timeout.connect(func() -> void:
			if is_instance_valid(p) and p.alive:
				p.world.fx_bolt(p, BOLT_RANGE))


func _predict_dash(motor: Dictionary, frame: Array, _stats: Dictionary, _stacks: int) -> void:
	PlayerMotor.burst(motor, PlayerMotor.move_direction(frame), DASH_SPEED, DASH_TIME, true, DASH_WINDUP)


func _predict_spear(motor: Dictionary, _frame: Array, _stats: Dictionary, _stacks: int) -> void:
	PlayerMotor.limit_speed(motor, SPEAR_MOVE_SPEED, SPEAR_COOLDOWN + 0.1)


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
