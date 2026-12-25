class_name EnemyCodec
## Wire format of enemies, shared by server (EnemyReplicator) and client (EnemyView).
##
## Every packet decodes on its own:
##   u8 flags, u16 record count,
##   [FLAG_MASK: u16 offset, u16 bytes, u16 bytes of the whole mask, then that part of it: one bit per slot, set = the
##   enemy in this slot is alive. A mask too long for one packet comes in parts of MASK_CHUNK bytes]
##   [FLAG_MOVES: u16 move count, s16 origin x, s16 origin z, then the moves: u16 slot (top bit = has y), in a u32
##   12 bits each of x and z from the origin, 5 of yaw and the low 3 of the generation, [s16 y]. Only of an enemy the
##   client has a record of and of which nothing but its place and facing has changed; y as in a record]
##   records: u16 slot (top bit = has y), u8 generation, u8 type (top bit = has extras), s16 x, s16 z, u8 yaw,
##   u8 state, [s16 y], [u8 extras: its elite index in EliteDef.table() + 1 (0: ordinary), plus HAS_SIZE, HAS_TIME and
##   APPEARING (a fresh spawn that is still coming into the world: the client shows that from when it first hears of
##   the enemy, EnemyAppear; how far along it is is never sent)],
##   [u8 size], [u8 time] (code())]
## state: top 2 bits count the enemy's attacks (mod 4), so a client sees a new one even when it misses
## snapshots; low 6 bits are health.
## y is sent only when it differs from the level height under (x, z): jumping or falling enemies,
## or a position that rounds into the neighbouring height cell.

const FLAG_MASK := 1
const FLAG_MOVES := 2
const MASK_CHUNK := 1024
const MASK_HEADER := 6
const MOVES_HEADER := 6
const MOVE_SIZE := 6
const MOVE_SIZE_WITH_Y := 8
## Offsets of a move from its packet's origin, in steps of 1 / SCALE: -MOVE_RANGE .. MOVE_RANGE - 1.
const MOVE_RANGE := 2048
const HAS_Y := 0x8000
## In the type byte: more bytes end the record, so an ordinary enemy costs no more for them.
const HAS_EXTRAS := 0x80
## In the first of those, above the elite index (EliteDef.MAX): a byte of its own size, one of its own time.
const HAS_SIZE := 0x80
const HAS_TIME := 0x40
const APPEARING := 0x20
const ELITE_MASK := 0x1F
## The code of an ordinary size or time, and the codes to a doubling: 1 is exact, the rest within 1.1%.
const CODE_ONE := 128
const CODES_PER_DOUBLING := 32.0
const HEADER_SIZE := 3
const RECORD_SIZE := 10
const RECORD_SIZE_WITH_Y := 12
## Position precision: 1 / 20 m.
const SCALE := 20.0
const Y_TOLERANCE := 0.04
const HEALTH_MAX := 63
const ATTACK_SHIFT := 6


static func quantize(v: float) -> int:
	return clampi(roundi(v * SCALE), -32768, 32767)


## A size or a rate of time as a byte: 1/16 to 15.6 times the ordinary, 0 for none at all.
static func code(v: float) -> int:
	if v <= 0.0:
		return 0
	return clampi(CODE_ONE + roundi(log(v) / log(2.0) * CODES_PER_DOUBLING), 1, 255)


static func decode_code(c: int) -> float:
	return 0.0 if c == 0 else pow(2.0, (c - CODE_ONE) / CODES_PER_DOUBLING)


## `v` as the clients get it, so that both sides hit and draw the same body.
static func fit(v: float) -> float:
	return 1.0 if v == 1.0 else decode_code(code(v))


