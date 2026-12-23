class_name BossFight
extends RefCounted
## Server: the finale of a run. The boss point stands in the middle of the level's target site; a player
## next to it activates it, the boss arrives, fights in phases, and its death ends the run as won, at once or by the
## Evacuation, as its "finale" says.
## Which boss waits on a planet (PlanetDef.bosses), its phases, its arrival, the sea it calls and what it leaves
## behind are data (EnemyDef.boss); hooks "boss.activate", "boss.spawned",
## "boss.phase", "boss.killed" and "finale.start" let mods change any of it.
##
## Test switch (--test-boss or --test-boss=HEALTH_MULT): players appear by the boss point and the fight
## starts when the first one joins, also in every new run.

## Where --test-boss puts the players, metres from the point.
const TEST_DISTANCE := 3.0
## Seconds between health updates to the clients.
const HEALTH_EVERY := 0.2

var world: World
## "idle" (not activated), "arriving", "fight" or "dead".
var stage := "idle"
var def_id := ""
## The boss's slot while stage is "fight".
var slot := -1
var gen := 0
## 1 = the first phase.
var phase := 0
## The enemy attacks of the current phase ("attacks"), null for what its items give.
var attacks: Variant = null
var _immune := 0.0
var test := false
var test_health := 1.0
## The players' place by the point is ours to keep up (--test-boss without --test-spawn).
var _test_spawn := false
var _wait := 0.0
var _health_wait := 0.0


func _init(p_world: World) -> void:
	world = p_world
	test = Net.has_arg("test-boss")
	if test:
		var mult := float(Net.arg("test-boss"))  # "true" reads as 0: full health
		test_health = mult if mult > 0.0 else 1.0
		_test_spawn = not Net.has_arg("test-spawn")
		level_changed()


## Where the boss point stands and where the boss arrives.
func point() -> Vector3:
	var c := world.level.target_center()
	c.y = world.level.height_at(c.x, c.z)
	return c


## Another level has its boss point elsewhere: the test players appear by that one.
func level_changed() -> void:
	if _test_spawn:
		var p := point()
		Net.args["test-spawn"] = "%f,%f" % [p.x + TEST_DISTANCE, p.z]


## The bosses that may wait on the planet `planet_id` ("": the first one): those it names (PlanetDef.bosses) and those
## that name it (EnemyDef.boss "planets"), or, when there are none, those that name no planet and none names. None on a
## planet without a boss point. "boss.activate" may still change which one comes.
static func bosses(planet_id: String = "") -> Array[String]:
	var claimed: Array[String] = []
	for planet: PlanetDef in Content.planets.values():
		claimed.append_array(planet.bosses)
	var named: Array[String] = []
	var planet: PlanetDef = Content.planets.get(planet_id)
	if planet:
		if not planet.has_boss:
			return []
		named = planet.bosses
	var free: Array[String] = []
	var mine: Array[String] = []
	var all: Array[String] = []
	for def: EnemyDef in Content.enemies.values():
		if def.boss.is_empty():
			continue
		var only: Array = def.boss.get("planets", [])
		if def.id in named or planet_id in only:
			mine.append(def.id)
		if not only.is_empty():
			continue
		all.append(def.id)
		if def.id not in claimed:
			free.append(def.id)
	if not mine.is_empty():
		return mine
	return free if not free.is_empty() else all


## Whether this level has a boss point at all: the mode has one and somebody may come to it.
static func has_point() -> bool:
	return GameModeDef.now().boss and not bosses(PlanetDef.current.id if PlanetDef.current else "").is_empty()


## Whether `body` is the boss between two phases (a phase's "immune"), which nothing hurts.
func shielded(body: Dictionary) -> bool:
	return _immune > 0.0 and body.kind == "enemy" and is_boss(body.id)


## How much health `body` may still lose: a boss stops at the edge of a phase with "gate".
func room(body: Dictionary) -> float:
	if body.kind != "enemy" or not is_boss(body.id):
		return INF
	var phases: Array = _data().get("phases", [])
	if phase >= phases.size() or not bool((phases[phase] as Dictionary).get("gate", false)):
		return INF
	var e := world.enemies
	# A hair past the edge, so that the phase does begin.
	return maxf(e.hp[slot] - e.max_hp[slot] * float(phases[phase].get("below", 1.0)) * 0.9999, 0.0)


