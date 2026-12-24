class_name WeatherView
extends Node3D
## Client: draws the weather WeatherClock says it is: turns the air of the level into that of the weather, lets it rain or
## snow (WeatherFall), wets and covers the ground (weather_surface.gdshaderinc), and throws lightning. Child of the Level.

## Seconds the ground takes to get wet, to dry, to be covered and to be bare again.
const SOAK := 25.0
const DRY := 80.0
const SETTLE := 70.0
const CLEAR := 60.0
## The sky is painted anew in this many steps from one weather to the next: each lights the scene again.
const SKY_STEPS := 40
## Thunder: metres a second, and how much fainter the furthest is.
const SOUND_SPEED := 340.0
const THUNDER_FAR_DB := -13.0
## Seconds the weather takes to die away as the planet is left, and to come back.
const LEAVE_TIME := 1.0

var clock: WeatherClock
var wet := 0.0
var cover := 0.0
var rain := 0.0
## How much of the weather is heard: 1 on the planet, 0 once it is left.
var heard := 1.0

var _level: Level
var _planet_air: Dictionary
var _cover_color := Color.BLACK
var _falls: Dictionary = {}  # weather id -> WeatherFall
var _time := -1.0
var _shown := ""
var _blend := -1.0
var _airs: Dictionary = {}  # weather id -> the planet's air in it
var _thunder: Array[Dictionary] = []
## Thunder that is sounding: {"player": AudioStreamPlayer, "loud": linear volume at full}.
var _claps: Array[Dictionary] = []


func setup(level: Level, planet_air: Dictionary) -> void:
	name = "Weather"
	_level = level
	clock = level.weather
	_planet_air = planet_air


func _exit_tree() -> void:
	_tell(0.0, 1.0)


## Every frame. time: of the run; eye: the player the camera follows; away: the planet is left (World.planet_left),
## so its weather dies away and no thunder is started.
func advance(time: float, delta: float, eye: Vector3, away: bool = false) -> void:
	var now := clock.at(time)
	# The first frame, a new run, or a client far behind: no strikes to catch up on, and the ground as it has become.
	var jumped := _time < 0.0 or time < _time or time - _time > 5.0
	heard = move_toward(heard, 0.0 if away else 1.0, MatchClock.real_delta(delta) / LEAVE_TIME)
	if away and _time < 0.0:
		heard = 0.0  # never heard: nothing to die away
	if now.weather != _shown:
		var before := _shown
		_shown = now.weather
		_blend = -1.0  # it may have changed at once (WeatherClock.fixed)
		Hooks.emit("weather.changed", {"world": _world(), "weather": now.weather, "before": before, "seconds": now.to - time})
	var here := _def(now.weather)
	var last := _def(now.before)
	_show_air(now)
	rain = 0.0
	var wind := 1.0
	for def: WeatherDef in [last, here] if last != here else [here]:
		if def == null:
			continue
		var share: float = now.blend if def == here else 1.0 - now.blend
		_fall(def).show_share(share, heard)
		if def.wet > 0.0:
			rain += share
	for id: String in _falls.keys():
		if id != now.weather and (id != now.before or now.blend >= 1.0):
			_falls[id].queue_free()
			_falls.erase(id)
	wind = lerpf(last.wind if last else 1.0, here.wind if here else 1.0, now.blend)
	_ground(here, delta, jumped)
	_tell(rain, wind)
	if not jumped and not away:
		for s in clock.strikes(_time, time):
			_strike(s, here, eye)
	for i in range(_thunder.size() - 1, -1, -1):
		if not away and time >= _thunder[i].time:
			_clap(_thunder[i].sound, _thunder[i].volume)
			_thunder.remove_at(i)
	if jumped or away:
		_thunder.clear()
	_fade_claps()
	_time = time


func _clap(sound: String, volume_db: float) -> void:
	var player := Sfx.play(sound, volume_db)
	if player:
		_claps.append({"player": player, "loud": player.volume_linear})


