extends RefCounted
## The weather Claude calls. The game's own is seen by everybody; fog and darkness are drawn only for who has the mod
## "Claude Director Sky", which brings them to clients: for the others the sky stays as it was.

const OWN := "own"
## The name Claude uses -> WeatherDef id.
const KINDS := {"clear": "clear", "rain": "rain", "storm": "storm", "ash": "ash", "fog": "claude_fog", "darkness": "claude_darkness"}
const NEEDS_MOD: Array[String] = ["fog", "darkness"]
## Longer than one weather takes to turn into another (14 s).
const REST := 20.0
const LASTS := [20.0, 300.0, 90.0]

var world: World
var now := ""

var _until := 0.0
var _next_at := 0.0


func _init(p_world: World) -> void:
	world = p_world


func turn(kind: String, seconds: float) -> Dictionary:
	if kind != OWN and not (KINDS.has(kind) and Content.weathers.has(KINDS[kind])):
		return {"error": "weather is own or one of %s" % ", ".join(KINDS.keys())}
	if world.run_time < _next_at:
		return {"error": "the sky is still turning; again in %d s" % ceili(_next_at - world.run_time)}
	if kind == OWN:
		if now == "":
			return {"done": "it was the planet's own already"}
		_let_go()
		return {"done": "the planet's own weather comes back"}
	if not world.set_weather(KINDS[kind]):
		return {"error": "there is no sky here now"}
	now = kind
	_until = world.run_time + seconds
	_next_at = world.run_time + REST
	var out := {"done": "%s for %d s, here in about 14 s" % [kind, int(seconds)]}
	if kind in NEEDS_MOD:
		out["note"] = "seen only by players who have the mod Claude Director Sky"
	return out


func step() -> void:
	if now != "" and world.run_time >= _until:
		_let_go()


## Another level has its own sky.
func forget() -> void:
	now = ""
	_next_at = 0.0


func release() -> void:
	if now != "":
		_let_go()


func _let_go() -> void:
	now = ""
	_next_at = world.run_time + REST
	world.set_weather("")
