extends Node
## Beside a soak run's bot client: leaves the server with a goodbye once the file --soak-leave names is there.

var _path := ""
var _wait := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--soak-leave="):
			_path = a.get_slice("=", 1)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _path == "":
		return
	_wait = 0.25
	if FileAccess.file_exists(_path):
		# Net is an autoload: reached by its path, as this script is compiled before there are any.
		get_node("/root/Net").disconnect_from_server()
		get_tree().quit()
