class_name EnemyReplicator
extends RefCounted
## Decides which enemies go into each client's next snapshot.
##
## Every enemy gains priority each snapshot, faster the closer it is to that client's player,
## and is sent once it reaches 1.0: near enemies every snapshot, far ones a few times a second.
## A byte budget per snapshot caps the traffic; in a big crowd the highest priority goes first,
## so the update rate drops instead of the bandwidth growing. New enemies always go first.
##
## In a crowd of more than SLICE_FROM, those further than CLOSE from a player are looked at in turns rather than every
## snapshot, with as much priority at a time as they would have gathered, so that a snapshot costs about the same
## however many there are. A record is encoded only once it is to be sent. A crowd that big also has more bytes a
## snapshot (up to CROWD_BUDGET times the budget), most of them for what is near, and an enemy of which only its place
## and facing changed is told in a short move (EnemyCodec). A mask too big to share a packet with the records goes in
## packets of its own, less often.
##
## Up to SLICE_FROM every record is encoded once a snapshot and shared, every enemy is looked at for every client, and
## one has changed when its record has (_all_for). The above is _crowd_for, a path of its own so that a small match pays
## nothing for it.
##
## Both the encoding and the clients are shared out among the server's cores when it has taken more than one (ServerCores):
## nothing here depends on what is written for another client.

## Bytes of enemy data per client per snapshot (30 snapshots per second).
const DEFAULT_BUDGET := 900
## Largest single packet: stays under the ENet MTU together with RPC overhead.
const MAX_PACKET := 1150
## Priority gained per snapshot by distance: up to NEAR metres, up to MID, up to FAR, further.
const NEAR := 6.0
const MID := 20.0
const FAR := 45.0
const NEAR_GAIN := 3.0
const MID_GAIN := 1.0
const FAR_GAIN := 0.34
const FAREST_GAIN := 0.17
## Enemies behind the player (further than this) matter less.
const BEHIND_DISTANCE := 8.0
const BEHIND_WEIGHT := 0.5
## An enemy that has not changed is refreshed rarely (only to repair lost packets).
const UNCHANGED_WEIGHT := 0.1
const UNCHANGED_REFRESH_TICKS := 60
const NEW_PRIORITY := 1000.0
const _SLOT_BITS := 16
## Above this many enemies the far ones are looked at in turns, about this many of them a snapshot, at most every
## SLICE_MOST-th snapshot. The budget grows with the crowd from here, to CROWD_BUDGET times itself.
const SLICE_FROM := 1500
const SLICE_MOST := 8
const CROWD_BUDGET := 2.0
## Priority gained per snapshot in such a crowd: up to CLOSE metres NEAR_GAIN, up to AROUND, up to OUT, further.
const CLOSE := 8.0
const AROUND := 15.0
const OUT := 30.0
const AROUND_GAIN := 1.5
const OUT_GAIN := 0.3
const BEYOND_GAIN := 0.1
## A move is told in full again after this many ticks, in case the client has no record to move.
const FULL_TICKS := 600
## A mask over this share of the budget goes in packets of its own, every MASK_EVERY-th snapshot.
const MASK_SHARE := 0.33
const MASK_EVERY := 6

var budget := DEFAULT_BUDGET
var world: World
## Records of the current snapshot, encoded when first sent and shared by all clients, and per slot the snapshot each
## was encoded for.
var _records: Array[PackedByteArray] = []
var _encoded := PackedInt32Array()
## Up to SLICE_FROM enemies, per slot what its record says (hashed).
var _keys := PackedInt64Array()
var _snapshot := 0
var _live: Array[int] = []
## Whether this snapshot is of SLICE_FROM enemies or fewer.
var _small := true
var _mask := PackedByteArray()
## peer id -> {priority, gen, tick, interval} and, per path, {key} or {pos, yaw, hp, attacks, full}, indexed by enemy
## slot; "floor": in a big crowd, the priority below which the last snapshot had no room; "small": the path last taken.
var _clients: Dictionary = {}


func _init(p_world: World) -> void:
	world = p_world
	budget = maxi(int(Net.arg("enemy-budget", str(DEFAULT_BUDGET))), 100)


func forget(peer: int) -> void:
	_clients.erase(peer)


