extends RefCounted
## The creatures of the Warm Mire (planet `warm_mire`): mire_turtle, mire_fisher, mire_hermit. They lived on the bottom
## of the bog, so each uses the water.
##
## The turtle (mire_turtle) is the opposite of the natives' bulwark: its shell takes nearly all of what comes from
## behind, so it has to be fought from in front, where the claws are. It turns slowly, and a hard enough beating there
## makes it draw in (the shell covers it from every side) and then throw itself down on both claws. In water, untouched,
## it lies sunk like a tussock until somebody comes near. It lives only where the planet names it, so its own weight
## is 0.

const TURTLE := "mire_turtle"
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

var api: ModApi
## slot -> the match time its shell last rang.
var _rang: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_attacks()
	_register_enemies()
	api.on("damage.before", _shell)
	api.fauna(PLANET, {TURTLE: 0.35})


## The game's own recordings, under names of their own for their own captions.
func _register_sounds() -> void:
	_sound("mire_turtle_warn", "grabber_warn", 3, -1.0, {"max_voices": 3, "min_interval": 0.15, "max_distance": 45.0,
		"priority": 1, "subtitle": "CAPTION_MIRE_TURTLE"})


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
	if float(memory.sting) >= whole * STRUCK and absf(angle) < 0.9 and turn.cast("mire_slam"):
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
