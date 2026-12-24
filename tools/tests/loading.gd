extends Node
## The loading screen: a level built over many frames is the same as one built at once, frames go on meanwhile, the
## plan fills up with the pieces of that level and never runs ahead of the work, and leaving halfway breaks nothing.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/loading.gd
##        --dump=file.json writes what the plan shows at several moments.

const SEED := 7

var _failed := 0
var _screen: LoadingScreen
var _frames := 0
var _longest := 0
var _last := 0
var _ahead := false
var _backwards := false
var _shown := 0.0
var _dump: Array = []
## The level _take_off removes, once told to.
var _leaving: Level
var _take_it := false


func _ready() -> void:
	Mods.load_all("client")
	_run.call_deferred()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	_longest = maxi(_longest, now - _last)
	_last = now
	_frames += 1
	if not is_instance_valid(_screen):
		return
	var plan := _screen.plan
	_ahead = _ahead or plan.shown > plan.goal
	_backwards = _backwards or plan.shown < _shown
	_shown = plan.shown
	if Net.has_arg("dump"):
		_dump.append({"ms": now, "total": plan.total, "ring": plan.ring, "pieces": plan.pieces.map(func(p: Array) -> Array:
			return [p[0].position.x, p[0].position.y, p[0].size.x, p[0].size.y, p[1], p[2], p[3]])})


