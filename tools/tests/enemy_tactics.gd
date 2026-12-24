extends "res://tools/tests/lib/enemy_ground.gd"
## Tactics (EnemyTactics) on a real server-side World: moods of lone enemies vary and are not in step, running off is rare,
## ranged ones keep shooting and move between shots, a pack surrounds its player and attacks in waves, a horde drops all
## of it and presses straight on, a standing player takes about what they did without any of it from a few or a pack, the
## same seed gives the same fight, and mods can change all of it.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/enemy_tactics.gd

## Where the player stands.
const AT := Vector3(0.0, 0.0, 30.0)

var _p: Player
## What the player has been dealt since it was last set to 0, and the swarm's turns: [clock, lull].
var _damage := 0.0
var _turns: Array = []
var _changes: Array = []
var _called := 0


func _register() -> void:
	var info := ModInfo.new()
	info.id = "test"
	var api := ModApi.new(info)
	var known := Mods.problems.size()
	api.mood({"id": "t_back", "seconds": [1.0, 1.0], "steer": _back})
	api.enemy({"id": "t_shy", "speed": 4.0, "damage": 5.0, "attack_range": 1.5, "weight": 0.0,
		"tactics": {"moods": {"t_back": 1.0}, "bend": 0.0, "swarm": 0.0}})
	api.enemy({"id": "t_plain", "speed": 4.0, "damage": 5.0, "attack_range": 1.5, "weight": 0.0, "tactics": "none"})
	api.enemy({"id": "t_mind", "speed": 4.0, "damage": 5.0, "attack_range": 1.5, "weight": 0.0,
		"behavior": func(turn: EnemyTurn) -> bool:
			turn.direction = turn.to_target()
			return true})
	_check("what the mod registers is fine", Mods.problems.size(), known)
	api.enemy({"id": "t_typo", "weight": 0.0, "tactics": {"mood": {}, "roles": {"pres": 1.0}}})
	_check("a wrong field and a wrong role of tactics are reported", Mods.problems.size() - known, 2)


func _back(turn: EnemyTurn) -> void:
	_called += 1
	turn.direction = -turn.to_target()


func _run() -> void:
	Hooks.on("damage.before", func(ctx: Dictionary) -> void:
		if ctx.target.kind == "player":
			_damage += ctx.amount
			ctx.cancel = true)
	Hooks.on("enemy.swarm", func(ctx: Dictionary) -> void:
		_turns.append([_world.enemies.clock(), ctx.lull]))
	Hooks.on("enemy.mood", func(ctx: Dictionary) -> void:
		_changes.append([_world.enemies.clock(), ctx.enemy, ctx.mood]))
	_flatten()
	_p = _player(AT)
	_check_moods()
	_check_flee()
	_check_ranged()
	_check_swarm()
	_check_horde()
	_check_sides()
	_check_damage()
	_check_same()
	_check_mods()
	_finish("enemy_tactics")


## A new, empty enemy world (slots, generations and clock from the start) with the rng at `seed_value`, the player standing.
func _fresh(seed_value: int, tactics: bool = true) -> EnemyWorld:
	for k in 90:  # let what is in the air come down
		_world.projectiles.step(DT)
	_world.enemies = EnemyWorld.new(_world)
	_world.rng.seed = seed_value
	if tactics:
		_world.reset_rule("enemy_mood_time", "test")
		_world.reset_rule("enemy_swarm_from", "test")
	else:
		_world.set_rule("enemy_mood_time", 0.0, "test")
		_world.set_rule("enemy_swarm_from", 0.0, "test")
	_p.position = AT
	_damage = 0.0
	_turns.clear()
	_changes.clear()
	return _world.enemies


func _crowd(ids: Array, count: int, from: float = 14.0) -> Array[int]:
	var out: Array[int] = []
	for k in count:
		var at := Vector3((k % 8 - 3.5) * 2.0, 0.0, from - float(k / 8) * 1.6) if count > 1 else Vector3(1.0, 0.0, from)
		out.append(_world.enemies.spawn(ids[k % ids.size()], at, {}, 1.0))
	return out


func _step() -> void:
	_world.enemies.step(DT)
	_world.projectiles.step(DT)


