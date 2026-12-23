class_name LookDef
extends RefCounted
## A look that the server puts on one body (World.set_look): an enemy or a player. Looks only, nothing about hits.
## A body can wear several at once: tints multiply, glows add up, scales multiply, and every model is hung on it.

var id := ""
## Multiplies the colour of the body; above 1 brightens. Its alpha is how much of it counts.
var tint := Color.WHITE
## Light along the edges of the body; transparent: none. `glow_energy` is how strong.
var glow := Color(0, 0, 0, 0)
var glow_energy := 1.0
## A .glb hung on the body, relative to the mod's folder, and its size.
var model := ""
var model_scale := 1.0
## func(world: World, info: Dictionary) -> Node3D, a node of your own hung on the body instead of `model`.
var view := Callable()
## Where `model` or `view` hangs: "head", "center", "feet", a Vector3 (metres from the feet, facing -Z), or on a
## player a mount point of MountPoints ("crown", "back_of_head").
var point: Variant = "head"
## The body is drawn this many times as big. Its hit size stays.
var scale := 1.0
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	tint = d.get("tint", tint)
	glow = d.get("glow", glow)
	glow_energy = float(d.get("glow_energy", glow_energy))
	model = str(d.get("model", model))
	model_scale = float(d.get("model_scale", model_scale))
	view = d.get("view", view)
	point = d.get("point", point)
	scale = maxf(float(d.get("scale", scale)), 0.01)
	mod_id = p_mod_id
