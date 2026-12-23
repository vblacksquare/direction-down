class_name EnemyReplicator
extends RefCounted
## Decides which enemies go into each client's next snapshot.
##
## Every enemy gains priority each snapshot, faster the closer it is to that client's player,
## and is sent once it reaches 1.0: near enemies every snapshot, far ones a few times a second.
## A byte budget per snapshot caps the traffic; in a big crowd the highest priority goes first,
## so the update rate drops instead of the bandwidth growing. New enemies always go first.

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

var budget := DEFAULT_BUDGET
var world: World
## Records of the current snapshot, encoded once and shared by all clients.
var _records: Array[PackedByteArray] = []
var _keys: Array[int] = []
var _live: Array[int] = []
var _mask := PackedByteArray()
## peer id -> {priority, gen, key, tick, interval}, indexed by enemy slot.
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


## Encodes the living enemies. Call once per snapshot, before packets_for().
func prepare() -> void:
	var e := world.enemies
	_records.resize(e.size)
	_keys.resize(e.size)
	_live.clear()
	_mask = PackedByteArray()
	_mask.resize((e.size + 7) >> 3)
	for i in e.size:
		if e.alive[i] == 0:
			continue
		var r := EnemyCodec.encode_record(world.level, i, e.gen[i], e.etype[i], e.pos[i], e.yaw[i],
			e.hp[i] / maxf(e.max_hp[i], 0.001), e.attack_count[i], e.elite[i], e.size_code[i], e.time_code[i],
			e.appearing[i] > 0.0)
		_records[i] = r
		_keys[i] = hash(r)
		_live.append(i)
		_mask[i >> 3] |= 1 << (i & 7)


## Packets for one client. The first carries the alive mask.
func packets_for(peer: int, viewer: Player, tick: int) -> Array[PackedByteArray]:
	var c: Dictionary = _clients.get_or_add(peer, {
		"priority": PackedFloat32Array(), "gen": PackedInt32Array(), "key": PackedInt64Array(), "tick": PackedInt32Array(),
		"interval": PackedByteArray()})
	var priority: PackedFloat32Array = c.priority
	var sent_gen: PackedInt32Array = c.gen
	var sent_key: PackedInt64Array = c.key
	var sent_tick: PackedInt32Array = c.tick
	var interval: PackedByteArray = c.interval
	var e := world.enemies
	var old := priority.size()
	if old < e.size:
		priority.resize(e.size)
		sent_gen.resize(e.size)
		sent_key.resize(e.size)
		sent_tick.resize(e.size)
		interval.resize(e.size)
		for i in range(old, e.size):
			sent_gen[i] = -1
			interval[i] = NetConst.SNAPSHOT_EVERY

	var from := viewer.position
	var forward := PlayerMotor.aim_dir(viewer.yaw, 0.0)
	var queue := PackedInt64Array()
	for i in _live:
		var gain := NEW_PRIORITY
		if sent_gen[i] == e.gen[i]:
			var d := e.pos[i] - from
			var dist := d.length()
			# Not a loop over a table: that cost more than the rest of this, for every enemy and client.
			gain = NEAR_GAIN if dist <= NEAR else (MID_GAIN if dist <= MID else (FAR_GAIN if dist <= FAR else FAREST_GAIN))
			if dist > BEHIND_DISTANCE and d.dot(forward) < 0.0:
				gain *= BEHIND_WEIGHT
			if sent_key[i] == _keys[i] and tick - sent_tick[i] < UNCHANGED_REFRESH_TICKS:
				gain *= UNCHANGED_WEIGHT
		priority[i] += gain
		if priority[i] >= 1.0:
			queue.append((int(priority[i] * 100.0) << _SLOT_BITS) | i)
	queue.sort()

	var packets: Array[PackedByteArray] = []
	var packet := _new_packet(true)
	var count := 0
	var used := packet.size()
	for k in range(queue.size() - 1, -1, -1):
		var i := queue[k] & ((1 << _SLOT_BITS) - 1)
		var r := _records[i]
		if used + r.size() > budget:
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
		sent_key[i] = _keys[i]
		sent_tick[i] = tick
	packet.encode_u16(1, count)
	packets.append(packet)
	# Packed arrays are copied out of the dictionary, so store them back.
	c.priority = priority
	c.gen = sent_gen
	c.key = sent_key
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
