extends Node
## Broken mods do not break the game: a script that does not compile, a missing file, an entry that is no mod, errors
## at the start and in a hook, an endless loop at the start and a mod.json that cannot be read. The game starts each
## time, names the mod, and after a start that never finished comes up without mods. Each start is a process of its
## own. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_broken.gd

const Kit := preload("res://tools/tests/lib/mod_kit.gd")
const HANG := "extends ModBase\n\nfunc _mod_init() -> void:\n\twhile true:\n\t\tpass\n"

var _failed := 0
var _kit := Kit.new()


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_notes()
	_check_broken()
	_check_hang()
	_check_conflicts()
	_kit.clean()
	print("[test] mod_broken: %s" % ("ok" if _failed == 0 and _kit.failed == 0 else "%d failed" % (_failed + _kit.failed)))
	get_tree().quit(1 if _failed + _kit.failed > 0 else 0)


## The notes of a start on their own.
func _check_notes() -> void:
	DirAccess.make_dir_recursive_absolute(ModStart.FOLDER)
	_check("no notes, nothing stopped", ModStart.take(["client"]), {})
	ModStart.note("client", "some_mod", "start", ["some_mod"])
	_check("a note of this very process is no crash of another", [ModStart.noting(), ModStart.take(["server"])],
		[true, {}])
	ModStart.done()
	_check("a finished start leaves nothing", [ModStart.noting(), DirAccess.get_files_at(ModStart.FOLDER).size()],
		[false, 0])
	var young := {"mod": "a", "during": "start", "pid": _other_process(), "time": Time.get_unix_time_from_system()}
	_kit.write(ProjectSettings.globalize_path(ModStart.FOLDER + "/client-1.note"), JSON.stringify(young))
	_check("a game that is starting right now is left alone", ModStart.take(["client"]), {})
	young.time = 1.0
	_kit.write(ProjectSettings.globalize_path(ModStart.FOLDER + "/client-1.note"), JSON.stringify(young))
	_check("... one that has been at it for ages hangs", ModStart.take(["client"]).get("mod"), "a")
	_check("... and is told once", ModStart.take(["client"]), {})
	OS.kill(young.pid)
	_check_stopped_server()
	_check_nested()


## The game quit, or a join given up, while the server it started was still starting: no start that hung.
func _check_stopped_server() -> void:
	var server := _other_process()
	_kit.write(ProjectSettings.globalize_path("%s/local-%d.note" % [ModStart.FOLDER, server]),
		JSON.stringify({"mod": "a", "during": "start", "pid": server, "time": Time.get_unix_time_from_system()}))
	Net.local_server_pid = server
	Net.stop_local_server()
	_check("a server the game stops itself leaves no note", ModStart.of_local_server(server), {})
	_check_restart()


## Who a start says is running: still the outer one after a hook its handler set off.
func _check_nested() -> void:
	var said: Array = []
	var was := Hooks.watch
	Hooks.watch = func(mod: String, during: String) -> void: said.append([mod, during])
	var inner := func(_ctx: Dictionary) -> void: pass
	var after := {}
	var outer := func(_ctx: Dictionary) -> void:
		Hooks.emit("test.inner")
		after.said = said[-1]
	Hooks.on("test.outer", outer, 0, "a")
	Hooks.on("test.inner", inner, 0, "b")
	Hooks.emit("test.outer")
	_check("after a hook inside a hook the outer mod is still the one named", after.get("said"), ["a", "test.outer"])
	_check("... and nobody once both are done", said[-1], ["", ""])
	Hooks.off("test.outer", outer)
	Hooks.off("test.inner", inner)
	Hooks.watch = was


## A game that goes without mods after a start that hung, restarted to join a server with mods.
func _check_restart() -> void:
	var was := Net.args.duplicate()
	Net.args[ModStart.SKIP_ARG] = "true"
	var off := "--%s=true" % ModStart.SKIP_ARG
	_check("restarting into a server's mods, the game runs them",
		off in Net.restart_args({"mod-set": "some_mod", "connect": "127.0.0.1"}), false)
	_check("... and any other restart still goes without", off in Net.restart_args({}), true)
	Net.args = was


func _other_process() -> int:
	return OS.create_process("cmd" if OS.get_name() == "Windows" else "sleep",
		["/c", "timeout 30"] if OS.get_name() == "Windows" else ["30"])