## Per slot: ticks between the last two updates of its enemy sent to `peer`, over which the client moves it
## (EnemyView); LagCompensation rewinds by it. Empty for a peer nothing has been sent to.
func intervals(peer: int) -> PackedByteArray:
	return _clients[peer].interval if _clients.has(peer) else PackedByteArray()


## Takes note of the living enemies. Call once per snapshot, before packets_for().
func prepare() -> void:
	var e := world.enemies
	_snapshot += 1
	_small = e.alive_count <= SLICE_FROM
	_encoded.resize(e.size)
	_live.clear()
	_mask = PackedByteArray()
	if _small:
		_encode_all()
		return
	_records.resize(e.size)
	_mask.resize((e.size + 7) >> 3)
	for i in e.size:
		if e.alive[i] == 1:
			_live.append(i)
			_mask[i >> 3] |= 1 << (i & 7)


## Every record at once. On several cores each encodes a stretch of the slots, eight at a time so that no two share a byte
## of the mask.
func _encode_all() -> void:
	var e := world.enemies
	var level := world.level
	var by_call := world.cores.changed
	var parts: Array = []
	parts.resize(world.cores.hands())
	world.cores.split((e.size + 7) >> 3, func(from: int, to: int, hand: int) -> void:
		parts[hand] = EnemyCodec.encode_slots(e, level, from * 8, mini(to * 8, e.size), by_call))
	_records.clear()
	_keys.clear()
	for part: Variant in parts:
		if part != null:
			_records.append_array(part[0])
			_keys.append_array(part[1])
			_live.append_array(part[2])
			_mask.append_array(part[3])


## The packets of all `peers` for this snapshot, in their order: packets_for() of each. `viewers`: whose eyes each sees by.
func packets_for_all(peers: Array, viewers: Array, tick: int) -> Array:
	var out: Array = []
	out.resize(peers.size())
	if not world.cores.on() or peers.size() < 2:
		for k in peers.size():
			out[k] = packets_for(peers[k], viewers[k], tick)
		return out
	# What touches nodes, or what the clients share, is done before.
	var clients: Array = []
	var from := PackedVector3Array()
	var yaw := PackedFloat64Array()
	for k in peers.size():
		clients.append(_client(peers[k]))
		from.append((viewers[k] as Player).position)
		yaw.append((viewers[k] as Player).yaw)
	world.cores.split(peers.size(), func(first: int, end: int, _hand: int) -> void:
		for k in range(first, end):
			out[k] = _all_for(clients[k], from[k], yaw[k], tick) if _small \
				else _crowd_for(clients[k], from[k], yaw[k], tick, false))
	return out


## The record of the enemy in slot `i`, encoded once a snapshot. keep: false on several threads, where none may write what
## all read.
func _record(i: int, keep: bool) -> PackedByteArray:
	if keep and _encoded[i] == _snapshot:
		return _records[i]
	var e := world.enemies
	var r := EnemyCodec.encode_record(world.level, i, e.gen[i], e.etype[i], e.pos[i], e.yaw[i],
		e.hp[i] / maxf(e.max_hp[i], 0.001), e.attack_count[i], e.elite[i], e.size_code[i], e.time_code[i],
		e.appearing[i] > 0.0)
	if keep:
		_records[i] = r
		_encoded[i] = _snapshot
	return r


## Packets for one client. The first carries the alive mask, unless it is so big that it has packets of its own.
func packets_for(peer: int, viewer: Player, tick: int) -> Array[PackedByteArray]:
	var c := _client(peer)
	if _small:
		return _all_for(c, viewer.position, viewer.yaw, tick)
	return _crowd_for(c, viewer.position, viewer.yaw, tick)


## What `peer` has been sent so far, with room for every enemy, ready for the path this snapshot takes.
func _client(peer: int) -> Dictionary:
	var c: Dictionary = _clients.get_or_add(peer, {
		"priority": PackedFloat32Array(), "gen": PackedInt32Array(), "key": PackedInt64Array(), "pos": PackedVector3Array(),
		"yaw": PackedFloat32Array(), "hp": PackedFloat32Array(), "attacks": PackedByteArray(), "tick": PackedInt32Array(),
		"full": PackedInt32Array(), "interval": PackedByteArray(), "floor": 1.0, "small": true})
	var slots := world.enemies.size
	var old: int = c.gen.size()
	if old < slots:
		for field: String in ["priority", "gen", "key", "pos", "yaw", "hp", "attacks", "tick", "full", "interval"]:
			var values: Variant = c[field]
			values.resize(slots)
			if field == "gen":
				for i in range(old, slots):
					values[i] = -1
			elif field == "interval":
				for i in range(old, slots):
					values[i] = NetConst.SNAPSHOT_EVERY
			c[field] = values
	if _small:
		c.small = true
		c.floor = 1.0
	elif c.small:
		# What a move is told against was not kept: everyone in full once.
		c.small = false
		var full: PackedInt32Array = c.full
		full.fill(-FULL_TICKS)
		c.full = full
	return c


