class_name MatchClock
extends RefCounted
## Client: the time everything drawn in a match runs on. A pause stops it through Engine.time_scale, which holds
## the animations, tweens, timers, particles and the shaders' TIME at once: their delta is 0. What has to go on
## (the countdown, the camera, menus, the music) takes its delta from real_delta(), or a tween or timer that
## ignores the time scale.

static var _stopped := false
## How fast the match runs while it does (the dial "time", see Dials).
static var _speed := 1.0
## Microseconds: when it stopped, and how long it stood still before that.
static var _stopped_at := 0
static var _lost := 0
## The frame real_delta() was last asked in, when that was, and its length in seconds.
static var _frame := -1
static var _frame_at := 0
static var _frame_length := 0.0


static func set_stopped(value: bool) -> void:
	if value == _stopped:
		return
	_stopped = value
	Engine.time_scale = 0.0 if value else _speed
	if value:
		_stopped_at = Time.get_ticks_usec()
		_frame = Engine.get_process_frames()
		_frame_at = _stopped_at
		_frame_length = 0.0
	else:
		_lost += Time.get_ticks_usec() - _stopped_at


## Also on the server, which is never stopped: its pause only skips the ticks.
static func set_speed(value: float) -> void:
	_speed = value
	if not _stopped:
		Engine.time_scale = value


static func speed() -> float:
	return _speed


## Seconds, standing still while stopped.
static func now() -> float:
	return ((_stopped_at if _stopped else Time.get_ticks_usec()) - _lost) / 1e6


## The length of this frame in seconds, given the `delta` of _process, which is 0 while stopped.
static func real_delta(delta: float) -> float:
	if not _stopped:
		return delta
	var frame := Engine.get_process_frames()
	if frame != _frame:
		var at := Time.get_ticks_usec()
		_frame = frame
		_frame_length = (at - _frame_at) / 1e6
		_frame_at = at
	return _frame_length
