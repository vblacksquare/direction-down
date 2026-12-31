extends Node
## The side of the screen the mark of the dock takes (EvacuationMarker.place): a place behind the camera is at the left
## or the right edge, on the side of the shorter turn, never at the top or the bottom middle, at any pitch. Exits with
## code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/dock_mark.gd

const SCREEN := Vector2(1152.0, 648.0)
## South of the camera, the way the dock lies from the boss point. Yaw 0 looks north, away from it.
const DOCK := Vector3(0.0, 3.0, 280.0)
const PITCHES := [-60.0, -20.0, 0.0, 20.0, 60.0]

var _camera: Camera3D
var _frames := 0
var _failed := 0


func _ready() -> void:
	get_viewport().size = Vector2i(SCREEN)
	_camera = Camera3D.new()
	_camera.fov = 75.0
	add_child(_camera)
	_camera.make_current()


func _process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	# Turned away from it: yaw in degrees, the side the shorter turn is on (0: either).
	for behind: Array in [[0.0, 0], [5.0, -1], [-5.0, 1], [45.0, -1], [-45.0, 1], [89.0, -1], [90.0, -1], [270.0, 1]]:
		for pitch: float in PITCHES:
			_check_behind(behind[0], behind[1], pitch)
	# Turned towards it: it is on the half of the screen it lies on.
	for ahead: Array in [[135.0, -1], [225.0, 1]]:
		for pitch: float in PITCHES:
			var spot := _spot(ahead[0], pitch)
			_check("yaw %.0f pitch %.0f: ahead, on its own half" % [ahead[0], pitch],
				signf(spot.point.x - SCREEN.x * 0.5), float(ahead[1]))
	# Ahead, but over or under the screen by the pitch: an arrow that way, clear of the panels.
	for turned: float in [135.0, 180.0, 225.0]:
		for tilt: Array in [[-35.0, Vector2.UP, EvacuationMarker.BAND], [35.0, Vector2.DOWN,
				SCREEN.y - EvacuationMarker.BAND]]:
			var spot := _spot(turned, tilt[0])
			_check("yaw %.0f pitch %.0f: ahead but off the screen, clear of the panels" % [turned, tilt[0]], [spot.off,
				spot.way, spot.point.y, spot.point.x > SCREEN.x * EvacuationMarker.BAND_FROM - 1.0
				and spot.point.x < SCREEN.x * EvacuationMarker.BAND_TO + 1.0], [true, tilt[1], tilt[2], true])
	var straight := _spot(180.0, 0.0)
	_check("looked at, the mark is over the place itself", [straight.off,
		straight.point.distance_to(_camera.unproject_position(DOCK)) < 1.0], [false, true])
	print("[test] dock_mark: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_behind(yaw: float, side: int, pitch: float) -> void:
	var spot := _spot(yaw, pitch)
	var on := 1 if spot.point.x > SCREEN.x * 0.5 else -1
	var edge := SCREEN.x - EvacuationMarker.EDGE if on > 0 else EvacuationMarker.EDGE
	_check("yaw %.0f pitch %.0f: behind, at a side edge with its arrow that way" % [yaw, pitch], [spot.off,
		is_equal_approx(spot.point.x, edge), spot.way, spot.point.y > 200.0 and spot.point.y < 450.0],
		[true, true, Vector2(on, 0.0), true])
	if side != 0:
		_check("yaw %.0f pitch %.0f: ... on the side of the shorter turn" % [yaw, pitch], on, side)


func _spot(yaw: float, pitch: float) -> Dictionary:
	_camera.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0.0)),
		Vector3(0.0, 3.0, 0.0))
	return EvacuationMarker.place(_camera, DOCK, SCREEN)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		print("FAILED %s (got %s, want %s)" % [what, got, want])
		_failed += 1