func _run() -> void:
	var info := {"planet": GameModeDef.now().planet}
	var at_once := Level.new()
	add_child(at_once)
	at_once.build(SEED, true, info)
	_check("built at once: complete on return", at_once.layout != null and at_once.heights.size() > 0, true)
	var children := at_once.get_child_count()
	remove_child(at_once)

	# As in a match that stands still while the next level loads.
	Engine.time_scale = 0.0
	var level := Level.new()
	add_child(level)
	_screen = LoadingScreen.new()
	add_child(_screen)
	_screen.follow(level)
	var plan := _screen.plan
	_frames = 0
	_longest = 0
	_last = Time.get_ticks_msec()
	var started := _last
	await level.build(SEED, true, info, true)
	print("[test] loading: %d ms, %d frames, the longest %d ms" % [Time.get_ticks_msec() - started, _frames, _longest])
	_check("frames go on meanwhile", _frames > 20, true)
	_check("the same placements", level.layout.placements == at_once.layout.placements, true)
	_check("the same terrain", level.layout.terrain == at_once.layout.terrain, true)
	_check("the same height map", level.heights == at_once.heights, true)
	_check("the same nodes", level.get_child_count(), children)
	at_once.free()
	_check("the plan is of this level", plan.pieces.size(),
		level.layout.placements.filter(func(pl: Dictionary) -> bool: return pl.kind != "spawn").size() + 1)
	var spawn_at := plan.pieces.find_custom(func(p: Array) -> bool: return p[1] == LoadingScreen.MapPlan.Mark.SPAWN)
	_check("... with its spawn among the first", spawn_at >= 0 and spawn_at < plan.pieces.size() / 10, true)
	_check("... never ahead of the work", _ahead, false)
	_check("... never backwards", _backwards, false)
	_check("... partly there before the end", plan.shown > 0.3 and plan.shown < 1.0, true)
	_screen.finish()
	await _wait(LoadingScreen.CLOSING + 0.1)
	# (Its frames are counted, not its seconds: a busy machine draws few.)
	var drawn := func(p: Array) -> bool: return p[3] >= 0.0
	for i in 50:
		if not is_instance_valid(plan) or plan.pieces.all(drawn):
			break
		await _wait(0.1)
	_check("the plan completes itself", is_instance_valid(plan) and plan.pieces.all(drawn), true)
	await _wait(LoadingScreen.FADE + 0.3)
	_check("the screen goes", is_instance_valid(_screen), false)
	level.free()

	# After a long frame the picture goes on from where it was, and it moves while the work goes on.
	var steady := LoadingScreen.new()
	add_child(steady)
	steady.set_process(false)
	steady.plan.goal = 1.0
	steady._at -= 2000000
	steady._process(0.0)
	_check("a long frame moves the plan no further than a short one",
		steady.plan.shown <= 1.0 - exp(-LoadingScreen.MAX_STEP / LoadingScreen.MapPlan.PACE) + 0.001, true)
	steady.plan.goal = steady.plan.shown
	var was := steady.plan.time
	steady.advance(0.1)
	_check("... and something moves while the work goes on", steady.plan.time > was, true)
	steady.free()

	var plain := LoadingScreen.MapPlan.new()
	plain.set_pieces([] as Array[Dictionary], 30, 4)
	_check("a level without pieces has a plan too", plain.pieces.size(), 100)
	plain.free()

	for wait: float in [0.1, 1.6]:
		var left := Level.new()
		add_child(left)
		left.build(SEED + 1, true, info, true)
		await _wait(wait)
		remove_child(left)
		left.queue_free()
		await _wait(0.2)
		_check("left after %.1f s" % wait, is_instance_valid(left), false)

	# Taken off the way a match is when the server goes: in the frame, before what waits for that frame goes on. Nothing
	# of the build may go on either (a script error fails the run).
	get_tree().process_frame.connect(_take_off)
	for wait: float in [0.1, 0.8, 1.6]:
		_leaving = Level.new()
		_take_it = false
		add_child(_leaving)
		_leaving.build(SEED + 2, true, info, true)
		await _wait(wait)
		_take_it = true
		await _wait(0.5)
		_check("gone before the frame's work, after %.1f s" % wait, is_instance_valid(_leaving), false)
	get_tree().process_frame.disconnect(_take_off)

	_first_start()

	Engine.time_scale = 1.0
	if Net.has_arg("dump"):
		FileAccess.open(Net.arg("dump"), FileAccess.WRITE).store_string(JSON.stringify(_dump))
	print("[test] loading: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The line that says this is the first start: until one loading has been seen through, and never headless.
func _first_start() -> void:
	LoadingScreen.starts_path = "user://loading_test_starts.txt"
	DirAccess.remove_absolute(LoadingScreen.starts_path)
	_check("headless: never a first start", LoadingScreen.first_start(), false)
	_check("... a tip on the screen", _tip_of_a_screen(true) != tr("LOADING_FIRST"), true)
	_check("... and nothing written", FileAccess.file_exists(LoadingScreen.starts_path), false)
	LoadingScreen.display = "macos"
	_check("nothing remembered: a first start", _tip_of_a_screen(false), tr("LOADING_FIRST"))
	_check("... still one if that loading was left halfway", LoadingScreen.first_start(), true)
	_check("... said by the next screen too", _tip_of_a_screen(true), tr("LOADING_FIRST"))
	_check("seen through: not a first start any more", LoadingScreen.first_start(), false)
	_check("... a tip again", _tip_of_a_screen(true) != tr("LOADING_FIRST"), true)
	var file := FileAccess.open(LoadingScreen.starts_path, FileAccess.WRITE)
	file.store_line("0.0.1|an older engine|forward_plus|metal|another card")
	file.close()
	_check("remembered for another version or card: a first start", LoadingScreen.first_start(), true)
	DirAccess.remove_absolute(LoadingScreen.starts_path)
	LoadingScreen.display = ""
	LoadingScreen.starts_path = LoadingScreen.STARTS


## The line under the caption of a new loading screen, which is then seen through or taken off.
func _tip_of_a_screen(seen_through: bool) -> String:
	var screen := LoadingScreen.new()
	add_child(screen)
	var said := screen.tip.text
	if seen_through:
		screen.finish()
	screen.free()
	return said


func _take_off() -> void:
	if _take_it and is_instance_valid(_leaving) and _leaving.is_inside_tree():
		remove_child(_leaving)
		_leaving.queue_free()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("FAILED %s: got %s, expected %s" % [what, got, want])
