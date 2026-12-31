extends Node
## Beside the server of a soak run (tools/playtest/soak.py): the test bots are weak players, so this pushes their runs
## on (cards and gold, waves, mass deaths, chests, the boss, the way off, the hatch of the ship, the end of the run
## and the next one with other settings), says which bot clients should join, leave and be killed, and measures
## every physics tick, memory and traffic.
##
## It changes nothing of the server's own code: what it does goes through the calls the game and its console use.
## What it writes in --soak-out: stats_<segment>.json, how long the ticks took by phase and the worst of them with what
## happened in each; memory_<segment>.csv, a line every 10 s.

const END_PRIORITY := 1000
const DIR := "res://tools/playtest/"

## A run takes its settings from these in turn (the run's number modulo the length).
const PLAYERS := [4, 8, 1, 8, 4, 8]
const ENEMIES := [400, 600, 300, 600, 300, 500]
const DIFFICULTIES := ["normal", "hard", "calm", "merciless", "suffering", "hard", "normal"]
const MODIFIERS := [[], ["volatile", "bloodthirst"], [], ["ambush", "melting_gold", "hunted"], [],
	["no_jump", "last_life"], [], ["volatile", "ambush", "hunted"]]
const PACKS_OFF := [[], [], [], ["arsenal", "bastion", "brink"], [], ["harvest", "relics", "requiem", "vows"], ["chancery", "sideshow", "clockwork"]]
## How a run ends, and after how many planets.
const ENDINGS := ["home", "home", "wipe"]
const STAGES := [3, 3, 2, 3]
const CHARACTERS := ["navij", "ruda", "hex"]
## Players above what a run asks for who may join it.
const MAX_PLAYERS := 8
## Cards in each player's hand by the end of the second planet.
const FULL_HAND := 60
## Seconds of the machine's time on one planet after which it is called stuck.
const STUCK := 480.0
## Milliseconds of one bucket of a histogram of ticks, and how many there are.
const BUCKET := 0.1
const BUCKETS := 4000
const WORST_KEPT := 25

var main: Node
var world: World
var out := "user://soak"
var segment := 0
var run_index := 0
var minutes := 200.0
var restart_at_stage := -1
var rng := RandomNumberGenerator.new()

var _cfg: Dictionary = {}
var _configured := false
var _level_n := -1
var _level_start := 0.0
var _level_wall := 0.0
var _done: Dictionary = {}
var _over_wall := 0.0
var _over_runs := 0
var _lobby_wall := 0.0
var _paused_wall := 0.0
## name -> character: the clients that should be running.
var _roster: Dictionary = {}
var _later: Array = []  # [at wall seconds, Callable]
var _churn_at := 40.0
var _churn_kind := 0
var _extra := 0
var _wall := 0.0
var _started := 0
var _prev_start := 0
var _phase := "boot"
## The tag of a push and the wall time until which ticks count towards it.
var _event := ""
var _event_until := 0.0
var _did: PackedStringArray = []
var _stats: Dictionary = {}  # phase -> {count, sum, max, over12, over33, hist, worst}
var _gaps: Array = []
var _last_kills := 0
var _last_alive := 0
var _sample_wait := 0.0
var _write_wait := 30.0
var _memory: FileAccess
var _findings: PackedStringArray = []


func _init(p_main: Node) -> void:
	main = p_main


func _ready() -> void:
	process_physics_priority = -1000
	for a in OS.get_cmdline_user_args():
		var key := a.get_slice("=", 0)
		var value := a.get_slice("=", 1)
		match key:
			"--soak-out":
				out = value
			"--soak-segment":
				segment = int(value)
			"--soak-run":
				run_index = int(value)
			"--soak-minutes":
				minutes = float(value)
			"--soak-restart":
				restart_at_stage = 1
	DirAccess.make_dir_recursive_absolute(out)
	rng.seed = 1234 + segment * 100 + run_index
	var mark := Node.new()
	mark.set_script(load(DIR + "soak_end_mark.gd"))
	mark.director = self
	mark.process_physics_priority = END_PRIORITY
	add_child(mark)
	_memory = FileAccess.open(out.path_join("memory_%d.csv" % segment), FileAccess.WRITE)
	_memory.store_line("wall_s,run,stage,planet,phase,players,enemies,static_mb,objects,nodes,orphans,resources,"
		+ "world_nodes,hook_handlers,enemy_slots,pickups,map_objects,entities,projectiles,wire_kb_s,enemy_bytes")
	Perf.enabled = true
	Perf._last_report = 1e18  # this reads the sections of every tick itself: nothing is printed


