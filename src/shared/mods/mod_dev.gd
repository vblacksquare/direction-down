class_name ModDev
## For whoever makes mods: a mod run again from its folder while the game runs, and the report of errors and hook time
## by mod. Behind the console commands `reload` and `mods`, which answer for this computer and, in a match, for the
## server too (its host only, or anybody on a --cheats server).
##
## What a mod registered is registered again over what was there; its hooks are subscribed anew. What it no longer
## registers stays as it was, and what the game reads once stays too: the report says so.

const CHANNEL := "_dev"

## Instances of the runs before: definitions they alone registered still call them.
static var _retired: Array = []
static var _console: Node


static func start() -> void:
	ModMessages.receive("server", CHANNEL, "run", _from_client)
	ModMessages.receive("client", CHANNEL, "lines", _from_server)


## The console's `modcost`: starts measuring what the mods cost, says what they took since, or with "off" stops.
static func cost(what: String) -> Array:
	if what == "off":
		ModProfiler.want("console", false)
		return [["MODCOST_OFF"]]
	if not ModProfiler.on or what == "on":
		ModProfiler.want("console", false)
		ModProfiler.want("console", true)
		return [["MODCOST_STARTED"]]
	ModProfiler.want("console", true)
	var lines := ModProfiler.lines()
	return lines if not lines.is_empty() else [["MODCOST_NOTHING"]]


## The command `what` ("reload", "mods" or "modcost") with its argument, typed into `console`: the lines of this computer. The
## server's come later.
static func command(console: Node, what: String, id: String) -> Array:
	var lines := _answer(what, id)
	if ModMessages.client_connected():
		_console = console
		Net.send_to_mod(1, CHANNEL, "run", [what, id])
	return lines


static func _answer(what: String, argument: String) -> Array:
	match what:
		"reload":
			return rerun(argument)
		"modcost":
			return cost(argument)
	return report()


## The console's `reload`: runs the mod `id` again, or with "" every mod run from a source folder. Lines are [text key, values...].
static func rerun(id: String = "") -> Array:
	# The checks look at the functions a mod gave, not at the timers round them.
	ModProfiler.untime_all()
	var lines := _rerun(id)
	if ModProfiler.on:
		ModProfiler.time_all()
	return lines