## Every enemy, every snapshot. _crowd_for says the same with more to it.
func _all_for(c: Dictionary, from: Vector3, yaw: float, tick: int) -> Array[PackedByteArray]:
	var priority: PackedFloat32Array = c.priority
	var sent_gen: PackedInt32Array = c.gen
	var sent_key: PackedInt64Array = c.key
	var sent_tick: PackedInt32Array = c.tick
	var interval: PackedByteArray = c.interval
	var e := world.enemies
	var forward := PlayerMotor.aim_dir(yaw, 0.0)
	var queue := PackedInt64Array()
	# Read only here: held in variables of their own, since this runs for every enemy and every client, and a member
	# of another object is slower to reach.
	var pos := e.pos
	var gens := e.gen
	var keys := _keys
	var records := _records
	for i in _live:
		var gain := NEW_PRIORITY
		if sent_gen[i] == gens[i]:
			var d := pos[i] - from
			var dist := d.length()
			# Not a loop over a table: that cost more than the rest of this, for every enemy and client.
			gain = NEAR_GAIN if dist <= NEAR else (MID_GAIN if dist <= MID else (FAR_GAIN if dist <= FAR else FAREST_GAIN))
			if dist > BEHIND_DISTANCE and d.dot(forward) < 0.0:
				gain *= BEHIND_WEIGHT
			if sent_key[i] == keys[i] and tick - sent_tick[i] < UNCHANGED_REFRESH_TICKS:
				gain *= UNCHANGED_WEIGHT
		priority[i] += gain
		if priority[i] >= 1.0:
			queue.append((int(priority[i] * 100.0) << _SLOT_BITS) | i)
	queue.sort()

	var packets: Array[PackedByteArray] = []
	var alone := _mask.size() > int(budget * MASK_SHARE)
	var packet := _new_packet(-1 if alone else 0)
	var count := 0
	var used := packet.size()
	for k in range(queue.size() - 1, -1, -1):
		var i := queue[k] & ((1 << _SLOT_BITS) - 1)
		var r := records[i]
		if used + r.size() > budget:
			break
		if packet.size() + r.size() > MAX_PACKET:
			packet.encode_u16(1, count)
			packets.append(packet)
			packet = _new_packet(-1)
			used += packet.size()
			count = 0
		packet.append_array(r)
		used += r.size()
		count += 1
		priority[i] = 0.0
		# The same bounds as the time EnemyView spreads a step over.
		interval[i] = clampi(tick - sent_tick[i], NetConst.SNAPSHOT_EVERY, LagCompensation.MAX_REWIND_TICKS) \
			if sent_gen[i] == gens[i] else NetConst.SNAPSHOT_EVERY
		sent_gen[i] = gens[i]
		sent_key[i] = keys[i]
		sent_tick[i] = tick
	packet.encode_u16(1, count)
	packets.append(packet)
	if alone:
		_add_mask(packets)
	# Packed arrays are copied out of the dictionary, so store them back.
	c.priority = priority
	c.gen = sent_gen
	c.key = sent_key
	c.tick = sent_tick
	c.interval = interval
	return packets


