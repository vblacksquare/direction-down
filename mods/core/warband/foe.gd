extends RefCounted
## One living hero as the warband sees them: where they stand, where they are going, how well that can be trusted, what
## they can still answer with, and where they aim.

const Lessons := preload("lessons.gd")

## Seconds between two notes of the hero's way, and how many of them make up the stretch it is judged by.
const NOTE_EVERY := 0.1
const NOTES := 6
## Of a hero slower than this, m/s, nothing is learnt.
const LEARNS_FROM := 2.0
## Farther ahead than this nobody guesses, seconds.
const FARTHEST := 1.6
## A jump of this many m/s is no run: the hero was moved (a new level, a revival).
const MOVED := 70.0
## Feet higher than this over the ground: in the air, and out of reach of what strikes the ground.
const OFF := 0.6
const ALOFT := 3.0
## One who soars (Heroes "soars") does so until they are down to this share of that height.
const COMES_DOWN := 0.75
## So much farther than their weapon reaches nobody is hurt by it, metres: a body has a width, and the hero moves.
const CLEAR_OF := 3.0
## A ledge this much higher ahead stops the hero.
const LEDGE := 2.0
const GRAVITY := 24.0
## An ability that is back within this many seconds counts as ready.
const NEARLY := 0.35
## The aim is on a body when it points no farther beside it than this, metres.
const AIM_WIDE := 1.3

var world: World
var player: Player
var peer := 0
## What was learnt of this player in this run; the mind keeps it when they die.
var lessons: Lessons
## Heroes, with what was learnt.
var profile: Dictionary:
	get:
		return lessons.profile
var at := Vector3.ZERO
## Smoothed over about a tenth of a second.
var velocity := Vector3.ZERO
## Feet over the ground below, metres; less than 0 under an arch.
var height := 0.0
## Whether it flies, or hangs on a wall, and goes on as it goes.
var weightless := false
## Out of reach of what strikes the ground.
var aloft := false
## So high up that whoever has nothing to reach them with is only a target (Heroes "soars").
var soaring := false
## 0 to 1.1: how much of the way they seem to go they do go. Whoever dances from side to side ends near 0, a runner at 1.
var steady := 1.0
## Share of health left.
var health := 1.0
var eye := Vector3.ZERO
var aim := Vector3.FORWARD
var firing := false
## Nothing left to answer a rush with (Heroes "answers", "mana").
var open := false
## Metres round them that are deadly now (Heroes "novas").
var nova := 0.0
## Bringing somebody back: they stand still and look elsewhere.
var kneeling := false

## How far their weapon reaches, metres.
var _reach := 0.0
var _notes: Array[Array] = []
var _note_in := 0.0


func _init(p: Player, p_lessons: Lessons) -> void:
	player = p
	lessons = p_lessons
	peer = p.peer_id
	world = p.world
	at = p.position


## Looks at the hero again, `dt` seconds after the last time.
func look(dt: float) -> void:
	var was := at
	at = player.position
	var moved := (at - was) / maxf(dt, 0.0001)
	if moved.length_squared() > MOVED * MOVED:
		velocity = Vector3.ZERO
		_notes.clear()
	else:
		velocity = velocity.lerp(moved, minf(dt * 12.0, 1.0))
	height = at.y - world.level.height_at(at.x, at.z)
	weightless = float(player.stats.get("flight", 0.0)) > 0.0 and height > OFF \
		or SurfaceWalk.normal(player.motor) != Vector3.ZERO
	aloft = height > ALOFT
	var soars := float(profile.get("soars", 0.0))
	soaring = soars > 0.0 and weightless and height > soars * (COMES_DOWN if soaring else 1.0)
	health = clampf(player.hp / maxf(float(player.stats.get("max_health", 100.0)), 1.0), 0.0, 1.0)
	eye = player.eye()
	aim = PlayerMotor.aim_dir(player.yaw, player.pitch)
	var trigger := carried(profile.trigger) if profile.trigger != "" else ""
	firing = trigger != "" and Abilities.held(player.last_frame, trigger)
	_reach = number(trigger, "reach", (Content.abilities[trigger] as AbilityDef).reach) if trigger != "" else 0.0
	_judge()
	_note(dt)


