extends Node
## Method patches (mod.json "patches"): the rewriting of a script's text; two mods around the same methods, with every
## kind of signature; what is refused and why; and real processes, where Boot patches the game's scripts, autoloads and
## replaced ones included, on a server and a client. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/method_patches.gd

const Kit := preload("res://tools/tests/lib/mod_kit.gd")
const TOY := "res://mods/toy/toy.gd"
const COMBAT := "res://src/server/combat.gd"
const UNTOUCHED := "res://src/server/effects.gd"
const TOY_SCRIPT := '''extends RefCounted
## A script with every shape of method.

var log: Array = []
signal released


func plain(a: int, b := 2, c: String = "x, )") -> String:
	return "%d %d %s" % [a, b, c]


static func twice(value: float) -> float:
	return value * 2.0


func silent(into: Array) -> void:
	into.append("ran")


func slow(value: int) -> int:
	await released
	return value + 1


func many(
		first: Dictionary = {"a": [1, 2]}, # a comment with "quotes" and a )
		...rest: Array) -> int:
	return first.a.size() + rest.size()


func loose(x):
	return x


func deeper() -> String:
	# A lambda that waits does not make its method wait.
	var later := func() -> void:
		await released
	log.append(later)
	return """not func a method(:
plain"""


class Inner:
	func hidden() -> void:
		pass
'''
const CHILD_SCRIPT := '''extends "res://mods/toy/toy.gd"


func plain(a: int, b := 2, c: String = "x, )") -> String:
	return "child " + super(a, b, c)
'''
## %s is the mod's letter.
const WRAP := '''extends RefCounted

var calls := 0


func before_plain(self_, args: Array) -> void:
	calls += 1
	self_.log.append("before %s %%d" %% calls)
	args[0] += 1


func around_plain(next: Callable, self_, args: Array) -> String:
	self_.log.append("around %s in")
	var out: String = next.call(args)
	self_.log.append("around %s out")
	return "%s(" + out + ")"


func after_plain(self_, args: Array, result: String) -> Variant:
	self_.log.append("after %s")
	return result + "+%s"


func around_twice(next: Callable, _self, args: Array) -> float:
	return next.call([args[0] + 1.0])


func after_silent(_self, args: Array, _result: Variant) -> void:
	args[0].append("after %s")


func around_slow(next: Callable, self_, args: Array) -> int:
	self_.log.append("slow %s starts")
	var out: int = await next.call(args)
	self_.log.append("slow %s ends")
	return out * 10


func around_many(next: Callable, _self, args: Array) -> int:
	return await_free(next.call(args + [%s_EXTRA]))


func await_free(value: int) -> int:
	return value


func around_loose(next: Callable, _self, args: Array) -> Variant:
	return [next.call(args)]
'''
const WRAP_COMBAT := '''extends RefCounted


func around_deal(next: Callable, _self, args: Array) -> Dictionary:
	args[3] *= %d.0
	var out: Dictionary = next.call(args)
	if not out.is_empty():
		out["by"] = out.get("by", "") + "%s"
	return out
'''

