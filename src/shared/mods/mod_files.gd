class_name ModFiles
extends RefCounted
## The sound, model and picture files of the game and its mods. The game's own files are imported by Godot and loaded
## with load(). A pack built by tools/pack_mod.gd holds a mod's files as they are, which load() cannot read:
## those are read here at run time, once, and kept. Every loader gives null for a missing or broken file; the
## caller reports it.

## path -> what was read from the file as it is, null when it could not be.
static var _audio: Dictionary = {}
static var _textures: Dictionary = {}
static var _scenes: Dictionary = {}


## Forgets what was read from files under `folder`: ModDev, when a mod's files have changed.
static func forget(folder: String) -> void:
	for kept: Dictionary in [_audio, _textures, _scenes]:
		for path: String in kept.keys():
			if path.begins_with(folder + "/"):
				kept.erase(path)


## True when there is something at `path`; whether it can be read shows when it is loaded.
static func exists(path: String) -> bool:
	return FileAccess.file_exists(path) or ResourceLoader.exists(path)


## A sound or a piece of music (.wav, .ogg, .mp3). The caller makes it loop.
static func audio(path: String) -> AudioStream:
	if not _as_is(path):
		return load(path) as AudioStream
	if not _audio.has(path):
		_audio[path] = _read_audio(path)
	return _audio[path]


## A model (.glb or .gltf).
static func scene(path: String) -> PackedScene:
	if not _as_is(path):
		return load(path) as PackedScene
	if not _scenes.has(path):
		_scenes[path] = _read_scene(path)
	return _scenes[path]


## A picture to draw with (.png, .jpg, .webp, .svg).
static func texture(path: String) -> Texture2D:
	if not _as_is(path):
		return load(path) as Texture2D
	if not _textures.has(path):
		var img := image(path)
		if img and not img.is_compressed():
			img.generate_mipmaps()
		_textures[path] = ImageTexture.create_from_image(img) if img else null
	return _textures[path]


## The pixels of a picture, uncompressed. Not kept: the caller keeps what it makes of them.
static func image(path: String) -> Image:
	if not _as_is(path):
		var tex := load(path) as Texture2D
		var imported := tex.get_image() if tex else null
		if imported and imported.is_compressed():
			imported.decompress()
		return imported
	var data := FileAccess.get_file_as_bytes(path)
	if data.is_empty():
		return null
	var img := Image.new()
	var err := OK
	match path.get_extension().to_lower():
		"png": err = img.load_png_from_buffer(data)
		"jpg", "jpeg": err = img.load_jpg_from_buffer(data)
		"webp": err = img.load_webp_from_buffer(data)
		"svg": err = img.load_svg_from_buffer(data)
		_: return Image.load_from_file(path)
	return img if err == OK and not img.is_empty() else null


## Whether load() reads the file (Godot's import of it), so that ResourceLoader may fetch it on a thread.
static func is_imported(path: String) -> bool:
	return not _as_is(path)


## True when the file is to be read as it is: a mod's pack carries the file itself (also when it replaces an
## imported file of the game, or has a .import left by the editor without what was imported), or Godot has no
## import of it.
static func _as_is(path: String) -> bool:
	var plain := path.simplify_path()
	for info: ModInfo in Mods.loaded:
		var pack: PckReader = Mods.packs.get(info.id)
		if pack and pack.files.has(plain):
			return true
	return not ResourceLoader.exists(path)


static func _read_audio(path: String) -> AudioStream:
	var data := FileAccess.get_file_as_bytes(path)
	if data.is_empty():
		return null
	match path.get_extension().to_lower():
		"wav": return AudioStreamWAV.load_from_buffer(data)
		"ogg": return AudioStreamOggVorbis.load_from_buffer(data)
		"mp3": return AudioStreamMP3.load_from_buffer(data)
	return null


static func _read_scene(path: String) -> PackedScene:
	var data := FileAccess.get_file_as_bytes(path)
	if data.is_empty() or path.get_extension().to_lower() not in ["glb", "gltf"]:
		return null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_buffer(data, path.get_base_dir(), state) != OK:
		return null
	var root := document.generate_scene(state)
	if root == null:
		return null
	# As Godot's import does: the root takes the file's name, and textures get mipmaps.
	root.name = path.get_file().get_basename()
	_add_mipmaps(root)
	for node: Node in root.find_children("*", "", true, false):
		node.owner = root
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.free()
	return packed if err == OK else null


static func _add_mipmaps(root: Node) -> void:
	var made: Dictionary = {}  # texture -> its copy with mipmaps
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count() if mi.mesh else 0:
			var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if mat == null:
				continue
			for slot in BaseMaterial3D.TEXTURE_MAX:
				var tex := mat.get_texture(slot) as ImageTexture
				if tex == null:
					continue
				if not made.has(tex):
					var img := tex.get_image()
					if img == null or img.is_compressed() or img.has_mipmaps():
						made[tex] = tex
					else:
						img.generate_mipmaps(slot == BaseMaterial3D.TEXTURE_NORMAL)
						made[tex] = ImageTexture.create_from_image(img)
				mat.set_texture(slot, made[tex])
