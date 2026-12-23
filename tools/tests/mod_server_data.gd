extends Node
## What a mod keeps on the server between runs (api.server_data): written and read back, a size limit, plain values only,
## a broken file put aside and not lost, nothing on a client. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_server_data.gd

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_server_data_%d" % OS.get_process_id())


func _ready() -> void:
	Net.args["server-data"] = _dir
	Mods.side = "server"
	var api := _api("board")
	var other := _api("other")
	_check("nothing is kept yet", api.server_data(), {})
	_check("it is written", api.set_server_data({"best": [["Anna", 12]], "runs": 3}), true)
	_check("... and read back, numbers as floats", api.server_data(), {"best": [["Anna", 12.0]], "runs": 3.0})
	api.server_data()["runs"] = 99
	_check("what is read is a copy", api.server_data().runs, 3.0)
	_check("each mod has a file of its own", [other.server_data(), FileAccess.file_exists(_dir.path_join("board.json"))],
		[{}, true])
	_check("no leftover beside it", DirAccess.get_files_at(_dir), PackedStringArray(["board.json"]))

	var before := FileAccess.get_file_as_string(_dir.path_join("board.json"))
	var huge := "x".repeat(200000)
	var big := {}
	for i in 8:
		big[str(i)] = huge
	_check("too much is refused", api.set_server_data(big), false)
	_check("... so are objects", api.set_server_data({"node": self}), false)
	_check("... and keys that are not texts", api.set_server_data({1: 2}), false)
	_check("... and the file stays", FileAccess.get_file_as_string(_dir.path_join("board.json")), before)

	_store(_dir.path_join("board.json"), "{\"runs\": 3, ")
	_check("a broken file reads as empty", api.server_data(), {})
	var aside := Array(DirAccess.get_files_at(_dir)).filter(func(f: String) -> bool: return ".broken-" in f)
	_check("... and is put aside whole", [aside.size(), FileAccess.get_file_as_string(_dir.path_join(aside[0]))],
		[1, "{\"runs\": 3, "])
	_check("... and said", Mods.problems.any(func(p: String) -> bool: return "board" in p and "broken-" in p), true)
	_store(_dir.path_join("board.json"), "[1, 2]")
	_check("writing over a broken file keeps it too", api.set_server_data({"runs": 1}), true)
	_check("... both of them", Array(DirAccess.get_files_at(_dir)).filter(
		func(f: String) -> bool: return ".broken-" in f).size(), 2)
	_check("the new data is there", api.server_data(), {"runs": 1.0})

	Mods.side = "client"
	_check("a client has none", [api.server_data(), api.set_server_data({"a": 1})], [{}, false])

	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] mod_server_data: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _api(id: String) -> ModApi:
	return ModApi.new(ModInfo.from_json(JSON.stringify({"id": id, "version": "1.0", "api": ModApi.VERSION}),
		"res://mods/%s/mod.json" % id))


func _store(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
