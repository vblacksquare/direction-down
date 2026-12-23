class_name RateLimit
extends RefCounted
## How often each of many callers may do one thing: a burst of `burst`, refilled by `per_second`, and at least
## `gap` seconds between two. In real time: a paused match limits the same.

var burst := 1.0
var per_second := 1.0
var gap := 0.0
## key -> [what is left, msec of the last refill, msec of the last one allowed]
var _keys: Dictionary = {}


func _init(p_burst: float, p_per_second: float, p_gap := 0.0) -> void:
	burst = p_burst
	per_second = p_per_second
	gap = p_gap


## Whether `key` may do it now; counts it if so. `now`: milliseconds, for tests.
func allow(key: Variant, now := -1) -> bool:
	if now < 0:
		now = Time.get_ticks_msec()
	var e: Array = _keys.get(key, [burst, now, -1000000])
	e[0] = minf(burst, float(e[0]) + (now - int(e[1])) * 0.001 * per_second)
	e[1] = now
	_keys[key] = e
	if float(e[0]) < 1.0 or now - int(e[2]) < int(gap * 1000.0):
		return false
	e[0] = float(e[0]) - 1.0
	e[2] = now
	return true


func forget(key: Variant) -> void:
	_keys.erase(key)
