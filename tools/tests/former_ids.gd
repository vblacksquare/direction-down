extends Node
## What the heroes' content was called before API 1.26 (FormerIds): nothing of the game is called so any more, everything
## the table points to is there, and a mod that still gives a former id is understood. Old profiles and saved runs are in
## profile.gd and run_save.gd. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/former_ids.gd

const KINDS := ["items", "kits", "skins", "achievements", "sounds", "vfx", "animations", "ground_marks", "characters"]

var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("en")
	Mods.load_all("both")
	_check_table()
	_check_texts()
	_check_given()
	Mods.load_all("both")
	_check_patches()
	print("[test] former_ids: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_table() -> void:
	var there := {}
	for kind: String in KINDS:
		there.merge(Content.get(kind))
	for def: AchievementDef in Content.achievements.values():
		there[def.fact] = true
	there.merge((Content.characters.ruda as CharacterDef).surfaces)
	var names := FormerIds.CONTENT.merged(FormerIds.HEROES)
	_check("what the table points to is there", names.values().filter(func(id: String) -> bool: return not there.has(id)), [])
	_check("nothing is called as it was", names.keys().filter(func(id: String) -> bool: return there.has(id)), [])
	var left := there.keys().filter(func(id: String) -> bool:
		return Array(id.replace(":", "_").split("_")).any(func(part: String) -> bool: return FormerIds.HEROES.has(part)))
	_check("nor is anything the table forgot", left, [])


func _check_texts() -> void:
	var without: Array = []
	for id: String in FormerIds.CONTENT.values():
		for def: Variant in [Content.items.get(id), Content.kits.get(id), Content.skins.get(id), Content.achievements.get(id)]:
			if def != null and tr(def.name_key) == def.name_key:
				without.append(def.name_key)
	_check("all of it has its texts", without, [])


func _check_given() -> void:
	var fire: ItemDef = Content.items.ruda_fire
	Content.register_item(ItemDef.new({"id": "mage_fire", "stats": {"armor": 1.0}}))
	_check("an item given under a former id replaces today's", [Content.items.has("mage_fire"), Content.items.ruda_fire == fire],
		[false, false])
	_check("the items of a kit and of a character", [KitDef.new({"items": {"walker_guns": 1, "armor_plate": 2}}).items,
		CharacterDef.new({"items": {"mage_sea": 1}}).items], [{"hex_guns": 1, "armor_plate": 2}, {"ruda_sea": 1}])
	var def := AchievementDef.new({"id": "t", "fact": "core:walker_rail_line", "rewards": [["skin", "mage_shroud"], ["kit", "t"]]})
	_check("what an achievement counts and gives", [def.fact, def.rewards],
		["core:hex_rail_line", [["skin", "ruda_shroud"], ["kit", "t"]]])
	var ability := AbilityDef.new({"id": "t", "sound": "walker_shot", "animation": "mage_cast"})
	_check("what an ability plays", [ability.sound, ability.animation], ["hex_shot", "ruda_cast"])
	_check("both names in one dictionary: today's counts, or both do", [FormerIds.keys({"ruda_sea": 1, "mage_sea": 5}),
		FormerIds.keys({"mage_sea": 5, "ruda_sea": 1}),
		FormerIds.keys({"mage_sea": 5, "ruda_sea": 1}, func(a: int, b: int) -> int: return a + b)],
		[{"ruda_sea": 1}, {"ruda_sea": 1}, {"ruda_sea": 6}])
	_check("a mod's own id is left alone", [FormerIds.today("mage_hat"), FormerIds.today("mymod:mage_fire")],
		["mage_hat", "mymod:mage_fire"])


func _check_patches() -> void:
	ContentPatches.undo()
	ContentPatches.clear()
	var info := ModInfo.new()
	info.id = "t_mod"
	info.side = "both"
	ContentPatches.queue(info, "patch", "item", "walker_rail", func(def: ItemDef) -> void: def.stats["armor"] = 7.0)
	ContentPatches.queue(info, "remove", "kit", "mage_thirst")
	ContentPatches.apply(["t_mod"])
	_check("a patch and a removal", [Content.items.hex_rail.stats.get("armor"), Content.kits.has("ruda_thirst")], [7.0, false])


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("[test] FAILED %s: got %s, want %s" % [what, got, want])
