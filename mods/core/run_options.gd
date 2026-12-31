extends RefCounted
## The difficulties and run modifiers of the base game (ModApi.difficulty, ModApi.modifier). A modifier's handlers run
## only while it is on.

## no_jump: holding crouch without moving this long, unhurt, takes the hero back to where the party landed.
const UNSTICK_TIME := 5.0

const BURST_DAMAGE := 18.0
const BURST_RADIUS := 3.0
const BURST_WINDUP := 1.1
## volatile: at most this many of the dead burst within a second, so a crowd dying at once stays readable.
const BURSTS_A_SECOND := 10

## bloodthirst: the share of the maximum health a kill gives back.
const KILL_HEAL := 0.03

## ambush: enemies round an opened chest, and how far from it, metres.
const AMBUSH_COUNT := 4
const AMBUSH_NEAR := 3.0
const AMBUSH_FAR := 7.0

## melting_gold: the share of its gold a hero loses in a second.
const GOLD_MELT := 0.02

## hunted: seconds between two elites.
const HUNT_EVERY := 45.0

## mindless: how many times as many enemies come.
const MINDLESS_CROWD := 4.0

var api: ModApi
## no_jump: peer id -> [seconds crouched still, health then].
var _still: Dictionary = {}
## volatile: when the latest bursts began, seconds of the run.
var _bursts: Array[float] = []
## hunted: seconds to the next elite.
var _hunt_left := HUNT_EVERY


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	# The story's chapter "story" is registered in main.gd.
	api.mode({"id": GameModeDef.TRIAL, "tab": "trial", "order": 0, "journey": true})
	# What the Commission sends the party on. How strong a hero is next to the threat (Threat.power), a planet's first
	# wave, on 8-minute planets: two and a quarter times on calm, one and a half on normal, level on hard, which is the
	# game with no dial turned, two thirds on merciless and a third on suffering, from the second planet on. The first
	# planet is a ramp (docs/rebalance/pace.md).
	api.difficulty({"id": "calm", "order": 0, "color": Color("#6cc3a8"), "symbol": "note",
		"dials": {"spawn_rate": 0.75, "enemy_damage": 0.75, "enemy_health": 0.85, "difficulty_growth": 0.6}})
	api.difficulty({"id": RunOptions.NORMAL, "order": 1, "color": Color("#7aa7e8"), "symbol": "seal",
		"dials": {"spawn_rate": 0.85, "enemy_damage": 0.85, "enemy_health": 0.9, "difficulty_growth": 0.75}})
	api.difficulty({"id": "hard", "order": 2, "color": Color("#d9a45c"), "symbol": "hourglass"})
	api.difficulty({"id": "merciless", "order": 3, "color": Color("#d0566a"), "symbol": "torn",
		"dials": {"spawn_rate": 1.2, "enemy_damage": 1.15, "enemy_health": 1.1, "difficulty_growth": 1.3},
		"rules": {"revive_health": 0.3}})
	# The same leap from merciless as before the step down: about half the hero's units.
	api.difficulty({"id": "suffering", "order": 4, "color": Color("#c4303c"), "symbol": "skull", "grave": true,
		"dials": {"spawn_rate": 1.6, "enemy_damage": 1.4, "enemy_health": 1.25, "difficulty_growth": 2.6},
		"rules": {"revive_health": 0.3}})

	api.modifier({"id": "no_jump", "rules": {"chests_on_heights": 0.0}, "no_growth": ["skill_jump"],
		"hooks": {"stats.compute": _no_jump, "run.tick": _unstick}})
	api.enemy_attack({"id": "volatile_burst", "shape": "circle", "radius": BURST_RADIUS, "damage": BURST_DAMAGE,
		"windup": BURST_WINDUP, "recover": 0.0, "knock": 6.0, "knock_up": 4.0})
	api.modifier({"id": "volatile", "hooks": {"enemy.killed": _burst, "run.started": _forget_bursts}})
	api.modifier({"id": "bloodthirst", "hooks": {"stats.compute": _no_regen, "enemy.killed": _drink}})
	api.modifier({"id": "ambush", "hooks": {"object.used": _ambush}})
	api.modifier({"id": "melting_gold", "hooks": {"run.tick": _melt}})
	api.modifier({"id": "hunted", "hooks": {"run.tick": _hunt, "run.started": _reset_hunt}})
	api.modifier({"id": "last_life", "rules": {"revival_allowed": 0.0}})
	api.modifier({"id": "rough_land", "land": {"rise": 2.5, "often": 1.6}})
	# Their heads are left out by whoever gives them: warband/warband.gd.
	api.modifier({"id": "mindless", "dials": {"spawn_rate": MINDLESS_CROWD}})


