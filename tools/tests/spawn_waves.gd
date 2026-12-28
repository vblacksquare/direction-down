extends Node
## The pace of a level (SpawnWaves): the calm it begins with, waves that grow, the stream between them, the next level
## calm again, the hook "director.wave", an even stream without waves, and that the harder a chosen difficulty is, the
## more enemies it brings, on a real server-side World with the base game. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/spawn_waves.gd

## Exact in binary, so that sums of steps end where they should.
const DT := 0.0625

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)
	Net.accepted_peers[1] = "p1"
	_world._create_player(1, "p1", true, Vector3(0.0, 0.1, 0.0))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_pace()
	_check_hook()
	_check_even()
	_check_director()
	_check_difficulties()
	Dials.restore()
	print("[test] spawn_waves: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_pace() -> void:
	var waves := SpawnWaves.new(_world)
	var calm := Dials.of("calm_time")
	var every := Dials.of("spawn_wave_every")
	_check("a level begins calm", waves.calm(), true)
	_check("... with little coming", _earn(waves, calm), 10.0 * calm * Dials.of("calm_rate"), 1.0)
	_check("... and no wave", [waves.calm(), waves.wave], [false, 0])
	var got: Array[float] = []
	for i in 4:
		got.append(_earn(waves, every))
	_check("then a wave every so often", waves.wave, 4)
	_check("the first is worth the income until the next", got[0], 10.0 * every, 10.0)
	_check("each is larger than the one before", got[0] < got[1] and got[1] < got[2] and got[2] < got[3], true)
	_check("... by the rule", got[3] / got[0], 1.0 + 3.0 * Dials.of("spawn_wave_growth"), 0.02)
	# Most of it at the head of the wave.
	var head := _earn(waves, Dials.of("spawn_wave_time"))
	var tail := _earn(waves, every - Dials.of("spawn_wave_time"))
	_check("a wave comes at once, not all the time", head > tail * 1.5, true)
	for i in 60:
		_earn(waves, every)
	_check("there is a most", waves.growth(), 1.0 + Dials.of("spawn_wave_growth_max"), 0.001)
	waves.reset()
	_check("the next level begins calm again", [waves.calm(), waves.wave, waves.growth()], [true, 0, 1.0])
	_check("... with nothing left of the last wave", _earn(waves, 1.0), 10.0 * Dials.of("calm_rate"), 0.01)


func _check_hook() -> void:
	var waves := SpawnWaves.new(_world)
	var seen: Array = []
	var no_second := func(ctx: Dictionary) -> void:
		seen.append(ctx.wave)
		if ctx.wave == 2:
			ctx.credits = 0.0
	Hooks.on("director.wave", no_second)
	waves.time = Dials.of("calm_time")
	var first := _earn(waves, Dials.of("spawn_wave_every"))
	var second := _earn(waves, Dials.of("spawn_wave_every"))
	Hooks.off("director.wave", no_second)
	_check("a mod hears of each wave", seen, [1, 2])
	_check("... and may take one away", second < first * 0.5, true)


func _check_even() -> void:
	_world.set_rule("calm_time", 0.0)
	_world.set_rule("spawn_wave_every", 0.0)
	var waves := SpawnWaves.new(_world)
	_check("without calm and waves it is an even stream", [_earn(waves, 1.0), _earn(waves, 1.0), waves.wave],
		[10.0, 10.0, 0], 0.001)
	_world.reset_rule("calm_time")
	_world.reset_rule("spawn_wave_every")


## The director goes by it.
func _check_director() -> void:
	_world.director.max_enemies = 0
	_world.difficulty = 1.0
	_world.director.level_cleared()
	var income := Dials.of("director_rate_base") + Dials.of("director_rate_per_difficulty")
	for i in roundi(1.0 / DT):
		_world.director.step(DT)
	_check("the director earns little in the calm", _world.director.credits, income * Dials.of("calm_rate"), 0.01)
	_world.director.waves.time = Dials.of("calm_time")
	_world.director.step(DT)
	_check("after it the first wave comes", _world.director.waves.wave, 1)
	_world.director.level_cleared()
	_check("another level: nothing saved, and calm", [_world.director.credits, _world.director.waves.calm()], [0.0, true])


func _check_difficulties() -> void:
	var sums: Array[float] = []
	for def: DifficultyDef in RunOptions.difficulties():
		RunOptions.select({"difficulty": def.id})
		sums.append(Dials.of("spawn_rate"))
	RunOptions.select({})
	var sorted := sums.duplicate()
	sorted.sort()
	_check("the harder, the more of them", sums, sorted)
	_check("the hardest brings half as many again", sums[-1] >= 1.5, true)


## What `seconds` bring at an income of 10 a second.
func _earn(waves: SpawnWaves, seconds: float) -> float:
	var out := 0.0
	for i in roundi(seconds / DT):
		out += waves.step(DT, 10.0)
	return out


func _check(what: String, got: Variant, want: Variant, tolerance: float = -1.0) -> void:
	var same := false
	if tolerance >= 0.0 and got is float:
		same = absf(got - want) <= tolerance
	elif tolerance >= 0.0 and got is Array:
		same = range(got.size()).all(func(i: int) -> bool: return absf(got[i] - want[i]) <= tolerance)
	else:
		same = got == want
	if not same:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
