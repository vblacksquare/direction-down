extends Node
## The adaptive music: plays the tracks mods register (ModApi.music, MusicDef) on the "Music" bus.
## Client only: in a headless process, a server or a bot it does nothing and loads no file.
##
## The menu has the "menu" track; a match has "run", whose layers come in as the difficulty and the
## enemies nearby grow; aboard the ship between planets it is "ship"; while a boss fights it is "boss"
## (set_boss). The layers of a track play in step (AudioStreamSynchronized) and the tracks cross-fade
## into each other (AudioStreamInteractive).
##
## A mod steers it through the client hook "music.update".

const MENU := "menu"
const RUN := "run"
const BOSS := "boss"
const SHIP := "ship"
const BUS := "Music"
## Enemies this close to the player count, metres; NEAR_FULL of them weigh the most.
const NEAR_RADIUS := 25.0
const NEAR_FULL := 30
## The difficulty at which its share of the intensity is full (it starts at 1).
const DIFFICULTY_FULL := 4.0
const ENEMY_WEIGHT := 0.7
const DIFFICULTY_WEIGHT := 0.5
## A layer leaves only once the intensity has stayed this far under its threshold for HOLD seconds.
const HYSTERESIS := 0.08
const HOLD := 6.0
const FADE_IN := 2.0
const FADE_OUT := 5.0
## Cross-fade between two tracks, beats of the one that comes in.
const CROSSFADE_BEATS := 4.0
const PAUSE_DB := -10.0
## The end-of-run stinger is heard over the music.
const RUN_OVER_DB := -12.0
const DUCK_RATE := 30.0
const SILENT_DB := -60.0
## The music under a hush (hush), and how fast it comes back after it, dB a second.
const HUSH_DB := -45.0
const HUSH_RETURN := 7.0
## The endings (run_won, run_lost) are music themselves: how long nothing else plays under them, seconds.
const ENDING := 14.0
## It fades this fast, seconds, when the next run starts before it is over.
const ENDING_OUT := 1.0
## How often the enemies are counted, seconds.
const THINK_TIME := 0.25


## Which layers of a track are heard, and how far each has faded in.
class Mix:
	var thresholds: PackedFloat32Array
	var on: Array[bool] = []
	## 0 silent, 1 at its own volume.
	var levels: PackedFloat32Array
	var _under: PackedFloat32Array

	func _init(p_thresholds: PackedFloat32Array, intensity: float) -> void:
		thresholds = p_thresholds
		levels.resize(thresholds.size())
		_under.resize(thresholds.size())
		for i in thresholds.size():
			on.append(intensity >= thresholds[i])
			levels[i] = 1.0 if on[i] else 0.0

	func update(intensity: float, delta: float) -> void:
		for i in thresholds.size():
			if intensity >= thresholds[i]:
				on[i] = true
				_under[i] = 0.0
			elif on[i] and intensity < thresholds[i] - HYSTERESIS:
				_under[i] += delta
				if _under[i] >= HOLD:
					on[i] = false
			else:
				_under[i] = 0.0
			var time := FADE_IN if on[i] else FADE_OUT
			levels[i] = move_toward(levels[i], 1.0 if on[i] else 0.0, delta / time)


var enabled := false
## The track playing now, "" before the first.
var track := ""
## How much is going on, 0..1.
var level := 0.0
## The end of a run is being shown (RunEnding): only the quietest of the track is left.
var thin := false
var _boss := false
## The boss's own track; "boss" unless it names another (EnemyDef.boss "music").
var _boss_track := BOSS
## The match the music follows; the menu while there is none.
var _world: Node
var _run_over := false
var _player: AudioStreamPlayer
## track -> {"clip": AudioStreamSynchronized, "layers": Array[MusicDef], "mix": Mix}
var _tracks: Dictionary = {}
var _think := 0.0
## Seconds of silence left, and how far down the hush has the music now, dB.
var _hush_for := 0.0
var _hush_db := 0.0
## The ending being heard, or null.
var _ending: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = DisplayServer.get_name() != "headless" and not Net.has_arg("server") and not Net.has_arg("bot")
	set_process(enabled)