## A server with each kind of broken mod comes up and says which and why.
func _check_broken() -> void:
	var cases := {
		"syntax": [{"main.gd": "extends ModBase\n\nfunc _mod_init() -> void:\n\tvar x = (\n"},
			["syntax: not started: main.gd does not compile", "res://mods/syntax/main.gd:4"]],
		"lost_file": [{"main.gd": "extends ModBase\n\nconst Thing := preload(\"thing.gd\")\n"},
			["lost_file: not started", "thing.gd\" does not exist"]],
		"no_base": [{"main.gd": "extends Node\n"}, ["no_base: not started: main.gd must extend ModBase"]],
		"bad_init": [{"main.gd": "extends ModBase\n\nfunc _mod_init() -> void:\n\tvar a: Array = []\n\tprint(a[3])\n"},
			["bad_init: error at res://mods/bad_init/main.gd:5"]],
		"bad_hook": [{"main.gd": "extends ModBase\n\nfunc _mod_init() -> void:\n\tapi.on(\"content.ready\", _ready_now)"
			+ "\n\nfunc _ready_now(_ctx: Dictionary) -> void:\n\tvar a: Array = []\n\tprint(a[3])\n"},
			["bad_hook: error at res://mods/bad_hook/main.gd:8"]],
	}
	for id: String in cases:
		var mods := _kit.pack(id, [_kit.source(id, {}, cases[id][0])])
		var result := _start(mods)
		var missing: Array = cases[id][1].filter(func(line: String) -> bool: return not line in result[1])
		_check("%s: the server comes up and names it" % id,
			[result[0], "[server] listening" in result[1], missing], [0, true, []])
	var needy := _kit.pack("needy", [_kit.source("needs_it", {"requires": {"no_base": "1.0.0"}}, {}),
		_kit.source("no_base", {}, {"main.gd": "extends Node\n"})])
	_check("a mod that needs a broken one does not start either",
		"needs_it: not started: it needs no_base, which did not start" in _start(needy)[1], true)
	var unreadable := _kit.source("unreadable", {}, {})
	_kit.write(unreadable.path_join("mod.json"), "{\"id\": \"unreadable\", ")
	var result := _start(_kit.path("none"), ["--mod-dev=" + unreadable])
	_check("a mod.json that cannot be read", [result[0], "unreadable: not started: mod.json is not valid JSON" in result[1]],
		[0, true])


## A player's game that hung while a mod started comes up without mods the next time, and says which mod it was.
func _check_hang() -> void:
	var mods := _kit.pack("hang", [_kit.source("sleeper", {}, {"main.gd": HANG})])
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--", "--mods-dir=" + mods, "--mods-cfg=" + mods.path_join("mods.cfg"),
		"--profile=" + mods.path_join("profile.json")])
	var until := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < until and _note_of(pid).get("mod", "") != "sleeper":
		OS.delay_msec(200)
	_check("while it hangs, the note names the mod", _note_of(pid).get("mod", ""), "sleeper")
	OS.kill(pid)
	OS.delay_msec(500)
	var result := _kit.game(mods, ["--quit-after-sec=3"])
	_check("the next start goes without mods and names it", [result[0],
		"the last start did not finish, it stopped in the mod sleeper" in result[1],
		"side=client loaded: core@" in result[1] and "sleeper@" not in result[1]], [0, true, true])
	_check("... and leaves no note behind", DirAccess.get_files_at(ModStart.FOLDER).size(), 0)


func _note_of(pid: int) -> Dictionary:
	return ModStart._read("%s/client-%d.note" % [ModStart.FOLDER, pid])


## Two mods that change the same definition of a third are listed.
func _check_conflicts() -> void:
	var was := Content.replaced.duplicate()
	Content.replaced.append_array([["item", "boots", "core", "heavy"], ["item", "boots", "heavy", "light"],
		["item", "hat", "core", "heavy"]])
	_check("two mods over one definition", Mods.definition_conflicts(), [["item", "boots", ["heavy", "light"]]])
	Content.replaced = was


func _start(mods: String, more: Array = []) -> Array:
	return _kit.game(mods, ["--server", "--port=28612", "--seed=1", "--no-lobby", "--quit-after-sec=3"] + more)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
