class_name EliteDef
extends RefCounted
## An elite modifier: what turns an ordinary enemy body into an elite. What it does comes from its items,
## like every ability of an enemy; the rest is how it is bought, how tough and rewarding it is and how
## it looks. Elites are part of both sides: the client draws them by their index in table().

## Indices fit a byte on the wire and the colour arrays of the enemy shaders; 0 means "not an elite".
const MAX := 31

var id := ""
var name_key := ""
## item id -> copies an elite carries on top of what the director rolls for it.
var items: Dictionary = {}
## Colour of its outline, glow and name. Bright red is reserved for danger.
var color := Color(1.0, 0.85, 0.25)
## The director pays the enemy's cost times this.
var cost_mult := 3.0
## Relative chance among the elites allowed now; 0 keeps the director from picking it.
var weight := 1.0
## The director won't pick it below this difficulty.
var min_difficulty := 1.5
var health_mult := 2.0
var gold_mult := 2.5
## By default the same as gold_mult.
var xp_mult := 2.5
## Added to the body's control resistance, percent.
var control_resist := 30.0
## How much bigger it is drawn. Without a size range this is looks only: it is hit and moves like an ordinary one.
var scale := 1.2
## Since API 1.30: with size_max above 0 each elite rolls its own size between the two, times `scale`, and its body
## really is that big: what hits it, what it blocks, how far its blows reach.
var size_min := 0.0
var size_max := 0.0
## Since API 1.30: what tells the modifier apart besides its colour. `mark` is a shape of Access.MARKS drawn before
## the name when the player turned color marks on; `blind_colors` the colour per kind of colour blindness.
var mark := ""
var blind_colors: Dictionary = {}
## Since API 1.30: what it wears, so that it is read before it strikes: one of EliteFeatures.BUILTIN, or "" for none.
var feature := ""
## func(parent: Node3D, info: Dictionary) -> Node3D. Clients, looks only, since API 1.30: what it wears in place of
## `feature`. `info` holds "id", "radius", "height" and "color"; the node stands at the feet of the enemy, facing -Z, and
## has func told(what: String, value: Variant) if it wants to hear what EnemyWorld.tell_elite says.
var view := Callable()
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "ELITE_" + id.to_upper() + "_NAME"))
	items = d.get("items", {})
	color = d.get("color", color)
	cost_mult = float(d.get("cost_mult", cost_mult))
	weight = float(d.get("weight", weight))
	min_difficulty = float(d.get("min_difficulty", min_difficulty))
	health_mult = float(d.get("health_mult", health_mult))
	gold_mult = float(d.get("gold_mult", gold_mult))
	xp_mult = maxf(float(d.get("xp_mult", gold_mult)), 0.0)
	control_resist = float(d.get("control_resist", control_resist))
	scale = float(d.get("scale", scale))
	var sizes: Variant = d.get("size", null)
	if sizes is Array and (sizes as Array).size() == 2:
		size_min = maxf(float(sizes[0]), 0.01)
		size_max = maxf(float(sizes[1]), size_min)
	mark = str(d.get("mark", mark))
	blind_colors = d.get("blind_colors", {})
	feature = str(d.get("feature", feature))
	view = d.get("view", view)
	mod_id = p_mod_id


## Whether its size is real (a size range) and not only drawn.
func sized() -> bool:
	return size_max > 0.0


## Elites in a stable order, identical wherever the same mods are loaded: index in this list + 1.
static func table() -> Array[EliteDef]:
	var out: Array[EliteDef] = []
	for def: EliteDef in Content.elites.values():
		if out.size() >= MAX:
			push_error("[elites] too many elites, '%s' ignored" % def.id)
			continue
		out.append(def)
	return out
