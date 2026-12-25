class_name LoadControl
extends RefCounted
## Server: eases off while its ticks run over budget. First the swarm mind takes more enemies and its members think less
## often (SwarmMind.COARSE); then the director spawns less often and far enemies think less often, a level at a time;
## all of it comes back once there is room again. More cores for the tick come before any of it (ServerCores): while they
## are being tried nothing is taken from the match. The budget is the server setting
## "tick_budget_ms" (server.cfg, or --tick-budget=MS; 0 turns this off).
##
## Hook "server.load" (ctx.level, spawn_scale, far, lod_every) on every change of level: mods may change
## what a level does.

const DEFAULT_BUDGET_MS := 12.0
## What each level does, from no load shedding to the most: the director's pace, how far from every player
## an enemy counts as far (metres), every how many steps a far one thinks, and how coarse the swarm mind is.
const LEVELS: Array[Dictionary] = [
	{"spawn_scale": 1.0, "far": 45.0, "lod_every": 3, "flock": 0},
	{"spawn_scale": 1.0, "far": 45.0, "lod_every": 3, "flock": 1},
	{"spawn_scale": 0.7, "far": 35.0, "lod_every": 4, "flock": 1},
	{"spawn_scale": 0.45, "far": 28.0, "lod_every": 5, "flock": 2},
	{"spawn_scale": 0.25, "far": 22.0, "lod_every": 6, "flock": 2},
]
## Ticks averaged per decision (one second).
const WINDOW := 60
## Room again: an average under this share of the budget, this many windows in a row.
const CALM_SHARE := 0.7
const CALM_WINDOWS := 3

var world: World
## Milliseconds a server tick may take on average; 0: never ease off.
var budget_ms := DEFAULT_BUDGET_MS
var level := 0
var spawn_scale := 1.0
var _sum := 0.0
var _count := 0
var _calm := 0


func _init(p_world: World) -> void:
	world = p_world


## The duration of one server tick, microseconds.
func record(usec: int) -> void:
	if budget_ms <= 0.0:
		return
	_sum += usec / 1000.0
	_count += 1
	if _count < WINDOW:
		return
	var average := _sum / _count
	_sum = 0.0
	_count = 0
	if average > budget_ms:
		_calm = 0
		if not world.cores.hopeful():
			_set_level(level + 1)
	elif average < budget_ms * CALM_SHARE:
		_calm += 1
		if _calm >= CALM_WINDOWS:
			_calm = 0
			_set_level(level - 1)
	else:
		_calm = 0


func set_budget(ms: float) -> void:
	budget_ms = maxf(ms, 0.0)
	if budget_ms == 0.0:
		_set_level(0)


func _set_level(value: int) -> void:
	value = clampi(value, 0, LEVELS.size() - 1)
	if value == level:
		return
	level = value
	var ctx: Dictionary = LEVELS[level].duplicate()
	ctx["level"] = level
	Hooks.emit("server.load", ctx)
	spawn_scale = float(ctx.spawn_scale)
	world.enemies.far = float(ctx.far)
	world.enemies.lod_every = maxi(int(ctx.lod_every), 1)
	world.enemies.mind.coarse = clampi(int(ctx.flock), 0, SwarmMind.COARSE.size() - 1)
	print("[server] load level %d: spawns x%.2f, far enemies from %.0f m every %d steps, swarm mind %d" % [level,
		spawn_scale, world.enemies.far, world.enemies.lod_every, world.enemies.mind.coarse])
