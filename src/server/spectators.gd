class_name Spectators
extends RefCounted
## Server: who watches the run instead of playing it. A spectator is a player that is not alive: it died,
## or it joined a run that was already under way (Player.waiting: it has no body). Either way it is no
## target and counts for nothing, and World.revive_player or the next run brings it back.

var world: World
## A new player joining this far into the run or earlier spawns alive, so that friends who load slowly are
## not punished, seconds of run time: the rule "late_join_grace", unless --late-join-grace=SEC fixes it (>= 0).
var late_join_grace := -1.0
## Run time at which the run's first player entered; negative while nobody has played this run.
var _run_started_at := -1.0


func _init(p_world: World) -> void:
	world = p_world
	late_join_grace = float(Net.arg("late-join-grace", "-1"))


## The run has reached another planet: the grace for newcomers begins anew (Journey).
func arrived() -> void:
	if _run_started_at >= 0.0:
		_run_started_at = world.run_time


## For a new run.
func reset() -> void:
	_run_started_at = -1.0 if world.players.is_empty() else 0.0


## Called for a player entering the world, after it is set up. `returning`: its state of this run was
## restored, so it is as it left.
func entered(p: Player, returning: bool) -> void:
	# The first one in has nobody to watch: the run is theirs, whatever the clock says.
	if _run_started_at < 0.0:
		_run_started_at = world.run_time
	if world.run_over:
		return
	var grace := late_join_grace if late_join_grace >= 0.0 else Dials.of("late_join_grace")
	if not returning and world.run_time - _run_started_at > grace:
		p.alive = false
		p.waiting = true
		p.hp = 0.0
		p.clear_barriers()
		started(p, "joined")
	elif returning and not p.alive:
		started(p, "rejoined")


## `p` has started to watch: `reason` is "died", "joined" (late) or "rejoined" (came back dead).
func started(p: Player, reason: String) -> void:
	print("[server] %s is spectating (%s)" % [p.player_name, reason])
	Hooks.emit("player.spectating", {"world": world, "player": {"kind": "player", "id": p.peer_id}, "reason": reason})


## A spectator says whom it watches.
func watch(p: Player, target: int) -> void:
	if not p.alive and world.players.has(target):
		p.watching = target


## The player around whom `p` sees the world: itself while alive, else the living one it watches. Until
## its choice arrives, or when the watched one falls, the living player with the lowest id, like the client's.
func viewpoint(p: Player) -> Player:
	if p.alive:
		return p
	var target: Player = world.players.get(p.watching)
	if target and target.alive:
		return target
	var ids: Array = world.players.keys()
	ids.sort()
	for id: int in ids:
		if (world.players[id] as Player).alive:
			return world.players[id]
	return p
