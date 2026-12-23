class_name TideClock
extends RefCounted
## When the sea of a planet that has a tide (PlanetDef.tide) is out, when it is announced, when it comes in and goes.
## It follows from the level's seed and the time of the run alone, like the weather: the server and every client, also
## one that joins late, have the same sea and nothing is sent.

## What a planet's "tide" may say; a range is a Vector2(least, most), drawn anew every time round.
const DEFAULTS := {
	## Height of the sea when it is out and when it is in, metres (the flat ground of a level is 0).
	"low": -1.15,
	"high": -0.15,
	## Whoever stands in it keeps this share of the speed at `full_depth` metres of water, less of the loss in less.
	"slow": 0.6,
	"full_depth": 0.45,
	## Seconds: before the first warning of a level, the sea out between two tides, the warning, the rise, the sea in,
	## the fall.
	"first": Vector2(45.0, 65.0),
	"calm": Vector2(55.0, 80.0),
	"warning": 12.0,
	"rise": 14.0,
	"hold": Vector2(28.0, 42.0),
	"fall": 14.0,
}

const LOW := "low"
const WARNING := "warning"
const RISING := "rising"
const HIGH := "high"
const FALLING := "falling"

var rules: Dictionary = {}
var _seed := 0
var _start := 0.0
var _rng := RandomNumberGenerator.new()
## The round the clock stands in: {"n", "from", "parts": [[phase, seconds], ...], "to"}.
var _round: Dictionary = {}


## p_start: the time of the run at which the level began. changes: what differs from DEFAULTS.
func _init(p_seed: int, p_start: float, changes: Dictionary = {}) -> void:
	_seed = p_seed
	_start = p_start
	rules = complete(changes)


## DEFAULTS with the fields of `changes` over them; one of the wrong type is left out.
static func complete(changes: Dictionary) -> Dictionary:
	var out := DEFAULTS.duplicate()
	for key: String in changes:
		if fits(key, changes[key]):
			out[key] = changes[key]
	return out


static func fits(key: String, value: Variant) -> bool:
	if not DEFAULTS.has(key):
		return false
	if value is float or value is int:
		return true
	return value is Vector2 and DEFAULTS[key] is Vector2


## The sea at `time` seconds of the run: {"phase", "height" (metres), "left" (seconds until the next phase), "n" (how
## many tides came before this one)}.
func at(time: float) -> Dictionary:
	time = maxf(time, _start)
	if _round.is_empty() or time < float(_round.from):
		_round = _make(0, _start)
	while time >= float(_round.to):
		_round = _make(int(_round.n) + 1, float(_round.to))
	var t: float = time - float(_round.from)
	var phase := LOW
	var into := 0.0
	var seconds := 0.0
	for part: Array in _round.parts:
		phase = part[0]
		seconds = part[1]
		if t < seconds:
			into = t
			break
		t -= seconds
	var low := float(rules.low)
	var high := float(rules.high)
	var height := low
	match phase:
		RISING:
			height = lerpf(low, high, smoothstep(0.0, seconds, into))
		HIGH:
			height = high
		FALLING:
			height = lerpf(high, low, smoothstep(0.0, seconds, into))
	return {"phase": phase, "height": height, "left": maxf(seconds - into, 0.0), "n": _round.n}


## Share of the speed kept by whoever has their feet `depth` metres under the surface.
func share(depth: float) -> float:
	if depth <= 0.0:
		return 1.0
	var full := maxf(float(rules.full_depth), 0.05)
	return lerpf(1.0, clampf(float(rules.slow), 0.1, 1.0), clampf(depth / full, 0.0, 1.0))


func _make(n: int, from: float) -> Dictionary:
	_rng.seed = hash([_seed, "tide", n])
	var parts := [[LOW, _draw("first" if n == 0 else "calm")], [WARNING, _draw("warning")], [RISING, _draw("rise")],
		[HIGH, _draw("hold")], [FALLING, _draw("fall")]]
	var total := 0.0
	for part: Array in parts:
		total += part[1]
	return {"n": n, "from": from, "parts": parts, "to": from + maxf(total, 1.0)}


func _draw(key: String) -> float:
	var v: Variant = rules[key]
	return maxf(_rng.randf_range(v.x, v.y) if v is Vector2 else float(v), 0.0)
