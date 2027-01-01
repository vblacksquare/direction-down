class_name BossFight
extends RefCounted
## Server: the boss fights of a run. The main one is the finale: the boss point stands in the middle of the level's
## target site; a player next to it activates it, the boss arrives, fights in phases, and its death ends the run as won,
## at once or by the Evacuation, as its "finale" says.
## Which boss waits on a planet (PlanetDef.bosses), its phases, its arrival, the sea it calls and what it leaves
## behind are data (EnemyDef.boss); hooks "boss.activate", "boss.spawned",
## "boss.phase", "boss.killed" and "finale.start" let mods change any of it.
##
## Besides it, any number of fights run at once: call_boss starts one anywhere, and a mini-boss (EnemyDef.boss "mini")
## begins its own as soon as it is on the map. Each is a BossEncounter with its phases, its bar and its end.
## `stage`, `def_id`, `slot`, `phase` and `attacks` are the main fight's.
##
## Test switch (--test-boss or --test-boss=HEALTH_MULT): players appear by the boss point and the fight
## starts when the first one joins, also in every new run.

## Where --test-boss puts the players, metres from the point.
const TEST_DISTANCE := 3.0
## The most fights called at once.
const MAX_CALLED := 32
## What call_boss may be told.
const OPTIONS := ["finale", "health_mult", "count_players", "music", "name_key", "warning", "group"]

var world: World
## The fight of the boss point, id 0.
var main: BossEncounter
## "idle" (not activated), "arriving", "fight" or "dead".
var stage: String:
	get:
		return main.stage
	set(value):
		main.stage = value
var def_id: String:
	get:
		return main.def_id
	set(value):
		main.def_id = value
## The boss's slot while stage is "fight".
var slot: int:
	get:
		return main.slot
	set(value):
		main.slot = value
var gen: int:
	get:
		return main.gen
	set(value):
		main.gen = value
## 1 = the first phase.
var phase: int:
	get:
		return main.phase
	set(value):
		main.phase = value
## The enemy attacks of the current phase ("attacks"), null for what its items give.
var attacks: Variant:
	get:
		return main.attacks
	set(value):
		main.attacks = value
var test := false
var test_health := 1.0
## A fight is putting its own boss on the map: that one begins no fight of its own.
var spawning := false
## The players' place by the point is ours to keep up (--test-boss without --test-spawn).
var _test_spawn := false
## The fights besides the main one, in the order they began. A dead one stays while its group fights on.
var _others: Array[BossEncounter] = []
## Slot -> the BossEncounter whose boss is in it.
var _by_slot: Dictionary = {}
var _next_id := 0


func _init(p_world: World) -> void:
	world = p_world
	main = BossEncounter.new(world)
	test = Net.has_arg("test-boss")
	if test:
		var mult := float(Net.arg("test-boss"))  # "true" reads as 0: full health
		test_health = mult if mult > 0.0 else 1.0
		_test_spawn = not Net.has_arg("test-spawn")
		level_changed()


## Where the boss point stands.
func point() -> Vector3:
	var c := world.level.target_center()
	c.y = world.level.height_at(c.x, c.z)
	return c


## Where the boss `p_def_id` arrives: at the point, or, for one that has to keep off it (EnemyDef.boss "beside"), that
## many metres away, on the side where the ground is the most even and nothing stands in its way.
func arrival_point(p_def_id: String) -> Vector3:
	var p := point()
	var def: EnemyDef = Content.enemies.get(p_def_id)
	var off := float(def.boss.get("beside", 0.0)) if def else 0.0
	if off <= 0.0 or not has_point():
		return p
	var level := world.level
	var best := p
	var least := INF
	for k in 16:
		var at := level.clamp_inside(p + Vector3(off, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 16.0), 8.0)
		at.y = level.height_at(at.x, at.z)
		var uneven := absf(at.y - p.y)
		for n in 8:
			var q := at + Vector3(5.0, 0.0, 0.0).rotated(Vector3.UP, TAU * n / 8.0)
			uneven = maxf(uneven, absf(level.height_at(q.x, q.z) - at.y))
		if level.is_void(at.x, at.z) or level.is_water(at.x, at.z, 4.0) or level.room(at.x, at.z) < level.room(p.x, p.z) * 0.8:
			uneven += 1000.0
		if uneven < least - 0.01:
			least = uneven
			best = at
	return best


## Which way a boss that sleeps under its point (EnemyDef.boss "sleeps") lies: towards the middle of the map, where
## the ship set down. Both sides work it out from the point.
static func lair_yaw(at: Vector3) -> float:
	return atan2(at.x, at.z) if Vector2(at.x, at.z).length_squared() > 1.0 else 0.0


## Another level has its boss point elsewhere: the test players appear by that one.
func level_changed() -> void:
	if _test_spawn:
		var p := point()
		Net.args["test-spawn"] = "%f,%f" % [p.x + TEST_DISTANCE, p.z]


