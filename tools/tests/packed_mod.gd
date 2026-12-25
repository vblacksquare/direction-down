extends Node
## A mod packed by tools/pack_mod.gd, which holds its files as they are: every kind of asset loads from it and is
## used (sounds, music, the models of level pieces, scatter and far scenery, level textures), a file of the game
## replaced through overrides/ is the pack's, and missing and broken files are reported.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/packed_mod.gd

const Fixture := preload("res://tools/tests/lib/packed_mod_fixture.gd")
const DIR := "res://mods/packed/"


## Every warning and error raised while it is added.
class Warnings extends Logger:
	var lines: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _notify: bool,
			_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		lines.append(rationale if rationale != "" else code)


var _failed := 0
var _warnings := Warnings.new()
var _work := ""


func _ready() -> void:
	TranslationServer.set_locale("ru")
	_work = OS.get_user_data_dir().path_join("packed_mod_test_%d" % OS.get_process_id())
	var mods := Fixture.make(_work)
	_check("tools/pack_mod.gd packs the mod", mods != "", true)
	Net.args["mods-dir"] = mods
	Net.args["mods-cfg"] = _work.path_join("mods.cfg")
	Mods.load_all("client")
	OS.add_logger(_warnings)
	_run.call_deferred()


func _run() -> void:
	_check("the mod is loaded", Mods.is_loaded(Fixture.ID), true)
	_check_sounds()
	_check_music()
	_check_level()
	OS.remove_logger(_warnings)
	_remove(_work)
	print("[test] packed_mod: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## A problem that starts so: where in the scripts it is may follow.
func _reported(start: String) -> bool:
	return Mods.problems.any(func(p: String) -> bool: return p.begins_with(start))


func _check_sounds() -> void:
	_check("a missing sound is reported, with where it is named",
		_reported("packed: sound packed_missing: no file %ssounds/nothing.wav (main.gd:" % DIR), true)
	Sfx.enabled = true
	var beep := Sfx.play("packed_beep")
	_check("a packed .wav plays", beep != null, true)
	if beep:
		var wav := _stream(beep) as AudioStreamWAV
		_check("... the whole of it, despite the .import left next to it", snappedf(wav.get_length(), 0.01), Fixture.WAV_LENGTH)
		_check("... at its volume", beep.volume_db, -7.0)
	var ring := Sfx.loop("packed_ring", self) as AudioStreamPlayer
	var looped := _stream(ring) as AudioStreamWAV if ring else null
	_check("a looping .wav loops from its first sample to its last",
		[looped.loop_mode, looped.loop_begin, looped.loop_end] if looped else [],
		[AudioStreamWAV.LOOP_FORWARD, 0, int(Fixture.WAV_LENGTH * 22050) - 1])
	var hum := Sfx.loop("packed_hum", self) as AudioStreamPlayer
	var ogg := _stream(hum) as AudioStreamOggVorbis if hum else null
	_check("a packed .ogg loops", [ogg.loop, ogg.get_length() > 1.0] if ogg else [], [true, true])
	if hum:
		_check("... at its volume", hum.volume_db, -3.0)
	_check("a packed .mp3 plays", Sfx.play("packed_click") != null, true)
	# The same file twice on purpose: the second call must give the object of the first.
	# gdlint: ignore=comparison-with-itself
	_check("a file is read once", ModFiles.audio(DIR + "sounds/beep.wav") == ModFiles.audio(DIR + "sounds/beep.wav"), true)
	var replaced := ModFiles.audio("res://mods/core/" + Fixture.REPLACED)
	_check("the pack's file replaces the game's", snappedf(replaced.get_length(), 0.01), Fixture.WAV_LENGTH)
	_check("a broken sound does not play", Sfx.play("packed_broken"), null)
	_check_warned("... and is reported", "[sfx] packed_broken: cannot load %ssounds/broken.wav" % DIR)
	for p in [ring, hum]:
		if p:
			p.free()
	for p in Sfx.get_children():
		p.free()
	Sfx._voices.clear()
	Sfx._count = 0
	Sfx.enabled = false


func _check_music() -> void:
	_check("missing music is reported",
		_reported("packed: music packed_no_music: no file %smusic/nothing.ogg" % DIR), true)
	Music.enabled = true
	var started := Time.get_ticks_usec()
	Music.step(0.05)
	print("[test] packed_mod: the music was built in %d ms" % ((Time.get_ticks_usec() - started) / 1000))
	var info: Dictionary = Music._tracks.get("menu", {})
	var layers: Array = info.get("layers", []).map(func(d: MusicDef) -> String: return d.id)
	_check("the packed layers are in the menu's track", layers, ["music_menu", "packed_a", "packed_b"])
	_check_warned("broken music is reported", "[music] packed_bad_music: cannot load %smusic/broken.ogg" % DIR)
	if layers.size() == 3:
		var clip: AudioStreamSynchronized = info.clip
		var a := clip.get_sync_stream(1) as AudioStreamOggVorbis
		var b := clip.get_sync_stream(2) as AudioStreamWAV
		_check("the layers play in step", clip.stream_count, 3)
		_check("... the .ogg one looping, at its tempo", [a.loop, a.bpm, a.beat_count], [true, 90.0, 45])
		_check("... the .wav one looping", b.loop_mode, AudioStreamWAV.LOOP_FORWARD)
		_check("... each at its volume", [clip.get_sync_stream_volume(1), clip.get_sync_stream_volume(2)], [-4.0, -9.0])
		_check("the music plays", Music._player.playing, true)
	Music.reset()
	Music.enabled = false


## One level built by the game, with visuals: the pieces, the scatter, the far scenery and the textures.
func _check_level() -> void:
	var level := Level.new()
	add_child(level)
	var started := Time.get_ticks_msec()
	level.build(3, true)
	print("[test] packed_mod: the level was built in %d ms" % (Time.get_ticks_msec() - started))
	_check_pieces(level)
	_check_scatter(level)
	_check_vista(level)
	_check_textures()
	_check_baked_model()
	level.free()


func _check_pieces(level: Level) -> void:
	var skins := level.find_children("skin", "MeshInstance3D", true, false)
	_check("a packed piece model stands in the level", skins.size() > 0, true)
	_check_warned("a missing piece model is reported", "[level] no model %smodels/nothing.glb for piece packed_no_piece" % DIR)
	_check_warned("a broken piece model is reported", "[level] no model %smodels/broken.glb for piece packed_bad_piece" % DIR)
	if skins.is_empty():
		return
	var model: Node = skins[0].get_parent()
	_check("... without its terrain node", model.find_child("terrain", true, false), null)
	var stone := model.find_child("stone", true, false) as MeshInstance3D
	_check("... with the level's material on its rock",
		stone.get_surface_override_material(0) is ShaderMaterial, true)
	_check_texture("... and its own texture, with mipmaps and tiling", skins[0].mesh)


func _check_scatter(level: Level) -> void:
	var meshes: Array = level._scatter._meshes.flower.filter(func(m: Mesh) -> bool: return _is_packed(m))
	_check("a packed scatter model is a flower", meshes.size(), 1)
	level.fill_scatter(Vector3.ZERO)
	var used := level._scatter.find_children("*", "MultiMeshInstance3D", true, false).any(
		func(m: MultiMeshInstance3D) -> bool: return _is_packed(m.multimesh.mesh))
	_check("... and is scattered", used, true)
	_check_warned("a missing scatter model is reported", "[level] no scatter model %slevel/nothing.glb" % DIR)
	_check_warned("a broken scatter model is reported", "[level] no scatter model %slevel/broken.glb" % DIR)


func _check_vista(level: Level) -> void:
	var far := level._vista.find_children("skin", "MeshInstance3D", true, false)
	_check("the packed far scenery stands, twice", far.size(), 2)
	_check_warned("a missing scenery model is reported", "[level] no vista model %slevel/nothing.glb" % DIR)
	_check_warned("a broken scenery model is reported", "[level] no vista model %slevel/broken.glb" % DIR)


## A model with baked animation, read as a mod's is: its shader finds a vertex by the number in UV.x.
func _check_baked_model() -> void:
	var root := ModFiles._read_scene("res://mods/core/models/treant.glb").instantiate()
	var off := 0.0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			for uv: Vector2 in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_TEX_UV]:
				off = maxf(off, absf(uv.x - roundf(uv.x)))
	root.free()
	_check("a baked model keeps the numbers of its vertices", off, 0.0)