static func encode_record(level: Level, slot: int, gen: int, type: int, p: Vector3, yaw: float, health: float,
		attacks: int, elite: int = 0, size_code: int = CODE_ONE, time_code: int = CODE_ONE,
		appearing: bool = false) -> PackedByteArray:
	var qx := quantize(p.x)
	var qz := quantize(p.z)
	var has_y := absf(level.height_at(qx / SCALE, qz / SCALE) - p.y) > Y_TOLERANCE
	var b := PackedByteArray()
	b.resize(RECORD_SIZE_WITH_Y if has_y else RECORD_SIZE)
	b.encode_u16(0, slot | (HAS_Y if has_y else 0))
	b[2] = gen
	b[3] = type
	b.encode_s16(4, qx)
	b.encode_s16(6, qz)
	b[8] = int(fposmod(yaw, TAU) / TAU * 256.0) % 256
	b[9] = (attacks & 3) << ATTACK_SHIFT | roundi(clampf(health, 0.0, 1.0) * HEALTH_MAX)
	if has_y:
		b.encode_s16(10, quantize(p.y))
	if elite > 0 or size_code != CODE_ONE or time_code != CODE_ONE or appearing:
		b[3] = type | HAS_EXTRAS
		b.append(elite | (HAS_SIZE if size_code != CODE_ONE else 0) | (HAS_TIME if time_code != CODE_ONE else 0)
			| (APPEARING if appearing else 0))
		if size_code != CODE_ONE:
			b.append(size_code)
		if time_code != CODE_ONE:
			b.append(time_code)
	return b


## encode_record() of the living enemies in the slots from .. to - 1 (`from` a multiple of 8): [records, a hash of each,
## the living slots, the alive mask], the first two empty and 0 for the dead. What is ordinary about an enemy is written
## here without a call: that is quicker, and threads that call the same functions all the time wait for each other.
## by_call: not so, for a mod that changes encode_record().
static func encode_slots(e: EnemyWorld, level: Level, from: int, to: int, by_call: bool = false) -> Array:
	var alive := e.alive
	var gens := e.gen
	var types := e.etype
	var pos := e.pos
	var yaw := e.yaw
	var hp := e.hp
	var max_hp := e.max_hp
	var attacks := e.attack_count
	var elite := e.elite
	var sizes := e.size_code
	var times := e.time_code
	var appearing := e.appearing
	var heights := level.heights
	var side := level._hsize
	var half := level.outer_half
	var records: Array[PackedByteArray] = []
	var keys := PackedInt64Array()
	var live: Array[int] = []
	var mask := PackedByteArray()
	records.resize(to - from)
	keys.resize(to - from)
	mask.resize((to - from + 7) >> 3)
	for i in range(from, to):
		if alive[i] == 0:
			continue
		var at := i - from
		live.append(i)
		mask[at >> 3] |= 1 << (at & 7)
		var p := pos[i]
		var qx := clampi(roundi(p.x * SCALE), -32768, 32767)
		var qz := clampi(roundi(p.z * SCALE), -32768, 32767)
		var cx := floori((qx / SCALE + half) / Level.HCELL)
		var cz := floori((qz / SCALE + half) / Level.HCELL)
		var b: PackedByteArray
		if by_call or elite[i] > 0 or sizes[i] != CODE_ONE or times[i] != CODE_ONE or appearing[i] > 0.0 \
				or cx < 0 or cz < 0 or cx >= side or cz >= side:
			b = encode_record(level, i, gens[i], types[i], p, yaw[i], hp[i] / maxf(max_hp[i], 0.001), attacks[i], elite[i],
				sizes[i], times[i], appearing[i] > 0.0)
		else:
			var has_y := absf(heights[cz * side + cx] - p.y) > Y_TOLERANCE
			b = PackedByteArray()
			b.resize(RECORD_SIZE_WITH_Y if has_y else RECORD_SIZE)
			b.encode_u16(0, i | (HAS_Y if has_y else 0))
			b[2] = gens[i]
			b[3] = types[i]
			b.encode_s16(4, qx)
			b.encode_s16(6, qz)
			b[8] = int(fposmod(yaw[i], TAU) / TAU * 256.0) % 256
			b[9] = (attacks[i] & 3) << ATTACK_SHIFT | roundi(clampf(hp[i] / maxf(max_hp[i], 0.001), 0.0, 1.0) * HEALTH_MAX)
			if has_y:
				b.encode_s16(10, clampi(roundi(p.y * SCALE), -32768, 32767))
		records[at] = b
		keys[at] = hash(b)
	return [records, keys, live, mask]


