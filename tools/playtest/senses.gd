extends RefCounted
## What the playtest bots have seen lately: the enemies' places a short while ago, so that each bot acts on the world
## as it was its reaction time ago. Shared by the bots of a run.

## Ticks between two looks, and seconds they are kept.
const EVERY := 3
const KEPT := 1.2

var world: World
## [{time, pos, vel, alive, gen, size}], oldest first.
var frames: Array[Dictionary] = []
var _wait := 0


func _init(p_world: World) -> void:
	world = p_world


func clear() -> void:
	frames.clear()


func record() -> void:
	_wait -= 1
	if _wait > 0:
		return
	_wait = EVERY
	var e := world.enemies
	frames.append({"time": world.run_time, "pos": e.pos.duplicate(), "vel": e.vel.duplicate(),
		"alive": e.alive.duplicate(), "gen": e.gen.duplicate(), "size": e.size})
	while frames.size() > 2 and float(frames[0].time) < world.run_time - KEPT:
		frames.pop_front()


## The latest look at least `ago` seconds old; the oldest there is if none is that old, {} before the first.
func seen(ago: float) -> Dictionary:
	var want := world.run_time - ago
	for i in range(frames.size() - 1, -1, -1):
		if float(frames[i].time) <= want:
			return frames[i]
	return {} if frames.is_empty() else frames[0]
