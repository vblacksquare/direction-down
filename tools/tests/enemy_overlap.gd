extends "res://tools/tests/lib/enemy_ground.gd"
## Enemies are solid to each other: a crowd of mixed types pressing on a player does not sink into itself, the heavy shove
## the small aside, the boss and what is rooted give no way, nobody ends up in a wall or under the ground, a standing crowd
## stands still, and whoever is held up gets past: climbers over, jumpers over, hoppers (EnemyDef.hop) over, the rest round.
## Exits with code 1 if a check fails.
##
## Usage: tools/tests/run_all.sh enemy_overlap

## Bodies may sink into each other this far, as a share of their two radii.
const TOLERANCE := 0.1
## Twice that: what counts as sunk into each other.
const DEEP := 0.2


func _register() -> void:
	Content.register_enemy(EnemyDef.new({"id": "test_walker", "speed": 4.0, "radius": 0.6, "height": 1.6,
		"attack_range": 1.5}, "test"))
	Content.register_enemy(EnemyDef.new({"id": "test_hop", "speed": 4.0, "radius": 0.6, "height": 1.6,
		"attack_range": 1.5, "hop": 1.0}, "test"))


func _run() -> void:
	_check_crowd()
	_check_heavy()
	_check_walls()
	_check_standing()
	_check_past()
	_finish("enemy_overlap")


## How far two enemies on the same level are sunk into each other (share of their radii), 0 if they are apart or one is
## above the other (they share less than half the height of the lower one), or one is in the air on a leap.
func _sunk(i: int, j: int) -> float:
	var e := _world.enemies
	var a := e.pos[i]
	var b := e.pos[j]
	if minf(a.y + e.height_of(i), b.y + e.height_of(j)) - maxf(a.y, b.y) < 0.5 * minf(e.height_of(i), e.height_of(j)):
		return 0.0
	for k: int in [i, j]:
		var def := e.defs[e.etype[k]]
		if (def.jump_height > 0.0 or float(def.get("hop") if "hop" in def else 0.0) > 0.0) and e.vel[k].y != 0.0:
			return 0.0
	var both := e.radius_of(i) + e.radius_of(j)
	return maxf(1.0 - Vector2(a.x - b.x, a.z - b.z).length() / both, 0.0)


## The deepest pair now, and into `share` how many pairs of touching ones are over the tolerance.
func _deepest(ids: Array[int], count: Dictionary = {}) -> float:
	var worst := 0.0
	for n in ids.size():
		for m in range(n + 1, ids.size()):
			var s := _sunk(ids[n], ids[m])
			worst = maxf(worst, s)
			if s > 0.0:
				count.touching = int(count.get("touching", 0)) + 1
				if s > DEEP:
					count.deep = int(count.get("deep", 0)) + 1
	return worst


## Spiders, hoppers, golems, grabbers and soldiers run at a player from all round.
func _check_crowd() -> void:
	_flatten()
	var p := _player(Vector3(0.0, 0.0, 22.0))
	var e := _world.enemies
	var kinds := ["spider", "spider", "spider", "spider", "coast_hopper", "spider", "test_walker", "army_herald", "spider",
		"coast_grabber", "golem", "army_bulwark"]
	var ids: Array[int] = []
	for k in 36:
		var a := k * TAU / 36.0
		var at := Vector3(sin(a), 0.0, cos(a)) * (6.0 + 2.0 * (k % 3))
		ids.append(e.spawn(kinds[k % kinds.size()], p.position + at, {}, 1.0))
	var count := {}
	var since := {}  # pair -> ticks it has been too deep for
	var held := 0
	for tick in 450:
		e.step(DT)
		p.hp = p.stats.max_health
		if tick < 150:
			continue
		_deepest(ids, count)
		for n in ids.size():
			for m in range(n + 1, ids.size()):
				var pair := n * 100 + m
				since[pair] = int(since.get(pair, 0)) + 1 if _sunk(ids[n], ids[m]) > DEEP else 0
				if since[pair] > 12:
					held += 1
	var touching := maxf(float(count.get("touching", 0)), 1.0)
	var deep := float(count.get("deep", 0)) / touching
	var stayed := float(held) / touching
	_check("a crowd of mixed types touches", touching > 1000.0, true)
	# Deeper for a moment: one lands among others off a leap or a back.
	_check("... few are deeper than twice the tolerance (share of touching pairs %.3f)" % deep, deep < 0.08, true)
	_check("... and hardly a pair stays so for longer than 0.4 s (%.4f)" % stayed, stayed < 0.005, true)
	_clear()