func _process(delta: float) -> void:
	step(MatchClock.real_delta(delta))


## The match to follow (World calls it on a client). Once it is freed, the menu's music comes back.
func follow(world: Node) -> void:
	_world = world
	thin = false
	_boss = false
	_run_over = false
	_cut_ending()
	_think = 0.0


## The music falls silent for `seconds` and comes back slowly: a real silence, as after the boss.
func hush(seconds: float) -> void:
	_hush_for = maxf(_hush_for, seconds)


## The end of a run is heard, with the track silent under it.
func play_ending(won: bool) -> void:
	hush(ENDING)
	_ending = Sfx.play("run_won" if won else "run_lost")


## The run it belonged to is gone: the ending goes, and what it had silenced comes back.
func _cut_ending() -> void:
	_hush_for = 0.0
	if is_instance_valid(_ending) and _ending.playing:
		var fade := _ending.create_tween()
		fade.tween_property(_ending, "volume_db", SILENT_DB, ENDING_OUT)
		# As if it had come to its end: Sfx counts its voice out and frees it.
		fade.tween_callback(_ending.finished.emit)
	_ending = null


## The boss fight's music on or off. It also goes off when the run ends or the match is left.
func set_boss(active: bool, p_track: String = BOSS) -> void:
	_boss = active
	_boss_track = p_track


## How much is going on, from the enemies near the player and the run's difficulty.
static func intensity(near: int, difficulty: float) -> float:
	var crowd := clampf(float(near) / NEAR_FULL, 0.0, 1.0)
	var alarm := clampf((difficulty - 1.0) / (DIFFICULTY_FULL - 1.0), 0.0, 1.0)
	return clampf(crowd * ENEMY_WEIGHT + alarm * DIFFICULTY_WEIGHT, 0.0, 1.0)


## The registered layers of a track, the quietest moment's first.
static func layers(name: String) -> Array[MusicDef]:
	var out: Array[MusicDef] = []
	for def: MusicDef in Content.music.values():
		if def.track == name:
			# Behind those with the same threshold: registration order stays.
			var at := out.size()
			while at > 0 and out[at - 1].intensity > def.intensity:
				at -= 1
			out.insert(at, def)
	return out


## One frame of the music.
func step(delta: float) -> void:
	if not enabled:
		return
	var in_run := is_instance_valid(_world) and not _world.is_queued_for_deletion()
	var over: bool = in_run and _world.run_over
	if not in_run or (over and not _run_over):
		_boss = false
	if _run_over and not over:
		_cut_ending()
	_run_over = over
	_think -= delta
	if not in_run:
		level = 0.0
	elif _think <= 0.0:
		_think = THINK_TIME
		level = intensity(_near_enemies(), _world.difficulty)
	var wanted := MENU
	if in_run:
		wanted = _boss_track if _boss else (SHIP if _world.in_flight() else RUN)
	var heard := 0.0 if thin else level
	if Hooks.has_handlers("music.update"):
		var ctx := Hooks.emit("music.update", {"world": _world if in_run else null, "track": wanted, "intensity": level})
		wanted = str(ctx.track)
		heard = float(ctx.intensity)
	if wanted == BOSS or (_boss and wanted == _boss_track):
		heard = 1.0
	if _player == null:
		_build()
	_switch(wanted, heard)
	if _player == null:
		return
	var info: Dictionary = _tracks[track]
	var mix: Mix = info.mix
	mix.update(heard, delta)
	_apply(info)
	var duck := 0.0
	if in_run and _world.paused:
		duck = PAUSE_DB
	elif over:
		duck = RUN_OVER_DB
	_hush_for = maxf(_hush_for - delta, 0.0) if in_run else 0.0
	_hush_db = move_toward(_hush_db, HUSH_DB, DUCK_RATE * delta) if _hush_for > 0.0 else \
		(move_toward(_hush_db, 0.0, HUSH_RETURN * delta) if in_run else 0.0)
	_player.volume_db = move_toward(_player.volume_db, minf(duck, _hush_db), DUCK_RATE * delta)


