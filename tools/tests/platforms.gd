extends Node
## Moving platforms and vehicles (Platforms) on a server-side World: paths, carrying, pushing, keeping the speed of one
## left, seats and the wheel, enemies, projectiles and items on them, "move." hooks' time, one who joins late, and the
## example mod. platforms_prediction.gd counts the client's corrections. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/platforms.gd

const DT := NetConst.PHYS_DT
## The ground the tests run on, flattened.
const AREA := Rect2(-30.0, -30.0, 60.0, 60.0)

var _world: World
var _api: ModApi
var _player: Player
var _seq := 0
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://platforms_test_%d.cfg" % OS.get_process_id())
	Mods.load_all("server")
	var info := ModInfo.new()
	info.id = "test"
	_api = ModApi.new(info)
	Content.register_enemy(EnemyDef.new({"id": "test_walker", "speed": 3.0, "radius": 0.4, "height": 0.8}, "test"))
	_api.platform_path("test:circle", func(t: float, args: Dictionary) -> Variant:
		return [Vector3(cos(t) * float(args.radius), 1.0, sin(t) * float(args.radius)), t])
	_api.platform_drive("test:cart", func(input: Dictionary, state: Dictionary, _delta: float) -> void:
		var move: Vector2 = input.move
		state.velocity = Vector3(move.x, 0.0, move.y) * 6.0
		state.data["driven"] = input.driven)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_run()


