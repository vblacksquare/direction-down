class_name EndingHold
extends Node3D
## Client, looks only: the picture of an ending in which somebody stayed behind to hold (EndingDef "picture": "hold").
## `party`: those who stayed, as RunEnding.party_of gives them, this computer's player first. The level stays as it was
## left; RunEnding hides the players, the enemies and the way off.
## A stand-in until the real picture is made: a camera that creeps past the boss point.

const EYE := Vector3(14.0, 9.0, 34.0)
const CREEP := Vector3(-0.25, 0.05, -0.5)
const LOOK := Vector3(0.0, 8.0, 0.0)

var camera: Camera3D
var party: Array = []
## Without "menu motion" nothing travels.
var calm := false
var _level: Level
var _time := 0.0


func _init(level: Level, p_party: Array) -> void:
	name = "EndingHold"
	_level = level
	party = p_party


func open() -> void:
	if camera == null:
		camera = Camera3D.new()
		add_child(camera)
		camera.far = 2000.0
	camera.make_current()
	advance(0.0, 0.0)


func advance(delta: float, _ending_time: float) -> void:
	if camera == null:
		return
	if not calm:
		_time += delta
	var at := _level.target_center()
	camera.position = at + EYE + CREEP * _time
	camera.look_at(at + LOOK)
