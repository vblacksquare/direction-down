class_name ModPatches
extends RefCounted
## Method patches: mod.json "patches" names a script of the game (or of another mod) and a script of the mod whose
## before_X, after_X and around_X run with its method X (docs/modding.md, "Patching methods"). The patched script's
## text is changed in memory before anything uses it: the method moves to another name and one of its old name runs the
## chain (ModPatchRun). That needs the scripts as text (export_presets.cfg, script_export_mode=0). A script nobody
## patches is not touched. Boot applies them, so this may name no class of the game beyond what ModSet does.

const PHASES := {"before": 2, "after": 3, "around": 3}
## How many arguments each kind of patch method is called with, said to the author.
const SIGNATURES := {"before": "(self_, args)", "after": "(self_, args, result)", "around": "(next, self_, args)"}
## Scripts in use before a patch could be applied: what finds, mounts and patches the mods.
const CLOSED := ["res://src/autoload/boot.gd", "res://src/shared/mods/mod_set.gd", "res://src/shared/mods/mod_info.gd",
	"res://src/shared/mods/mod_requirements.gd", "res://src/shared/mods/pck_reader.gd",
	"res://src/shared/mods/mod_packer.gd", "res://src/shared/mods/mod_source.gd",
	"res://src/shared/mods/mod_patches.gd", "res://src/shared/mods/mod_patch_run.gd",
	"res://src/shared/mods/mod_resource_loader.gd", "res://src/shared/mods/mod_files.gd"]
## A name is suggested when it is at least this similar (String.similarity) to the wrong one.
const SUGGEST := 0.5

## What was refused, one line each, starting with the mod's id; Mods reports them.
static var problems: Array[String] = []
## Target path -> {method: [mod ids]}, what is patched now.
static var applied: Dictionary = {}
## Target path -> [its script, the text it had]: held, so that the script stays the patched one.
static var _patched: Dictionary = {}
## Numbers the moved methods, so that a script and one that extends it keep theirs apart.
static var _moved := 0


## Which mods patch `method` of the script at `path`, in load order.
static func of(path: String, method: String) -> PackedStringArray:
	return PackedStringArray((applied.get(path, {}) as Dictionary).get(method, []))


## Applies the patches of the mods that run. Returns the ids of the mods whose patches do not compile.
static func apply(found: ModSet) -> PackedStringArray:
	_revert()
	problems.clear()
	var targets: Dictionary = {}  # target path -> [[info, patch path]], in load order
	for info: ModInfo in found.running:
		for target: Variant in info.patches:
			var patch: Variant = info.patches[target]
			if not target is String or not patch is String:
				_refuse(info, str(target), "\"patches\" is {\"res://script.gd\": \"patch.gd\"}")
				continue
			targets.get_or_add(str(target), []).append([info, info.dir.path_join(str(patch))])
	var broken := PackedStringArray()
	for target: String in targets:
		for id in _apply_to(target, targets[target]):
			if id not in broken:
				broken.append(id)
	return broken


static func _apply_to(target: String, patches: Array) -> PackedStringArray:
	var none := PackedStringArray()
	var all := PackedStringArray()
	for entry: Array in patches:
		all.append((entry[0] as ModInfo).id)
	var why := ""
	if not target.begins_with("res://") or target.get_extension() != "gd":
		why = "a patched script is a res:// path of a .gd file"
	elif target in CLOSED:
		why = "it runs before mods can change anything"
	elif not ResourceLoader.exists(target):
		why = "there is no such script%s" % _hint(target, _scripts("res://src"))
	if why != "":
		for entry: Array in patches:
			_refuse(entry[0], target, why)
		return none
	var script := load(target) as GDScript
	if script == null or not script.can_instantiate():
		for entry: Array in patches:
			_refuse(entry[0], target, "the script itself does not compile")
		return all
	var source := script.source_code
	if source == "":
		for entry: Array in patches:
			_refuse(entry[0], target, "this build holds no script text")
		return none
	var functions := ModSource.functions(source)
	var broken := PackedStringArray()
	var chains: Dictionary = {}  # method -> ModPatchRun.Chain
	var by: Dictionary = {}  # method -> [mod ids]
	var used := PackedStringArray()
	for entry: Array in patches:
		var info: ModInfo = entry[0]
		var path: String = entry[1]
		if not FileAccess.file_exists(path):
			_refuse(info, target, "no patch file %s" % path)
			continue
		var patch := load(path) as GDScript
		if patch == null or not patch.can_instantiate():
			_refuse(info, target, "%s does not compile" % path.get_file())
			broken.append(info.id)
			continue
		var methods := _methods(info, target, script, patch, functions, source)
		if methods.is_empty():
			continue
		used.append(info.id)
		for entry_method: Array in methods:  # [phase, method of the target, method of the patch]
			var chain: ModPatchRun.Chain = chains.get_or_add(entry_method[1], ModPatchRun.Chain.new())
			chain.found[entry_method[0]].append([path, entry_method[2]])
			var ids: Array = by.get_or_add(entry_method[1], [])
			if info.id not in ids:
				ids.append(info.id)
	if chains.is_empty():
		return broken
	var edits: Dictionary = {}
	for method: String in chains:
		var info: Dictionary = functions[method]
		var chain: ModPatchRun.Chain = chains[method]
		chain.owner_script = script
		var args := "[%s]" % ", ".join(info.params)
		if info.varargs != "":
			args += " + " + str(info.varargs)
		_moved += 1
		var moved := "%s__original%d" % [method, _moved]
		var call := "ModPatchRun.%s(%d, %s, %s, %s)" % ["run_waiting" if info.coroutine else "run",
			ModPatchRun.chains.size(), "null" if info["static"] else "self", moved, args]
		if info.coroutine:
			call = "await " + call
		if info.returns != "void" and method != "_init":
			call = "return " + call
		ModPatchRun.chains.append(chain)
		edits[method] = {"info": info, "as": moved, "call": call}
	script.source_code = ModSource.rewrite(source, edits)
	var err := script.reload()
	if err == OK and script.can_instantiate():
		_patched[target] = [script, source]
		applied[target] = by
		print("[mods] patched %s: %s" % [target, ", ".join(by.keys().map(func(method: String) -> String:
			return "%s (%s)" % [method, ", ".join(by[method])]))])
		return broken
	script.source_code = source
	if err == ERR_ALREADY_IN_USE:
		# Only where Boot did not apply them: tools and tests, whose autoloads are there already.
		print("[mods] %s is in use, its patches take effect when the game starts" % target)
		return broken
	script.reload()
	for entry: Array in patches:
		var info: ModInfo = entry[0]
		if info.id in used:
			_refuse(info, target, "the patched script does not compile")
			if info.id not in broken:
				broken.append(info.id)
	return broken