func _check_moods() -> void:
	# The longest a spider goes between two attacks once it has started one, without tactics and with them.
	var quiet := [0, 0]
	var e: EnemyWorld
	var six: Array[int] = []
	var seen := {}
	var together := 0  # steps in which all of them are in one and the same mood
	var began := {}  # step -> how many changed their mood in it
	for with: int in [0, 1]:
		e = _fresh(1, with == 1)
		six = _crowd(["spider"], 6)
		var last := {}
		var since := {}
		var count := {}
		for n in 1800:
			_step()
			var moods := {}
			for i in six:
				if count.get(i, 0) != e.attack_count[i]:
					count[i] = e.attack_count[i]
					since[i] = n
				elif since.has(i):
					quiet[with] = maxi(quiet[with], n - since[i])
				var mood := e.tactics.mood_of(i)
				if mood == "":
					continue
				seen[mood] = true
				moods[mood] = int(moods.get(mood, 0)) + 1
				if last.get(i, "") != mood:
					began[n] = int(began.get(n, 0)) + 1
					last[i] = mood
			if moods.values().max() != null and moods.values().max() == six.size():
				together += 1
	var at_once := began.values().filter(func(k: int) -> bool: return k >= 3).size()
	_check("a few lone spiders try several moods (%s)" % ", ".join(seen.keys()), seen.size() >= 4, true)
	_check("... and not in step: %d of %d changes came three at a time, all six alike %d of 1800 steps"
		% [at_once, began.size(), together], at_once <= began.size() / 10 and together < 360, true)
	_check("... none leaves off attacking for much longer than without them (%.1f s at most, %.1f s without)"
		% [quiet[1] * DT, quiet[0] * DT], quiet[1] <= quiet[0] + 6.0 / DT, true)
	_check("with few of them there is no swarm", [_turns.size(), e.tactics.role_of(six[0])], [0, ""])


## A player runs straight at a lone spider again and again.
func _check_flee() -> void:
	_fresh(2)
	var fled := 0
	var charges := 200
	for k in charges:
		var e := _world.enemies
		e.clear()
		_p.position = AT
		var i := e.spawn("spider", Vector3(0.0, 0.0, 18.0), {}, 1.0)
		for n in 45:
			var way := e.pos[i] - _p.position
			way.y = 0.0
			if way.length() > 1.5:
				_p.position += way.normalized() * 7.0 * DT
			e.step(DT)
			if e.tactics.mood_of(i) == "flee":
				fled += 1
				break
	_check("a charged spider now and then runs off, rarely (%d of %d charges)" % [fled, charges],
		fled > charges / 50 and fled < charges / 4, true)
	var e := _fresh(3)
	var six := _crowd(["spider"], 6)
	var alone := 0
	for n in 900:
		_step()
		for i in six:
			alone += 1 if e.tactics.mood_of(i) == "flee" else 0
	_check("... and never from one who stands", alone, 0)


func _check_ranged() -> void:
	for id: String in ["wisp", "golem"]:
		var shots := [0, 0]
		var travelled := 0.0
		var moods := {}
		for with: int in [0, 1]:
			for seed_value: int in [4, 5, 6]:
				var e := _fresh(seed_value, with == 1)
				var i := _crowd([id], 1)[0]
				var count := e.attack_count[i]
				for n in 1800:
					var was := e.pos[i]
					_step()
					if e.attack_count[i] != count:
						shots[with] += 1
						count = e.attack_count[i]
					if with == 1 and n > 300:
						travelled += Vector2(e.pos[i].x - was.x, e.pos[i].z - was.z).length()
						moods[e.tactics.mood_of(i)] = true
		_check("a %s keeps shooting (%d shots, %d without tactics)" % [id, shots[1], shots[0]],
			shots[1] >= shots[0] * 0.85, true)
		_check("... and moves between its shots (%.1f m/s, moods %s)" % [travelled / (1500 * 3 * DT), ", ".join(moods.keys())],
			travelled / (1500 * 3 * DT) > 0.5 and moods.size() >= 2, true)


