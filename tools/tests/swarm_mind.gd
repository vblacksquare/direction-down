extends "res://tools/tests/lib/enemy_ground.gd"
## The swarm mind (SwarmMind) on a real server-side World: a pack of a swarming kind comes under one mind, opens to both
## sides as it closes in, flows round a wall by both its ends, keeps its bodies apart, surges, breaks when it loses many
## at once and draws together again; a horde only rushes; other kinds, elites and guards are left as they were; load
## takes more under the mind; a mod's hook changes a decision; the same seed gives the same fight.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/swarm_mind.gd

## Where the player stands.
const AT := Vector3(0.0, 0.0, 30.0)

var _p: Player
## Times the player was struck, and what "enemy.flock" was told: [clock, swarm, decision].
var _hits := 0
var _said: Array = []
## A decision the hook puts in the place of another, "" for none.
var _swap := ["", ""]


func _register() -> void:
	var info := ModInfo.new()
	info.id = "test"
	var api := ModApi.new(info)
	var known := Mods.problems.size()
	api.enemy({"id": "t_bee", "speed": 4.0, "damage": 5.0, "attack_range": 1.5, "radius": 0.4, "weight": 0.0,
		"flock": true})
	api.enemy({"id": "t_loner", "speed": 4.0, "damage": 5.0, "attack_range": 1.5, "radius": 0.4, "weight": 0.0})
	_check("what the mod registers is fine", Mods.problems.size(), known)
	api.enemy({"id": "t_typo", "weight": 0.0, "flock": {"cohesoin": 2.0}})
	_check("a wrong field of flock is reported", Mods.problems.size() - known, 1)


func _run() -> void:
	Hooks.on("damage.before", func(ctx: Dictionary) -> void:
		if ctx.target.kind == "player":
			_hits += 1
			ctx.cancel = true)
	Hooks.on("enemy.flock", func(ctx: Dictionary) -> void:
		if ctx.decision == _swap[0]:
			ctx.decision = _swap[1]
		_said.append([_world.enemies.clock(), ctx.swarm, ctx.decision]))
	_flatten()
	_p = _player(AT)
	_check_forming()
	_check_others()
	_check_two_sides()
	_check_wall()
	_check_apart()
	_check_surge()
	_check_scatter()
	_check_thinking()
	_check_horde()
	_check_load()
	_check_hook()
	_check_same()
	_finish("swarm_mind")


## A new, empty enemy world with the rng at `seed_`, the player standing.
func _fresh(rng_seed: int = 1, mind: bool = true) -> EnemyWorld:
	for k in 90:  # let what is in the air come down
		_world.projectiles.step(DT)
	_world.enemies = EnemyWorld.new(_world)
	_world.rng.seed = rng_seed
	if mind:
		_world.reset_rule("enemy_flock_from", "test")
	else:
		_world.set_rule("enemy_flock_from", 0.0, "test")
	_p.position = AT
	_hits = 0
	_said.clear()
	_swap = ["", ""]
	return _world.enemies


## `count` of `id` in rows eight wide, `apart` metres from each other, the front row at z = `from`.
func _pack(id: String, count: int, from: float = 12.0, apart: float = 1.3) -> Array[int]:
	var out: Array[int] = []
	for k in count:
		out.append(_world.enemies.spawn(id, Vector3((k % 8 - 3.5) * apart, 0.0, from - float(k / 8) * apart), {}, 1.0))
	return out


func _step(steps: int = 1) -> void:
	for n in steps:
		_world.enemies.step(DT)
		_world.projectiles.step(DT)


## The ids of the swarms these are in, -1 among them for none.
func _swarms_of(ids: Array[int]) -> Array:
	var out := {}
	for i in ids:
		out[_world.enemies.mind.of[i]] = true
	return out.keys()


