extends Node
## Global hook bus. The game emits named events at key points (damage, item pickup, spawn...);
## base content and mods subscribe and extend behaviour by mutating the context dictionary,
## so several mods can change the same event without overwriting each other.
##
## Conventions:
## - "<thing>.before" handlers may change the context or set ctx.cancel = true.
## - "<thing>.after" handlers react to the final result.
## - Lower priority runs first; equal priorities run in subscription (= mod load) order.

## event name -> Array of [priority, order, Callable, mod id or "", microseconds spent (while measured), calls], kept
## sorted.
var _handlers: Dictionary = {}
var _order := 0
## event name -> description of the context; docs/modding.md is generated from the declare() calls
## by tools/gen_hook_docs.gd.
var declared: Dictionary = {}
## event name -> "server", "client" or "both": where the game emits it.
var sides: Dictionary = {}
## While mods start: told who is about to run (mod id, event) and then who runs again, see ModStart.
var watch := Callable()
## Who the watch was told of last: a hook may set off another, and the outer one goes on after it.
var _running: Array = ["", ""]


func _ready() -> void:
	HookList.declare_all()


func declare(event: String, description: String, side: String = "server") -> void:
	declared[event] = description
	sides[event] = side


func on(event: String, handler: Callable, priority: int = 0, mod_id: String = "") -> void:
	var list: Array = _handlers.get(event, [])
	_order += 1
	list.append([priority, _order, handler, mod_id, 0, 0])
	list.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	_handlers[event] = list


func off(event: String, handler: Callable) -> void:
	var list: Array = _handlers.get(event, [])
	for i in range(list.size() - 1, -1, -1):
		if list[i][2] == handler:
			list.remove_at(i)


func has_handlers(event: String) -> bool:
	return not _handlers.get(event, []).is_empty()


## Runs every handler of the event with the same context; returns the context.
func emit(event: String, ctx: Dictionary = {}) -> Dictionary:
	var list: Array = _handlers.get(event, [])
	var timed := ModProfiler.on
	for entry in list:
		var handler: Callable = entry[2]
		if not handler.is_valid():
			continue
		var outer := _running
		if watch.is_valid() and entry[3] != "":
			tell(entry[3], event)
		var from := Time.get_ticks_usec() if timed else 0
		handler.call(ctx)
		if timed and entry[3] != "":
			var spent := Time.get_ticks_usec() - from
			entry[4] += spent
			ModProfiler.add(entry[3], event, spent)
		entry[5] += 1
		if watch.is_valid():
			tell(outer[0], outer[1])
		if ctx.get("cancel", false):
			break
	return ctx


## Tells the watch who runs now: `mod_id` "" for nobody in particular.
func tell(mod_id: String, during: String) -> void:
	_running = [mod_id, during]
	if watch.is_valid():
		watch.call(mod_id, during)


func clear() -> void:
	_handlers.clear()


## Every handler a mod subscribed with api.on, gone (ModDev, before the mod runs again).
func drop(mod_id: String) -> void:
	for event: String in _handlers:
		var list: Array = _handlers[event]
		for i in range(list.size() - 1, -1, -1):
			if list[i][3] == mod_id:
				list.remove_at(i)


## Mod id -> {"usec", "calls", "events": {event: microseconds}}: how often its handlers ran since it was subscribed,
## and what they took while ModProfiler was on. A hook emitted inside a handler counts into both.
func costs() -> Dictionary:
	var out: Dictionary = {}
	for event: String in _handlers:
		for entry: Array in _handlers[event]:
			if entry[3] == "" or entry[5] == 0:
				continue
			var mod: Dictionary = out.get_or_add(entry[3], {"usec": 0, "calls": 0, "events": {}})
			mod.usec += entry[4]
			mod.calls += entry[5]
			mod.events[event] = mod.events.get(event, 0) + entry[4]
	return out
