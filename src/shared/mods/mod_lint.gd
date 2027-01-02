class_name ModLint
## More checks of what the mods registered (ModCheck runs them): handlers that take the wrong number of arguments,
## files that are not there, and the place in a mod's scripts a problem is most likely at.

## Content registry -> {field with a handler: the arguments it is called with}.
const HANDLERS := {
	"abilities": {"can_use": 2, "predict": 4, "use": 3, "tick": 5, "gauge": 1, "play": 1},
	"animations": {"build": 1},
	"attack_shapes": {"outline": 1, "aim": 2, "strike": 3, "hold": 4, "draw": 2},
	"camps": {"placement": 2},
	"commands": {"run": 1},
	"enemies": {"death_view": 2, "behavior": 1},
	"entities": {"tick": 3, "on_hit": 3, "on_death": 3, "use": 3, "hint": 3, "view": 2, "update": 2},
	"hints": {"text": 2, "when": 3, "done": 3},
	"moods": {"steer": 1},
	"map_objects": {"placement": 2, "on_use": 3, "can_use": 3, "hint": 3, "report": 4, "choices": 3, "choose": 4,
		"look": 1, "update": 2, "turn": 2, "words": 2},
	"vfx": {"play": 2},
}
const FILE_TYPES := ["glb", "gltf", "png", "jpg", "jpeg", "webp", "svg", "ogg", "wav", "mp3"]
## Content registry -> the word for one of its definitions.
const KINDS := {"abilities": "ability", "animations": "animation", "attack_shapes": "attack shape", "camps": "camp",
	"commands": "command", "enemies": "enemy", "entities": "entity", "hints": "hint", "map_objects": "map object",
	"moods": "mood", "vfx": "effect look"}


## subscriptions: [mod id, event, handler] of every api.on().
static func run(subscriptions: Array) -> Array[String]:
	var out: Array[String] = []
	for s: Array in subscriptions:
		if s.size() > 2 and (s[2] as Callable).is_valid() and not takes(s[2], 1):
			out.append("%s: api.on(\"%s\"): the handler takes %d arguments, it is called with 1 (the context)"
				% [s[0], s[1], (s[2] as Callable).get_argument_count()])
	for registry: Array in _registries():
		var name: String = registry[0]
		for id: Variant in registry[1]:
			var def: Object = registry[1][id]
			var what := "%s %s" % [KINDS.get(name, name.trim_suffix("s")), id]
			for field: String in HANDLERS.get(name, {}):
				var handler: Variant = def.get(field)
				if handler is Callable and (handler as Callable).is_valid() and not takes(handler, HANDLERS[name][field]):
					out.append("%s: %s: \"%s\" takes %d arguments, it is called with %d" % [def.mod_id, what, field,
						(handler as Callable).get_argument_count(), HANDLERS[name][field]])
			out.append_array(_files(def, what))
	for def: AbilityDef in Content.abilities.values():
		if def.weapon and def.weapon.on_hit.is_valid() and def.weapon.kind != "throwing" and not takes(def.weapon.on_hit, 4):
			out.append("%s: weapon of %s: \"on_hit\" takes %d arguments, it is called with 4" % [def.mod_id, def.id,
				def.weapon.on_hit.get_argument_count()])
	return out


## Whether `handler` can be called with `count` arguments. A method with more parameters is fine if the rest have
## defaults; for a lambda that cannot be told, so it must take exactly as many.
static func takes(handler: Callable, count: int) -> bool:
	var has := handler.get_argument_count()
	if has <= count:
		return has == count
	var object := handler.get_object()
	if object == null or object.get_script() == null:
		return false
	for method: Dictionary in (object.get_script() as Script).get_script_method_list():
		if method.name == handler.get_method():
			return has - (method.default_args as Array).size() <= count
	return false


## ` (main.gd:12)`: where in the mod's scripts the thing a problem names stands, or "". The names are looked for one
## after the other: the definition's id, then the quoted name from there on.
static func locate(problem: String, mod_dir: String) -> String:
	var needles: Array[String] = []
	var id := RegEx.create_from_string("^[a-z0-9_]+: [a-z ]+? ([a-z0-9_]+)[: ]").search(problem)
	if id:
		needles.append(id.get_string(1))
	var quoted := RegEx.create_from_string("\"([^\"]+)\"").search(problem)
	if quoted:
		needles.append(quoted.get_string(1))
	if needles.is_empty():
		return ""
	for path in scripts(mod_dir):
		var lines := FileAccess.get_file_as_string(path).split("\n")
		var at := -1
		var found := 0
		for needle in needles:
			for i in range(maxi(at, 0), lines.size()):
				if "\"%s\"" % needle in lines[i]:
					at = i
					found += 1
					break
		if found == needles.size() or (found > 0 and needles.size() == 1):
			return " (%s:%d)" % [path.trim_prefix(mod_dir + "/"), at + 1]
	return ""


## Every script of a mod's folder.
static func scripts(mod_dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(mod_dir)
	if dir == null:
		return out
	for file in dir.get_files():
		if file.get_extension() in ["gd", "gdc"]:
			out.append(mod_dir.path_join(file))
	for sub in dir.get_directories():
		if sub not in ["tools", "build", ModPacker.STUBS] and not sub.begins_with("."):
			out.append_array(scripts(mod_dir.path_join(sub)))
	return out


## [name, registry] of everything definitions are kept in.
static func _registries() -> Array:
	var out: Array = []
	for property: Dictionary in Content.get_property_list():
		if property.type != TYPE_DICTIONARY or not property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var registry: Dictionary = Content.get(property.name)
		if not registry.is_empty() and registry.values()[0] is Object and "mod_id" in registry.values()[0]:
			out.append([property.name, registry])
	return out


static func _files(def: Object, what: String) -> Array[String]:
	var out: Array[String] = []
	var info := Mods.find(def.mod_id)
	for property: Dictionary in def.get_property_list():
		if not property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var value: Variant = def.get(property.name)
		var named: Array = [value] if value is String else value if value is Array else []
		for path: Variant in named:
			if not path is String or str(path).get_extension().to_lower() not in FILE_TYPES:
				continue
			var full: String = path
			if not full.begins_with("res://") and not full.is_absolute_path():
				full = (info.dir if info else "res://mods".path_join(def.mod_id)).path_join(full)
			if not ModFiles.exists(full):
				out.append("%s: %s: \"%s\" names no file %s" % [def.mod_id, what, property.name, path])
	return out
