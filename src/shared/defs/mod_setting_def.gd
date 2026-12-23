class_name ModSettingDef
extends RefCounted
## A setting of a mod's own (ModApi.setting), shown on the settings page under the mod's name and kept with the
## player's settings. "switch" is a bool, "number" a float between `min` and `max`, "choice" one of the ids in
## `choices`, "key" a key and gamepad button the player may change (its value is the input action's name).

const TYPES := ["switch", "number", "choice", "key"]

var id := ""
var type := "switch"
var default: Variant = null
var min := 0.0
var max := 1.0
var step := 0.1
var choices: Array = []
## The server's: the host's value counts for everybody, a dedicated server takes it from its config.
var server := false
var name_key := ""
## A longer explanation as a tooltip; left out when the mod has no such text.
var desc_key := ""
## func(value): the value changed, on the computer whose value counts and, for a server's one, on every client.
var changed := Callable()
# A key's defaults, as for ModApi.action.
var bind := ""
var pad := ""
var hold := false
## A key the server needs to know is down (ActionDef.shared).
var shared := false
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	mod_id = p_mod_id
	type = str(d.get("type", "switch"))
	min = float(d.get("min", min))
	max = float(d.get("max", max))
	step = float(d.get("step", step))
	choices = d.get("choices", [])
	server = bool(d.get("server", false))
	var key := ("SETTING_%s_%s" % [mod_id, id]).to_upper()
	name_key = str(d.get("name_key", key))
	desc_key = str(d.get("desc_key", key + "_DESC"))
	changed = d.get("changed", changed)
	bind = str(d.get("bind", ""))
	pad = str(d.get("pad", ""))
	hold = bool(d.get("hold", false))
	shared = bool(d.get("shared", false))
	default = clean(d.get("default", {"switch": false, "number": min, "choice": choices[0] if not choices.is_empty() else "",
		"key": ""}.get(type)))


## A value of the setting's type and within its limits; the default if it can't be one.
func clean(v: Variant) -> Variant:
	match type:
		"switch":
			return v if v is bool else (default if default != null else false)
		"number":
			if not (v is int or v is float) or not is_finite(float(v)):
				return default if default != null else min
			return clampf(snappedf(float(v), step) if step > 0.0 else float(v), min, max)
		"choice":
			if str(v) in choices:
				return str(v)
			return default if default != null else (str(choices[0]) if not choices.is_empty() else "")
	return str(v) if v != null else ""


## The key under which its value is saved and sent: "mod.setting".
func key() -> String:
	return "%s.%s" % [mod_id, id]


## The input action of a "key" setting.
func action() -> String:
	return ActionDef.PREFIX + "%s_%s" % [mod_id, id]


## The text of one of its choices: SETTING_<MOD>_<ID>_<CHOICE>, or the choice itself.
func choice_text(choice: String) -> String:
	var text_key := "%s_%s" % [name_key, choice.to_upper()]
	var text := String(TranslationServer.translate(text_key))
	return choice if text == text_key else text
