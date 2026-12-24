extends Node
## What the mods cost (ModProfiler): nothing is timed until asked, then hooks, timers, messages and the functions of a
## mod's definitions are, and afterwards the definitions hold the mod's own functions again. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_cost.gd

const DIR := "user://costmod"
const MOD := """extends ModBase

var used := 0


func _mod_init() -> void:
	api.on("content.ready", _slow)
	api.ability({"id": "costmod_nap", "bind": "Z", "use": _nap})


func _slow(_ctx: Dictionary) -> void:
	OS.delay_usec(1000)


func _nap(_world: Node, _caster: Dictionary, _stacks: int) -> void:
	OS.delay_usec(20000)
	used += 1
"""

var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var file := FileAccess.open(DIR + "/main.gd", FileAccess.WRITE)
	file.store_string(MOD)
	file.close()
	var info := ModInfo.new()
	info.id = "costmod"
	info.dir = DIR
	Mods._activate(info)
	var ability: AbilityDef = Content.abilities["costmod_nap"]
	var own := ability.use

	Hooks.emit("content.ready", {})
	_check("nothing is timed before it is asked for", [ModProfiler.on, ModProfiler.report(),
		Hooks.costs().costmod.usec], [false, [], 0])

	_check("modcost starts it", ModDev.cost("")[0][0], "MODCOST_STARTED")
	await get_tree().process_frame
	Hooks.emit("content.ready", {})
	ability.use.call(null, {}, 1)
	ModTimers.add("costmod", 0.0, func() -> void: OS.delay_usec(1000), false)
	ModTimers.advance(0.1)
	await get_tree().process_frame
	var rows := ModProfiler.report()
	_check("the mod is in the report", [rows.size(), rows[0].mod, rows[0].calls], [1, "costmod", 3])
	_check("... its dearest function named", rows[0].top, "ability costmod_nap.use")
	var total: float = rows[0].frame_ms + rows[0].tick_ms
	_check("... at the time it takes, an average frame", total > 0.5 and rows[0].top_ms > 0.3, true)
	_check("while measured, the definition holds a timer round it", ability.use != own,
		true)
	_check("modcost says it again", ModDev.cost("")[0][0], "MODCOST_MOD")

	ModDev.cost("off")
	_check("off: the definition has the mod's own function again", [ModProfiler.on, ability.use == own], [false, true])

	print("[test] mod_cost: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
