class_name FileLoads
extends RefCounted
## Reads the game's own files on Godot's loader threads, a few at a time. Everybody who reads files in the background
## asks here and not ResourceLoader.
##
## A file is read by a worker thread of the engine (WorkerThreadPool). When a material comes with it, that thread has the
## shader compiled by the other worker threads and stands still until they have done it. With as many files asked for as
## there are threads, all of them stand waiting for a free one, and the main thread behind them: the game hangs for ever.
## A computer of two cores did so at every join, one of four at every second. So one worker thread is always left out.

## Most files read at once; -1: one less than the engine has worker threads. With none to spare (0) a file is read on
## the main thread when it is taken. Tests set it.
static var room := -1
## Not begun yet, the oldest first: path -> how often it was asked for.
static var _waiting: Dictionary[String, int] = {}
## Given to the loader threads and not known to be read yet.
static var _begun: Array[String] = []


## Begins to read a file, or lets it wait for its turn. It has to be taken, or dropped, once for every time asked.
static func ask(path: String) -> void:
	if _waiting.has(path):
		_waiting[path] += 1
	elif path in _begun:
		ResourceLoader.load_threaded_request(path)
	else:
		_waiting[path] = 1
		_go_on()


## Whether it is still being read or waits for that. To be asked every frame: that is what lets the next ones begin.
static func busy(path: String) -> bool:
	_go_on()
	if _waiting.has(path):
		return most() > 0
	return ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS


## The file, or null if it cannot be read. Waits for it if it is still `busy`.
static func take(path: String) -> Resource:
	if _forget(path) or ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return load(path)
	var got := ResourceLoader.load_threaded_get(path)
	_begun.erase(path)
	return got


## Nobody wants it any more. One that a thread is at is waited for.
static func drop(path: String) -> void:
	if not _forget(path) and ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		take(path)


static func most() -> int:
	if room >= 0:
		return room
	var threads := int(ProjectSettings.get_setting_with_override(&"threading/worker_pool/max_threads"))
	return (threads if threads > 0 else OS.get_processor_count()) - 1


## Takes one asking for a file that has not begun back. False: it has begun.
static func _forget(path: String) -> bool:
	if not _waiting.has(path):
		return false
	_waiting[path] -= 1
	if _waiting[path] == 0:
		_waiting.erase(path)
	return true


static func _go_on() -> void:
	if _waiting.is_empty():
		return
	for i in range(_begun.size() - 1, -1, -1):
		if ResourceLoader.load_threaded_get_status(_begun[i]) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_begun.remove_at(i)
	while not _waiting.is_empty() and _begun.size() < most():
		var path: String = _waiting.keys()[0]
		for _time in _waiting[path]:
			ResourceLoader.load_threaded_request(path)
		_waiting.erase(path)
		_begun.append(path)
