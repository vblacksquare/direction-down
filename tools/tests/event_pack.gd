extends Node
## Events as bytes (EventPack): what comes out is what went in, value by value and type by type, as a mod would read it
## from "client.event", in less room. Exits with code 1 if a check fails.
##
## Usage: tools/tests/run_all.sh event_pack

var _failed := 0


func _ready() -> void:
	var typed: Array[int] = [1, 2, 3]
	var many: Array = []
	for i in 300:
		many.append("text %d" % i)
	var events: Array = [
		["dmg", Vector3(12.5, 1.25, -300.125), 37.5, 0, 1234567890, 599, "physical", 0],
		["dmg", Vector3(12.6, 1.3, -301.7), 0.1, 2, 2, -1, "dot", 7, "impact"],
		["kill", Vector3.ZERO, "bone_spider", 3, 40, 255],
		["vfx", "explosion", Vector3(1.0, 2.0, 3.0), {"radius": 4.5, "color": Color.RED}],
		["ints", 0, 255, 256, -1, -32768, 32767, 32768, -2147483648, 2147483647, 2147483648, -9223372036854775807,
			9223372036854775807],
		["floats", 0.0, -0.0, 0.1, 1.0e300, INF, -INF, NAN],
		["other", null, true, false, &"a name", "", "пуля", "x".repeat(400), typed, PackedByteArray([1, 2, 3]),
			Vector2(1, 2), [["nested", ["deeper", 1]], []], {}],
		["long list", many, "text 7", "text 299"],
		["msg"],
	]
	var back := EventPack.unpack(EventPack.pack(events))
	_check("as many come out as went in", back.size(), events.size())
	for i in mini(back.size(), events.size()):
		_check("%s: every value and type as it was" % events[i][0], var_to_bytes(back[i]), var_to_bytes(events[i]))
	_check("none at all", EventPack.unpack(EventPack.pack([])), [])
	var fight: Array = []
	for i in 16:
		fight.append(["dmg", Vector3(i, 1.0, -i), 12.0 + i, 0, 2, 100 + i, "physical", 0])
	_check("a packet of hits takes less than half the room of the arrays",
		EventPack.pack(fight).size() * 2 < var_to_bytes(fight).size(), true)
	print("[test] event_pack: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
