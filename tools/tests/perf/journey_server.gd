extends Node
## The server of journey.gd: the game's own server, which also notes when its process was not being run
## (tools/tests/lib/heartbeat.gd) and does what no console command does, gather everybody in the landing zone or have
## them vote to fly home. The profile leaves the order in user:// (both run in the same folder).

const Heartbeat := preload("res://tools/tests/lib/heartbeat.gd")
const ORDERS := "user://journey_orders"
const STALLS := "user://journey_server_stalls"
## Seconds before run.gd gives up on it: longer than the profile.
const TIME_LIMIT := 2400.0

var _main: Node
var _heart := Heartbeat.new()
var _since := 0.0


func _ready() -> void:
	_main = load("res://src/main.tscn").instantiate()
	_main.name = "Main"
	get_tree().root.add_child.call_deferred(_main)
	FileAccess.open(STALLS, FileAccess.WRITE).close()
	_heart.start()


func _exit_tree() -> void:
	_heart.stop()


func _process(delta: float) -> void:
	_since += delta
	if _since < 0.5:
		return
	_since = 0.0
	var stalls := _heart.take()
	if stalls.is_empty():
		return
	# The server is killed at the end, not quit: each is written as it comes.
	var file := FileAccess.open(STALLS, FileAccess.READ_WRITE)
	file.seek_end()
	for stall: Array in stalls:
		file.store_line("%.3f %.1f" % stall)


func _physics_process(_delta: float) -> void:
	if not FileAccess.file_exists(ORDERS):
		return
	var order := FileAccess.get_file_as_string(ORDERS)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ORDERS))
	var world: World = _main.get("world")
	if world == null:
		return
	var zone: Dictionary = world.evacuation.state()
	for p: Player in world.players.values():
		match order:
			"gather":
				if zone.stage in ["open", "leaving"]:
					p.teleport((zone.center as Vector3) + Vector3(randf_range(-2.0, 2.0), 1.0, randf_range(-2.0, 2.0)))
			"home":
				world.evacuation.homeward[p.peer_id] = true
