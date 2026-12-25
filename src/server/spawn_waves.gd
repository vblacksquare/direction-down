class_name SpawnWaves
extends RefCounted
## Server: the pace of a level, by which the director gets its credits. A level begins with a calm: few enemies come and
## there is time to look round. Then they come in waves, each larger than the one before, with a thin stream between
## them. The next level begins calm again.
##
## All of its numbers are rules (Dials.RULES "calm_*", "spawn_wave_*"); without a calm and with "spawn_wave_every" at 0
## enemies come in an even stream.
##
## Hook: "director.wave" (ctx.wave, ctx.credits).

var world: World
## Seconds the director has been at work on this level.
var time := 0.0
## Waves that have come on this level.
var wave := 0
## Seconds to the next wave once the calm is over.
var _until := 0.0
## Credits of the waves that are still to be handed out, and how many of them a second.
var _left := 0.0
var _pour := 0.0


func _init(p_world: World) -> void:
	world = p_world


## Another level, or another run.
func reset() -> void:
	time = 0.0
	wave = 0
	_until = 0.0
	_left = 0.0
	_pour = 0.0


## Whether the level is still in its calm.
func calm() -> bool:
	return time < Dials.of("calm_time")


## How many times as much as in the first wave comes now.
func growth() -> float:
	return 1.0 + minf(Dials.of("spawn_wave_growth") * maxi(wave - 1, 0), Dials.of("spawn_wave_growth_max"))


## The credits of the next `dt` seconds for a director that earns `rate` a second.
func step(dt: float, rate: float) -> float:
	var still := calm()
	time += dt
	if still:
		return dt * rate * Dials.of("calm_rate")
	var every := Dials.of("spawn_wave_every")
	if every <= 0.0:
		return dt * rate + _take(dt)
	if _until <= 0.0:
		_until += every
		_begin_wave(rate * every)
	_until -= dt
	return dt * rate * (1.0 - Dials.of("spawn_wave_share")) * growth() + _take(dt)


## `income`: what the director earns until the wave after this one.
func _begin_wave(income: float) -> void:
	wave += 1
	var ctx := {"world": world, "wave": wave, "credits": income * Dials.of("spawn_wave_share") * growth()}
	Hooks.emit("director.wave", ctx)
	_left += maxf(float(ctx.credits), 0.0)
	_pour = _left / maxf(Dials.of("spawn_wave_time"), 0.001)


func _take(dt: float) -> float:
	var out := minf(_pour * dt, _left)
	_left -= out
	return out
