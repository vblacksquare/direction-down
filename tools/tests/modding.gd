extends Node
## Mod checks: the base game and the example mod load without problems; a mod's typos are reported
## with its id and the closest name; a mod's own hook is not a typo; api.off removes a handler.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/modding.gd

var _frames := 0
var _failed := 0
var _calls := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check("the base game has no problems", Mods.problems, [])
	_check_example()
	_check_typos()
	_check_hooks()
	_check_keys()
	print("[test] modding: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The example mod from tools/tests/mods/, loaded the way the game loads a mod.
func _check_example() -> void:
	var info := ModInfo.from_file("res://tools/tests/mods/example_shock/mod.json")
	info.dir = "res://tools/tests/mods/example_shock"
	_activate(info)
	_check("the example mod has no problems", Mods.check(), [])


func _check_typos() -> void:
	var api := _activate(_info("test_mod"))
	api.item({"id": "test_item", "rarty": "green", "stats": {"armour": 5.0}, "ability": "test_nothing"})
	api.effect({"id": "test_effect", "damage_per_second": 2.0, "damage_type": "magic"})
	api.stat({"id": "test_stat", "default": 1.0, "max": 5.0})
	api.on("damage.afer", _count)
	var problems := Mods.check()
	for line in [
		"test_mod: item test_item: unknown field \"rarty\" (did you mean \"rarity\"?)",
		"test_mod: item test_item: unknown stat \"armour\" (did you mean \"armor\"?)",
		"test_mod: item test_item: unknown ability \"test_nothing\"",
		"test_mod: effect test_effect: unknown damage type \"magic\" (did you mean \"magical\"?)",
		"test_mod: api.on(\"damage.afer\"): no such hook (did you mean \"damage.after\"?)",
		"test_mod: item test_item is in no pack, so nobody will ever get it",
		"test_mod: item test_item has no text ITEM_TEST_ITEM_NAME",
		"test_mod: effect test_effect has no text EFFECT_TEST_EFFECT_NAME",
	]:
		_check("reported: " + line, line in problems, true)
	_check("a stat's default, min and max are known fields", problems.any(func(p: String) -> bool: return "test_stat" in p), false)
	_check("nothing else is reported", problems.size(), 8)
	_check("each problem is reported once", Mods.check().size(), 8)

	# Replacing base content is allowed: the log notes it, it is not a problem.
	api.item({"id": "leg_servos", "pack": "base", "rarity": "green"})
	_check("a mod replaces an item by its id", (Content.items["leg_servos"] as ItemDef).mod_id, "test_mod")
	_check("... and that is not a problem", Mods.check().size(), 8)


func _check_hooks() -> void:
	var api := _activate(_info("other_mod"))
	api.declare("other_mod.charged", "`world, player`")
	api.on("other_mod.charged", _count)
	_check("a mod's own declared hook is not a typo", Mods.check().any(func(p: String) -> bool: return "other_mod" in p), false)
	Hooks.emit("other_mod.charged", {})
	api.off("other_mod.charged", _count)
	Hooks.emit("other_mod.charged", {})
	_check("api.off removes the handler", _calls, 1)


## A hero of a mod whose own ability sits on the key of the dash every hero has.
func _check_keys() -> void:
	var api := _activate(_info("key_mod"))
	api.ability({"id": "key_shout", "bind": "Q"})
	api.item({"id": "key_horn", "ability": "key_shout", "chest_allowed": false, "enemy_allowed": false})
	api.character({"id": "key_hero", "items": {"key_horn": 1}})
	var told := Mods.check().filter(func(p: String) -> bool: return "two abilities on the key" in p)
	_check("two starting abilities on one key are told of", told,
		["key_mod: character key_hero starts with two abilities on the key Q: dash and key_shout (the game's own: Q dash)"])


# --- Helpers -------------------------------------------------------------------

func _info(id: String) -> ModInfo:
	var info := ModInfo.new()
	info.id = id
	info.dir = "res://mods".path_join(id)
	return info


## Runs a mod's entry script like Mods does, or just gives a test mod its api.
func _activate(info: ModInfo) -> ModApi:
	var api := ModApi.new(info)
	var path := info.dir.path_join(info.entry)
	if FileAccess.file_exists(path):
		Mods._load_translations(info)
		var mod: ModBase = load(path).new()
		mod.info = info
		mod.api = api
		mod._mod_init()
	return api


func _count(_ctx: Dictionary) -> void:
	_calls += 1


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