## The same in a big crowd (SLICE_FROM and up): the far ones in turns, moves, and more room.
func _crowd_for(c: Dictionary, from: Vector3, yaw: float, tick: int, keep: bool = true) -> Array[PackedByteArray]:
	var priority: PackedFloat32Array = c.priority
	var sent_gen: PackedInt32Array = c.gen
	var sent_pos: PackedVector3Array = c.pos
	var sent_yaw: PackedFloat32Array = c.yaw
	var sent_hp: PackedFloat32Array = c.hp
	var sent_attacks: PackedByteArray = c.attacks
	var sent_tick: PackedInt32Array = c.tick
	var sent_full: PackedInt32Array = c.full
	var interval: PackedByteArray = c.interval
	var e := world.enemies
	var forward := PlayerMotor.aim_dir(yaw, 0.0)
	var queue := PackedInt64Array()
	# As in _all_for, and threads that reach for members of the same object wait for each other.
	var alive_slots := _live
	var pos := e.pos
	var gens := e.gen
	var yaws := e.yaw
	var hp := e.hp
	var attacks := e.attack_count
	var elites := e.elite
	var sizes := e.size_code
	var times := e.time_code
	var appearing := e.appearing
	var live := alive_slots.size()
	# The near ones are gathered first, every snapshot, and the rest in turns.
	var stride := clampi(ceili(live / float(SLICE_FROM)), 2, SLICE_MOST)
	var near := e.near_slots(from, CLOSE)
	var least: float = c.floor
	var turn := posmod(_snapshot, stride)
	var looked := near.size() + int(float(live - turn + stride - 1) / stride)
	for k in looked:
		var far_turn := k >= near.size()
		var i := alive_slots[turn + (k - near.size()) * stride] if far_turn else near[k]
		if far_turn and pos[i].distance_squared_to(from) <= CLOSE * CLOSE:
			continue  # gathered already
		var gain := NEW_PRIORITY
		if sent_gen[i] == gens[i]:
			var d := pos[i] - from
			var dist := d.length()
			# Not a loop over a table: that cost more than the rest of this, for every enemy and client.
			gain = NEAR_GAIN if dist <= CLOSE else (AROUND_GAIN if dist <= AROUND else (OUT_GAIN if dist <= OUT else BEYOND_GAIN))
			if dist > BEHIND_DISTANCE and d.dot(forward) < 0.0:
				gain *= BEHIND_WEIGHT
			if sent_pos[i] == pos[i] and sent_yaw[i] == yaws[i] and sent_hp[i] == hp[i] \
					and sent_attacks[i] == attacks[i] and tick - sent_tick[i] < UNCHANGED_REFRESH_TICKS:
				gain *= UNCHANGED_WEIGHT
			if far_turn:
				gain *= stride
		priority[i] += gain
		if priority[i] >= least:
			queue.append((int(priority[i] * 100.0) << _SLOT_BITS) | i)
	queue.sort()

	var room := int(budget * clampf(live / float(SLICE_FROM), 1.0, CROWD_BUDGET))
	var packets: Array[PackedByteArray] = []
	var alone := _mask.size() > int(budget * MASK_SHARE)
	var packet := _new_packet(-1 if alone else 0)
	var count := 0
	var used := packet.size()
	var cut := 0.0  # the priority there was no room below
	# Moves of one snapshot share their origin, the player.
	var level := world.level
	var origin_x := EnemyCodec.quantize(from.x)
	var origin_z := EnemyCodec.quantize(from.z)
	var moves: Array[PackedByteArray] = []  # one per packet of moves
	var buffer := PackedByteArray()
	var buffered := 0  # moves in it
	var at := 0
	var most := MAX_PACKET - EnemyCodec.HEADER_SIZE - EnemyCodec.MOVES_HEADER
	buffer.resize(most)
	for k in range(queue.size() - 1, -1, -1):
		var i := queue[k] & ((1 << _SLOT_BITS) - 1)
		var short := false
		var dx := 0
		var dz := 0
		var y := NAN  # of one off the level
		if sent_gen[i] == gens[i] and sent_hp[i] == hp[i] and sent_attacks[i] == attacks[i] \
				and tick - sent_full[i] < FULL_TICKS and elites[i] == 0 and appearing[i] <= 0.0 \
				and sizes[i] == EnemyCodec.CODE_ONE and times[i] == EnemyCodec.CODE_ONE:
			var p := pos[i]
			var qx := EnemyCodec.quantize(p.x)
			var qz := EnemyCodec.quantize(p.z)
			dx = qx - origin_x
			dz = qz - origin_z
			short = dx >= -EnemyCodec.MOVE_RANGE and dx < EnemyCodec.MOVE_RANGE \
					and dz >= -EnemyCodec.MOVE_RANGE and dz < EnemyCodec.MOVE_RANGE
			if short and absf(level.height_at(qx / EnemyCodec.SCALE, qz / EnemyCodec.SCALE) - p.y) > EnemyCodec.Y_TOLERANCE:
				y = p.y
		if short:
			var size := EnemyCodec.MOVE_SIZE if is_nan(y) else EnemyCodec.MOVE_SIZE_WITH_Y
			var full := at + size > most
			# The first of a packet of moves costs that packet's header too.
			var cost := size + (EnemyCodec.HEADER_SIZE + EnemyCodec.MOVES_HEADER if full or at == 0 else 0)
			if used + cost > room:
				cut = priority[i]
				break
			if full:
				moves.append(_moves_packet(buffer, at, buffered, origin_x, origin_z))
				at = 0
				buffered = 0
			EnemyCodec.write_move(buffer, at, i, dx, dz, yaws[i], gens[i], y)
			at += size
			buffered += 1
			used += cost
		else:
			var r := _record(i, keep)
			if used + r.size() > room:
				cut = priority[i]
				break
			if packet.size() + r.size() > MAX_PACKET:
				packet.encode_u16(1, count)
				packets.append(packet)
				packet = _new_packet(-1)
				used += packet.size()
				count = 0
			packet.append_array(r)
			used += r.size()
			count += 1
			sent_full[i] = tick
		priority[i] = 0.0
		# The same bounds as the time EnemyView spreads a step over.
		interval[i] = clampi(tick - sent_tick[i], NetConst.SNAPSHOT_EVERY, LagCompensation.MAX_REWIND_TICKS) \
			if sent_gen[i] == gens[i] else NetConst.SNAPSHOT_EVERY
		sent_gen[i] = gens[i]
		sent_pos[i] = pos[i]
		sent_yaw[i] = yaws[i]
		sent_hp[i] = hp[i]
		sent_attacks[i] = attacks[i]
		sent_tick[i] = tick
	packet.encode_u16(1, count)
	packets.append(packet)
	if buffered > 0:
		moves.append(_moves_packet(buffer, at, buffered, origin_x, origin_z))
	packets.append_array(moves)
	if alone:
		_add_mask(packets)
	# Packed arrays are copied out of the dictionary, so store them back.
	c.floor = clampf(cut * 0.8, 1.0, NEW_PRIORITY)
	c.priority = priority
	c.gen = sent_gen
	c.pos = sent_pos
	c.yaw = sent_yaw
	c.hp = sent_hp
	c.attacks = sent_attacks
	c.tick = sent_tick
	c.full = sent_full
	c.interval = interval
	return packets


