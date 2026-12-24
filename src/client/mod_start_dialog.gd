class_name ModStartDialog
extends Modal
## A start with mods did not finish (ModStart): names the mod it stopped in and offers what to do about it.

## The note of ModStart: {"mod", "during", "mods"}.
var note: Dictionary = {}
## Whether this game already runs without mods (the start before this one), or still with them (its server stopped).
var without_mods := true


func _ready() -> void:
	build("MODS_STOPPED_TITLE")
	var info := Mods.find(str(note.get("mod", "")))
	var during := str(note.get("during", ""))
	if info == null:
		add_text(tr("MODS_STOPPED_UNKNOWN") % ", ".join(PackedStringArray(note.get("mods", []))))
	elif during == "start" or during == "":
		add_text(tr("MODS_STOPPED_IN") % info.name)
	else:
		add_text(tr("MODS_STOPPED_HOOK") % [info.name, during])
	add_text(tr("MODS_STOPPED_SAFE" if without_mods else "MODS_STOPPED_SERVER"), UiStyle.gold)
	# A mod run from its source folder is on whatever the menu says.
	if info and info.source == "":
		var off := add_button("MODS_STOPPED_OFF", func() -> void:
			info.enabled = false
			Mods.save_config()
			_restart(false))
		off.text = (tr("MODS_STOPPED_OFF") % info.name).to_upper()
		off.name = "Off"
	if without_mods:
		add_button("MODS_STOPPED_AGAIN", _restart.bind(false)).name = "Again"
	else:
		add_button("MODS_STOPPED_WITHOUT", _restart.bind(true)).name = "Without"
	add_button("MODS_STOPPED_CLOSE", queue_free).name = "Close"


## The game again, with or without its mods: mounted packs cannot be taken back.
func _restart(skip: bool) -> void:
	Net.stop_local_server()
	Net.args.erase(ModStart.SKIP_ARG)
	if Net.restart_client({ModStart.SKIP_ARG: "true"} if skip else {}):
		get_tree().quit()