## The bosses that may wait on the planet `planet_id` ("": the first one): those it names (PlanetDef.bosses) and those
## that name it (EnemyDef.boss "planets"), or, when there are none, those that name no planet and none names; a boss that
## is the "default" one stays among these even when a planet names it too. None on a
## planet without a boss point. A mini-boss waits at the point only where a planet names it. "boss.activate" may still
## change which one comes.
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
		if def.boss.is_empty() or (def.is_mini() and def.id not in named):
			continue
		var only: Array = def.boss.get("planets", [])
		if def.id in named or planet_id in only:
			mine.append(def.id)
		if not only.is_empty():
			continue
		all.append(def.id)
		if def.id not in claimed or def.boss.get("default", false):
			free.append(def.id)
	if not mine.is_empty():
		return mine
	return free if not free.is_empty() else all


## Whether this level has a boss point at all: the mode has one and somebody may come to it.
static func has_point() -> bool:
	return GameModeDef.now().boss and not bosses(PlanetDef.current.id if PlanetDef.current else "").is_empty()


## Where a "tide" of the main fight's boss sends the sea (BossEncounter.tide_height).
func tide_height(spec: Dictionary) -> float:
	return BossEncounter.tide_height(world, spec, point())


# --- Calling, asking and ending ----------------------------------------------

## Starts a fight of its own at `at`, beside whatever else is fought: the boss arrives there, with its phases, its bar
## and its end. `options`: "finale" ("": nothing follows but the reward; "victory", "evacuation" or a mod's own for
## "finale.start"), "health_mult" (1), "count_players" (true: health grows with the players; false; or a number of
## them), "music" (a track, "": leave the music as it is), "name_key" (of the bar), "warning" (true: announced; false:
## silently; or a translation key to announce it with, %s its name), "group" (fights of one share a bar, and their
## finale waits for the last). Returns the fight's id, -1 if none began: no such boss, the run is over, or too many.
func call_boss(p_def_id: String, at: Vector3, options: Dictionary = {}) -> int:
	var def: EnemyDef = Content.enemies.get(p_def_id)
	if def == null or def.boss.is_empty():
		push_error("[boss] call_boss: \"%s\" is not a boss%s" % [p_def_id,
			ModCheck.hint(p_def_id, Content.enemies.keys())])
		return -1
	for key: Variant in options:
		if str(key) not in OPTIONS:
			push_warning("[boss] call_boss: unknown option \"%s\"%s" % [key, ModCheck.hint(str(key), OPTIONS)])
	if world.run_over or _others.size() >= MAX_CALLED:
		return -1
	_next_id += 1
	var fight := BossEncounter.new(world, _next_id)
	fight.group = str(options.get("group", ""))
	fight.finale = str(options.get("finale", ""))
	fight.health_mult = float(options.get("health_mult", 1.0))
	fight.count_players = options.get("count_players", true)
	fight.name_key = str(options.get("name_key", ""))
	fight.music = options.get("music")
	fight.warning = options.get("warning")
	var ground := world.level.clamp_inside(at)
	ground.y = world.level.height_at(ground.x, ground.z)
	_others.append(fight)
	fight.arrive(p_def_id, ground)
	print("[server] boss %s called: fight %d" % [p_def_id, fight.id])
	fight.send(world.ready_peers.keys())
	return fight.id


## Whether the enemy being put on the map is a fight's own boss: asked by EnemyWorld.spawn, once.
func take_spawn() -> bool:
	var out := spawning
	spawning = false
	return out


## A mini-boss has been put on the map (EnemyWorld.spawn): its fight begins.
func adopt(p_slot: int) -> void:
	var stale: BossEncounter = _by_slot.get(p_slot)
	if stale:
		_lost(stale)
	_next_id += 1
	var fight := BossEncounter.new(world, _next_id)
	_others.append(fight)
	fight.take(p_slot)


## The ids of the fights that are on (arriving or being fought), the main one first.
func fights() -> Array[int]:
	var out: Array[int] = []
	for fight in _all():
		if fight.running():
			out.append(fight.id)
	return out


## One fight as it stands: `id, def_id, stage, slot, phase, phases, hp, max_hp, group, finale, mini, position`. {} for a
## fight that is over and gone.
func fight(p_id: int) -> Dictionary:
	var f := _find(p_id)
	if f == null:
		return {}
	var out := f.state()
	out["finale"] = _finale_of(f)
	return out


## The id of the fight whose boss is in `p_slot`, -1 for none.
func fight_of(p_slot: int) -> int:
	var f: BossEncounter = _by_slot.get(p_slot)
	return f.id if f and f.holds(p_slot) else -1


