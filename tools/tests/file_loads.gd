extends Node
## Files read in the background: one worker thread is always left out of it, whoever asks and however much, and what
## is asked for is given back. (With every thread at a file, each waits for a shader the others should compile, and the
## game hangs: that needs a renderer, see tools/tests/join_threads.sh.)
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/file_loads.gd

var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var threads := int(ProjectSettings.get_setting_with_override(&"threading/worker_pool/max_threads"))
	_check("one thread less than the engine has", FileLoads.most(),
		(threads if threads > 0 else OS.get_processor_count()) - 1)
	var paths := _files()
	_check("there are files to read", paths.size() >= 8, true)
	for room in [1, 2]:
		await _read(paths, room)
	_on_main_thread(paths)
	_twice(paths[0])
	_dropped(paths)
	FileLoads.room = -1
	print("file_loads: %s" % ("ok" if _failed == 0 else "%d checks FAILED" % _failed))
	get_tree().quit(1 if _failed else 0)


## Models nobody holds, so that they are really read.
func _files() -> Array[String]:
	var out: Array[String] = []
	for file in ResourceLoader.list_directory("res://mods/core/models"):
		var path := "res://mods/core/models/" + file
		if file.ends_with(".glb") and not ResourceLoader.has_cached(path) and out.size() < 10:
			out.append(path)
	return out


func _read(paths: Array[String], room: int) -> void:
	FileLoads.room = room
	for path in paths:
		FileLoads.ask(path)
	var most := 0
	var got := 0
	var left := paths.duplicate()
	while not left.is_empty():
		var at_work := left.filter(func(path: String) -> bool:
			return ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS).size()
		most = maxi(most, at_work)
		for path: String in left.duplicate():
			if not FileLoads.busy(path):
				got += 1 if FileLoads.take(path) is PackedScene else 0
				left.erase(path)
		await get_tree().process_frame
	_check("room for %d: never more at once" % room, most <= room, true)
	_check("... and all of them are read", got, paths.size())
	_check("... nothing is left behind", _left_behind(), [0, 0])


func _on_main_thread(paths: Array[String]) -> void:
	FileLoads.room = 0
	FileLoads.ask(paths[1])
	_check("no thread to spare: nobody waits for it", FileLoads.busy(paths[1]), false)
	_check("... it is not given to the loader threads", ResourceLoader.load_threaded_get_status(paths[1]),
		ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	_check("... and is read when it is taken", FileLoads.take(paths[1]) is PackedScene, true)
	_check("... nothing is left behind", _left_behind(), [0, 0])


func _twice(path: String) -> void:
	for room in [0, 1]:
		FileLoads.room = room
		FileLoads.ask(path)
		FileLoads.ask(path)
		var first := FileLoads.take(path)
		_check("asked for twice, room for %d: both get it" % room, first != null and FileLoads.take(path) == first, true)
		_check("... nothing is left behind", _left_behind(), [0, 0])
		_check("... not at the loader's either", ResourceLoader.load_threaded_get_status(path),
			ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)


func _dropped(paths: Array[String]) -> void:
	FileLoads.room = 1
	for path in paths:
		FileLoads.ask(path)
	_check("one is begun, the others wait", _left_behind(), [paths.size() - 1, 1])
	for path in paths:
		FileLoads.drop(path)
	_check("dropped: nothing is left behind", _left_behind(), [0, 0])
	FileLoads.drop(paths[0])
	_check("dropped once more: nothing happens", _left_behind(), [0, 0])


func _left_behind() -> Array:
	return [FileLoads._waiting.size(), FileLoads._begun.size()]


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("FAILED %s: got %s, want %s" % [what, got, want])
