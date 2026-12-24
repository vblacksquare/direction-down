class_name MachinePreset
## Client: the graphics preset a machine starts with, chosen by its graphics adapter, only while the player has no
## saved settings (Settings.load_file). It errs on the side of the lighter one: the low and the medium presets also hold
## the frame rate by the resolution (DynamicResolution), so a wrong guess costs sharpness, not smoothness.

## Parts of an adapter's name (lower case) -> preset; the first that fits wins, so the narrower come first.
const BY_NAME := [
	# NVIDIA.
	["rtx 2050", "medium"], ["rtx 3050", "medium"], ["rtx", "high"], ["quadro rtx", "high"],
	["gtx 1660", "high"], ["gtx 16", "medium"], ["gtx 1080", "high"], ["gtx 1070", "high"], ["gtx 1060", "medium"],
	["gtx 1050", "medium"], ["gtx 9", "medium"], ["geforce mx", "low"], ["geforce gt ", "low"], ["gtx 7", "low"],
	["gtx 6", "low"],
	# AMD. The mobile and integrated ones carry no series number with them.
	["radeon rx 460", "low"], ["radeon rx 550", "low"], ["radeon rx 560", "low"], ["radeon rx 4", "medium"],
	["radeon rx 580", "medium"], ["radeon rx 570", "medium"], ["radeon rx 590", "medium"], ["radeon rx", "high"],
	["radeon 890m", "medium"], ["radeon 880m", "medium"], ["radeon 780m", "medium"], ["radeon 680m", "medium"],
	["radeon(tm) graphics", "low"], ["vega 3", "low"], ["vega 6", "low"], ["vega 8", "low"], ["vega 11", "low"],
	# Intel.
	["arc a3", "low"], ["arc a5", "medium"], ["arc a7", "high"], ["arc b5", "high"], ["arc(tm) a3", "low"],
	["arc(tm) a5", "medium"], ["arc(tm) a7", "high"], ["arc(tm) b5", "high"], ["arc", "medium"], ["uhd graphics", "low"],
	["hd graphics", "low"], ["iris", "low"],
]


## The preset for the adapter that draws now.
static func detect() -> String:
	return preset_for(RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_type(),
		RenderingServer.get_current_rendering_method())


## name and type as RenderingServer tells them, method as the running rendering method.
static func preset_for(adapter: String, type: int, method: String = "forward_plus") -> String:
	if type == RenderingDevice.DEVICE_TYPE_CPU or type == RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU \
			or method == "gl_compatibility":
		return "low"
	var name := adapter.to_lower()
	if name.begins_with("apple "):
		return _apple(name)
	for entry: Array in BY_NAME:
		if name.contains(entry[0]):
			return entry[1]
	# An adapter this list does not know.
	return "low" if type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else "medium"


## "apple m1", "apple m3 pro": the chips with a suffix have at least twice the graphics cores of the plain ones.
static func _apple(name: String) -> String:
	for suffix: String in [" pro", " max", " ultra"]:
		if name.ends_with(suffix):
			return "high"
	return "medium"
