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


## Brings the sea to where it is at `time` of the run. Calling it again with the same time changes nothing.
func advance(time: float) -> void:
	var now := clock.at(time)
	height = now.height
	left = now.left
	if now.phase != phase:
		phase = now.phase
		Hooks.emit("tide.changed", {"level": _level, "phase": phase, "height": height, "time": time, "n": now.n})


## How deep the sea is over `p`, metres; 0 for whoever is above it.
func depth_at(p: Vector3) -> float:
	return maxf(height - p.y, 0.0)


## Share of its speed kept by whoever has its feet at `p`.
func share_at(p: Vector3) -> float:
	return 1.0 if p.y >= height else clock.share(height - p.y)


## Ground that the sea covers when it is in: nothing to open or take should lie there.
func floods(p: Vector3) -> bool:
	return p.y < float(clock.rules.high)
