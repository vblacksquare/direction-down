extends "res://tools/tests/perf/sim.gd"
## The long ticks of a server: a full match ticked by hand (World._server_tick at 60 a second, players driven by
## input frames that use all they have, full hands of cards, the enemy packets of every player built), then the things
## that make single ticks long, one after another: a wave, hundreds dead at once, chests, a handful of cards, the boss.
## Prints each part's mean, 99th percentile and worst tick, and where the worst one went.
##
## Usage: tools/tests/perf.sh spikes [enemies] [steady ticks] [players]     --cards=N (60), --planet=ashen_coast
##
## The same seed does the same work (run at --fixed-fps 60, as perf.sh does): the checksum of each part says whether
## two versions of the game played it alike.
##
## --out=FILE writes the time of every tick, one "part,ms,section=ms;..." a line (a file that is there grows). A busy machine stretches single ticks by hundreds
## of milliseconds; since every run does the same work, the least of each tick over several runs is its own cost:
## tools/tests/perf/spikes_best.py.

const PHYS := 1.0 / 60.0

var _rows: Array = []
var _seq := 0
var _hash := 0
var _frame_tick := 0


func _run() -> void:
	Perf.enabled = true
	Perf._last_report = 1e18
	Abilities.infinite_mana = true
	var enemies := arg("enemies", 500)
	var steady := arg("ticks", 1200)
	# The players have no connection behind them, and what is sent to one of them alone (a card gained, a chest) says
	# so each time, stack and all: that would be most of the cost of the ticks where cards are handed out.
	Engine.print_error_messages = false
	_setup_match(enemies)
	_world.fixed_difficulty = 3.0
	var cards := arg("cards", 60)
	var pool: Array = Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.pack != "" and not d.hidden and not d.archived and not d.innate and d.chest_allowed)
	pool.sort_custom(func(a: ItemDef, b: ItemDef) -> bool: return a.id < b.id)
	var deal := RandomNumberGenerator.new()
	deal.seed = 7
	for peer: int in peers:
		for n in cards:
			_world.give_item(_world.players[peer], (pool[deal.randi() % pool.size()] as ItemDef).id)
	Engine.print_error_messages = true
	await _part("warm-up", 600)
	_rows.clear()
	print("[spikes] measuring from frame %d" % Engine.get_process_frames())
	await _part("fight", steady)
	print("[spikes] fight over at frame %d" % Engine.get_process_frames())
	await _part("wave of 250", 120, _wave.bind(250))
	await _part("all near die at once", 180, _massacre)
	await _part("chests", 90, _chests)
	await _part("10 cards each", 90, _cards.bind(pool, deal, 10))
	await _part("the boss arrives", 900, _boss)
	print("[profile spikes] enemies=%d players=%d cards=%d" % [enemies, peers.size(), cards])
	print("  %-24s %6s %8s %8s %8s %11s   worst tick went to" % ["part", "ticks", "mean", "p99", "worst", "checksum"])
	for row: Array in _rows:
		print("  %-24s %6d %8.2f %8.2f %8.2f %11d   %s" % row)
	print("  alive %d, kills %d, projectiles fired %d" % [_world.enemies.alive_count, _world.counters.kills,
		_world.counters.projectiles])
	get_tree().quit(0)


