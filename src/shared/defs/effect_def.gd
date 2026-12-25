class_name EffectDef
extends RefCounted
## A status effect (burn, slow, stun...). Pure data: the server applies it the same way
## to players and enemies. All strengths are per stack.

## An effect whose duration is this or more stays until something takes it away: no seconds are shown for it.
const LASTING := 3600.0

var id := ""
var name_key := ""
## What it does beyond the numbers here, optional: the character sheet adds it to them.
var desc_key := ""
## Tint of an affected enemy; the highest priority effect wins.
var color := Color.WHITE
var priority := 0
## How far the tint takes over from the enemy's own colours, 0 to 1.
var tint := 1.0
## Default duration in seconds; applying again adds a stack and refreshes the timer.
var duration := 3.0
var max_stacks := 1
## Crowd control: its duration is reduced by the target's "control_resist" stat.
var control := false
## Damage over time per stack, scaled by the applier's "power".
var damage_per_second := 0.0
## The same as a share of the body's full health, percent per second.
var damage_percent_per_second := 0.0
var damage_type := "magical"
## Change of movement and attack speed per stack, percent (negative slows down).
var move_speed_pct := 0.0
var attack_speed_pct := 0.0
## Change of the player's own healing over time (the stat "health_regen") per stack, percent: -100 in all stops it.
var health_regen_pct := 0.0
## Armor added per stack (negative breaks armor).
var armor := 0.0
## Physical resistance added per stack, percentage points on top of what armor blocks (negative: the body takes
## that much more physical damage, even without any armor). Scaled by the applier's "power".
var physical_resist := 0.0
## Stat id -> value added per stack to whoever has it, on top of its items: the body's stats are computed anew when the
## effect comes and goes.
var stats: Dictionary = {}
## The same for magical damage, on top of the stat "magic_resist", and for a mod's types magic defends against.
var magic_resist := 0.0
## The target cannot move, attack or use abilities.
var stuns := false
## Little flames in `color` play on the body (a fire; see Flames).
var flames := false
## Threads of liquid in `color` wind round the body, one for every stack (see Coils).
var coils := false
## Sound id played where the effect takes hold of a body ("" = none).
var sound := ""
## What an affected body leaves on the ground as it goes (GroundMarkDef id).
var mark := ""
## Good for whoever has it. By default whatever does not hurt, slow, stun or strip armor is.
var buff := true
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "EFFECT_" + id.to_upper() + "_NAME"))
	desc_key = str(d.get("desc_key", "EFFECT_" + id.to_upper() + "_DESC"))
	color = d.get("color", color)
	priority = int(d.get("priority", priority))
	tint = clampf(float(d.get("tint", tint)), 0.0, 1.0)
	duration = float(d.get("duration", duration))
	max_stacks = clampi(int(d.get("max_stacks", max_stacks)), 1, 255)
	control = bool(d.get("control", control))
	damage_per_second = float(d.get("damage_per_second", damage_per_second))
	damage_percent_per_second = float(d.get("damage_percent_per_second", damage_percent_per_second))
	damage_type = str(d.get("damage_type", damage_type))
	move_speed_pct = float(d.get("move_speed_pct", move_speed_pct))
	attack_speed_pct = float(d.get("attack_speed_pct", attack_speed_pct))
	health_regen_pct = float(d.get("health_regen_pct", health_regen_pct))
	armor = float(d.get("armor", armor))
	physical_resist = float(d.get("physical_resist", physical_resist))
	stats = d.get("stats", {})
	magic_resist = float(d.get("magic_resist", magic_resist))
	stuns = bool(d.get("stuns", stuns))
	flames = bool(d.get("flames", flames))
	coils = bool(d.get("coils", coils))
	sound = str(d.get("sound", sound))
	mark = str(d.get("mark", mark))
	buff = bool(d.get("buff", not (stuns or hurts()
			or ([move_speed_pct, attack_speed_pct, health_regen_pct, armor, physical_resist, magic_resist] + stats.values()).min() < 0.0)))
	mod_id = p_mod_id


## Whether it does damage over time.
func hurts() -> bool:
	return damage_per_second > 0.0 or damage_percent_per_second > 0.0
