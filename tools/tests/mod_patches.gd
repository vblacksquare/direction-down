extends Node
## Mods change definitions with api.patch: applied once every mod has registered, in load order, and exactly once each,
## also after a mod runs again from its folder. Two mods, written here as source folders, patch one item in either order.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_patches.gd

const PA := """extends ModBase


func _mod_init() -> void:
	api.patch("item", "armor_plate", func(def: ItemDef) -> void: def.stats["armor"] += PLUS)
	api.patch("enemy", "*", func(def: EnemyDef) -> void: def.health += 1.0)
	api.item({"id": "pa_ring", "pack": "base", "stats": {"max_health": 10.0}, "name_key": "ITEM_ARMOR_PLATE_NAME"})
"""

const PB := """extends ModBase


func _mod_init() -> void:
	api.patch("item", "armor_plate", func(def: ItemDef) -> void: def.stats["armor"] *= 2.0)
	# Picked by a filter, among them a card of a mod that may load after this one.
	api.patch("item", func(def: ItemDef) -> bool: return def.mod_id == "pa",
		func(def: ItemDef) -> void: def.stats["max_health"] *= 3.0)
	api.patch("ability", "shotgun_blast", func(def: AbilityDef) -> void: def.weapon.damage *= 2.0)
	api.on("content.ready", func(ctx: Dictionary) -> void:
		var armor: float = Content.items["armor_plate"].stats["armor"]
		ModMessages.receive("server", "seen", str(armor), func(_c: Dictionary) -> void: pass)
		Engine.set_meta("pb_seen", Engine.get_meta("pb_seen", []) + [[ctx.side, ctx.reload, armor]]))
"""

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_patches_%d" % OS.get_process_id())
var _base := {}


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Net.args["mods-dir"] = _dir.path_join("packs")
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	DirAccess.make_dir_recursive_absolute(_dir.path_join("packs"))
	_write("pa", PA.replace("PLUS", "10.0"))
	_write("pb", PB)
	_base_values()
	Net.args["mod-dev"] = "%s,%s" % [_dir.path_join("pa"), _dir.path_join("pb")]
	Mods.loaded.clear()
	Mods._instances.clear()
	Content.clear()
	Mods.load_all("server")
	_check("both mods run", Mods.loaded.map(func(m: ModInfo) -> String: return m.id), ["core", "pa", "pb"])
	_check_order(["pa", "pb"], func(armor: float) -> float: return (armor + 10.0) * 2.0)
	_check_order(["pb", "pa"], func(armor: float) -> float: return armor * 2.0 + 10.0)
	_check_rewritten()
	_check_refused()
	_check_nested_restore()
	_remove_dir(_dir)
	print("[test] mod_patches: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _base_values() -> void:
	Mods.load_all("server")
	_base = _values()
	_check("nothing is changed without patches", ContentPatches.changes, [])


func _values() -> Dictionary:
	return {"armor": Content.items["armor_plate"].stats["armor"], "enemy": Content.enemies["spider"].health,
		"weapon": Content.abilities["shotgun_blast"].weapon.damage,
		"ring": Content.items["pa_ring"].stats["max_health"] if Content.items.has("pa_ring") else 0.0}


func _want(armor: Callable) -> Dictionary:
	return {"armor": armor.call(_base.armor), "enemy": _base.enemy + 1.0, "weapon": _base.weapon * 2.0, "ring": 30.0}


## Puts the two mods in this order, as the mods menu would, and applies the patches again. Mounting their packs makes
## them look built in from then on, so the game is loaded once.
func _reorder(order: Array) -> void:
	var by_id := {}
	for info: ModInfo in Mods.loaded:
		by_id[info.id] = info
	Mods.loaded.assign((["core"] + order).map(func(id: String) -> ModInfo: return by_id[id]))
	ContentPatches.undo()
	Engine.set_meta("pb_seen", [])
	Mods.apply_changes(false)


func _check_order(order: Array, armor: Callable) -> void:
	_reorder(order)
	var called := " then ".join(order)
	_check("%s: patches apply in load order, once" % called, _values(), _want(armor))
	_check("%s: content.ready sees it all" % called, Engine.get_meta("pb_seen"), [["server", false, armor.call(_base.armor)]])
	var changed := ModLibrary.changed_definitions("pb").map(func(c: Dictionary) -> Array: return [c.kind, c.id, c.from, c.fields])
	changed.sort()
	_check("%s: the mod's details name what it changed, another mod's card too" % called, changed,
		[["ability", "shotgun_blast", "core", "weapon"], ["item", "armor_plate", "core", "stats"],
		["item", "pa_ring", "pa", "stats"]])
	_check_reload(called, armor)


func _check_reload(called: String, armor: Callable) -> void:
	var item: ItemDef = Content.items["armor_plate"]
	for id: String in ["pa", "pb", "pa", ""]:
		var lines := ModDev.rerun(id)
		_check("%s: reload \"%s\" works" % [called, id], lines[0][0], "MODDEV_RELOADED")
		_check("... and changes nothing twice", _values(), _want(armor))
	_check("the same object is patched", item == Content.items["armor_plate"], true)
	_check("... each mod's change is listed once", ContentPatches.changes.filter(func(c: Array) -> bool:
		return c[1] == "armor_plate").size(), 2)


func _check_rewritten() -> void:
	_reorder(["pa", "pb"])
	var armor := func(a: float) -> float: return (a + 10.0) * 2.0
	_write("pa", PA.replace("PLUS", "20.0"))
	ModDev.rerun("pa")
	_check("a changed mod's patch replaces the old one", _values(), _want(func(a: float) -> float: return (a + 20.0) * 2.0))
	_write("pa", PA.replace("\tapi.patch(\"item\", \"armor_plate\"", "\tvar _unused := func() -> void: api.patch(\"item\", \"armor_plate\"")
		.replace("PLUS", "10.0"))
	ModDev.rerun("pa")
	_check("a patch the mod no longer asks for is gone", _values(), _want(func(a: float) -> float: return a * 2.0))
	_write("pa", PA.replace("PLUS", "10.0"))
	ModDev.rerun("pa")
	_check("... and comes back with it", _values(), _want(armor))
	ContentPatches.undo()
	_check("undone, everything is as registered", [_values().armor, _values().enemy, _values().weapon, _values().ring],
		[_base.armor, _base.enemy, _base.weapon, 10.0])
	ContentPatches.apply(["pa", "pb"])
	_check("... and applied again", _values(), _want(armor))


func _check_refused() -> void:
	var client := _api("looks", "client")
	var server := _api("rules", "server")
	var both := _api("both_mod", "both")
	ContentPatches.undo()
	client.remove("item", "armor_plate")
	server.remove("enemy", "spider")
	both.remove("stat", "armor")
	both.patch("enemie", "armor_plate", func(_def: ItemDef) -> void: pass)
	both.patch("item", "armor_plat", func(_def: ItemDef) -> void: pass)
	both.patch("item", "armor_plate", func(def: ItemDef) -> void: def.id = "other")
	client.remove("sound", "shotgun_shot")
	both.remove("item", "nanobots")
	both.patch("item", "nanobots", func(_def: ItemDef) -> void: pass)
	ContentPatches.apply(["pa", "pb", "looks", "rules", "both_mod"])
	_check_reported("looks: api.remove(\"item\"): only a mod of side \"both\"")
	_check_reported("rules: api.remove(\"enemy\"): only a mod of side \"both\"")
	_check_reported("both_mod: api.remove(\"stat\"): a stat cannot be removed")
	_check_reported("both_mod: api.patch(\"enemie\"): unknown kind \"enemie\" (did you mean \"enemy\"?)")
	_check_reported("both_mod: api.patch(\"item\"): unknown item \"armor_plat\" (did you mean \"armor_plate\"?)")
	_check_reported("both_mod: api.patch(\"item\", \"armor_plate\"): \"id\" cannot be changed")
	_check_reported("both_mod: api.patch(\"item\", \"nanobots\"): the mod both_mod removed it")
	_check("none of the refused happened", [Content.items.has("armor_plate"), Content.enemies.has("spider"),
		Content.stats.has("armor"), Content.items["armor_plate"].id], [true, true, true, "armor_plate"])
	_check("a client mod may take a sound away", Content.sounds.has("shotgun_shot"), false)
	both.patch("item", "armor_plate", func(_def: ItemDef) -> void: pass)
	_check_reported("both_mod: api.patch(\"item\"): too late")


## Lists, dictionaries and the weapon inside an ability come back as they were.
func _check_nested_restore() -> void:
	ContentPatches.undo()
	ContentPatches.clear()
	var api := _api("deep", "both")
	var weapon: WeaponDef = Content.abilities["shotgun_blast"].weapon
	var pellets := weapon.pellets
	var items: Dictionary = Content.characters["archer"].items.duplicate()
	api.patch("ability", "shotgun_blast", func(def: AbilityDef) -> void:
		def.weapon.pellets += 5
		def.weapon = null)
	api.patch("character", "archer", func(def: CharacterDef) -> void: def.items["armor_plate"] = 3)
	api.patch("planet", "ashen_coast", func(def: PlanetDef) -> void: def.bosses.append("golem"))
	var bosses: int = Content.planets["ashen_coast"].bosses.size()
	ContentPatches.apply(["deep"])
	_check("patched", [Content.abilities["shotgun_blast"].weapon, Content.characters["archer"].items.get("armor_plate"),
		Content.planets["ashen_coast"].bosses.size()], [null, 3, bosses + 1])
	ContentPatches.undo()
	_check("restored", [Content.abilities["shotgun_blast"].weapon == weapon, weapon.pellets, Content.characters["archer"].items,
		Content.planets["ashen_coast"].bosses.size()], [true, pellets, items, bosses])


func _api(id: String, side: String) -> ModApi:
	var info := ModInfo.new()
	info.id = id
	info.side = side
	info.dir = "res://mods".path_join(id)
	return ModApi.new(info)


func _write(id: String, script: String) -> void:
	var folder := _dir.path_join(id)
	DirAccess.make_dir_recursive_absolute(folder)
	_text(folder.path_join("mod.json"), JSON.stringify({"id": id, "version": "1.0.0", "api": "1.18", "side": "both"}))
	_text(folder.path_join("main.gd"), script)


func _text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)


func _remove_dir(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_remove_dir(path.path_join(sub))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)


func _check_reported(start: String) -> void:
	_check("reported: " + start, Mods.problems.any(func(p: String) -> bool: return p.begins_with(start)), true)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
