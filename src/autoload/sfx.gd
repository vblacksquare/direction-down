extends Node
## Plays the sounds mods register (ModApi.sound, SoundDef) by id. Client only: in a headless process
## (server, test bots, headless tests) every call does nothing and no file is loaded.
##
##   Sfx.play("ui_click")                      # heard the same everywhere (UI, the local player's own sounds)
##   Sfx.play_at("wisp_death", position)       # from a point in the world
##   var hum := Sfx.loop("amb_pillar", node)   # loops until freed; positional under a Node3D
##
## Every button and slider in the game gets the "ui_hover", "ui_click" and "ui_slider" sounds; give a
## control the meta "silent" (set_meta("silent", true)) before it enters the tree to keep it quiet, or a
## button the meta "click_sound" with the id to play instead of "ui_click".

## Voices at most, all sounds together; a sound with priority > 0 plays anyway.
const MAX_VOICES := 48
const UI_META := "silent"
const CLICK_META := "click_sound"

## A sound with a subtitle was asked for, at `at` (null: no place), whether or not it can be heard (Captions).
signal sounded(def: SoundDef, at: Variant)

var enabled := false
## id -> AudioStream ready to play (a randomizer over the files), null if none of its files loads.
var _streams: Dictionary = {}
## id -> the players of that sound still sounding, oldest first.
var _voices: Dictionary = {}
## id -> Time.get_ticks_msec() of its last start.
var _last: Dictionary = {}
var _count := 0


func _ready() -> void:
	enabled = DisplayServer.get_name() != "headless"
	if enabled:
		get_tree().node_added.connect(_on_node_added)


## Plays a sound with no position. Returns the player, or null when it didn't play.
func play(id: String, volume_db := 0.0) -> AudioStreamPlayer:
	id = FormerIds.today(id)
	_tell(id, null)
	var def := _startable(id)
	if def == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = _streams[id]
	p.bus = def.bus
	p.volume_db = def.volume_db + volume_db
	_start(def, p, self)
	return p


## Plays a sound from a point in the world. Returns the player, or null when it didn't play.
func play_at(id: String, position: Vector3, volume_db := 0.0) -> AudioStreamPlayer3D:
	id = FormerIds.today(id)
	_tell(id, position)
	var def := _startable(id)
	if def == null:
		return null
	var p := _player_3d(def, volume_db)
	p.position = position
	_start(def, p, self)
	return p


## Starts a looping sound as a child of `parent`: positional if `parent` is a Node3D (it follows it),
## heard everywhere otherwise. It plays until the returned node or `parent` is freed. Voice limits don't
## apply. Returns null when it can't play.
func loop(id: String, parent: Node, volume_db := 0.0) -> Node:
	id = FormerIds.today(id)
	if not enabled or not _ready_stream(id):
		return null
	var def: SoundDef = Content.sounds[id]
	var p: Node
	if parent is Node3D:
		p = _player_3d(def, volume_db)
	else:
		var flat := AudioStreamPlayer.new()
		flat.stream = _streams[id]
		flat.bus = def.bus
		flat.volume_db = def.volume_db + volume_db
		p = flat
	p.set("autoplay", true)
	parent.add_child(p)
	return p


## Loads these sounds now, so that their first play doesn't wait for the files. Unknown and empty ids are skipped.
func prepare(ids: Array[String]) -> void:
	if enabled:
		for id in ids:
			_ready_stream(FormerIds.today(id))


## Forgets the loaded streams: the next play loads them again (after a mod replaced a sound).
func reset() -> void:
	_streams.clear()


func _player_3d(def: SoundDef, volume_db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[def.id]
	p.bus = def.bus
	p.volume_db = def.volume_db + volume_db
	p.max_distance = def.max_distance
	p.unit_size = 6.0
	p.attenuation_filter_cutoff_hz = 12000.0
	return p


func _tell(id: String, at: Variant) -> void:
	var def: SoundDef = Content.sounds.get(id)
	if def and def.subtitle != "":
		sounded.emit(def, at)


## The definition if the sound may start now, else null.
func _startable(id: String) -> SoundDef:
	if not enabled or not _ready_stream(id):
		return null
	var def: SoundDef = Content.sounds[id]
	var now := Time.get_ticks_msec()
	if now - int(_last.get(id, -100000)) < int(def.min_interval * 1000.0):
		return null
	if _count >= MAX_VOICES and def.priority <= 0:
		return null
	var playing: Array = _voices.get(id, [])
	if playing.size() >= def.max_voices:
		var oldest: Node = playing.pop_front()
		_count -= 1
		oldest.queue_free()
	_last[id] = now
	return def


func _start(def: SoundDef, p: Node, parent: Node) -> void:
	var playing: Array = _voices.get(def.id, [])
	playing.append(p)
	_voices[def.id] = playing
	_count += 1
	p.finished.connect(_on_finished.bind(def.id, p))
	parent.add_child(p)
	p.play()


func _on_finished(id: String, p: Node) -> void:
	var playing: Array = _voices.get(id, [])
	var i := playing.find(p)
	if i >= 0:
		playing.remove_at(i)
		_count -= 1
	p.queue_free()


## Loads the sound's files the first time it plays. False if it has none that load.
func _ready_stream(id: String) -> bool:
	if _streams.has(id):
		return _streams[id] != null
	var def: SoundDef = Content.sounds.get(id)
	if def == null:
		return false
	var loaded: Array[AudioStream] = []
	for path in def.files:
		var s := ModFiles.audio(path)
		if s == null:
			push_warning("[sfx] %s: cannot load %s" % [id, path])
			continue
		if def.loop:
			s = _looping(s)
		loaded.append(s)
	if loaded.is_empty():
		_streams[id] = null
		return false
	var r := AudioStreamRandomizer.new()
	r.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS if loaded.size() > 2 \
		else AudioStreamRandomizer.PLAYBACK_RANDOM
	for s in loaded:
		r.add_stream(-1, s)
	r.random_pitch = 1.0 + def.pitch_random
	r.random_volume_offset_db = def.volume_random_db
	_streams[id] = r
	return true


## A copy of the stream that loops from start to end.
static func _looping(s: AudioStream) -> AudioStream:
	if s is AudioStreamWAV:
		var w: AudioStreamWAV = s.duplicate()
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		# The last sample there is: one further is read from beyond the data, a click at every turn.
		w.loop_end = int(w.get_length() * w.mix_rate) - 1
		return w
	if s is AudioStreamOggVorbis or s is AudioStreamMP3:
		var o: AudioStream = s.duplicate()
		o.set("loop", true)
		return o
	return s


func _on_node_added(node: Node) -> void:
	if not node is Control or node.has_meta(UI_META) or node.has_meta("_sfx"):
		return
	if node is BaseButton:
		var b: BaseButton = node
		b.set_meta("_sfx", true)
		b.mouse_entered.connect(func() -> void:
			if not b.disabled:
				play("ui_hover"))
		b.pressed.connect(func() -> void: play(b.get_meta(CLICK_META, "ui_click")))
	elif node is Slider:
		var r: Slider = node
		r.set_meta("_sfx", true)
		# Only when the player moves it, not when a menu sets it.
		r.value_changed.connect(func(_v: float) -> void:
			if r.has_focus() or r.get_global_rect().has_point(r.get_global_mouse_position()):
				play("ui_slider"))