## Forgets the loaded tracks: the next step builds them again (after a mod replaced a layer).
func reset() -> void:
	if _player:
		_player.stop()
		_player.queue_free()
		_player = null
	_tracks.clear()
	track = ""


func _near_enemies() -> int:
	var player: Node3D = _world.view_player()
	if player == null or _world.enemy_view == null:
		return 0
	var at := player.global_position
	var near := 0
	for slot: int in _world.enemy_view.around(at, NEAR_RADIUS):
		var record: Array = _world.enemy_view.cur[slot]
		if at.distance_squared_to(record[2]) <= NEAR_RADIUS * NEAR_RADIUS and not _world.enemy_view.is_ally(slot):
			near += 1
	return near


## The stream holding every track as a clip of its own. No player when no layer loads.
func _build() -> void:
	var names: Array[String] = []
	for def: MusicDef in Content.music.values():
		if def.track in names:
			continue
		var clip := AudioStreamSynchronized.new()
		var loaded: Array[MusicDef] = []
		for layer in layers(def.track):
			var stream := _load(layer)
			if stream == null:
				continue
			clip.stream_count = loaded.size() + 1
			clip.set_sync_stream(loaded.size(), stream)
			clip.set_sync_stream_volume(loaded.size(), SILENT_DB)
			loaded.append(layer)
		if not loaded.is_empty():
			names.append(def.track)
			_tracks[def.track] = {"clip": clip, "layers": loaded, "mix": null}
	if names.is_empty():
		return
	var all := AudioStreamInteractive.new()
	all.clip_count = names.size()
	for i in names.size():
		all.set_clip_name(i, names[i])
		all.set_clip_stream(i, _tracks[names[i]].clip)
	all.add_transition(AudioStreamInteractive.CLIP_ANY, AudioStreamInteractive.CLIP_ANY,
		AudioStreamInteractive.TRANSITION_FROM_TIME_IMMEDIATE, AudioStreamInteractive.TRANSITION_TO_TIME_START,
		AudioStreamInteractive.FADE_CROSS, CROSSFADE_BEATS)
	_player = AudioStreamPlayer.new()
	_player.stream = all
	_player.bus = BUS
	add_child(_player)


func _load(def: MusicDef) -> AudioStream:
	var stream := ModFiles.audio(def.file)
	if stream == null:
		push_warning("[music] %s: cannot load %s" % [def.id, def.file])
		return null
	stream = Sfx._looping(stream)
	if stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		stream.set("bpm", def.bpm)
		stream.set("beat_count", def.beats)
	return stream


## Starts `wanted`, cross-fading from the track playing. A track nobody registered leaves "run" playing.
func _switch(wanted: String, heard: float) -> void:
	if _player == null:
		return
	if not _tracks.has(wanted):
		# A boss without its track gets the common one.
		if _boss and _tracks.has(BOSS):
			wanted = BOSS
		else:
			wanted = RUN if _tracks.has(RUN) else str(_tracks.keys()[0])
	if wanted == track:
		return
	var info: Dictionary = _tracks[wanted]
	var thresholds := PackedFloat32Array()
	for def: MusicDef in info.layers:
		thresholds.append(def.intensity)
	info.mix = Mix.new(thresholds, heard)
	_apply(info)
	track = wanted
	if not _player.playing:
		var all: AudioStreamInteractive = _player.stream
		for i in all.clip_count:
			if all.get_clip_name(i) == wanted:
				all.initial_clip = i
		_player.play()
	else:
		(_player.get_stream_playback() as AudioStreamPlaybackInteractive).switch_to_clip_by_name(wanted)


func _apply(info: Dictionary) -> void:
	var clip: AudioStreamSynchronized = info.clip
	var mix: Mix = info.mix
	for i in info.layers.size():
		var def: MusicDef = info.layers[i]
		var db := def.volume_db + linear_to_db(mix.levels[i]) if mix.levels[i] > 0.001 else SILENT_DB
		clip.set_sync_stream_volume(i, db)
