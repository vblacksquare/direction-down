extends Node
## Finds, orders and activates mods.
##
## Every mod lives at res://mods/<id>/ with a mod.json. Built-in mods (the base game, "core")
## ship inside the game; external mods are <id>.pck files in the mods folder, mounted over res://
## (a pack may also replace any game file: the mod lower in the order wins). Only the mods that are
## activated get mounted, in load order: by Boot, before the game's own scripts are loaded, so a pack can replace those
## too. ModSet finds and orders them.
##
## --mod-set=id,id overrides which "both" mods run, to match a server without touching the settings.

const CORE_ID := ModSet.CORE_ID
## The language the base game is written in; a text another language lacks is shown in it (project.godot,
## locale/fallback).
const MAIN_LANGUAGE := "ru"
## The game's other language: what a system speaking neither a language on offer nor one of RUSSIAN_FOR gets.
const OTHER_LANGUAGE := "en"
## Systems in these languages get the game in Russian.
const RUSSIAN_FOR: Array[String] = ["ru", "uk", "be"]
## A language is offered to the player when somebody names it with this text.
const LANGUAGE_NAME := "LANGUAGE_NAME"
## Frames after the mods have started before the start counts as finished: the menu or the world stands by then.
const SETTLED_FRAMES := 30

## Every discovered mod, in load order.
var discovered: Array[ModInfo] = []
## Activated mods, in load order.
var loaded: Array[ModInfo] = []
## Those that are to be activated, known before the first of them runs (has).
var running: Array[ModInfo] = []
## .pck file table of each external mod, by id.
var packs: Dictionary = {}
## Problems found in the loaded mods, one line each, starting with the mod's id (see ModCheck).
var problems: Array[String] = []
## [mod id, event] of every api.on(), checked once all mods are loaded.
var subscriptions: Array = []
var side := ""
## The mod that is being started, whose script is not yet in `loaded` (ModErrors).
var loading: ModInfo
var _settling := 0
## What a note of ModStart says beside the mod: its kind and the mods that run.
var _note_kind := ""
var _instances: Array[ModBase] = []
## locale -> Translation, with the texts of every mod: the one lower in the order wins.
var _texts: Dictionary = {}


## Folder with external .pck mods.
func external_dir() -> String:
	return ModSet.external_dir(Net.args)


## p_side: "server" or "client".
func load_all(p_side: String) -> void:
	side = p_side
	ModErrors.install()
	ModProfiler.clear()
	discovered.clear()
	packs.clear()
	problems.clear()
	subscriptions.clear()
	ContentPatches.undo()
	ContentPatches.clear()
	ModTimers.clear()
	ModSynced.clear()
	UiStyle.reset()
	for t: Translation in _texts.values():
		TranslationServer.remove_translation(t)
	_texts.clear()
	var found: ModSet = Boot.take(side)
	var booted := found != null
	if not ModStart.stopped.is_empty():
		Net.args[ModStart.SKIP_ARG] = "true"  # its own server goes without them too
	if found == null:
		# Mount every pack before activating any mod: a pack may replace files of a mod above it.
		found = ModSet.find(Net.args, side)
		found.running = found.running.filter(ModSet.mount)
		ModResourceLoader.start(found)
		ModPatches.apply(found)
	discovered = found.discovered
	packs = found.packs
	for info: ModInfo in found.wanted:
		if not info.refused.is_empty():
			report("%s: not started: %s" % [info.id, ModRequirements.describe(info.refused)])
		elif info.api == "":
			report("%s: mod.json names no \"api\" version (this game has %s)" % [info.id, ModApi.VERSION])
	running = found.running
	for text: String in found.bad + ModPatches.problems:
		report(text)
	if booted:
		_watch_start()
	var failed: Array = []
	for info: ModInfo in found.running.duplicate():
		var missing: Array = info.requires.keys().filter(func(id: String) -> bool: return id in failed)
		if not missing.is_empty():
			report("%s: not started: it needs %s, which did not start" % [info.id, ", ".join(missing)])
		elif _activate(info):
			continue
		failed.append(info.id)
		info.refused = ["MODS_FAILED"]
		running.erase(info)
	ModPatchRun.bind_all()
	_fill_main_language()
	ModSettings.start(Net.args, Modpack.config_path() if p_side == "server" else "")
	ModDev.start()
	apply_changes(false)
	for info: ModInfo in loaded:
		for key: Variant in info.unknown:
			report("%s: mod.json: unknown field \"%s\"%s" % [info.id, key, ModCheck.hint(str(key), ModInfo.KEYS)])
	check()
	_settling = SETTLED_FRAMES
	ModProfiler.want("flag", Net.args.has("mod-cost"))
	print("[mods] side=%s loaded: %s" % [side, ", ".join(loaded.map(func(m: ModInfo) -> String: return m.signature()))])
	if not problems.is_empty():
		print("[mods] %d problem(s) in mods, see the warnings" % problems.size())


## From here to a few frames into the game a note on disk says which mod runs, so that the next start can tell what
## hung or crashed this one. Only when there is a mod to blame.
func _watch_start() -> void:
	if running.all(func(m: ModInfo) -> bool: return m.id == CORE_ID) or Net.args.has("bot") or Net.args.has("autoplay"):
		return
	_note_kind = "client" if side == "client" else ("local" if Net.args.has("local") else "server")
	Hooks.watch = _note


func _note(mod_id: String, during: String) -> void:
	ModStart.note(_note_kind, "" if mod_id == CORE_ID else mod_id, during,
		running.map(func(m: ModInfo) -> String: return m.id).filter(func(id: String) -> bool: return id != CORE_ID))