func _run() -> void:
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_world.level.heights.fill(0.0)
	_world.objects._clear()
	_player = _world._join_player(1, "T1", "")
	_player.teleport(Vector3(0.0, 0.05, 0.0))
	_step(30)

	_check_paths()
	await _check_carried()
	await _check_pushed()
	await _check_left()
	await _check_walker_and_body()
	await _check_seats()
	_check_hooks_and_frames()
	await _check_enemies()
	_check_shots_and_items()
	await _check_late_join()
	await _check_example()

	DirAccess.remove_absolute(Settings.path)
	print("[test] platforms: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


# --- Paths -------------------------------------------------------------------------

func _check_paths() -> void:
	var a := Vector3.ZERO
	var b := Vector3(10.0, 0.0, 0.0)
	var loop := PlatformPath.compile({"path": [a, b], "time": 2.0, "wait": 1.0}, a, 0.0)
	_check("a path waits, goes and comes back", [PlatformPath.pose(loop, 0.5)[0], PlatformPath.pose(loop, 2.0)[0],
		PlatformPath.pose(loop, 3.5)[0], PlatformPath.pose(loop, 5.0)[0], PlatformPath.pose(loop, 6.5)[0]],
		[a, Vector3(5.0, 0.0, 0.0), b, Vector3(5.0, 0.0, 0.0), a])
	var once := PlatformPath.compile({"path": [a, b], "time": 2.0, "loop": "once"}, a, 0.0)
	_check("once: it stays at the end", PlatformPath.pose(once, 100.0)[0], b)
	var c := Vector3(10.0, 5.0, 0.0)
	var back := PlatformPath.compile({"path": [a, b, {"center": c, "time": 1.0}], "time": 2.0, "loop": "pingpong"}, a, 0.0)
	_check("there and back takes the same both ways", [PlatformPath.pose(back, 3.0)[0], PlatformPath.pose(back, 4.0)[0],
		PlatformPath.pose(back, 6.0)[0]], [c, b, a])
	var smooth := PlatformPath.compile({"path": [a, b], "time": 2.0, "ease": "smooth", "loop": "once"}, a, 0.0)
	_check("eased it starts slowly", PlatformPath.pose(smooth, 0.4)[0].x < 1.5, true)
	var turns := PlatformPath.compile({"path": [{"center": a, "yaw": 0.0}, {"center": b, "yaw": PI}], "time": 2.0}, a, 0.0)
	_check("it turns on the way", absf(PlatformPath.pose(turns, 1.0)[1] - PI * 0.5) < 0.01, true)
	var circle := PlatformPath.compile({"path": {"func": "test:circle", "args": {"radius": 4.0}}}, a, 0.0)
	_check("a function of time", PlatformPath.pose(circle, PI)[0].distance_to(Vector3(-4.0, 1.0, 0.0)) < 0.01, true)
	_check("no such function, no platform",
		_world.platforms.add({"size": Vector3.ONE, "path": {"func": "test:none"}}), -1)
	_check("no size, no platform", _world.platforms.add({"center": Vector3.ZERO}), -1)
	_check("no such drive either", _world.platforms.add({"size": Vector3.ONE, "drive": "test:none"}), -1)


# --- Carrying ------------------------------------------------------------------------

func _check_carried() -> void:
	var lift := _world.platforms.add({"size": Vector3(4.0, 0.4, 4.0),
		"path": [Vector3(0.0, 0.2, 0.0), Vector3(0.0, 6.0, 0.0)], "loop": "pingpong", "time": 2.0, "wait": 1.0})
	await _put(Vector3(0.0, 0.45, 0.0))
	_step(200)
	_check("a lift takes him up", _player.position.y > 5.0 and _riding(lift), true)
	_step(200)
	_check("... and down", _player.position.y < 1.0 and _riding(lift), true)
	_world.platforms.remove(lift)
	_step(60)
	_check("taken away, he stands on the ground", [_player.position.y < 0.1, _player.motor.ride], [true, []])

	var ferry := _world.platforms.add({"size": Vector3(6.0, 0.4, 6.0), "time": 4.0, "loop": "once",
		"path": [Vector3(0.0, 0.2, 0.0), {"center": Vector3(0.0, 0.2, -12.0), "yaw": PI}]})
	await _put(Vector3(1.0, 0.45, 0.0))
	var spot: Vector3 = _player.motor.ride[2]
	_step(300)
	_check("a turning ferry keeps him on his spot", spot.distance_to(_player.motor.ride[2]) < 0.05, true)
	_check("... over there, turned", _player.position.distance_to(Vector3(-spot.x, 0.4, -12.0 - spot.z)) < 0.1, true)
	_check("... and it can be asked where it is", _world.platforms.pose(ferry).origin, Vector3(0.0, 0.2, -12.0))
	_step(30, Vector2(0.0, -1.0))
	_check("he walks on it", _player.position.z < -12.5 and _riding(ferry), true)
	_world.platforms.set_path(ferry, [Vector3(0.0, 0.2, -12.0), Vector3(0.0, 0.2, 0.0)], {"loop": "once", "time": 2.0})
	_step(8)
	_check("a new path starts a moment later", _world.platforms.pose(ferry).origin.z < -11.9, true)
	_step(140)
	_check("... and takes him back", absf(_player.position.z) < 3.5 and _riding(ferry), true)
	_world.platforms.set_path(ferry, [Vector3(0.0, 0.2, 0.0), Vector3(0.0, 0.2, 20.0)], {"loop": "once", "time": 4.0})
	_step(60)
	_world.platforms.stop(ferry)
	_step(30)
	var at := _world.platforms.pose(ferry).origin
	_step(60)
	_check("stopped, it stays where it was", [at.z > 1.0 and at.z < 8.0, _world.platforms.pose(ferry).origin], [true, at])
	_world.platforms.remove(ferry)
	_step(30)


# --- Pushing ----------------------------------------------------------------------------

func _check_pushed() -> void:
	await _put(Vector3(0.0, 0.05, 0.0))
	var mover := _world.platforms.add({"size": Vector3(8.0, 2.0, 1.0), "loop": "once", "time": 2.0,
		"path": [Vector3(0.0, 1.0, -4.0), Vector3(0.0, 1.0, 3.0)]})
	_step(150)
	_check("a side pushes him along", _player.position.z > 3.8 and _player.position.y < 0.1, true)
	_world.platforms.remove(mover)

	var wall := _world.solids.add({"center": Vector3(0.0, 2.0, 6.0), "size": Vector3(12.0, 4.0, 1.0)})
	await _put(Vector3(0.0, 0.05, 4.0))
	mover = _world.platforms.add({"size": Vector3(3.0, 2.0, 1.0), "loop": "once", "time": 2.0,
		"path": [Vector3(0.0, 1.0, 1.0), Vector3(0.0, 1.0, 5.0)]})
	var lowest := INF
	for i in 180:
		_step(1)
		lowest = minf(lowest, _player.position.y)
	var local := _world.platforms.pose(mover).affine_inverse() * _player.position
	_check("crushed against a wall he gets out", absf(local.x) >= 1.85 or absf(local.z) >= 0.85 or local.y >= 0.95, true)
	_check("... and never into the ground", lowest > -0.05, true)
	_check("... on this side of the wall", _player.position.z < 5.6, true)
	_world.platforms.remove(mover)
	_world.solids.remove(wall)

	await _put(Vector3(0.0, 0.05, 0.0))
	var press := _world.platforms.add({"size": Vector3(3.0, 0.5, 3.0), "loop": "once", "time": 2.0,
		"path": [Vector3(0.0, 4.0, 0.0), Vector3(0.0, 0.25, 0.0)]})
	lowest = INF
	for i in 180:
		_step(1)
		lowest = minf(lowest, _player.position.y)
	_check("one coming down on him does not press him into the ground", lowest > -0.05, true)
	_check("... he is beside or on it", absf(_player.position.x) > 1.5 or absf(_player.position.z) > 1.5
		or _player.position.y > 0.45, true)
	_world.platforms.remove(press)
	_step(30)


# --- Leaving ----------------------------------------------------------------------------------

func _check_left() -> void:
	var cart := _world.platforms.add({"size": Vector3(3.0, 0.4, 12.0), "loop": "once", "time": 8.0,
		"path": [Vector3(0.0, 0.2, 0.0), Vector3(48.0, 0.2, 0.0)]})
	await _put(Vector3(0.0, 0.45, 0.0))
	_step(10)
	var before := _player.position
	_step(1, Vector2.ZERO, NetConst.BTN_JUMP)
	_step(30)
	var gone := _player.position - before
	_check("a jump keeps the speed of the platform (%.1f m)" % gone.x, absf(gone.x - 6.0 * 31.0 * DT) < 0.3, true)
	_step(60)
	_check("... and he lands on it again", _riding(cart), true)
	_step(70, Vector2(0.0, 1.0))
	_check("walked off the back, he is off it", _riding(cart), false)
	_step(60)
	_check("... and stops", [_player.velocity.length() < 0.5, _player.motor.ride], [true, []])

	# A dash on it goes by the platform: its own speed and the platform's.
	await _put(_world.platforms.pose(cart) * Vector3(0.0, 0.25, 4.0))
	before = _player.position
	PlayerMotor.burst(_player.motor, Vector3(0.0, 0.0, -1.0), 20.0, 0.2, true)
	_step(12)
	gone = _player.position - before
	_check("a dash on it keeps up with it", absf(gone.x - 6.0 * 12.0 * DT) < 0.2 and gone.z < -3.0 and _riding(cart), true)
	_world.platforms.remove(cart)
	_step(60)


# --- Bodies on walls and dead ones ------------------------------------------------------------

func _check_walker_and_body() -> void:
	var ferry := _world.platforms.add({"size": Vector3(8.0, 0.4, 8.0), "loop": "pingpong", "time": 3.0,
		"path": [Vector3(0.0, 0.2, 0.0), Vector3(10.0, 0.2, 0.0)]})
	_player.stat_overrides["surface_walk"] = 1.0
	_player.recompute_stats()
	await _put(Vector3(0.0, 0.45, 0.0))
	_step(150)
	_check("a body on legs (SurfaceWalk) rides too", _riding(ferry) and _player.position.distance_to(
		_world.platforms.pose(ferry) * (_player.motor.ride[2] as Vector3)) < 0.1, true)
	_player.stat_overrides.clear()
	_player.recompute_stats()
	_step(30)

	var mate := _world._join_player(2, "T2", "")
	mate.teleport(_world.platforms.pose(ferry) * Vector3(1.0, 0.25, 0.0))
	_step(30)
	mate.hp = 0.0
	mate.alive = false
	var spot: Vector3 = mate.motor.ride[2]
	_step(60)
	_check("a dead body rides along", mate.position.distance_to(_world.platforms.pose(ferry) * spot) < 0.2, true)
	_player.teleport(mate.position + Vector3(-0.8, 0.0, 0.0))
	_step(20)
	_step(int(Dials.of("revive_time") / DT) + 30, Vector2.ZERO, NetConst.BTN_INTERACT_HELD)
	_check("... and is revived on the way", mate.alive, true)
	_drop(mate)
	_world.platforms.remove(ferry)
	_step(30)


# --- Seats and the wheel ------------------------------------------------------------------------

func _check_seats() -> void:
	var cart := _world.platforms.add({"size": Vector3(2.0, 0.4, 3.0), "center": Vector3(0.0, 0.7, 0.0),
		"drive": "test:cart", "seats": [Vector3(0.0, 0.2, -0.8), Vector3(0.0, 0.2, 0.8)]})
	var mate := _world._join_player(2, "T2", "")
	var third := _world._join_player(3, "T3", "")
	await get_tree().physics_frame
	_check("he takes the wheel", _world.platforms.drive(cart, _player), true)
	_check("a second sits beside", _world.platforms.sit(cart, mate), true)
	_check("a third has no seat", _world.platforms.sit(cart, third), false)
	var teleports := _player.teleports
	_step(60, Vector2(0.0, -1.0))
	var at: Vector3 = _world.platforms.list[cart].state.center
	_check("it is driven", [at.z < -4.0, _world.platforms.list[cart].state.data.driven], [true, true])
	_check("... both on their seats", [_player.position.distance_to(at + Vector3(0.0, 0.2, -0.8)) < 0.2,
		mate.position.distance_to(at + Vector3(0.0, 0.2, 0.8)) < 0.2], [true, true])
	_check("... without a teleport more", _player.teleports, teleports)
	mate.alive = false
	_step(2)
	_check("one who dies leaves the seat", mate.motor.ride.size() != 4, true)
	_step(1, Vector2.ZERO, NetConst.BTN_JUMP)
	_step(30)
	_check("a jump gets him off", [_player.motor.ride.size() != 4, _world.platforms.driver_of(cart)], [true, 0])
	_step(30)
	_check("... and it stops without a driver", _world.platforms.list[cart].state.data.driven, false)
	_check("he can be put there again", _world.platforms.drive(cart, 1) and _world.platforms.driver_of(cart) == 1, true)
	_world.platforms.drive(cart, 0)
	_step(5)
	_check("... and taken off", [_player.motor.ride.size() != 4, _world.platforms.driver_of(cart)], [true, 0])
	var wall := _world.solids.add({"center": Vector3(0.0, 2.0, at.z - 6.0), "size": Vector3(12.0, 4.0, 1.0)})
	await get_tree().physics_frame
	_world.platforms.drive(cart, _player)
	_step(240, Vector2(0.0, -1.0))
	var stopped: Vector3 = _world.platforms.list[cart].state.center
	_check("a wall stops it (%.1f before %.1f)" % [stopped.z, at.z - 5.5], stopped.z > at.z - 5.5 and stopped.z < at.z - 2.0, true)
	_world.solids.remove(wall)
	_world.platforms.remove(cart)
	_step(30)
	_check("its riders stand on the ground once it is gone", _player.motor.ride.size() != 4 and _player.position.y < 0.1, true)
	_drop(mate)
	_drop(third)


# --- Hooks and frames -----------------------------------------------------------------------

func _check_hooks_and_frames() -> void:
	var times: Array = []
	var seen := func(ctx: Dictionary) -> void: times.append(ctx.time)
	_api.on("move.before", seen)
	_api.on("move.after", seen)
	_step(3)
	_check("the move hooks are given the time", [times.size(), times[0] == times[1], times[-1] == _world.run_time],
		[6, true, true])
	times.clear()
	_seq += 1
	_player.receive_input([[_seq, 0.0, 0.0, 0.0, 0.0, 0, [], 0, _world.run_time - 0.1]])
	_step(1, Vector2.ZERO, 0, false)
	_check("... that of the input", absf(times[0] - (_world.run_time - 0.1 - 0.0)) < 0.02, true)
	times.clear()
	_seq += 1
	_player.receive_input([[_seq, 0.0, 0.0, 0.0, 0.0, 0, [], 0, _world.run_time + 100.0]])
	_step(1, Vector2.ZERO, 0, false)
	_check("... not farther from the server's than it takes", times[0] <= _world.run_time + Platforms.CLOCK_AHEAD, true)
	Hooks.off("move.before", seen)
	Hooks.off("move.after", seen)
	_check("a frame with a time is well formed, one with more is not", [
		Player._well_formed([1, 0.0, 0.0, 0.0, 0.0, 0, [], 0, 1.5]), Player._well_formed([1, 0.0, 0.0, 0.0, 0.0, 0, [], 0]),
		Player._well_formed([1, 0.0, 0.0, 0.0, 0.0, 0, [], 0, NAN]), Player._well_formed([1, 0.0, 0.0, 0.0, 0.0, 0, [], 0, 1.0, 2.0])],
		[true, true, false, false])


# --- Enemies ----------------------------------------------------------------------------------

func _check_enemies() -> void:
	await _put(Vector3(25.0, 0.05, 25.0))
	var enemies := _world.enemies
	var ferry := _world.platforms.add({"size": Vector3(8.0, 0.4, 8.0), "loop": "once", "time": 3.0, "start": _world.run_time + 0.5,
		"path": [Vector3(0.0, 0.2, 0.0), Vector3(-12.0, 0.2, 0.0)]})
	var rider := enemies.spawn("test_walker", Vector3(0.0, 0.0, 0.0), {}, 1.0)
	enemies.rooted[rider] = 1000.0
	_step(4)
	_check("an enemy under a low platform stands on it", absf(enemies.pos[rider].y - 0.4) < 0.05, true)
	var x := enemies.pos[rider].x
	_step(240)
	_check("... and rides along (%.1f)" % (enemies.pos[rider].x - x), absf(enemies.pos[rider].x - x + 12.0) < 0.3
		and absf(enemies.pos[rider].y - 0.4) < 0.05, true)
	enemies.kill(rider)
	_world.platforms.remove(ferry)

	var block := _world.platforms.add({"size": Vector3(8.0, 3.0, 2.0), "center": Vector3(0.0, 1.5, 0.0)})
	await _put(Vector3(0.0, 0.05, 6.0))
	var walker := enemies.spawn("test_walker", Vector3(0.0, 0.0, -4.0), {}, 1.0)
	var inside := 0
	for i in 200:
		_step(1)
		var p := enemies.pos[walker]
		inside += 1 if absf(p.x) < 3.9 and absf(p.z) < 0.9 and p.y < 2.9 else 0
	_check("an enemy does not walk through a tall one", [inside, enemies.pos[walker].z < 0.0], [0, true])
	enemies.kill(walker)
	_world.platforms.remove(block)
	_world.projectiles.clear()


func _check_shots_and_items() -> void:
	var at := Vector3(0.0, 2.0, 10.0)
	var id := _world.platforms.add({"size": Vector3(3.0, 1.0, 3.0), "loop": "once", "time": 1.0,
		"path": [at, at + Vector3(8.0, 0.0, 0.0)], "start": _world.run_time + 1.0})
	_step(2)
	_check("projectiles stop on one", ProjectileMotion.blocked(_world.level, at), true)
	_step(150)
	_check("... where it is now", [ProjectileMotion.blocked(_world.level, at),
		ProjectileMotion.blocked(_world.level, at + Vector3(8.0, 0.0, 0.0))], [false, true])
	var space := _world.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(8.0, 4.0, 0.0), at + Vector3(8.0, -1.0, 0.0), 1))
	_check("shots and the camera stop at its body", not hit.is_empty() and hit.position.y > 2.4, true)
	var item := _world.pickups.place("armor_plate", at + Vector3(8.0, 0.5, 0.0))
	_step(2)
	_world.platforms.set_path(id, [at + Vector3(8.0, 0.0, 0.0), at], {"loop": "once", "time": 1.0})
	_step(90)
	_check("an item on it goes with it", (_world.pickups.list[item].pos as Vector3).distance_to(at + Vector3(0.0, 0.5, 0.0)) < 0.1, true)
	_world.pickups.remove(item)
	_world.platforms.remove(id)
	_check("removed, nothing stops a shot", ProjectileMotion.blocked(_world.level, at), false)


