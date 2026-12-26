extends RefCounted
## The creatures of the Hollow (planet `hollow`), the caves under the skin of a living world: one is found by looking up,
## the other by keeping still. The hanger is a tooth of stone that blinks: it hangs under the vault (or, where there is
## none, stands folded on the ground) until somebody comes under it, drops into a ring shown beforehand and walks on. The
## listener has no eyes: it goes for whoever ran or struck last, passes by those who stand or creep, and cries out once
## it has heard someone, which brings the others. Neither stays put for good, since a wave has to end: the hanger's
## patience runs out, and after a long silence the listener goes to find whom it can hear breathing. They live only where
## a planet names them (Fauna), so their own weight is 0.

## The hanger waits while nobody is nearer than this, metres, and at most this long, seconds; then it comes on its own.
const WAIT_FROM := 9.0
const PATIENCE := 20.0
## It drops on whoever is this near under it (flat metres), and rouses from the floor for one this near.
const UNDER := 2.6
const WAKE := 3.6
## Once down it goes on foot at least this long before it may wait again, seconds, and only with everybody this far off.
const REST := 25.0
const WAIT_AGAIN := 24.0
## How often it is looked whether the wait is still on, and how long it takes to gather itself when it was called off.
const WATCH := 0.25
const GATHER := 0.5
## It hangs only where the vault is between these above the floor, metres, this far under it (of its own size).
const VAULT_LOW := 5.0
const VAULT_HIGH := 24.0
const HANG_DROP := 1.66
## It takes this long to reach the vault and to fall from it, after this long on the way up or down.
const LIFT_AFTER := 0.35
const LIFT_TIME := 0.55
const FALL_TIME := 0.55

## The listener hears a step within this far and a blow or a shot within that, metres; slower than STEP_SPEED is not heard.
const HEAR_STEP := 22.0
const HEAR_SHOT := 36.0
const STEP_SPEED := 1.5
## It cries when it hears somebody after this much silence, seconds; those within CRY_REACH run where it heard them.
const SILENCE := 5.0
const CRY_REACH := 26.0
## It brings both arms down on a noise this near, metres.
const MAUL_AT := 3.0
## After this long with nothing heard, seconds, it goes for whoever is its target, and strikes them, still or not.
const LONG_SILENCE := 15.0

## The light of their eyes, and the pale of old stone.
const AMBER := Color(1.0, 0.68, 0.22)
const LIME := Color(0.72, 0.76, 0.66)

const Pillar := preload("hollow_pillar.gd")

var api: ModApi
var pillar: RefCounted
## peer id -> when they last struck or shot, seconds of the run.
var _struck: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_looks()
	_register_attacks()
	_register_enemies()
	api.on("ability.used", _on_ability)
	api.on("run.started", func(_ctx: Dictionary) -> void: _struck.clear())
	api.fauna("hollow", {"hollow_hanger": 0.3, "hollow_listener": 0.14})
	pillar = Pillar.new(api)
	pillar.register()


## Sounds the game already has, under names and captions of their own.
func _register_sounds() -> void:
	_sound("hollow_creak", "grabber_warn", 3, -2.0, {"max_voices": 3, "min_interval": 0.15, "max_distance": 45.0,
		"priority": 1, "subtitle": "CAPTION_HOLLOW_CREAK"})
	_sound("hollow_fall", "boulder_impact", 4, -3.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 55.0,
		"subtitle": "CAPTION_HOLLOW_FALL"})
	_sound("hollow_click", "hopper_attack", 4, -8.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 25.0})
	_sound("hollow_crack", "golem_death", 3, -7.0, {"max_voices": 3, "max_distance": 55.0})
	_sound("hollow_cry", "army_rally", 3, 1.0, {"max_voices": 2, "min_interval": 0.6, "max_distance": 70.0,
		"priority": 1, "pitch_random": 0.04, "subtitle": "CAPTION_HOLLOW_CRY"})
	_sound("hollow_heave", "golem_throw", 3, -1.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 45.0,
		"subtitle": "CAPTION_HOLLOW_HEAVE"})


func _sound(id: String, of: String, variants: int, volume_db: float, extra: Dictionary) -> void:
	var files: Array = []
	for i in variants:
		files.append("sounds/enemies/%s_%02d.wav" % [of, i + 1])
	var d := {"id": id, "files": files, "volume_db": volume_db}
	d.merge(extra)
	api.sound(d)


func _register_looks() -> void:
	# Called by a listener's cry: the legs hurry.
	api.effect({"id": "hollow_roused", "color": AMBER, "priority": 6, "duration": 6.0, "buff": true,
		"move_speed_pct": 35.0})


