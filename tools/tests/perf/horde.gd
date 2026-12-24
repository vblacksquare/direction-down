extends "res://tools/tests/perf/sim.gd"
## The server's tick with a growing pack of spiders after running players (tools/tests/perf.sh horde). Every measured
## tick is printed, so that the best of several runs of the same tick can be taken: the runs do the same work.
##
## Usage: tools/tests/perf.sh horde [last size] [players]
##   --first=500 --step=500   the pack sizes
##   --warmup=20 --ticks=24   ticks run before and while measuring at each size
##   --picture=PATH           a top-down PNG of the last state
##   --load=3                 as an overloaded server runs it: the LoadControl level (0..3)

const Pack := preload("res://tools/tests/perf/pack.gd")
## An enemy this near a player (metres, flat) is in the fight.
const CONTACT := 2.5


func _move_players() -> void:
	Pack.run(self)


func _run() -> void:
	_setup_match(0)
	Pack.begin(self)
	var level: Dictionary = LoadControl.LEVELS[clampi(arg("load", 0), 0, LoadControl.LEVELS.size() - 1)]
	_world.enemies.far = float(level.far)
	_world.enemies.lod_every = int(level.lod_every)
	var projectile := _player_projectile()
	var last := arg("enemies", 10000)
	var step := arg("step", 500)
	var ticks := arg("ticks", 24)
	var checksum := 0
	for n in range(arg("first", mini(500, last)), last + 1, step):
		Pack.grow(self, n)
		for w in arg("warmup", 20):
			_step_world(projectile)
			_snapshot()
		var bytes := 0
		var bites := 0
		var contact := 0
		var heap := 0
		var sunk := 0.0
		_counted = true
		for m in ticks:
			var before := _world.enemies.attack_count.duplicate()
			_times.clear()
			_step_world(projectile)
			var sent := _snapshot()
			var total := 0.0
			for section: String in _times:
				total += _times[section] / 1000.0
			print("TICK,%d,%d,%d,%.3f,%.3f,%.3f" % [peers.size(), n, m, total, _times["enemies.step"] / 1000.0,
				(_times["replicator.prepare"] + _times["replicator.packets_for"]) / 1000.0])
			for peer: int in sent[0]:
				for packet: PackedByteArray in sent[0][peer]:
					bytes += packet.size()
			for part: Array in sent[1]:
				bytes += var_to_bytes(part).size() * peers.size()
			var e := _world.enemies
			for i in before.size():
				if e.alive[i] == 1 and e.attack_count[i] != before[i]:
					bites += 1
			checksum = hash([checksum, e.pos, e.hp])
		_counted = false
		var crowd := _crowd()
		contact = crowd[0]
		heap = crowd[1]
		sunk = crowd[2]
		print("SIZE,%d,%d,%d,%.1f,%.1f,%d,%d,%.3f,%d" % [peers.size(), n, _world.enemies.alive_count,
			bytes / float(ticks * peers.size()) * 30.0 / 1024.0, bites * 30.0 / ticks / peers.size(), contact, heap, sunk, checksum])
	var path := Net.arg("picture", "")
	if path != "":
		Pack.picture(self, path)
	get_tree().quit(0)


## [enemies within CONTACT of a player, the most bodies standing in one square metre at one height, how deep the bodies
## near a player sink into their nearest neighbour on average (share of the two radii)].
func _crowd() -> Array:
	var e := _world.enemies
	var cells := {}
	var contact := 0
	var near: Array[int] = []
	for i in e.size:
		if e.alive[i] == 0:
			continue
		var p := e.pos[i]
		var key := Vector3i(floori(p.x), floori(p.y), floori(p.z))
		cells[key] = int(cells.get(key, 0)) + 1
		for peer: int in peers:
			var at: Vector3 = (_world.players[peer] as Player).position
			var d2 := Vector2(p.x - at.x, p.z - at.z).length_squared()
			if d2 < CONTACT * CONTACT and absf(p.y - at.y) < 2.0:
				contact += 1
			if d2 < 225.0:
				near.append(i)
				break
	var heap := 0
	for count: int in cells.values():
		heap = maxi(heap, count)
	var sunk := 0.0
	for i in near:
		var deepest := 0.0
		var p := e.pos[i]
		for j in near:
			var q := e.pos[j]
			if j == i or absf(q.y - p.y) >= e.height_of(i) * 0.8:
				continue
			var min_d := e.radius_of(i) + e.radius_of(j)
			var d2 := Vector2(p.x - q.x, p.z - q.z).length_squared()
			if d2 < min_d * min_d:
				deepest = maxf(deepest, 1.0 - sqrt(d2) / min_d)
		sunk += deepest
	return [contact, heap, sunk / maxi(near.size(), 1)]
