class_name PlayerFeed
## What each client is told of the players (Player.snapshot). Its own it gets whole, every time: prediction needs all of
## it. Of the others it gets where they are every time, and their motor and abilities, which only their drawing and a
## spectator's screen read, every FULL_EVERY'th snapshot. With eight players this is half of what everybody would cost.
##
## On the wire a list is bytes (join, unpack): a record is some eighty values, most of them zero or false, and sent as
## Arrays each cost eight to sixteen bytes. Packed, the same values take under two thirds of that after the transport's
## compression, and every one comes out as it went in.

const FULL_EVERY := 3
## Places in Player.snapshot() of what another's screen never reads: velocity, the input acknowledged, teleports ...
const OWN_ONLY: Array[int] = [2, 7, 15]
## ... and of what may wait: the motor's state and the abilities.
const NOW_AND_THEN: Array[int] = [5, 6]


## `snapshots` as the others are told them at this tick.
static func of_others(snapshots: Array, tick: int) -> Array:
	@warning_ignore("integer_division")
	var full := (tick / NetConst.SNAPSHOT_EVERY) % FULL_EVERY == 0
	return snapshots.map(func(s: Array) -> Array:
		var out := s.duplicate()
		for at in OWN_ONLY:
			out[at] = null
		if not full:
			for at in NOW_AND_THEN:
				out[at] = null
		return out)


## The list for `peer`: `others` with its own record whole in its place. `ids` says whose each place is; `whole` and
## `others` are records, or their bytes.
static func for_peer(ids: Array, whole: Array, others: Array, peer: int) -> Array:
	var out := others.duplicate()
	for k in ids.size():
		if ids[k] == peer:
			out[k] = whole[k]
	return out


# What a value is packed as: the first byte. From SMALL_INT up it is the int itself, 0 to 127.
const _NIL := 0
const _FALSE := 1
const _TRUE := 2
const _INT := 3
const _ZERO := 4
const _FLOAT := 5
const _NO_VECTOR := 6
const _VECTOR := 7
const _ARRAY := 8
const _OTHER := 9
const _DOUBLE := 10
const _SMALL_INT := 128


## One record as bytes.
static func pack(record: Array) -> PackedByteArray:
	var out := PackedByteArray()
	_put(record, out)
	return out


## A record whole and as the others are told it (`slim`, of_others: the same with some values nothing), as bytes:
## [whole, slim]. Each value is packed once, which is what a snapshot of eight costs the server.
static func pack_both(record: Array, slim: Array) -> Array[PackedByteArray]:
	var whole := PackedByteArray([_ARRAY, record.size()])
	var short := whole.duplicate()
	var part := PackedByteArray()
	for at in record.size():
		part.clear()
		_put(record[at], part)
		whole.append_array(part)
		if typeof(slim[at]) == TYPE_NIL:
			short.append(_NIL)
		else:
			short.append_array(part)
	return [whole, short]


## Packed records as one list.
static func join(records: Array) -> PackedByteArray:
	var out := PackedByteArray([records.size()])
	for record: PackedByteArray in records:
		out.append_array(record)
	return out


## The records of a list that join() made; empty, or short of the last ones, if the bytes are not that.
static func unpack(b: PackedByteArray) -> Array:
	var out: Array = []
	if b.is_empty():
		return out
	var at: Array[int] = [1]
	for i in b[0]:
		if at[0] >= b.size():
			break
		var record: Variant = _take(b, at)
		if record is Array:
			out.append(record)
	return out


