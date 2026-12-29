extends Node
## The logo at the start (LogoIntro): it begins as the picture the engine shows while the program loads, waits with its
## mouth shut until frames come in time, says once that it leaves, goes by itself, and at once on a key, which the
## screen behind does not hear. The lips of its mark meet in one point at every opening.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/logo.gd

var _failed := 0
var _left := 0
var _heard := 0


func _ready() -> void:
	_run.call_deferred()


func _unhandled_input(_event: InputEvent) -> void:
	_heard += 1


func _run() -> void:
	_check("nobody to see it here", LogoIntro.wanted(), false)
	var splash := str(ProjectSettings.get_setting("application/boot_splash/image"))
	_check("the engine's picture is there", splash != "" and ResourceLoader.exists(splash), true)
	var back: Color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	_check("... on the same colour", back.is_equal_approx(UiStyle.ink), true)
	for open: float in [LogoMark.CLENCHED - 8.0, LogoMark.CLENCHED, -50.0, 0.0, 95.0]:
		_check("the lips meet at %s" % open, LogoMark.jaw_shape(open)[0], LogoMark.LIP[0])
		_check("the mouth is one piece at %s" % open,
			Geometry2D.triangulate_polygon(LogoMark.mouth_shape(open)).is_empty(), false)

	var logo := _open()
	logo._pose()
	_check("begins with the teeth clenched", logo.mark.jaw, LogoMark.CLENCHED)
	_check("... the eyes shut", [logo.mark.big_eye, logo.mark.small_eye], [0.0, 0.0])
	_check("... without the name", [logo.title.upper, logo.title.lower], [0.0, 0.0])
	logo.time = LogoIntro.LEAVES
	logo._pose()
	_check("the whole logo before it leaves", [logo.mark.jaw, logo.mark.big_eye, logo.mark.small_eye, logo.title.upper,
		logo.title.lower], [0.0, 1.0, 1.0, 1.0, 1.0])
	_check("... upright", [logo.mark.scale, logo.mark.rotation], [Vector2.ONE, 0.0])
	logo.time = 0.0
	logo._process(10.0)
	_check("a long frame does not swallow it", logo.time, LogoIntro.MAX_STEP)
	_check("not leaving yet", _left, 0)
	while not logo.is_queued_for_deletion() and logo.time < 60.0:
		logo._process(1.0 / 60.0)
	_check("goes by itself", logo.is_queued_for_deletion(), true)
	_check("... having said so once", _left, 1)
	await get_tree().process_frame

	_left = 0
	logo = _open()
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	get_viewport().push_input(key)
	_check("a key ends it", logo.time, LogoIntro.LEAVES)
	_check("... unheard behind it", _heard, 0)
	logo._process(1.0 / 60.0)
	_check("... it leaves", _left, 1)
	logo.free()

	await get_tree().process_frame
	_waiting()

	logo = _open(true)
	for i in 40:
		logo._process(1.0 / 60.0)
	_check("without movement it does not wait", logo.idled, 0.0)
	logo.time = 0.0
	logo._pose()
	_check("without movement: the finished logo", [logo.mark.jaw, logo.mark.big_eye, logo.title.lower], [0.0, 1.0, 1.0])
	logo.free()
	print("[test] logo: %s" % ("all checks passed" if _failed == 0 else "%d FAILED" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _waiting() -> void:
	# Slow frames: the screen behind is not ready.
	var logo := _open()
	for i in 60:
		logo._process(0.2)
	_check("waits", [logo.time, logo.released], [LogoIntro.HOLD, false])
	var lowest := 0.0
	var highest := LogoMark.CLENCHED
	while logo.idled < LogoIntro.IDLE_MOST - 0.5:
		logo._process(0.2)
		lowest = minf(lowest, logo.mark.jaw)
		highest = maxf(highest, logo.mark.jaw)
	_check("... with its mouth all but shut", [lowest >= LogoMark.CLENCHED, highest < LogoMark.CLENCHED + 20.0], [true, true])
	_check("... and breathing", highest > LogoMark.CLENCHED + 15.0, true)
	for i in 20:
		logo._process(0.2)
	_check("... but not for ever", logo.released, true)
	logo.free()

	logo = _open()
	while not logo.released and logo.idled < 60.0:
		logo._process(1.0 / 60.0)
	_check("in time: one breath is enough", absf(logo.idled - LogoIntro.IDLE_LEAST) < 0.05, true)
	logo.free()

	logo = _open()
	logo.time = LogoIntro.HOLD
	var first := _face(logo, 0.7)
	_check("the wait comes round", _same(_face(logo, 0.7 + LogoIntro.IDLE_LOOP), first), true)
	_check("... from the face it began with", _same(_face(logo, 0.0),
		PackedFloat32Array([LogoMark.CLENCHED, 0.0, 1.0, 1.0, 1.0])), true)
	logo.free()

	logo = _open()
	for i in 40:
		logo._process(1.0 / 60.0)
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	get_viewport().push_input(key)
	logo._process(1.0 / 60.0)
	_check("a key ends the wait too", logo.time > LogoIntro.LEAVES, true)
	logo.free()


func _face(logo: LogoIntro, idled: float) -> PackedFloat32Array:
	logo.idled = idled
	logo._pose()
	return PackedFloat32Array([logo.mark.jaw, logo.mark.look.x, logo.mark.big_eye, logo.mark.small_eye, logo.mark.scale.x])


static func _same(a: PackedFloat32Array, b: PackedFloat32Array) -> bool:
	for i in a.size():
		if not is_equal_approx(a[i], b[i]):
			return false
	return a.size() == b.size()


func _open(still := false) -> LogoIntro:
	var logo := LogoIntro.new()
	logo.still = still
	logo.set_process(false)
	logo.leaving.connect(func() -> void: _left += 1)
	add_child(logo)
	return logo


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	printerr("[test] FAILED %s: got %s, want %s" % [what, got, want])