func _exit_tree() -> void:
	_write_stats()


# === The scenario =============================================================

func _physics_process(delta: float) -> void:
	_started = Time.get_ticks_usec()
	if _prev_start > 0 and (_started - _prev_start) > 60000 and _gaps.size() < 4000:
		_gaps.append({"ms": (_started - _prev_start) / 1000.0, "wall": _wall, "phase": _phase, "did": ",".join(_did)})
	_prev_start = _started
	_did.clear()
	_wall += delta
	world = main.world
	if world == null or world.lobby == null:
		return
	_run_later()
	_scenario(delta)
	if _wall > minutes * 60.0:
		_note("[soak] time is up")
		_write_stats()
		get_tree().quit()


func _scenario(delta: float) -> void:
	var lobby: Lobby = world.lobby
	if lobby.open:
		_phase = "lobby"
		_in_lobby(lobby)
		return
	_lobby_wall = 0.0
	_churn()
	if world.stages.busy():
		_phase = "level"
		return
	if int(world.stages.info.n) != _level_n:
		_new_level()
	if world.run_over:
		_phase = "over"
		_run_over(delta)
		return
	if _over_wall > 0.0:
		run_index += 1
		_configured = false
		if not _cfg.is_empty() and _over_runs % 3 == 1:
			_note("[soak] run %d goes straight on as the last one was set up" % run_index)
	_over_wall = 0.0
	if world.players.is_empty():
		_phase = "empty"
		return
	if world.paused:
		_phase = "paused"
		_paused_wall += delta
		if _paused_wall > 30.0:
			_finding("the match stayed paused for 30 s (%s, %d players)" % [world.pause_by, world.players.size()])
			world._pause(world.pause_by, false)
			world.resume_in = 0.1
			_paused_wall = 0.0
		return
	_paused_wall = 0.0
	_steady(delta)
	_timeline(delta)
	if _wall - _level_wall > STUCK:
		_finding("stuck on stage %d (boss %s, way off %s, flight %s, alive %d)" % [int(world.stages.info.stage),
			world.boss_fight.stage, world.evacuation.stage, world.flight.stage, world.alive_player_count()])
		_level_wall = _wall
		world.finish_run(false)


func _config(n: int) -> Dictionary:
	var modifiers: Array = MODIFIERS[n % MODIFIERS.size()]
	return {"players": PLAYERS[n % PLAYERS.size()], "max_enemies": ENEMIES[n % ENEMIES.size()],
		"mode": "trial" if not modifiers.is_empty() or n % 2 == 1 else "story",
		"difficulty": DIFFICULTIES[n % DIFFICULTIES.size()], "modifiers": modifiers,
		"packs_off": PACKS_OFF[n % PACKS_OFF.size()], "ending": ENDINGS[n % ENDINGS.size()],
		"stages": STAGES[n % STAGES.size()]}


func _in_lobby(lobby: Lobby) -> void:
	if not _configured:
		_configured = true
		_cfg = _config(run_index)
		lobby.settings.merge({"mode": _cfg.mode, "difficulty": _cfg.difficulty, "modifiers": _cfg.modifiers,
			"packs_off": _cfg.packs_off, "max_players": MAX_PLAYERS, "max_enemies": _cfg.max_enemies})
		lobby.apply_settings()
		_note("[soak] run %d: %s" % [run_index, JSON.stringify(_cfg)])
		_fill_roster(int(_cfg.players))
		_lobby_wall = 0.0
	_lobby_wall += get_physics_process_delta_time()
	# The run waits for everybody who should be in it, not for ever.
	if lobby.countdown > 0.0 and lobby.members.size() < _roster.size() and _lobby_wall < 90.0:
		lobby.countdown = lobby.countdown_length
	elif _lobby_wall > 120.0:
		_finding("the lobby did not start (%d of %d there)" % [lobby.members.size(), _roster.size()])
		lobby.start()
	_level_n = -1


