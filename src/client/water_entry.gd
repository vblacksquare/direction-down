class_name WaterEntry
extends RefCounted
## Client: watches where one player is drawn and, when he falls into water (a pond, the river, the tide), throws up a
## splash (the effect "water_splash") with its sound (the same id). Wading in from the bank throws none. Worked out from
## the picture alone: nothing is sent.

## Slower than this through the surface makes no splash, metres a second.
const LEAST_FALL := 2.5
## The fall of a jump from the bank: a splash of power 1.
const FALL := 9.0
const LEAST_POWER := 0.45
const MOST_POWER := 1.8
## Feet nearer to the bed than this just above the surface walk, they do not fall, metres.
const CLEAR := 0.15
## Farther in one frame than this is a teleport, metres.
const LEAP := 3.0

## Seconds since the last splash.
var since := INF
var _last := Vector3.INF


## Once a frame. at: his feet as they are drawn.
func follow(player: Player, at: Vector3, delta: float) -> void:
	since += delta
	var world := player.world
	var fall := crossed(world.level, at, delta)
	if fall <= 0.0:
		return
	since = 0.0
	var power := clampf(fall / FALL, LEAST_POWER, MOST_POWER)
	var top := Vector3(at.x, world.level.water_surface(at.x, at.z), at.z)
	Fx.play("water_splash", world.fx_root(), {"position": top, "power": power * player.size_scale(), "player": player,
		"important": player.is_local})
	var quieter := linear_to_db(minf(power, 1.0))
	if player.is_local:
		Sfx.play("water_splash", quieter)
		if player.underwater:
			player.underwater.muffle.plunge(power)
	else:
		Sfx.play_at("water_splash", top, quieter)


## How fast the feet have just fallen through the surface, metres a second; 0 if they have not.
func crossed(level: Level, at: Vector3, delta: float) -> float:
	var before := _last
	_last = at
	if level == null or level.layout == null or before == Vector3.INF or delta <= 0.0 or before.distance_to(at) > LEAP:
		return 0.0
	var fall := (before.y - at.y) / delta
	if fall < LEAST_FALL:
		return 0.0
	var surface := level.water_surface(at.x, at.z)
	if at.y >= surface or before.y < surface or before.y - level.layout.terrain_at(before.x, before.z) < CLEAR:
		return 0.0
	return fall


## He is not there for now: where he comes back he has not fallen from here.
func forget() -> void:
	_last = Vector3.INF