static func _rerun(id: String) -> Array:
	if id == "":
		var from_folders := Mods.loaded.filter(func(m: ModInfo) -> bool: return m.source != "")
		if from_folders.is_empty():
			return [["MODDEV_NONE"]]
		var all: Array = []
		for info: ModInfo in from_folders:
			all.append_array(_rerun(info.id))
		return all
	var found := Mods.loaded.filter(func(m: ModInfo) -> bool: return m.id == id)
	if found.is_empty():
		return [["MODDEV_UNKNOWN", id + ModCheck.hint(id, Mods.loaded.map(func(m: ModInfo) -> String: return m.id))]]
	var info: ModInfo = found[0]
	var source := source_of(info)
	if source == "":
		return [["MODDEV_NO_SOURCE", id]]
	var text := FileAccess.get_file_as_string(source.path_join("mod.json"))
	var fresh := ModInfo.from_json(text, "res://mods".path_join(id).path_join("mod.json"))
	if fresh == null or fresh.id != id:
		return [["MODDEV_BAD_JSON", id]]
	var files := ModPacker.files(source)
	for rel in files:
		if rel.get_extension() == "gd" and not _compiles(source.path_join(rel)):
			return [["MODDEV_BROKEN", id, rel]]
	var lines: Array = []
	for field: String in ["side", "requires", "load_after", "optional", "conflicts"]:
		if str(fresh.get(field)) != str(info.get(field)):
			lines.append(["MODDEV_RESTART_FIELD", id, field])
	if info.source != "":
		var pack := ModPacker.pack(info.source)
		if pack == "" or not ProjectSettings.load_resource_pack(pack, true):
			return [["MODDEV_BAD_PACK", id]]
		Mods.packs[id] = PckReader.open(pack)
		ModResourceLoader.add_pack(Mods.packs[id])
	# Read anew with what it preloads; scripts already compiled are otherwise kept.
	var script := ResourceLoader.load(info.dir.path_join(fresh.entry), "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as GDScript
	var instance: Object = script.new() if script and script.can_instantiate() else null
	if not instance is ModBase:
		return [["MODDEV_BROKEN", id, fresh.entry]]
	ModFiles.forget(info.dir)
	if not info.patches.is_empty() or not fresh.patches.is_empty():
		lines.append(["MODDEV_PATCHES", id])
	for field: String in ["name", "version", "author", "entry", "languages", "api", "unknown", "save_from"]:
		info.set(field, fresh.get(field))
	Mods._load_translations(info)
	# The patches of every mod come off, so that none is applied twice and none is lost with what is registered anew.
	ContentPatches.undo()
	ContentPatches.drop(id)
	var before := _registered(id)
	Hooks.drop(id)
	ModTimers.forget(id)
	ModSynced.disconnect_mod(id)
	Mods.subscriptions = Mods.subscriptions.filter(func(s: Array) -> bool: return s[0] != id)
	Mods.problems.assign(Mods.problems.filter(func(p: String) -> bool: return not p.begins_with(id + ":")))
	ModSettings.forget(id)
	if ModErrors.instance:
		ModErrors.instance.forget(id)
	# A mod that runs again holds nothing from before.
	InputCapture.clear()
	if is_instance_valid(ModMessages.world):
		ModMessages.world.pause_holds.release_all()
		ModMessages.world.scenes.clear()
	_retired.append(Mods.replace_instance(id, instance, info))
	var after := _registered(id)
	var stale := before.keys().filter(func(key: String) -> bool: return after.get(key) == before[key])
	if not stale.is_empty():
		lines.append(["MODDEV_STAYS", id, ", ".join(stale.slice(0, 6))])
	if files.has("overrides") or Array(files).any(func(rel: String) -> bool: return rel.begins_with("overrides/")):
		lines.append(["MODDEV_OVERRIDES", id])
	if Array(files).any(func(rel: String) -> bool: return rel.get_file() in ["pieces.json", "scatter.json",
			"textures.json", "vista.json"]):
		lines.append(["MODDEV_LEVELS", id])
	Mods.apply_changes(true)
	# The game reads these two once a match; a new effect could not be applied, a changed look would be drawn as before.
	Effects.build_table()
	LookView.forget()
	if Mods.side == "client":
		InputSetup.apply_mods()
	Mods.check()
	var world := ModMessages.world
	if is_instance_valid(world):
		for player: Player in world.players.values():
			# Motor state the mod has only now begun to keep.
			player.motor.merge(PlayerMotor.new_state())
			player.recompute_stats()
	Hooks.emit("mods.reloaded", {"id": id, "world": world})
	lines.push_front(["MODDEV_RELOADED", id, info.version])
	for problem: String in Mods.problems:
		if problem.begins_with(id + ":"):
			lines.append(["MODDEV_PROBLEM", problem])
	return lines  # gdlint: ignore=max-returns


## The folder `reload` reads the mod from: its --mod-dev one, or a built-in mod's own when the game runs from source.
static func source_of(info: ModInfo) -> String:
	if info.source != "":
		return info.source
	return info.dir if info.builtin and OS.has_feature("editor") else ""


## Errors, problems and the time in hooks, mod by mod, as this process has them.
static func report() -> Array:
	var lines: Array = []
	var costs := Hooks.costs()
	for info: ModInfo in Mods.loaded:
		var cost: Dictionary = costs.get(info.id, {"usec": 0, "calls": 0, "events": {}})
		var errors: Dictionary = ModErrors.instance.by_mod.get(info.id, {"count": 0, "places": {}}) \
			if ModErrors.instance else {"count": 0, "places": {}}
		lines.append(["MODDEV_MOD", info.id, info.version, errors.count, cost.calls])
		for place: String in errors.places.keys().slice(0, 5):
			lines.append(["MODDEV_ERROR", place, errors.places[place]])
		for problem: String in Mods.problems:
			if problem.begins_with(info.id + ":") and " error at " not in problem:
				lines.append(["MODDEV_PROBLEM", problem])
	# The ones that did not start are not in `loaded`.
	for info: ModInfo in Mods.discovered:
		if not info.refused.is_empty():
			for problem: String in Mods.problems:
				if problem.begins_with(info.id + ":"):
					lines.append(["MODDEV_PROBLEM", problem])
	for clash: Array in Mods.definition_conflicts():
		lines.append(["MODDEV_BOTH_CHANGE", ", ".join(PackedStringArray(clash[2])), clash[0], clash[1]])
	return lines


## "kind id" -> the definition the mod registered under it.
static func _registered(mod_id: String) -> Dictionary:
	var out: Dictionary = {}
	for registry: Array in ModLint._registries():
		for id: Variant in registry[1]:
			var def: Object = registry[1][id]
			if def.mod_id == mod_id:
				out["%s %s" % [ModLint.KINDS.get(registry[0], str(registry[0]).trim_suffix("s")), id]] = def
	return out


static func _compiles(path: String) -> bool:
	var script := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as GDScript
	return script != null and script.can_instantiate()


static func _from_client(ctx: Dictionary) -> void:
	var data: Variant = ctx.data
	if not data is Array or data.size() != 2 or not data[0] is String or not data[1] is String:
		return
	var peer: int = ctx.player.id
	var world: World = ctx.world
	var host: bool = world != null and world.lobby != null and bool(world.lobby.members.get(peer, {}).get("host", false))
	if not host and not Net.has_arg("cheats"):
		Net.send_to_mod(peer, CHANNEL, "lines", [["MODDEV_NOT_HOST"]])
		return
	var lines := _answer(data[0], data[1])
	Net.send_to_mod(peer, CHANNEL, "lines", lines.slice(0, 60))


static func _from_server(ctx: Dictionary) -> void:
	if not ctx.data is Array or not is_instance_valid(_console):
		return
	var text := PackedStringArray()
	for line: Variant in ctx.data:
		text.append(Commands.text_of(line))
	_console.answered.emit("%s\n%s" % [TranslationServer.translate("MODDEV_SERVER"), "\n".join(text)], false)
