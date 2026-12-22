extends Node
## Finds, orders and activates mods.
##
## Every mod lives at res://mods/<id>/ with a mod.json. Built-in mods (the base game, "core")
## ship inside the game; external mods are <id>.pck files in the mods folder, mounted over res://
## (a pack may also replace any game file: the mod lower in the order wins). Only the mods that are
## activated get mounted, in load order.
##
## --mod-set=id,id overrides which "both" mods run, to match a server without touching the settings.

const BUILTIN_ROOT := "res://mods"
const ORDER_FILE := "user://mods.cfg"
## Always loaded first: the base game is a mod like any other, but everything depends on it.
const CORE_ID := "core"
## The language the base game is written in; a text another language lacks is shown in it (project.godot,
## locale/fallback).
const MAIN_LANGUAGE := "ru"
## A language is offered to the player when somebody names it with this text.
const LANGUAGE_NAME := "LANGUAGE_NAME"

## Every discovered mod, in load order.
var discovered: Array[ModInfo] = []
## Activated mods, in load order.
var loaded: Array[ModInfo] = []
## .pck file table of each external mod, by id.
var packs: Dictionary = {}
## Problems found in the loaded mods, one line each, starting with the mod's id (see ModCheck).
var problems: Array[String] = []
## [mod id, event] of every api.on(), checked once all mods are loaded.
var subscriptions: Array = []
var side := ""
var _instances: Array[ModBase] = []
## locale -> Translation, with the texts of every mod: the one lower in the order wins.
var _texts: Dictionary = {}


## Folder with external .pck mods.
func external_dir() -> String:
	if Net.has_arg("mods-dir"):
		return Net.arg("mods-dir")
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://build/mods")
	return OS.get_executable_path().get_base_dir().path_join("mods")


## p_side: "server" or "client".
func load_all(p_side: String) -> void:
	side = p_side
	discovered.clear()
	packs.clear()
	problems.clear()
	subscriptions.clear()
	for t: Translation in _texts.values():
		TranslationServer.remove_translation(t)
	_texts.clear()
	var by_id: Dictionary = {}
	for info in _discover_builtin():
		by_id[info.id] = info
	for info in _discover_packs():
		if by_id.has(info.id):
			push_error("[mods] %s: a built-in mod cannot be replaced by a pack" % info.id)
			continue
		by_id[info.id] = info
	discovered = _ordered(by_id)
	# Mount every pack before activating any mod: a pack may replace files of a mod above it.
	var wanted := discovered.filter(func(m: ModInfo) -> bool: return _should_run(m))
	var refusals := ModRequirements.problems(wanted, by_id)
	for info: ModInfo in wanted:
		info.refused = refusals.get(info.id, [])
		if not info.refused.is_empty():
			report("%s: not started: %s" % [info.id, ModRequirements.describe(info.refused)])
		elif info.api == "":
			report("%s: mod.json names no \"api\" version (this game has %s)" % [info.id, ModApi.VERSION])
	var running := wanted.filter(func(m: ModInfo) -> bool: return m.refused.is_empty() and _mount(m))
	for info: ModInfo in running:
		_activate(info)
	_fill_main_language()
	check()
	print("[mods] side=%s loaded: %s" % [side, ", ".join(loaded.map(func(m: ModInfo) -> String: return m.signature()))])
	if not problems.is_empty():
		print("[mods] %d problem(s) in mods, see the warnings" % problems.size())


## Checks everything the loaded mods registered (ModCheck); returns `problems`.
func check() -> Array[String]:
	for text in ModCheck.run(subscriptions):
		report(text)
	return problems


## Records a problem of a mod and warns about it, once.
func report(text: String) -> void:
	if text in problems:
		return
	problems.append(text)
	push_warning("[mods] " + text)


func find(id: String) -> ModInfo:
	for info in discovered:
		if info.id == id:
			return info
	return null


## Puts the mods of `discovered` after the ones they require, wherever the user moved them.
func sort_requirements() -> void:
	var by_id := _by_id()
	discovered.assign(ModRequirements.ordered(by_id.keys(), by_id).map(func(id: String) -> ModInfo: return by_id[id]))


## Which of the mods switched on now could not start, and why (ModRequirements.problems).
func requirement_problems() -> Dictionary:
	return ModRequirements.problems(discovered.filter(func(m: ModInfo) -> bool: return m.enabled), _by_id())


func _by_id() -> Dictionary:
	var out: Dictionary = {}
	for info in discovered:
		out[info.id] = info
	return out


## Saves the current order and enabled flags of `discovered`; applied on the next start.
func save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.load(config_path())
	cfg.set_value("mods", "order", discovered.map(func(m: ModInfo) -> String: return m.id))
	cfg.set_value("mods", "disabled", discovered.filter(func(m: ModInfo) -> bool: return not m.enabled)
		.map(func(m: ModInfo) -> String: return m.id))
	var err := cfg.save(config_path())
	if err != OK:
		push_error("[mods] cannot save %s: %s" % [config_path(), error_string(err)])


func config_path() -> String:
	return Net.arg("mods-cfg", ORDER_FILE)


## Files that several enabled mods put at the same path: {"res://path": [id, ...]}, ids in load order.
func file_conflicts() -> Dictionary:
	var owners: Dictionary = {}
	for info in discovered:
		if not info.enabled or not packs.has(info.id):
			continue
		for path: String in packs[info.id].content_paths():
			if not owners.has(path):
				owners[path] = []
			owners[path].append(info)
	var out: Dictionary = {}
	for path: String in owners:
		var mods: Array = owners[path]
		var sides := mods.map(func(m: ModInfo) -> String: return m.side)
		# A server-only and a client-only mod are never loaded into the same process.
		if mods.size() > 1 and ("both" in sides or sides.count("server") > 1 or sides.count("client") > 1):
			out[path] = mods.map(func(m: ModInfo) -> String: return m.id)
	return out


