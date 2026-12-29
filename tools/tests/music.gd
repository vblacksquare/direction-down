extends Node
## Adaptive music: the base game's definitions and files, a mod adding, replacing and removing layers,
## the intensity and the layers it calls for (with hysteresis and fades), and the switch between the
## menu, a run, the ship and the boss, with the streams really playing on the dummy audio driver.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/music.gd

const FRAME := 0.05
const RUN_LAYERS := ["music_layer_atmo", "music_layer_rhythm", "music_layer_guitar", "music_layer_perc"]


## What Music reads of a World.
class FakeWorld extends Node:
	var run_over := false
	var paused := false
	var flying := false
	var difficulty := 1.0
	var local_player := Node3D.new()
	var enemy_view := FakeEnemies.new()

	func in_flight() -> bool:
		return flying

	func _init() -> void:
		add_child(local_player)

	func view_player() -> Node3D:
		return local_player

	## Puts `near` enemies next to the player and `far` ones out of earshot.
	func crowd(near: int, far: int = 0) -> void:
		enemy_view.cur.clear()
		for i in near + far:
			enemy_view.cur[i] = [0, 0, Vector3(3.0 if i < near else 80.0, 0.0, 0.0)]


class FakeEnemies extends RefCounted:
	var cur: Dictionary = {}

	func is_ally(_slot: int) -> bool:
		return false

	func around(_point: Vector3, _radius: float) -> Dictionary:
		return cur