func _check_swarm() -> void:
	var behind := [0, 0]  # enemy steps on the far side of the player, without and with the plan
	for with: int in [0, 1]:
		var e := _fresh(7, with == 1)
		var crowd := _crowd(["spider"], 24)
		for n in 900:
			_step()
			if n > 150:
				for i in crowd:
					behind[with] += 1 if e.pos[i].z > AT.z + 0.8 else 0
	_check("a crowd goes round behind its player (%d enemy steps there, %d without the plan)" % [behind[1], behind[0]],
		behind[1] > behind[0] and behind[1] > 24 * 750 / 6, true)

	var e := _fresh(8)
	var crowd := _crowd(["spider"], 24)
	var roles := {}
	var sectors := {}
	var bites := {false: 0, true: 0}
	var steps := {false: 0, true: 0}
	var counts := {}
	var mixed := 0  # steps in which some have heard of the change and some have not yet
	for n in 1800:
		_step()
		if _turns.is_empty() or n < 150:
			continue
		var lull: bool = _turns[-1][1]
		var numbers := {}
		steps[lull] += 1
		for i in crowd:
			roles[e.tactics.role_of(i)] = true
			numbers[e.tactics.wave[i]] = true
			var off := Vector2(e.pos[i].x - AT.x, e.pos[i].z - AT.z)
			if off.length() < 6.0:
				sectors[floori((off.angle() + PI) / (TAU / 8.0)) % 8] = true
			if counts.get(i, e.attack_count[i]) != e.attack_count[i]:
				bites[lull] += 1
			counts[i] = e.attack_count[i]
		mixed += 1 if numbers.size() > 1 else 0
	var waves := _turns.filter(func(t: Array) -> bool: return not t[1]).size()
	var lulls := _turns.size() - waves
	_check("with many it has a plan of waves and lulls (%d and %d in a minute)" % [waves, lulls],
		waves >= 5 and lulls >= 5, true)
	roles.erase("")
	_check("... roles to press, go round and hold", roles.size(), 3)
	_check("... all round the player", sectors.size(), 8)
	var rate := func(lull: bool) -> float: return bites[lull] / maxf(steps[lull] * DT, 0.01)
	_check("... biting in the waves (%.1f/s) far more than in the lulls (%.1f/s)" % [rate.call(false), rate.call(true)],
		rate.call(false) > rate.call(true) * 1.5, true)
	_check("... a change reaches them one after another, not all at once (%d steps in between)" % mixed, mixed > 0, true)
	var from := int(Dials.of("enemy_swarm_from"))
	e = _fresh(9)
	crowd = _crowd(["spider"], from - 1, 24.0)
	for n in 150:
		_step()
	_check("one short of a swarm has none", _turns.size(), 0)
	_crowd(["spider"], 2, 22.0)
	for n in 150:
		_step()
	_check("... and with %d it takes over" % (from + 1), _turns.size() > 0 and e.tactics.role_of(crowd[0]) != "", true)


## Too many for tactics: no moods, roles or waves, straight in; and back to them once it has thinned out.
func _check_horde() -> void:
	var from := int(Dials.of("enemy_horde_from"))
	var e := _fresh(10)
	var crowd := _crowd(["spider"], from + 20, 24.0)
	var begin := 0.0
	for i in crowd:
		begin += e.pos[i].distance_to(AT)
	for n in 45:
		_step()
	var after := 0.0
	for i in crowd:
		after += e.pos[i].distance_to(AT)
	var tricks := crowd.filter(func(i: int) -> bool:
		return e.tactics.mood_of(i) != "" or e.tactics.role_of(i) != "" or e.tactics.use[i] != 0 \
				or e.tactics.haste[i] != 1.0 or e.tactics.quiet[i] != 0.0).size()
	_check("%d after one player are a horde" % crowd.size(), e.tactics.horde.has(1), true)
	_check("... with no mood, role or wave among them (%d with one), and no plan" % tricks,
		[tricks, _turns.size(), e.tactics.plans.has(1)], [0, 0, false])
	_check("... pressing straight on (%.1f m nearer each in 1.5 s)" % ((begin - after) / crowd.size()),
		(begin - after) / crowd.size() > 3.0, true)
	for n in 450:
		_step()
	_check("... and biting (%.0f damage in 15 s)" % _damage, _damage > 0.0, true)
	var still := int(from * 0.8)
	for k in crowd.size() - still:
		e.kill(crowd[k])
	for n in 150:
		_step()
	_check("it is still one a little below what made it", e.tactics.horde.has(1), true)
	var few := int(from * 0.5)
	for k in range(crowd.size() - still, crowd.size() - few):
		e.kill(crowd[k])
	for n in 150:
		_step()
	var left := crowd.filter(func(i: int) -> bool: return e.alive[i] == 1 and e.tactics.role_of(i) != "").size()
	_check("thinned out to %d it is a swarm with a plan again (%d in a role)" % [few, left],
		[e.tactics.horde.has(1), e.tactics.plans.has(1), left > 0], [false, true, true])

	# Past SAMPLE enemies a plan counts only some of them: still a horde.
	e = _fresh(10)
	for k in 3:
		_crowd(["spider"], 300, 24.0 - k * 2.0)
	for n in 45:
		_step()
	_check("%d of them are counted by a sample and are a horde all the same" % e.size,
		[e.size > EnemyTactics.SAMPLE, e.tactics.horde.has(1)], [true, true])


