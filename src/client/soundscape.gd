class_name Soundscape
extends Node
## Client: the sound of the place round the listener. Watches the world a few times a second, asks AmbienceMix what
## should be heard and plays it: the loops of the layers (AmbienceDef) and, now and then, a call from far away. The
## weather's own sound is WeatherFall's; both are on the "Ambience" bus, which this also muffles under water and
## silences after the boss. Looks at the world only and tells the server nothing.
##
## A mod changes what is heard with the hooks "ambience.update" and "ambience.call".

const BUS := "Ambience"
const THINK_TIME := 0.25
## A loop silent for this long stops (it starts again when it is wanted).
const IDLE_STOP := 4.0
## What is left of the loops once the run is over.
const RUN_OVER_LEVEL := 0.4
## A call already sounding dies away in this long once a fight begins.
const CALL_FADE := 1.5
const CALL_HUSH_AT := 0.5
## Seconds the place takes to die away as the planet is left.
const LEAVE_TIME := 1.0
## The bus's low pass, Hz: open, and with the listener under water.
const OPEN_HZ := 20000.0
const UNDERWATER_HZ := 700.0

## World; anything with the same few things will do (tests).
var world: Node
var mix: AmbienceMix
## Enemies killed on this level, as far as this client has seen.
var kills := 0
## What the last look found (tests, mods).
var places: Dictionary = {}
var _places: AmbiencePlaces
var _level: Node
var _ctx: Dictionary = {}
var _think := 0.0
var _boss_stage := "idle"
## BossView.fallen as last heard.
var _fallen := 0
var _run_time := 0.0
## id -> {"player": AudioStreamPlayer, "loud": linear volume at full, "idle": seconds}
var _loops: Dictionary = {}
var _calls: Array[AudioStreamPlayer3D] = []


func _init(p_world: Node, p_seed: int = 0) -> void:
	name = "Soundscape"
	world = p_world
	mix = AmbienceMix.new(p_seed)


## One enemy died (on whoever's side): the planet is a little emptier.
func heard_kill() -> void:
	kills += 1


func _process(delta: float) -> void:
	step(MatchClock.real_delta(delta))


func step(delta: float) -> void:
	_follow_level()
	_follow_boss()
	if float(world.run_time) < _run_time - 2.0:
		_forget()  # a new run
	_run_time = world.run_time
	if world.planet_left():
		_leave(delta)
		return
	var player: Node3D = world.view_player()
	if player == null:
		return
	_think -= delta
	if _think <= 0.0:
		_think = THINK_TIME
		_ctx = _look(player)
	if _ctx.is_empty():
		return
	_ctx.calls = not (world.paused or world.run_over)
	var call_id := mix.step(delta, _ctx)
	_play_loops(delta)
	_fade_calls(delta)
	if call_id != "":
		_play_call(call_id, player.global_position)
	_shape_bus(delta)


## What the mix is fed, as the world is now.
func _look(player: Node3D) -> Dictionary:
	var at := player.global_position
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	places = _places.around(at, camera.global_position if camera else at + Vector3.UP * 1.6) if _places else {"open": 1.0}
	var near := 0
	if world.enemy_view:
		var reach := AmbienceMix.FIGHT_RADIUS * AmbienceMix.FIGHT_RADIUS
		for slot: int in world.enemy_view.around(at, AmbienceMix.FIGHT_RADIUS):
			var record: Array = world.enemy_view.cur[slot]
			if at.distance_squared_to(record[2]) <= reach and not world.enemy_view.is_ally(slot):
				near += 1
	var fighting := AmbienceMix.fight(near, Music.level)
	if _boss_stage in ["arriving", "fight"] or (world.boss_view and world.boss_view.any_running()) \
			or (world.evacuation_view and world.evacuation_view.state.stage == "leaving"):
		fighting = 1.0
	var planet := PlanetDef.current
	var weather := ""
	if world.level and world.level.weather:
		weather = world.level.weather.at(world.run_time).weather
	var ctx := {"world": world, "places": places, "toll": AmbienceMix.toll(world.difficulty, kills, _boss_stage == "dead"),
		"fight": fighting, "volume": {}, "planet": planet.id if planet else "", "own": planet.ambience.duplicate() if planet else [],
		"weather": weather, "difficulty": world.difficulty}
	if Hooks.has_handlers("ambience.update"):
		Hooks.emit("ambience.update", ctx)
	return ctx


func _follow_level() -> void:
	var level: Node = world.level
	if level == _level:
		return
	_level = level
	_places = AmbiencePlaces.new(level) if level is Level and level.layout else null
	_forget()


