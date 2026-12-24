extends RefCounted
## A thread that only sleeps and looks at the clock. When it oversleeps, the process was not being run: the machine
## was busy with other things, whatever the game was doing at that moment.

## Sleeping longer than this past the nap (ms) is a stall.
const STALL := 30.0
const NAP := 5

## [when it ended (unix seconds), how long it was (ms)]
var stalls: Array = []
var _lock := Mutex.new()
var _thread := Thread.new()
var _going := true


func start() -> void:
	_thread.start(_beat)


func stop() -> void:
	_going = false
	_thread.wait_to_finish()


## The stalls since the last call.
func take() -> Array:
	_lock.lock()
	var out := stalls
	stalls = []
	_lock.unlock()
	return out


func _beat() -> void:
	var last := Time.get_unix_time_from_system()
	while _going:
		OS.delay_msec(NAP)
		var now := Time.get_unix_time_from_system()
		var slept := (now - last) * 1000.0
		if slept > STALL:
			_lock.lock()
			stalls.append([now, slept])
			_lock.unlock()
		last = now
