class_name PingDef
extends RefCounted
## A kind of mark a player puts on the world for the group (Pings): what can be marked, how it is told apart
## and when it is over. The game's own are in mods/core/pings.gd; mods add theirs with api.ping_kind.

var id := ""
## Which wins when two kinds find something at the same distance: the lower one.
var order := 100
## The text of a mark with no `label`: a translation key.
var name_key := ""
## The sign on the screen and the minimap: "diamond", "cross", "circle", "triangle", "square" or "ring".
var icon := "diamond"
## The sign's colour; see-through (the default): the colour of the player who marked.
var color := Color(0, 0, 0, 0)
var sound := "ping"
## Seconds of match time a mark stays.
var seconds := 15.0
## The thing under the crosshair. Server: func(world: World, player: Player, origin: Vector3, dir: Vector3,
## reach: float) -> Dictionary, {} for none, else {"ref": String (tells this thing from others of the kind),
## "position": Vector3, "distance": float (along the ray), "radius": float, "data": plain values for the
## clients, "kind": another kind's id to mark it as (optional)}.
var find: Callable
## Where the thing is now, both on the server and on clients: func(world: World, mark: Dictionary) -> Variant,
## a Vector3, or null when it is gone (the server then takes the mark away). Unset: the mark stays put.
var where: Callable
## Client: the text of a mark, func(world: World, mark: Dictionary) -> String.
var label: Callable
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	order = int(d.get("order", order))
	name_key = str(d.get("name_key", "PING_%s" % id.to_upper()))
	icon = str(d.get("icon", icon))
	color = d.get("color", color)
	sound = str(d.get("sound", sound))
	seconds = float(d.get("seconds", seconds))
	find = d.get("find", Callable())
	where = d.get("where", Callable())
	label = d.get("label", Callable())
	mod_id = p_mod_id
