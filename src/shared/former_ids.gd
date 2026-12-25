class_name FormerIds
extends RefCounted
## What the content of the game's heroes was called before API 1.26, when Navij was "spearman", Hex "walker" and Ruda
## "mage". Profiles and saved runs written before then hold those ids, and mods may name them: whatever takes an id from
## a file or from a mod asks here what it is called today. The former ids stay taken: to define one is to replace what it
## is called today.

const HEROES := {"spearman": "navij", "walker": "hex", "mage": "ruda"}
## Of any kind but a character: no two kinds shared one of these for different heroes.
const CONTENT := {
	# Items; the sounds and the effects to look at that go with some of them were called the same.
	"mage_fire": "ruda_fire", "mage_beam": "ruda_beam", "mage_levitation": "ruda_levitation",
	"mage_defilement": "ruda_defilement", "mage_hoard": "ruda_hoard", "mage_hoarded": "ruda_hoarded", "mage_sea": "ruda_sea",
	"walker_guns": "hex_guns", "walker_rail": "hex_rail", "walker_mortar": "hex_mortar", "walker_leap": "hex_leap",
	"walker_overrun": "hex_overrun",
	# Kits and skins.
	"spearman_hollow": "navij_hollow", "walker_trapper": "hex_trapper", "mage_thirst": "ruda_thirst",
	"walker_bleached": "hex_bleached", "walker_lichen": "hex_lichen", "mage_shroud": "ruda_shroud",
	"mage_coldfire": "ruda_coldfire",
	# Achievements and the facts they count.
	"win_spearman": "win_navij", "win_walker": "win_hex", "win_mage": "win_ruda", "walker_heights": "hex_heights",
	"walker_line": "hex_line", "mage_pyre": "ruda_pyre", "mage_harvest": "ruda_harvest",
	"core:mage_hoard": "core:ruda_hoard", "core:mage_pyre": "core:ruda_pyre",
	"core:walker_high_kills": "core:hex_high_kills", "core:walker_rail_line": "core:hex_rail_line",
	# Sounds, effects to look at, animations and marks on the ground of their own.
	"mage_spread": "ruda_spread", "walker_shot": "hex_shot", "walker_step": "hex_step", "mage_gather": "ruda_gather",
	"mage_wave": "ruda_wave", "mage_wake": "ruda_wake", "mage_lift": "ruda_lift", "walker_tracer": "hex_tracer",
	"walker_round": "hex_round", "walker_rail_charge": "hex_rail_charge", "walker_mortar_fire": "hex_mortar_fire",
	"walker_shell_trail": "hex_shell_trail", "walker_mortar_mark": "hex_mortar_mark",
	"walker_mortar_blast": "hex_mortar_blast", "walker_push_off": "hex_push_off", "walker_landing": "hex_landing",
	"walker_smear": "hex_smear", "walker_overrun_burst": "hex_overrun_burst", "walker_vent": "hex_vent",
	"walker_warm": "hex_warm", "walker_cracks": "hex_cracks", "mage_cast": "ruda_cast", "mage_call": "ruda_call",
	"mage_channel": "ruda_channel", "mage_burst": "ruda_burst", "mage_hurt": "ruda_hurt",
	# Surfaces of Ruda's model.
	"mage_cloth": "ruda_cloth", "mage_steel": "ruda_steel",
}


## The id a character has today.
static func hero(id: String) -> String:
	return HEROES.get(id, id)


## The id anything else has today.
static func today(id: String) -> String:
	return CONTENT.get(id, id)


## The same for the keys of a dictionary. Where both names stand in it, the value is what `join` makes of the two; without
## it the one under today's name counts.
static func keys(from: Dictionary, join: Callable = Callable()) -> Dictionary:
	var out := {}
	for key: Variant in from:
		var id: Variant = today(key) if key is String else key
		if not out.has(id) or (id == key and not join.is_valid()):
			out[id] = from[key]
		elif join.is_valid():
			out[id] = join.call(out[id], from[key])
	return out