var _failed := 0
var _kit := Kit.new()


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_source()
	await _check_patched()
	_check_processes()
	_failed += _kit.failed
	_kit.clean()
	print("[test] method_patches: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_source() -> void:
	var found := ModSource.functions(TOY_SCRIPT)
	_check("every method of the script, inner ones not", found.keys(),
		["plain", "twice", "silent", "slow", "many", "loose", "deeper"])
	_check("its parameters", [found.plain.params, found.many.params, found.many.varargs],
		[["a", "b", "c"], ["first"], "rest"])
	_check("its return types", [found.plain.returns, found.silent.returns, found.loose.returns], ["String", "void", ""])
	_check("static", [found.twice["static"], found.plain["static"]], [true, false])
	_check("what awaits itself", found.keys().filter(func(m: String) -> bool: return found[m].coroutine), ["slow"])
	_check("inner methods", ModSource.inner_functions(TOY_SCRIPT).keys(), ["hidden"])
	var code := ModSource.mask(TOY_SCRIPT)
	_check("strings and comments are blanked in place", [code.length(), code.count("\n"), "quotes" in code, "x, )" in code],
		[TOY_SCRIPT.length(), TOY_SCRIPT.count("\n"), false, false])
	var rpc := "extends Node\n\n\n@rpc(\"any_peer\", \"reliable\")\nfunc say(text: String) -> void:\n\tprint(text)\n"
	var moved := ModSource.rewrite(rpc, {"say": {"info": ModSource.functions(rpc).say, "as": "say__1", "call": "say__1(text)"}})
	_check("@rpc goes with the method that keeps the name", [moved.find("@rpc") > moved.find("func say__1"),
		"@rpc(\"any_peer\", \"reliable\")\nfunc say(text: String) -> void:\n\tsay__1(text)" in moved], [true, true])
	_check("... and lines keep their numbers", moved.split("\n").find("func say__1(text: String) -> void:"), 4)


func _check_patched() -> void:
	var sources: PackedStringArray = []
	sources.append(_kit.source("toy", {}, {"toy.gd": TOY_SCRIPT, "child.gd": CHILD_SCRIPT}))
	for letter: String in ["a", "b"]:
		var wrap := WRAP.replace("%s_EXTRA", "1" if letter == "a" else "2").replace("%s", letter).replace("%%", "%")
		var patches := {TOY: "patches/toy.gd", COMBAT: "patches/combat.gd"}
		if letter == "a":
			# An autoload, whose instance is there before the patch.
			patches["res://src/autoload/sfx.gd"] = "patches/sfx.gd"
		sources.append(_kit.source("wrap_" + letter, {"requires": {"toy": "1.0.0"}, "patches": patches},
			{"patches/toy.gd": wrap, "patches/combat.gd": WRAP_COMBAT % [2 if letter == "a" else 3, letter],
			"patches/sfx.gd": "extends RefCounted\n\n\nfunc before_reset(self_, _args) -> void:\n\tself_.set_meta(\"reset\", true)\n"}))
	var bad := {
		"bad_name": [{TOY: "p.gd"}, "func before_plains(_s, _a) -> void:\n\tpass\n",
			"it has no method \"plains\" (did you mean \"plain\"?)"],
		"bad_script": [{"res://src/server/combt.gd": "p.gd"}, "func before_deal(_s, _a) -> void:\n\tpass\n",
			"there is no such script (did you mean \"res://src/server/combat.gd\"?)"],
		"bad_count": [{TOY: "p.gd"}, "func before_plain(_a) -> void:\n\tpass\n",
			"before_plain takes 1 arguments, it is called with 2: before_plain(self_, args)"],
		"bad_inner": [{TOY: "p.gd"}, "func after_hidden(_s, _a, _r) -> void:\n\tpass\n",
			"\"hidden\" is in an inner class"],
		"bad_wait": [{TOY: "p.gd"}, "func before_plain(_s, _a) -> void:\n\tawait null\n",
			"before_plain awaits, but plain does not"],
		"bad_closed": [{"res://src/autoload/boot.gd": "p.gd"}, "func before__ready(_s, _a) -> void:\n\tpass\n",
			"it runs before mods can change anything"],
		"bad_base": [{"res://mods/toy/child.gd": "p.gd"}, "func before_twice(_s, _a) -> void:\n\tpass\n",
			"\"twice\" is declared in res://mods/toy/toy.gd: patch that script"],
		"bad_empty": [{TOY: "p.gd"}, "func helper() -> void:\n\tpass\n", "no before_, after_ or around_ method"],
		"bad_file": [{TOY: "none.gd"}, "extends RefCounted\n", "no patch file res://mods/bad_file/none.gd"],
	}
	for id: String in bad:
		sources.append(_kit.source(id, {"patches": bad[id][0]}, {"p.gd": bad[id][1]}))
	Net.args["mods-dir"] = _kit.path("nomods")
	Net.args["mods-cfg"] = _kit.path("mods.cfg")
	Net.args["mod-dev"] = ",".join(sources)
	Net.args["no-lobby"] = "true"
	var untouched := (load(UNTOUCHED) as GDScript).source_code
	Mods.load_all("server")

	for id: String in bad:
		_check("%s is refused, and why" % id, Mods.problems.any(func(p: String) -> bool:
			return p.begins_with(id + ": patch of ") and bad[id][2] in p), true)
	_check("no other problem", Mods.problems.filter(func(p: String) -> bool: return not p.begins_with("bad_")), [])
	_check("a script nobody patches is as it was", (load(UNTOUCHED) as GDScript).source_code == untouched
		and untouched == FileAccess.get_file_as_string(UNTOUCHED), true)
	_check("who patches what", [ModPatches.of(TOY, "plain"), ModPatches.of(TOY, "deeper")],
		[PackedStringArray(["wrap_a", "wrap_b"]), PackedStringArray()])

	var toy: Object = load(TOY).new()
	_check("both mods around, the first outside, after_ in turn", toy.plain(1), "a(b(3 2 x, )))+a+b")
	_check("... in this order", toy.log, ["before a 1", "before b 1", "around a in", "around b in", "around b out",
		"around a out", "after a", "after b"])
	_check("defaults given by the caller", toy.plain(1, 5, "y"), "a(b(3 5 y))+a+b")
	_check("a static method", (load(TOY) as GDScript).call("twice", 1.0), 6.0)
	var ran: Array = []
	toy.silent(ran)
	_check("a void method", ran, ["ran", "after a", "after b"])
	_check("varargs: each mod adds one", toy.many({"a": [1]}, 7), 4)
	_check("its default", toy.many(), 4)
	_check("an untyped method", toy.loose(5), [[5]])
	_check("a method no mod patches", "plain" in toy.deeper(), true)

	toy.log.clear()
	var got: Array = []
	var waiting := func() -> void: got.append(await toy.slow(1))
	waiting.call()
	_check("a coroutine waits through the patches", [got, toy.log], [[], ["slow a starts", "slow b starts"]])
	toy.released.emit()
	await get_tree().process_frame
	_check("... and answers through them", [got, toy.log.slice(2)], [[200], ["slow b ends", "slow a ends"]])

	var child: Object = load("res://mods/toy/child.gd").new()
	_check("a script that extends a patched one runs its patches through super()", child.plain(1),
		"child a(b(3 2 x, )))+a+b")

	Sfx.reset()
	_check("in this process an autoload in use is patched too", Sfx.get_meta("reset", false), true)

	var world := World.new()
	add_child(world)
	world.setup_server(5)
	var player: Player = world._join_player(1, "Anna", "")
	var target := {"kind": "player", "id": 1}
	var hurt: Dictionary = Combat.deal(world, {"kind": "none"}, target, 1.0, "pure")
	_check("two mods around combat.gd's deal both act on a server", [hurt.get("by", ""), hurt.get("amount", 0.0) >= 6.0],
		["ba", true])
	_check("... the player is hurt by as much", player.hp < player.stats["max_health"], true)
	world.free()


## Real processes: packed mods, mounted and patched by Boot.
func _check_processes() -> void:
	var probe := '''extends ModBase


func _mod_init() -> void:
	var world := World.new()
	var out := Combat.deal(world, {"kind": "none"}, {"kind": "none"}, 1.0, "pure")
	print("[%s] deal ", out)
	world.free()
'''
	var around := '''extends RefCounted


func around_deal(next: Callable, _self, args: Array) -> Dictionary:
	var out: Dictionary = next.call(args)
	out["seen"] = out.get("seen", "") + "%s"
	return out


func before_play(_self, _args: Array) -> void:
	pass
'''
	var mods: PackedStringArray = []
	mods.append(_kit.source("one", {"patches": {COMBAT: "patches/combat.gd"}},
		{"patches/combat.gd": around.replace("%s", "1").get_slice("func before_play", 0)}))
	mods.append(_kit.source("two", {"requires": {"one": "1.0.0"}, "patches": {
		COMBAT: "patches/combat.gd", "res://src/autoload/sfx.gd": "patches/sfx.gd", "res://src/main.gd": "patches/main.gd",
		}}, {
		"main.gd": probe.replace("%s", "two"),
		"patches/combat.gd": around.replace("%s", "2").get_slice("func before_play", 0),
		"patches/sfx.gd": "extends RefCounted\n\n\nfunc before__ready(_self, _args) -> void:\n\tprint(\"[two] autoload\")\n",
		"patches/main.gd": "extends RefCounted\n\n\nfunc after__ready(_self, _args, _result) -> void:\n\tprint(\"[two] ready\")\n",
		}))
	# A patch of a script another mod replaces.
	var replacing := _kit.source("replacing", {}, {"overrides/src/server/barriers.gd":
		FileAccess.get_file_as_string("res://src/server/barriers.gd") + "\n\nstatic func word() -> String:\n\treturn \"replaced\"\n"})
	mods.append(replacing)
	mods.append(_kit.source("on_top", {"patches": {"res://src/server/barriers.gd": "p.gd"}}, {
		"p.gd": "extends RefCounted\n\n\nfunc after_word(_self, _args, result: String) -> String:\n\treturn result + \" and patched\"\n",
		"main.gd": "extends ModBase\n\n\nfunc _mod_init() -> void:\n\tprint(\"[on_top] \", (load(\"res://src/server/barriers.gd\") as GDScript).call(\"word\"))\n",
		}))
	var good := _kit.pack("good", mods)

	var server := _kit.game(good, ["--server", "--port=0", "--quit-after-sec=0.5"])
	var client := _kit.game(good, ["--quit-after-sec=0.5"])
	for side: Array in [["server", server], ["client", client]]:
		var out: String = side[1][1]
		_check("%s: both mods around deal act" % side[0], "[two] deal { \"seen\": \"21\" }" in out, true)
		_check("%s: an autoload is patched" % side[0], "[two] autoload" in out, true)
		_check("%s: main.gd is patched" % side[0], "[two] ready" in out, true)
		_check("%s: a replaced script is patched" % side[0], "[on_top] replaced and patched" in out, true)
		_check("%s: no script errors" % side[0], "SCRIPT ERROR" in out, false)

	var broken := _kit.pack("broken", [_kit.source("broke", {"patches": {COMBAT: "p.gd"}},
		{"p.gd": "extends RefCounted\n\n\nfunc before_deal(_s, _a) -> void:\n\toops(\n"})])
	# No --quit-after-sec soon: it would end the process with 0 in its first frame.
	var out := _kit.game(broken, ["--server", "--port=0", "--quit-after-sec=60"])
	_check("a server with a patch that does not compile stops", out[0], 1)
	_check("... and says whose it is", "replaced or patched by broke do not work" in out[1], true)
	out = _kit.game(broken, ["--quit-after-sec=0.5"])
	_check("a client starts again without the mod", "[mods] side=client loaded: core@" in out[1]
		and "broke: not started" in out[1] and "[report]" in out[1], true)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