func _new_level() -> void:
	_level_n = int(world.stages.info.n)
	_level_start = world.run_time
	_level_wall = _wall
	_done = {}
	if _cfg.is_empty():
		# A server that went on with a saved run had no lobby to configure.
		_cfg = _config(run_index)
		_fill_roster(int(_cfg.players))
	var stage := int(world.stages.info.stage)
	_note("[soak] stage %d on %s, %d players, run %d" % [stage, world.stages.info.planet, world.players.size(), run_index])
	if restart_at_stage >= 0 and stage >= restart_at_stage:
		restart_at_stage = -1
		# The save was written as they arrived; give the players a while there and stop, to be gone on with.
		_after(12.0, func() -> void:
			_note("[soak] restart %d" % run_index)
			_write_stats()
			get_tree().quit())


func _run_over(delta: float) -> void:
	if _over_wall == 0.0:
		_over_runs += 1
	_over_wall += delta
	_level_wall = _wall
	_level_n = -1
	# The bots vote for another run at once. Their votes are held for a few seconds, so that the run-over screen is
	# seen; then every third run goes straight on (the plain restart), the others back to the lobby, to be set up anew.
	if _over_wall < 4.0:
		world.restart_vote.begin(60.0)
		return
	var again := _over_runs % 3 == 1
	for peer: int in world.ready_peers:
		world.restart_vote.add(peer, not again)
	if not again and world.ready_peers.is_empty():
		world.lobby.reopen()


## What goes on all the time on a planet.
func _steady(_delta: float) -> void:
	var t := world.run_time - _level_start
	var wiping: bool = _done.has("wipe")
	world.invulnerable = not wiping
	var on_planet := not world.flight.on() and world.evacuation.stage in ["none", "charge", "open"]
	# Keeps the crowd at its size: the director alone takes many minutes to get there.
	if on_planet and t > 4.0 and world.enemies.alive_count < int(_cfg.max_enemies) - 20:
		world.director.credits = maxf(world.director.credits, 25.0)
	if not _every("cards", 0.5):
		return
	var stage := int(world.stages.info.stage)
	var hand := mini(FULL_HAND, 10 + stage * 25 + int(t * 0.2))
	for p: Player in world.players.values():
		if not p.alive:
			if not wiping:
				var key := "dead%d" % p.peer_id
				_done[key] = float(_done.get(key, 0.0)) + 0.5
				if float(_done[key]) > 12.0:
					_done.erase(key)
					world.revive_player({"kind": "player", "id": p.peer_id}, {"kind": "none"}, 1.0)
			continue
		_done.erase("dead%d" % p.peer_id)
		if _cards_of(p) < hand:
			_give_card(p)
		if rng.randf() < 0.08:
			p.gold += float(world.objects.price(20.0, world.difficulty))


func _timeline(delta: float) -> void:
	var t := world.run_time - _level_start
	var stage := int(world.stages.info.stage)
	var last := stage >= int(_cfg.get("stages", 3)) - 1
	if world.flight.on():
		_tag("flight")
		if world.flight.stage == "flying" and t_flight() > 8.0 and _every("hatch", 3.0):
			for p: Player in world.players.values():
				if p.alive:
					p.teleport(ShipBay.ORIGIN + ShipBay.HATCH + Vector3(rng.randf_range(-0.6, 0.6), 0.3, rng.randf_range(-0.6, 0.6)))
		return
	var boss: BossFight = world.boss_fight
	var way := world.evacuation.stage
	if way != "none":
		_tag("evac")
		_leave_planet(last)
		return
	if boss.stage != "idle":
		_tag("boss")
		_fight_boss(delta)
		return
	_tag("combat")
	if t > 20.0 and _once("wave"):
		_wave(150)
	if t > 36.0 and _once("massacre"):
		_massacre()
	if t > 46.0 and _once("chests"):
		_open_chests()
	if t > 58.0 and _once("wave2"):
		_wave(250)
	if t > 68.0 and _once("massacre2"):
		_massacre()
	if t > 80.0 and _once("death"):
		var p := _someone()
		if p:
			_note_event("death")
			_slay(p)
	if last and _cfg.ending == "wipe" and t > 100.0 and _once("wipe"):
		_note_event("wipe")
		world.invulnerable = false
		for p: Player in world.players.values():
			if p.alive:
				_slay(p)
		return
	if t > 105.0 and _every("boss", 5.0):
		var p := _someone()
		if p == null:
			return
		if not GameModeDef.now().boss or not BossFight.has_point():
			world.change_level()
			return
		_gather(boss.point(), 6.0)
		_note_event("boss spawn")
		if not boss.activate({"kind": "player", "id": p.peer_id}):
			_finding("the boss point did not activate (stage %s)" % boss.stage)