## The mask in packets of its own, every MASK_EVERY-th snapshot.
func _add_mask(packets: Array[PackedByteArray]) -> void:
	if posmod(_snapshot, MASK_EVERY) != 0:
		return
	for offset in range(0, _mask.size(), EnemyCodec.MASK_CHUNK):
		var part := _new_packet(offset)
		part.encode_u16(1, 0)
		packets.append(part)


## A packet of the `count` moves in the first `size` bytes of `moves`.
func _moves_packet(moves: PackedByteArray, size: int, count: int, origin_x: int, origin_z: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(EnemyCodec.HEADER_SIZE + EnemyCodec.MOVES_HEADER)
	b[0] = EnemyCodec.FLAG_MOVES
	b.encode_u16(EnemyCodec.HEADER_SIZE, count)
	b.encode_s16(EnemyCodec.HEADER_SIZE + 2, origin_x)
	b.encode_s16(EnemyCodec.HEADER_SIZE + 4, origin_z)
	b.append_array(moves.slice(0, size))
	return b


## A packet with room for records, with the part of the mask from `mask_from` on (-1: no mask).
func _new_packet(mask_from: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(EnemyCodec.HEADER_SIZE)
	if mask_from >= 0:
		var part := _mask.slice(mask_from, mask_from + EnemyCodec.MASK_CHUNK)
		b[0] = EnemyCodec.FLAG_MASK
		b.resize(EnemyCodec.HEADER_SIZE + EnemyCodec.MASK_HEADER)
		b.encode_u16(EnemyCodec.HEADER_SIZE, mask_from)
		b.encode_u16(EnemyCodec.HEADER_SIZE + 2, part.size())
		b.encode_u16(EnemyCodec.HEADER_SIZE + 4, _mask.size())
		b.append_array(part)
	return b
