class_name ModProfiler
## What the mods cost: the time of their code in drawn frames and in ticks of the game, by mod and by what called it.
## Off until somebody asks (F3, the console's `modcost`, --mod-cost), and while it is off nothing is timed: hooks,
## timers, messages and method patches only look at `on`, and the functions in the mods' definitions are the mods'
## own again. Their own nodes (_process, _draw of a Control) are Godot's to call and are not counted.

## Whether anything is timed now.
static var on := false

## Who asks: "overlay", "console", "flag".
static var _askers: Dictionary = {}
## Mod id -> {what: [usec in frames, usec in ticks, calls]}, since the measuring began.
static var _spent: Dictionary = {}
static var _began: Dictionary = {}
## [definition, property, the mod's own Callable] of every function that is timed now.
static var _timed_fields: Array = []


static func want(who: String, wanted: bool) -> void:
	if wanted:
		_askers[who] = true
	else:
		_askers.erase(who)
	var now := not _askers.is_empty()
	if now == on:
		return
	on = now
	ModPatchRun.measure = _patch_ran if on else Callable()
	if on:
		_spent.clear()
		_began = mark()
		time_all()
	else:
		untime_all()


static func clear() -> void:
	_askers.clear()
	ModPatchRun.measure = Callable()
	untime_all()
	on = false
	_spent.clear()


## A before_ or after_ patch that began at `from` is over (ModPatchRun.measure). An around_ holds the game's own
## method and is not counted.
static func _patch_ran(patch: Callable, from: int) -> void:
	var spent := Time.get_ticks_usec() - from
	var mod_id := owner_of(patch)
	if mod_id != "":
		add(mod_id, "patch " + patch.get_method(), spent)


## `usec` of the mod's code ran now, in a tick of the game or else in a drawn frame.
static func add(mod_id: String, what: String, usec: int) -> void:
	# The base game is not a mod here, and the game's own message channels are not either.
	if mod_id == ModSet.CORE_ID or not Mods.is_loaded(mod_id):
		return
	# What prepares a level on its worker thread takes no time of a frame or a tick.
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return
	var entry: Array = (_spent.get_or_add(mod_id, {}) as Dictionary).get_or_add(what, [0, 0, 0])
	entry[1 if Engine.is_in_physics_frame() else 0] += usec
	entry[2] += 1


## Where the counting stands, to report from there on.
static func mark() -> Dictionary:
	return {"frames": Engine.get_process_frames(), "ticks": Engine.get_physics_frames(), "spent": _spent.duplicate(true)}


## Since the measuring began, if nothing else is given: [{"mod", "frame_ms", "tick_ms" (of an average one), "top" (what
## took the most), "top_ms" (of an average frame and tick together), "calls"}], the dearest mod first.
static func report(since: Dictionary = {}) -> Array:
	var from := _began if since.is_empty() else since
	var frames := maxi(Engine.get_process_frames() - int(from.get("frames", 0)), 1)
	var ticks := maxi(Engine.get_physics_frames() - int(from.get("ticks", 0)), 1)
	var out: Array = []
	for mod_id: String in _spent:
		var row := {"mod": mod_id, "frame_ms": 0.0, "tick_ms": 0.0, "top": "", "top_ms": 0.0, "calls": 0}
		for what: String in _spent[mod_id]:
			var now: Array = _spent[mod_id][what]
			var was: Array = (from.get("spent", {}) as Dictionary).get(mod_id, {}).get(what, [0, 0, 0])
			var frame_ms: float = (now[0] - was[0]) / 1000.0 / frames
			var tick_ms: float = (now[1] - was[1]) / 1000.0 / ticks
			row.frame_ms += frame_ms
			row.tick_ms += tick_ms
			row.calls += now[2] - was[2]
			if frame_ms + tick_ms > row.top_ms:
				row.top = what
				row.top_ms = frame_ms + tick_ms
		if row.calls > 0:
			out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.frame_ms + a.tick_ms > b.frame_ms + b.tick_ms)
	return out


## The report as [translation key, values...] lines.
static func lines(since: Dictionary = {}) -> Array:
	var out: Array = []
	for row: Dictionary in report(since):
		out.append(["MODCOST_MOD", row.mod, "%.3f" % row.frame_ms, "%.3f" % row.tick_ms, row.top, "%.3f" % row.top_ms])
	return out


## Puts a timer round every function a mod put into a definition: a definition keeps the Callable, so whoever calls it
## is timed. The mod that made it is told by the script the function is in.
static func time_all() -> void:
	untime_all()
	for registry: Array in ModLint._registries():
		for id: Variant in registry[1]:
			_time(registry[1][id], "%s %s" % [ModLint.KINDS.get(registry[0], str(registry[0]).trim_suffix("s")), id], 0)


static func untime_all() -> void:
	for entry: Array in _timed_fields:
		if is_instance_valid(entry[0]):
			entry[0].set(entry[1], entry[2])
	_timed_fields.clear()


static func _time(def: Object, what: String, depth: int) -> void:
	for property: Dictionary in def.get_property_list():
		if not property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var value: Variant = def.get(property.name)
		if value is Callable:
			var mod_id := owner_of(value)
			if mod_id != "":
				def.set(property.name, _timed(mod_id, "%s.%s" % [what, property.name], value))
				_timed_fields.append([def, property.name, value])
		# A part of a definition with functions of its own (an ability's weapon).
		elif value is RefCounted and depth == 0 and value.get_script() != null:
			_time(value, what, 1)


## The mod whose script `function` is in, "" for the game's own.
static func owner_of(function: Callable) -> String:
	if not function.is_valid():
		return ""
	var object := function.get_object()
	var script: Script = object if object is Script else (object.get_script() if object else null)
	return "" if script == null else ModErrors.owner_of(script.resource_path)


static func _timed(mod_id: String, what: String, own: Callable) -> Callable:
	return func(...args: Array) -> Variant:
		var from := Time.get_ticks_usec()
		var result: Variant = own.callv(args)
		add(mod_id, what, Time.get_ticks_usec() - from)
		return result
