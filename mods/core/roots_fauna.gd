extends RefCounted
## The creatures of the Great Roots (planet `great_roots`), perhaps the first a new player meets, so both are read at
## once and neither is cruel. The shaggy thicket is slow and shields the small ones: its crown and arms take off part of
## what comes at its front and at whoever stands behind it, so get round it (it turns slowly). It sweeps both arms
## before it, and now and then drives them into the ground so that roots come up round it and hold whoever is near:
## step out, or jump. The long-eared rootling never comes straight: it goes from side to side, crouches and leaps at
## whoever looks away from it and springs back, and left without its own kind it gets behind a thicket. They live only
## where a planet names them (Fauna), so their own weight is 0.

const RootsFx := preload("roots_fauna_fx.gd")

## The thicket turns no faster than this, radians a second: whoever runs round it gets behind it.
const SHAGGY_TURN := 1.5
## It calls the roots on whoever is nearer than this, sweeps at who is in front within that, and comes no closer than
## the last, metres.
const HOLD_FROM := 4.5
const SWEEP_FROM := 3.3
const SHAGGY_CLOSE := 2.2
## It sheds its leaves below this share of its health.
const SHED_AT := 0.5

## The rootling swerves this far off the straight way, radians, and not at all nearer than SWERVE_NEAR, metres.
const SWERVE := 1.05
const SWERVE_NEAR := 2.4
## It leaps from between these, at someone whose eyes are turned this far from it (the cosine between their aim and the
## way to it), and not again for POUNCE_REST seconds.
const POUNCE_NEAR := 2.6
const POUNCE_FAR := 8.5
const UNSEEN := 0.3
const POUNCE_REST := 4.0
## Seconds it stays where it landed, and how far it springs back.
const BACK_AFTER := 0.3
const BACK_FAR := 4.5
## It is alone without another of its kind this near; then it makes for a thicket within COVER_REACH and keeps
## COVER_BEHIND metres behind it, unless its target comes nearer than COVER_BREAK.
const PACK_NEAR := 7.0
const COVER_REACH := 22.0
const COVER_BEHIND := 2.0
const COVER_BREAK := 3.0
const COVER_LOOK := 0.6
## A crowd of them finds its own kind this near, at once, without asking any farther.
const KIN_CLOSE := 2.5
## The thickets standing are looked for once for all the rootlings, this many seconds apart.
const THICKETS_EVERY := 0.25

var api: ModApi
var _thickets := PackedInt32Array()
## The world they were found in (its instance id) and the tick.
var _thickets_world := 0
var _thickets_at := 0.0


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_looks()
	_register_attacks()
	_register_enemies()
	api.fauna("great_roots", {"roots_shaggy": 0.35, "roots_imp": 0.9})


## Recordings the game already has, under ids of their own for their captions.
func _register_sounds() -> void:
	_sound("roots_swing", "golem_throw", 3, -5.0, {"max_voices": 3, "min_interval": 0.15, "max_distance": 40.0,
		"subtitle": "CAPTION_ROOTS_SWING"})
	_sound("roots_creak", "grabber_warn", 3, -4.0, {"max_voices": 2, "min_interval": 0.3, "max_distance": 45.0,
		"priority": 1, "subtitle": "CAPTION_ROOTS_CREAK"})
	api.sound({"id": "roots_break", "files": ["sounds/world/crate_break_01.wav", "sounds/world/crate_break_02.wav",
		"sounds/world/crate_break_03.wav"], "volume_db": -2.0, "max_voices": 3, "min_interval": 0.1,
		"max_distance": 50.0})
	_sound("roots_hiss", "hopper_attack", 4, -5.0, {"max_voices": 3, "min_interval": 0.12, "max_distance": 30.0,
		"subtitle": "CAPTION_ROOTS_HISS"})


func _sound(id: String, recording: String, variants: int, volume_db: float, extra: Dictionary) -> void:
	var files: Array = []
	for i in variants:
		files.append("sounds/enemies/%s_%02d.wav" % [recording, i + 1])
	var d := {"id": id, "files": files, "volume_db": volume_db}
	d.merge(extra)
	api.sound(d)


func _register_looks() -> void:
	# Held by the roots: the legs are slow, a jump and the dash are not.
	api.effect({"id": "roots_held", "color": Color(0.45, 0.62, 0.2), "priority": 55, "duration": 2.0, "control": true,
		"move_speed_pct": -55.0})
	api.vfx({"id": "roots_leaves", "play": RootsFx.leaves})