## With sides: an ally of the players has no tactics and runs from nobody; enemies after one another have moods but make
## no swarm or horde round the player who stands by.
func _check_sides() -> void:
	var e := _fresh(13)
	var allies := _crowd(["spider"], 4, 26.0)
	for i in allies:
		e.set_side(i, "players", {"kind": "player", "id": 1})
		# They outlast the test: with them gone the others would turn on the player.
		e.max_hp[i] = 1.0e6
		e.hp[i] = 1.0e6
	var foes: Array[int] = []
	for k in 12:
		foes.append(e.spawn("spider", Vector3((k % 6 - 2.5) * 1.5, 0.0, 18.0 - k / 6 * 1.5), {}, 1.0))
		e.set_side(foes[-1], "rats")
	var tricks := 0
	var moods := {}
	for n in 300:
		_step()
		# The player runs about among them.
		_p.position = AT + Vector3(sin(n * DT * 4.0) * 3.0, 0.0, 0.0)
		for i in allies:
			if e.alive[i] == 1 and (e.tactics.mood_of(i) != "" or e.tactics.role_of(i) != "" or e.tactics.use[i] != 0):
				tricks += 1
		for i in foes:
			if e.alive[i] == 1 and e.tactics.mood_of(i) != "":
				moods[e.tactics.mood_of(i)] = true
	_check("an ally of the players has no mood or role (%d enemy steps with one)" % tricks, tricks, 0)
	_check("... those after an ally have moods (%s)" % ", ".join(moods.keys()), moods.size() > 0, true)
	_check("... and are no swarm round the player, being after others",
		[_turns.size(), e.tactics.horde.is_empty()], [0, true])


## What a standing player takes in a minute, with tactics against without, over a few seeds.
func _check_damage() -> void:
	for case: Array in [["spider", 1], ["golem", 1], ["wisp", 1], ["coast_hopper", 1], ["spider", 5], ["spider", 12],
			["spider", 35], ["golem", 8], ["coast_hopper", 10]]:
		var dealt := [0.0, 0.0]
		for with: int in [0, 1]:
			for seed_value: int in ([11, 12, 13, 14] if case[1] < 30 else [11, 12]):
				_fresh(seed_value, with == 1)
				_crowd([case[0]], case[1])
				for n in 1800:
					_step()
				dealt[with] += _damage
		var share: float = dealt[1] / maxf(dealt[0], 1.0)
		_check("%d %s: about as much damage as without tactics (%.0f%%)" % [case[1], case[0], share * 100.0],
			share >= 0.85 and share <= 1.15, true)


func _check_same() -> void:
	var runs: Array = []
	for seed_value: int in [21, 21, 22]:
		var e := _fresh(seed_value)
		var mixed := _crowd(["spider", "spider", "wisp", "golem"], 14)
		var seen := 0
		for n in 600:
			_step()
			for i in mixed:
				seen = hash([seen, e.pos[i], e.tactics.mood[i], e.tactics.role[i]])
		runs.append([seen, _damage])
	_check("the same seed gives the same fight", runs[0] == runs[1], true)
	_check("... another seed another", runs[0] != runs[2], true)


func _check_mods() -> void:
	var e := _fresh(31)
	var shy := e.spawn("t_shy", Vector3(0.0, 0.0, 24.0), {}, 1.0)
	_called = 0
	for n in 90:
		_step()
	_check("a mod's mood steers its enemy (%d calls)" % _called,
		[_called > 3, e.tactics.mood_of(shy), e.pos[shy].z < 20.0], [true, "t_back", true])

	e = _fresh(32)
	var plain := e.spawn("t_plain", Vector3(0.0, 0.0, 10.0), {}, 1.0)
	var mind := e.spawn("t_mind", Vector3(6.0, 0.0, 10.0), {}, 1.0)
	var off := 0.0
	for n in 90:
		_step()
		off = maxf(off, absf(e.pos[plain].x))
	_check("\"none\" goes straight at the player, without moods (%.2f m off the line)" % off,
		[off < 0.3, e.tactics.mood_of(plain)], [true, ""])
	_check("a behaviour of its own keeps all the say", e.tactics.mood_of(mind), "")

	e = _fresh(33)
	var turned := func(ctx: Dictionary) -> void: ctx.mood = "follow"
	Hooks.on("enemy.mood", turned)
	var spider := e.spawn("spider", Vector3(0.0, 0.0, 20.0), {}, 1.0)
	for n in 30:
		_step()
	_check("a hook changes the mood taken up", e.tactics.mood_of(spider), "follow")
	Hooks.off("enemy.mood", turned)
	_check("... and code may set one", [e.tactics.set_mood(spider, "circle", 5.0), e.tactics.mood_of(spider),
		e.tactics.set_mood(spider, "no_such")], [true, "circle", false])
