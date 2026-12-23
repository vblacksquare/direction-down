class_name EnemyReplicator
extends RefCounted
## Decides which enemies go into each client's next snapshot.
##
## Every enemy gains priority each snapshot, faster the closer it is to that client's player,
## and is sent once it reaches 1.0: near enemies every snapshot, far ones a few times a second.
## A byte budget per snapshot caps the traffic; in a big crowd the highest priority goes first,
## so the update rate drops instead of the bandwidth growing. New enemies always go first.
##
## In a crowd of more than SLICE_FROM, those further than NEAR from a player are looked at in turns rather than every
## snapshot, with as much priority at a time as they would have gathered, so that a snapshot costs about the same
## however many there are. A record is encoded only once it is to be sent. A mask too big to share a packet with the
## records goes in one of its own, less often.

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
## SLICE_MOST-th snapshot.
const SLICE_FROM := 1500
const SLICE_MOST := 8
## A mask over this share of the budget goes in a packet of its own, every MASK_EVERY-th snapshot.
const MASK_SHARE := 0.33
const MASK_EVERY := 3

var budget := DEFAULT_BUDGET
var world: World
## Records of the current snapshot, encoded when first sent and shared by all clients, and per slot the snapshot each
## was encoded for.
var _records: Array[PackedByteArray] = []
var _encoded := PackedInt32Array()
var _snapshot := 0
var _live: Array[int] = []
var _mask := PackedByteArray()
## peer id -> {priority, gen, pos, yaw, hp, attacks, tick, interval}, indexed by enemy slot, and "floor": in a big
## crowd, the priority below which the last snapshot had no room.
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
	_records.resize(e.size)
	_encoded.resize(e.size)
	_live.clear()
	_mask = PackedByteArray()
	_mask.resize((e.size + 7) >> 3)
	for i in e.size:
		if e.alive[i] == 0:
			continue
		_live.append(i)
		_mask[i >> 3] |= 1 << (i & 7)


func _record(i: int) -> PackedByteArray:
	if _encoded[i] != _snapshot:
		var e := world.enemies
		_records[i] = EnemyCodec.encode_record(world.level, i, e.gen[i], e.etype[i], e.pos[i], e.yaw[i],
			e.hp[i] / maxf(e.max_hp[i], 0.001), e.attack_count[i], e.elite[i], e.size_code[i], e.time_code[i],
			e.appearing[i] > 0.0)
		_encoded[i] = _snapshot
	return _records[i]