func _check_forming() -> void:
	var e := _fresh()
	var pack := _pack("spider", 20)
	_step(2)
	_check("a pack of spiders is one swarm", [_swarms_of(pack).size(), _swarms_of(pack)[0] >= 0], [1, true])
	_check("... which comes on", e.mind.decision_of(pack[0]), "come")
	e = _fresh()
	var few := _pack("spider", 4)
	_step(2)
	_check("four are no swarm", _swarms_of(few), [-1])
	e = _fresh()
	var two: Array[int] = []
	for k in 16:
		two.append(e.spawn("spider", Vector3((k % 4) - (10.0 if k < 8 else -7.0), 0.0, 8.0 + float(k % 8 / 4)), {}, 1.0))
	_step(2)
	_check("two packs apart are two swarms", _swarms_of(two).size(), 2)
	e = _fresh()
	var many := _pack("spider", SwarmMind.MOST + 8, 14.0, 1.0)
	_step(2)
	var most := 0
	for s: SwarmMind.Swarm in e.mind.swarms.values():
		most = maxi(most, s.members.size())
	_check("a bigger crowd is several swarms of %d at most" % SwarmMind.MOST,
		[e.mind.swarms.size() >= 2, most <= SwarmMind.MOST, _swarms_of(many).has(-1)], [true, true, false])
	e = _fresh(1, false)
	var off := _pack("spider", 20)
	_step(2)
	_check("the rule \"enemy_flock_from\" at 0 makes no swarms", [_swarms_of(off), e.mind.swarms.size()], [[-1], 0])


func _check_others() -> void:
	var e := _fresh()
	var spiders := _pack("spider", 8, 10.0, 1.0)
	var others: Array[int] = []
	for k in 6:
		var at := Vector3((k - 2.5) * 1.6, 0.0, 12.0)
		others.append(e.spawn(["golem", "wisp", "army_bulwark", "t_loner", "rotten_treant", "t_loner"][k], at, {}, 1.0))
	var elite := e.spawn("spider", Vector3(0.0, 0.0, 9.0), {}, 1.0, _elite_id())
	var guard := e.spawn("spider", Vector3(1.0, 0.0, 9.0), {}, 1.0)
	e.posts[guard] = e.pos[guard]
	_step(40)
	var taken := others.filter(func(i: int) -> bool: return e.mind.of[i] >= 0)
	_check("golems, wisps, the army, bosses and kinds that do not swarm are left as they were", taken, [])
	_check("... and an elite and a guard of a camp", [e.elite[elite] > 0, e.mind.of[elite], e.mind.of[guard]], [true, -1, -1])
	_check("... while the spiders beside them are a swarm", e.mind.of[spiders[0]] >= 0, true)


func _elite_id() -> String:
	return _world.enemies.elite_defs[0].id


## How far to either side of the line to the player the pack is when it has covered half the way, and how long it takes.
func _spread(mind: bool) -> Dictionary:
	var e := _fresh(1, mind)
	_world.set_rule("enemy_swarm_from", 0.0, "test")  # no roles: only what the mind makes of it
	_world.set_rule("enemy_mood_time", 0.0, "test")
	var pack := _pack("spider", 24, 7.0, 0.7)
	var widest := [0.0, 0.0]  # left and right of the line
	var reached := {}
	for n in 450:
		_step()
		for i in pack:
			var p := e.pos[i]
			if p.z < 27.0:
				widest[0 if p.x < 0.0 else 1] = maxf(widest[0 if p.x < 0.0 else 1], absf(p.x))
			if p.distance_to(AT) < 3.0:
				reached[i] = true
	_world.reset_rule("enemy_swarm_from", "test")
	_world.reset_rule("enemy_mood_time", "test")
	return {"left": widest[0], "right": widest[1], "reached": reached.size(), "hits": _hits}


func _check_two_sides() -> void:
	var one := _spread(false)
	var mind := _spread(true)
	_check("alone, a narrow pack runs down one line (%.1f and %.1f m aside)" % [one.left, one.right],
		maxf(one.left, one.right) < 4.5, true)
	_check("with one mind it opens to both sides as it closes (%.1f and %.1f m aside)" % [mind.left, mind.right],
		mind.left > one.left + 1.0 and mind.right > one.right + 1.0, true)
	_check("... and still gets to its player (%d of 24, %d without)" % [mind.reached, one.reached], mind.reached >= 18, true)