## `ticks` physics ticks, the first of them with what `push` does in it.
func _part(name: String, ticks: int, push := Callable()) -> void:
	var times := PackedFloat32Array()
	var worst := 0.0
	var where := ""
	var lines := PackedStringArray()
	for n in ticks:
		var inputs := _inputs()
		var t := Time.get_ticks_usec()
		if n == 0 and push.is_valid():
			Engine.print_error_messages = false
			push.call()
			Engine.print_error_messages = true
		var pushed := (Time.get_ticks_usec() - t) / 1000.0
		for peer: int in peers:
			(_world.players[peer] as Player).receive_input([inputs[peer]])
		_world._server_tick(PHYS)
		if _world.tick % NetConst.SNAPSHOT_EVERY == 0:
			var s := Perf.begin()
			for peer: int in peers:
				for packet in _world.replicator.packets_for(peer, _world.players[peer], _world.tick):
					_hash = hash([_hash, packet])
			Perf.end("packets", s)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		times.append(ms)
		var seen := PackedStringArray(["push=%.2f" % pushed])
		for section: String in Perf._sections:
			seen.append("%s=%.2f" % [section, Perf._sections[section][0] / 1000.0])
		lines.append("%s,%.3f,%s" % [name, ms, ";".join(seen)])
		if ms > worst:
			worst = ms
			var parts := []
			for section: String in Perf._sections:
				parts.append([Perf._sections[section][0] / 1000.0, section])
			parts.sort()
			parts.reverse()
			where = " ".join(parts.slice(0, 4).map(func(p: Array) -> String: return "%s %.1f" % [p[1], p[0]]))
			if pushed > 0.5:
				where = "push %.1f %s" % [pushed, where]
		Perf._sections.clear()
		Perf._values.clear()
		if n % 2 == 0:
			var e := _world.enemies
			_hash = hash([_hash, e.pos, e.hp, e.gen, _world.counters.kills])
		await get_tree().process_frame
	var out := Net.arg("out", "")
	if out != "":
		var file := FileAccess.open(out, FileAccess.READ_WRITE if FileAccess.file_exists(out) else FileAccess.WRITE)
		file.seek_end()
		for line in lines:
			file.store_line(line)
	times.sort()
	var sum := 0.0
	for ms in times:
		sum += ms
	_rows.append([name, ticks, sum / ticks, times[mini(int(ticks * 0.99), ticks - 1)], worst, _hash, where])


## What each player's game would send this tick: it turns to the nearest enemy, walks a ring and uses all it has.
func _inputs() -> Dictionary:
	_seq += 1
	var out := {}
	for k in peers.size():
		var p: Player = _world.players[peers[k]]
		var yaw := _seq * PHYS * 0.45 + k
		var pitch := 0.0
		var near := _world.enemies.nearest(p.position, 60.0, 1)
		if not near.is_empty():
			var at := _world.enemies.center_of(near[0]) - p.eye()
			yaw = atan2(-at.x, -at.z)
			pitch = atan2(at.y, Vector2(at.x, at.z).length())
		var pressed: Array = []
		for id: String in p.ability_state:
			if (Content.abilities[id] as AbilityDef).reach > 0.0 or (_seq + k * 37) % 120 == 0:
				pressed.append(Abilities.index_of(id))
		var move := Vector2(1.0, -0.4).normalized()
		out[peers[k]] = [_seq, move.x, move.y, yaw, pitch, NetConst.BTN_SPRINT,
			pressed.slice(0, Abilities.MAX_PER_FRAME), 0]
	return out


func _wave(count: int) -> void:
	for i in count:
		var def: EnemyDef = _world.director._pick()
		var p: Player = _world.players[peers[i % peers.size()]]
		var at := _world.level.clamp_inside(p.position + Vector3(12.0 + i % 20, 0.0, 0.0).rotated(Vector3.UP, i * 2.4))
		at.y = _world.level.height_at(at.x, at.z)
		if def:
			_world.director.put(def.id, at)


func _massacre() -> void:
	var by := {"kind": "player", "id": peers[0]}
	var e := _world.enemies
	for i in e.size:
		if e.alive[i] == 1:
			Combat.deal(_world, by, {"kind": "enemy", "id": i}, 1e7, "pure", 1.0)


func _chests() -> void:
	var taken := {}
	for peer: int in peers:
		var p: Player = _world.players[peer]
		for o: Dictionary in _world.objects.list.values():
			if o.used or taken.has(o.id) or MapObjects.def_of(o).cost <= 0.0:
				continue
			taken[o.id] = true
			p.teleport(o.pos + Vector3(1.2, 0.5, 0.0))
			p.gold += float(_world.objects.cost_of(o, p)) + 1.0
			_world.objects.use(p, o)
			break


func _cards(pool: Array, deal: RandomNumberGenerator, count: int) -> void:
	for peer: int in peers:
		for n in count:
			_world.give_item(_world.players[peer], (pool[deal.randi() % pool.size()] as ItemDef).id)


func _boss() -> void:
	var at := _world.boss_fight.point()
	for k in peers.size():
		var p: Player = _world.players[peers[k]]
		var near := at + Vector3(6.0, 0.0, 0.0).rotated(Vector3.UP, k)
		near.y = _world.level.height_at(near.x, near.z) + 0.3
		p.teleport(near)
	_world.boss_fight.activate({"kind": "player", "id": peers[0]})