## Takes a fight's boss off the map with no reward and no finale. False: no such fight is on.
func end_fight(p_id: int) -> bool:
	var f := _find(p_id)
	if f == null or not f.running():
		return false
	if f.stage == "fight" and not f.gone():
		world.enemies.kill(f.slot)
	elif f.arrival_telegraph() >= 0:
		world.enemy_attacks.end_casts_of(-1, f.arrival_telegraph())
	_lost(f)
	return true


## Makes the boss point usable again once its fight is over, without touching the evacuation. False while that fight,
## or its group's, is on.
func rearm() -> bool:
	if main.running() or (main.group != "" and _group_on(main.group)):
		return false
	if main.stage != "idle":
		main.clear()
		main.send(world.ready_peers.keys())
	return true


# --- The boss point ----------------------------------------------------------

## A player pressed "interact": activates the point if they stand by it.
func try_activate(p: Player) -> bool:
	if stage != "idle" or world.run_over or not p.alive or not has_point():
		return false
	var at := point()
	if Vector2(p.position.x - at.x, p.position.z - at.z).length() > Dials.of("boss_activate_range") \
			or absf(p.position.y - at.y) > 3.0:
		return false
	return activate({"kind": "player", "id": p.peer_id})


## `who`: the boss to call instead of one that waits here (the console's "boss start <id>"; "--test-boss=<id>").
func activate(by: Dictionary, who: String = "") -> bool:
	if stage != "idle" or world.run_over or world.flight.on():
		return false
	if who == "" and test:
		who = Net.arg("test-boss")
	var list := bosses(str(world.stages.info.get("planet", "")))
	if Content.enemies.has(who) and not (Content.enemies[who] as EnemyDef).boss.is_empty():
		list = [who]
	if list.is_empty():
		return false
	var ctx := {"world": world, "player": by, "def_id": list[world.rng.randi() % list.size()],
		"position": point(), "cancel": false, "fight": 0, "group": ""}
	Hooks.emit("boss.activate", ctx)
	if ctx.cancel or not Content.enemies.has(ctx.def_id):
		return false
	main.group = str(ctx.group)
	main.health_mult = test_health
	main.arrive(ctx.def_id, arrival_point(ctx.def_id))
	print("[server] boss point activated: %s" % def_id)
	main.send(world.ready_peers.keys())
	return true


func player_entered() -> void:
	if test and stage == "idle":
		activate({"kind": "none", "id": 0})


# --- While they last ---------------------------------------------------------

func step(dt: float) -> void:
	_step_one(main, dt)
	if not _others.is_empty():
		for f: BossEncounter in _others.duplicate():
			_step_one(f, dt)


## Whether a slot holds a boss of any fight.
func is_boss(p_slot: int) -> bool:
	var f: BossEncounter = _by_slot.get(p_slot)
	return f != null and f.holds(p_slot)


## The enemy attacks a fight's phase gives the boss in `p_slot`, null for what its items give.
func attacks_for(p_slot: int) -> Variant:
	var f: BossEncounter = _by_slot.get(p_slot)
	return f.attacks if f != null and f.holds(p_slot) else null


## Whether `body` is a boss between two phases (a phase's "immune"), which nothing hurts.
func shielded(body: Dictionary) -> bool:
	if _by_slot.is_empty() or body.kind != "enemy":
		return false
	var f: BossEncounter = _by_slot.get(body.id)
	return f != null and f.immune() and f.holds(body.id)


## How much health `body` may still lose: a boss stops at the edge of a phase with "gate".
func room(body: Dictionary) -> float:
	if _by_slot.is_empty() or body.kind != "enemy" or not is_boss(body.id):
		return INF
	return (_by_slot[body.id] as BossEncounter).room()


## A fight's boss is in this slot now.
func holds_slot(f: BossEncounter) -> void:
	_by_slot[f.slot] = f


## The boss in `p_slot` died: its fight's reward and, once its group has fallen, its finale.
func defeated(p_slot: int) -> void:
	var f: BossEncounter = _by_slot.get(p_slot)
	if f == null or f.stage != "fight" or f.slot != p_slot:
		return
	_by_slot.erase(p_slot)
	f.fell()
	_quiet_down(f, p_slot, 10.0)
	f.send(world.ready_peers.keys())
	print("[server] boss %s defeated" % f.def_id)
	_drop(f, p_slot)
	Hooks.emit("boss.killed", {"world": world, "enemy": p_slot, "def_id": f.def_id, "fight": f.id})
	_settle(f)


## For a new run or level.
func reset() -> void:
	for f in _others:
		if f.stage == "fight" and not f.mini and not f.gone():
			world.enemies.kill(f.slot)
		f.stage = "idle"
		f.send(world.ready_peers.keys())
	_others.clear()
	_by_slot.clear()
	main.clear()
	world.enemy_attacks.end_casts()
	world.release_tide(3.0)
	world.evacuation.reset()
	main.send(world.ready_peers.keys())
	if test and not world.ready_peers.is_empty():
		activate.call_deferred({"kind": "none", "id": 0})


