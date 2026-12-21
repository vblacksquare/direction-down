class_name AbilityDef
extends RefCounted
## An active ability. Players get it from items (ItemDef.ability); extra copies of the item
## can add charges or make it stronger.

var id := ""
var name_key := ""
var desc_key := ""
var color := Color(0.2, 0.95, 1.0)
var mana_cost := 0.0
## Seconds to restore one charge.
var cooldown := 1.0
var charges := 1
var charges_per_extra_copy := 0
## func(motor: Dictionary, frame: Array, stats: Dictionary, stacks: int)
## Movement part. Runs on the server AND on the owning client (prediction), so it may only
## read its arguments and change `motor` (see PlayerMotor.burst).
var predict := Callable()
## func(world: World, caster: Dictionary, stacks: int). Server only: damage, effects, spawns.
var use := Callable()
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "ABILITY_" + id.to_upper() + "_NAME"))
	desc_key = str(d.get("desc_key", "ABILITY_" + id.to_upper() + "_DESC"))
	color = d.get("color", color)
	mana_cost = float(d.get("mana_cost", mana_cost))
	cooldown = maxf(float(d.get("cooldown", cooldown)), 0.05)
	charges = maxi(int(d.get("charges", charges)), 1)
	charges_per_extra_copy = int(d.get("charges_per_extra_copy", charges_per_extra_copy))
	predict = d.get("predict", predict)
	use = d.get("use", use)
	mod_id = p_mod_id


func max_charges(stacks: int) -> int:
	return charges + charges_per_extra_copy * maxi(stacks - 1, 0)
