extends Node
## Finds, orders and activates mods.
##
## Every mod lives at res://mods/<id>/ with a mod.json. Built-in mods (the base game, "core")
## ship inside the game; external mods are <id>.pck files in the mods folder, mounted over res://
## (a pack may also replace any game file: the mod lower in the order wins). Only the mods that are
## going to run get mounted, in load order.

const BUILTIN_ROOT := "res://mods"
const ORDER_FILE := "user://mods.cfg"
## Always loaded first: the base game is a mod like any other, but everything depends on it.
const CORE_ID := "core"

## Every discovered mod, in load order.
var discovered: Array[ModInfo] = []
## Activated mods, in load order.
var loaded: Array[ModInfo] = []
var side := ""
var _instances: Array[ModBase] = []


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
	var by_id: Dictionary = {}
	for info in _discover_builtin():
		by_id[info.id] = info
	for info in _discover_packs():
		by_id[info.id] = info
	discovered = _ordered(by_id)
	# Mount every pack before activating any mod: a pack may replace files of a mod above it.
	var running := discovered.filter(func(m: ModInfo) -> bool: return m.enabled and _side_matches(m) and _mount(m))
	for info: ModInfo in running:
		_activate(info)
	print("[mods] side=%s loaded: %s" % [side, ", ".join(loaded.map(func(m: ModInfo) -> String: return m.signature()))])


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


func _side_matches(info: ModInfo) -> bool:
	return info.side == "both" or info.side == side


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
		out.append(info)
	return out


func _mount(info: ModInfo) -> bool:
	if info.pack_path == "" or ProjectSettings.load_resource_pack(info.pack_path, true):
		return true
	push_error("[mods] failed to mount %s" % info.pack_path)
	return false


## core first, then the user's saved order, then the rest alphabetically.
func _ordered(by_id: Dictionary) -> Array[ModInfo]:
	var cfg := ConfigFile.new()
	cfg.load(ORDER_FILE)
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
	for id in order:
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
		var t := Translation.new()
		t.locale = str(locale)
		for key in data:
			t.add_message(key, str(data[key]))
		TranslationServer.add_translation(t)
