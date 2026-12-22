extends Node
## What mods need to run: the mod API's version and other mods. Real packs, written here, are loaded the way the
## game does: refused with a reason or started, each after those it requires. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_requirements.gd

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_requirements_%d" % OS.get_process_id())


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Net.args["mods-dir"] = _dir
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	DirAccess.make_dir_recursive_absolute(_dir)
	_check_versions()
	_check_packs()
	_check_order()
	_check_menu()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] mod_requirements: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_versions() -> void:
	_check("versions compare by number", [ModRequirements.compare("1.10.0", "1.9.9"), ModRequirements.compare("v2.0", "2"),
		ModRequirements.compare("1.0.0-beta", "1.0.1"), ModRequirements.compare("", "0.0.1")], [1, 0, -1, -1])
	var ours := ModRequirements.numbers(ModApi.VERSION)
	var reasons := ["%d.%d" % [ours[0], ours[1]], "%d.%d" % [ours[0], ours[1] + 1], "%d.0" % (ours[0] - 1),
		"%d.0" % (ours[0] + 1), ""].map(func(v: String) -> String:
			var reason := ModRequirements.api_problem(_info("x", {"api": v}))
			return reason[0] if not reason.is_empty() else "")
	_check("only the same major and no newer minor will do", reasons,
		["", "MODS_API_NEW", "MODS_API_OLD", "MODS_API_NEW", ""])


func _check_packs() -> void:
	# "a_user" sorts before what it requires.
	_pack("a_user", {"requires": {"z_lib": "1.2"}})
	_pack("z_lib", {"version": "1.2.3"})
	_pack("future", {"api": "99.0"})
	_pack("on_future", {"requires": {"future": "1.0"}})
	_pack("lonely", {"requires": {"nowhere": "1.0"}})
	_pack("picky", {"requires": {"z_lib": "2.0"}})
	_pack("silent", {"api": ""})
	Mods.load_all("server")
	var ids := Mods.loaded.map(func(m: ModInfo) -> String: return m.id)
	_check("those whose needs are met start, the library first", ids, ["core", "z_lib", "a_user", "silent"])
	_check("the rest are not even mounted", FileAccess.file_exists("res://mods/future/mod.json"), false)
	for line in [
		"future: not started: written for mod API 99.0, this game has %s: the game needs an update" % ModApi.VERSION,
		"on_future: not started: needs the mod future, which does not run",
		"lonely: not started: needs the mod nowhere (1.0 or newer), which is not installed",
		"picky: not started: needs the mod z_lib 2.0 or newer, 1.2.3 is installed",
		"silent: mod.json names no \"api\" version (this game has %s)" % ModApi.VERSION,
	]:
		_check("reported: " + line, line in Mods.problems, true)
	_check("nothing else is", Mods.problems.size(), 5)
	_check("a client can't get a mod its game refuses", Modpack.plan(["future@1.0.0"], []).missing, ["future@1.0.0"])


func _check_order() -> void:
	var by_id := {"a": _info("a", {"load_after": ["b", "absent"]}), "b": _info("b", {}), "c": _info("c", {"requires": {"d": "1"}}),
		"d": _info("d", {"requires": {"c": "1"}})}
	_check("load_after moves a mod down", ModRequirements.ordered(["a", "b"], by_id), ["b", "a"])
	_check("the user's order stays otherwise", ModRequirements.ordered(["b", "a"], by_id), ["b", "a"])
	_check("two that need each other both stay", ModRequirements.ordered(["c", "d"], by_id).size(), 2)
	_check("... and run", ModRequirements.problems([by_id.c, by_id.d], by_id), {})
	var both := _info("both", {"requires": {"looks": "1"}})
	var looks := _info("looks", {"side": "client"})
	_check("a both mod can't require a client mod", ModRequirements.problems([both, looks], {"both": both, "looks": looks}),
		{"both": ["MODS_NEEDS_SIDE", "looks", "client", "both"]})


func _check_menu() -> void:
	var lib := Mods.find("z_lib")
	lib.enabled = false
	_check("switching the library off is felt at once", Mods.requirement_problems().get("a_user"), ["MODS_NEEDS_OFF", "z_lib"])
	var menu := ModsMenu.new()
	add_child(menu)
	var texts := menu.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_check("... and the menu says so", texts.any(func(t: String) -> bool: return "a_user" in t and "z_lib" in t), true)
	menu.free()
	lib.enabled = true
	Mods.discovered.erase(lib)
	Mods.discovered.append(lib)
	Mods.sort_requirements()
	var ids := Mods.discovered.map(func(m: ModInfo) -> String: return m.id)
	_check("moved below its user it goes back up", ids.find("z_lib") < ids.find("a_user"), true)
	_check("core stays first", ids[0], "core")


# --- Helpers -------------------------------------------------------------------

func _info(id: String, extra: Dictionary) -> ModInfo:
	return ModInfo.from_json(_json(id, extra), "res://mods/%s/mod.json" % id)


func _json(id: String, extra: Dictionary) -> String:
	return JSON.stringify({"id": id, "version": "1.0.0", "api": ModApi.VERSION}.merged(extra, true))


func _pack(id: String, extra: Dictionary) -> void:
	var packer := PCKPacker.new()
	packer.pck_start(_dir.path_join(id + ".pck"))
	packer.add_file_from_buffer("res://mods/%s/mod.json" % id, _json(id, extra).to_utf8_buffer())
	packer.add_file_from_buffer("res://mods/%s/main.gd" % id, "extends ModBase\n".to_utf8_buffer())
	packer.flush()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