## Writes a move (MOVE_SIZE bytes, MOVE_SIZE_WITH_Y with `y`) at `o`. dx, dz: from the packet's origin, in steps of
## 1 / SCALE. y: NAN for one on the level.
static func write_move(b: PackedByteArray, o: int, slot: int, dx: int, dz: int, yaw: float, gen: int, y: float) -> void:
	if is_nan(y):
		b.encode_u16(o, slot)
	else:
		b.encode_u16(o, slot | HAS_Y)
		b.encode_s16(o + MOVE_SIZE, quantize(y))
	b.encode_u32(o + 2, (dx + MOVE_RANGE) | (dz + MOVE_RANGE) << 12
		| (int(fposmod(yaw, TAU) / TAU * 32.0) % 32) << 24 | (gen & 7) << 29)


## Returns {"mask": PackedByteArray (empty if the packet has none), "has_mask": bool, "mask_from": its offset in the
## whole mask, "mask_size": the size of that, "moves": [[slot, gen & 7, position, yaw], ...],
## "records": [[slot, gen, type, position, yaw, health, attacks, elite, size, time, appearing], ...]}.
static func decode(level: Level, b: PackedByteArray) -> Dictionary:
	var out := {"has_mask": false, "mask": PackedByteArray(), "mask_from": 0, "mask_size": 0, "moves": [], "records": []}
	if b.size() < HEADER_SIZE:
		return out
	var n := b.decode_u16(1)
	var o := HEADER_SIZE
	if b[0] & FLAG_MASK and o + MASK_HEADER <= b.size():
		var len := b.decode_u16(o + 2)
		out.has_mask = true
		out.mask_from = b.decode_u16(o)
		out.mask_size = b.decode_u16(o + 4)
		out.mask = b.slice(o + MASK_HEADER, o + MASK_HEADER + len)
		o += MASK_HEADER + len
	if b[0] & FLAG_MOVES and o + MOVES_HEADER <= b.size():
		var moves := b.decode_u16(o)
		var ox := b.decode_s16(o + 2)
		var oz := b.decode_s16(o + 4)
		o += MOVES_HEADER
		for k in moves:
			if o + MOVE_SIZE > b.size():
				break
			var head := b.decode_u16(o)
			var v := b.decode_u32(o + 2)
			var x := (ox + (v & 0xFFF) - MOVE_RANGE) / SCALE
			var z := (oz + ((v >> 12) & 0xFFF) - MOVE_RANGE) / SCALE
			var y := 0.0
			var size := MOVE_SIZE
			if head & HAS_Y:
				if o + MOVE_SIZE_WITH_Y > b.size():
					break
				y = b.decode_s16(o + MOVE_SIZE) / SCALE
				size = MOVE_SIZE_WITH_Y
			else:
				y = level.height_at(x, z)
			out.moves.append([head & ~HAS_Y, v >> 29, Vector3(x, y, z), ((v >> 24) & 31) / 32.0 * TAU])
			o += size
	for k in n:
		if o + RECORD_SIZE > b.size():
			break
		var head := b.decode_u16(o)
		var x := b.decode_s16(o + 4) / SCALE
		var z := b.decode_s16(o + 6) / SCALE
		var y := 0.0
		var size := RECORD_SIZE
		if head & HAS_Y:
			if o + RECORD_SIZE_WITH_Y > b.size():
				break
			y = b.decode_s16(o + 10) / SCALE
			size = RECORD_SIZE_WITH_Y
		else:
			y = level.height_at(x, z)
		var elite := 0
		var own_size := 1.0
		var own_time := 1.0
		var appearing := false
		if b[o + 3] & HAS_EXTRAS:
			if o + size >= b.size():
				break
			var extras := b[o + size]
			size += 1
			elite = extras & ELITE_MASK
			appearing = extras & APPEARING != 0
			var more := int(extras & HAS_SIZE != 0) + int(extras & HAS_TIME != 0)
			if o + size + more > b.size():
				break
			if extras & HAS_SIZE:
				own_size = decode_code(b[o + size])
				size += 1
			if extras & HAS_TIME:
				own_time = decode_code(b[o + size])
				size += 1
		out.records.append([head & ~HAS_Y, b[o + 2], b[o + 3] & ~HAS_EXTRAS, Vector3(x, y, z), b[o + 8] / 256.0 * TAU,
			float(b[o + 9] & HEALTH_MAX) / HEALTH_MAX, b[o + 9] >> ATTACK_SHIFT, elite, own_size, own_time,
			appearing])
		o += size
	return out