func _check_wall() -> void:
	_flatten(func(x: float, z: float) -> float: return 5.0 if absf(x) < 5.0 and z > 19.0 and z < 21.0 else 0.0)
	var e := _fresh()
	var pack := _pack("coast_hopper", 24, 12.0, 1.0)
	var left := {}
	var right := {}
	var reached := {}
	var highest := 0.0
	for n in 600:
		_step()
		for i in pack:
			var p := e.pos[i]
			highest = maxf(highest, p.y)
			if p.z > 19.0 and p.z < 21.0:
				(left if p.x < 0.0 else right)[i] = true
			if p.distance_to(AT) < 3.0:
				reached[i] = true
	_check("a swarm flows round a wall by both ends (%d left, %d right)" % [left.size(), right.size()],
		left.size() >= 4 and right.size() >= 4, true)
	_check("... gets to its player (%d of 24)" % reached.size(), reached.size() >= 20, true)
	_check("... never over the wall", highest < 4.0, true)
	_flatten()


## The share of pairs of bodies that are in each other by more than a fifth of their width, over a run.
func _sunk(mind: bool) -> float:
	var e := _fresh(1, mind)
	var pack := _pack("spider", 30, 14.0, 1.2)
	var deep := 0.0
	var steps := 0
	for n in 450:
		_step()
		if n % 5 != 0:
			continue
		steps += 1
		for a in pack.size():
			for b in range(a + 1, pack.size()):
				var p := e.pos[pack[a]]
				var q := e.pos[pack[b]]
				if absf(p.y - q.y) < 0.4 and Vector2(p.x - q.x, p.z - q.z).length() < (e.radius_of(pack[a]) + e.radius_of(pack[b])) * 0.7:
					deep += 1.0
	return deep / steps / pack.size()


func _check_apart() -> void:
	var one := _sunk(false)
	var mind := _sunk(true)
	_check("its bodies keep apart as well as ever (%.2f deep pairs a body, %.2f without)" % [mind, one],
		mind <= maxf(one * 1.3, one + 0.05), true)


func _check_surge() -> void:
	var e := _fresh()
	_world.set_rule("enemy_swarm_from", 0.0, "test")
	var pack := _pack("spider", 20, 12.0)
	_step(2)
	_check("far off it comes on", e.mind.decision_of(pack[0]), "come")
	var surged := false
	for n in 450:
		_step()
		surged = surged or _said.any(func(s: Array) -> bool: return s[2] == "surge")
	_check("near enough it surges", surged, true)
	_check("... and strikes (%d hits)" % _hits, _hits > 30, true)
	_world.reset_rule("enemy_swarm_from", "test")
	e = _fresh()
	pack = _pack("spider", 20, 12.0)
	var circled := false
	for n in 900:
		_step()
		circled = circled or _said.any(func(s: Array) -> bool: return s[2] == "circle")
	_check("in a lull of the swarm's waves it circles", circled, true)
	# In a wave their bites come round sooner: after one who runs, not as soon as a single enemy's.
	e = _fresh()
	pack = _pack("spider", 20, 20.0)
	_step(31)
	_check("in a wave a member bites a player who stands as a single enemy does", e.tactics.haste[pack[0]],
		EnemyTactics.WAVE_HASTE, 0.001)
	for n in 30:
		_p.position += Vector3(0.12, 0.0, 0.0)
		_step()
	_check("... and one who runs by enemy_flock_bite", e.tactics.haste[pack[0]], Dials.of("enemy_flock_bite"), 0.001)


func _check_scatter() -> void:
	var e := _fresh()
	var pack := _pack("spider", 30, 24.0)
	_step(60)
	var id := e.mind.of[pack[10]]
	var s: SwarmMind.Swarm = e.mind.swarms[id]
	var mine: Array = Array(s.members)
	for k in mine.size() / 2:
		e.kill(mine[k])
	var rest: Array = mine.slice(mine.size() / 2)
	_said.clear()
	var apart_before := _width(rest)
	var widest := apart_before
	for n in 25:
		_step()
		widest = maxf(widest, _width(rest))
	_check("half of it gone at once, it flies apart", [_said.is_empty(), _said[0][2] if not _said.is_empty() else ""],
		[false, "scatter"])
	_check("... wider than it was (%.1f m, %.1f before)" % [widest, apart_before], widest > apart_before + 0.6, true)
	for n in 90:
		_step()
	var order: Array = _said.filter(func(x: Array) -> bool: return x[1] == id).map(func(x: Array) -> String: return x[2])
	_check("... then draws together and comes again (%s)" % ", ".join(order),
		[order.find("gather") > 0, maxi(order.find("come"), maxi(order.find("surge"), order.find("circle"))) > order.find("gather")],
		[true, true])
	_said.clear()
	for k in rest.size() / 2:
		e.kill(rest[k])
	_step(20)
	_check("... and does not break twice in a row", _said.any(func(x: Array) -> bool: return x[2] == "scatter"), false)


