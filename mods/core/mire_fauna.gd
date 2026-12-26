extends RefCounted
## The creatures of the Warm Mire (planet `warm_mire`): mire_turtle, mire_fisher, mire_hermit. They lived on the bottom
## of the bog, so each uses the water.
##
## The turtle (mire_turtle) is the opposite of the natives' bulwark: its shell takes nearly all of what comes from
## behind, so it has to be fought from in front, where the claws are. It turns slowly, and a hard enough beating there
## makes it draw in (the shell covers it from every side) and then throw itself down on both claws. In water, untouched,
## it lies sunk like a tussock until somebody comes near.
##
## The fisher (mire_fisher) keeps to the water. It throws its spear in a high arc at where a player stands; whoever it
## hits is dragged a step towards the thrower. Then it has to come and take the spear back, hauling on the line: it does
## nothing else the while, and that is when to hit it.
##
## Both live only where the planet names them, so their own weight is 0.

const TURTLE := "mire_turtle"
const FISHER := "mire_fisher"
const HARPOON := "mire_harpoon"
const Harpoon := preload("mire_harpoon.gd")
const Hermit := preload("mire_hermit.gd")
const PLANET := "warm_mire"

## The turtle wakes to whoever comes this near, metres, and will not lie waiting in the water longer than this, seconds.
const WAKE := 7.0
const PATIENCE := 14.0
## A turtle that has woken is stiff: this much of its health is left. It is also how the clients know to draw it standing
## (EnemyDef.bearings reads health), so it must lie under BEARING by more than the step health is sent in (1/63).
const STIFF := 0.96
const BEARING := 0.975
## Radians a second it turns.
const TURN := 1.7
## This much of its health lost in a short while, in front of it, and it draws in; what it has been dealt is forgotten
## at this share of its health a second.
const STRUCK := 0.13
const FORGET := 0.05
## Behind this many degrees off its front the shell takes this share of a blow; drawn in, this share from anywhere.
const BEHIND := 100.0
const SHELL := 0.78
const DRAWN := 0.6
const SPARK_EVERY := 0.25
const EYES := Color(1.0, 0.86, 0.5)

## The fisher throws between these distances, metres; nearer it stabs, farther it comes closer.
const THROW_FROM := 4.5
const THROW_TO := 14.0
## After this many throws that have not got it to its spear it gives up waiting in the water and comes on, until it is
## near again.
const THROWS := 2
## Where the spear lands is this wide, metres.
const CIRCLE := 1.6
## Going after its spear it stops this far from it: the model reaches that far ahead.
const FETCH_REACH := 1.8
## A drop deeper than this, metres, or a step up higher than anything walks, and it lets the line go where it is.
const FETCH_DROP := 1.3
## The turtle falls on nobody who is this much higher than it, metres.
const SLAM_UP := 3.0
## How hard one hit is dragged towards the thrower, m/s along the ground and up.
const TUG := 8.0
const TUG_UP := 2.5

var api: ModApi
## The boss of the planet; held, for what is registered calls into it.
var _hermit: Hermit
## slot -> the match time its shell last rang.
var _rang: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_attacks()
	_register_enemies()
	api.on("damage.before", _shell)
	api.on("damage.before", _tug)
	api.fauna(PLANET, {TURTLE: 0.35, FISHER: 0.167})
	_hermit = Hermit.new(api)
	_hermit.register()


## The game's own recordings, under names of their own for their own captions.
func _register_sounds() -> void:
	_sound("mire_turtle_warn", "grabber_warn", 3, -1.0, {"max_voices": 3, "min_interval": 0.15, "max_distance": 45.0,
		"priority": 1, "subtitle": "CAPTION_MIRE_TURTLE"})
	_sound("mire_fisher_throw", "spitter_spit", 4, -3.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 45.0,
		"priority": 1, "subtitle": "CAPTION_MIRE_FISHER"})
	_sound("mire_fisher_splash", "spitter_splash", 4, -3.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 45.0})


