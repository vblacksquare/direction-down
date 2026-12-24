extends Node
## Languages: the game speaks Russian and English and a mod may bring more, texts one lacks are shown in Russian, a mod
## without Russian texts still has names, the mod lower in the order wins, the system's language is taken until one is
## chosen, and the settings page switches it at once. Real packs, written here.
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
	_pack("c_reword", {"ru": {"MODS_BACK": "Обратно", "C_ONLY_RUSSIAN": "Только так"}})
	_pack("d_german", {"de": {"LANGUAGE_NAME": "Deutsch", "MODS_BACK": "Zurück"}})
	Mods.load_all("client")
	_check_texts()
	await _check_choice()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] languages: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_alone() -> void:
	Mods.load_all("client")
	_check("the game alone speaks two languages", Mods.languages(), {"ru": "Русский", "en": "English"})
	_check("the chosen one wins over the system's", Mods.language("en", "ru_RU"), "en")
	for system: String in ["ru_RU", "uk_UA", "be_BY"]:
		_check("with none chosen, %s gets Russian" % system, Mods.language("", system), "ru")
	for system: String in ["en_US", "de_DE", "zh_CN"]:
		_check("... and %s English" % system, Mods.language("", system), "en")


func _check_texts() -> void:
	_check("a mod brings a language, one with item texts only does not", Mods.languages(),
		{"ru": "Русский", "en": "English", "de": "Deutsch"})
	_check("... which its system's players get", Mods.language("", "de_AT"), "de")
	TranslationServer.set_locale("en")
	_check("a translated text", tr("MODS_BACK"), "Back")
	_check("one that is missing is in Russian", tr("C_ONLY_RUSSIAN"), "Только так")
	_check("another mod's texts join in", tr("ITEM_B_NAME"), "Bell")
	TranslationServer.set_locale("de")
	_check("the third language", tr("MODS_BACK"), "Zurück")
	TranslationServer.set_locale("ru")
	_check("a later mod rewords the game", tr("MODS_BACK"), "Обратно")
	_check("a mod without Russian shows its first language", tr("ITEM_B_NAME"), "Bell")
	_check("... which replaces no Russian text", tr("MODS_UP"), "Выше")


func _check_choice() -> void:
	_check("the chosen language", Mods.language("en"), "en")
	_check("one that nobody brings any more", Mods.language("fr", "fr_FR"), "en")
	Net.args["lang"] = "de"
	_check("the launch switch wins over the setting", Mods.chosen_language(), "de")
	var list := _language_row()
	_check("the settings page offers it", list != null, true)
	if list == null:
		return
	var names: Array = range(list.item_count).map(func(i: int) -> String: return list.get_item_text(i))
	_check("... with the system's first", names, ["Как в системе", "Русский", "English", "Deutsch"])
	list.item_selected.emit(2)
	_check("choosing it", Settings.values.language, "en")
	_check("... ends the launch switch", Mods.chosen_language(), "en")
	await get_tree().process_frame
	await get_tree().process_frame
	var headings: Array = get_child(0).find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text)
	_check("... and the open page rewrites itself", "Language" in headings, true)
	Settings.save()
	Settings.load_file()
	_check("... is remembered", Settings.values.language, "en")


func _language_row() -> OptionButton:
	for menu in get_children():
		menu.free()
	var page := SettingsMenu.new()
	add_child(page)
	var list: Array = page.find_children("language", "OptionButton", true, false)
	return null if list.is_empty() else list[0]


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
