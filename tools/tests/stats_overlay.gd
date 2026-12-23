extends Node
## The overlay of what the game costs (StatsOverlay): the figures of a run of frames, its lines and the hook that adds to
## them. Exits with code 1 if a check fails.
##
## Usage: tools/tests/run_all.sh stats_overlay

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	TranslationServer.set_locale("ru")
	var frames := PackedFloat32Array()
	for n in 198:
		frames.append(10.0)
	frames.append(50.0)
	frames.append(30.0)
	var s := StatsOverlay.summary(frames)
	_check("frames counted", s.frames, 200)
	_check("the average", absf(s.fps - 1000.0 / 10.3) < 0.01, true)
	_check("the median", s.median_fps, 100.0)
	_check("the slowest hundredth: the two long frames", s.low_fps, 25.0)
	_check("the worst", s.worst_ms, 50.0)
	_check("nothing measured, nothing claimed", StatsOverlay.summary(PackedFloat32Array()).fps, 0.0)

	var world := World.new()
	add_child(world)
	world.set_physics_process(false)
	var overlay := StatsOverlay.new(func() -> World: return world)
	add_child(overlay)
	_check("hidden until asked for", overlay.visible, false)
	var key := InputEventKey.new()
	key.keycode = KEY_F3
	key.pressed = true
	overlay._unhandled_key_input(key)
	_check("F3 shows it", overlay.visible, true)
	var plain := overlay.lines(world)
	_check("three lines, in the player's language", [plain.size(), (plain[2] as String).contains("врагов")], [3, true])
	var add := func(ctx: Dictionary) -> void: (ctx.lines as Array).append("a mod's line")
	Hooks.on("client.stats", add)
	_check("a mod adds its own", overlay.lines(world).back(), "a mod's line")
	Hooks.off("client.stats", add)
	print("[test] stats_overlay: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("[test] stats_overlay FAILED: %s: got %s, want %s" % [what, str(got).left(300), str(want).left(300)])