func _sound(id: String, of: String, variants: int, volume_db: float, extra: Dictionary) -> void:
	var files: Array = []
	for i in variants:
		files.append("sounds/enemies/%s_%02d.wav" % [of, i + 1])
	var d := {"id": id, "files": files, "volume_db": volume_db}
	d.merge(extra)
	api.sound(d)


func _register_attacks() -> void:
	api.enemy_attack({"id": "mire_slam", "anim": "slam", "shape": "cone", "reach": 3.6, "angle": 55.0, "damage": 28.0,
		"windup": 1.25, "recover": 1.4, "cooldown": 6.0, "max_range": 4.5, "knock": 6.0, "knock_up": 4.0,
		"warn_sound": "mire_turtle_warn", "hit_sound": "boulder_impact"})
	api.attack_shape({"id": HARPOON, "outline": _landing, "hold": _haul})
	api.enemy_attack({"id": HARPOON, "anim": "throw", "shape": HARPOON, "at": "target", "radius": CIRCLE, "damage": 18.0,
		"windup": 1.25, "recover": 0.8, "duration": 4.5, "cooldown": 7.0, "min_range": THROW_FROM, "max_range": THROW_TO,
		"warn_sound": "mire_fisher_throw", "hit_sound": "mire_fisher_splash", "warn_view": _show_harpoon})


func _register_enemies() -> void:
	api.enemy({
		"id": TURTLE,
		"faction": Fauna.FACTION,
		"health": 230.0,
		"speed": 2.3,
		"damage": 15.0,
		"attack_range": 2.4,
		"attack_cooldown": 2.0,
		"radius": 0.95,
		"height": 2.2,
		"cost": 22.0,
		"gold": 16.0,
		"min_difficulty": 1.4,
		"weight": 0.0,
		"control_resist": 40.0,
		"mass": 5.0,
		"color": EYES,
		"model": "models/mire_turtle.glb",
		"bearings": [BEARING],
		"water": {"speed": 1.35, "dry": 0.85},
		"behavior": _turtle,
		"attack_sound": "golem_throw",
		"death_sound": "golem_death",
		"remains": "ashes",
	})
	api.enemy({
		"id": FISHER,
		"faction": Fauna.FACTION,
		"health": 85.0,
		"speed": 3.2,
		"damage": 10.0,
		"attack_range": 2.6,
		"attack_cooldown": 1.8,
		"radius": 0.65,
		"height": 2.6,
		"cost": 45.0,
		"gold": 11.0,
		"min_difficulty": 1.2,
		"weight": 0.0,
		"color": EYES,
		"model": "models/mire_fisher.glb",
		"water": {"speed": 1.25, "dry": 0.85},
		"behavior": _fisher,
		"attack_sound": "golem_throw",
		"death_sound": "grabber_death",
		"remains": "ashes",
	})