## Packets for one client. The first carries the alive mask, unless it is so big that it has one of its own.
func packets_for(peer: int, viewer: Player, tick: int) -> Array[PackedByteArray]:
	var c: Dictionary = _clients.get_or_add(peer, {
		"priority": PackedFloat32Array(), "gen": PackedInt32Array(), "pos": PackedVector3Array(),
		"yaw": PackedFloat32Array(), "hp": PackedFloat32Array(), "attacks": PackedByteArray(), "tick": PackedInt32Array(),
		"interval": PackedByteArray(), "floor": 1.0})
	var priority: PackedFloat32Array = c.priority
	var sent_gen: PackedInt32Array = c.gen
	var sent_pos: PackedVector3Array = c.pos
	var sent_yaw: PackedFloat32Array = c.yaw
	var sent_hp: PackedFloat32Array = c.hp
	var sent_attacks: PackedByteArray = c.attacks
	var sent_tick: PackedInt32Array = c.tick
	var interval: PackedByteArray = c.interval
	var e := world.enemies
	var old := priority.size()
	if old < e.size:
		priority.resize(e.size)
		sent_gen.resize(e.size)
		sent_pos.resize(e.size)
		sent_yaw.resize(e.size)
		sent_hp.resize(e.size)
		sent_attacks.resize(e.size)
		sent_tick.resize(e.size)
		interval.resize(e.size)
		for i in range(old, e.size):
			sent_gen[i] = -1
			interval[i] = NetConst.SNAPSHOT_EVERY

	var from := viewer.position
	var forward := PlayerMotor.aim_dir(viewer.yaw, 0.0)
	var queue := PackedInt64Array()
	var live := _live.size()
	# In a big crowd the near ones are gathered first, every snapshot, and the rest in turns.
	var stride := clampi(ceili(live / float(SLICE_FROM)), 1, SLICE_MOST)
	var near := e.near_slots(from, NEAR) if stride > 1 else PackedInt32Array()
	var least: float = c.floor if stride > 1 else 1.0
	var turn := _snapshot % stride
	var looked := near.size() + (live - turn + stride - 1) / stride
	for k in looked:
		var far_turn := k >= near.size()
		var i := _live[turn + (k - near.size()) * stride] if far_turn else near[k]
		if far_turn and stride > 1 and e.pos[i].distance_squared_to(from) <= NEAR * NEAR:
			continue  # gathered already
		var gain := NEW_PRIORITY
		if sent_gen[i] == e.gen[i]:
			var d := e.pos[i] - from
			var dist := d.length()
			# Not a loop over a table: that cost more than the rest of this, for every enemy and client.
			gain = NEAR_GAIN if dist <= NEAR else (MID_GAIN if dist <= MID else (FAR_GAIN if dist <= FAR else FAREST_GAIN))
			if dist > BEHIND_DISTANCE and d.dot(forward) < 0.0:
				gain *= BEHIND_WEIGHT
			if sent_pos[i] == e.pos[i] and sent_yaw[i] == e.yaw[i] and sent_hp[i] == e.hp[i] \
					and sent_attacks[i] == e.attack_count[i] and tick - sent_tick[i] < UNCHANGED_REFRESH_TICKS:
				gain *= UNCHANGED_WEIGHT
			if far_turn:
				gain *= stride
		priority[i] += gain
		if priority[i] >= least:
			queue.append((int(priority[i] * 100.0) << _SLOT_BITS) | i)
	queue.sort()

	var packets: Array[PackedByteArray] = []
	var alone := _mask.size() > int(budget * MASK_SHARE)
	var packet := _new_packet(not alone)
	var count := 0
	var used := packet.size()
	var cut := 0.0  # the priority there was no room below
	for k in range(queue.size() - 1, -1, -1):
		var i := queue[k] & ((1 << _SLOT_BITS) - 1)
		var r := _record(i)
		if used + r.size() > budget:
			cut = priority[i]
			break
		if packet.size() + r.size() > MAX_PACKET:
			packet.encode_u16(1, count)
			packets.append(packet)
			packet = _new_packet(false)
			used += packet.size()
			count = 0
		packet.append_array(r)
		used += r.size()
		count += 1
		priority[i] = 0.0
		# The same bounds as the time EnemyView spreads a step over.
		interval[i] = clampi(tick - sent_tick[i], NetConst.SNAPSHOT_EVERY, LagCompensation.MAX_REWIND_TICKS) \
			if sent_gen[i] == e.gen[i] else NetConst.SNAPSHOT_EVERY
		sent_gen[i] = e.gen[i]
		sent_pos[i] = e.pos[i]
		sent_yaw[i] = e.yaw[i]
		sent_hp[i] = e.hp[i]
		sent_attacks[i] = e.attack_count[i]
		sent_tick[i] = tick
	packet.encode_u16(1, count)
	packets.append(packet)
	if alone and _snapshot % MASK_EVERY == 0:
		var mask := _new_packet(true)
		mask.encode_u16(1, 0)
		packets.append(mask)
	# Packed arrays are copied out of the dictionary, so store them back.
	c.floor = clampf(cut * 0.8, 1.0, NEW_PRIORITY)
	c.priority = priority
	c.gen = sent_gen
	c.pos = sent_pos
	c.yaw = sent_yaw
	c.hp = sent_hp
	c.attacks = sent_attacks
	c.tick = sent_tick
	c.interval = interval
	return packets


func _new_packet(with_mask: bool) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(EnemyCodec.HEADER_SIZE)
	if with_mask:
		b[0] = EnemyCodec.FLAG_MASK
		b.resize(EnemyCodec.HEADER_SIZE + 2)
		b.encode_u16(EnemyCodec.HEADER_SIZE, _mask.size())
		b.append_array(_mask)
	return b