## [[phase, target method, patch method]] of a patch script, or none if something in it cannot be patched in.
static func _methods(info: ModInfo, target: String, script: GDScript, patch: GDScript, functions: Dictionary,
		source: String) -> Array:
	var out: Array = []
	var refused := false
	var written := ModSource.functions(patch.source_code)
	for entry: Dictionary in patch.get_script_method_list():
		var name := str(entry.name)
		var phase := name.get_slice("_", 0)
		if not PHASES.has(phase) or not "_" in name:
			continue
		var method := name.substr(phase.length() + 1)
		var why := ""
		if not functions.has(method):
			why = _missing(method, script, functions, source)
		elif method == "_static_init":
			why = "_static_init runs as the script loads and cannot be patched"
		elif method == "_init" and RegEx.create_from_string("\\bsuper[ \\t]*\\(").search(ModSource.mask(source)):
			why = "_init calls super(), which only _init itself may"
		elif not functions[method].coroutine and written.has(name) and written[name].coroutine:
			why = "%s awaits, but %s does not: its callers would not wait" % [name, method]
		else:
			var count: int = (entry.args as Array).size()
			var wanted: int = PHASES[phase]
			if wanted > count or wanted < count - (entry.default_args as Array).size():
				why = "%s takes %d arguments, it is called with %d: %s%s" % [name, count, wanted, name, SIGNATURES[phase]]
		if why == "":
			out.append([phase, method, name])
		else:
			_refuse(info, target, why)
			refused = true
	if refused:
		return []
	if out.is_empty():
		_refuse(info, target, "the patch has no before_, after_ or around_ method")
	return out


static func _missing(method: String, script: GDScript, functions: Dictionary, source: String) -> String:
	if ModSource.inner_functions(source).has(method):
		return "\"%s\" is in an inner class; inner classes cannot be patched" % method
	var base := script.get_base_script() as GDScript
	while base:
		if ModSource.functions(base.source_code).has(method):
			return "\"%s\" is declared in %s: patch that script" % [method, base.resource_path]
		base = base.get_base_script() as GDScript
	return "it has no method \"%s\"%s" % [method, _hint(method, functions.keys())]


static func _refuse(info: ModInfo, target: String, why: String) -> void:
	problems.append("%s: patch of %s refused: %s" % [info.id, target, why])


## ` (did you mean "x"?)`, as ModCheck.hint, which this must not load.
static func _hint(wrong: String, names: Array) -> String:
	var best := ""
	var best_score := SUGGEST
	for n: Variant in names:
		var score := wrong.similarity(str(n))
		if score >= best_score:
			best = str(n)
			best_score = score
	return " (did you mean \"%s\"?)" % best if best != "" else ""


static func _scripts(folder: String) -> Array:
	var out: Array = []
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "gd":
			out.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		out.append_array(_scripts(folder.path_join(sub)))
	return out


## Gives the patched scripts their own text back.
static func _revert() -> void:
	for target: String in _patched:
		var script: GDScript = _patched[target][0]
		script.source_code = _patched[target][1]
		if script.reload() != OK:
			script.reload(true)
	_patched.clear()
	applied.clear()
	ModPatchRun.clear()
