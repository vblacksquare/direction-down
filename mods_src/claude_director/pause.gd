extends RefCounted
## Claude holds the match still for a moment. It cannot hold it for good: a pause ends by itself, the next has to wait, and
## the host lifts it with the pause key like that of any mod. It ends with a countdown on the players' screens, so that
## nobody is caught with their hands off the keys. All in real time: the match's own clock stands.

const SOURCE := "Claude"
const SECONDS := [5.0, 120.0, 20.0]
const COUNTDOWN := 3
## Real seconds of play before Claude may pause again, and after the host has lifted a pause.
const REST := 30.0
const REST_LIFTED := 120.0
const REASON_LENGTH := 80

## Real milliseconds; 0: no pause of ours.
var _until := 0
## The second of the countdown that is on the screens, 0 before it.
var _shown := 0
var _next_at := 0


func on() -> bool:
	return _until != 0


## The result of the tool.
func start(world: World, seconds: float, reason: String) -> Dictionary:
	var now := Time.get_ticks_msec()
	if on():
		return {"error": "you have paused it already; on=false ends it"}
	if now < _next_at:
		return {"error": "not yet: the players get to play first. Again in %d s" % ceili((_next_at - now) / 1000.0)}
	# Shown as it is: a key that has no translation is its own text.
	var text := Chat.clean(reason).left(REASON_LENGTH)
	if not world.set_pause(SOURCE, true, "Claude: " + text if text != "" else "Claude"):
		return {"error": "there is nothing to pause now"}
	_shown = 0
	_until = now + int(seconds * 1000.0)
	return {"paused_for_seconds": int(seconds)}


## The countdown begins.
func stop() -> Dictionary:
	if not on():
		return {"error": "you have not paused it"}
	_until = mini(_until, Time.get_ticks_msec() + COUNTDOWN * 1000)
	return {"goes_on_in_seconds": seconds_left()}


## Every frame. True as the host has just lifted it.
func watch(world: World) -> bool:
	if not on():
		return false
	if not world.paused:
		_rest(REST_LIFTED)
		return true
	var left := seconds_left()
	if left == 0:
		_rest(REST)
		world.set_pause(SOURCE, false)
	elif left <= COUNTDOWN and left != _shown:
		_shown = left
		world.set_pause(SOURCE, true, str(left))
	return false


func seconds_left() -> int:
	return maxi(ceili((_until - Time.get_ticks_msec()) / 1000.0), 0) if on() else 0


## The run is over, or another begins.
func forget(world: World) -> void:
	if on() and is_instance_valid(world):
		world.set_pause(SOURCE, false)
	_until = 0


func _rest(seconds: float) -> void:
	_until = 0
	_next_at = Time.get_ticks_msec() + int(seconds * 1000.0)