static func _put(v: Variant, out: PackedByteArray) -> void:
	# Typed values and an if chain, not a match: this runs on several threads, where an untyped operator can crash the
	# game (godotengine/godot#124010).
	var type := typeof(v)
	if type == TYPE_NIL:
		out.append(_NIL)
	elif type == TYPE_BOOL:
		out.append(_TRUE if v else _FALSE)
	elif type == TYPE_INT:
		var whole: int = v
		if whole >= 0 and whole < 128:
			out.append(_SMALL_INT + whole)
		elif whole >= -0x80000000 and whole < 0x80000000:
			var n := out.size()
			out.resize(n + 5)
			out[n] = _INT
			out.encode_s32(n + 1, whole)
		else:
			_put_other(v, out)
	elif type == TYPE_FLOAT:
		var number: float = v
		if number == 0.0:
			out.append(_ZERO)
			return
		var n := out.size()
		out.resize(n + 5)
		out[n] = _FLOAT
		out.encode_float(n + 1, number)
		if out.decode_float(n + 1) != number:  # not a number a float32 holds: whole
			out.resize(n + 9)
			out[n] = _DOUBLE
			out.encode_double(n + 1, number)
	elif type == TYPE_VECTOR3:
		var vector: Vector3 = v
		if vector == Vector3.ZERO:
			out.append(_NO_VECTOR)
			return
		var n := out.size()
		out.resize(n + 13)
		out[n] = _VECTOR
		out.encode_float(n + 1, vector.x)
		out.encode_float(n + 5, vector.y)
		out.encode_float(n + 9, vector.z)
	elif type == TYPE_ARRAY:
		var list: Array = v
		if list.is_typed() or list.size() > 255:
			_put_other(v, out)
			return
		out.append(_ARRAY)
		out.append(list.size())
		# What most of a record is (flags, idle timers, small counts) is written here, without a call each.
		for x: Variant in list:
			var kind := typeof(x)
			if kind == TYPE_BOOL:
				out.append(_TRUE if x else _FALSE)
			elif kind == TYPE_FLOAT and float(x) == 0.0:
				out.append(_ZERO)
			elif kind == TYPE_INT and int(x) >= 0 and int(x) < 128:
				out.append(_SMALL_INT + int(x))
			else:
				_put(x, out)
	else:
		_put_other(v, out)


## Anything else (a mod's text or dictionary in the motor's state), as Godot writes it.
static func _put_other(v: Variant, out: PackedByteArray) -> void:
	var raw := var_to_bytes(v)
	var n := out.size()
	out.resize(n + 5)
	out[n] = _OTHER
	out.encode_u32(n + 1, raw.size())
	out.append_array(raw)


## The value at at[0], which is moved past it.
# gdlint: disable=max-returns
static func _take(b: PackedByteArray, at: Array[int]) -> Variant:
	var o := at[0]
	if o >= b.size():
		return null
	var tag := b[o]
	at[0] = o + 1
	if tag >= _SMALL_INT:
		return tag - _SMALL_INT
	match tag:
		_FALSE:
			return false
		_TRUE:
			return true
		_INT:
			at[0] = o + 5
			return b.decode_s32(o + 1)
		_ZERO:
			return 0.0
		_FLOAT:
			at[0] = o + 5
			return b.decode_float(o + 1)
		_DOUBLE:
			at[0] = o + 9
			return b.decode_double(o + 1)
		_NO_VECTOR:
			return Vector3.ZERO
		_VECTOR:
			at[0] = o + 13
			return Vector3(b.decode_float(o + 1), b.decode_float(o + 5), b.decode_float(o + 9))
		_ARRAY:
			return _take_list(b, at)
		_OTHER:
			var size := b.decode_u32(o + 1)
			at[0] = o + 5 + size
			return bytes_to_var(b.slice(o + 5, o + 5 + size))
	return null


## The array whose length is at at[0]; what _put writes without a call is read without one.
static func _take_list(b: PackedByteArray, at: Array[int]) -> Array:
	var list: Array = []
	var o := at[0]
	if o >= b.size():
		return list
	list.resize(b[o])
	o += 1
	for i in list.size():
		var tag := b[o] if o < b.size() else _NIL
		if tag >= _SMALL_INT:
			list[i] = tag - _SMALL_INT
		elif tag == _ZERO:
			list[i] = 0.0
		elif tag == _FALSE or tag == _TRUE:
			list[i] = tag == _TRUE
		else:
			at[0] = o
			list[i] = _take(b, at)
			o = at[0]
			continue
		o += 1
	at[0] = o
	return list