## The jump of the inborn ability is gone; a jump implant gives that one back instead of a jump in the air.
func _no_jump(ctx: Dictionary) -> void:
	var stats: Dictionary = ctx.stats
	if float(stats.get("jump_height", 0.0)) <= 0.0:
		return
	if float(stats.get("extra_jumps", 0.0)) >= 1.0:
		stats["extra_jumps"] = float(stats["extra_jumps"]) - 1.0
	else:
		stats["jump_height"] = 0.0


## Without a jump there are a few pits a hero cannot walk out of.
func _unstick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	for p: Player in world.players.values():
		var frame: Array = p.last_frame
		var held: bool = p.alive and int(frame[NetConst.F_BUTTONS]) & NetConst.BTN_CROUCH != 0 \
			and is_zero_approx(float(frame[1])) and is_zero_approx(float(frame[2]))
		var was: Array = _still.get(p.peer_id, [0.0, p.hp])
		if not held or p.hp < float(was[1]):
			_still.erase(p.peer_id)
			continue
		var time := float(was[0]) + float(ctx.delta)
		if time >= UNSTICK_TIME:
			_still.erase(p.peer_id)
			p.teleport(world.level.player_spawn_point(world.rng))
		else:
			_still[p.peer_id] = [time, p.hp]


func _burst(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var now := world.run_time
	_bursts = _bursts.filter(func(at: float) -> bool: return at > now - 1.0 and at <= now)
	if _bursts.size() >= BURSTS_A_SECOND:
		return
	var attack: EnemyAttackDef = Content.enemy_attacks.get("volatile_burst")
	if attack and world.enemy_attacks.cast(attack, -1, ctx.position):
		_bursts.append(now)


func _forget_bursts(_ctx: Dictionary) -> void:
	_bursts.clear()


## Of players only.
func _no_regen(ctx: Dictionary) -> void:
	if not ctx.enemy:
		ctx.stats["health_regen"] = 0.0


func _drink(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var attacker: Dictionary = ctx.attacker
	var p: Player = world.players.get(attacker.id) if attacker.kind == "player" else null
	if p and p.alive and not (ctx.tags as Dictionary).get("feeds_nothing", false):
		world.ref_heal(attacker, float(p.stats["max_health"]) * KILL_HEAL)


func _ambush(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var def: MapObjectDef = Content.map_objects.get(ctx.def_id)
	if def == null or def.group != "chest" or not ctx.won or not GameModeDef.now().director:
		return
	for i in AMBUSH_COUNT:
		var angle := TAU * (i + world.rng.randf() * 0.5) / AMBUSH_COUNT
		var at: Vector3 = ctx.position + Vector3(cos(angle), 0.0, sin(angle)) * world.rng.randf_range(AMBUSH_NEAR, AMBUSH_FAR)
		at = world.level.clamp_inside(at)
		if world.level.is_water(at.x, at.z, 0.6):
			at = ctx.position
		at.y = world.level.height_at(at.x, at.z) + 0.5
		_spawn(world, at, "")


func _melt(ctx: Dictionary) -> void:
	var keep := pow(1.0 - GOLD_MELT, float(ctx.delta))
	for p: Player in ctx.world.players.values():
		if p.alive:
			p.gold *= keep


func _hunt(ctx: Dictionary) -> void:
	var world: World = ctx.world
	_hunt_left -= float(ctx.delta)
	if _hunt_left > 0.0:
		return
	_hunt_left = HUNT_EVERY
	# Not while the director holds back: a boss fight, the way out.
	if not GameModeDef.now().director or world.boss_fight.director_scale() <= 0.0:
		return
	var elites: Array = world.enemies.elite_defs.filter(func(e: EliteDef) -> bool: return e.weight > 0.0)
	var at: Variant = world.pick_enemy_spawn_point()
	if not elites.is_empty() and at != null:
		_spawn(world, at, (elites[world.rng.randi() % elites.size()] as EliteDef).id)


func _reset_hunt(_ctx: Dictionary) -> void:
	_hunt_left = HUNT_EVERY


## One of the enemies the difficulty allows, if there is room for it.
func _spawn(world: World, at: Vector3, elite: String) -> void:
	if world.enemies.hostile_count() >= world.director.max_enemies:
		return
	# Not the factions an alarm has yet to wake: the army does not come early through a chest.
	var kinds: Array = Content.enemies.values().filter(func(e: EnemyDef) -> bool:
		return e.min_difficulty <= world.difficulty and world.director.weight(e) > 0.0 and e.boss.is_empty() \
			and world.director.alarms.allows(e))
	if kinds.is_empty():
		return
	var kind: EnemyDef = kinds[world.rng.randi() % kinds.size()]
	world.enemies.spawn(kind.id, at, {}, Dials.enemy_health_growth(world.difficulty), elite)
