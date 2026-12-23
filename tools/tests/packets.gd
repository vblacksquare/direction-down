extends Node
## What the server sends unreliably fits one packet each (PacketSplit, EnemyWorld.effect_events,
## EnemyReplicator), also with far more enemies under effects and far more events than a match makes, and a
## client puts the pieces back together. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/packets.gd

## ENet's MTU less room for what an RPC adds round its arguments.
const FITS := 1392 - 100
const ENEMIES := 700

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_effect_events()
	_check_effect_changes()
	_check_split()
	_check_enemy_packets()
	print("[test] packets: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_effect_events() -> void:
	var enemies := _world.enemies
	for i in ENEMIES:
		var slot := enemies.spawn("spider", Vector3(i % 40, 0.0, i / 40), {}, 1.0)
		enemies.add_effect(slot, 0, 10.0, 1, 1.0, 0)
	var events := enemies.effect_events()
	_check("the tints are cut into several events", events.size() > 1, true)
	var joined := PackedByteArray()
	var next := 0
	var gapless := true
	for e: Array in events:
		gapless = gapless and e[2] == next
		next = e[3]
		joined.append_array(e[1])
	_check("... their slot ranges follow on", gapless, true)
	_check("... up to the last slot", next, EnemyWorld.MAX_SLOT)
	_check("... and together hold every tint", joined, enemies.encode_effects())

	var view := EnemyView.new()
	view.setup(false, _world.level)
	for e: Array in events:
		view.set_effects(e[1], e[2], e[3])
	_check("a client takes them all", view._effects.size(), ENEMIES)
	enemies.kill(0)
	enemies.kill(ENEMIES - 1)
	var after := enemies.effect_events()
	view.set_effects(after[0][1], after[0][2], after[0][3])
	_check("one piece replaces its own slots only", view._effects.size(), ENEMIES - 1)
	view.free()

	for i in enemies.size:
		enemies.kill(i)
	var none := enemies.effect_events()
	_check("no tints: one empty event for all slots", [none.size(), none[0][1].size(), none[0][2], none[0][3]],
		[1, 0, 0, EnemyWorld.MAX_SLOT])


## What the server really sends: only what changed, with everybody told again now and then.
func _check_effect_changes() -> void:
	var enemies := _world.enemies
	var slots: Array[int] = []
	for i in ENEMIES:
		slots.append(enemies.spawn("spider", Vector3(i % 40, 0.0, i / 40), {}, 1.0))
		if i % 2 == 0:
			enemies.add_effect(slots[i], 0, 60.0, 1, 1.0, 0)
	var view := EnemyView.new()
	view.setup(false, _world.level)
	var bytes := func(events: Array) -> int:
		var n := 0
		for e: Array in events:
			view.set_effects(e[1], e[2], e[3])
			n += (e[1] as PackedByteArray).size()
		return n
	var all: int = bytes.call(enemies.effect_changes())
	_check("the first call tells of everybody with an effect", view._effects.size(), ENEMIES / 2)
	var quiet: int = bytes.call(enemies.effect_changes())
	_check("then only the turn's share is repeated (%d of %d B)" % [quiet, all], quiet < all / 8, true)
	_check("... and nothing is lost by it", view._effects.size(), ENEMIES / 2)
	enemies.add_effect(slots[1], 0, 60.0, 1, 1.0, 0)
	bytes.call(enemies.effect_changes())
	_check("a new effect is told at once", view._effects.has(slots[1]), true)
	enemies._clear_effects(slots[1])
	bytes.call(enemies.effect_changes())
	_check("... and its end", view._effects.has(slots[1]), false)
	var late := EnemyView.new()
	late.setup(false, _world.level)
	for n in EnemyWorld.EFFECT_ROUND:
		for e: Array in enemies.effect_changes():
			late.set_effects(e[1], e[2], e[3])
	_check("whoever joins has it all after a round", late._effects.size(), view._effects.size())
	view.free()
	late.free()
	for i in enemies.size:
		enemies.kill(i)


func _check_split() -> void:
	var events: Array = []
	for i in 60:
		events.append(["dmg", Vector3(i, 1.0, 2.0), 12.0, 1, 1234567, i, "hit", 0])
		if i % 20 == 0:
			var tints := PackedByteArray()
			tints.resize(EnemyWorld.EFFECT_EVENT_BYTES)
			events.append(["efx", tints, 0, EnemyWorld.MAX_SLOT])
	_check_parts("events", events, World.EVENTS_PER_PACKET)
	var players: Array = []
	for i in World.PLAYERS_PER_PACKET * 2:
		var abilities: Array = []
		for k in 12:
			abilities.append([k, 1, 0.5, 2])
		players.append([i, Vector3.ONE, Vector3.ONE, 0.0, 0.0, PlayerMotor.pack_state(PlayerMotor.new_state()),
			abilities, 1, 100.0, 50.0, 0.0, true, [], [0.0, 0.0, 0.0]])
	_check_parts("players", players, World.PLAYERS_PER_PACKET)
	_check("nothing to send, no packets", PacketSplit.by_size([], 8), [] as Array[Array])


func _check_parts(what: String, items: Array, max_count: int) -> void:
	var parts := PacketSplit.by_size(items, max_count)
	var joined: Array = []
	var biggest := 0
	var most := 0
	for part in parts:
		joined.append_array(part)
		biggest = maxi(biggest, var_to_bytes(part).size())
		most = maxi(most, part.size())
	_check("%s: all there, in order" % what, joined, items)
	_check("... every packet fits (%d bytes at most)" % biggest, biggest <= FITS, true)
	_check("... no more than %d in one" % max_count, most <= max_count, true)


func _check_enemy_packets() -> void:
	for i in ENEMIES:
		_world.enemies.spawn("spider", Vector3(i % 40, 0.5, i / 40), {}, 1.0)
	var viewer := Player.new()
	_world.replicator.budget = 100000
	_world.replicator.prepare()
	var biggest := 0
	for packet in _world.replicator.packets_for(1, viewer, 2):
		biggest = maxi(biggest, packet.size())
	_check("enemy packets fit too (%d bytes at most)" % biggest, biggest <= FITS, true)
	viewer.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = typeof(got) == typeof(want) and got == want
	print("[test] %s: %s" % [what, "ok" if ok else "FAILED (got %s, want %s)" % [got, want]])
	if not ok:
		_failed += 1