## A heavy one walks through small ones: they give way, it keeps its line. A boss and what is rooted are not moved at all.
func _check_heavy() -> void:
	_flatten()
	var p := _player(Vector3(0.0, 0.0, 40.0))
	var e := _world.enemies
	var bulwark := e.spawn("army_bulwark", Vector3(0.0, 0.0, 10.0), {}, 1.0)
	e.attack_cd[bulwark] = 1000.0
	e.yaw[bulwark] = PI  # it swings its shield round slowly: already facing where it goes
	var spiders: Array[int] = []
	for k in 6:
		var i := _frozen("spider", Vector3((k % 2) * 0.5 - 0.25, 0.0, 13.0 + k * 1.2))
		e.speed[i] = 0.01  # it stands, but it is not rooted
		spiders.append(i)
	var strayed := 0.0
	for tick in 200:
		e.step(DT)
		strayed = maxf(strayed, absf(e.pos[bulwark].x))
	_check("a bulwark walks through a row of spiders", e.pos[bulwark].z > 22.0, true)
	_check("... keeping its line (strays %.2f m)" % strayed, strayed < 0.6, true)
	var deepest := 0.0
	for i in spiders:
		deepest = maxf(deepest, _sunk(bulwark, i))
	_check("... leaving none inside it", deepest < TOLERANCE + 0.05, true)
	_clear()

	_flatten()
	p = _player(Vector3(0.0, 0.0, 40.0))
	var nest := e.spawn("nest_heart", Vector3(0.0, 0.0, 14.0), {}, 1.0)
	var boss := _frozen("rotten_treant", Vector3(5.0, 0.0, 14.0))
	e.rooted[boss] = 0.0
	var nest_at := e.pos[nest]
	var boss_at := e.pos[boss]
	var ids: Array[int] = []
	for k in 10:
		ids.append(e.spawn("golem" if k < 2 else "spider", Vector3(k % 5 * 1.2 - 2.4, 0.0, 6.0 + k / 5 * 1.5), {}, 1.0))
	ids.append(e.spawn("spider", nest_at + Vector3(0.1, 0.0, 0.0), {}, 1.0))
	for tick in 150:
		e.step(DT)
		p.hp = p.stats.max_health
	_check("a nest is not pushed", e.pos[nest].distance_to(nest_at), 0.0, 0.001)
	_check("... nor a boss", e.pos[boss].distance_to(boss_at), 0.0, 0.001)
	var inside := 0.0
	for i in ids:
		inside = maxf(inside, maxf(_sunk(nest, i), _sunk(boss, i)))
	_check("... and nobody stays inside them (%.2f)" % inside, inside < TOLERANCE + 0.1, true)
	_clear()


## A crowd pushing into a corner: nobody is pushed into the wall or under the ground.
func _check_walls() -> void:
	_flatten(func(x: float, z: float) -> float: return 4.0 if z > 24.0 or x > 3.0 else 0.0)
	var p := _player(Vector3(2.0, 0.0, 23.0))
	var e := _world.enemies
	var ids: Array[int] = []
	for k in 30:
		ids.append(e.spawn("test_walker" if k % 2 == 0 else "test_hop",
			Vector3(k % 6 * 1.1 - 3.5, 0.0, 14.0 + k / 6 * 1.2), {}, 1.0))
	var in_wall := 0
	var under := 0
	for tick in 300:
		e.step(DT)
		p.hp = p.stats.max_health
		for i in ids:
			var at := e.pos[i]
			var h := _world.level.height_at(at.x, at.z)
			if h - at.y > EnemyWorld.STEP_UP:
				in_wall += 1
			if at.y < h - 0.01 and at.y < -0.01:
				under += 1
	_check("nobody is pushed into a wall", in_wall, 0)
	_check("... nor under the ground", under, 0)
	_clear()


