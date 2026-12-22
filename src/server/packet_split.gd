class_name PacketSplit
## Cuts a list sent unreliably into pieces that each fit one packet: a fragmented packet is lost whole.

## Encoded bytes of list items per packet; leaves room under ENet's MTU (1392) for the RPC round them.
const MAX_BYTES := 1200


## `items` in order, in pieces of at most `max_count` items and MAX_BYTES bytes (measured with var_to_bytes,
## which is no smaller than what an RPC sends). An item larger than that goes alone.
static func by_size(items: Array, max_count: int) -> Array[Array]:
	var out: Array[Array] = []
	var from := 0
	var bytes := 0
	for i in items.size():
		var size := var_to_bytes(items[i]).size()
		if i > from and (i - from >= max_count or bytes + size > MAX_BYTES):
			out.append(items.slice(from, i))
			from = i
			bytes = 0
		bytes += size
	if from < items.size():
		out.append(items.slice(from))
	return out
