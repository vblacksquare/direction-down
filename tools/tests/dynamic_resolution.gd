extends Node
## Dynamic resolution: the steps it takes and when (frames of its own, a card whose time follows the pixels), and what
## it does to the viewport.
##
## Usage: tools/tests/run_all.sh dynamic_resolution

const BUDGET := 1000.0 / 60.0

var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_scales()
	_check_holds()
	_check_steps()
	_check_probe()
	await _check_viewport()
	Graphics.force_renderer = false
	print("[test] dynamic_resolution: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_scales() -> void:
	var c := DynamicResolution.Controller.new()
	_check("the steps from full", c.scales(), [1.0, 0.86, 0.75, 0.67, 0.6])
	c.base = 0.85
	_check("... from a lower setting, none too close to it", c.scales(), [0.85, 0.75, 0.67, 0.6])
	c.base = 0.7
	_check("... from the low preset's", c.scales(), [0.7, 0.6])
	c.base = 0.5
	_check("... and never under what the player set", c.scales(), [0.5])


func _check_holds() -> void:
	var c := DynamicResolution.Controller.new()
	_run_frames(c, 30.0, 16.7, 9.0)
	_check("frames on time: the setting's scale", c.scale(), 1.0)
	c.sample(400.0, 390.0, BUDGET)
	_run_frames(c, 3.0, 16.7, 9.0)
	_check("one long frame changes nothing", c.scale(), 1.0)
	_run_frames(c, 30.0, 30.0, 8.0)
	_check("a slow processor with an idle card: fewer pixels would not help", c.scale(), 1.0)


## `seconds` of frames of `frame` ms of which the card worked `card`.
func _run_frames(c: DynamicResolution.Controller, seconds: float, frame: float, card: float) -> void:
	var time := 0.0
	while time < seconds:
		c.sample(frame, card, BUDGET)
		time += frame / 1000.0


## Frames until it takes a step, at most `seconds` of them: returns how long that was.
func _until_step(c: DynamicResolution.Controller, seconds: float, frame: float, card: float) -> float:
	var time := 0.0
	var was := c.level
	while time < seconds and c.level == was:
		c.sample(frame, card, BUDGET)
		time += frame / 1000.0
	return time


## A machine whose card takes `full` ms a frame at full resolution, with vsync at 60: returns how often it stepped.
func _play(c: DynamicResolution.Controller, seconds: float, full: float, known: bool = true) -> int:
	var time := 0.0
	var steps := 0
	var was := c.level
	while time < seconds:
		var card := full * c.scale() * c.scale()
		var frame := maxf(card + 0.3, BUDGET)
		c.sample(frame, card if known else 0.0, BUDGET)
		time += frame / 1000.0
		if c.level != was:
			steps += 1
			was = c.level
	return steps


func _check_steps() -> void:
	var c := DynamicResolution.Controller.new()
	_play(c, 2.0, 25.0)
	_check("a card too slow: it has stepped down within two seconds", c.level >= 1, true)
	_play(c, 8.0, 25.0)
	_check("... to where the frames are on time", [c.scale(), 25.0 * c.scale() * c.scale() < BUDGET], [0.75, true])
	_check("... and stays there, but for one try at the larger picture", _play(c, 90.0, 25.0) <= 2, true)
	_play(c, 30.0, 8.0)
	_check("the load gone: back to full", c.scale(), 1.0)
	c.restart()
	_play(c, 20.0, 80.0)
	_check("a hopeless card: down to the floor and no further", c.scale(), 0.6)
	c.restart()
	_play(c, 20.0, 25.0, false)
	_check("a card that does not tell its time steps down by the frames alone", c.level >= 1, true)


func _check_probe() -> void:
	# A card that slows its clock reads long however small the picture: the frames are on time all along.
	var c := DynamicResolution.Controller.new()
	_play(c, 8.0, 25.0)
	var held := c.level
	_run_frames(c, DynamicResolution.PROBE_AFTER * 0.5, BUDGET, 14.5)
	_check("on time but the card reads long: it holds", c.level, held)
	var waited := _until_step(c, DynamicResolution.PROBE_AFTER, BUDGET, 14.5)
	_check("... then tries the next step up", [c.level, waited > 1.0], [held - 1, true])
	_run_frames(c, 2.5, 24.0, 23.0)
	_check("... takes it back if it does not fit", c.level, held)
	_run_frames(c, DynamicResolution.PROBE_AFTER * 1.5, BUDGET, 14.5)
	_check("... and waits longer before trying again", c.level, held)


func _check_viewport() -> void:
	Settings.values = Settings.defaults()
	Graphics.force_renderer = true
	var playing := [true]
	var drs := DynamicResolution.new(func() -> bool: return playing[0])
	add_child(drs)
	await get_tree().process_frame
	_check("off in the high preset", [Settings.values.dynamic_resolution, Graphics.held_scale], [false, 1.0])
	Settings.set_preset("medium")
	_check("on in the medium one", Settings.values.dynamic_resolution, true)
	await get_tree().process_frame
	drs._hold(0.67)
	_check("holding it down scales the 3D picture", is_equal_approx(get_tree().root.scaling_3d_scale, 0.67), true)
	_check("... brought up by an upscaler", get_tree().root.scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR, true)
	_check("... while the interface keeps the window's", get_tree().root.content_scale_factor,
		float(Settings.values.ui_scale))
	Settings.set_value("render_scale", 0.6)
	_check("the setting's own scale is the most", is_equal_approx(get_tree().root.scaling_3d_scale, 0.6), true)
	Settings.set_value("render_scale", 0.85)
	playing[0] = false
	await get_tree().process_frame
	await get_tree().process_frame
	_check("behind the loading screen it lets go", [Graphics.held_scale,
		is_equal_approx(get_tree().root.scaling_3d_scale, 0.85)], [1.0, true])
	Settings.set_preset("high")
	drs.queue_free()
	await get_tree().process_frame
	_check("full resolution again: no upscaler", get_tree().root.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR)


func _check(what: String, got: Variant, want: Variant) -> void:
	var same: bool = got == want
	if typeof(got) == TYPE_FLOAT and typeof(want) == TYPE_FLOAT:
		same = is_equal_approx(got, want)
	if same:
		return
	_failed += 1
	print("[test] FAIL %s: got %s, want %s" % [what, got, want])
