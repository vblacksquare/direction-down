extends Node
## The weather (WeatherClock, WeatherView): the same for everybody from the seed and the time alone, chances of a planet,
## the hooks; and on a client the air, what falls, the ground and the lightning follow it, and "clear" leaves the planet's
## air as it is. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/weather.gd

const SMALL := {"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	Hooks.on("level.rules", func(ctx: Dictionary) -> void: ctx.rules.merge(SMALL, true))
	_check("the mods have no problems", Mods.check(), [])
	_check("the four kinds, those of single planets after them", Content.weathers.keys().slice(0, 4), ["clear", "rain", "storm", "ash"])
	_check("ash comes only where it is named", Content.weathers.ash.weight, 0.0)
	# None of them covers the ground, a mod's may.
	Content.weathers["flakes"] = WeatherDef.new({"id": "flakes", "weight": 2.0, "cover": 0.6,
		"fall": {"width": 0.05, "length": 0.05, "speed": 1.0}})
	_check_clock()
	_check_lightning()
	_check_chances()
	_check_air()
	_check_client()
	_check_bad()
	print("[test] weather: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_clock() -> void:
	var one := WeatherClock.new(5)
	var late := WeatherClock.new(5)
	for t in range(0, 1500, 7):
		one.at(t)
	_check("who joins late has the same weather", late.at(1500.0), one.at(1500.0))
	_check("... and so has a new run, from its start", one.at(3.0), WeatherClock.new(5).at(3.0))
	var seen := {}
	var last := ""
	var twice := 0
	var changed := 0
	var most := 0
	for s in 1000:
		var clock := WeatherClock.new(s)
		last = ""
		var t := 0.0
		var spells := 0
		while t < 36000.0:
			var now := clock.at(t)
			if now.weather == last:
				twice += 1
			last = now.weather
			seen[last] = int(seen.get(last, 0)) + 1
			spells += 1
			t = now.to
		changed += int(spells > 1)
		most = maxi(most, spells)
	_check("all kinds come", seen.size(), 4)
	_check("never the same twice running", twice, 0)
	_check("rain comes most", seen.values().max(), seen.rain)
	_check("the weather changes once at most", most, 2)
	_check("... on one level in five (%d of 1000)" % changed, changed > 160 and changed < 240, true)
	var c := _changing()
	var first := c.at(0.0)
	_check("a run begins in full weather", first.blend, 1.0)
	var next := c.at(first.to + WeatherClock.CHANGE * 0.5)
	_check("one turns into the next", [next.before, next.blend > 0.3 and next.blend < 0.7], [first.weather, true])
	_check("... completely", c.at(first.to + WeatherClock.CHANGE).blend, 1.0)
	_check("... and stays", c.at(36000.0).weather, c.at(first.to).weather)
	var later := WeatherClock.new(c._seed, {"time": 600.0})
	_check("a later level of the run begins with its own first weather", later.at(600.0),
		{"weather": first.weather, "before": first.weather, "blend": 1.0, "from": 600.0, "to": 600.0 + first.to, "n": 0})


## A clock whose weather changes, into `into` if given.
func _changing(into: String = "") -> WeatherClock:
	for s in 10000:
		var clock := WeatherClock.new(s)
		var first := clock.at(0.0)
		if first.to < INF and (into == "" or clock.at(first.to).weather == into):
			return clock
	return null


func _check_lightning() -> void:
	var clock := _changing("storm")
	var t: float = clock.at(0.0).to
	var end := t + 150.0
	var whole := clock.strikes(t, end)
	_check("a storm has lightning", whole.size() > 4, true)
	var parts: Array = []
	var at := t
	while at < end:
		var to := minf(at + 0.37, end)
		parts.append_array(clock.strikes(at, to))
		at = to
	_check("frame by frame none is lost or doubled", parts, whole)
	_check("they strike outside the fight", whole.all(func(s: Dictionary) -> bool: return s.position.length() >= WeatherClock.STRIKE_NEAR), true)
	_check("none in other weather", clock.strikes(maxf(t - 40.0, 0.0), maxf(t - 1.0, 0.5)), [])


func _check_chances() -> void:
	Content.planets["wet"] = PlanetDef.new({"id": "wet", "weather": {"rain": 1.0}})
	var clock := WeatherClock.new(3, {"planet": "wet"})
	_check("a planet has its own weather", [clock.at(0.0).weather, clock.at(2000.0).weather], ["rain", "rain"])
	for chance: float in [0.0, 1.0]:
		Content.planets["wet"] = PlanetDef.new({"id": "wet", "weather_change": chance})
		_check("... and its own chance of a change: %s" % chance, range(50).all(func(s: int) -> bool:
			return (WeatherClock.new(s, {"planet": "wet"}).at(0.0).to < INF) == (chance > 0.0)), true)
	Content.planets.erase("wet")
	var force := func(ctx: Dictionary) -> void:
		ctx.weather = "flakes"
		ctx.seconds = 50.0
	Hooks.on("weather.choose", force)
	clock = WeatherClock.new(3)
	_check("a mod chooses", [clock.at(0.0).weather, clock.at(0.0).to], ["flakes", 50.0])
	Hooks.off("weather.choose", force)
	var kept := Content.weathers
	Content.weathers = {}
	_check("without any the sky stays as it is", WeatherClock.new(3).at(100.0).weather, WeatherClock.NONE)
	Content.weathers = kept


func _check_air() -> void:
	var base := LevelAtmosphere.DEFAULTS
	_check("clear is the planet's own air", Content.weathers.clear.over(base), base)
	for id: String in ["rain", "storm"]:
		var air: Dictionary = Content.weathers[id].over(base)
		_check("%s is darker" % id, air.sky_horizon.get_luminance() < base.sky_horizon.get_luminance() and air.sun_energy < base.sun_energy, true)
		_check("%s keeps the numbers in range" % id, air.cloud_cover <= 1.0 and air.fog_max <= 1.0, true)
	var wet_air: Dictionary = Content.weathers.rain.over(base)
	var storm_air: Dictionary = Content.weathers.storm.over(base)
	_check("rain lies between a clear sky and a storm", wet_air.sky_horizon.get_luminance() > storm_air.sky_horizon.get_luminance()
		and wet_air.sun_energy > storm_air.sun_energy and wet_air.fog_end > storm_air.fog_end, true)
	var rain: Color = wet_air.fog_color
	_check("rain keeps the cold light", rain.b > rain.r * 1.15, true)


func _check_client() -> void:
	# All kinds in turn.
	var turn := func(ctx: Dictionary) -> void:
		ctx.weather = Content.weathers.keys()[ctx.n % Content.weathers.size()]
		ctx.seconds = 120.0
	Hooks.on("weather.choose", turn)
	var level := Level.new()
	add_child(level)
	level.build(1, true)
	var view: WeatherView = level.get_node("Weather")
	var heard: Array = []
	var note := func(ctx: Dictionary) -> void: heard.append(ctx.weather)
	Hooks.on("weather.changed", note)
	var t := 0.0
	var visited := {}
	while visited.size() < 4 and t < 6000.0:
		var now := level.weather.at(t)
		# Whole seconds: a jump of more than five starts afresh.
		while t < now.to:
			level.update_local(Vector3.ZERO, 1.0, t)
			t += 1.0
		var def: WeatherDef = Content.weathers[now.weather]
		var air: Dictionary = def.over(LevelAtmosphere.DEFAULTS)
		_check("%s: the light" % def.id, [level._sun.light_energy, level._env.adjustment_saturation],
			[_single(air.sun_energy), _single(air.saturation)])
		_check("%s: the sky" % def.id, level._sky_mat.get_shader_parameter("horizon_color"), air.sky_horizon)
		_check("%s: the haze" % def.id, level._env.fog_light_color.is_equal_approx(air.fog_color), true)
		_check("%s: only it falls" % def.id, view._falls.keys(), [def.id])
		_check("%s: something falls" % def.id, view._falls[def.id].get_child_count() > 0, not def.fall.is_empty())
		_check("%s: the ground is wet" % def.id, view.wet >= def.wet, true)
		_check("%s: the ground is covered" % def.id, view.cover >= def.cover, true)
		visited[now.weather] = true
	_check("each was there", visited.size(), 4)
	_check("mods hear of each", heard.size() >= 4 and heard[0] == level.weather.at(0.0).weather, true)
	Hooks.off("weather.changed", note)
	# Lightning comes and goes.
	while level.weather.at(t).weather != "storm":
		t = level.weather.at(t).to
	level.update_local(Vector3.ZERO, 0.1, t)
	var strokes := 0
	for i in 600:
		t += 0.1
		level.update_local(Vector3.ZERO, 0.1, t)
		for c in view.get_children():
			if c is LightningStroke:
				strokes += 1
				c._process(1.0)
				c.free()
	_check("lightning is drawn", strokes > 2, true)
	Hooks.off("weather.choose", turn)
	level.free()


func _check_bad() -> void:
	var before := Mods.problems.size() if "problems" in Mods else 0
	var bad := WeatherDef.new({"id": "bad", "air": {"sun_energy": "much", "sun_pitch": 2.0, "nothing": 1.0}, "min_time": 1.0})
	_check("nonsense in the air is left out", bad.over(LevelAtmosphere.DEFAULTS), LevelAtmosphere.DEFAULTS)
	_check("a spell is longer than the change", bad.min_time >= WeatherClock.CHANGE * 2.0 and bad.max_time >= bad.min_time, true)
	_check("(nothing reported by a bare definition)", (Mods.problems.size() if "problems" in Mods else 0) == before, true)


## As a 32-bit property gives it back.
func _single(v: float) -> float:
	return PackedFloat32Array([v])[0]


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
