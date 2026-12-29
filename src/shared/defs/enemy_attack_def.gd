class_name EnemyAttackDef
extends RefCounted
## A telegraphed attack of an enemy: the ground (or a beam) shows where it will land, a warning sounds, and
## `windup` seconds later it does. Pure data; the server runs it (EnemyAttacks), clients draw the telegraph.
## An enemy uses the attacks of the items it carries (ItemDef.enemy_attacks), so any enemy given such an item
## attacks like its first owner did.
##
## Shapes: "circle" (round the enemy, under its targets with at = "players", or under the nearest one with at =
## "target"), "dive" (a circle where the nearest player stands; the enemy swoops down into it and stays low while it
## recovers), "cone" (in front, towards the
## nearest player), "leap" (a circle where the nearest player stands; the enemy jumps there), "beams"
## (count beams from the enemy, turning while they are active), "summon" (more enemies appear round it), "wave" (a blow
## on the ground ahead, then a ring running out from it, to be jumped over), "vines" (seizes the enemies round it and
## throws them at the players, one after another) and "volley" (shots at every player in reach, up in the air too), and
## those mods add (AttackShapeDef).

const SHAPES := ["circle", "cone", "leap", "dive", "beams", "summon", "wave", "vines", "volley"]

var id := ""
var shape := "circle"
## circle and mods' shapes: "self", "players" (one circle under each player, up to count) or "target" (circle: one
## under the nearest player).
var at := "self"
var damage := 20.0
var damage_type := "physical"
## Seconds between the telegraph and the strike.
var windup := 1.2
var cooldown := 8.0
## Seconds the enemy still stands after the strike.
var recover := 0.4
## Used only while the nearest player is within these distances, metres.
var min_range := 0.0
var max_range := 30.0
## Circle and leap radius, metres; of the blow a wave starts from; how far vines reach for enemies.
var radius := 5.0
## Cone length, metres, and half angle, degrees. Wave: how far ahead of the enemy the blow lands.
var reach := 8.0
var angle := 45.0
## > 0: only hits players whose feet are less than this above the ground, so it can be jumped over.
## Of a wave only the ring.
var height := 0.0
## Circles under players, beams, enemies vines throw (for one player; `per_player` adds): how many.
var count := 3
## Looks only: a ProjectileDef id whose shot is seen arcing from the caster into the first circle over the windup
## (a mortar's shell). "" for none.
var lob := ""
## Beams: length and width, metres; turn speed, degrees per second; seconds they burn; height above the ground.
## Wave: how far it runs and how thick the ring is, metres, and how many seconds it takes. Vines: `duration` is the
## seconds all `count` throws take. Dive: how long the swoop takes, at the end of the windup.
var length := 30.0
var width := 1.2
var spin := 35.0
var duration := 5.0
var beam_height := 0.7
## Wave: damage of the ring; less than 0: that of the blow.
var wave_damage := -1.0
## Summon: enemy id -> how many for one player; each further player adds this share of it. Vines: whom they pull out of
## the ground when there are fewer than `count` enemies near.
var summon: Dictionary = {}
var per_player := 0.5
## EffectDef id a player it hits is left with, and for how long (0: the effect's own duration). "" for none.
var effect := ""
var effect_time := 0.0
## How fast a player it hits is flung away, metres per second: along the ground and up. A negative `knock` drags them
## towards where it landed.
var knock := 0.0
var knock_up := 0.0
## Whether it flings the other enemies in it as well. They are not hurt, and bosses stand.
var shove := false
## Vines: the attack (a circle) an enemy they throw comes down as. The windup is its flight, longer from afar.
var throws := ""
## Sound ids (SoundDef): when the telegraph appears and when it strikes.
var warn_sound := ""
var hit_sound := ""
## What the strike leaves on the ground (GroundMarkDef id), as wide as it is; not for beams and summons.
var mark := ""
## Volley: what it fires (ProjectileDef id), which also says the type of the damage, its splash and its effect.
var projectile := ""
## Volley: how many shots side by side in each salvo: the first as the windup ends, the last `duration` seconds later
## (0 if left out).
var salvos: Array = [1]
## Volley: degrees between two shots of a salvo.
var spread := 6.0
## Volley: how far ahead of a moving target it aims. 0: at where the target is, 1: at where it will be by then.
var lead := 1.0
## Volley: where its shots leave, metres from the caster's feet as in its model (x to its right, y up, z behind it).
var muzzle := Vector3(0.0, 1.5, -0.5)
## Volley: where what it fires is taken up, as `muzzle`, to be brought there over the windup. Left out: it grows at the
## muzzle itself.
var pickup := Vector3.INF
## Whether it also hits who is up in the air; every volley does. While the nearest target is up there, attacks that do go
## before those that would hit the ground under it.
var air := false
## Since API 1.30: how high above the ground a circle, cone or mod's shape still hits, metres.
var reach_up := 3.0
## Since API 1.30: whether an attack struck out of the body grows with a bigger one (its radius, reach, length, width,
## and the distances it is used at). false: always as said here.
var grows := true
## Since API 1.34: the share of its speed at which the enemy goes on walking while this is under way, from the telegraph to
## the end of `recover`. 0: it stands. Only for one whose behaviour says where it goes, as a boss's does. The telegraph
## stays where it was shown; the shots of a volley leave from where the enemy is by then.
var moves := 0.0
## Animation of the caster: its model's clips <anim>, <anim>_loop, <anim>_end (CastAnim). "" or a model
## without them: the model's "attack" clip.
var anim := ""
## > 0: while it is under way (windup and `duration`), whoever stands within `current_radius` metres of its first
## point is carried towards that point at this speed, m/s, on top of walking.
var current := 0.0
var current_radius := 20.0
## func(world: World, telegraph: Dictionary) -> void. Clients, looks only: the strike lands.
var strike_view := Callable()
## func(world: World, telegraph: Dictionary, node: Node3D) -> void. Clients, looks only: the telegraph appears. What is
## added under `node` shows the blow coming and goes with the telegraph.
var warn_view := Callable()
## Wave: func(world: World, telegraph: Dictionary) -> GroundWave. Clients, looks only: draws the running ring in place of
## the plain one; it has setup() and run(seconds) like GroundWave.
var wave_view := Callable()
## Numbers of its own for a mod's shape: the telegraph carries them. Only what an RPC can send.
var values: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	shape = str(d.get("shape", shape))
	at = str(d.get("at", at))
	damage = float(d.get("damage", damage))
	damage_type = str(d.get("damage_type", damage_type))
	windup = float(d.get("windup", windup))
	cooldown = float(d.get("cooldown", cooldown))
	recover = float(d.get("recover", recover))
	min_range = float(d.get("min_range", min_range))
	max_range = float(d.get("max_range", max_range))
	radius = float(d.get("radius", radius))
	reach = float(d.get("reach", reach))
	angle = float(d.get("angle", angle))
	height = float(d.get("height", height))
	count = int(d.get("count", count))
	length = float(d.get("length", length))
	width = float(d.get("width", width))
	spin = float(d.get("spin", spin))
	duration = float(d.get("duration", duration))
	beam_height = float(d.get("beam_height", beam_height))
	wave_damage = float(d.get("wave_damage", wave_damage))
	summon = d.get("summon", {})
	per_player = float(d.get("per_player", per_player))
	effect = str(d.get("effect", effect))
	effect_time = float(d.get("effect_time", effect_time))
	moves = clampf(float(d.get("moves", moves)), 0.0, 1.0)
	knock = float(d.get("knock", knock))
	knock_up = float(d.get("knock_up", knock_up))
	shove = bool(d.get("shove", shove))
	throws = str(d.get("throws", throws))
	warn_sound = str(d.get("warn_sound", warn_sound))
	hit_sound = str(d.get("hit_sound", hit_sound))
	mark = str(d.get("mark", mark))
	projectile = str(d.get("projectile", projectile))
	salvos = d.get("salvos", salvos)
	spread = float(d.get("spread", spread))
	lead = float(d.get("lead", lead))
	muzzle = d.get("muzzle", muzzle)
	pickup = d.get("pickup", pickup)
	air = bool(d.get("air", air)) or shape == "volley"
	if shape == "volley":
		duration = float(d.get("duration", 0.0)) if salvos.size() > 1 else 0.0
	reach_up = float(d.get("reach_up", reach_up))
	grows = bool(d.get("grows", grows))
	anim = str(d.get("anim", anim))
	lob = str(d.get("lob", lob))
	current = float(d.get("current", current))
	current_radius = float(d.get("current_radius", current_radius))
	strike_view = d.get("strike_view", strike_view)
	warn_view = d.get("warn_view", warn_view)
	wave_view = d.get("wave_view", wave_view)
	values = d.get("values", {})
	mod_id = p_mod_id
