class_name ServerCores
extends RefCounted
## Server: more cores of the processor for a tick that has grown long, given back once it is short again.
##
## The tick itself stays on one thread: its rules, hooks and dice come in one order. What it hands out (split) is
## arithmetic that reads the match, and writes only what is the enemy's own: what each makes up its mind to
## (EnemyThinker), how each gets to where it decided to go (EnemyMover), the enemies' packets for every client
## (EnemyReplicator), the players' records, the ways of the projectiles (ProjectileAhead). Each gives the same bytes on
## any number of cores.
##
## Threads of its own, not the engine's pool: the next level is made on that one during a match, and a tick must not
## queue behind it. Not processes either: each would be the whole game in memory once more, for the same gain.
##
## Whether the machine has a core to spare is not asked but tried. A tick over BUSY_MS starts a trial of a second: with
## and without the additional cores by turns, on the same match, first with all it may take, then with half of them.
## They stay if the work gets done quicker by GAIN; where others use the processor, or a container is allowed less of it
## than it sees, they do not, and it is tried again after PATIENCE seconds. As often it is tried whether half of them
## would do. LoadControl eases the match off only after that.
##
## The server setting "cores" (server.cfg, or --cores=N) is the most it takes: 0 leaves it to the server, 1 keeps it on one.

## More than this many brought nothing more when measured (docs/performance.md).
const MOST := 8
## Average milliseconds of a tick from which more cores are tried, and under which half of them are given back.
const BUSY_MS := 4.0
const CALM_MS := 2.0
## Ticks averaged per decision (one second), and how many short averages in a row count as calm.
const WINDOW := 60
const CALM_WINDOWS := 3
## What more cores have to save of the time of the work they share.
const GAIN := 0.1
const PATIENCE := 30
## Seconds from one change of the number to the next trial of half of it.
const SETTLE := 3
## What runs on the other threads, or is written out there without a call. A mod's code there would meet nodes and hooks
## that only the main thread may touch, or not run at all, so with one of these patched, or its script replaced,
## everything stays on one core.
const SHARED := {
	"res://src/server/enemy_replicator.gd": ["_all_for", "_crowd_for", "_record", "_add_mask", "_moves_packet",
		"_new_packet"],
	"res://src/server/enemy_placer.gd": ["take", "run"],
	"res://src/server/enemy_thinker.gd": ["take", "run", "think", "_at_ease", "_leave", "_until_fx", "_wear", "live", "_decide",
		"_pursue", "_ask", "turn_way", "turn_attack", "turn_wish", "_looks_round", "_has_shot", "_field_way", "_swarm_way",
		"_probe_way", "_blocked", "_probe", "take_turn", "creep", "_creep"],
	"res://src/server/enemy_turn.gd": ["way", "to_target", "attack", "cast", "use_ability"],
	"res://src/server/enemy_mover.gd": ["take", "take_turn", "look_ahead", "_carried", "run", "_move", "_separation",
		"_set_back", "_holds_up", "_round", "_scan_bodies", "_top", "_walk", "_leap", "_climb", "_way_past", "_along_face",
		"_wall_dir", "_fly", "_cling", "_walk_under"],
	"res://src/server/swarm_nav.gd": ["direction_now", "blocked", "_probe", "rise_of", "widen_of"],
	"res://src/server/projectile_ahead.gd": ["_look"],
	"res://src/server/projectile_world.gd": ["_body_at", "index_enemies"],
	"res://src/server/enemy_world.gd": ["near_slots", "radius_of", "height_of", "center_of", "attack_range_of", "_step_effects",
		"_step_barriers", "_look", "_in_the_way", "_stalled", "_shot", "_line_clear", "_on_a_back", "pace_at", "wet_at", "ready_for",
		"way_to", "try_attack"],
	"res://src/server/enemy_roles.gd": ["guard_near"],
	"res://src/server/enemy_hunt.gd": ["weigh", "hunts", "stays", "wall_by", "_at_the_wall"],
	"res://src/server/enemy_sides.gd": ["is_hidden", "slot_of", "width_of", "extra_reach", "size_of", "_valid", "_position"],
	"res://src/server/swarm_mind.gd": ["way_of", "_steer", "bide", "lane", "faces"],
	"res://src/server/enemy_tactics.gd": ["role_of_slot"],
	"res://src/game/level.gd": ["height_at", "outer_wall_height", "in_roof", "_cell_of", "hover_at", "stacked_at", "over_roof",
		"ceiling", "ground_mult", "is_water",
		"has_roofs", "has_vault", "room", "no_room"],
	"res://src/game/level_tide.gd": ["depth_at", "share_at"],
	"res://src/shared/enemy_codec.gd": ["quantize", "encode_record", "encode_slots", "write_move"],
	"res://src/shared/projectile_motion.gd": ["advance", "blocked", "aim"],
	"res://src/shared/enemy_body.gd": ["core"],
	"res://src/shared/player_feed.gd": ["pack_both", "_put", "_put_other"],
	"res://src/shared/player_motor.gd": ["aim_dir"],
}


