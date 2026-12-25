class_name GroundMarkDef
extends RefCounted
## A mark left on the ground (ModApi.ground_mark): a footprint, a scorched patch, cracks. Pure data, looks only; every
## client lays its own (GroundTracks), nothing is sent. What leaves one names it: ProjectileDef.mark,
## EnemyDef.tracks and .remains, EnemyAttackDef.mark, EffectDef.mark, WeaponDef.mark.

const SHAPES := ["foot", "burn", "crack", "pricks", "block", "picture"]

var id := ""
## How it is drawn (ground_mark.gdshader); "picture" is `texture`: its colour and its alpha.
var shape := "burn"
var texture := ""
var color := Color(0.05, 0.045, 0.045)
## Metres across and along the way; what hits an area passes a size of its own.
var size := Vector2(1.0, 1.0)
## Seconds it stays; it fades over the last `fade` of them, a share.
var life := 40.0
var fade := 0.4
## How much sooner the rain washes it away: 2 means three times as fast in full rain.
var wash := 1.0
## How much of it shows on dry, clean ground, 0 to 1; wet ground and ash take the whole print.
var dry := 1.0
## Seconds it glows at first, and the colour of that.
var glow_time := 0.0
var glow := Color(1.0, 0.32, 0.06)
## What becomes of the grass in it: pressed down for a moment, or burnt to stubble.
var press := false
var burn := false
## Steps: metres between two prints, and how far left and right of the way they lie.
var stride := 1.0
var side := 0.1
## At most this many at once: the oldest go first.
var count := 128
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = FormerIds.today(str(d.get("id", "")))
	shape = str(d.get("shape", shape))
	texture = str(d.get("texture", texture))
	color = d.get("color", color)
	var s: Variant = d.get("size", size)
	size = s if s is Vector2 else Vector2.ONE * float(s)
	life = maxf(float(d.get("life", life)), 0.1)
	fade = clampf(float(d.get("fade", fade)), 0.01, 1.0)
	wash = maxf(float(d.get("wash", wash)), 0.0)
	dry = clampf(float(d.get("dry", dry)), 0.0, 1.0)
	glow_time = maxf(float(d.get("glow_time", glow_time)), 0.0)
	glow = d.get("glow", glow)
	press = bool(d.get("press", press))
	burn = bool(d.get("burn", burn))
	stride = maxf(float(d.get("stride", stride)), 0.1)
	side = float(d.get("side", side))
	count = clampi(int(d.get("count", count)), 1, 4096)
	mod_id = p_mod_id