## Where they will be in so many seconds, as far as they can be trusted to go on. Feet.
func ahead(seconds: float) -> Vector3:
	var t := clampf(seconds, 0.0, FARTHEST)
	# What they do in the next instant is sure; what they do in a second is a habit.
	var trust := lerpf(1.0, steady, clampf(t / (NOTE_EVERY * NOTES), 0.0, 1.0))
	var way := velocity * t * trust
	var p := world.level.clamp_inside(at + Vector3(way.x, 0.0, way.z))
	var ground := world.level.height_at(p.x, p.z)
	if height < -OFF:  # under an arch, which the height map knows only the top of
		return Vector3(p.x, at.y, p.z)
	if weightless:
		return Vector3(p.x, maxf(at.y + way.y, ground), p.z)
	if ground > at.y + LEDGE:
		p = at.lerp(p, 0.3)
		ground = minf(world.level.height_at(p.x, p.z), at.y)
	if height <= OFF:
		return Vector3(p.x, ground, p.z)
	return Vector3(p.x, maxf(at.y + velocity.y * t - 0.5 * GRAVITY * t * t, ground), p.z)


## Where they were going lately, flat; zero for one who stands.
func course() -> Vector3:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	return flat.normalized() if flat.length_squared() > 1.0 else Vector3.ZERO


## Metres along the ground from the hero at which their weapon no longer reaches a body whose middle is at the height `y`: the
## higher they are, the less. 0 if they are too high to reach it at all.
func refuge(y: float) -> float:
	var far := _reach + CLEAR_OF
	var up := eye.y - y
	return sqrt(maxf(far * far - up * up, 0.0))


## Which way they look, flat.
func gaze() -> Vector3:
	return PlayerMotor.aim_dir(player.yaw, 0.0)


## Whether they point at a body whose middle is at `p`.
func aims_at(p: Vector3) -> bool:
	var to := p - eye
	var along := to.dot(aim)
	return along > 0.5 and (to - aim * along).length_squared() < AIM_WIDE * AIM_WIDE


## The ability the player has for the one a profile names: itself, or what a shard of a dead star has made of it. "" for none.
func carried(id: String) -> String:
	if player.ability_state.has(id):
		return id
	var root := _root(id)
	for other: String in player.ability_state:
		if _root(other) == root:
			return other
	return ""


## A number of an ability at the level that number stands at (levels raise them one by one), `known` if it has no such.
func number(id: String, name: String, known: float) -> float:
	var def: AbilityDef = Content.abilities.get(id)
	return def.upgrade(name, player.level_of(id, name)) if def and def.upgrades.has(name) else known


## The ground an ability spoils (Heroes "fields") as [radius, seconds], [] for none. One that a shard has changed spoils as
## much as its own numbers say.
func field_of(id: String) -> Array:
	var root := _root(id)
	if not profile.fields.has(root):
		return []
	var known: Array = profile.fields[root] if id == root else [0.0, 0.0]
	var out := [number(id, "radius", known[0]), number(id, "time", known[1])]
	return out if out[0] > 0.0 and out[1] > 0.0 else []


static func _root(id: String) -> String:
	var def: AbilityDef = Content.abilities.get(id)
	return def.root() if def else id


## Seconds until an ability can be used, 0 if it can, INF for one they do not have.
func ready_in(id: String) -> float:
	var state: Array = player.ability_state.get(carried(id), [])
	if state.is_empty():
		return INF
	return 0.0 if int(state[0]) > 0 else maxf(float(state[1]), 0.01)


## Whether an ability is away for more than a moment, or there is no mana for it.
func _spent(id: String) -> bool:
	var def: AbilityDef = Content.abilities.get(carried(id))
	return ready_in(id) > NEARLY or (def != null and player.mana < Abilities.cost_of(def, player.stats, player.level_of(id, "mana_cost")))


func _judge() -> void:
	var mana := player.mana / maxf(float(player.stats.get("max_mana", 1.0)), 1.0)
	open = float(profile.mana) > 0.0 and mana < float(profile.mana)
	if not open and not (profile.answers as Array).is_empty():
		open = (profile.answers as Array).all(_spent)
	nova = 0.0
	for id: String in profile.novas:
		if ready_in(id) <= NEARLY:
			var now := carried(id)
			# One that a shard has changed is deadly round them only if it has a radius.
			nova = maxf(nova, number(now, "radius", float(profile.novas[id]) if now == id else 0.0))
	kneeling = world.players.values().any(func(p: Player) -> bool:
		return not p.alive and p.revive_progress > 0.0 and p.position.distance_squared_to(at) < 9.0)


func _note(dt: float) -> void:
	_note_in -= dt
	if _note_in > 0.0:
		return
	_note_in += NOTE_EVERY
	_notes.append([at, velocity])
	if _notes.size() <= NOTES:
		return
	_notes.pop_front()
	var from: Vector3 = _notes[0][0]
	var going: Vector3 = _notes[0][1]
	going.y = 0.0
	if going.length_squared() < LEARNS_FROM * LEARNS_FROM:
		return
	var went := (at - from).dot(going) / (going.length_squared() * NOTE_EVERY * (NOTES - 1))
	steady = lerpf(steady, clampf(went, 0.0, 1.1), 0.12)
