extends Node
## Aboard the ship the planet left behind is not heard: in a storm the weather's loop and what thunder is rolling die
## away and no thunder is started, the tide's horn does not blow, on a flight and on the way home, and all of it runs again once the party is
## on a planet. The place's own layers are checked in tools/tests/soundscape.gd. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ship_quiet.gd

const FRAME := 0.1

var _world: World
var _view: WeatherView
var _time := 0.0
var _strokes := 0
var _failed := 0


func _ready() -> void:
	InputSetup.apply()
	Mods.load_all("client")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("level.rules", func(ctx: Dictionary) -> void:
		ctx.rules.merge({"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}, true))
	Hooks.on("weather.strike", func(_ctx: Dictionary) -> void: _strokes += 1)
	WeatherClock.fixed = "storm"
	Sfx.enabled = true
	_run()


func _run() -> void:
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	await get_tree().process_frame
	_view = _weather()

	_check("on a planet it is heard", _world.planet_left(), false)
	_pass(60.0)
	_check("... at full, with strokes", [_view.heard, _strokes > 0], [1.0, true])
	var fall: WeatherFall = _view._falls["storm"]
	_check("... its loop from all round, not from a point", fall._sound != null, true)
	_check("... at full", is_equal_approx(fall._sound.volume_linear, fall._loud), true)
	_view._clap("thunder", 0.0)
	_check("... and thunder", _view._claps.size() > 0, true)

	_world.journey.go_on()
	_check("aboard the planet is left", _world.planet_left(), true)
	_view._thunder.append({"time": _time + 0.3, "sound": "thunder", "volume": 0.0})
	var rolling := _view._claps.size()
	var struck := _strokes
	_pass(0.5)
	_check("... it is dying away, not cut", [_view.heard > 0.0, _view.heard < 1.0], [true, true])
	_pass(60.0)
	_check("... gone in a second or so", [_view.heard, fall._sound.volume_linear], [0.0, 0.0])
	_check("... no stroke is made", _strokes, struck)
	_check("... no thunder is started, none is waiting", [_view._claps.size() <= rolling, _view._thunder.size()],
		[true, 0])
	_check("... what was rolling is silent", _view._claps.all(func(c: Dictionary) -> bool:
		return not is_instance_valid(c.player) or c.player.volume_linear == 0.0), true)

	var joined := _weather()
	joined.advance(_time, FRAME, Vector3.ZERO, true)
	_check("who joins aboard never hears it", joined.heard, 0.0)
	joined.free()

	_world.flight.reset()
	_check("on the next planet it is heard again", _world.planet_left(), false)
	struck = _strokes
	_pass(60.0)
	_check("... at full, with strokes", [_view.heard, _strokes > struck], [1.0, true])
	_check("... and the loop", is_equal_approx(fall._sound.volume_linear, fall._loud), true)

	_world.loading_level = true
	_check("while the next planet is being built it is not", _world.planet_left(), true)
	_world.loading_level = false

	_check_endings()
	_check_tide()
	WeatherClock.fixed = WeatherClock.NONE
	Sfx.enabled = false
	print("[test] ship_quiet: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The way home is told aboard; an ending over the fallen stays on the planet.
func _check_endings() -> void:
	var ending := RunEnding.new()
	_world.ending = ending
	_check("an ending on the planet leaves it heard", _world.planet_left(), false)
	ending.picture = EndingShip.new(_world.level, [], "")
	_check("the way home does not, from its first frame", _world.planet_left(), true)
	_world.ending = null
	ending.picture.free()
	ending.free()


func _check_tide() -> void:
	var view := TideView.new()
	add_child(view)
	view.setup(LevelTide.new(_world.level, TideClock.new(7, 0.0, {}), 0.0), StandardMaterial3D.new())
	view.advance(FRAME, true)
	view._announce(TideClock.WARNING)
	_check("aboard the tide is not called", [view._horn, view.words()], [null, ""])
	view.advance(FRAME, false)
	view._announce(TideClock.WARNING)
	_check("... on the planet it is", view._horn != null, true)
	view.free()


## A weather view on the level as a client has it.
func _weather() -> WeatherView:
	var view := WeatherView.new()
	view.setup(_world.level, _world.level.air)
	_world.level.add_child(view)
	return view


## Frames of a client, `seconds` of the run.
func _pass(seconds: float) -> void:
	_world.level._weather_view = _view
	for i in roundi(seconds / FRAME):
		_time += FRAME
		_world.level.update_local(Vector3.ZERO, FRAME, _time, _world.planet_left())


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
