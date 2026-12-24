class_name ModTimers
## The timers of mods (ModApi.after), on both sides. They count the clock of the run (World.run_time): it stands still in
## a pause, while a level loads and while nobody plays. A run's end takes them all, as does leaving the match; a mod that
## runs again (ModDev) or whose object is freed loses its own. Nothing runs while there is none.

## A client that joins a run gets its clock in one step: longer than this is no time that passed.
const JOINED := 1.0

static var _list: Array[ModTimer] = []
static var _connected := false
## The instance id of the match whose clock is counted, 0 for none yet, and what it last stood at.
static var _world := 0
static var _last := 0.0
static var _over := false


static func clear() -> void:
	for timer: ModTimer in _list:
		timer.cancelled = true
	_list.clear()
	_world = 0


static func forget(mod_id: String) -> void:
	for timer: ModTimer in _list:
		if timer.mod_id == mod_id:
			timer.cancelled = true


static func add(mod_id: String, seconds: float, call_back: Callable, repeats: bool) -> ModTimer:
	var timer := ModTimer.new()
	timer.mod_id = mod_id
	timer.seconds = maxf(seconds, 0.0)
	timer.left = timer.seconds
	timer.repeats = repeats
	timer.call_back = call_back
	if _list.is_empty():
		_world = 0
		_watch()
	_list.append(timer)
	if not _connected:
		_connected = true
		(Engine.get_main_loop() as SceneTree).physics_frame.connect(_tick)
	return timer


## Starts on the clock of the match under way, if there is one and it is not yet counted.
static func _watch() -> void:
	var world := ModMessages.world
	if not is_instance_valid(world) or world.get_instance_id() == _world:
		return
	_world = world.get_instance_id()
	_last = world.run_time
	_over = world.run_over


static func _tick() -> void:
	if _list.is_empty():
		return
	var world := ModMessages.world
	var now := world.get_instance_id() if is_instance_valid(world) else 0
	if now != _world:
		# The match that was counted is gone, and its timers with it; those made outside one wait for the next.
		if _world != 0:
			clear()
		_watch()
		return
	if now == 0:
		return
	var step := world.run_time - _last
	var joined := _last == 0.0 and not world.is_server and step > JOINED
	_last = world.run_time
	var ended := (world.run_over and not _over) or step < 0.0
	_over = world.run_over
	if ended:
		clear()
		_watch()
		return
	if step > 0.0 and not joined:
		advance(step)


## `step` seconds of the run have passed: calls what is due, in the order it fell due.
static func advance(step: float) -> void:
	var due: Array[ModTimer] = []
	for timer: ModTimer in _list:
		if timer.cancelled or not timer.call_back.is_valid():
			timer.cancelled = true
			continue
		timer.left -= step
		if timer.left <= 0.0:
			due.append(timer)
	due.sort_custom(func(a: ModTimer, b: ModTimer) -> bool: return a.left < b.left)
	for timer: ModTimer in due:
		# One before it in the same step may have cancelled it.
		if timer.cancelled:
			continue
		if timer.repeats:
			timer.left = timer.left + timer.seconds if timer.left + timer.seconds > 0.0 else timer.seconds
		else:
			timer.cancelled = true
		var from := Time.get_ticks_usec() if ModProfiler.on else 0
		timer.call_back.call()
		if from > 0:
			ModProfiler.add(timer.mod_id, "api.every" if timer.repeats else "api.after", Time.get_ticks_usec() - from)
	_list.assign(_list.filter(func(t: ModTimer) -> bool: return not t.cancelled))