func t_flight() -> float:
	return world.run_time - world.flight.started_at


func _fight_boss(delta: float) -> void:
	var boss: BossFight = world.boss_fight
	if boss.stage != "fight":
		return
	var p := _someone()
	if p == null:
		return
	if _every("near", 6.0):
		for other: Player in world.players.values():
			if other.alive and other.position.distance_to(boss.point()) > 30.0:
				other.teleport(_beside(boss.point(), 8.0))
	var slot := boss.slot
	if world.enemies.alive[slot] == 1:
		Combat.deal(world, {"kind": "player", "id": p.peer_id}, {"kind": "enemy", "id": slot},
			world.enemies.max_hp[slot] / 40.0 * delta * 2.0, "pure", 0.0)


func _leave_planet(last: bool) -> void:
	var escape: Evacuation = world.evacuation
	var center := escape.center
	var radius := float(escape.rules.radius)
	if last and _cfg.ending == "home":
		for p: Player in world.players.values():
			escape.homeward[p.peer_id] = true
	elif last and _cfg.ending == "wipe" and _once("wipe"):
		for p: Player in world.players.values():
			if p.alive:
				world.invulnerable = false
				_slay(p)
		return
	if escape.stage not in ["open", "leaving"] or not _every("zone", 3.0):
		return
	for p: Player in world.players.values():
		if p.alive and not Evacuation.in_zone(escape.state(), p.position):
			p.teleport(_beside(center, radius * 0.4))
	if escape.stage == "open":
		var p := _someone()
		if p:
			_note_event("leave")
			escape.try_leave(p)


# === What pushes it on ========================================================

func _wave(count: int) -> void:
	_note_event("wave %d" % count)
	var alive: Array = world.players.values().filter(func(p: Player) -> bool: return p.alive)
	if alive.is_empty():
		return
	for i in count:
		var def: EnemyDef = world.director._pick()
		if def == null:
			return
		var around: Player = alive[i % alive.size()]
		var at := _beside(around.position, rng.randf_range(12.0, 32.0))
		world.director.put(def.id, at)


## Every enemy near a player dies at once, by that player's hand: what their cards set off goes off.
func _massacre() -> void:
	var p := _someone()
	if p == null:
		return
	var e := world.enemies
	var near: Array[Vector2i] = []
	for i in e.size:
		if e.alive[i] == 1 and not world.boss_fight.is_boss(i) and not e.sides.is_ally(i) \
				and e.pos[i].distance_squared_to(p.position) < 35.0 * 35.0:
			near.append(Vector2i(i, e.gen[i]))
	_note_event("massacre %d" % near.size())
	for n: Vector2i in near:
		if e.alive[n.x] == 1 and e.gen[n.x] == n.y:
			Combat.deal(world, {"kind": "player", "id": p.peer_id}, {"kind": "enemy", "id": n.x}, 1e7, "pure", 1.0)


func _open_chests() -> void:
	_note_event("chests")
	var taken := {}
	for p: Player in world.players.values():
		if not p.alive:
			continue
		for o: Dictionary in world.objects.list.values():
			if o.used or taken.has(o.id) or MapObjects.def_of(o).cost <= 0.0:
				continue
			taken[o.id] = true
			p.teleport(o.pos + Vector3(1.2, 0.5, 0.0))
			p.gold += float(world.objects.cost_of(o, p)) + 1.0
			world.objects.use(p, o)
			break


func _slay(p: Player) -> void:
	p.hp = 0.0
	world.on_killed({"kind": "none", "id": 0}, {"kind": "player", "id": p.peer_id}, {})