## A player pressed "interact": activates the point if they stand by it.
func try_activate(p: Player) -> bool:
	if stage != "idle" or world.run_over or not p.alive or not has_point():
		return false
	var at := point()
	if Vector2(p.position.x - at.x, p.position.z - at.z).length() > Dials.of("boss_activate_range") \
			or absf(p.position.y - at.y) > 3.0:
		return false
	return activate({"kind": "player", "id": p.peer_id})


func activate(by: Dictionary) -> bool:
	if stage != "idle" or world.run_over:
		return false
	var list := bosses(str(world.stages.info.get("planet", "")))
	if list.is_empty():
		return false
	var ctx := {"world": world, "player": by, "def_id": list[world.rng.randi() % list.size()],
		"position": point(), "cancel": false}
	Hooks.emit("boss.activate", ctx)
	if ctx.cancel or not Content.enemies.has(ctx.def_id):
		return false
	def_id = ctx.def_id
	stage = "arriving"
	var arrival: EnemyAttackDef = Content.enemy_attacks.get(str(_data().get("arrival", "")))
	_wait = arrival.windup if arrival else 0.0
	if arrival:
		world.enemy_attacks.cast(arrival, -1, point())
	_call_tide(_data().get("arrival_tide", {}))
	print("[server] boss point activated: %s" % def_id)
	_send(world.ready_peers.keys())
	return true


func player_entered() -> void:
	if test and stage == "idle":
		activate({"kind": "none", "id": 0})


func step(dt: float) -> void:
	if stage == "arriving":
		_wait -= dt
		if _wait <= 0.0:
			_spawn()
	if stage != "fight":
		return
	var e := world.enemies
	if e.alive[slot] == 0 or e.gen[slot] != gen:
		# Removed without being killed (a mod, a test): the point can be activated again.
		reset()
		return
	var phases: Array = _data().get("phases", [])
	if _immune > 0.0:
		_immune -= dt
		if _immune <= 0.0:
			Hooks.emit("boss.phase_started", {"world": world, "enemy": slot, "def_id": def_id, "phase": phase})
			_send(world.ready_peers.keys())
	while phase < phases.size() and e.hp[slot] <= e.max_hp[slot] * float(phases[phase].get("below", 1.0)):
		_enter_phase()
	_health_wait -= dt
	if _health_wait <= 0.0:
		_health_wait = HEALTH_EVERY
		world.push_event(["bosshp", e.hp[slot], e.max_hp[slot]])


func is_boss(p_slot: int) -> bool:
	return stage == "fight" and p_slot == slot and world.enemies.gen[p_slot] == gen


## The boss died: the finale.
func defeated(p_slot: int) -> void:
	if stage != "fight" or p_slot != slot:
		return
	stage = "dead"
	world.enemy_attacks.end_casts()
	world.release_tide(10.0)
	_send(world.ready_peers.keys())
	print("[server] boss %s defeated" % def_id)
	_drop(p_slot)
	Hooks.emit("boss.killed", {"world": world, "enemy": p_slot, "def_id": def_id})
	if world.run_over:
		return
	var ctx := {"world": world, "finale": str(_data().get("finale", "victory")), "def_id": def_id, "cancel": false}
	Hooks.emit("finale.start", ctx)
	if ctx.cancel:
		return
	if ctx.finale == "evacuation":
		world.evacuation.start(point(), _data().get("evacuation", {}))
	else:
		world.finish_run(true)


## For a new run.
func reset() -> void:
	_immune = 0.0
	attacks = null
	stage = "idle"
	def_id = ""
	slot = -1
	phase = 0
	world.enemy_attacks.end_casts()
	world.release_tide(3.0)
	world.evacuation.reset()
	_send(world.ready_peers.keys())
	if test and not world.ready_peers.is_empty():
		activate.call_deferred({"kind": "none", "id": 0})