## Thunder still rolling dies away with the rest of the weather.
func _fade_claps() -> void:
	for i in range(_claps.size() - 1, -1, -1):
		var player: Variant = _claps[i].player
		if not is_instance_valid(player) or player.is_queued_for_deletion():
			_claps.remove_at(i)
		else:
			player.volume_linear = _claps[i].loud * heard


func _def(id: String) -> WeatherDef:
	return Content.weathers.get(id)


func _world() -> Node:
	return _level.get_parent() if _level else null


func _fall(def: WeatherDef) -> WeatherFall:
	if not _falls.has(def.id):
		var fall := WeatherFall.make(def)
		fall.over(_level)
		add_child(fall)
		_falls[def.id] = fall
	return _falls[def.id]


func _show_air(now: Dictionary) -> void:
	if _blend == now.blend and _airs.has(now.weather) and _airs.has(now.before) and _airs.size() <= 2:
		return
	for id: String in _airs.keys():
		if id not in [now.weather, now.before]:
			_airs.erase(id)
	for id: String in [now.before, now.weather]:
		if not _airs.has(id):
			var def := _def(id)
			_airs[id] = def.over(_planet_air) if def else _planet_air
	var stepped: bool = roundi(_blend * SKY_STEPS) != roundi(now.blend * SKY_STEPS) or now.blend >= 1.0
	_blend = now.blend
	_level.show_air(mixed(_airs[now.before], _airs[now.weather], now.blend), stepped)


static func mixed(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	if t >= 1.0:
		return b
	var out := {}
	for key: String in b:
		out[key] = lerp(a[key], b[key], t)
	return out


## Wet and covered little by little; rain washes the ash off.
func _ground(here: WeatherDef, delta: float, at_once: bool) -> void:
	var want_wet := here.wet if here else 0.0
	var want_cover := here.cover if here else 0.0
	if at_once:
		wet = want_wet
		cover = want_cover
		_cover_color = here.cover_color if here else Color.BLACK
		return
	wet = move_toward(wet, want_wet, delta / (SOAK if want_wet > wet else DRY))
	var washed := 1.0 + 2.0 * want_wet
	cover = move_toward(cover, want_cover, delta / SETTLE if want_cover > cover else delta * washed / CLEAR)
	if want_cover > 0.0:
		_cover_color = _cover_color.lerp(here.cover_color, 1.0 if cover < 0.02 else minf(1.0, delta / 10.0))


## Tells every material that includes weather_surface.gdshaderinc.
func _tell(p_rain: float, wind: float) -> void:
	var there := is_inside_tree()
	RenderingServer.global_shader_parameter_set("weather_wet", wet if there else 0.0)
	RenderingServer.global_shader_parameter_set("weather_cover", cover if there else 0.0)
	RenderingServer.global_shader_parameter_set("weather_cover_color", _cover_color)
	RenderingServer.global_shader_parameter_set("weather_rain", p_rain)
	RenderingServer.global_shader_parameter_set("weather_wind", wind)
	GroundColors.rain(clampf(p_rain, 0.0, 1.0) if there else 0.0)


func _strike(s: Dictionary, def: WeatherDef, eye: Vector3) -> void:
	var ctx := {"world": _world(), "position": s.position, "seed": s.seed, "cancel": false}
	Hooks.emit("weather.strike", ctx)
	if ctx.cancel:
		return
	var at: Vector3 = ctx.position
	LightningStroke.strike(self, at, eye, ctx.seed, float(Settings.values.effects_intensity))
	var far := Vector2(at.x - eye.x, at.z - eye.z).length()
	if def.thunder_sound != "":
		_thunder.append({"time": s.time + far / SOUND_SPEED, "sound": def.thunder_sound,
			"volume": THUNDER_FAR_DB * clampf(far / WeatherClock.STRIKE_FAR, 0.0, 1.0)})