func _register_attacks() -> void:
	# Two that strike nobody and draw nothing: they keep the clip of one that waits up, and watch for who comes.
	api.attack_shape({"id": "hollow_wait", "outline": _nothing, "aim": _wait_begins, "hold": _wait_hold})
	api.attack_shape({"id": "hollow_call", "outline": _nothing, "strike": _cry_lands})
	api.enemy_attack({"id": "hollow_hang", "anim": "hang", "shape": "hollow_wait", "windup": 0.9,
		"duration": PATIENCE + 5.0, "cooldown": 12.0, "recover": 5.0})
	api.enemy_attack({"id": "hollow_lurk", "anim": "lurk", "shape": "hollow_wait", "windup": 0.7,
		"duration": PATIENCE + 5.0, "cooldown": 12.0, "recover": 5.0})
	# The fall from the vault: the ring under it is the whole warning, so it is long and can be left or jumped.
	api.enemy_attack({"id": "hollow_drop", "anim": "drop", "shape": "circle", "at": "self", "radius": 2.4,
		"damage": 26.0, "windup": 0.95, "cooldown": 8.0, "recover": 0.9, "height": 0.9, "grows": false,
		"warn_sound": "hollow_creak", "hit_sound": "hollow_fall"})
	api.enemy_attack({"id": "hollow_rouse", "anim": "rouse", "shape": "circle", "at": "self", "radius": 2.6,
		"damage": 22.0, "windup": 0.8, "cooldown": 8.0, "recover": 0.9, "height": 0.9,
		"warn_sound": "hollow_creak", "hit_sound": "hollow_crack"})
	api.enemy_attack({"id": "hollow_maul", "anim": "maul", "shape": "circle", "at": "self", "radius": 3.2,
		"damage": 30.0, "windup": 0.85, "cooldown": 5.0, "recover": 0.9, "height": 1.0, "max_range": 40.0,
		"warn_sound": "hollow_heave", "hit_sound": "hollow_fall"})
	api.enemy_attack({"id": "hollow_cry", "anim": "cry", "shape": "hollow_call", "windup": 0.6, "cooldown": 14.0,
		"recover": 0.9, "max_range": 40.0, "warn_sound": "hollow_cry"})


func _register_enemies() -> void:
	api.enemy({
		"id": "hollow_hanger",
		"faction": Fauna.FACTION,
		"health": 90.0,
		"speed": 3.6,
		"damage": 10.0,
		"attack_range": 1.8,
		"attack_cooldown": 1.3,
		"radius": 0.65,
		"height": 1.8,
		"cost": 12.0,
		"gold": 9.0,
		"weight": 0.0,
		"color": AMBER,
		"model": "models/hollow_hanger.glb",
		"climbs": true,
		"behavior": _hanger,
		"attack_sound": "hollow_click",
		"death_sound": "hollow_crack",
		"remains": "ashes",
	})
	api.enemy({
		"id": "hollow_listener",
		"faction": Fauna.FACTION,
		"health": 260.0,
		"speed": 4.6,
		"damage": 18.0,
		"attack_range": 2.4,
		"attack_cooldown": 1.6,
		"radius": 0.95,
		"height": 2.6,
		"cost": 26.0,
		"gold": 18.0,
		"min_difficulty": 1.6,
		"weight": 0.0,
		"control_resist": 40.0,
		"color": LIME,
		"model": "models/hollow_listener.glb",
		"behavior": _listener,
		"attack_sound": "hollow_heave",
		"death_sound": "hollow_crack",
		"remains": "ashes",
	})


func _nothing(_telegraph: Dictionary) -> Array:
	return []


# ---------------------------------------------------------------- the hanger


## Waits wherever nobody is near (under the vault if the planet has one, else folded on the floor); else it is a walker.
func _hanger(turn: EnemyTurn) -> bool:
	var world := turn.world
	var e := world.enemies
	var i := turn.enemy
	var memory := turn.memory
	var unhurt := e.hp[i] >= e.max_hp[i]
	var far := WAIT_AGAIN if memory.has("rest") else WAIT_FROM
	if unhurt and turn.distance > far and world.run_time >= float(memory.get("rest", 0.0)) \
			and not memory.get("alarm", false):
		var roof := _vault(world.level, turn.position)
		memory.since = world.run_time
		if is_finite(roof) and turn.cast("hollow_hang"):
			_go_up(world, i, roof)
			return true
		if not is_finite(roof) and turn.cast("hollow_lurk"):
			return true
	return _walk_up(turn)


