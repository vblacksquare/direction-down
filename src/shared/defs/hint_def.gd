class_name HintDef
extends RefCounted
## A short hint for a newcomer (FirstHints): shown the first time it is needed, gone once the thing was done,
## remembered in the profile. The game's own are in mods/core/hints.gd; mods add theirs with api.hint.

var id := ""
## The one asked for first when several are due.
var order := 100
## The text: a translation key, its "%s" filled with the keys or buttons of `actions`.
var text_key := ""
var actions: Array = []
## Instead of text_key: func(world: World, p: Player) -> String.
var text: Callable
## func(world: World, p: Player, state: Dictionary) -> bool: it is needed now. `state` is the hint's own
## through one match.
var when: Callable
## The same signature: the thing was done; the hint goes and does not come back.
var done: Callable
var mod_id := ""


func _init(d: Dictionary, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	order = int(d.get("order", order))
	text_key = str(d.get("text_key", ""))
	actions = d.get("actions", [])
	text = d.get("text", Callable())
	when = d.get("when", Callable())
	done = d.get("done", Callable())
	mod_id = p_mod_id


## What it says now.
func line(world: World, p: Player) -> String:
	if text.is_valid():
		return str(text.call(world, p))
	var out := String(TranslationServer.translate(text_key))
	return out % actions.map(func(a: String) -> String: return Binds.hint(a)) if not actions.is_empty() else out
