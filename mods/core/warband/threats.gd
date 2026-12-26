extends RefCounted
## What the warband has to get out of the way of: the heroes' shots in the air, the ground they spoil, and the blows of
## its own bosses, which fling everybody about.
##
## A shot is told of once, as it is launched, and every enemy near its way decides once whether it sees it coming. It
## needs a moment for that, so a shot from close by always hits.

const Kind := preload("kind.gd")

## Before this many seconds nobody reacts; the slower ones take SLOWER more.
const REACTION := 0.16
const SLOWER := 0.02
## A straight shot is dodged when it is this near, seconds away, and no later than LAST.
const FIRST := 0.75
const LAST := 0.1
## Passing farther beside the body than this it is no threat, metres.
const NARROWLY := 0.55
## A sidestep: a jerk of this many m/s, which slides the body most of a metre, then so many seconds of running the same
## way; and seconds before the next.
const JERK := 17.0
const RUN_ON := 0.35
const REST := 1.7
## Where a lob comes down is worked out in steps this long, seconds.
const LOB_STEP := 0.06
const LOB_LONGEST := 3.0
## How far outside a splash a body wants to be, metres.
const CLEAR := 0.8
## No more shots than this are watched at once: a hail is not dodged.
const MOST := 32


class Shot:
	var from := Vector3.ZERO
	var velocity := Vector3.ZERO
	var born := 0.0
	var until := 0.0
	## Metres it bursts round where it lands; 0 for one that has to touch.
	var splash := 0.0
	var lands := Vector3.ZERO
	var size := 0.0
	## Slot -> true: has made up its mind about it.
	var met: Dictionary = {}


class Zone:
	var at := Vector3.ZERO
	var radius := 0.0
	var until := 0.0


var world: World
var shots: Array[Shot] = []
var zones: Array[Zone] = []


func _init(p_world: World) -> void:
	world = p_world


func clear() -> void:
	shots.clear()
	zones.clear()


func step() -> void:
	var now := world.run_time
	for k in range(shots.size() - 1, -1, -1):
		if shots[k].until <= now:
			shots.remove_at(k)
	for k in range(zones.size() - 1, -1, -1):
		if zones[k].until <= now:
			zones.remove_at(k)


## A hero has fired or thrown something ("projectile.launch").
func launched(ctx: Dictionary) -> void:
	if shots.size() >= MOST or ctx.cancel:
		return
	var def: ProjectileDef = Content.projectiles.get(ctx.projectile)
	if def == null or (ctx.velocity as Vector3).length_squared() < 1.0:
		return
	var shot := Shot.new()
	shot.from = ctx.position
	shot.velocity = ctx.velocity
	shot.born = world.run_time
	shot.size = def.radius * float(ctx.size)
	shot.splash = def.splash_radius * float(ctx.size)
	shot.until = shot.born + minf(float(ctx.life), LOB_LONGEST)
	if shot.splash > 0.0:
		_land(shot, float(ctx.gravity))
	shots.append(shot)


## Ground nobody should stand on for so many seconds.
func spoil(at: Vector3, radius: float, seconds: float) -> void:
	var zone := Zone.new()
	zone.at = at
	zone.radius = radius
	zone.until = world.run_time + seconds
	zones.append(zone)


## Whether enemy `i` gets out of the way of a shot now. `memory` is its own; "warband_run" is set there for as long as it
## has to keep running, as [until, direction].
func dodge(i: int, kind: Kind, memory: Dictionary) -> bool:
	if shots.is_empty() or kind.role == Kind.Role.STILL:
		return false
	var e := world.enemies
	var now := world.run_time
	var middle := e.center_of(i)
	var wide := e.radius_of(i)
	for shot in shots:
		var age := now - shot.born
		if age < REACTION + SLOWER * (i % 5) or shot.met.has(i):
			continue
		if shot.splash > 0.0:
			var off := middle - shot.lands
			off.y = 0.0
			var danger := shot.splash + wide + CLEAR
			if off.length_squared() >= danger * danger:
				continue
			shot.met[i] = true
			# Even the heavy walk out of where a lob comes down; the nimble leap.
			var out := off.normalized() if off.length_squared() > 0.04 else _across(shot.velocity, i)
			memory.warband_run = [shot.until + 0.1, out]
			if _sees(i, kind, memory):
				_skip(i, out, memory)
				return true
			continue
		var way := shot.velocity
		var speed := way.length()
		var dir := way / speed
		var to := middle - (shot.from + way * age)
		var along := to.dot(dir)
		if along <= 0.0:
			shot.met[i] = true
			continue
		var left := along / speed
		if left > FIRST:
			continue
		var beside := to - dir * along
		if beside.length() > wide + shot.size + NARROWLY:
			continue
		shot.met[i] = true
		if left < LAST or not _sees(i, kind, memory):
			continue
		beside.y = 0.0
		var aside := _across(way, i)
		if beside.length_squared() > 0.01 and beside.dot(aside) < 0.0:
			aside = -aside
		_skip(i, aside, memory)
		return true
	return false


## The way out of the spoilt ground a body stands on, or along it if it was about to walk in; `wanted` if there is none.
func round_zones(p: Vector3, wanted: Vector3) -> Vector3:
	for zone in zones:
		var off := Vector3(p.x - zone.at.x, 0.0, p.z - zone.at.z)
		var far := off.length()
		if far >= zone.radius + 2.0:
			continue
		var out := off / far if far > 0.1 else Vector3.RIGHT
		if far < zone.radius + 0.5:
			return out
		var inward := wanted.dot(out)
		if inward < 0.0:
			wanted -= out * inward
	return wanted


func _sees(i: int, kind: Kind, memory: Dictionary) -> bool:
	if kind.nimble <= 0.0 or float(memory.get("warband_rest", 0.0)) > world.run_time or world.enemies.rooted[i] > 0.0 \
			or world.enemies.radius_of(i) >= Kind.HEAVY_RADIUS:
		return false
	return world.rng.randf() < kind.nimble


func _skip(i: int, way: Vector3, memory: Dictionary) -> void:
	memory.warband_rest = world.run_time + REST
	# The shove is shared out by weight; a sidestep is as wide for every body that takes one.
	var share := world.enemies.shoves.give(i)
	if share > 0.0:
		world.enemies.knock(i, way * JERK / share)
	if not memory.has("warband_run"):
		memory.warband_run = [world.run_time + RUN_ON, way]


## To one side of a flight, every other enemy to the other.
func _across(way: Vector3, i: int) -> Vector3:
	var side := Vector3(-way.z, 0.0, way.x)
	if side.length_squared() < 0.0001:
		return Vector3.RIGHT
	return side.normalized() * (1.0 if i % 2 == 0 else -1.0)


## Where a shot that bursts comes down, and when.
func _land(shot: Shot, gravity: float) -> void:
	var p := shot.from
	var v := shot.velocity
	var t := 0.0
	var longest := shot.until - shot.born
	while t < longest:
		var next := ProjectileMotion.advance(p, v, gravity, LOB_STEP)
		p = next[0]
		v = next[1]
		t += LOB_STEP
		if ProjectileMotion.blocked(world.level, p):
			break
	shot.lands = p
	shot.until = shot.born + t