func _process(_delta: float) -> void:
	if _settling > 0:
		_settling -= 1
		if _settling == 0:
			Hooks.watch = Callable()
			ModStart.done()


## A game that is quit on purpose did not hang.
func _exit_tree() -> void:
	ModStart.done()


## Every mod has registered: their patches and removals are applied, and "content.ready" says the content is whole.
func apply_changes(reload: bool) -> void:
	ContentPatches.apply(loaded.map(func(m: ModInfo) -> String: return m.id))
	Hooks.emit("content.ready", {"side": side, "reload": reload})


## Checks everything the loaded mods registered (ModCheck); returns `problems`.
func check() -> Array[String]:
	for text in ModCheck.run(subscriptions):
		report(text)
	return problems


## Records a problem of a mod and warns about it, once.
func report(text: String) -> void:
	var info := find(text.get_slice(":", 0))
	if info and " error at " not in text:
		text += ModLint.locate(text, info.dir)
	if text in problems:
		return
	problems.append(text)
	push_warning("[mods] " + text)


## A pack put into the mods folder while the game runs: listed at once, started with the next game.
func add_installed(info: ModInfo, pack: PckReader) -> void:
	for i in discovered.size():
		if discovered[i].id == info.id:
			info.enabled = discovered[i].enabled
			discovered[i] = info
			packs[info.id] = pack
			return
	discovered.append(info)
	packs[info.id] = pack
	sort_requirements()


## The problems of one mod, without the id each line starts with.
func problems_of(id: String) -> Array:
	return problems.filter(func(p: String) -> bool: return p.begins_with(id + ":")).map(
		func(p: String) -> String: return p.substr(id.length() + 1).strip_edges())


## Definitions that two or more mods replaced, patched or removed, none of them their owner: the one lower in the
## load order has the last word. [[kind, id, [mod ids]], ...].
func definition_conflicts() -> Array:
	var owners: Dictionary = {}
	var changers: Dictionary = {}
	var seen: Array = Content.replaced.duplicate()
	seen.append_array(ContentPatches.changes.map(func(c: Array) -> Array: return [c[0], c[1], c[2], c[3]]))
	for change: Array in seen:
		var key := [change[0], change[1]]
		var owner: String = owners.get_or_add(key, change[2])
		var list: Array = changers.get_or_add(key, [])
		if change[3] != owner and change[3] not in list:
			list.append(change[3])
	var out: Array = []
	for key: Array in changers:
		if changers[key].size() > 1:
			out.append([key[0], key[1], changers[key]])
	return out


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
	return ModSet.refusals(discovered.filter(func(m: ModInfo) -> bool: return m.enabled), _by_id(), Net.args)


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
	return ModSet.config_path(Net.args)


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


## Whether the mod `id` runs in this process, in a version of `wanted` (ModRequirements.satisfies). Also true of one
## lower in the load order that has not been activated yet.
func has(id: String, wanted: String = "") -> bool:
	return (running + loaded).any(func(m: ModInfo) -> bool:
		return m.id == id and ModRequirements.satisfies(m.version, wanted))


## Mods that must match between server and client.
func network_signature() -> Array:
	var out: Array = []
	for m in loaded:
		if m.side == "both":
			out.append(m.signature())
	out.sort()
	return out


## Runs the mod's entry script; false if there is none that can run, and then the game goes on without the mod.
func _activate(info: ModInfo) -> bool:
	_load_translations(info)
	var script_path := info.dir.path_join(info.entry)
	if not ResourceLoader.exists(script_path):
		report("%s: not started: it has no %s (\"entry\" of mod.json)" % [info.id, info.entry])
		return false
	loading = info
	if Hooks.watch.is_valid():
		Hooks.watch.call(info.id, "start")
	var script := load(script_path) as GDScript
	var broken := script == null or not script.can_instantiate()
	var instance: Object = null if broken else script.new()
	var mod := instance as ModBase
	if mod:
		mod.info = info
		mod.api = ModApi.new(info)
		_instances.append(mod)
		loaded.append(info)
		mod._mod_init()
	else:
		report("%s: not started: %s %s" % [info.id, info.entry,
			"does not compile (the error says where)" if broken else "must extend ModBase"])
	loading = null
	if Hooks.watch.is_valid():
		Hooks.watch.call("", "")
	return mod != null


## ModDev: `instance` now stands for the mod `id` and runs; the one before is returned, to be kept.
func replace_instance(id: String, instance: ModBase, info: ModInfo) -> ModBase:
	var old: ModBase
	for i in _instances.size():
		if _instances[i].info.id == id:
			old = _instances[i]
			instance.info = info
			instance.api = ModApi.new(info)
			_instances[i] = instance
			instance._mod_init()
			break
	return old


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


## The language to show the game in: the chosen one, or with none chosen ("") or gone the system's (`system`, a
## locale). A system whose language nobody brings gets Russian if it speaks RUSSIAN_FOR, English otherwise.
func language(chosen: String, system: String = OS.get_locale()) -> String:
	var offered := languages()
	var spoken := system.get_slice("_", 0)
	for locale: String in [chosen, system, spoken]:
		if offered.has(locale):
			return locale
	var usual := MAIN_LANGUAGE if spoken in RUSSIAN_FOR else OTHER_LANGUAGE
	return usual if offered.has(usual) else MAIN_LANGUAGE


## What the player asked for: the launch switch --lang=xx, else the setting ("" for the system's).
func chosen_language() -> String:
	return Net.arg("lang", Settings.values.language)


## Shows the game in the language asked for; whatever is on screen rewrites itself (Relang).
func apply_language() -> void:
	TranslationServer.set_locale(language(chosen_language()))
