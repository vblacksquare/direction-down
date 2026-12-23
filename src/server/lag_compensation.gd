class_name LagCompensation
extends RefCounted
## Server: checks a player's hits against the enemies as that player saw them.
##
## Which time that was. EnemyView moves each enemy from where it is drawn to its newest position over the
## time between its last two updates (EnemyReplicator sends near enemies every snapshot, far ones less often).
## So when `s` ticks have passed since the newest enemy packet, of server tick T, an enemy updated every
## `n` ticks is drawn where it was at T + s - n: neither T (the client is still on its way there) nor the
## fixed NetConst.INTERP_DELAY that remote players use. The client sends T + s with every input frame (the
## "view tick"); n is per enemy and the server knows it from what it sent that client
## (EnemyReplicator.intervals), so it is not the client's to claim.
##
## The view tick is trusted only as far as the peer's connection explains it: `now - view` may not exceed the
## round trip ENet measures, plus the input frames still queued, plus SLACK_TICKS; and nothing is rewound by
## more than MAX_REWIND_TICKS. A modified client can at most shift its own aim inside that window.
## Damage, death and everything that follows apply to the present.
##
## The history is flat packed arrays, SAMPLES per enemy slot, grown only when the number of slots grows.
## Each sample carries the slot's generation, so an enemy that took a dead one's slot is not found in the past.

## The most anything is rewound: 250 ms.
const MAX_REWIND_TICKS := 15
## What seen_velocity is measured over, ticks.
const VELOCITY_TICKS := 4
## One sample per enemy step (30 per second): enough to reach MAX_REWIND_TICKS back and a little more.
const SAMPLES := 10
## On top of the measured round trip: client and server frame steps, the spacing of snapshots and jitter.
const SLACK_TICKS := 6
const _GROW := 64
const TICKS_PER_MS := 0.06
## A position in seen_by() of an enemy the player could not see: nothing is hit there.
const UNSEEN := Vector3(INF, INF, INF)

var world: World
## --no-lag-compensation turns it off (to compare).
var enabled := true
## --sim-lag given to the server too: latency the clients add above what ENet can measure (NetSim).
var sim_lag_ms := 0.0
## The player whose ability is running (its use, its hooks and the World.after calls it schedules), 0: nobody.
var shooter := 0

var _slots := 0
## Indexed slot * SAMPLES + sample. _gen holds the generation + 1, or 0 for an empty slot.
var _pos := PackedVector3Array()
var _gen := PackedInt32Array()
var _ticks := PackedInt32Array()  # per sample: the server tick it was taken at
var _newest := -1
var _count := 0
var _seen := PackedVector3Array()
## What is looked from: the view tick, the present tick and how often each enemy is sent to that client.
var _view := 0
var _now := 0
var _intervals := PackedByteArray()
## Per age in ticks (0..MAX_REWIND_TICKS), for one rewind: the sample at or before that time (-1: none), the
## one after it (-1: none) and how far between them it lies.
var _before := PackedInt32Array()
var _after := PackedInt32Array()
var _between := PackedFloat32Array()


func _init(p_world: World) -> void:
	world = p_world
	enabled = not Net.has_arg("no-lag-compensation")
	sim_lag_ms = maxf(float(Net.arg("sim-lag", "0")), 0.0)
	_ticks.resize(SAMPLES)
	_before.resize(MAX_REWIND_TICKS + 1)
	_after.resize(MAX_REWIND_TICKS + 1)
	_between.resize(MAX_REWIND_TICKS + 1)


## Takes the enemies' positions as they are at `tick`. Call after they have moved, before the snapshot.
func record(tick: int) -> void:
	var e := world.enemies
	if e.size > _slots:
		_slots = (e.size + _GROW - 1) / _GROW * _GROW
		_pos.resize(_slots * SAMPLES)
		_gen.resize(_slots * SAMPLES)
		_seen.resize(_slots)
	_newest = (_newest + 1) % SAMPLES
	_count = mini(_count + 1, SAMPLES)
	_ticks[_newest] = tick
	for i in e.size:
		var k := i * SAMPLES + _newest
		if e.alive[i] == 1:
			_gen[k] = e.gen[i] + 1
			_pos[k] = e.pos[i]
		else:
			_gen[k] = 0


## Where `peer`'s player sees each enemy slot now (feet), for EnemyWorld.raycast and in_cone. Empty when
## there is nothing to compensate: the present positions count. The array is reused by the next call.
func seen_by(peer: int) -> PackedVector3Array:
	var view := _trusted_view(peer)
	if view < 0:
		return PackedVector3Array()
	return rewind(view, world.tick, world.replicator.intervals(peer))