## One thread more. It sleeps until there is a share for it.
class Hand:
	extends RefCounted

	var work := Callable()
	var from := 0
	var to := 0
	var index := 0
	var go := Semaphore.new()
	var done: Semaphore
	var thread := Thread.new()
	var _leaving := false

	func _init(p_index: int, p_done: Semaphore) -> void:
		index = p_index
		done = p_done
		thread.start(_run)

	func leave() -> void:
		_leaving = true
		go.post()
		thread.wait_to_finish()

	func _run() -> void:
		while true:
			go.wait()
			if _leaving:
				return
			work.call(from, to, index)
			done.post()


## How many cores share the work, the main thread's included.
var cores := 1
## The most it may come to.
var most := 1
## Whether a mod changes any of SHARED: then it is called wherever it was written out, on the one core that is left.
var changed := false
var _hands: Array[Hand] = []
var _done := Semaphore.new()
## How many share it in this very tick: `cores`, or in every other pair of ticks of a trial `_trial` (0: no trial).
var _now := 1
var _trial := 0
## Microseconds spent in split() in this pair of ticks, and in each pair of the trial with either number.
var _spent := 0
var _as_is := PackedInt64Array()
var _tried := PackedInt64Array()
var _ticks := 0
var _sum := 0
var _calm := 0
## Seconds until more, and until fewer, are tried again.
var _wait_more := 0
var _wait_fewer := PATIENCE


## The most cores a server takes: `wish` is the setting. A server its player's own game started leaves half of them to
## that game (LoadBudget.workers).
static func allowed(wish: int, local: bool, have: int) -> int:
	if wish > 0:
		return clampi(wish, 1, maxi(have, 1))
	return clampi(have / 2 - 1 if local else (have if have <= 2 else have - 1), 1, MOST)


## The first script of SHARED that a running mod has changed, "" if none has.
static func changed_by_mod() -> String:
	for path: String in SHARED:
		for method: String in SHARED[path]:
			if not ModPatches.of(path, method).is_empty():
				return path
		for info: ModInfo in Mods.running:
			var pack: PckReader = Mods.packs.get(info.id)
			if pack != null and info.id != Mods.CORE_ID and path in pack.content_paths():
				return path
	return ""


func set_wish(wish: int) -> void:
	most = allowed(wish, Net.has_arg("local"), OS.get_processor_count())
	var by_mod := changed_by_mod()
	changed = by_mod != ""
	if changed and most > 1:
		most = 1
		print("[server] one core only: a mod changes %s, which would run on several" % by_mod)
	if cores > most:
		take(most)


## Whether work is to be handed to split(), rather than done the way that is quickest on one core.
func on() -> bool:
	return cores > 1 or _trial > 1


## Whether more cores are being tried right now, so that nothing else need give way yet.
func hopeful() -> bool:
	return _trial > cores


