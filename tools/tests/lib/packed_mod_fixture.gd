extends RefCounted
## Makes a mod folder with one asset of every kind, generated here (the .ogg is a copy of the game's: there is
## no Ogg encoder), with missing and broken files among them, and packs it with tools/pack_mod.gd. Used by
## tools/tests/packed_mod.gd and, for a match, by hand: see make().

const ID := "packed"
## Seconds of the generated .wav files.
const WAV_LENGTH := 0.25
## The albedo of the mod's grass set.
const GRASS := Color(0.8, 0.1, 0.6)
## A sound of the base game the mod replaces through overrides/.
const REPLACED := "sounds/effects/armor_break_01.wav"
const OGG := "res://mods/core/sounds/music/menu.ogg"


## Writes the mod into `work`/src and packs it into `work`/mods/packed.pck. Returns that mods folder, "" if
## the packer failed. For a match by hand, run it and pass --mods-dir=<that folder> to server and clients.
static func make(work: String) -> String:
	var src := work.path_join("src")
	for folder in ["sounds", "music", "models", "level", "lang", "overrides/mods/core/" + REPLACED.get_base_dir()]:
		DirAccess.make_dir_recursive_absolute(src.path_join(folder))
	_text(src.path_join("mod.json"), JSON.stringify({"id": ID, "version": "1.0.0", "api": ModApi.VERSION, "side": "both"}))
	_text(src.path_join("main.gd"), _script())
	_wav(src.path_join("sounds/beep.wav"))
	_wav(src.path_join("sounds/ring.wav"))
	_wav(src.path_join("music/b.wav"))
	_wav(src.path_join("overrides/mods/core/" + REPLACED))
	# What the editor leaves next to a file it imported; the imported data itself is never packed.
	_text(src.path_join("sounds/beep.wav.import"),
		'[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\npath="res://.godot/imported/nothing.sample"\n')
	for name in ["sounds/hum.ogg", "music/a.ogg"]:
		_bytes(src.path_join(name), FileAccess.get_file_as_bytes(OGG))
	_bytes(src.path_join("sounds/click.mp3"), _silent_mp3())
	for name in ["sounds/broken.wav", "music/broken.ogg", "models/broken.glb", "level/broken.glb", "level/broken.png"]:
		_text(src.path_join(name), "not what the name says")
	_model(src.path_join("models/piece.glb"), 3.0)
	_model(src.path_join("level/scatter.glb"), 0.4)
	_model(src.path_join("level/vista.glb"), 60.0)
	_picture(src.path_join("level/grass.png"), GRASS)
	_picture(src.path_join("level/water.png"), Color(0.5, 0.5, 1.0))
	_text(src.path_join("level/scatter.json"),
		JSON.stringify({"flower": ["scatter.glb"], "bush": ["broken.glb"], "pebble": ["nothing.glb"]}))
	_text(src.path_join("level/vista.json"), JSON.stringify({"models": [
		{"file": "vista.glb", "min_distance": 900, "max_distance": 1000, "count": [2, 2]},
		{"file": "broken.glb"}, {"file": "nothing.glb"}]}))
	_text(src.path_join("level/textures.json"), JSON.stringify({
		"sets": {"grass": {"albedo": "grass.png", "normal": "broken.png", "orm": "nothing.png", "tile_m": 3.0}},
		"water": {"normal_large": {"file": "water.png", "tile_m": 9.0}, "foam": {"file": "nothing.png"}}}))

	var out := work.path_join("mods")
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tools/pack_mod.gd", "--", src, out], output, true)
	if code != 0:
		printerr("\n".join(output))
		return ""
	return out


static func _script() -> String:
	return """extends ModBase


func _mod_init() -> void:
	api.sound({"id": "packed_beep", "files": ["sounds/beep.wav"], "volume_db": -7.0})
	api.sound({"id": "packed_ring", "files": ["sounds/ring.wav"], "loop": true})
	api.sound({"id": "packed_hum", "files": ["sounds/hum.ogg"], "loop": true, "volume_db": -3.0})
	api.sound({"id": "packed_click", "files": ["sounds/click.mp3"]})
	api.sound({"id": "packed_missing", "files": ["sounds/nothing.wav"]})
	api.sound({"id": "packed_broken", "files": ["sounds/broken.wav"]})
	api.music({"id": "packed_a", "track": "menu", "file": "music/a.ogg", "bpm": 90, "beats": 45, "volume_db": -4.0})
	api.music({"id": "packed_b", "track": "menu", "file": "music/b.wav", "volume_db": -9.0})
	api.music({"id": "packed_no_music", "track": "menu", "file": "music/nothing.ogg"})
	api.music({"id": "packed_bad_music", "track": "menu", "file": "music/broken.ogg"})
	var flat := PackedFloat32Array()
	flat.resize(121)
	for piece in [["packed_piece", "piece"], ["packed_no_piece", "nothing"], ["packed_bad_piece", "broken"]]:
		api.level_piece({"id": piece[0], "weight": 1000.0, "glb": "models/%s.glb" % piece[1], "heights": flat})
	api.level_scatter("level")
	api.level_vista("level")
	api.level_textures("level")
"""


static func _text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)


static func _bytes(path: String, data: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(data)


static func _wav(path: String) -> void:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(int(WAV_LENGTH * wav.mix_rate) * 2)
	for i in data.size() / 2:
		data.encode_s16(i * 2, int(sin(i * 0.1) * 3000.0))
	wav.data = data
	wav.save_to_wav(path)


## A few empty MPEG-1 Layer III frames (128 kbit/s, 44.1 kHz): silence.
static func _silent_mp3() -> PackedByteArray:
	var frame := PackedByteArray([0xFF, 0xFB, 0x90, 0x00])
	frame.resize(417)
	var out := PackedByteArray()
	for i in 8:
		out.append_array(frame)
	return out


static func _picture(path: String, color: Color) -> void:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	img.fill(color)
	img.save_png(path)


## A box of `size` metres in a surface the game has a material for ("rock"), a smaller one with a texture of
## its own ("packed_skin"), and a node named "terrain", which a level piece drops.
static func _model(path: String, size: float) -> void:
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGB8)
	img.fill(Color.GREEN)
	var root := Node3D.new()
	for part in [["packed_skin", "skin", 0.5], ["rock", "stone", 1.0], ["packed_skin", "terrain", 0.25]]:
		var mat := StandardMaterial3D.new()
		mat.resource_name = part[0]
		if part[0] == "packed_skin":
			mat.albedo_texture = ImageTexture.create_from_image(img)
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE * size * float(part[2])
		mesh.material = mat
		var mi := MeshInstance3D.new()
		mi.name = part[1]
		mi.mesh = mesh
		root.add_child(mi)
		mi.owner = root
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	document.append_from_scene(root, state)
	document.write_to_filesystem(state, path)
	root.free()