func _register_attacks() -> void:
	api.enemy_attack({"id": "roots_sweep", "shape": "cone", "reach": 3.7, "angle": 68.0, "damage": 13.0,
		"windup": 0.9, "cooldown": 2.6, "recover": 0.9, "max_range": SWEEP_FROM, "knock": 7.0, "knock_up": 2.5,
		"height": 1.5, "anim": "attack", "warn_sound": "roots_swing"})
	api.enemy_attack({"id": "roots_hold", "shape": "circle", "at": "self", "radius": 4.8, "damage": 6.0,
		"windup": 1.4, "cooldown": 11.0, "recover": 1.05, "max_range": HOLD_FROM, "height": 0.9,
		"effect": "roots_held", "anim": "roots", "warn_sound": "roots_creak", "hit_sound": "roots_break",
		"warn_view": RootsFx.warn, "strike_view": RootsFx.burst})
	# The rootling's crouch: it hits nobody and draws nothing, it is the moment to turn round.
	api.attack_shape({"id": "roots_none", "outline": _nothing})
	api.enemy_attack({"id": "roots_pounce", "shape": "roots_none", "at": "self", "damage": 0.0, "windup": 0.45,
		"cooldown": 1.0, "recover": 0.05, "max_range": POUNCE_FAR, "anim": "crouch", "warn_sound": "roots_hiss"})


func _nothing(_telegraph: Dictionary) -> Array:
	return []


func _register_enemies() -> void:
	api.enemy({
		"id": "roots_shaggy",
		"faction": Fauna.FACTION,
		"health": 150.0,
		"speed": 2.0,
		"damage": 12.0,
		"attack_range": 3.0,
		"attack_cooldown": 2.0,
		"radius": 0.95,
		"height": 2.9,
		"cost": 18.0,
		"gold": 14.0,
		"min_difficulty": 1.2,
		"weight": 0.0,
		"control_resist": 40.0,
		"mass": 5.0,
		"color": Color(0.55, 0.75, 0.3),
		"model": "models/roots_shaggy.glb",
		"guard": {"angle": 70.0, "width": 3.6, "reach": 4.0, "reduction": 0.45, "sound": "roots_break",
			"vfx": "burst", "look": {"color": Color(0.35, 0.55, 0.15), "size": 0.8}},
		"bearings": [SHED_AT],
		"behavior": _shaggy,
		"death_sound": "golem_death",
		"tracks": "golem_track",
		"remains": "ashes",
	})
	api.enemy({
		"id": "roots_imp",
		"faction": Fauna.FACTION,
		"health": 28.0,
		"speed": 5.2,
		"damage": 5.0,
		"attack_range": 1.5,
		"attack_cooldown": 1.2,
		"radius": 0.45,
		"height": 1.4,
		"cost": 6.0,
		"gold": 4.0,
		"weight": 0.0,
		"color": Color(0.7, 1.0, 0.3),
		"model": "models/roots_imp.glb",
		"jump_height": 1.8,
		"behavior": _imp,
		"attack_sound": "roots_hiss",
		"death_sound": "hopper_death",
		"remains": "ashes",
	})


## Turns slowly towards where it is going, so that its shield can be got round; calls the roots on who is near, sweeps
## at who is in front.
func _shaggy(turn: EnemyTurn) -> bool:
	var e := turn.world.enemies
	var i := turn.enemy
	var memory := turn.memory
	if not memory.has("shed") and e.hp[i] < e.max_hp[i] * SHED_AT:
		memory.shed = true
		turn.world.push_event(["vfx", "roots_leaves", e.pos[i] + Vector3.UP * 2.0, {}])
		turn.world.push_event(["bosssfx", "roots_break", e.pos[i]])
	var near := turn.distance <= turn.reach
	var want := turn.to_target() if near else turn.way()
	var have := PlayerMotor.aim_dir(turn.yaw, 0.0)
	var angle := have.signed_angle_to(want, Vector3.UP) if want != Vector3.ZERO else 0.0
	var most := SHAGGY_TURN * turn.delta * turn.pace
	var look := have.rotated(Vector3.UP, clampf(angle, -most, most))
	turn.facing = look
	if turn.distance <= HOLD_FROM and turn.cast("roots_hold"):
		return true
	if turn.distance <= SWEEP_FROM and absf(angle) < 0.7 and turn.cast("roots_sweep"):
		return true
	if turn.distance > SHAGGY_CLOSE and absf(angle) < 1.2:
		turn.direction = look
	return true


