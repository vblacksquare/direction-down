class_name VfxDef
extends RefCounted
## A visual effect of a mod (ModApi.vfx), looked up by id (Fx.show, Fx.play): a new one, or a change to one of the
## game's (Fx.BUILTIN). Only the fields a mod gives change anything; registering the id again keeps the rest.
## Looks only, clients only.

var id := ""
## Draw it as this effect of the game, with the colour, size and duration here. Ignored when `play` is set.
var base := ""
## The effect's main colour (Color), or null for the game's own.
var color: Variant = null
## Multipliers of the effect's size and of how long it lasts.
var size := 1.0
var duration := 1.0
## func(parent: Node3D, args: Dictionary) -> Node: draws it instead of the game. See docs/modding.md for `args`.
var play := Callable()
## Whether it is drawn once, out of sight, as a match loads (EffectWarmup), so that its first use does not freeze.
var warmup := true
var mod_id := ""


## old: what was registered under this id before; its fields stand where `d` has none.
func _init(d: Dictionary = {}, p_mod_id: String = "", old: VfxDef = null) -> void:
	id = FormerIds.today(str(d.get("id", "")))
	if old:
		base = old.base
		color = old.color
		size = old.size
		duration = old.duration
		play = old.play
		warmup = old.warmup
	base = str(d.get("base", base))
	color = d.get("color", color)
	size = maxf(float(d.get("size", size)), 0.0)
	duration = maxf(float(d.get("duration", duration)), 0.01)
	play = d.get("play", play)
	warmup = bool(d.get("warmup", warmup))
	mod_id = p_mod_id
