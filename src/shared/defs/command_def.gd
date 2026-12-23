class_name CommandDef
extends RefCounted
## A command of the console (Console). The game's own are in ConsoleServerCommands and ConsoleClientCommands; a mod adds
## its with ModApi.command.

var id := ""
var desc_key := ""
## Its arguments, separated by spaces: "item:item count:int=1 player:player=me". Each is name:kind, with "=default" or, if
## it may be left out and is null then, "name?:kind". The kinds are those of Commands.
var args := ""
## "server": runs on the server, for whoever may command it (Console.allowed). "client": in the player's own game.
var side := "server"
## Only for the host of a local server, whatever the server allows the others.
var host_only := false
## Anybody may give it, on any server, from the console or the chat ("/id"). For what harms nobody.
var everyone := false
## func(ctx: {"world", "player" (Player or null), "peer", "args" (name -> value), "console"}) -> what to answer: a String,
## an Array [translation key, values...], or null for nothing. See Commands.error for a refusal.
var run := Callable()
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", "")).to_lower()
	desc_key = str(d.get("desc_key", "COMMAND_" + id.to_upper()))
	args = str(d.get("args", ""))
	side = str(d.get("side", "server"))
	host_only = bool(d.get("host_only", false))
	everyone = bool(d.get("everyone", false))
	run = d.get("run", run)
	mod_id = p_mod_id


## `args` taken apart: [{"name", "kind", "optional", "default" (text, or null)}].
func arguments() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for part in args.split(" ", false):
		var name := part.get_slice(":", 0)
		var kind := part.substr(name.length() + 1)
		var fallback: Variant = null
		if "=" in kind:
			fallback = kind.get_slice("=", 1)
			kind = kind.get_slice("=", 0)
		out.append({"name": name.trim_suffix("?"), "kind": kind, "default": fallback,
			"optional": fallback != null or name.ends_with("?")})
	return out


## How it is written: "give <item> [count=1] [player=me]".
func usage() -> String:
	var out := id
	for a in arguments():
		var text: String = a.kind if "|" in a.kind else a.name
		if a.default != null:
			text += "=" + str(a.default)
		out += (" [%s]" if a.optional else " <%s>") % text
	return out
