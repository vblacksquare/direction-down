class_name EnemyAttackDef
extends RefCounted
## A telegraphed attack of an enemy: the ground (or a beam) shows where it will land, a warning sounds, and
## `windup` seconds later it does. Pure data; the server runs it (EnemyAttacks), clients draw the telegraph.
## An enemy uses the attacks of the items it carries (ItemDef.enemy_attacks), so any enemy given such an item
## attacks like its first owner did.
##
## Shapes: "circle" (round the enemy, or under its targets with at = "players"), "cone" (in front, towards the
## nearest player), "leap" (a circle where the nearest player stands; the enemy jumps there), "beams"
## (count beams from the enemy, turning while they are active) and "summon" (more enemies appear round it), and those mods add
## (AttackShapeDef).

const SHAPES := ["circle", "cone", "leap", "beams", "summon"]

var id := ""
var shape := "circle"
## circle and mods' shapes: "self" or "players" (one circle under each player, up to count).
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
## Circle and leap radius, metres.
var radius := 5.0
## Cone length, metres, and half angle, degrees.
var reach := 8.0
var angle := 45.0
## > 0: only hits players whose feet are less than this above the ground, so it can be jumped over.
var height := 0.0
## Circles under players and beams: how many.
var count := 3
## Beams: length and width, metres; turn speed, degrees per second; seconds they burn; height above the ground.
var length := 30.0
var width := 1.2
var spin := 35.0
var duration := 5.0
var beam_height := 0.7
## Summon: enemy id -> how many for one player; each further player adds this share of it.
var summon: Dictionary = {}
var per_player := 0.5
## Sound ids (SoundDef): when the telegraph appears and when it strikes.
var warn_sound := ""
var hit_sound := ""
## What the strike leaves on the ground (GroundMarkDef id), as wide as it is; not for beams and summons.
var mark := ""
## Animation of the caster: its model's clips <anim>, <anim>_loop, <anim>_end (CastAnim). "" or a model
## without them: the model's "attack" clip.
var anim := ""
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
	summon = d.get("summon", {})
	per_player = float(d.get("per_player", per_player))
	warn_sound = str(d.get("warn_sound", warn_sound))
	hit_sound = str(d.get("hit_sound", hit_sound))
	mark = str(d.get("mark", mark))
	anim = str(d.get("anim", anim))
	values = d.get("values", {})
	mod_id = p_mod_id