var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check("the base game has no problems", Mods.problems, [])
	_check_definitions()
	_check_intensity()
	_check_mix()
	_check_tracks()
	_check_mods()
	await _check_cut_ending()
	print("[test] music: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_definitions() -> void:
	_check("the run has its four layers, in order", _ids("run"), RUN_LAYERS)
	_check("the menu has its track", _ids("menu"), ["music_menu"])
	_check("the boss has its track", _ids("boss"), ["music_boss"])
	_check("the ship has its track", _ids("ship"), ["music_ship"])
	var own: Array = []
	for def: EnemyDef in Content.enemies.values():
		if Music.layers(str(def.boss.get("music", Music.BOSS))).is_empty():
			own.append(def.id)
	_check("no boss names a track that is not there", own, [])
	var wrong: Array = []
	for def: MusicDef in Content.music.values():
		var stream := load(def.file) as AudioStream
		if stream == null or absf(stream.get_length() - def.beats * 60.0 / def.bpm) > 0.005:
			wrong.append(def.id)
	_check("every file loads and is as long as its beats say", wrong, [])


func _check_intensity() -> void:
	_check("nothing going on", Music.intensity(0, 1.0), 0.0)
	_check("enemies raise it", Music.intensity(10, 1.0) > Music.intensity(3, 1.0), true)
	_check("difficulty raises it", Music.intensity(0, 3.0) > Music.intensity(0, 2.0), true)
	_check("it never passes 1", Music.intensity(300, 9.0), 1.0)


func _check_mix() -> void:
	var mix := Music.Mix.new(PackedFloat32Array([0.0, 0.12, 0.4, 0.65]), 0.0)
	_check("quiet: the first layer alone", mix.on, [true, false, false, false])
	mix.update(0.45, Music.FADE_IN / 2.0)
	_check("more going on: two more layers come in", mix.on, [true, true, true, false])
	_check("... fading, not at once", mix.levels[2], 0.5)
	_run_mix(mix, 0.45, 3.0)
	_check("... to full", mix.levels[2], 1.0)
	# Hovering around the threshold of the third layer.
	var flickered := false
	for i in 400:
		mix.update(0.4 + (0.05 if i % 2 else -0.05), FRAME)
		flickered = flickered or not mix.on[2]
	_check("around its threshold a layer does not flicker", flickered, false)
	_run_mix(mix, 0.2, Music.HOLD - 1.0)
	_check("a short lull keeps it", mix.on[2], true)
	_run_mix(mix, 0.45, 1.0)
	_run_mix(mix, 0.2, Music.HOLD - 1.0)
	_check("... and the wait starts again after it", mix.on[2], true)
	_run_mix(mix, 0.2, 2.0)
	_check("a long lull drops it", mix.on, [true, true, false, false])
	_check("... fading out", mix.levels[2] > 0.0 and mix.levels[2] < 1.0, true)
	_run_mix(mix, 0.2, Music.FADE_OUT)
	_check("... to silence", mix.levels[2], 0.0)


func _check_tracks() -> void:
	_check("headless, nothing plays", [Music.enabled, Music.is_processing(), Music.get_child_count()], [false, false, 0])
	Music.enabled = true
	Music.step(FRAME)
	_check("without a match: the menu", Music.track, "menu")
	var player: AudioStreamPlayer = Music.get_child(0)
	_check("... playing on the Music bus", [player.playing, player.bus], [true, &"Music" if AudioServer.get_bus_index("Music") >= 0 else &"Master"])
	var world := FakeWorld.new()
	add_child(world)
	Music.follow(world)
	_step(0.5)
	_check("a match: the run's track", Music.track, "run")
	_check("... the atmosphere alone", _heard(), [true, false, false, false])
	world.crowd(0, 60)
	_step(3.0)
	_check("enemies far off change nothing", _heard(), [true, false, false, false])
	world.crowd(8)
	_step(3.0)
	_check("a few near: the rhythm", _heard(), [true, true, false, false])
	world.crowd(30)
	world.difficulty = 2.0
	_step(3.0)
	_check("a horde: everything", _heard(), [true, true, true, true])
	var clip: AudioStreamSynchronized = Music._tracks["run"].clip
	_check("... each at its own volume", clip.get_sync_stream_volume(3), Content.music["music_layer_perc"].volume_db)
	_check("... all of them looping", range(clip.stream_count).map(func(i: int) -> bool: return clip.get_sync_stream(i).get("loop")), [true, true, true, true])
	world.paused = true
	_step(1.0)
	_check("paused: it goes on, quieter", [player.playing, player.volume_db], [true, Music.PAUSE_DB])
	world.paused = false
	_step(1.0)
	_check("... and back", player.volume_db, 0.0)
	Music.set_boss(true)
	_step(0.5)
	_check("the boss: its track", Music.track, "boss")
	_check("... the player on that clip", _clip(player), "boss")
	Music.set_boss(false)
	_step(0.5)
	_check("the boss is gone: the run again", Music.track, "run")
	world.flying = true
	_step(0.5)
	_check("aboard the ship: its track", Music.track, "ship")
	Music.set_boss(true)
	_step(0.5)
	_check("... but not while a boss fights there", Music.track, "boss")
	Music.set_boss(false)
	world.flying = false
	_step(0.5)
	_check("... and the run again after it", Music.track, "run")
	Music.set_boss(true)
	world.run_over = true
	_step(1.0)
	_check("the run ends: no boss music, ducked", [Music.track, player.volume_db], ["run", Music.RUN_OVER_DB])
	Music.play_ending(true)
	_step(3.0)
	_check("the ending plays alone", player.volume_db, Music.HUSH_DB)
	_step(Music.ENDING + (Music.RUN_OVER_DB - Music.HUSH_DB) / Music.HUSH_RETURN)
	_check("... and the music comes back under the results", player.volume_db, Music.RUN_OVER_DB)
	Music.play_ending(false)
	_step(3.0)
	world.run_over = false
	_step(-Music.HUSH_DB / Music.HUSH_RETURN + 1.0)
	_check("the next run does not wait for the ending to finish", [player.volume_db, Music._ending], [0.0, null])
	Music.set_boss(true)
	_step(0.5)
	world.free()
	_step(0.5)
	_check("the match is left: the menu", Music.track, "menu")
	var seen := func(ctx: Dictionary) -> void: ctx.track = "boss"
	Hooks.on("music.update", seen)
	_step(0.1)
	_check("a mod steers it", Music.track, "boss")
	Hooks.off("music.update", seen)


func _check_mods() -> void:
	var info := ModInfo.new()
	info.id = "test_mod"
	info.dir = "res://mods/core"
	var api := ModApi.new(info)
	api.music({"id": "music_layer_rhythm", "track": "run", "file": "sounds/music/boss.ogg", "intensity": 0.2})
	_check("a mod replaces a layer", Content.music["music_layer_rhythm"].file, "res://mods/core/sounds/music/boss.ogg")
	api.music({"id": "test_choir", "track": "run", "file": "sounds/music/menu.ogg", "intensity": 0.5})
	_check("... adds one, in its place", _ids("run"), ["music_layer_atmo", "music_layer_rhythm", "music_layer_guitar", "test_choir", "music_layer_perc"])
	api.music({"id": "test_choir", "file": ""})
	api.music({"id": "music_layer_perc", "file": ""})
	_check("... and removes", _ids("run"), RUN_LAYERS.slice(0, 3))
	api.music({"id": "music_boss", "track": "boss", "file": "sounds/music/nothing.ogg"})
	_check("a missing file is reported", Mods.problems.has("test_mod: music music_boss: no file res://mods/core/sounds/music/nothing.ogg"), true)
	_check("... and the old layer stays", Content.music["music_boss"].mod_id, "core")
	Music.reset()
	Music.step(FRAME)
	var world := FakeWorld.new()
	add_child(world)
	Music.follow(world)
	_step(0.5)
	_check("the player takes the new layers", Music._tracks["run"].layers.size(), 3)
	Music.reset()
	Music.enabled = false
	world.free()


## With the sounds on: an ending cut short fades out and gives its voice back.
func _check_cut_ending() -> void:
	var was := Sfx.enabled
	Sfx.enabled = true
	var before := Sfx._count
	Music.play_ending(true)
	var ending: AudioStreamPlayer = Music._ending
	_check("an ending sounds", [ending != null and ending.playing, Sfx._count], [true, before + 1])
	Music.follow(null)
	await get_tree().create_timer(Music.ENDING_OUT + 0.5).timeout
	_check("... cut short, it is gone and its voice is free",
		[is_instance_valid(ending), Sfx._count, Sfx._voices["run_won"]], [false, before, []])
	Sfx.enabled = was


func _ids(track: String) -> Array:
	return Music.layers(track).map(func(d: MusicDef) -> String: return d.id)


func _heard() -> Array:
	return Music._tracks["run"].mix.on


func _clip(player: AudioStreamPlayer) -> String:
	var playback: AudioStreamPlaybackInteractive = player.get_stream_playback()
	var all: AudioStreamInteractive = player.stream
	# A switch is taken up by the mixer, on its own thread.
	for i in 100:
		if all.get_clip_name(playback.get_current_clip_index()) == Music.track:
			break
		OS.delay_msec(10)
	return all.get_clip_name(playback.get_current_clip_index())


func _step(seconds: float) -> void:
	for i in ceili(seconds / FRAME):
		Music.step(FRAME)


func _run_mix(mix: Music.Mix, level: float, seconds: float) -> void:
	for i in ceili(seconds / FRAME):
		mix.update(level, FRAME)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
