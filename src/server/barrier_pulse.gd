class_name BarrierPulse
extends RefCounted
## Server: the "barrier_pulse_pct" stat. A body that has it gets a barrier of that share of its maximum
## health every "barrier_pulse_period" seconds, which lasts "barrier_pulse_time" (rules): it is shielded part of the
## time. Enemies and players alike.

const STAT := "barrier_pulse_pct"
## Bodies are looked at this often, seconds.
const CHECK := 0.25

var world: World
## [is enemy, slot or peer] -> [generation, seconds until the next barrier]
var _left: Dictionary = {}
var _check := 0.0


func _init(p_world: World) -> void:
	world = p_world


func clear() -> void:
	_left.clear()


func step(dt: float) -> void:
	_check += dt
	if _check < CHECK:
		return
	var passed := _check
	_check = 0.0
	var e := world.enemies
	for i in e.size:
		if e.alive[i] == 1 and float(e.stats[i].get(STAT, 0.0)) > 0.0:
			if _due(Vector2i(1, i), e.gen[i], passed) and Barriers.add(world, {"kind": "enemy", "id": i},
					e.max_hp[i] * float(e.stats[i][STAT]) / 100.0, "any", Dials.of("barrier_pulse_time")):
				world.push_event(["fx", "shield", e.center_of(i)])
	for p: Player in world.players.values():
		if p.alive and float(p.stats.get(STAT, 0.0)) > 0.0 and _due(Vector2i(0, p.peer_id), 0, passed):
			Barriers.add(world, {"kind": "player", "id": p.peer_id},
				float(p.stats["max_health"]) * float(p.stats[STAT]) / 100.0, "any", Dials.of("barrier_pulse_time"))


## Whether the body's next barrier is due; the first one comes at once.
func _due(key: Vector2i, gen: int, passed: float) -> bool:
	var s: Array = _left.get(key, [])
	if s.is_empty() or s[0] != gen:
		s = [gen, 0.0]
		_left[key] = s
	else:
		s[1] -= passed
	if s[1] > 0.0:
		return false
	s[1] += Dials.of("barrier_pulse_period")
	return true
