class_name MapObjectDef
extends RefCounted
## Something that stands on the map and can be used once: a chest, a barrel, anything a mod adds.
## The server places, sells and opens them (MapObjects); clients draw them (MapObjectView).
##
## How many appear: with a `group` (see ModApi.map_object_group) the group has one count and its members
## are rolled by `weight`; without a group the object has its own `count`.

var id := ""
var name_key := ""
var group := ""
var weight := 1.0
var count := 0
## "ground", "high" (on a platform the default jump can reach), "mixed" (`high_share` of them high) or a
## Callable(level: Level, rng: RandomNumberGenerator) -> Variant (Vector3, or null to leave it out).
var placement: Variant = "ground"
var high_share := 0.35
## Price and currency at difficulty 1; both grow with difficulty along one curve (MapObjects.price).
## The currency is shared between the living players.
var cost := 0.0
var gold := 0.0
## Rarity weights of the item it gives ({} = no item), and the tier "chest.roll" handlers are told.
var rarities: Dictionary = {}
var roll_tier := ""
## Server: func(world: World, player: Player, object: Dictionary), after the rest was given.
var on_use: Callable
## Also opened by hitting it (weapons), within hit_radius metres of its centre.
var breakable := false
var hit_radius := 0.6
## Gone once used; otherwise it stays, open if its model has a lid, its glow switched off.
var remove_on_use := false
## The solid box players and shots run into, metres before `scale`, standing on the object's origin (used or not);
## Vector3.ZERO for something to walk through. The same on server and clients: it never comes from the model.
var body_size := Vector3(1.2, 0.7, 0.8)
# --- Looks and sound (clients) ----------------------------------------------
## A .glb with "body" and "neon" surfaces (relative to the mod's folder); without one, a box.
var model := ""
var scale := 1.0
var color := Color(0.16, 0.17, 0.2)
## Colour of the "plate" parts: plinths, cornices.
var trim := Color(0.43, 0.435, 0.43)
## How the node "lid" of the model lies once it is open, from where it was: turned by this (degrees) about its
## origin, and moved (metres).
var lid_turn := Vector3(112.0, 0.0, 0.0)
var lid_move := Vector3.ZERO
## Colour of the "neon" parts: the rarity's colour when `rarity` is set.
var rarity := ""
var glow := Color(1.0, 0.75, 0.3)
## func(def: MapObjectDef) -> Node3D: a look of the mod's own, instead of the model.
var look: Callable
## Mark on the minimap: "chest", "dot" or "" (none).
var mark := "dot"
## Sound id played where it is used.
var sound := ""
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "OBJECT_%s_NAME" % id.to_upper()))
	group = str(d.get("group", ""))
	weight = float(d.get("weight", 1.0))
	count = int(d.get("count", 0))
	placement = d.get("placement", "ground")
	high_share = float(d.get("high_share", 0.35))
	cost = float(d.get("cost", 0.0))
	gold = float(d.get("gold", 0.0))
	rarities = d.get("rarities", {})
	roll_tier = str(d.get("roll_tier", id))
	on_use = d.get("on_use", Callable())
	breakable = bool(d.get("breakable", false))
	hit_radius = float(d.get("hit_radius", 0.6))
	remove_on_use = bool(d.get("remove_on_use", false))
	body_size = d.get("body_size", body_size)
	model = str(d.get("model", ""))
	scale = float(d.get("scale", 1.0))
	color = d.get("color", color)
	trim = d.get("trim", trim)
	lid_turn = d.get("lid_turn", lid_turn)
	lid_move = d.get("lid_move", lid_move)
	rarity = str(d.get("rarity", ""))
	glow = d.get("glow", glow)
	look = d.get("look", Callable())
	mark = str(d.get("mark", "dot"))
	sound = str(d.get("sound", ""))
	mod_id = p_mod_id
