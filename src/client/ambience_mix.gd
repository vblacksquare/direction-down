class_name AmbienceMix
extends RefCounted
## What of the place's sound is heard now: how loud each loop is, when the next call comes and which it is. Only
## numbers, no sound and no world: Soundscape feeds it what surrounds the listener and plays what it says.
##
## The planet answers to the run. `toll` (0..1) is how much of it is spent: difficulty and how much was killed. The
## calls get rarer with it, the living goes (AmbienceDef.fades) and late in a run little but the wind is left. A
## fight hushes what is shy; it comes back slowly. After the boss dies there is a moment of real silence.

## Seconds a loop takes to come in and to go.
const FADE_IN := 4.0
const FADE_OUT := 3.0
## Enemies this close count as a fight, metres; this many of them hush everything shy.
const FIGHT_RADIUS := 30.0
const FIGHT_FULL := 5
## The music intensity (Music.level) from which it is too heavy to hear a call over.
const HEAVY_FROM := 0.4
const HEAVY_FULL := 0.65
## A hush comes in this fast; it holds for CALM seconds after the last of the fight, then lifts over LIFT seconds.
const HUSH_IN := 1.5
const CALM := 8.0
const LIFT := 22.0
## A call waits while the hush is above this.
const CALL_HUSH := 0.3
## Seconds between two calls at the start of a run; (1 + SPENT_STRETCH) times that once the planet is spent.
const GAP := Vector2(14.0, 30.0)
const SPENT_STRETCH := 2.5
## The first call of a level, and the wait after a hush or silence has stopped one, seconds.
const FIRST := Vector2(7.0, 16.0)
const RETRY := Vector2(3.0, 9.0)
## Difficulty at which its share of the toll is full (it starts at 1), and the kills at which theirs is.
const DIFFICULTY_FULL := 4.0
const KILLS_FULL := 500.0
const DIFFICULTY_SHARE := 0.7
const KILLS_SHARE := 0.5
## The silence after the boss: how long, and how long the sound then takes to come back.
const SILENCE := 8.0
const RECOVER := 12.0
## Under water, what is not of the water is this much quieter.
const UNDERWATER_DUCK := 0.85

## id -> how loud the loop is now, 0 to 1 (before AmbienceDef.volume_db).
var levels: Dictionary = {}
## 0 calm, 1 everything shy is silent.
var hush := 0.0
## 1 during the silence, then down to 0.
var silence := 0.0
var rng := RandomNumberGenerator.new()
var _calm_for := CALM
var _silent_for := 0.0
var _call_in := -1.0
var _last_call := ""
## id -> seconds before it may be heard again.
var _resting: Dictionary = {}


func _init(p_seed: int = 0) -> void:
	if p_seed != 0:
		rng.seed = p_seed
	else:
		rng.randomize()


## How much of the planet is spent, 0 to 1.
static func toll(difficulty: float, kills: int, boss_dead: bool = false) -> float:
	if boss_dead:
		return 1.0
	var grown := clampf((difficulty - 1.0) / (DIFFICULTY_FULL - 1.0), 0.0, 1.0)
	var cleared := clampf(float(kills) / KILLS_FULL, 0.0, 1.0)
	return clampf(grown * DIFFICULTY_SHARE + cleared * KILLS_SHARE, 0.0, 1.0)


## How much of a fight there is, 0 to 1, from the enemies close by and the music.
static func fight(near: int, music: float) -> float:
	return maxf(clampf(float(near) / FIGHT_FULL, 0.0, 1.0), smoothstep(HEAVY_FROM, HEAVY_FULL, music))


## A new level: nothing of the last one is heard or remembered.
func reset() -> void:
	levels.clear()
	hush = 0.0
	silence = 0.0
	_calm_for = CALM
	_silent_for = 0.0
	_call_in = -1.0
	_resting.clear()


## Real silence now, for `seconds`.
func silence_for(seconds: float = SILENCE) -> void:
	_silent_for = maxf(_silent_for, seconds)
	silence = 1.0
	hush = 1.0
	_calm_for = 0.0


