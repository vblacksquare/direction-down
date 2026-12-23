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
	_check_ranges()
	_check_conflicts()
	_check_has_mod()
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


func _check_ranges() -> void:
	var cases := [["1.5.0", ">=1.2 <2.0"], ["2.0", ">=1.2 <2.0"], ["1.1.9", ">= 1.2 < 2.0"], ["3.0", "1.2"],
		["1.1", "1.2"], ["1.3.0", "=1.3"], ["1.3.1", "==1.3"], ["1.3", ">1.3"], ["1.3", "<=1.3"], ["9", ""], ["9", "*"],
		["1.0", ">>1"], ["1.0", "1.x"]]
	_check("version ranges", cases.map(func(c: Array) -> bool: return ModRequirements.satisfies(c[0], c[1])),
		[true, false, false, true, false, true, false, false, true, true, true, false, false])
	_check("a range that cannot be read", [ModRequirements.valid_range(">=1.2 <2.0"), ModRequirements.valid_range("latest"),
		ModRequirements.range_problem(_info("x", {"requires": {"y": "~1"}}))], [true, false, ["MODS_BAD_RANGE", "requires", "y", "~1"]])
	var by_id := {"lib": _info("lib", {"version": "2.1.0"}),
		"old_user": _info("old_user", {"requires": {"lib": ">=1.0 <2.0"}}),
		"picky": _info("picky", {"optional": {"lib": "<2"}}),
		"fine": _info("fine", {"optional": {"lib": ">=2", "absent": ">=9"}}),
		"after": _info("after", {"optional": ["lib"]}),
		"gone": _info("gone", {"requires": {"nowhere": ">=1 <2"}})}
	_check("a range refuses, an absent or fitting optional mod does not",
		ModRequirements.problems(by_id.values(), by_id),
		{"old_user": ["MODS_NEEDS_VERSION", "lib", ">=1.0 <2.0", "2.1.0"],
		"picky": ["MODS_OPTIONAL_VERSION", "lib", "<2", "2.1.0"],
		"gone": ["MODS_NEEDS_MISSING_RANGE", "nowhere", ">=1 <2"]})
	_check("an optional mod loads before", ModRequirements.ordered(["after", "lib"], by_id), ["lib", "after"])
	var both := _info("both", {"optional": {"looks": "<1"}})
	var looks := _info("looks", {"side": "client"})
	_check("a both mod does not judge a client mod, or server and client would differ",
		ModRequirements.problems([looks, both], {"looks": looks, "both": both}), {})


func _check_conflicts() -> void:
	var a := _info("a", {"conflicts": ["b"]})
	var b := _info("b", {"version": "1.5.0"})
	var c := _info("c", {"conflicts": {"b": "<1.0"}})
	var on_b := _info("on_b", {"requires": {"a": "1.0"}})
	var run := func(mods: Array) -> Dictionary:
		var by_id := {}
		for m: ModInfo in mods:
			by_id[m.id] = m
		return ModRequirements.problems(mods, by_id)
	_check("the lower of two that conflict gives way, whoever says so", [run.call([a, b]), run.call([b, a])],
		[{"b": ["MODS_CONFLICT", "a", "1.0.0"]}, {"a": ["MODS_CONFLICT", "b", "1.5.0"]}])
	_check("another version does not conflict", run.call([b, c]), {})
	_check("what needs the one that gave way goes with it", run.call([b, a, on_b]),
		{"a": ["MODS_CONFLICT", "b", "1.5.0"], "on_b": ["MODS_NEEDS_OFF", "a"]})
	_check("one refused for another reason conflicts with nobody",
		run.call([_info("a", {"conflicts": ["b"], "requires": {"nowhere": "1"}}), b]).keys(), ["a"])
	var client := _info("client", {"side": "client"})
	_check("a mod of one side gives way to one of both",
		run.call([client, _info("z", {"conflicts": ["client"]})]), {"client": ["MODS_CONFLICT", "z", "1.0.0"]})
	_check("... and it reads in the log and the menu", [ModRequirements.describe(["MODS_CONFLICT", "a", "1.0.0"]),
		tr("MODS_CONFLICT") % ["a", "1.0.0"]], ["cannot run beside the mod a 1.0.0: switch one of them off",
		"несовместим с модом a 1.0.0: выключите один из них"])
	var missing: Array = []
	for reason: Array in [["MODS_NEEDS_MISSING_RANGE", "a", "1"], ["MODS_NEEDS_VERSION", "a", "1", "2"],
			["MODS_OPTIONAL_VERSION", "a", "1", "2"], ["MODS_BAD_RANGE", "requires", "a", "~1"]]:
		if tr(reason[0]) == reason[0] or ModRequirements.describe(reason).begins_with("["):
			missing.append(reason[0])
	_check("every reason has words", missing, [])


func _check_has_mod() -> void:
	var api := ModApi.new(_info("asker", {}))
	_check("has_mod: what runs, with a version of the range", [api.has_mod("z_lib"), api.has_mod("z_lib", ">=1.2 <2.0"),
		api.has_mod("z_lib", ">=2"), api.has_mod("future"), api.has_mod("nowhere"), api.has_mod("core")],
		[true, true, false, false, false, true])
	_check("... a bad range is no", api.has_mod("z_lib", "soon"), false)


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
