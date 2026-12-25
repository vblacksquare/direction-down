class_name LocalNetwork
## macOS asks the player before a program may send anything to another computer of the local network, a VPN among them,
## and until then drops what it sends. A question to a whole network (x.y.z.255) goes through all the same, and so do
## the answers to it: such a game sees the servers around and cannot join them, which to ENet looks like a server that
## does not answer.

## Privacy & Security, where the player allows it under Local Network. (That list has no address of its own.)
const SETTINGS := "x-apple.systempreferences:com.apple.preference.security?Privacy"
## Nobody answers there (discard).
const PORT := 9
## Everybody here: guarded, unlike the broadcast address of a network.
const EVERYBODY := "255.255.255.255"


## Whether the system keeps this game from the other computers around, or from `to` (an address without its port).
## `local`: this computer's addresses, `send`: ip -> Error, both for tests.
static func refused(to: String = "", local: PackedStringArray = IP.get_local_addresses(), send: Callable = Callable()) -> bool:
	if send.is_null():
		if OS.get_name() != "macOS":
			return false
		var socket := PacketPeerUDP.new()
		if socket.bind(0, "0.0.0.0") != OK:
			return false
		socket.set_broadcast_enabled(true)
		send = func(ip: String) -> Error:
			socket.set_dest_address(ip, PORT)
			return socket.put_packet(PackedByteArray([0]))
	var asked := probes(to, local)
	for ip in asked:
		if send.call(ip) == OK:
			return false
	return not asked.is_empty()


## Whom to send to: if one of them can be sent to, nothing is shut. A computer that is off, or a network without a way
## out, refuses a packet as well, so one of them alone says nothing. Empty: there is no local network to be kept from.
static func probes(to: String, local: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	for ip in local if to == "" else PackedStringArray([to]):
		if ":" in ip or ip.begins_with("127.") or not ServerFinder.is_local(ip):
			continue
		# A neighbour: it need not exist, the first packet to it is taken anyway.
		var neighbour := ip.get_slice(".", 0) + "." + ip.get_slice(".", 1) + "." + ip.get_slice(".", 2) + "."
		for last: String in ["1", "2"]:
			if neighbour + last not in local and neighbour + last not in out:
				out.append(neighbour + last)
	if out.is_empty():
		return out
	if to != "" and to not in out:
		out.append(to)
	out.append(EVERYBODY)
	return out
