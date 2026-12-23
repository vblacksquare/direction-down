class_name ActionDef
extends RefCounted
## A key of a mod's own, listed on the settings page like the game's. A `both` mod's key travels in the input frame, so
## the server and the predicting client see it alike (pressed()); a `client` mod reads its with
## Input.is_action_pressed(def.action()).

const PREFIX := "mod_"
## The bits of an input frame's buttons that belong to mods (NetConst.BTN_* are below).
const FIRST_BIT := 8
const MOST := 24

var id := ""
var name_key := ""
## Default key: "mouse_left", "mouse_right", "mouse_middle" or a key name ("X"). Taken or empty: none until the player
## chooses one.
var bind := ""
## Default gamepad button ("a", "rt", "dpad_left"...: Binds.PAD_NAMES, PAD_TRIGGERS). Taken or empty: the d-pad's
## left or right if free, else it is on the ability wheel.
var pad := ""
## Down for as long as the key is; otherwise only in the frame it is pressed.
var hold := false
## Whether it goes into the input frame: the server knows it too.
var shared := true
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "ACTION_" + id.to_upper()))
	bind = str(d.get("bind", ""))
	pad = str(d.get("pad", ""))
	hold = bool(d.get("hold", false))
	mod_id = p_mod_id


## Its name in Godot's InputMap and in the saved bindings.
func action() -> String:
	return PREFIX + id


## The bit of the shared action `id` in an input frame's buttons, 0 if there is none. By sorted ids, so it does not
## depend on the order the mods were loaded in.
static func bit(id: String) -> int:
	var i := Content.shared_actions.find(id)
	return 0 if i < 0 else 1 << (FIRST_BIT + i)


## Whether the key is down in this input frame (for a `hold` one; otherwise: was pressed in it).
static func pressed(frame: Array, id: String) -> bool:
	return int(frame[NetConst.F_BUTTONS]) & bit(id) != 0


## NetConst.EDGE_BITS and those of the mods' keys that count once per press.
static func edge_bits() -> int:
	var out := NetConst.EDGE_BITS
	for id in Content.shared_actions:
		if not (Content.actions[id] as ActionDef).hold:
			out |= bit(id)
	return out