func is_loaded(id: String) -> bool:
	return loaded.any(func(m: ModInfo) -> bool: return m.id == id)


## Mods that must match between server and client.
func network_signature() -> Array:
	var out: Array = []
	for m in loaded:
		if m.side == "both":
			out.append(m.signature())
	out.sort()
	return out


func _should_run(info: ModInfo) -> bool:
	if info.side != "both" and info.side != side:
		return false
	if info.side == "both" and info.id != CORE_ID and Net.has_arg("mod-set"):
		return info.id in Net.arg("mod-set").split(",", false)
	return info.enabled


func _discover_builtin() -> Array[ModInfo]:
	var out: Array[ModInfo] = []
	var d := DirAccess.open(BUILTIN_ROOT)
	if d == null:
		push_error("[mods] no %s folder" % BUILTIN_ROOT)
		return out
	for sub in d.get_directories():
		var path := BUILTIN_ROOT.path_join(sub).path_join("mod.json")
		if FileAccess.file_exists(path):
			var info := ModInfo.from_file(path)
			if info:
				info.builtin = true
				out.append(info)
	return out


## Reads <id>.pck files without mounting them. A pack must contain res://mods/<id>/mod.json.
func _discover_packs() -> Array[ModInfo]:
	var out: Array[ModInfo] = []
	var dir := external_dir()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	var files := d.get_files()
	files.sort()
	for f in files:
		if f.get_extension() != "pck":
			continue
		var pack_path := dir.path_join(f)
		var id := f.get_basename()
		var reader := PckReader.open(pack_path)
		if reader == null:
			push_error("[mods] cannot read %s" % pack_path)
			continue
		var info := reader.mod_info(id)
		if info == null:
			push_error("[mods] %s has no valid res://mods/%s/mod.json (pack file name must be <mod id>.pck)" % [f, id])
			continue
		info.pack_path = pack_path
		packs[info.id] = reader
		out.append(info)
	return out


func _mount(info: ModInfo) -> bool:
	if info.pack_path == "" or ProjectSettings.load_resource_pack(info.pack_path, true):
		return true
	push_error("[mods] failed to mount %s" % info.pack_path)
	return false


## core first, then the user's saved order, then the rest alphabetically; a mod always after those it requires.
func _ordered(by_id: Dictionary) -> Array[ModInfo]:
	var cfg := ConfigFile.new()
	cfg.load(config_path())
	var saved_order: Array = cfg.get_value("mods", "order", [])
	var disabled: Array = cfg.get_value("mods", "disabled", [])
	var ids: Array = by_id.keys()
	ids.sort()
	var order: Array = []
	if by_id.has(CORE_ID):
		order.append(CORE_ID)
	for id in saved_order:
		if by_id.has(id) and id not in order:
			order.append(id)
	for id in ids:
		if id not in order:
			order.append(id)
	var out: Array[ModInfo] = []
	for id: String in ModRequirements.ordered(order, by_id):
		var info: ModInfo = by_id[id]
		info.enabled = id == CORE_ID or id not in disabled
		out.append(info)
	return out


func _activate(info: ModInfo) -> void:
	_load_translations(info)
	var script_path := info.dir.path_join(info.entry)
	var script: Script = load(script_path)
	if script == null:
		push_error("[mods] %s: cannot load %s" % [info.id, script_path])
		return
	var instance: Object = script.new()
	if not instance is ModBase:
		push_error("[mods] %s: %s must extend ModBase" % [info.id, script_path])
		return
	var mod: ModBase = instance
	mod.info = info
	mod.api = ModApi.new(info)
	_instances.append(mod)
	loaded.append(info)
	mod._mod_init()


## lang/<locale>.json: {"KEY": "text"}. Loaded into Godot's TranslationServer, so tr("KEY") works.
func _load_translations(info: ModInfo) -> void:
	for locale in info.languages:
		var path := info.dir.path_join("lang").path_join("%s.json" % locale)
		if not FileAccess.file_exists(path):
			push_error("[mods] %s: missing %s" % [info.id, path])
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(data) != TYPE_DICTIONARY:
			push_error("[mods] %s: invalid %s" % [info.id, path])
			continue
		var t := _texts_in(str(locale))
		for key in data:
			t.add_message(key, str(data[key]))


func _texts_in(locale: String) -> Translation:
	if not _texts.has(locale):
		var t := Translation.new()
		t.locale = locale
		_texts[locale] = t
		TranslationServer.add_translation(t)
	return _texts[locale]


## A mod that has no texts in the main language shows those of the first one it lists, instead of bare keys.
func _fill_main_language() -> void:
	var main := _texts_in(MAIN_LANGUAGE)
	for info in loaded:
		if MAIN_LANGUAGE in info.languages or info.languages.is_empty():
			continue
		var path := info.dir.path_join("lang").path_join("%s.json" % info.languages[0])
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if typeof(data) != TYPE_DICTIONARY:
			continue
		for key: String in data:
			if main.get_message(key) == &"":
				main.add_message(key, str(data[key]))


## The languages the player can choose: locale -> its own name for itself.
func languages() -> Dictionary:
	var out: Dictionary = {}
	for locale: String in _texts:
		var named := String((_texts[locale] as Translation).get_message(LANGUAGE_NAME))
		if named != "":
			out[locale] = named
	return out


## The language to show the game in: the chosen one, or with none chosen ("") or gone the system's, or the main one.
func language(chosen: String) -> String:
	var offered := languages()
	for locale in [chosen, OS.get_locale(), OS.get_locale_language()]:
		if offered.has(locale):
			return locale
	return MAIN_LANGUAGE