## A crowd that cannot get any closer settles and stands: no jitter.
func _check_standing() -> void:
	# About bodies only: a lull of a swarm's waves that happens to fall here has them walk off and back.
	_world.set_rule("enemy_swarm_from", 0.0, "test")
	_world.set_rule("enemy_mood_time", 0.0, "test")
	_flatten()
	var p := _player(Vector3(0.0, 0.0, 22.0))
	var e := _world.enemies
	var ids: Array[int] = []
	for k in 24:
		var a := k * TAU / 24.0
		ids.append(e.spawn("test_walker", p.position + Vector3(sin(a), 0.0, cos(a)) * (3.0 + 2.0 * (k % 3)), {}, 1.0))
	var walked := 0.0
	var back := 0  # steps that undo the one before: jitter
	var last: Dictionary = {}
	for tick in 300:
		var before := PackedVector3Array()
		for i in ids:
			before.append(e.pos[i])
		e.step(DT)
		p.hp = p.stats.max_health
		if tick >= 240:
			for n in ids.size():
				var step := e.pos[ids[n]] - before[n]
				walked += step.length()
				if step.length() > 0.015 and step.dot(last.get(n, Vector3.ZERO)) < -0.0001:
					back += 1
				last[n] = step
	var each := walked / ids.size() / 60.0
	var shaking := float(back) / ids.size() / 60.0
	_check("a crowd that cannot get closer hardly moves (%.4f m a tick)" % each, each < 0.03, true)
	_check("... and does not shake (share of steps undone %.3f)" % shaking, shaking < 0.03, true)
	_clear()
	_world.reset_rule("enemy_swarm_from", "test")
	_world.reset_rule("enemy_mood_time", "test")


## Held up by one that stands in a narrow way: a climber goes over it, a jumper leaps over it, one that hops hops over it.
## In the open, one that can do neither steps round.
func _check_past() -> void:
	for kind: String in ["spider", "coast_hopper", "test_hop"]:
		# A lane one body wide: only over is past.
		_flatten(func(x: float, z: float) -> float: return 6.0 if absf(x) > 0.6 and z > 8.0 and z < 30.0 else 0.0)
		var p := _player(Vector3(0.0, 0.0, 36.0))
		var e := _world.enemies
		var block := _frozen("coast_grabber", Vector3(0.0, 0.0, 16.0))
		e.own_size[block] = 0.5  # as low as a spider's back and a half
		e.set_body(block, 0.5, 1.0)
		var i := e.spawn(kind, Vector3(0.0, 0.0, 10.0), {}, 1.0)
		var over := false
		for tick in 240:
			e.step(DT)
			p.hp = p.stats.max_health
			if e.pos[i].z > 18.0:
				over = true
				break
		_check("%s gets over one standing in its way" % kind, over, true)
		_clear()
	_flatten()
	var p := _player(Vector3(0.0, 0.0, 36.0))
	var e := _world.enemies
	var block := _frozen("test_walker", Vector3(0.0, 0.0, 16.0))
	var block_at := e.pos[block]
	var i := e.spawn("test_walker", Vector3(0.0, 0.0, 12.0), {}, 1.0)
	var past := -1
	for tick in 120:
		e.step(DT)
		p.hp = p.stats.max_health
		if e.pos[i].z > 18.0:
			past = tick
			break
	_check("one that can do neither steps round", past >= 0, true)
	_check("... soon (%.1f s)" % (past * DT), past * DT < 2.5, true)
	_check("... without shoving the other far", e.pos[block].distance_to(block_at) < 0.8, true)
	_clear()