## Lies sunk in the water until somebody is near; then comes on behind its face, turning slowly, swipes, and answers a
## beating from in front by drawing in and falling on whoever gave it.
func _turtle(turn: EnemyTurn) -> bool:
	var e := turn.world.enemies
	var i := turn.enemy
	var memory := turn.memory
	var whole := e.max_hp[i]
	var lost := maxf(float(memory.get("hp", whole)) - e.hp[i], 0.0)
	memory.sting = maxf(float(memory.get("sting", 0.0)) - whole * FORGET * turn.delta, 0.0) + lost
	var awake: bool = memory.get("awake", false)
	if not awake:
		var waiting := e.hp[i] >= whole and turn.distance > WAKE and _wet(turn.world.level, e.pos[i]) \
				and float(memory.get("waited", 0.0)) < PATIENCE
		if waiting:
			memory.waited = float(memory.get("waited", 0.0)) + turn.delta
			memory.hp = e.hp[i]
			return true
		if e.hp[i] < whole or turn.distance <= WAKE:
			memory.awake = true
			e.hp[i] = minf(e.hp[i], whole * STIFF)
	memory.hp = e.hp[i]
	var want := turn.way() if turn.distance > 3.0 else turn.to_target()
	var have := PlayerMotor.aim_dir(turn.yaw, 0.0)
	var angle := have.signed_angle_to(want, Vector3.UP) if want != Vector3.ZERO else 0.0
	var most := TURN * turn.delta * turn.pace
	var look := have.rotated(Vector3.UP, clampf(angle, -most, most))
	turn.facing = look
	# Only with somebody to fall on: shot from afar it comes on as it is, and its front stays soft.
	var near: bool = turn.distance <= (Content.enemy_attacks["mire_slam"] as EnemyAttackDef).max_range \
			and turn.target_position.y - e.pos[i].y < SLAM_UP
	if float(memory.sting) >= whole * STRUCK and near and absf(angle) < 0.9 and turn.cast("mire_slam"):
		memory.sting = 0.0
		return true
	if turn.distance > turn.reach * 0.7 and absf(angle) < 1.3:
		turn.direction = look
	if absf(angle) < 0.8:
		turn.attack()
	return true


## Whether the ground at `p` is under water: the black water of the bog (a sea that never moves), a river or a pool.
func _wet(level: Level, p: Vector3) -> bool:
	return (level.tide != null and level.tide.floods(p)) or level.is_water(p.x, p.z)


## Whether the turtle has drawn in and is about to fall.
func _drawn(world: World, slot: int) -> bool:
	return world.enemy_attacks.casts.any(func(c: Dictionary) -> bool:
		return c.slot == slot and c.def.id == "mire_slam" and c.time > 0.0)


## The shell: a blow of a player that comes from behind glances off it, and while it is drawn in every blow does.
func _shell(ctx: Dictionary) -> void:
	if ctx.target.kind != "enemy" or ctx.attacker.get("kind") != "player" or ctx.proc <= 0.0 \
			or ctx.tags.get("dot", false):
		return
	var world: World = ctx.world
	var e := world.enemies
	var slot: int = ctx.target.id
	if e.defs[e.etype[slot]].id != TURTLE:
		return
	var from := world.ref_pos(ctx.attacker)
	var ahead := PlayerMotor.aim_dir(e.yaw[slot], 0.0)
	var to := Vector2(from.x - e.pos[slot].x, from.z - e.pos[slot].z)
	var off := rad_to_deg(absf(Vector2(ahead.x, ahead.z).angle_to(to)))
	var taken := SHELL if off > BEHIND else (DRAWN if _drawn(world, slot) else 0.0)
	if taken <= 0.0:
		return
	ctx.amount *= 1.0 - taken
	_ring(world, slot, from)


## The knock of a blow on the shell, on the side it came from.
func _ring(world: World, slot: int, from: Vector3) -> void:
	var now := MatchClock.now()
	if absf(now - float(_rang.get(slot, -10.0))) < SPARK_EVERY:
		return
	_rang[slot] = now
	var e := world.enemies
	var at := e.center_of(slot)
	var out := from - at
	out.y = 0.0
	at += out.normalized() * e.radius_of(slot)
	world.push_event(["bosssfx", "army_block", at])
	world.push_event(["vfx", "burst", at, {"color": Color(0.75, 0.62, 0.35), "size": 0.7}])