## Looks at the enemies as `peer`'s player does now, for seen_at() to be asked slot by slot. False: there is nothing
## to compensate, the present positions count.
func look(peer: int) -> bool:
	var view := _trusted_view(peer)
	if view < 0:
		return false
	_look_from(view, world.tick, world.replicator.intervals(peer))
	return true


## The view tick `peer`'s player is at, as far as it is believed; -1: nothing to compensate.
func _trusted_view(peer: int) -> int:
	var p: Player = world.players.get(peer)
	if not enabled or p == null or p.view_tick <= 0 or _count == 0:
		return -1
	var claimed := maxi(world.tick - p.view_tick, 0)
	var lag := mini(claimed, plausible_lag(peer, p.input_queue.size()))
	# --perf: how old the views are, and the share of them cut short.
	Perf.value("view_age_ms", claimed / TICKS_PER_MS)
	Perf.value("view_clamped", float(claimed > lag))
	return world.tick - lag


## The most ticks a view tick from `peer` may lie behind the present.
func plausible_lag(peer: int, queued_frames: int) -> int:
	var ms := sim_lag_ms
	var enet := world.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and peer in world.multiplayer.get_peers():
		var link := enet.get_peer(peer)
		ms += link.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) \
			+ link.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME_VARIANCE)
	return mini(ceili(ms * TICKS_PER_MS) + queued_frames + SLACK_TICKS, MAX_REWIND_TICKS)


## Where each enemy was drawn by a client at view tick `view` (now - MAX_REWIND_TICKS .. now), updated every
## intervals[slot] ticks. UNSEEN for a slot that is empty or whose enemy that client could not see yet.
func rewind(view: int, now: int, intervals: PackedByteArray) -> PackedVector3Array:
	var e := world.enemies
	if _seen.size() < e.size:
		_seen.resize(e.size)
	_look_from(view, now, intervals)
	for i in e.size:
		_seen[i] = seen_at(i)
	return _seen


func _look_from(view: int, now: int, intervals: PackedByteArray) -> void:
	_view = view
	_now = now
	_intervals = intervals
	for age in MAX_REWIND_TICKS + 1:
		_find(age, now - age)


## Where the enemy in slot `i` was drawn at the view looked from (look, rewind), `back` ticks before that.
func seen_at(i: int, back: int = 0) -> Vector3:
	var e := world.enemies
	if e.alive[i] == 0:
		return UNSEEN
	var interval := int(_intervals[i]) if i < _intervals.size() else NetConst.SNAPSHOT_EVERY
	var age := clampi(_now - _view + interval + back, 0, MAX_REWIND_TICKS)
	var base := i * SAMPLES
	var g := e.gen[i] + 1
	var a := _before[age]
	# A slot added since the last sample holds nothing yet.
	if i >= _slots:
		return UNSEEN
	if a >= 0 and _gen[base + a] == g:
		var b := _after[age]
		return _pos[base + a] if b < 0 or _gen[base + b] != g else _pos[base + a].lerp(_pos[base + b], _between[age])
	return _first_seen(base, g, _now - age, _view)


## How the enemy in slot `i` moves as seen there (m/s), over VELOCITY_TICKS; zero when it was not seen for so long.
func seen_velocity(i: int) -> Vector3:
	var interval := int(_intervals[i]) if i < _intervals.size() else NetConst.SNAPSHOT_EVERY
	# Where the view is as old as the history goes, the same span a little later is taken.
	var back := mini(0, MAX_REWIND_TICKS - VELOCITY_TICKS - (_now - _view + interval))
	var a := seen_at(i, back)
	var b := seen_at(i, back + VELOCITY_TICKS)
	return Vector3.ZERO if a == UNSEEN or b == UNSEEN else (a - b) / (VELOCITY_TICKS * NetConst.PHYS_DT)


## Fills _before, _after and _between for the time `at`.
func _find(age: int, at: int) -> void:
	var after := -1
	for n in _count:
		var s := (_newest - n + SAMPLES) % SAMPLES
		if _ticks[s] <= at:
			_before[age] = s
			_after[age] = after
			_between[age] = 0.0 if after < 0 else float(at - _ticks[s]) / (_ticks[after] - _ticks[s])
			return
		after = s
	_before[age] = -1
	_after[age] = -1


## An enemy that was not there yet at `at`: a client draws a new one where it first hears of it, so it is
## there if that was no later than its view tick.
func _first_seen(base: int, g: int, at: int, view: int) -> Vector3:
	for n in range(_count - 1, -1, -1):
		var s := (_newest - n + SAMPLES) % SAMPLES
		if _ticks[s] > at and _ticks[s] <= view and _gen[base + s] == g:
			return _pos[base + s]
	return UNSEEN
