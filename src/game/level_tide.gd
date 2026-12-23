class_name LevelTide
extends RefCounted
## The tide of the level being played (Level.tide), on the server and on every client: how high the sea stands now,
## and how it holds whoever stands in it. Who moves asks `share_at` for their feet; the server alone decides what that
## means for enemies, a client predicts its own hero by the same clock. Mods hear "tide.changed" and change the tide
## of a level in "level.tide".

var clock: TideClock
## Height of the sea now, metres; its phase (TideClock.LOW...) and the seconds left of it.
var height := 0.0
var phase := ""
var left := 0.0
## The sea was called away from its clock (World.call_tide): {"from", "height", "since" (run time), "seconds",
## "release": back to the clock instead of to "height"}. Empty: the clock alone.
var called: Dictionary = {}
var _level: Node


func _init(p_level: Node, p_clock: TideClock, time: float) -> void:
	_level = p_level
	clock = p_clock
	var now := clock.at(time)
	height = now.height
	phase = now.phase
	left = now.left


## The tide of a level of `planet`, or null: no planet, none in it, or a mod took it away. info: of the level.
static func of(planet: PlanetDef, level: Node, run_seed: int, info: Dictionary) -> LevelTide:
	if planet == null or planet.tide.is_empty():
		return null
	var ctx := {"level": level, "tide": planet.tide.duplicate(), "seed": run_seed, "stage": info.get("stage", 0),
		"planet": planet.id, "data": info.get("data", {})}
	Hooks.emit("level.tide", ctx)
	if (ctx.tide as Dictionary).is_empty():
		return null
	var start := float(info.get("time", 0.0))
	return LevelTide.new(level, TideClock.new(run_seed, start, ctx.tide), start)


## The server's call, the same on every side: from there on the sea goes where it says (see `called`).
func answer(call: Dictionary) -> void:
	called = call


## Brings the sea to where it is at `time` of the run. Calling it again with the same time changes nothing.
func advance(time: float) -> void:
	var now := clock.at(time)
	if not called.is_empty():
		_follow(now, time)
	height = now.height
	left = now.left
	if now.phase != phase:
		phase = now.phase
		Hooks.emit("tide.changed", {"level": _level, "phase": phase, "height": height, "time": time, "n": now.n})


## Lays the call over what the clock says: the sea on its way there, then holding, or back on the clock.
func _follow(now: Dictionary, time: float) -> void:
	var seconds := maxf(float(called.seconds), 0.01)
	var k := clampf((time - float(called.since)) / seconds, 0.0, 1.0)
	var release: bool = called.release
	if release and k >= 1.0:
		called = {}
		return
	var to: float = now.height if release else float(called.height)
	var rising: bool = to > float(called.from)
	now.height = lerpf(float(called.from), to, smoothstep(0.0, 1.0, k))
	if k < 1.0:
		now.phase = TideClock.RISING if rising else TideClock.FALLING
		now.left = seconds * (1.0 - k)
	elif not release:
		now.phase = TideClock.HIGH if to > lerpf(float(clock.rules.low), float(clock.rules.high), 0.5) else TideClock.LOW
		now.left = 0.0


## How deep the sea is over `p`, metres; 0 for whoever is above it.
func depth_at(p: Vector3) -> float:
	return maxf(height - p.y, 0.0)


## Share of its speed kept by whoever has its feet at `p`.
func share_at(p: Vector3) -> float:
	return 1.0 if p.y >= height else clock.share(height - p.y)


## Ground that the sea covers when it is in: nothing to open or take should lie there.
func floods(p: Vector3) -> bool:
	return p.y < float(clock.rules.high)