# --- One who joins late -----------------------------------------------------------------------

func _check_late_join() -> void:
	var ids := [_world.platforms.add({"size": Vector3(3.0, 0.4, 3.0), "path": {"func": "test:circle", "args": {"radius": 5.0}}}),
		_world.platforms.add({"size": Vector3(3.0, 1.0, 3.0), "shape": "cylinder", "loop": "pingpong", "time": 2.0,
			"path": [Vector3(10.0, 1.0, 0.0), Vector3(10.0, 4.0, 0.0)]}),
		_world.platforms.add({"size": Vector3(2.0, 0.4, 2.0), "center": Vector3(-10.0, 1.0, 0.0), "drive": "test:cart"})]
	_step(30)
	_world.platforms.set_path(ids[1], [Vector3(10.0, 1.0, 0.0), Vector3(14.0, 1.0, 0.0)])
	var space := SubViewport.new()
	space.own_world_3d = true
	space.size = Vector2i(2, 2)
	add_child(space)
	var other := World.new()
	space.add_child(other)
	other.set_physics_process(false)
	other.level.build(_world.stages.info.seed, false, _world.stages.info)
	await get_tree().physics_frame
	for s: Dictionary in _world.platforms.list.values():
		other.platforms._take_in(other.platforms._unpack(bytes_to_var(var_to_bytes(_world.platforms._pack(s)))))
	var same := true
	for id: int in ids:
		for t: float in [_world.run_time, _world.run_time + 1.7, _world.run_time + 33.0]:
			other.run_time = _world.run_time
			same = same and other.platforms.pose(id, t).is_equal_approx(_world.platforms.pose(id, t))
	_check("one who joins has them where the server does, at any time", [other.platforms.list.size(), same], [3, true])
	space.queue_free()
	for id: int in ids:
		_world.platforms.remove(id)
	_step(5)