## Goes from side to side, crouches and leaps at whoever looks away and springs back; alone, hides behind a thicket.
func _imp(turn: EnemyTurn) -> bool:
	var e := turn.world.enemies
	var i := turn.enemy
	var memory := turn.memory
	if e.hunt.flight[i] > 0.0:
		return true
	turn.facing = turn.to_target()
	memory.rest = float(memory.get("rest", POUNCE_REST * 0.4)) - turn.delta
	if memory.has("back"):
		memory.back -= turn.delta
		if memory.back <= 0.0:
			memory.erase("back")
			_spring_back(turn)
		return true
	# (A behaviour is not asked while its enemy casts, so this is the crouch being over.)
	if memory.has("pounce"):
		memory.erase("pounce")
		# (The crouch takes a while, longer when stunned in it: whoever it was may be gone, far off or up high by now,
		# and a leap would cross the map to reach them.)
		if _in_leap(turn):
			memory.back = BACK_AFTER
			e.hunt.leap(i, e.def_of(i), e.pos[i], turn.target, turn.target_position)
			return true
	if memory.rest <= 0.0 and turn.distance > POUNCE_NEAR and _in_leap(turn) and _unseen(turn) \
			and turn.cast("roots_pounce"):
		memory.pounce = true
		memory.rest = POUNCE_REST + float(i % 5) * 0.35
		return true
	if turn.attack():
		return true
	var cover := _cover(turn)
	if cover >= 0 and turn.distance > COVER_BREAK:
		var away := e.pos[cover] - turn.target_position
		away.y = 0.0
		var to := e.pos[cover] + away.normalized() * COVER_BEHIND - turn.position
		to.y = 0.0
		if to.length() > 0.7:
			turn.direction = to.normalized()
			turn.facing = Vector3.ZERO
		return true
	memory.swerve = float(memory.get("swerve", 0.0)) - turn.delta
	if memory.swerve <= 0.0:
		memory.side = -float(memory.get("side", 1.0 if i % 2 == 0 else -1.0))
		memory.swerve = turn.world.rng.randf_range(0.4, 0.75)
	if turn.distance > turn.reach * 0.7:
		var way := turn.way()
		turn.direction = way.rotated(Vector3.UP, memory.side * SWERVE) if turn.distance > SWERVE_NEAR else way
	return true


## Whether its target is near enough and level enough to be leapt at.
func _in_leap(turn: EnemyTurn) -> bool:
	return turn.distance < POUNCE_FAR and absf(turn.target_position.y - turn.position.y) < 1.5


## Whether its target is a player who is looking somewhere else.
func _unseen(turn: EnemyTurn) -> bool:
	var player: Player = turn.world.players.get(turn.target)
	return player != null and PlayerMotor.aim_dir(player.yaw, 0.0).dot(-turn.to_target()) < UNSEEN


## Off to the side and away, as quickly as it came; it does not turn its back on them.
func _spring_back(turn: EnemyTurn) -> void:
	var e := turn.world.enemies
	var i := turn.enemy
	var level := turn.world.level
	var away := -turn.to_target().rotated(Vector3.UP, turn.world.rng.randf_range(-0.7, 0.7))
	var to := e.pos[i] + away * BACK_FAR
	if level.distance_outside(to) > 0.0:
		return
	to.y = level.height_at(to.x, to.z)
	if absf(to.y - e.pos[i].y) > 2.0:
		return
	var yaw := e.yaw[i]
	e.hunt.leap(i, e.def_of(i), e.pos[i], 0, to)
	e.yaw[i] = yaw


## The thicket it hides behind: the nearest one, if none of its own kind is by; -1 for none. (A horde of them asks, so
## no enemy is walked through for each: the thickets are a list they share, their kind is asked of the grid.)
func _cover(turn: EnemyTurn) -> int:
	var memory := turn.memory
	var e := turn.world.enemies
	memory.look = float(memory.get("look", 0.0)) - turn.delta
	var held: int = memory.get("cover", -1)
	if memory.look > 0.0:
		return held if held >= 0 and e.alive[held] != 0 and e.gen[held] == memory.cover_gen else -1
	memory.look = COVER_LOOK + float(turn.enemy % 5) * 0.05
	var thicket := -1
	var best := COVER_REACH * COVER_REACH
	for other in _standing(turn.world):
		var d2 := e.pos[other].distance_squared_to(turn.position)
		if d2 <= best and _fellow(turn, other, "roots_shaggy"):
			best = d2
			thicket = other
	if thicket >= 0 and (_kin_within(turn, KIN_CLOSE) or _kin_within(turn, PACK_NEAR)):
		thicket = -1
	memory.cover = thicket
	memory.cover_gen = e.gen[thicket] if thicket >= 0 else 0
	return thicket


## The slots thickets stood in when last looked (one may have fallen since, or its slot been taken by another).
func _standing(world: World) -> PackedInt32Array:
	var since := world.run_time - _thickets_at
	if _thickets_world != world.get_instance_id() or since < 0 or since >= THICKETS_EVERY:
		_thickets_world = world.get_instance_id()
		_thickets_at = world.run_time
		_thickets.clear()
		var e := world.enemies
		for i in e.size:
			if e.alive[i] != 0 and e.def_of(i).id == "roots_shaggy":
				_thickets.append(i)
	return _thickets


## Whether `other` is a living `id` on the same side as the one asking.
func _fellow(turn: EnemyTurn, other: int, id: String) -> bool:
	var e := turn.world.enemies
	return other != turn.enemy and e.alive[other] != 0 and e.sides.side[other] == e.sides.side[turn.enemy] \
			and e.def_of(other).id == id


func _kin_within(turn: EnemyTurn, radius: float) -> bool:
	for other in turn.world.enemies.near_slots(turn.position, radius):
		if _fellow(turn, other, "roots_imp"):
			return true
	return false