## The director's pace while fights are on: that of the one that holds it back the most.
func director_scale() -> float:
	var out := INF
	for f in _all():
		if f.running():
			out = minf(out, float(f.data().get("director_rate", 1.0)))
	return 1.0 if out == INF else out


## What clients know of the main fight.
func state() -> Dictionary:
	return main.state()


## A player who joins (or comes back) gets the fights as they stand.
func send_to(peer: int) -> void:
	main.send([peer])
	for f in _others:
		f.send([peer])
	world.send_tide(peer)
	for t: Dictionary in world.enemy_attacks.telegraphs():
		world._s_telegraph.rpc_id(peer, t)


func _all() -> Array[BossEncounter]:
	var out: Array[BossEncounter] = [main]
	out.append_array(_others)
	return out


func _find(p_id: int) -> BossEncounter:
	if p_id == 0:
		return main
	for f in _others:
		if f.id == p_id:
			return f
	return null


func _step_one(f: BossEncounter, dt: float) -> void:
	if f.gone():
		# Removed without being killed (a mod, a test): the point can be activated again.
		_lost(f)
		return
	f.step(dt)


## Whether a fight of this group is still on.
func _group_on(group: String) -> bool:
	return _all().any(func(f: BossEncounter) -> bool: return f.group == group and f.running())


## A fight that is no longer fought leaves its attacks and its sea behind: all of them once no other great fight is on,
## its own boss's only while one is.
func _quiet_down(f: BossEncounter, p_slot: int, tide_seconds: float) -> void:
	if f.mini or _all().any(func(o: BossEncounter) -> bool: return o != f and o.running() and not o.mini):
		if p_slot >= 0:
			world.enemy_attacks.end_casts_of(p_slot)
		return
	world.enemy_attacks.end_casts()
	world.release_tide(tide_seconds)


## A fight ends without a death.
func _lost(f: BossEncounter) -> void:
	var was := f.slot
	var group := f.group
	# The slot may be another boss's by now.
	if _by_slot.get(was) == f:
		_by_slot.erase(was)
	f.clear()
	_quiet_down(f, was, 3.0)
	f.send(world.ready_peers.keys())
	if f != main:
		_others.erase(f)
	elif test and not world.ready_peers.is_empty():
		activate.call_deferred({"kind": "none", "id": 0})
	# The rest of its group may all be dead already.
	if group != "" and not _group_on(group):
		for o in _all():
			if o.group == group and o.stage == "dead":
				_settle(o)
				return


## After a death: the finale, once nobody of the group is left fighting.
func _settle(f: BossEncounter) -> void:
	if f.group != "" and _group_on(f.group):
		return
	var fallen: Array[BossEncounter] = []
	for o in _all():
		if o == f or (f.group != "" and o.group == f.group and o.stage == "dead"):
			fallen.append(o)
	# The finale of the first that has one, the main fight's before the others'.
	var last := f
	var what := ""
	for o in fallen:
		what = _finale_of(o)
		if what != "":
			last = o
			break
	for o in fallen:
		if o != main:
			_others.erase(o)
		else:
			# Its group is over: a later one of the same name does not bring the point's finale again.
			main.group = ""
	# The main fight tells "finale.start" even of no finale, as it always has: a mode may go on from there.
	if world.run_over or (what == "" and not (f == main or main in fallen)):
		return
	var ctx := {"world": world, "finale": what, "def_id": last.def_id, "cancel": false, "fight": last.id}
	Hooks.emit("finale.start", ctx)
	if ctx.cancel or ctx.finale == "":
		return
	if ctx.finale == "evacuation":
		if world.evacuation.stage == "none":
			world.evacuation.start(point(), last.data().get("evacuation", {}))
	else:
		world.finish_run(true)


## What a fight's death leads to: what was asked, else what the boss says; said nothing, the main fight wins the run and
## every other one brings only its reward.
func _finale_of(f: BossEncounter) -> String:
	return str(f.finale) if f.finale != null else str(f.data().get("finale", "victory" if f == main else ""))


## What the boss leaves behind: every living player is thrown their own copies, from where it fell. What is handed out
## later (ItemDef.aboard) is everybody's, the dead and the gone too.
func _drop(f: BossEncounter, p_slot: int) -> void:
	var drops: Dictionary = (f.data().get("drops", {}) as Dictionary).duplicate()
	var later := {}
	if not f.mini:
		for def: ItemDef in Content.items.values():
			if def.boss_drop > 0:
				var to := later if def.aboard else drops
				to[def.id] = int(to.get(def.id, 0)) + def.boss_drop
	if not later.is_empty():
		world.variations.owe(later)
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
