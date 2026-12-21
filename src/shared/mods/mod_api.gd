class_name ModApi
extends RefCounted
## What a mod uses to plug into the game. Thin and stable on purpose:
## content goes through Content, behaviour through Hooks.

var mod: ModInfo


func _init(p_mod: ModInfo) -> void:
	mod = p_mod


func stat(d: Dictionary) -> StatDef:
	var def := StatDef.new(d, mod.id)
	_check_fields("stat", def, d, ["default", "min", "max"])
	Content.register_stat(def)
	return def


func rarity(d: Dictionary) -> RarityDef:
	var def := RarityDef.new(d, mod.id)
	_check_fields("rarity", def, d)
	Content.register_rarity(def)
	return def


func item(d: Dictionary) -> ItemDef:
	var def := ItemDef.new(d, mod.id)
	_check_fields("item", def, d)
	Content.register_item(def)
	return def


func enemy(d: Dictionary) -> EnemyDef:
	var def := EnemyDef.new(d, mod.id)
	_check_fields("enemy", def, d)
	if not def.model.is_empty() and not def.model.begins_with("res://"):
		def.model = mod.dir.path_join(def.model)
	Content.register_enemy(def)
	return def


func effect(d: Dictionary) -> EffectDef:
	var def := EffectDef.new(d, mod.id)
	_check_fields("effect", def, d)
	Content.register_effect(def)
	return def


func ability(d: Dictionary) -> AbilityDef:
	var def := AbilityDef.new(d, mod.id)
	_check_fields("ability", def, d)
	Content.register_ability(def)
	return def


func character(d: Dictionary) -> CharacterDef:
	var def := CharacterDef.new(d, mod.id)
	_check_fields("character", def, d)
	Content.register_character(def)
	return def


func projectile(d: Dictionary) -> ProjectileDef:
	var def := ProjectileDef.new(d, mod.id)
	_check_fields("projectile", def, d)
	Content.register_projectile(def)
	return def


## Files are relative to the mod's folder (or res:// paths). A file that doesn't exist is reported.
func sound(d: Dictionary) -> SoundDef:
	var def := SoundDef.new(d, mod.id)
	_check_fields("sound", def, d)
	var paths := PackedStringArray()
	for f in def.files:
		var path := f if f.begins_with("res://") else mod.dir.path_join(f)
		if not ResourceLoader.exists(path):
			Mods.report("%s: sound %s: no file %s" % [mod.id, def.id, path])
			continue
		paths.append(path)
	def.files = paths
	Content.register_sound(def)
	return def


## Subscribes to a game hook. See docs/modding.md for the list of hooks and their context keys.
func on(event: String, handler: Callable, priority: int = 0) -> void:
	Mods.subscriptions.append([mod.id, event])
	Hooks.on(event, handler, priority)


## Unsubscribes a handler given to on().
func off(event: String, handler: Callable) -> void:
	Hooks.off(event, handler)


## Declares a hook of this mod, for other mods to subscribe to; emit it with Hooks.emit(event, ctx).
## Subscribing to a hook nobody declared is reported as a typo.
func declare(event: String, description: String) -> void:
	Hooks.declare(event, description)


func log(text: String) -> void:
	print("[mod %s] %s" % [mod.id, text])


## A field the definition doesn't have would be silently ignored and its default used: report it.
## aliases: dictionary keys that differ from the definition's variable names.
func _check_fields(kind: String, def: Object, d: Dictionary, aliases: Array = []) -> void:
	if str(d.get("id", "")) == "":
		Mods.report("%s: %s without an id" % [mod.id, kind])
	var known: Array = aliases.duplicate()
	for p: Dictionary in def.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.name != "mod_id":
			known.append(p.name)
	for key: Variant in d:
		if str(key) not in known:
			Mods.report("%s: %s %s: unknown field \"%s\"%s" % [mod.id, kind, d.get("id", ""), key, ModCheck.hint(str(key), known)])