func _check_textures() -> void:
	# Headless, the array's layers cannot be read back: the set is told by its tile size, its picture by itself.
	var terrain := LevelTextures.terrain()
	_check("the terrain textures were packed, the grass at the mod's tile size",
		terrain.tiles[0] if not terrain.is_empty() else 0.0, 3.0)
	var grass := ModFiles.image(DIR + "level/grass.png")
	var got := grass.get_pixel(5, 5) if grass else Color.BLACK
	_check("... and the grass picture is read", got.is_equal_approx(Color8(204, 26, 153)), true)
	var water := LevelTextures.water()
	var normal: Texture2D = water.get("normal_large")
	_check("the packed water texture loads, with mipmaps",
		[normal.get_width(), normal.get_image().has_mipmaps(), water.tile_large] if normal else [], [64, true, 9.0])
	_check_warned("a broken terrain texture is reported", "[level] no terrain texture %slevel/broken.png" % DIR)
	_check_warned("a missing terrain texture is reported", "[level] no terrain texture %slevel/nothing.png" % DIR)
	_check_warned("a missing water texture is reported", "[level] no water texture %slevel/nothing.png" % DIR)


## True for a mesh of the fixture's models with its own material (a second one of that name gets a number).
func _is_packed(m: Mesh) -> bool:
	var mat := m.surface_get_material(0)
	return mat != null and mat.resource_name.begins_with("packed_skin")


func _check_texture(what: String, mesh: Mesh) -> void:
	var mat := mesh.surface_get_material(0) as BaseMaterial3D
	var tex: Texture2D = mat.albedo_texture if mat else null
	_check(what, [tex != null and tex.get_image().has_mipmaps(), mat != null and mat.texture_repeat], [true, true])


func _stream(player: Node) -> AudioStream:
	return (player.get("stream") as AudioStreamRandomizer).get_stream(0)


func _check_warned(what: String, line: String) -> void:
	_check(what, _warnings.lines.any(func(l: String) -> bool: return line in l), true)


func _remove(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_remove(path.path_join(sub))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