## Calls work.call(from, to, hand) until 0 .. count - 1 are done, each share on a core of its own, and returns when all
## are. `hand` (0 .. hands() - 1) tells the shares apart. Work may read the match and write only what is its own: no
## nodes but for the values and methods of our own scripts, no hooks, nothing random.
func split(count: int, work: Callable) -> void:
	var started := Time.get_ticks_usec()
	var shares := mini(_now, count)
	for k in range(1, shares):
		var hand := _hands[k - 1]
		hand.work = work
		hand.from = count * k / shares
		hand.to = count * (k + 1) / shares
		hand.go.post()
	if count > 0:
		work.call(0, count / shares, 0)
	for k in range(1, shares):
		_done.wait()
	for k in range(1, shares):
		_hands[k - 1].work = Callable()
	_spent += Time.get_ticks_usec() - started


## Before several threads write to arrays, each to its own places: whoever has made a copy of one shares it until the next
## write, which makes it a new one, and two threads must not both do that.
static func detach(arrays: Array) -> void:
	for of: Variant in arrays:
		if of.size() > 0:
			of[0] = of[0]


## At most this many shares are made of a piece of work.
func hands() -> int:
	return maxi(_now, 1)


## The duration of one server tick, microseconds. Call it after every tick.
func record(usec: int) -> void:
	if most <= 1:
		return
	_ticks += 1
	_sum += usec
	if _ticks % 2 == 0:  # a pair: both shares of the enemies' step, one snapshot
		if _trial > 0:
			(_tried if _now == _trial else _as_is).append(_spent)
			_now = cores if _now == _trial else _trial
		_spent = 0
	if _ticks < WINDOW:
		return
	var average := _sum / 1000.0 / _ticks
	_ticks = 0
	_sum = 0
	_wait_more = maxi(_wait_more - 1, 0)
	_wait_fewer = maxi(_wait_fewer - 1, 0)
	if _trial > 0:
		_judge()
	_calm = _calm + 1 if average < CALM_MS else 0
	if _calm >= CALM_WINDOWS:
		_calm = 0
		_wait_more = 0
		take(cores / 2)
	elif _trial > 0:
		return
	elif average > BUSY_MS and cores < most and _wait_more == 0:
		_try(most)
	elif cores > 1 and _wait_fewer == 0:
		_try(cores / 2)


## Shares the work among `count` cores from now on.
func take(count: int) -> void:
	count = clampi(count, 1, most)
	_trial = 0
	_now = count
	_raise(count)
	if count != cores:
		print("[server] the tick's work is on %d of %d cores" % [count, OS.get_processor_count()])
	cores = count


## Ends the threads. The match is over, or gives way to another.
func stop() -> void:
	most = 1
	cores = 1
	_now = 1
	_trial = 0
	_raise(1)


func _try(count: int) -> void:
	_trial = count
	_as_is.clear()
	_tried.clear()
	_raise(maxi(cores, count))
	_now = cores


## The end of a trial: the greater number has to be worth it. If it is not, half of it may be: a container that shows
## 16 cores and allows the time of 2 is slower on 8 and quicker on 2.
func _judge() -> void:
	var up := _trial > cores
	var more := _tried if up else _as_is
	var fewer := _as_is if up else _tried
	var worth := _median(more) < _median(fewer) * (1.0 - GAIN)
	if up and not worth and _trial / 2 > cores:
		_try(_trial / 2)
		return
	_wait_more = PATIENCE
	# Settled, or on the way down to the fewest that do as well.
	_wait_fewer = PATIENCE if worth != up else SETTLE
	take(maxi(cores, _trial) if worth else mini(cores, _trial))


## The middle one: a pair of ticks the system took the processor away in says nothing about the cores.
static func _median(usec: PackedInt64Array) -> float:
	if usec.is_empty():
		return 0.0
	var sorted := usec.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


## As many threads as `count` cores need besides the main one.
func _raise(count: int) -> void:
	while _hands.size() < count - 1:
		_hands.append(Hand.new(_hands.size() + 1, _done))
	while _hands.size() > count - 1:
		(_hands.pop_back() as Hand).leave()
