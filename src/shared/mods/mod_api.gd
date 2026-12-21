class_name ModApi
extends RefCounted
## What a mod uses to plug into the game. Thin and stable on purpose:
## content goes through Content, behaviour through Hooks.

var mod: ModInfo


func _init(p_mod: ModInfo) -> void:
	mod = p_mod


func stat(d: Dictionary) -> StatDef:
	var def := StatDef.new(d, mod.id)
	Content.register_stat(def)
	return def


func rarity(d: Dictionary) -> RarityDef:
	var def := RarityDef.new(d, mod.id)
	Content.register_rarity(def)
	return def


func item(d: Dictionary) -> ItemDef:
	var def := ItemDef.new(d, mod.id)
	Content.register_item(def)
	return def


func enemy(d: Dictionary) -> EnemyDef:
	var def := EnemyDef.new(d, mod.id)
	if not def.model.is_empty() and not def.model.begins_with("res://"):
		def.model = mod.dir.path_join(def.model)
	Content.register_enemy(def)
	return def


func effect(d: Dictionary) -> EffectDef:
	var def := EffectDef.new(d, mod.id)
	Content.register_effect(def)
	return def


func ability(d: Dictionary) -> AbilityDef:
	var def := AbilityDef.new(d, mod.id)
	Content.register_ability(def)
	return def


func character(d: Dictionary) -> CharacterDef:
	var def := CharacterDef.new(d, mod.id)
	Content.register_character(def)
	return def


## Subscribes to a game hook. See docs/modding.md for the list of hooks and their context keys.
func on(event: String, handler: Callable, priority: int = 0) -> void:
	Hooks.on(event, handler, priority)


func log(text: String) -> void:
	print("[mod %s] %s" % [mod.id, text])
