extends ResourceFormatLoader
## Writes down every file load() reads anew (Perf.read), and on which thread: it is asked first, never takes one, and
## the loaders after it go on as before. What the game reads by itself it reports to Perf.read on its own.
## For tests: preload("res://tools/tests/lib/load_spy.gd").install()

static var _installed: ResourceFormatLoader


static func install() -> void:
	if _installed:
		return
	_installed = new()
	ResourceLoader.add_resource_format_loader(_installed, true)


func _recognize_path(path: String, _type: StringName) -> bool:
	Perf.read(path)
	return false