func _gather(at: Vector3, spread: float) -> void:
	for p: Player in world.players.values():
		if p.alive:
			p.teleport(_beside(at, spread))


func _beside(at: Vector3, far: float) -> Vector3:
	var to := world.level.clamp_inside(at + Vector3(far, 0.0, 0.0).rotated(Vector3.UP, rng.randf() * TAU))
	to.y = world.level.height_at(to.x, to.z) + 0.3
	return to


func _someone() -> Player:
	var alive: Array = world.players.values().filter(func(p: Player) -> bool: return p.alive)
	return null if alive.is_empty() else alive[rng.randi() % alive.size()]


func _cards_of(p: Player) -> int:
	var n := 0
	for id: String in p.items:
		var def: ItemDef = Content.items.get(id)
		if def and not def.innate:
			n += int(p.items[id])
	return n


func _give_card(p: Player) -> void:
	var pool: Array = Content.items.values().filter(func(d: ItemDef) -> bool:
		return (d.pack != "" and not d.hidden and not d.archived and not d.innate and d.chest_allowed
			and RunOptions.has_pack(d.pack)))
	if not pool.is_empty():
		world.give_item(p, (pool[rng.randi() % pool.size()] as ItemDef).id)


# === Players coming and going =================================================

func _fill_roster(count: int) -> void:
	for n in range(1, MAX_PLAYERS + 1):
		var pname := "Soak%d" % n
		if n <= count and not _roster.has(pname):
			_join(pname)
		elif n > count and _roster.has(pname):
			_leave(pname)
	for pname: String in _roster.keys():
		if not pname.begins_with("Soak"):
			_leave(pname)


func _join(pname: String) -> void:
	_roster[pname] = CHARACTERS[abs(hash(pname)) % CHARACTERS.size()]
	_note("[soak] spawn %s %s" % [pname, _roster[pname]])


func _leave(pname: String) -> void:
	_roster.erase(pname)
	_note("[soak] leave %s" % pname)


## Now and then one is lost and comes back, one leaves and another takes the place, or one more joins for a while.
func _churn() -> void:
	if _wall < _churn_at or _cfg.is_empty():
		return
	_churn_at = _wall + 55.0
	_churn_kind += 1
	var names := _roster.keys()
	if names.is_empty():
		return
	var pname: String = names[rng.randi() % names.size()]
	var run := run_index
	match _churn_kind % 3:
		0:
			_note_event("drop")
			_note("[soak] kill %s" % pname)
			_after(14.0, func() -> void:
				if _roster.has(pname):
					_note("[soak] spawn %s %s" % [pname, _roster[pname]]))
		1:
			_note_event("leave")
			_leave(pname)
			_after(15.0, func() -> void:
				if run == run_index and _roster.size() < int(_cfg.get("players", 1)):
					_extra += 1
					_join("Late%d" % _extra))
		2:
			if _roster.size() < MAX_PLAYERS:
				_note_event("join")
				_extra += 1
				var late := "Late%d" % _extra
				_join(late)
				_after(50.0, func() -> void:
					if _roster.has(late):
						_leave(late))


# === Time =====================================================================

func _after(seconds: float, fn: Callable) -> void:
	_later.append([_wall + seconds, fn])


func _run_later() -> void:
	for i in range(_later.size() - 1, -1, -1):
		if _wall >= float(_later[i][0]):
			var fn: Callable = _later[i][1]
			_later.remove_at(i)
			fn.call()


## True once per planet.
func _once(what: String) -> bool:
	if _done.has(what):
		return false
	_done[what] = true
	return true


## True when `seconds` have passed since it last said so on this planet, and the first time.
func _every(what: String, seconds: float) -> bool:
	var key := "every " + what
	if _done.has(key) and _wall - float(_done[key]) < seconds:
		return false
	_done[key] = _wall
	return true


func _note(line: String) -> void:
	print(line)


func _finding(what: String) -> void:
	var line := "[soak] FINDING at %.0f s, run %d: %s" % [_wall, run_index, what]
	_findings.append(line)
	print(line)


func _tag(phase: String) -> void:
	_phase = _event if _wall < _event_until else phase