## Goes for its target on foot and strikes it.
func _walk_up(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.attack():
		return true
	if turn.distance > turn.reach * 0.7:
		turn.direction = turn.way()
		turn.facing = Vector3.ZERO
	return true


## The height of the vault over `p`, metres above the level's zero, or INF where there is none to hang from. Only a
## level that has caves can say (Level.room).
func _vault(level: Level, p: Vector3) -> float:
	if not level.has_method("room"):
		return INF
	var room: float = level.call("room", p.x, p.z)
	if not is_finite(room) or room < VAULT_LOW or room > VAULT_HIGH:
		return INF
	return level.height_at(p.x, p.z) + room


func _go_up(world: World, slot: int, roof: float) -> void:
	var e := world.enemies
	var gen := e.gen[slot]
	world.after(LIFT_AFTER, func() -> void:
		if e.alive[slot] == 1 and e.gen[slot] == gen and e.memories[slot].get("waiting", true):
			var at := e.pos[slot]
			at.y = roof - HANG_DROP * e.scale_of(slot)
			if e.hold(slot, at, PATIENCE + 5.0, LIFT_TIME):
				e.memories[slot].hung = e.hold_at[slot])
	e.memories[slot].waiting = true


## A wait is about to begin. It can be called off from outside (the end of a boss fight calls off every attack), and
## then nothing ticks it any more, while a held or rooted creature takes no turns: so it is watched from the world.
func _wait_begins(world: World, telegraph: Dictionary) -> void:
	var slot: int = telegraph.enemy
	if slot >= 0:
		_watch(world, slot, world.enemies.gen[slot], telegraph.id)


func _watch(world: World, slot: int, gen: int, id: int) -> void:
	world.after(WATCH, func() -> void:
		var e := world.enemies
		if e.alive[slot] == 0 or e.gen[slot] != gen or e.memories[slot].get("woke", 0) == id:
			return
		if world.enemy_attacks.casts.any(func(c: Dictionary) -> bool: return c.telegraph.id == id):
			_watch(world, slot, gen, id)
		else:
			_let_go(world, slot))


## Lets go of the vault (or the floor) and of everything the wait kept it from doing.
func _let_go(world: World, slot: int) -> void:
	var e := world.enemies
	var memory := e.memories[slot]
	memory.waiting = false
	memory.rest = world.run_time + REST
	# Only of its own hold: what a player or another has caught since stays caught.
	if memory.has("hung") and e.hold_at[slot] == memory.hung:
		e.hold_time[slot] = 0.0
	memory.erase("hung")
	e.rooted[slot] = minf(e.rooted[slot], GATHER)
	e.attack_cd[slot] = minf(e.attack_cd[slot], GATHER)
	var carried: Dictionary = world.enemy_attacks.carriers.get(slot, {})
	if not carried.is_empty():
		carried.busy = minf(carried.busy, GATHER)
		carried.wait = minf(carried.wait, GATHER + Dials.of("enemy_attack_pause"))


## Every tick of its waiting: false once somebody is under it (or beside it on the floor), it is hurt, called, or tired.
func _wait_hold(world: World, telegraph: Dictionary, slot: int, _dt: float) -> bool:
	var e := world.enemies
	if slot < 0:
		return false
	var memory := e.memories[slot]
	var hangs: bool = telegraph.attack == "hollow_hang"
	var at := e.pos[slot]
	var wakes: bool = e.hp[slot] < e.max_hp[slot] or memory.get("alarm", false) \
		or world.run_time - float(memory.get("since", 0.0)) > PATIENCE
	if not wakes:
		var reach := UNDER if hangs else WAKE
		for target: Array in world.alive_player_targets():
			var to: Vector3 = target[1] - at
			if Vector2(to.x, to.z).length() <= reach and to.y < (1.0 if hangs else 3.0):
				wakes = true
				break
	if not wakes:
		return true
	memory.erase("alarm")
	memory.erase("hung")
	memory.woke = telegraph.id
	memory.waiting = false
	memory.rest = world.run_time + REST
	if hangs:
		_let_fall(world, slot)
	else:
		world.enemy_attacks.cast(Content.enemy_attacks["hollow_rouse"], slot, at)
	return false


## Shows the ring under it, shivers, then comes down into it as the blow lands.
func _let_fall(world: World, slot: int) -> void:
	var e := world.enemies
	var at := e.pos[slot]
	var ground := Vector3(at.x, world.level.height_at(at.x, at.z), at.z)
	var def: EnemyAttackDef = Content.enemy_attacks["hollow_drop"]
	if not world.enemy_attacks.cast(def, slot, at):
		e.hold_time[slot] = 0.0
		return
	var gen := e.gen[slot]
	world.after(maxf(def.windup - FALL_TIME, 0.0), func() -> void:
		if e.alive[slot] == 1 and e.gen[slot] == gen and not e.throw_at(slot, ground, FALL_TIME):
			e.hold_time[slot] = 0.0)


# ---------------------------------------------------------------- the listener


func _on_ability(ctx: Dictionary) -> void:
	var caster: Dictionary = ctx.caster
	if caster.get("kind") == "player":
		_struck[caster.id] = (ctx.world as World).run_time


## The loudest thing now: [peer, where, when] of whoever ran or struck last within its hearing, or [] for silence. Of two
## as late as each other, the nearer.
func _hear(world: World, from: Vector3) -> Array:
	var out: Array = []
	var best := -INF
	var near := INF
	for target: Array in world.alive_player_targets():
		var peer: int = target[0]
		var p: Player = world.players[peer]
		var at: Vector3 = target[1]
		var far := Vector2(at.x - from.x, at.z - from.z).length()
		var when := -INF
		if far <= HEAR_SHOT:
			when = float(_struck.get(peer, -INF))
		if far <= HEAR_STEP and not p.motor.get("crouching", false) \
				and Vector2(p.velocity.x, p.velocity.z).length() > STEP_SPEED:
			when = world.run_time
		if when > best or (when == best and far < near):
			best = when
			near = far
			out = [peer, at, when] if is_finite(when) else []
	return out


## Goes where the last noise was. In silence it stands and turns its horn about, but not for ever.
func _listener(turn: EnemyTurn) -> bool:
	var world := turn.world
	var i := turn.enemy
	var memory := turn.memory
	var now := world.run_time
	var heard := _hear(world, turn.position)
	# Counted in its own turns, so that time it spends stunned or held does not.
	memory.quiet = float(memory.get("quiet", 0.0)) + turn.delta
	if not heard.is_empty() and float(heard[2]) > float(memory.get("when", -INF)) and now - float(heard[2]) < 0.5:
		memory.quiet = 0.0
		var silent := now - float(memory.get("when", -INF)) > SILENCE
		memory.peer = heard[0]
		memory.at = heard[1]
		memory.when = heard[2]
		if silent and turn.position.distance_to(memory.at) > MAUL_AT + 1.0 and turn.cast("hollow_cry"):
			return true
	if float(memory.quiet) > LONG_SILENCE:
		memory.erase("at")
		if turn.distance <= MAUL_AT and turn.cast("hollow_maul"):
			return true
		return _walk_up(turn)
	if not memory.has("at"):
		turn.facing = Vector3.FORWARD.rotated(Vector3.UP, sin(now * 0.7 + i) * 1.4 + float(i))
		return true
	var to: Vector3 = (memory.at as Vector3) - turn.position
	to.y = 0.0
	var fresh := now - float(memory.when) < 1.5
	if fresh and to.length() <= MAUL_AT and turn.cast("hollow_maul"):
		return true
	turn.facing = to.normalized()
	if fresh and turn.target == int(memory.peer) and turn.attack():
		return true
	if to.length() > 1.4:
		# The way round walls is known only to the one it goes for: for another it heads straight for the noise.
		turn.direction = turn.way() if turn.target == int(memory.peer) and fresh else to.normalized()
		turn.facing = Vector3.ZERO
	elif not fresh:
		memory.erase("at")
	return true


## The others near by run where it heard them, and those that wait wake.
func _cry_lands(world: World, _telegraph: Dictionary, slot: int) -> void:
	var e := world.enemies
	if slot < 0:
		return
	var mine := e.memories[slot]
	var me := {"kind": "enemy", "id": slot}
	for j in e.nearest(e.pos[slot], CRY_REACH, 24, [slot]):
		var def: EnemyDef = e.defs[e.etype[j]]
		if def.faction != Fauna.FACTION or not def.boss.is_empty():
			continue
		Effects.apply(world, me, {"kind": "enemy", "id": j}, "hollow_roused")
		e.tactics.set_mood(j, "press", 6.0)
		var memory := e.memories[j]
		memory.alarm = true
		if def.id == "hollow_listener" and mine.has("at"):
			memory.peer = mine.peer
			memory.at = mine.at
			memory.when = mine.when
			memory.quiet = 0.0  # else one long in silence forgets it at once (_listener)
