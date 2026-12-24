extends Node
## The graphics preset of the first start: by the adapter's name and kind, and only while no settings are saved.
## Works on its own file in user://, deleted at the end.
##
## Usage: tools/tests/run_all.sh machine_preset

const INTEGRATED := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
const DISCRETE := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
const CASES := [
	["NVIDIA GeForce RTX 4070", DISCRETE, "high"],
	["NVIDIA GeForce RTX 3050 Laptop GPU", DISCRETE, "medium"],
	["NVIDIA GeForce GTX 1050 Ti", DISCRETE, "medium"],
	["NVIDIA GeForce GTX 1060 6GB", DISCRETE, "medium"],
	["NVIDIA GeForce GTX 1660 SUPER", DISCRETE, "high"],
	["NVIDIA GeForce GTX 1650", DISCRETE, "medium"],
	["NVIDIA GeForce GT 1030", DISCRETE, "low"],
	["NVIDIA GeForce MX450", DISCRETE, "low"],
	["AMD Radeon RX 6700 XT", DISCRETE, "high"],
	["AMD Radeon RX 580 Series", DISCRETE, "medium"],
	["AMD Radeon(TM) Graphics", INTEGRATED, "low"],
	["AMD Radeon 780M Graphics", INTEGRATED, "medium"],
	["Intel(R) UHD Graphics 630", INTEGRATED, "low"],
	["Intel(R) Iris(R) Xe Graphics", INTEGRATED, "low"],
	["Intel(R) Arc(TM) A770 Graphics", DISCRETE, "high"],
	["Apple M1", INTEGRATED, "medium"],
	["Apple M2", INTEGRATED, "medium"],
	["Apple M3 Pro", INTEGRATED, "high"],
	["Apple M5 Max", INTEGRATED, "high"],
	["llvmpipe (LLVM 15.0.7, 256 bits)", RenderingDevice.DEVICE_TYPE_CPU, "low"],
	["Parallels Display Adapter", RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU, "low"],
	["Some Card Of 2031", DISCRETE, "medium"],
	["Some Chip Of 2031", INTEGRATED, "low"],
]

var _path := "user://test_machine_%d.cfg" % OS.get_process_id()
var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for case: Array in CASES:
		_check(case[0], MachinePreset.preset_for(case[0], case[1]), case[2])
	_check("the OpenGL renderer: the light one", MachinePreset.preset_for("NVIDIA GeForce RTX 4070", DISCRETE,
		"gl_compatibility"), "low")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	Graphics.force_renderer = false
	Settings.load_file(_path)
	_check("without a picture nothing is chosen", Graphics.preset_of(Settings.values), "high")

	Graphics.force_renderer = true
	Settings.load_file(_path)
	_check("no settings saved: the machine's preset", Graphics.preset_of(Settings.values), MachinePreset.detect())
	_check("... and nothing is written for it", FileAccess.file_exists(_path), false)
	Settings.set_preset("low")
	Settings.set_value("grass_density", 0.9)
	Settings.save()
	Settings.load_file(_path)
	_check("saved settings are never changed", [Settings.values.grass_density,
		Settings.values.render_scale], [0.9, Graphics.preset_values("low").render_scale])

	# A file from before dynamic resolution: it stays off and the preset still shows.
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", 2)
	var medium := Graphics.preset_values("medium")
	for name: String in medium:
		if name != "dynamic_resolution":
			cfg.set_value("graphics", name, medium[name])
	cfg.save(_path)
	Settings.load_file(_path)
	_check("an older file keeps dynamic resolution off", Settings.values.dynamic_resolution, false)
	_check("... and shows its preset", Graphics.preset_of(Settings.values), "medium")

	# A file that cannot be read is still the player's: nothing is chosen over it.
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string("[[[ not a settings file")
	file.close()
	Settings.load_file(_path)
	_check("a broken file: the defaults, as before", Graphics.preset_of(Settings.values), "high")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	Graphics.force_renderer = false
	print("[test] machine_preset: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("[test] FAIL %s: got %s, want %s" % [what, got, want])
