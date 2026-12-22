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
const ITEMS := {"dash_accelerator": 1}

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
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
	print("[test] prediction: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_uneven_ticks() -> void:
	var at := Vector3(10.0, 0.0, 10.0)
	at.y = _world.level.height_at(at.x, at.z) + 0.1
	# Players don't collide with each other, so both can stand on the same spot.
	var server := _player(1, at)
	var client := _player(2, at)
	var frames := _make_frames()

	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var sent := 0
	var ticks := 0
	var double_ticks := 0
	var server_slid := 0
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
	for f in frames:
		client._predict(f, NetConst.PHYS_DT)

	_check("the server caught up in some ticks", double_ticks > 50, true)
	_check("both have the same mana", client.mana, server.mana, 0.0001)
	_check("both have the same charges", client.ability_state, server.ability_state)
	_check("both are at the same place", client.position.distance_to(server.position), 0.0, 0.0001)
	_check("both are in the same movement state", PlayerMotor.pack_state(client.motor), PlayerMotor.pack_state(server.motor))
	_check("the server slid in some frames", server_slid > 30, true)
	print("         %d frames in %d ticks, %d of them double; %d dashes, %d frames sliding; mana %.3f" % [
		FRAMES, ticks, double_ticks, _world.counters.abilities.get("dash", 0), server_slid, server.mana])


## Walks around, jumps now and then, holds crouch in every other second (so landings slide) and dashes
## often (seeded, so every run is the same).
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
		out.append([seq, rng.randf_range(-1.0, 1.0), -1.0, yaw, 0.0, buttons, pressed, 0])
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