## The director's pace while the fight is on.
func director_scale() -> float:
	return float(_data().get("director_rate", 1.0)) if stage in ["arriving", "fight"] else 1.0


## What clients know of the fight.
func state() -> Dictionary:
	var out := {"stage": stage, "def_id": def_id, "slot": slot, "phase": phase,
		"phases": (_data().get("phases", []) as Array).size(), "hp": 0.0, "max_hp": 1.0}
	if stage == "fight":
		out.hp = world.enemies.hp[slot]
		out.max_hp = world.enemies.max_hp[slot]
	return out


## A player who joins (or comes back) gets the fight as it stands.
func send_to(peer: int) -> void:
	_send([peer])
	world.send_tide(peer)
	for t: Dictionary in world.enemy_attacks.telegraphs():
		world._s_telegraph.rpc_id(peer, t)


func _send(peers: Array) -> void:
	for rp: int in peers:
		if world._reachable(rp):
			world._s_boss.rpc_id(rp, state())


## Where a "tide" of a boss sends the sea: {"above": metres over the ground at the boss point}, {"height": as the
## planet's tide counts it} or {"low": true}, the planet's own low water. NAN for none or no tide here.
func tide_height(spec: Dictionary) -> float:
	if spec.is_empty() or world.level.tide == null:
		return NAN
	if spec.has("above"):
		return point().y + float(spec.above)
	if spec.has("height"):
		return float(spec.height)
	return float(world.level.tide.clock.rules.low) if spec.get("low", false) else NAN


func _call_tide(spec: Dictionary) -> void:
	var height := tide_height(spec)
	if not is_nan(height):
		world.call_tide(height, float(spec.get("seconds", 6.0)))


## What the boss leaves behind: every living player is thrown their own copies, from where it fell.
func _drop(p_slot: int) -> void:
	var drops: Dictionary = _data().get("drops", {})
	if drops.is_empty():
		return
	var at := world.enemies.pos[p_slot]
	at.y = world.level.height_at(at.x, at.z)
	for p: Player in world.players.values():
		if not p.alive:
			continue
		for id: String in drops:
			if Content.items.has(id):
				for k in int(drops[id]):
					world.pickups.launch(id, at, p)


func _data() -> Dictionary:
	var def: EnemyDef = Content.enemies.get(def_id)
	return def.boss if def else {}


func _spawn() -> void:
	var def: EnemyDef = Content.enemies[def_id]
	var data := def.boss
	var players := maxi(world.run_player_count(), 1)
	var mult := (1.0 + float(data.get("health_per_difficulty", 0.0)) * maxf(world.difficulty - 1.0, 0.0)) \
		* (1.0 + float(data.get("health_per_player", 0.0)) * (players - 1)) * test_health
	slot = world.enemies.spawn(def_id, point(), {}, mult)
	gen = world.enemies.gen[slot]
	stage = "fight"
	phase = 0
	_health_wait = 0.0
	print("[server] boss %s arrived: %.0f health for %d players" % [def_id, world.enemies.max_hp[slot], players])
	Hooks.emit("boss.spawned", {"world": world, "enemy": slot, "def_id": def_id})
	var phases: Array = data.get("phases", [])
	if not phases.is_empty():
		_enter_phase()
	else:
		_send(world.ready_peers.keys())


func _enter_phase() -> void:
	var data: Dictionary = (_data().phases as Array)[phase]
	phase += 1
	var ctx := {"world": world, "enemy": slot, "def_id": def_id, "phase": phase,
		"items": (data.get("items", {}) as Dictionary).duplicate(), "tide": (data.get("tide", {}) as Dictionary).duplicate(),
		"immune": float(data.get("immune", 0.0)), "attacks": data.get("attacks")}
	Hooks.emit("boss.phase", ctx)
	if ctx.attacks != null:
		attacks = (ctx.attacks as Array).duplicate()
	_immune = float(ctx.immune)
	world.enemies.add_items(slot, ctx.items)
	world.enemy_attacks.watch(slot)
	_call_tide(ctx.tide)
	print("[server] boss phase %d at %.0fs" % [phase, world.run_time])
	_send(world.ready_peers.keys())