func _note_event(what: String) -> void:
	_did.append(what)
	var kind := what.get_slice(" ", 0)
	if kind in ["wave", "massacre", "chests"]:
		_event = kind
		_event_until = _wall + 2.0
		_phase = kind


# === Measurement ==============================================================

## The last thing of a physics tick (soak_end_mark.gd).
func tick_done() -> void:
	if world == null or _started == 0:
		return
	var ms := (Time.get_ticks_usec() - _started) / 1000.0
	var sections := {}
	for name: String in Perf._sections:
		sections[name] = snappedf(Perf._sections[name][0] / 1000.0, 0.01)
	Perf._sections.clear()
	var alive := world.enemies.alive_count
	var kills := int(world.counters.kills)
	var s: Dictionary = _stats.get(_phase, {})
	if s.is_empty():
		var hist := PackedInt32Array()
		hist.resize(BUCKETS)
		s = {"count": 0, "sum": 0.0, "max": 0.0, "over12": 0, "over33": 0, "hist": hist, "worst": [], "floor": 0.0}
		_stats[_phase] = s
	s.count += 1
	s.sum += ms
	s.max = maxf(s.max, ms)
	s.over12 += int(ms > 12.0)
	s.over33 += int(ms > 33.3)
	var hist: PackedInt32Array = s.hist
	hist[mini(int(ms / BUCKET), BUCKETS - 1)] += 1
	s.hist = hist
	if ms > float(s.floor) or (s.worst as Array).size() < WORST_KEPT:
		var worst: Array = s.worst
		worst.append({"ms": snappedf(ms, 0.01), "wall": snappedf(_wall, 0.1), "run": run_index,
			"stage": int(world.stages.info.get("stage", 0)), "enemies": alive, "players": world.players.size(),
			"kills": kills - _last_kills, "spawned": maxi(alive - _last_alive + kills - _last_kills, 0),
			"did": ",".join(_did), "sections": sections})
		worst.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms)
		if worst.size() > WORST_KEPT:
			worst.pop_back()
			s.floor = worst[-1].ms
	_last_kills = kills
	_last_alive = alive
	_sample_wait -= get_physics_process_delta_time()
	if _sample_wait <= 0.0:
		_sample_wait = 10.0
		_sample()
	_write_wait -= get_physics_process_delta_time()
	if _write_wait <= 0.0:
		_write_wait = 60.0
		_write_stats()


func _sample() -> void:
	var handlers := 0
	for event: String in Hooks._handlers:
		handlers += (Hooks._handlers[event] as Array).size()
	var wire: Array = Perf._values.get("wire_kB_per_s_per_client", [0.0, 0.0, 0])
	var bytes: Array = Perf._values.get("enemy_bytes_per_client", [0.0, 0.0, 0])
	Perf._values.clear()
	var row := [int(_wall), run_index, int(world.stages.info.get("stage", 0)), world.stages.info.get("planet", ""),
		_phase, world.players.size(), world.enemies.alive_count, snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), _count_nodes(world), handlers,
		world.enemies.size, world.pickups.list.size(), world.objects.list.size(), world.entities.list.size(),
		world.projectiles.count,
		snappedf(float(wire[0]) / maxi(wire[2], 1), 0.1), int(float(bytes[0]) / maxi(bytes[2], 1))]
	_memory.store_line(",".join(row.map(func(v: Variant) -> String: return str(v))))
	_memory.flush()


static func _count_nodes(node: Node) -> int:
	var n := 1
	for child in node.get_children():
		n += _count_nodes(child)
	return n


func _write_stats() -> void:
	var phases := {}
	for name: String in _stats:
		var s: Dictionary = _stats[name]
		phases[name] = {"count": s.count, "mean": s.sum / maxi(s.count, 1), "max": s.max, "over12": s.over12,
			"over33": s.over33, "hist": Array(s.hist as PackedInt32Array), "worst": s.worst}
	var file := FileAccess.open(out.path_join("stats_%d.json" % segment), FileAccess.WRITE)
	file.store_string(JSON.stringify({"bucket": BUCKET, "wall": _wall, "phases": phases, "gaps": _gaps,
		"findings": Array(_findings), "runs": run_index}))
	file.close()
