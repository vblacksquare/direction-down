extends Node
## The owning client's prediction must agree with the server on the same input frames, however the
## server groups them into ticks (it runs two frames in one tick to catch up after a late burst).
## A server player and a "client" copy get the same 15 s of frames with frequent dashes, jumps and
## landing slides, so mana is often just about the cost: the copy predicts every frame, the server takes them in uneven
## bursts. Mana, charges and position must end up the same. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/prediction.gd

const FRAMES := 900
## Besides the movement skills every character has (Content.innate_items()).
const ITEMS := {"test_dash_charge": 1}
## One-way latency of the end screen check, ticks (100 ms).
const LATENCY := 6

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	Content.register_item(ItemDef.new({"id": "test_dash_charge", "ability": "dash"}, "test"))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Nothing moves on its own: no director, no enemy AI, no snapshots.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_uneven_ticks()
	_clear()
	_check_uneven_ticks({"ghost_tide": 1})
	_clear()
	_check_uneven_ticks({"ruda_levitation": 1})
	_clear()
	_check_dash_speed()
	_check_end_screen()
	print("[test] prediction: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## extra: items on top of the usual ones; with ghost_tide the speed follows the mana (ItemDef.mana_stats), with
## ruda_levitation both fly.
func _check_uneven_ticks(extra: Dictionary = {}) -> void:
	var at := Vector3(10.0, 0.0, 10.0)
	at.y = _world.level.height_at(at.x, at.z) + 0.1
	# Players don't collide with each other, so both can stand on the same spot.
	var server := _player(1, at)
	var client := _player(2, at)
	for p: Player in [server, client]:
		p.items.merge(extra)
		# Only the strafe's way has a level: the faster run after it is an effect, and effects go by the server's ticks,
		# of which there are fewer than frames here (_check_dash_speed).
		p.items.erase("test_dash_charge")
		p.items["skill_dash"] = 2
		p.raised = {"skill_dash": {"distance": 1}}
		p.recompute_stats()
	var frames := _make_frames()
	if extra.has("ruda_levitation"):
		for i in frames.size():
			if i % 240 < 90:  # the jump key held: up
				frames[i][5] |= NetConst.BTN_JUMP_HELD

	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var sent := 0
	var ticks := 0
	var double_ticks := 0
	var server_slid := 0
	var server_flew := 0
	while server.last_processed_seq < FRAMES:
		# Frames arrive in bursts of 2 to 7, never so late that the queue runs dry (the server would
		# repeat the last frame, which the client never runs). With more than 4 waiting the server runs
		# two in one tick.
		if server.input_queue.size() < 2 and sent < FRAMES:
			var n := rng.randi_range(2, 7)
			server.receive_input(frames.slice(sent, mini(sent + n, FRAMES)))
			sent = mini(sent + n, FRAMES)
		if server.input_queue.size() > 4:
			double_ticks += 1
		server.server_tick(NetConst.PHYS_DT)
		ticks += 1
		server_slid += 1 if server.motor["slide_vel"] != Vector3.ZERO else 0
		server_flew += 1 if PlayerMotor.flies(server.stats) and not server.motor["grounded"] else 0
	for f in frames:
		client._predict(f, NetConst.PHYS_DT)

	_check("the server caught up in some ticks", double_ticks > 50, true)
	_check("both have the same mana", client.mana, server.mana, 0.0001)
	_check("both have the same charges", client.ability_state, server.ability_state)
	_check("both are at the same place", client.position.distance_to(server.position), 0.0, 0.0001)
	_check("both are in the same movement state", PlayerMotor.pack_state(client.motor), PlayerMotor.pack_state(server.motor))
	if extra.has("ruda_levitation"):
		_check("the server flew in many frames (%d)" % server_flew, server_flew > 300, true)
		return
	if not extra.is_empty():
		_check("the bonus followed the mana", is_equal_approx(server.stats.move_speed_pct, 25.0), false)
		_check("... on both alike", client.stats.move_speed_pct, server.stats.move_speed_pct, 0.0001)
		return
	# How many depends on what the level has stood in the way.
	_check("the server slid in some frames (%d)" % server_slid, server_slid > 10, true)
	print("         %d frames in %d ticks, %d of them double; %d dashes, %d frames sliding; mana %.3f" % [
		FRAMES, ticks, double_ticks, _world.counters.abilities.get("dash", 0), server_slid, server.mana])


## The faster run a level of the strafe brings is known to the client at once, not when the server has told it.
func _check_dash_speed() -> void:
	# Effects already on him: id -> stacks; and the pace they leave after the strafe.
	for case: Array in [[{}, 1.35], [{"haste": 1}, 0.0], [{"dash_haste": 3}, 0.0], [{"slow": 1}, 0.0],
			[{"dash_haste": 2, "slow": 1}, 1.15], [{"dash_haste": 2, "slow": 3}, 0.75]]:
		_check_dash_speed_with(case[0], case[1])


func _check_dash_speed_with(on_him: Dictionary, pace: float) -> void:
	var at := Vector3(10.0, 0.0, 10.0)
	at.y = _world.level.height_at(at.x, at.z) + 0.1
	var server := _player(1, at)
	var client := _player(2, at)
	for p: Player in [server, client]:
		p.items["test_dash_charge"] = 2
		p.raised = {"test_dash_charge": {"dash_speed": 2}}
		p.recompute_stats()
		for id: String in on_him:
			p.effects[Effects.index_of(id)] = [1.5, on_him[id], 0.0, 0]
		p._sync_motor_effects()
	# Nobody tells the client here that an effect is over, so only the strafe alone is followed for longer.
	for seq in range(1, 91 if on_him.is_empty() else 6):
		var f := [seq, 0.0, -1.0, 0.0, 0.0, NetConst.BTN_SPRINT, [Abilities.index_of("dash")] if seq == 5 else [], 0]
		server.receive_input([f])
		server.server_tick(NetConst.PHYS_DT)
		client._predict(f, NetConst.PHYS_DT)
	if pace > 0.0:
		_check("the strafe's level makes the run faster", server.motor["slow_mult"], pace, 0.0001)
	_check("a strafe with %s on him: the client foresees the pace" % on_him, client.motor["slow_mult"], server.motor["slow_mult"], 0.0001)
	_check("... and how long it lasts", client.motor["slow_time"], server.motor["slow_time"], 0.1)
	_check("... and both are at the same place", client.position.distance_to(server.position), 0.0, 0.02)
	_clear()


## The client's side of the World: its input goes into `wire` instead of to a server, and it sees no enemies.
class ClientWorld extends World:
	var wire: Array = []

	func send_input(frames: Array) -> void:
		wire.append(frames.duplicate(true))

	func bot_find_enemy(_pos: Vector3) -> Variant:
		return null


func _clear() -> void:
	for p: Player in _world.players.values():
		p.free()
	_world.players.clear()


func _check_end_screen() -> void:
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	seed(5)
	# Somebody who has not voted yet: the end screen lasts its whole timeout.
	_world.ready_peers = {1: true}
	_world._restart_timeout = 3.0
	var server := _world._join_player(1, "T1", "")

	var client_world := ClientWorld.new()
	add_child(client_world)
	client_world.set_physics_process(false)
	client_world.level = _world.level
	client_world.autoplay = true
	var client := client_world._create_player(1, "T1", true, server.position, server.character)
	client.items = server.items.duplicate()
	client.recompute_stats()
	client.mana = client.stats.max_mana
	client.set_process(false)
	client_world.local_player = client

	var link := {"tick": 0, "up": [], "down": [], "over": false}
	_play(link, client_world, server, 60)
	var before := client.corrections
	_play(link, client_world, server, 180)
	_check("running: no corrections", client.corrections - before, 0)

	_world.finish_run(false)
	before = client.corrections
	_play(link, client_world, server, 150)
	_check("end screen: no corrections", client.corrections - before, 0)
	_check("end screen: both are at the same place", client.position.distance_to(server.position), 0.0, 0.01)
	_check("end screen: no input piles up for the next run", server.input_queue.size() <= 1, true)

	while _world.run_over:
		_play(link, client_world, server, 1)
	var spawn := server.position
	before = client.corrections
	client.max_correction = 0.0
	# Nothing the client sends now can have arrived yet: whatever moves the server's player is old.
	_play(link, client_world, server, LATENCY - 1)
	_check("new run: nothing old moves the server's player",
		Vector2(server.position.x - spawn.x, server.position.z - spawn.z).length(), 0.0, 0.01)
	# Until the client's first frames of the run have come back.
	_play(link, client_world, server, 3 * LATENCY)
	var at_start := client.corrections - before
	# As after any spawn: the server has set the body down before the client's first frame reaches it.
	_check("new run: at most one small correction at the start", at_start <= 1 and client.max_correction < 0.25, true)
	_play(link, client_world, server, 180)
	_check("new run: none after it", client.corrections - before - at_start, 0)

	# Everybody votes at once: the next run starts before the client's last frames have even arrived.
	before = client.corrections
	client.max_correction = 0.0
	_world.finish_run(false)
	link.over = true
	link.down.append([link.tick + LATENCY, client_world._s_run_over.bind(_world.run_summary)])
	_world.restart_requested(1)
	_play(link, client_world, server, 180)
	_check("immediate restart: at most one small correction", client.corrections - before <= 1
		and client.max_correction < 0.25, true)
	client_world.queue_free()


## Runs both sides for `ticks`, everything between them LATENCY ticks on the way.
func _play(link: Dictionary, client_world: ClientWorld, server: Player, ticks: int) -> void:
	var client := client_world.local_player
	for i in ticks:
		link.tick += 1
		while not link.down.is_empty() and link.down[0][0] <= link.tick:
			(link.down.pop_front()[1] as Callable).call()
		client.client_tick(NetConst.PHYS_DT)
		for frames: Array in client_world.wire:
			link.up.append([link.tick + LATENCY, frames])
		client_world.wire.clear()
		while not link.up.is_empty() and link.up[0][0] <= link.tick:
			server.receive_input(link.up.pop_front()[1])
		_world._server_tick(NetConst.PHYS_DT)
		if _world.run_over != link.over:
			link.over = _world.run_over
			link.down.append([link.tick + LATENCY, client_world._s_run_over.bind(_world.run_summary)
				if link.over else client_world._s_new_run.bind()])
		if link.tick % NetConst.SNAPSHOT_EVERY == 0:
			link.down.append([link.tick + LATENCY, client_world._apply_snapshot.bind(_world.run_time,
				_world.difficulty, [server.snapshot()])])


## Walks around, jumps now and then, holds crouch in every other second (so landings slide) and dashes
## often (seeded, so every run is the same). The strafe is one of the second level.
func _make_frames() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var dash := Abilities.index_of("dash")
	var out: Array = []
	var yaw := 0.0
	for seq in range(1, FRAMES + 1):
		yaw = wrapf(yaw + rng.randf_range(-0.05, 0.05), -PI, PI)
		var buttons := NetConst.BTN_SPRINT
		if rng.randf() < 0.03:
			buttons |= NetConst.BTN_JUMP
		if (seq / 60) % 2 == 1:
			buttons |= NetConst.BTN_CROUCH
		var pressed: Array = []
		if rng.randf() < 0.03:
			pressed.append(dash)
		# No longer than 1, as the game sends it: the server cuts it to that (Player.receive_input), and a last digit of
		# difference grows on uneven ground.
		var move := Vector2(rng.randf_range(-1.0, 1.0), -1.0).limit_length(1.0)
		out.append([seq, move.x, move.y, yaw, 0.0, buttons, pressed, 0])
	return out


func _player(peer: int, at: Vector3) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, at)
	p.items = Content.innate_items()
	p.items.merge(ITEMS)
	p.recompute_stats()
	p.mana = p.stats.max_mana
	return p


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
