class_name ProjectileDef
extends RefCounted
## A projectile: a shot that flies for a while instead of hitting at once (thrown boulders, fireballs).
## Pure data. The server simulates it and deals the damage; clients only draw it.

const SHAPES := ["ball", "rock"]

var id := ""
## Launch speed, m/s.
var speed := 20.0
## Downward acceleration, m/s². 0 flies straight; above 0 the shooter lobs it in an arc.
var gravity := 0.0
## Hit radius, metres (also the drawn size).
var radius := 0.2
## Seconds before it vanishes on its own.
var life := 3.0
var damage_type := "physical"
## Status effect applied on hit ("" for none), its stacks and duration (< 0 = the effect's default).
var effect := ""
var effect_stacks := 1
var effect_duration := -1.0
## > 0: hitting the ground (or a body) bursts and hurts everything in this radius, metres.
var splash_radius := 0.0
## Turns back to whoever fired it when its flight ends (hit or life over) instead of vanishing, and hurts what it
## meets on the way. Hooks can decide it per shot ("projectile.end"). What is thrown (ThrownWeapons) comes back with
## its owner's reload instead.
var comes_back := false
## How fast it comes back, m/s.
var return_speed := 45.0
var color := Color(1.0, 0.5, 0.15)
## What is drawn in flight: "ball", or "rock", an irregular faceted stone that tumbles.
var shape := "ball"
## How bright it glows (emission energy), for shots of light and fire; such a ball is stretched into a streak along
## its flight. 0: a solid thing of `color`, lit like the world, with an ink outline and a shadow.
var glow := 8.0
## Sound id (SoundDef) played where it hits or bursts; "" for none.
var hit_sound := ""
## What it leaves on the ground where it hits (GroundMarkDef id); as wide as its splash, if it has one.
var mark := ""
## Effect (Fx id) drawn where it hits or bursts in place of "projectile_impact"; "" for that one.
var impact_vfx := ""
## Effect drawn behind it as it flies (ProjectileView.TRAIL_EVERY); "" for none.
var trail_vfx := ""
## func(world: World, info: Dictionary) -> Node3D. Clients, looks only: drawn as this node instead of the ball, or
## of the weapon in flight (docs/modding.md, "A node of your own").
var view := Callable()
## At most this many of the type are nodes of `view` at once; the others are the game's ball.
var view_limit := 64
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	speed = float(d.get("speed", speed))
	gravity = float(d.get("gravity", gravity))
	radius = float(d.get("radius", radius))
	life = float(d.get("life", life))
	damage_type = str(d.get("damage_type", damage_type))
	effect = str(d.get("effect", effect))
	effect_stacks = int(d.get("effect_stacks", effect_stacks))
	effect_duration = float(d.get("effect_duration", effect_duration))
	splash_radius = float(d.get("splash_radius", splash_radius))
	comes_back = bool(d.get("comes_back", comes_back))
	return_speed = maxf(float(d.get("return_speed", return_speed)), 1.0)
	color = d.get("color", color)
	shape = str(d.get("shape", shape))
	glow = maxf(float(d.get("glow", glow)), 0.0)
	hit_sound = str(d.get("hit_sound", hit_sound))
	mark = str(d.get("mark", mark))
	impact_vfx = str(d.get("impact_vfx", impact_vfx))
	trail_vfx = str(d.get("trail_vfx", trail_vfx))
	view = d.get("view", view)
	view_limit = maxi(int(d.get("view_limit", view_limit)), 0)
	mod_id = p_mod_id
