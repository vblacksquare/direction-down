class_name WeatherClock
extends RefCounted
## When which weather comes on a level, and where its lightning strikes. A level keeps the weather it begins with, or
## (PlanetDef.weather_change) it turns once into another. It follows from the level's seed and the time of
## the run alone, so the server and every client, also one that joins late, have the same weather and nothing is sent.

## Seconds one weather takes to turn into the next.
const CHANGE := 14.0
## The chance that the weather of a level changes at all, unless its planet has another.
const CHANGE_CHANCE := 0.2
## No weather at all: what a level has when no mod registers any.
const NONE := ""
## Lightning strikes this far (metres) from the middle of the map.
const STRIKE_NEAR := 130.0
const STRIKE_FAR := 900.0

## Weather that stands all the time whatever the clock says (a console command, see Cheats); NONE: the clock's own.
static var fixed := NONE

var _seed := 0
var _info: Dictionary = {}
var _rng := RandomNumberGenerator.new()
## The weather the server has called over the clock's own (World.set_weather): {"weather" ("" let go), "before", "since"},
## empty when nobody has.
var called: Dictionary = {}
## The spell of weather the clock stands in, and the one before it: {"n", "weather", "from", "to"}.
var _now: Dictionary = {}
var _before: Dictionary = {}


## info: of the level (Stages.info).
func _init(p_seed: int, info: Dictionary = {}) -> void:
	_seed = p_seed
	_info = info


## The weather at `time` seconds of the run: {"weather": id, "before": id, "blend": 0..1 of the way from `before`,
## "from", "to": when this spell began and ends, "n": how many came before it}.
func at(time: float) -> Dictionary:
	var start := float(_info.get("time", 0.0))
	time = maxf(time, start)
	if _now.is_empty() or time < _now.from:
		_rng.seed = hash([_seed, "weather"])
		_before = {}
		_now = _next({}, start)
	while time >= _now.to:
		_before = _now
		_now = _next(_now, _now.to)
	if Content.weathers.has(fixed):
		return {"weather": fixed, "before": fixed, "blend": 1.0, "from": _now.from, "to": _now.to, "n": _now.n}
	if not called.is_empty():
		var share := smoothstep(0.0, CHANGE, time - float(called.since))
		if Content.weathers.has(called.weather):
			return {"weather": called.weather, "before": called.before, "blend": share, "from": called.since, "to": INF,
				"n": _now.n}
		if share < 1.0 and Content.weathers.has(called.before):
			return {"weather": _now.weather, "before": called.before, "blend": share, "from": _now.from, "to": _now.to,
				"n": _now.n}
	var first := _before.is_empty()
	return {"weather": _now.weather, "before": _now.weather if first else _before.weather,
		"blend": 1.0 if first else smoothstep(0.0, CHANGE, time - _now.from), "from": _now.from, "to": _now.to, "n": _now.n}


## The strokes of lightning later than `after` and up to `until`: [{"time", "position" (the ground under it), "seed"}].
func strikes(after: float, until: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var spell := at(until)
	var def: WeatherDef = Content.weathers.get(spell.weather)
	if def == null or def.lightning <= 0.0:
		return out
	# One in every slot of `lightning` seconds, somewhere in it.
	var slot: float = def.lightning
	for k in range(maxi(floori((after - spell.from) / slot), 0), floori((until - spell.from) / slot) + 1):
		var r := RandomNumberGenerator.new()
		r.seed = hash([_seed, "lightning", spell.n, k])
		var time: float = spell.from + (k + r.randf()) * slot
		if time <= after or time > until or time < spell.from + CHANGE * 0.6 or time > spell.to:
			continue
		var way := r.randf() * TAU
		var far := lerpf(STRIKE_NEAR, STRIKE_FAR, r.randf() ** 1.5)
		out.append({"time": time, "position": Vector3(cos(way) * far, 0.0, sin(way) * far), "seed": r.randi()})
	return out


## The chances of every weather on a planet, under one of its moods or none: id -> weight.
static func chances(planet: PlanetDef, mood: PlanetMoodDef = null) -> Dictionary:
	var out := {}
	for def: WeatherDef in Content.weathers.values():
		out[def.id] = def.weight
	var own: Dictionary = mood.weather if mood and not mood.weather.is_empty() else (planet.weather if planet else {})
	if not own.is_empty():
		for id: String in out:
			out[id] = float(own.get(id, 0.0))
	return out


func _next(last: Dictionary, from: float) -> Dictionary:
	var n := int(last.get("n", -1)) + 1
	var planet: PlanetDef = Content.planets.get(_info.get("planet", ""))
	var odds := chances(planet, PlanetMoodDef.named(str(_info.get("planet", "")), str(_info.get("mood", ""))))
	# Not the same one twice running, if there is another.
	var others := odds.duplicate()
	others.erase(last.get("weather", NONE))
	var picked := _pick(others)
	if picked == NONE:
		picked = _pick(odds)
	var def: WeatherDef = Content.weathers.get(picked)
	var changes := _rng.randf() < (planet.weather_change if planet else CHANGE_CHANCE)
	var seconds := _rng.randf_range(def.min_time, def.max_time) if def and n == 0 and changes else INF
	var ctx := {"seed": _seed, "stage": _info.get("stage", 0), "planet": _info.get("planet", ""), "data": _info.get("data", {}),
		"mood": _info.get("mood", ""), "n": n, "time": from, "before": last.get("weather", NONE), "weather": picked, "seconds": seconds}
	Hooks.emit("weather.choose", ctx)
	# Test switch (--weather=ID): this one all the time.
	if Net.has_arg("weather"):
		ctx.weather = Net.arg("weather")
	if not Content.weathers.has(ctx.weather):
		ctx.weather = picked
	return {"n": n, "weather": ctx.weather, "from": from, "to": from + maxf(float(ctx.seconds), CHANGE * 2.0)}


func _pick(odds: Dictionary) -> String:
	var ids := odds.keys()
	ids.sort()  # the same whatever order the mods came in
	var total := 0.0
	for id: String in ids:
		total += maxf(odds[id], 0.0)
	var roll := _rng.randf() * total
	for id: String in ids:
		var w := maxf(odds[id], 0.0)
		if w > 0.0 and roll < w:
			return id
		roll -= w
	return NONE
