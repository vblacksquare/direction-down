class_name Objectives
extends Node
## What the group is to do, as mods set it (the node World/Objectives): a line with a number or a bar in the HUD, a
## mark on the minimap and in the world. The server keeps the list; every client shows it.
##
## set_objective(id, {...}) with: "text" (a translation key), "values" (for {0}, {1}... in it), "position" (Vector3,
## to mark a place), "progress" (0 to 1, a bar), "done" (bool), "color", "order" (lower is higher in the list).
## A later call changes only the fields it names.
##
## Hooks: "objective.changed" {world, id, objective} on both sides (objective {} once removed); server
## "objective.done" {world, id, objective}.

const FIELDS := ["text", "values", "position", "progress", "done", "color", "order"]
const MAX := 16

var world: World
## id -> the fields above.
var list: Dictionary = {}


func _init(p_world: World) -> void:
	name = "Objectives"
	world = p_world


## Server: adds an objective or changes it.
func set_objective(id: String, fields: Dictionary) -> void:
	if not world.is_server or id == "" or (not list.has(id) and list.size() >= MAX):
		return
	var before: Dictionary = list.get(id, {})
	var next := before.duplicate()
	for key: Variant in fields:
		if key in FIELDS:
			next[key] = fields[key]
		else:
			Mods.report("objective %s: unknown field \"%s\"%s" % [id, key, ModCheck.hint(str(key), FIELDS)])
	if next.has("progress"):
		# Whole hundredths: a bar filled every tick is sent a hundred times, not every tick.
		next.progress = snappedf(clampf(float(next.progress), 0.0, 1.0), 0.01)
	if next == before:
		return
	list[id] = next
	_tell(id)
	Hooks.emit("objective.changed", {"world": world, "id": id, "objective": next})
	if next.get("done", false) and not before.get("done", false):
		Hooks.emit("objective.done", {"world": world, "id": id, "objective": next})


## Server.
func remove(id: String) -> void:
	if world.is_server and list.erase(id):
		_tell(id)
		Hooks.emit("objective.changed", {"world": world, "id": id, "objective": {}})


## Server: a new level or a new run starts with none.
func clear() -> void:
	for id: String in list.keys():
		remove(id)


## Server: a peer that has just built the level learns them all.
func send_to(peer: int) -> void:
	for id: String in list:
		_s_objective.rpc_id(peer, id, list[id])


## Those to show, in their order.
func sorted() -> Array[String]:
	var out: Array[String] = []
	out.assign(list.keys())
	out.sort_custom(func(a: String, b: String) -> bool:
		var x := float(list[a].get("order", 0))
		var y := float(list[b].get("order", 0))
		return x < y if x != y else a < b)
	return out


## An objective as words.
func text_of(id: String) -> String:
	var o: Dictionary = list.get(id, {})
	return String(tr(str(o.get("text", "")))).format(o.get("values", []), "{_}")


func _tell(id: String) -> void:
	for peer: int in world.ready_peers:
		if world._reachable(peer):
			_s_objective.rpc_id(peer, id, list.get(id, {}))


@rpc("authority", "reliable")
func _s_objective(id: String, objective: Dictionary) -> void:
	if objective.is_empty():
		list.erase(id)
	else:
		list[id] = objective
	Hooks.emit("objective.changed", {"world": world, "id": id, "objective": objective})
