extends Node
## Languages: a mod brings one, texts it lacks are shown in Russian, a mod without Russian texts still has names, the
## mod lower in the order wins, and the settings page offers the choice. Real packs, written here.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/languages.gd

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_languages_%d" % OS.get_process_id())


func _ready() -> void:
	Net.args["mods-dir"] = _dir
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	Net.args["settings"] = _dir.path_join("settings.cfg")
	DirAccess.make_dir_recursive_absolute(_dir)
	UiTheme.install()
	Settings.load_file()
	_check_alone()
	_pack("a_english", {"en": {"LANGUAGE_NAME": "English", "MODS_BACK": "Back", "SETTING_LANGUAGE": "Language"}})
	_pack("b_items", {"en": {"ITEM_B_NAME": "Bell", "MODS_UP": "Up"}, "de": {"ITEM_B_NAME": "Glocke"}})
	_pack("c_reword", {"ru": {"MODS_BACK": "Обратно"}})
	Mods.load_all("client")
	_check_texts()
	_check_choice()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] languages: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_alone() -> void:
	Mods.load_all("client")
	_check("the game alone speaks Russian", Mods.languages(), {"ru": "Русский"})
	_check("... whatever was chosen", Mods.language("en"), "ru")
	_check("there is nothing to choose", _language_row(), null)


func _check_texts() -> void:
	_check("a mod names its language, one with item texts only does not", Mods.languages(), {"ru": "Русский", "en": "English"})
	TranslationServer.set_locale("en")
	_check("a translated text", tr("MODS_BACK"), "Back")
	_check("one that is missing is in Russian", tr("MODS_DOWN"), "Ниже")
	_check("another mod's texts join in", tr("ITEM_B_NAME"), "Bell")
	TranslationServer.set_locale("ru")
	_check("a later mod rewords the game", tr("MODS_BACK"), "Обратно")
	_check("a mod without Russian shows its first language", tr("ITEM_B_NAME"), "Bell")
	_check("... which replaces no Russian text", tr("MODS_UP"), "Выше")


func _check_choice() -> void:
	_check("the chosen language", Mods.language("en"), "en")
	_check("one that nobody brings any more", Mods.language("fr") in ["ru", "en"], true)
	var list := _language_row()
	_check("the settings page offers it", list != null, true)
	if list == null:
		return
	var names: Array = range(list.item_count).map(func(i: int) -> String: return list.get_item_text(i))
	_check("... with the system's first", names, ["Как в системе", "Русский", "English"])
	list.item_selected.emit(2)
	_check("choosing it", Settings.values.language, "en")
	Settings.save()
	Settings.load_file()
	_check("... is remembered", Settings.values.language, "en")


func _language_row() -> OptionButton:
	for menu in get_children():
		menu.free()
	var page := SettingsMenu.new()
	add_child(page)
	for label: Label in page.find_children("*", "Label", true, false):
		if label.text.begins_with(tr("SETTING_LANGUAGE") + " "):
			return label.get_parent().find_children("*", "OptionButton", true, false)[0]
	return null


func _pack(id: String, texts: Dictionary) -> void:
	var packer := PCKPacker.new()
	packer.pck_start(_dir.path_join(id + ".pck"))
	var info := {"id": id, "version": "1.0.0", "side": "client", "languages": texts.keys()}
	packer.add_file_from_buffer("res://mods/%s/mod.json" % id, JSON.stringify(info).to_utf8_buffer())
	packer.add_file_from_buffer("res://mods/%s/main.gd" % id, "extends ModBase\n".to_utf8_buffer())
	for locale: String in texts:
		packer.add_file_from_buffer("res://mods/%s/lang/%s.json" % [id, locale], JSON.stringify(texts[locale]).to_utf8_buffer())
	packer.flush()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
