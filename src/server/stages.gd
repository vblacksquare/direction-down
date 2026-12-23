class_name Stages
extends RefCounted
## Server: which level is played, and the way to another one in the middle of a match. The match stands still until every
## player has built the new level (or has gone, or took too long).
##
## `info` is all a client needs to build the same level: {"n": counts the levels of this match, "seed", "stage": 0 for the
## first of a run, "cleared": planets cleared before it, "planet": PlanetDef id, "data": a mod's own, "mode": GameModeDef id,
## "time": seconds of the run at which it begins, "options": the difficulty and modifiers (RunOptions.state())}.

var world: World
var info: Dictionary = {}
## Peers still building the level -> true.
var loading: Dictionary = {}
var _asked: Dictionary = {}
var _left := 0.0


func _init(p_world: World) -> void:
	world = p_world


## What to play next. `reason`: "run" (a run begins) or "next" (World.change_level). Mods decide in "level.choose".
func choose(reason: String, wanted: Dictionary = {}) -> Dictionary:
	var ctx := {"world": world, "reason": reason, "stage": 0, "seed": world.run_seed, "planet": GameModeDef.now().planet, "data": {},
		"mode": GameModeDef.now().id}
	if reason == "run" and Journey.on():
		ctx.planet = Journey.planet_at(0)
	if reason == "next":
		ctx.stage = int(info.stage) + 1
		ctx.seed = hash([info.seed, ctx.stage])
		ctx.planet = info.planet
	ctx.merge(wanted, true)
	Hooks.emit("level.choose", ctx)
	return {"n": int(info.get("n", 0)) + 1, "seed": int(ctx.seed), "stage": int(ctx.stage), "planet": str(ctx.planet), "data": ctx.data,
		"cleared": world.journey.cleared if reason == "next" else 0, "mode": GameModeDef.now().id, "time": world.run_time if reason == "next" else 0.0,
		"options": RunOptions.state()}


func is_current(other: Dictionary) -> bool:
	return ["seed", "stage", "planet", "data", "mode", "options"].all(func(k: String) -> bool: return other[k] == info.get(k))


func request(wanted: Dictionary) -> void:
	_asked = {"wanted": wanted}


## Goes to the level somebody asked for. True if it did.
func take_request() -> bool:
	if _asked.is_empty():
		return false
	var wanted: Dictionary = _asked.wanted
	_asked = {}
	begin(choose("next", wanted))
	return true


func forget_request() -> void:
	_asked = {}


## Everybody in the match goes to this level.
func begin(p_info: Dictionary) -> void:
	info = p_info
	loading = {}
	for rp: int in world.ready_peers:
		if world._reachable(rp):
			loading[rp] = true
			world.allow_loading(rp)
			world._s_level.rpc_id(rp, info)
	# Now, not after this server has built its own.
	var enet := world.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet:
		enet.host.flush()
	_left = World.LOADING_TIMEOUT_MS / 1000.0
	print("[server] level %d of the run, seed %d" % [info.stage + 1, info.seed])
	world.enter_level(info)
	if loading.is_empty():
		_done()


## A peer has built level `n`.
func built(peer: int, n: int) -> void:
	if n != int(info.n) or not loading.erase(peer):
		return
	world.send_level_state(peer)
	if loading.is_empty():
		_done()


func forget(peer: int) -> void:
	if loading.erase(peer) and loading.is_empty():
		_done()


func step(delta: float) -> void:
	_left -= delta
	if _left <= 0.0 and not loading.is_empty():
		print("[server] %d players have not loaded the level in time" % loading.size())
		loading = {}
		_done()


func _done() -> void:
	world.level_ready()
	# A run's first level is not a change of level: "run.started" follows.
	if int(info.stage) > 0:
		world.journey.arrived()
		Hooks.emit("level.changed", {"world": world, "stage": info.stage, "seed": info.seed, "planet": info.planet,
			"data": info.data})