## How far the outermost of these is from their middle, on average of the four outermost.
func _width(ids: Array) -> float:
	var e := _world.enemies
	var middle := Vector3.ZERO
	for i: int in ids:
		middle += e.pos[i]
	middle /= ids.size()
	var far: Array = ids.map(func(i: int) -> float: return Vector2(e.pos[i].x - middle.x, e.pos[i].z - middle.z).length())
	far.sort()
	far.reverse()
	return (far[0] + far[1] + far[2] + far[3]) / 4.0


## Far from its player a member moves every other step only; near, every step.
func _check_thinking() -> void:
	var e := _fresh()
	var far := _pack("spider", 12, 8.0, 1.0)
	_step(40)
	var still := 0
	var steps := 0
	for n in 20:
		_step()
		for i in far:
			if e.pos[i].distance_to(AT) > 13.0:
				steps += 1
				still += 1 if e.moved[i] == Vector3.ZERO else 0
	_check("a far member takes every other step (%d of %d stood out)" % [still, steps],
		steps > 40 and still > steps * 0.35 and still < steps * 0.65, true)
	_step(300)
	var there := far.filter(func(i: int) -> bool: return e.pos[i].distance_to(AT) < 8.0).size()
	_check("... and gets there all the same (%d of 12)" % there, there >= 10, true)


func _check_horde() -> void:
	var e := _fresh()
	var pack := _pack("spider", 60, 14.0, 1.0)
	_step(200)
	var decided := {}
	for s: SwarmMind.Swarm in e.mind.swarms.values():
		decided[SwarmMind.DECISIONS[s.decision]] = true
	_check("a horde only rushes", [e.horde_after(1), decided.keys()], [true, ["rush"]])
	_check("... and no member has a role or a mood",
		pack.any(func(i: int) -> bool: return e.alive[i] == 1 and (e.tactics.role_of(i) != "" or e.tactics.mood_of(i) != "")), false)


func _check_load() -> void:
	var e := _fresh()
	var loners := _pack("t_loner", 12, 12.0, 1.0)
	_step(40)
	_check("a kind that does not swarm keeps its own head", _swarms_of(loners), [-1])
	e.mind.coarse = 1
	_step(40)
	_check("... till the server is loaded: plain melee ones come under the mind", loners.filter(func(i: int) -> bool: return e.mind.of[i] >= 0).size() >= 3, true)
	var load_control := LoadControl.new(_world)
	load_control.budget_ms = 10.0
	e = _fresh()
	for k in LoadControl.WINDOW:
		load_control.record(30000)
	_check("the first thing load does is that, before fewer spawn", [e.mind.coarse, load_control.spawn_scale], [1, 1.0])
	load_control.set_budget(0.0)


func _check_hook() -> void:
	var e := _fresh()
	_swap = ["surge", "gather"]
	_world.set_rule("enemy_swarm_from", 0.0, "test")
	var pack := _pack("spider", 20, 20.0)
	var closest := 100.0
	for n in 240:
		_step()
		for i in pack:
			closest = minf(closest, e.pos[i].distance_to(AT))
	_world.reset_rule("enemy_swarm_from", "test")
	_check("a mod's hook changes what a swarm does (nearest %.1f m, %d hits)" % [closest, _hits],
		closest > 4.0 and _hits == 0, true)


func _check_same() -> void:
	var states: Array = []
	for run in 2:
		var e := _fresh(7)
		var pack := _pack("spider", 24, 12.0)
		_step(300)
		states.append(pack.map(func(i: int) -> Vector3: return e.pos[i]))
	_check("the same seed gives the same fight", states[0] == states[1], true)