# --- The example mod ------------------------------------------------------------------------------

func _check_example() -> void:
	var info := ModInfo.from_file("res://tools/tests/mods/example_lift/mod.json")
	info.dir = "res://tools/tests/mods/example_lift"
	Mods._load_translations(info)
	var mod: ModBase = load(info.dir.path_join(info.entry)).new()
	mod.info = info
	mod.api = ModApi.new(info)
	mod._mod_init()
	_check("the example mod has no problems", Mods.check(), [])
	Hooks.emit("run.started", {"world": _world, "seed": 1, "resumed": false})
	await get_tree().physics_frame
	_check("... puts a lift, a ferry and a sled", _world.platforms.list.size(), 3)
	var sled: int = _world.platforms.list.values().filter(func(s: Dictionary) -> bool: return s.drive != "")[0].id
	await _put(_world.platforms.pose(sled).origin + Vector3(1.8, 0.0, 0.0))
	_step(30)
	_world.player_interact(_player)
	_check("... the sled is entered with the interact key", _world.platforms.driver_of(sled), 1)
	var at := _world.platforms.pose(sled).origin
	_step(120, Vector2(0.0, -1.0))
	var now := _world.platforms.pose(sled).origin
	_check("... and driven, hovering (%.1f m, %.2f up)" % [now.distance_to(at), now.y],
		now.distance_to(at) > 6.0 and now.y > 0.4 and now.y < 2.0, true)
	var platforms := _world.platforms.list.size()
	for i in 600:
		_step(1)
	_check("... for as long as the run goes on", _world.platforms.list.size(), platforms)
	_world.platforms.clear()


# --- Helpers ------------------------------------------------------------------------------------

func _riding(id: int) -> bool:
	return _player.motor.ride.size() == 3 and int(_player.motor.ride[0]) == id


func _put(at: Vector3) -> void:
	_player.teleport(at)
	await get_tree().physics_frame
	_step(5)


## The server's ticks, the hero's input being `move` with `buttons` (those pressed once only in the first tick).
func _step(ticks: int, move: Vector2 = Vector2.ZERO, buttons: int = 0, send: bool = true) -> void:
	for i in ticks:
		if send:
			_seq += 1
			var held := buttons if i == 0 else buttons & ~NetConst.EDGE_BITS
			_player.receive_input([[_seq, move.x, move.y, 0.0, 0.0, held, [], 0]])
		_world._server_tick(DT)


func _drop(p: Player) -> void:
	_world.players.erase(p.peer_id)
	_world._players_root.remove_child(p)
	p.queue_free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
