extends Node
## Mounts the mods' packs before any other script of the game is loaded, so that a mod can replace every one of them
## (overrides/, see docs/modding.md), autoloads and classes included, and patch their methods (ModPatches). It has to
## stay the first autoload: Godot creates them in order, and loading a script also loads every class it names.
## Only Boot itself and the few scripts it needs for this cannot be replaced or patched (ModPatches.CLOSED).

const MAIN := "res://src/main.gd"

var _args: Dictionary = {}
## What was found and mounted, until Mods takes it.
var _found: ModSet
## Mods whose patches do not compile.
var _bad_patches := PackedStringArray()


func _init() -> void:
	# Tools and tests (--script) say themselves which mods they want, and when.
	if Engine.is_editor_hint() or "--script" in OS.get_cmdline_args() or "-s" in OS.get_cmdline_args():
		return
	_args = parse_args(OS.get_cmdline_user_args())
	_found = ModSet.find(_args, "server" if _args.has("server") else "client")
	_found.running = _found.running.filter(ModSet.mount)
	ModResourceLoader.start(_found)
	# Before anything uses the scripts they change. With a broken override the game starts again without that mod.
	if _broken_overrides().is_empty():
		_bad_patches = ModPatches.apply(_found)


func _ready() -> void:
	if _found == null:
		return
	var broken := _broken_mods()
	if not broken.is_empty():
		_start_without(broken)


## --key=value or --flag, which reads as "true".
static func parse_args(list: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for a in list:
		if not a.begins_with("--"):
			continue
		var kv := a.substr(2).split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out


## The mods already mounted for `side`, once; null if there are none and Mods has to look for them itself.
func take(side: String) -> ModSet:
	var out := _found if _found and _found.side == side else null
	_found = null
	return out


## The mods that replace or patch scripts, if one of those does not compile. The game would not start at all, so there
## would be no menu to switch the mod off in.
func _broken_mods() -> PackedStringArray:
	var out := _broken_overrides()
	for id in _bad_patches:
		if id not in out:
			out.append(id)
	var changing := PackedStringArray()
	for info in _found.running:
		if not _found.replaced_scripts(info).is_empty() or not info.patches.is_empty():
			changing.append(info.id)
	# Each compiles, but something that uses them does not: any of them may be at fault.
	if out.is_empty() and not changing.is_empty() and not _compiles(MAIN):
		return changing
	return out


func _broken_overrides() -> PackedStringArray:
	var out := PackedStringArray()
	for info in _found.running:
		if _found.replaced_scripts(info).any(func(path: String) -> bool: return not _compiles(path)):
			out.append(info.id)
	return out


func _compiles(path: String) -> bool:
	var script := load(path) as GDScript
	return script != null and script.can_instantiate()


## A server says so and stops: running without a mod it is meant to have would only confuse its players. A client
## starts again without them; the menu of mods then says why they don't run.
func _start_without(broken: PackedStringArray) -> void:
	var ids := ",".join(broken)
	printerr("[mods] scripts replaced%s by %s do not work with this game"
		% ["" if _bad_patches.is_empty() else " or patched", ids])
	if _args.has("server"):
		get_tree().quit(1)
		return
	var a := PackedStringArray()
	if OS.has_feature("editor"):
		a.append_array(["--path", ProjectSettings.globalize_path("res://")])
	if DisplayServer.get_name() == "headless":
		a.append("--headless")
	a.append("--")
	var before := str(_args.get(ModSet.BROKEN_ARG, ""))
	_args[ModSet.BROKEN_ARG] = ids if before == "" else before + "," + ids
	for key: String in _args:
		a.append("--%s=%s" % [key, _args[key]])
	print("[mods] starting again without %s" % ids)
	var pid := OS.create_process(OS.get_executable_path(), a)
	get_tree().quit(0 if pid > 0 else 1)