## One frame. ctx: "places" (name -> 0..1), "planet" (id, "" the first), "own" (the planet's list or []), "weather"
## (id), "difficulty", "toll", "fight" (0..1), "volume" (id -> a factor, for mods), "calls" (false: none now).
## Returns the id of the call to play now, "" for none.
func step(delta: float, ctx: Dictionary) -> String:
	_step_hush(delta, float(ctx.get("fight", 0.0)))
	var around: Dictionary = ctx.get("places", {})
	var spent: float = ctx.get("toll", 0.0)
	var volume: Dictionary = ctx.get("volume", {})
	var under := clampf(float(around.get("underwater", 0.0)), 0.0, 1.0)
	var calls: Array = []
	var seen := {}
	for def: AmbienceDef in Content.ambiences.values():
		seen[def.id] = true
		var on := def.belongs(str(ctx.get("planet", "")), ctx.get("own", []), str(ctx.get("weather", "")),
			float(ctx.get("difficulty", 1.0)))
		var much := def.presence(around) if on else 0.0
		much *= clampf(1.0 - def.fades * spent, 0.0, 2.0) * float(volume.get(def.id, 1.0))
		if not ("underwater" in def.places):
			much *= 1.0 - UNDERWATER_DUCK * under
		if def.kind == AmbienceDef.CALL:
			if much * def.weight > 0.001:
				calls.append([def, much * def.weight])
			continue
		var want := much * (1.0 - def.shy * hush) * (1.0 - silence)
		var now: float = levels.get(def.id, 0.0)
		var time := FADE_IN if want > now else (FADE_OUT if silence < 1.0 else 1.0)
		levels[def.id] = move_toward(now, want, delta / time)
	for id: String in levels.keys():
		if not seen.has(id):
			levels.erase(id)
	return _step_calls(delta, calls, spent, bool(ctx.get("calls", true)))


func _step_hush(delta: float, fighting: float) -> void:
	if _silent_for > 0.0:
		_silent_for -= delta
		silence = 1.0
	else:
		silence = move_toward(silence, 0.0, delta / RECOVER)
	if fighting >= hush and fighting > 0.0:
		hush = move_toward(hush, fighting, delta / HUSH_IN)
		_calm_for = 0.0
		return
	_calm_for += delta
	if _calm_for >= CALM:
		hush = move_toward(hush, fighting, delta / LIFT)


func _step_calls(delta: float, calls: Array, spent: float, allowed: bool) -> String:
	for id: String in _resting.keys():
		_resting[id] -= delta
		if _resting[id] <= 0.0:
			_resting.erase(id)
	if _call_in < 0.0:
		_call_in = rng.randf_range(FIRST.x, FIRST.y)
	if not allowed:
		return ""
	_call_in -= delta
	if _call_in > 0.0:
		return ""
	_call_in = rng.randf_range(RETRY.x, RETRY.y)
	if hush > CALL_HUSH or silence > 0.0:
		return ""
	var ready := calls.filter(func(c: Array) -> bool: return not _resting.has(c[0].id))
	# Never the same one twice in a row, if there is another.
	var others := ready.filter(func(c: Array) -> bool: return c[0].id != _last_call)
	if not others.is_empty():
		ready = others
	if ready.is_empty():
		return ""
	var total := 0.0
	for c: Array in ready:
		total += c[1]
	var roll := rng.randf() * total
	var picked: AmbienceDef = ready[-1][0]
	for c: Array in ready:
		roll -= c[1]
		if roll <= 0.0:
			picked = c[0]
			break
	_last_call = picked.id
	_resting[picked.id] = picked.cooldown
	_call_in = rng.randf_range(GAP.x, GAP.y) * (1.0 + SPENT_STRETCH * spent)
	return picked.id


## Where a call comes from, round `listener`.
func place_call(def: AmbienceDef, listener: Vector3) -> Vector3:
	var turn := rng.randf() * TAU
	var far := rng.randf_range(def.distance.x, def.distance.y)
	return listener + Vector3(cos(turn) * far, rng.randf_range(def.height.x, def.height.y), sin(turn) * far)