## Keeps off and throws while its target is in reach of the throw, in the water if there is any about; the rest is as
## the game would have it: up to them from afar, and the spear's points from near.
func _fisher(turn: EnemyTurn) -> bool:
	var memory := turn.memory
	var world := turn.world
	var at := world.enemies.pos[turn.enemy]
	var spear: Vector3 = _fetching(world, turn.enemy)
	if spear.is_finite():  # walking up to it, and nothing else
		memory.spear = spear
		turn.direction = Vector3(spear.x - at.x, 0.0, spear.z - at.z).normalized()
		turn.facing = turn.direction
		return true
	if memory.has("spear"):  # the line is let go: did it get there?
		var left: Vector3 = memory.spear - at
		if Vector2(left.x, left.z).length() <= FETCH_REACH:
			memory.throws = 0
		memory.erase("spear")
	if turn.distance < THROW_FROM:
		memory.throws = 0
		return false
	if turn.distance > THROW_TO or int(memory.get("throws", 0)) >= THROWS:
		return false
	if turn.cast(HARPOON):
		memory.throws = int(memory.get("throws", 0)) + 1
		return true
	if _wet(world.level, at):
		turn.facing = turn.to_target()
		return true
	# Out of the water between throws: to the nearest of it that keeps the target in the throw's reach.
	for k in 8:
		var way := turn.to_target().rotated(Vector3.UP, TAU * k / 8.0 + PI * 0.5)
		var pool := at + way * 4.0
		var off := Vector2(turn.target_position.x - pool.x, turn.target_position.z - pool.z).length()
		if off >= THROW_FROM and off <= THROW_TO and _wet(world.level, pool):
			turn.direction = way
			turn.facing = way
			return true
	return false


## The circle the spear comes down in.
func _landing(telegraph: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 16:
		out.append(Vector2.from_angle(TAU * i / 16.0) * float(telegraph.radius))
	return out


## The spear has landed: the line is in the fisher's hands, and it is free once it stands over the spear. It walks there
## itself (_fisher), as anything walks, so walls, tosses, holds and stuns are the game's to see to; before a wall or a
## drop it lets the line go.
func _haul(world: World, telegraph: Dictionary, slot: int, _dt: float) -> bool:
	var e := world.enemies
	if slot < 0:
		return false
	var spear: Vector3 = telegraph.points[0]
	var at := e.pos[slot]
	var to := Vector3(spear.x - at.x, 0.0, spear.z - at.z)
	var done := to.length() <= FETCH_REACH
	if not done and e.tossed[slot] == 0 and e.hold_time[slot] <= 0.0:
		var ahead := at + to.normalized() * (e.radius_of(slot) + 0.3)
		var step := world.level.height_at(ahead.x, ahead.z) - at.y
		done = step > EnemyWorld.STEP_UP or step < -FETCH_DROP
	# The attack roots its caster: not while there is walking to do. Only once, so that what roots it later (getting up
	# after a toss) stays; let go, it takes the attack's own recovery.
	if done:
		e.rooted[slot] = (Content.enemy_attacks[HARPOON] as EnemyAttackDef).recover
	elif not telegraph.has("walking"):
		telegraph.walking = true
		e.rooted[slot] = 0.0
	return not done


## Where the spear lies that the fisher in `slot` is hauling itself to; not finite when it is hauling none.
func _fetching(world: World, slot: int) -> Vector3:
	for c: Dictionary in world.enemy_attacks.casts:
		if c.slot == slot and c.gen == world.enemies.gen[slot] and c.def.id == HARPOON and c.time <= 0.0:
			return c.telegraph.points[0]
	return Vector3.INF


## Whoever the spear hits is dragged a step towards the one who threw it, and so towards its water.
func _tug(ctx: Dictionary) -> void:
	if ctx.tags.get("enemy_attack", "") != HARPOON or ctx.target.kind != "player" or ctx.attacker.get("kind") != "enemy":
		return
	var world: World = ctx.world
	var p: Player = world.players.get(ctx.target.id)
	if p == null:
		return
	var to := world.enemies.pos[ctx.attacker.id] - p.position
	to.y = 0.0
	ctx.tags["knock"] = to.normalized() * TUG + Vector3(0.0, TUG_UP, 0.0)


func _show_harpoon(world: World, telegraph: Dictionary, node: Node3D) -> void:
	var spear := Harpoon.new()
	node.add_child(spear)
	spear.setup(world, telegraph)
