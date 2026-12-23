class_name EnemyCodec
## Wire format of enemies, shared by server (EnemyReplicator) and client (EnemyView).
##
## Every packet decodes on its own:
##   u8 flags, u16 record count,
##   [FLAG_MASK: u16 mask bytes, one bit per slot, set = the enemy in this slot is alive]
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


## Returns {"mask": PackedByteArray (empty if the packet has none), "has_mask": bool,
## "records": [[slot, gen, type, position, yaw, health, attacks, elite, size, time, appearing], ...]}.
static func decode(level: Level, b: PackedByteArray) -> Dictionary:
	var out := {"has_mask": false, "mask": PackedByteArray(), "records": []}
	if b.size() < HEADER_SIZE:
		return out
	var n := b.decode_u16(1)
	var o := HEADER_SIZE
	if b[0] & FLAG_MASK and o + 2 <= b.size():
		var len := b.decode_u16(o)
		out.has_mask = true
		out.mask = b.slice(o + 2, o + 2 + len)
		o += 2 + len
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
