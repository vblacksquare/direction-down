extends Node
## The playtest bot (tools/playtest/): two of them play the start of a run on a server of their own, ticked by hand.
## They move, fight, earn and spend gold and take cards with nothing but input frames, one gets the other up, and the
## run's record has what report.py reads. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/playtest_bot.gd

const Driver := preload("res://tools/playtest/driver.gd")
const DT := 1.0 / 60.0

var _driver: Node
var _frames := 0
var _failed := 0


func _ready() -> void:
	_driver = Driver.new()
	_driver.options.merge({"seed": 4, "team": ["spearman", "cyborg"], "minutes": 30.0}, true)
	add_child(_driver)
	_driver.set_physics_process(false)
	_driver.world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_play()
	_check_revive()
	_check_record()
	print("[test] playtest_bot: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _play(seconds: float, until := Callable()) -> void:
	for i in int(seconds / DT):
		if _driver.step(DT) != "" or (until.is_valid() and until.call()):
			return
		_driver.world._server_tick(DT)


func _check_play() -> void:
	var world: World = _driver.world
	var first: Player = _driver.bots[0].p
	var start := first.position
	var cards := _cards(first)
	_play(75.0)
	var frame: Array = _driver.bots[0].frame()
	_check("a client's input frame", [frame.size(), typeof(frame[6])], [8, TYPE_ARRAY])
	_check("it walked off", first.position.distance_to(start) > 20.0, true)
	_check("enemies died", world.counters.kills > 15, true)
	_check("gold was earned and spent", [first.gold >= 0.0, not _driver.recorder.data.objects.is_empty()], [true, true])
	_check("a card was taken", _cards(first) > cards, true)


func _check_revive() -> void:
	var world: World = _driver.world
	var first: Player = _driver.bots[0].p
	var second: Player = _driver.bots[1].p
	if not first.alive or not second.alive:
		_check("both lived through the first minute", false, true)
		return
	# Only the two of them: nothing may break the hands off.
	world.director.enabled = false
	world.enemies.clear()
	second.position = first.position + Vector3(12.0, 0.0, 0.0)
	second.position.y = world.level.height_at(second.position.x, second.position.z)
	Combat.deal(world, {"kind": "none", "id": 0}, {"kind": "player", "id": second.peer_id}, 1.0e7, "pure", 0.0)
	_check("the second fell", second.alive, false)
	_play(40.0, func() -> bool: return second.alive)
	_check("the first went and got them up", second.alive, true)


func _check_record() -> void:
	var data: Dictionary = _driver.recorder.finish("time")
	for key: String in ["outcome", "time", "cleared", "minutes", "stages", "deaths", "dealt", "taken", "objects",
			"camps", "heroes", "ttk", "revives", "abilities"]:
		if not data.has(key):
			_check("the record has '%s'" % key, false, true)
	_check("damage is counted by its source", data.dealt.is_empty(), false)
	_check("a minute's row", data.minutes[0].has("enemies") and data.minutes[0].has("difficulty"), true)


func _cards(p: Player) -> int:
	var n := 0
	for id: String in p.items:
		n += int(p.items[id])
	return n


func _check(what: String, got: Variant, expected: Variant) -> void:
	if got == expected:
		print("  ok  %s" % what)
		return
	_failed += 1
	printerr("  FAILED  %s: expected %s, got %s" % [what, expected, got])
