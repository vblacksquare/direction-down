class_name ModResourceLoader
extends ResourceFormatLoader
## Makes load(), preload() and the scenes and resources of a mod read its pictures, fonts, models and sounds: files a
## pack holds as they are, which Godot has no import of (ModFiles reads them). Files the game imported keep Godot's own
## way. Boot adds it before any script of a mod compiles, so it may name no other class of the game.

const EXTENSIONS := {
	"png": "ImageTexture", "jpg": "ImageTexture", "jpeg": "ImageTexture", "webp": "ImageTexture",
	"svg": "ImageTexture", "ttf": "FontFile", "otf": "FontFile", "woff": "FontFile", "woff2": "FontFile",
	"glb": "PackedScene", "gltf": "PackedScene", "wav": "AudioStreamWAV", "ogg": "AudioStreamOggVorbis",
	"mp3": "AudioStreamMP3",
}
const FILES := "res://src/shared/mods/mod_files.gd"

static var _loader: ModResourceLoader
## Every file of every mounted pack: these are there as they are, whatever the game imported at the same path.
static var _packed: Dictionary = {}
## Folders whose unimported files are ours.
static var _roots: PackedStringArray = []


## Registers the loader, once, and takes in the packs of `found`.
static func start(found: ModSet) -> void:
	_packed.clear()
	_roots = PackedStringArray(["res://mods/"])
	for info: ModInfo in found.running:
		if found.packs.has(info.id) and info.pack_path != "":
			add_pack(found.packs[info.id])
		if info.source != "":
			# Scripts run from the source folder itself (--check-mod) preload files next to them.
			_roots.append(info.source + "/")
			_roots.append(ProjectSettings.localize_path(info.source) + "/")
	if _loader == null:
		_loader = ModResourceLoader.new()
		ResourceLoader.add_resource_format_loader(_loader, true)


static func add_pack(pack: PckReader) -> void:
	if pack:
		for path: String in pack.files:
			_packed[path] = true


static func in_a_pack(path: String) -> bool:
	return _packed.has(path)


func _get_recognized_extensions() -> PackedStringArray:
	return PackedStringArray(EXTENSIONS.keys())


func _recognize_path(path: String, _type: StringName) -> bool:
	if not EXTENSIONS.has(path.get_extension().to_lower()):
		return false
	var ours := false
	for root in _roots:
		if path.begins_with(root):
			ours = true
			break
	# The game's imported files have a .import next to them; a mod's own copy of one is in a pack.
	return ours and (_packed.has(path) or not FileAccess.file_exists(path + ".import")) and FileAccess.file_exists(path)


func _handles_type(_type: StringName) -> bool:
	return true


func _get_resource_type(path: String) -> String:
	return EXTENSIONS.get(path.get_extension().to_lower(), "") if _recognize_path(path, &"") else ""


func _exists(path: String) -> bool:
	return _recognize_path(path, &"")


func _load(path: String, _original_path: String, _use_sub_threads: bool, _cache_mode: int) -> Variant:
	var files: GDScript = load(FILES)
	var made: Resource = files.read(path)
	return made if made else ERR_FILE_CORRUPT