## The planet is not heard aboard the ship: what was sounding of it dies away, the calls too (they are heard from any
## distance), and then all of it is forgotten.
func _leave(delta: float) -> void:
	if _loops.is_empty() and _calls.is_empty() and _ctx.is_empty():
		return
	var sounding := false
	for id: String in _loops:
		var entry: Dictionary = _loops[id]
		entry.player.volume_linear = move_toward(entry.player.volume_linear, 0.0, entry.loud * delta / LEAVE_TIME)
		sounding = sounding or entry.player.volume_linear > 0.0
	for i in range(_calls.size() - 1, -1, -1):
		var call := _calls[i]
		if is_instance_valid(call) and not call.is_queued_for_deletion():
			call.volume_db -= 60.0 * delta / LEAVE_TIME
			if call.volume_db > -60.0:
				sounding = true
				continue
			call.stop()
			call.finished.emit()
		_calls.remove_at(i)
	if not sounding:
		_forget()


func _forget() -> void:
	kills = 0
	_ctx = {}
	_think = 0.0
	mix.reset()
	for id: String in _loops:
		_loops[id].player.queue_free()
	_loops.clear()


## The boss dies: everything stops, the music too, and nothing is said for a moment.
func _follow_boss() -> void:
	var stage: String = world.boss_view.state.stage if world.boss_view else "idle"
	var fallen: int = world.boss_view.fallen if world.boss_view else 0
	if (stage == "dead" and _boss_stage in ["arriving", "fight"]) or fallen > _fallen:
		mix.silence_for(AmbienceMix.SILENCE)
		Music.hush(AmbienceMix.SILENCE)
	_boss_stage = stage
	_fallen = fallen


func _play_loops(delta: float) -> void:
	var share := RUN_OVER_LEVEL if world.run_over else 1.0
	for id: String in mix.levels:
		var want: float = mix.levels[id] * share
		var entry: Dictionary = _loops.get(id, {})
		if entry.is_empty():
			if want <= 0.001:
				continue
			var def: AmbienceDef = Content.ambiences[id]
			var player := Sfx.loop(def.sound, self, def.volume_db) as AudioStreamPlayer
			if player == null:
				continue
			entry = {"player": player, "loud": player.volume_linear, "idle": 0.0}
			_loops[id] = entry
		entry.player.volume_linear = entry.loud * want
		entry.idle = entry.idle + delta if want <= 0.001 else 0.0
	for id: String in _loops.keys():
		if _loops[id].idle >= IDLE_STOP or not mix.levels.has(id):
			_loops[id].player.queue_free()
			_loops.erase(id)


func _play_call(id: String, listener: Vector3) -> void:
	var def: AmbienceDef = Content.ambiences[id]
	var ctx := {"world": world, "id": id, "sound": def.sound, "position": mix.place_call(def, listener), "cancel": false}
	if Hooks.has_handlers("ambience.call") and Hooks.emit("ambience.call", ctx).cancel:
		return
	var player := Sfx.play_at(ctx.sound, ctx.position, def.volume_db)
	if player == null:
		return
	# It is made to sound far already: heard at its own loudness, only from its direction.
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.max_distance = 0.0
	player.attenuation_filter_cutoff_hz = OPEN_HZ
	_calls.append(player)


func _fade_calls(delta: float) -> void:
	for i in range(_calls.size() - 1, -1, -1):
		var player := _calls[i]
		if not is_instance_valid(player) or player.is_queued_for_deletion():
			_calls.remove_at(i)
			continue
		if mix.hush > CALL_HUSH_AT or mix.silence >= 1.0:
			player.volume_db -= 40.0 * delta / CALL_FADE
			if player.volume_db < -60.0:
				player.stop()
				player.finished.emit()
				_calls.remove_at(i)


## Under water everything of the place is dull; in the silence the weather is silent too.
func _shape_bus(delta: float) -> void:
	var bus := AudioServer.get_bus_index(BUS)
	if bus < 0:
		return
	var under := float(places.get("underwater", 0.0))
	var lowpass: AudioEffectLowPassFilter = _effect(bus, "AudioEffectLowPassFilter")
	var at := _effect_index(bus, "AudioEffectLowPassFilter")
	lowpass.cutoff_hz = lerpf(lowpass.cutoff_hz, UNDERWATER_HZ if under > 0.3 else OPEN_HZ, 1.0 - exp(-12.0 * delta))
	AudioServer.set_bus_effect_enabled(bus, at, lowpass.cutoff_hz < OPEN_HZ * 0.9)
	var quiet: AudioEffectAmplify = _effect(bus, "AudioEffectAmplify")
	quiet.volume_db = linear_to_db(maxf(1.0 - mix.silence, 0.001))


static func _effect_index(bus: int, type: String) -> int:
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i).is_class(type):
			return i
	return -1


static func _effect(bus: int, type: String) -> AudioEffect:
	var at := _effect_index(bus, type)
	if at >= 0:
		return AudioServer.get_bus_effect(bus, at)
	var effect: AudioEffect = ClassDB.instantiate(type)
	if effect is AudioEffectLowPassFilter:
		effect.cutoff_hz = OPEN_HZ
	AudioServer.add_bus_effect(bus, effect)
	return effect


func _exit_tree() -> void:
	var bus := AudioServer.get_bus_index(BUS)
	if bus < 0:
		return
	for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
		AudioServer.remove_bus_effect(bus, i)
