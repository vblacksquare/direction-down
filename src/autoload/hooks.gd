extends Node
## Global hook bus. The game emits named events at key points (damage, item pickup, spawn...);
## base content and mods subscribe and extend behaviour by mutating the context dictionary,
## so several mods can change the same event without overwriting each other.
##
## Conventions:
## - "<thing>.before" handlers may change the context or set ctx.cancel = true.
## - "<thing>.after" handlers react to the final result.
## - Lower priority runs first; equal priorities run in subscription (= mod load) order.

## event name -> Array of [priority, order, Callable], kept sorted.
var _handlers: Dictionary = {}
var _order := 0
## event name -> description of the context; docs/modding.md is generated from the declare() calls
## by tools/gen_hook_docs.gd.
var declared: Dictionary = {}
## event name -> "server", "client" or "both": where the game emits it.
var sides: Dictionary = {}


func _ready() -> void:
	HookList.declare_all()


func declare(event: String, description: String, side: String = "server") -> void:
	declared[event] = description
	sides[event] = side


func on(event: String, handler: Callable, priority: int = 0) -> void:
	var list: Array = _handlers.get(event, [])
	_order += 1
	list.append([priority, _order, handler])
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
	for entry in list:
		var handler: Callable = entry[2]
		if not handler.is_valid():
			continue
		handler.call(ctx)
		if ctx.get("cancel", false):
			break
	return ctx


func clear() -> void:
	_handlers.clear()
