class_name Stages
extends RefCounted
## Server: which level is played, and the way to another one in the middle of a match. The match stands still until every
## player has built the new level (or has gone, or took too long). With players to keep, the server does not stop for
## its own build: the ground is made on a thread (LevelPrep) and the level is put together over many frames.
##
## `info` is all a client needs to build the same level: {"n": counts the levels of this match, "seed", "run": the seed of
## the run, which its planets are drawn from (Journey), "stage": 0 for the first of a run, "cleared": planets cleared
## before it, "planet": PlanetDef id, "mood": PlanetMoodDef id or "", "data": a mod's own, "mode": GameModeDef id,
## "time": seconds of the run at which it begins, "options": the difficulty and modifiers (RunOptions.state())}.

var world: World
var info: Dictionary = {}
## Peers still building the level -> true.
var loading: Dictionary = {}
var _asked: Dictionary = {}
var _left := 0.0
## The next level's ground, being made, and what came in meanwhile from the peers about it.
var _prep: LevelPrep
## The level is being put together on this side.
var _putting := false
var _held: Array[Callable] = []


func _init(p_world: World) -> void:
	world = p_world


## What to play next. `reason`: "run" (a run begins) or "next" (World.change_level). Mods decide in "level.choose".
func choose(reason: String, wanted: Dictionary = {}) -> Dictionary:
	var ctx := {"world": world, "reason": reason, "stage": 0, "seed": world.run_seed, "planet": GameModeDef.now().planet, "data": {},
		"mood": "", "mode": GameModeDef.now().id}
	if reason == "run" and Journey.on():
		ctx.planet = Journey.planet_at(0, world.run_seed)
	if reason == "next":
		ctx.stage = int(info.stage) + 1
		ctx.seed = hash([info.seed, ctx.stage])
		ctx.planet = info.planet
	ctx.merge(wanted, true)
	if reason == "run":
		ctx.planet = _start_planet(ctx.planet)
	# Test switches (--test-planet=id, --test-next-planet=id): a run begins on the one, its next level is on the other.
	# Empty names the first planet, which the console cannot ("level" takes registered planets only).
	var test := "test-planet" if reason == "run" else "test-next-planet"
	if Net.has_arg(test):
		ctx.planet = Net.arg(test)
	Hooks.emit("level.choose", ctx)
	# Test switch (--mood=ID): every level of its planet takes that mood.
	if Net.has_arg("mood"):
		ctx.mood = Net.arg("mood")
	if PlanetMoodDef.named(str(ctx.planet), str(ctx.mood)) == null:
		ctx.mood = PlanetMoodDef.pick(str(ctx.planet), int(ctx.seed))
	# Test switch (--relief=flat|raised|SHAPE): every level takes that kind of relief (LevelRelief).
	if Net.has_arg("relief"):
		ctx.data = ctx.data.merged({"relief": Net.arg("relief")}, true)
	return {"n": int(info.get("n", 0)) + 1, "seed": int(ctx.seed), "run": world.run_seed, "stage": int(ctx.stage), "planet": str(ctx.planet), "mood": str(ctx.mood), "data": ctx.data,
		"cleared": world.journey.cleared if reason == "next" else 0, "mode": GameModeDef.now().id, "time": world.run_time if reason == "next" else 0.0,
		"options": RunOptions.state()}


## The developer's switch --start-planet=ID, to play a planet at once: every run begins there instead of on `drawn`,
## whether or not the planet is on the route, and the journey goes on from it. Empty names the first planet.
static func _start_planet(drawn: String) -> String:
	if not Net.has_arg("start-planet"):
		return drawn
	var id := Net.arg("start-planet")
	if id == "" or Content.planets.has(id):
		print("[server] --start-planet: the run begins on \"%s\"" % id)
		return id
	printerr("[server] unknown --start-planet '%s': there are %s" % [id, ", ".join(PackedStringArray(Content.planets.keys()))])
	return drawn


## What a journey will most likely ask for after `p_info`, for work done ahead (LevelPrep.expect). Mods may still
## choose something else: then the work is thrown away.
static func after(p_info: Dictionary) -> Dictionary:
	var stage := int(p_info.get("stage", 0)) + 1
	return {"planet": Journey.planet_after(p_info), "seed": hash([int(p_info.get("seed", 0)), stage])}


func is_current(other: Dictionary) -> bool:
	return ["seed", "stage", "planet", "mood", "data", "mode", "options"].all(func(k: String) -> bool: return other[k] == info.get(k))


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


## Whether the match stands still for a level.
func busy() -> bool:
	return preparing() or not loading.is_empty()


## Whether the level named in `info` is not there yet: nothing of it can be told to anybody.
func preparing() -> bool:
	return _prep != null or _putting


## Runs `then` once the level is there.
func hold(then: Callable) -> void:
	_held.append(then)


## Everybody in the match goes to this level.
func begin(p_info: Dictionary) -> void:
	# Half a level is no place to start the next one from: this one is finished first.
	if _putting:
		hold(begin.bind(p_info))
		return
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
	# Another one was still being made: nobody wants it any more.
	LevelPrep.give_up(_prep)
	_prep = null
	_held.clear()
	if loading.is_empty():
		world.enter_level(info)
		_done()
	else:
		_prep = LevelPrep.of_level(info)


## A peer has built level `n`.
func built(peer: int, n: int) -> void:
	if preparing():
		hold(built.bind(peer, n))
		return
	if n != int(info.n) or not loading.erase(peer):
		return
	world.send_level_state(peer)
	if loading.is_empty():
		_done()


func forget(peer: int) -> void:
	if loading.erase(peer) and loading.is_empty() and not preparing():
		_done()


func step(delta: float) -> void:
	if preparing():
		if not _putting and _prep.done():
			_arrive()
		return
	_left -= delta
	if _left <= 0.0 and not loading.is_empty():
		print("[server] %d players have not loaded the level in time" % loading.size())
		loading = {}
		_done()


## The ground is made: the server's level is put together over frames, and what was held back goes on.
func _arrive() -> void:
	var prep := _prep
	_prep = null
	_putting = true
	await world.enter_level(info, prep, true)
	_putting = false
	# Whoever was waited for may have gone meanwhile; else the last one's word, held back, ends the wait.
	var nobody := loading.is_empty()
	var held := _held
	_held = []
	for then in held:
		then.call()
	if nobody and not preparing():
		_done()


func _done() -> void:
	world.level_ready()
	# A run's first level is not a change of level: "run.started" follows.
	if int(info.stage) > 0:
		world.journey.arrived()
		world.variations.deliver_due()
		Hooks.emit("level.changed", {"world": world, "stage": info.stage, "seed": info.seed, "planet": info.planet,
			"data": info.data})
