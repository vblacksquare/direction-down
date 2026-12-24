class_name EventPack
## The events a server tells its clients, as bytes: the same values of the same types come out (what a mod reads from
## "client.event" does not differ), in about half the room of the arrays. A text said twice in a packet is told once.

## What stands before each value.
const OTHER := 0  # anything not below: u32 length, then var_to_bytes
const NIL := 1
const NO := 2
const YES := 3
const U8 := 4
const S16 := 5
const S32 := 6
const S64 := 7
const F32 := 8  # a float that loses nothing as 4 bytes
const F64 := 9
const VEC3 := 10
const TEXT := 11  # u8 length, utf8
const SAID := 12  # u8: which TEXT of this packet again
const LIST := 13  # u8 count, then the values
const WORD := 14  # u8: which of WORDS

## The texts fights are full of, told as one byte. Server and client are the same build (Net.PROTOCOL).
const WORDS: Array[String] = ["dmg", "kill", "vfx", "efx", "ehp", "pend", "proj", "arcs", "ability", "bosssfx", "fx",
	"gain", "grasp", "seized", "msg", "shot", "bolt", "beam", "physical", "magic", "pure", "fire", "dot", "explosion"]

## Texts a packet remembers, and the longest text and list told as such.
const MAX_SHORT := 255


static func pack(events: Array) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	var said := {}
	out.put_u16(events.size())
	for e: Variant in events:
		_put(out, e, said)
	return out.data_array


static func unpack(bytes: PackedByteArray) -> Array:
	var from := StreamPeerBuffer.new()
	from.data_array = bytes
	var said: Array[String] = []
	var out: Array = []
	for i in from.get_u16():
		out.append(_take(from, said))
	return out


# gdlint: disable=max-returns
static func _put(out: StreamPeerBuffer, v: Variant, said: Dictionary) -> void:
	match typeof(v):
		TYPE_NIL:
			out.put_u8(NIL)
			return
		TYPE_BOOL:
			out.put_u8(YES if v else NO)
			return
		TYPE_INT:
			if v >= 0 and v <= 0xFF:
				out.put_u8(U8)
				out.put_u8(v)
			elif v >= -0x8000 and v < 0x8000:
				out.put_u8(S16)
				out.put_16(v)
			elif v >= -0x80000000 and v < 0x80000000:
				out.put_u8(S32)
				out.put_32(v)
			else:
				out.put_u8(S64)
				out.put_64(v)
			return
		TYPE_FLOAT:
			if PackedFloat32Array([v])[0] == v:
				out.put_u8(F32)
				out.put_float(v)
			else:
				out.put_u8(F64)
				out.put_double(v)
			return
		TYPE_VECTOR3:
			out.put_u8(VEC3)
			out.put_float(v.x)
			out.put_float(v.y)
			out.put_float(v.z)
			return
		TYPE_STRING:
			var word := WORDS.find(v)
			if word >= 0:
				out.put_u8(WORD)
				out.put_u8(word)
				return
			var index: int = said.get(v, -1)
			if index >= 0:
				out.put_u8(SAID)
				out.put_u8(index)
				return
			var text: PackedByteArray = (v as String).to_utf8_buffer()
			if text.size() <= MAX_SHORT:
				if said.size() <= MAX_SHORT:
					said[v] = said.size()
				out.put_u8(TEXT)
				out.put_u8(text.size())
				out.put_data(text)
				return
		TYPE_ARRAY:
			var list: Array = v
			if list.size() <= MAX_SHORT and not list.is_typed():
				out.put_u8(LIST)
				out.put_u8(list.size())
				for item: Variant in list:
					_put(out, item, said)
				return
	var raw := var_to_bytes(v)
	out.put_u8(OTHER)
	out.put_u32(raw.size())
	out.put_data(raw)


static func _take(from: StreamPeerBuffer, said: Array[String]) -> Variant:
	match from.get_u8():
		NIL:
			return null
		NO:
			return false
		YES:
			return true
		U8:
			return from.get_u8()
		S16:
			return from.get_16()
		S32:
			return from.get_32()
		S64:
			return from.get_64()
		F32:
			return from.get_float()
		F64:
			return from.get_double()
		VEC3:
			var x := from.get_float()
			var y := from.get_float()
			return Vector3(x, y, from.get_float())
		TEXT:
			var text := from.get_utf8_string(from.get_u8())
			if said.size() <= MAX_SHORT:
				said.append(text)
			return text
		WORD:
			return WORDS[from.get_u8()]
		SAID:
			var index := from.get_u8()
			return said[index] if index < said.size() else ""
		LIST:
			var list: Array = []
			for i in from.get_u8():
				list.append(_take(from, said))
			return list
		_:
			var size := from.get_u32()
			return bytes_to_var(from.get_data(size)[1]) if size <= from.get_available_bytes() else null
