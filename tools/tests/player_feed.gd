extends Node
## What a client is told of the players (PlayerFeed): its own record whole, the others' slimmed, and a client that takes
## the slim ones ends up with what it would have from the whole ones. Exits with code 1 if a check fails.
##
## Usage: tools/tests/run_all.sh player_feed

var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	var world := World.new()
	add_child(world)
	world.setup_server(1)
	world.set_physics_process(false)
	var own := world._join_player(1, "A", "")
	var other := world._join_player(2, "B", "")
	for p: Player in [own, other]:
		p.set_physics_process(false)
		p.set_process(false)
	other.motor["crouching"] = true
	var all := [own.snapshot(), other.snapshot()]

	var full_tick := PlayerFeed.FULL_EVERY * NetConst.SNAPSHOT_EVERY
	var whole := PlayerFeed.for_peer([1, 2], all, PlayerFeed.of_others(all, full_tick), 1)
	var slim := PlayerFeed.for_peer([1, 2], all,
		PlayerFeed.of_others(all, full_tick + NetConst.SNAPSHOT_EVERY), 1)
	_check("its own record is whole, every time", [whole[0], slim[0]], [all[0], all[0]])
	_check("another's motor and abilities come now and then", [whole[1][5] != null, whole[1][6] != null, slim[1][5],
		slim[1][6]], [true, true, null, null])
	_check("the list itself is left as it was", all[1][2] != null, true)
	var bytes := [var_to_bytes(all[1]).size(), var_to_bytes(slim[1]).size()]
	_check("a slim record is under half (%d of %d B)" % [bytes[1], bytes[0]], bytes[1] * 2 < bytes[0], true)

	# What a client does with them: the slim record leaves what it was last told.
	other.motor["crouching"] = false
	other.ability_state.clear()
	other.on_snapshot(whole[1], 0.0)
	var told := [other.motor["crouching"], other.ability_state.size()]
	other.on_snapshot(slim[1], 0.1)
	_check("the whole record sets motor and abilities", told, [true, all[1][6].size()])
	_check("... and the slim one keeps them", [other.motor["crouching"], other.ability_state.size()], told)
	_check("... while the body moves on", other.snaps.size(), 2)
	# The wire form: what goes in comes out, type and all.
	other.motor["crouching"] = true
	own.ability_state["dash"] = [1, 0.1234567890123, 2.5]
	var odd := [1, -3, 127, 128, 70000, 1 << 40, 0.0, 0.5, 1.0 / 3.0, -1.25, true, false, null, Vector3.ZERO,
		Vector3(1.5, -2.0, 3.25), [], [0, [1.0, "text", {"a": 1}]], &"name", [0.0, 2.0] as Array[float]]
	for record: Array in [own.snapshot(), PlayerFeed.of_others(all, full_tick + NetConst.SNAPSHOT_EVERY)[1], odd]:
		var back: Array = PlayerFeed.unpack(PlayerFeed.join([PlayerFeed.pack(record)]))[0]
		_check("a packed record comes out as it went in", var_to_str(back), var_to_str(record))
	var shorter: Array = PlayerFeed.of_others(all, full_tick + NetConst.SNAPSHOT_EVERY)[0]
	var both := PlayerFeed.pack_both(all[0], shorter)
	_check("packed together, both are as packed alone", [both[0], both[1]],
		[PlayerFeed.pack(all[0]), PlayerFeed.pack(shorter)])
	_check("a list of records keeps its order",
		PlayerFeed.unpack(PlayerFeed.join([PlayerFeed.pack([1]), PlayerFeed.pack([2])])), [[1], [2]])
	_check("nothing is nothing", PlayerFeed.unpack(PackedByteArray()), [])
	var packed := PlayerFeed.pack(own.snapshot()).size()
	_check("a packed record is under half (%d of %d B)" % [packed, var_to_bytes(own.snapshot()).size()],
		packed * 2 < var_to_bytes(own.snapshot()).size(), true)
	print("[test] player_feed: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("[test] player_feed FAILED: %s: got %s, want %s" % [what, str(got).left(300), str(want).left(300)])
