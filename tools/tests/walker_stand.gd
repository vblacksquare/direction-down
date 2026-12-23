extends Node
## A character with a rig (WalkerRig) that stands still stands still: on the flat, on slopes, at an edge, against a step,
## on a wall and a ceiling, for its owner and for those who only see it, no foot takes a step and no joint jumps. Only
## the body breathes. It still puts its feet right after a walk and a turn on the spot. All of it at the size the Walker
## is built and at full size. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/walker_stand.gd

const DT := NetConst.PHYS_DT
const DIR := "res://mods/core/models/spider_robot"
const FORWARD := Vector2(0.0, -1.0)
## The most a joint's pace changes from one frame to the next while the body breathes, metres.
const SMOOTH := 0.004
## Seconds to come to rest, and seconds watched after that: more than one breath.
const SETTLE := 2.5
const WATCH := 4.0

const SLOPES_X := 100.0
const EDGE := Vector3(0.0, 0.0, 30.0)
const LEDGE := Vector3(-30.0, 0.0, 0.0)
const WALL := Vector3(30.0, 0.0, -30.0)
const ROOM := Vector3(-30.0, 0.0, -40.0)

## The body the movement moves, as big as Player.size_scale() would say.
class Sized extends CharacterBody3D:
	var size := 1.0

	func size_scale() -> float:
		return size


## One Walker as one of those at the match sees it.
class Seen:
	var model: Node3D
	var rig: WalkerRig
	var motor := PlayerMotor.new_state()

var _size := 1.0
var _shape: CollisionShape3D
var _body: Sized
var _state := {}
var _stats := {}
var _own: Seen
var _other: Seen
## What the server has said of it: [when, position, yaw, motor], the newest last.
var _snaps: Array = []
var _seq := 0
var _now := 0.0
var _yaw := 0.0
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	seed(1)
	_box(Vector3(0.0, -0.5, 0.0), Vector3(120.0, 1.0, 120.0))
	for i in 3:
		_box(Vector3(SLOPES_X + i * 50.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0), Vector3(deg_to_rad(10.0 * (i + 1)), 0.0, 0.0))
	_box(EDGE + Vector3(0.0, 1.0, 0.0), Vector3(8.0, 2.0, 8.0))
	# A lump beside it, just where a shin goes by.
	_box(LEDGE + Vector3(-0.521238, 0.0, -0.84485), Vector3(0.439364, 0.741942, 0.708853),
		Vector3(-0.280545, 5.366028, 0.253287))
	_box(WALL + Vector3(0.0, 4.0, -7.0), Vector3(9.0, 8.0, 6.0))
	_box(ROOM + Vector3(0.0, 3.0, 8.5), Vector3(12.0, 6.0, 1.0))
	_box(ROOM + Vector3(0.0, 4.5, 4.0), Vector3(12.0, 1.0, 8.0))
	_body = Sized.new()
	_body.collision_layer = 2
	_body.collision_mask = 1
	_shape = CollisionShape3D.new()
	_shape.shape = CapsuleShape3D.new()
	_body.add_child(_shape)
	add_child(_body)
	_stats = StatBlock.compute({}, Content.innate_items())
	_stats["surface_walk"] = 1.0


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for size: float in [(Content.characters["walker"] as CharacterDef).size, 1.0]:
		_resize(size)
		print("[test] walker_stand: at size %.2f" % size)
		await _check_all()
	print("[test] walker_stand: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _resize(size: float) -> void:
	_size = size
	_body.size = size
	var capsule := _shape.shape as CapsuleShape3D
	capsule.radius = 0.4 * size
	capsule.height = SurfaceWalk.BODY_HEIGHT * size
	_shape.position.y = SurfaceWalk.RIDE * size


func _check_all() -> void:
	_check_still("on the flat", Vector3(20.0, 0.0, 0.0), 0.0)
	for i in 3:
		_check_still("on a slope of %d degrees" % (10 * (i + 1)), Vector3(SLOPES_X + i * 50.0, 0.3, 0.0), 0.0)
	_check_still("on a steep slope, sideways to it", Vector3(SLOPES_X + 100.0, 0.3, 0.0), 2.6)
	for at: float in [0.1, 0.45]:
		_check_still("%.2f m from an edge" % at, EDGE + Vector3(4.0 - at, 2.05, 0.3), 0.6)
	_check_still("with a lump by its shin", LEDGE + Vector3(0.0, 0.8, 0.0), 1.365683)
	_check_walked("on a wall", WALL + Vector3(0.3, 0.0, -2.0), 0.0, 1.0)
	_check_walked("over the top of a wall", WALL + Vector3(0.3, 0.0, -2.0), 0.0, 1.5)
	_check_walked("on a ceiling", ROOM + Vector3(0.0, 0.0, 4.0), PI, 1.7)
	_check_walked("after a walk on the flat", Vector3(20.0, 0.0, 10.0), 0.0, 1.0)
	_check_walked("after a walk up a slope", Vector3(SLOPES_X + 50.0, 0.3, 5.0), 0.0, 0.8)
	_check_turning()
	await _check_gone()
	_check_dead()


## Put there and left alone.
func _check_still(where: String, at: Vector3, yaw: float) -> void:
	_put(at, yaw)
	_run(SETTLE)
	_check_rest(where)


## Walks there, lets go of the keys and stands.
func _check_walked(where: String, from: Vector3, yaw: float, seconds: float) -> void:
	_put(from, yaw)
	_run(0.5)
	_run(seconds, FORWARD)
	_run(SETTLE)
	_check_rest(where)


func _check_turning() -> void:
	_put(Vector3(20.0, 0.0, -10.0), 0.0)
	_run(SETTLE)
	_yaw = 2.0
	var turned := _watch(1.5)
	_check("turning on the spot it moves its feet (%d steps)" % turned[0].steps, turned[0].steps >= 4, true)
	_run(SETTLE)
	_check_rest("after the turn")
	# Each foot is near its place again.
	var rig := _own.rig
	var stands := Transform3D(WalkerRig._axes_of(rig.up(), rig._heading), rig._centre - rig.up() * SurfaceWalk.RIDE * _size)
	var far := 0.0
	for leg in rig.legs:
		far = maxf(far, leg.at.distance_to(stands * (rig._home(leg) * _size)))
	_check("... and every foot is by its place (farthest, m: %.3f)" % far, far < (WalkerRig.TIDY + 0.01) * _size, true)


## Something a foot stands on is taken away: it steps down, once.
func _check_gone() -> void:
	var at := Vector3(20.0, 0.0, 20.0)
	_put(at, 0.0)
	_run(SETTLE)
	var under := _own.rig.legs[0].at
	var crate := _box(Vector3(under.x, 0.15, under.z), Vector3(0.4, 0.3, 0.4))
	await get_tree().physics_frame
	_put(at, 0.0)
	_run(SETTLE)
	_check("a foot stands on a crate (at m: %.2f)" % _own.rig.legs[0].at.y, _own.rig.legs[0].at.y > 0.25, true)
	_check_rest("on a crate")
	crate.free()
	var seen := _watch(1.0)
	_check("the crate gone, its owner sees one step", seen[0].steps, 1)
	_check("... and another too", seen[1].steps, 1)
	_check("... down to the ground (at m: %.2f)" % _own.rig.legs[0].at.y, absf(_own.rig.legs[0].at.y) < 0.02, true)
	_check_rest("after the crate")


func _check_dead() -> void:
	_put(Vector3(SLOPES_X + 100.0, 0.3, 0.0), 0.8)
	_run(SETTLE)
	_own.rig.alive = false
	_other.rig.alive = false
	_run(3.0)
	_check_rest("dead on a slope")


func _check_rest(where: String) -> void:
	var seen := _watch(WATCH)
	for i in 2:
		var who: String = ["its owner", "another"][i]
		var got: Dictionary = seen[i]
		_check("%s, to %s: no steps" % [where, who], got.steps, 0)
		_check("%s, to %s: the toes stay (most in a frame, m: %.4f)" % [where, who, got.toes], got.toes < 0.0001, true)
		_check("%s, to %s: no joint jumps (%.4f)" % [where, who, got.jerk], got.jerk < SMOOTH * _size, true)


## Stands (or walks) without being watched.
func _run(seconds: float, move: Vector2 = Vector2.ZERO) -> void:
	for i in roundi(seconds / DT):
		_tick(move)


## Both Walkers over this long: steps taken, the most a toe moved in a frame and the most a knee's or an ankle's pace
## changed from one frame to the next.
func _watch(seconds: float) -> Array:
	var out: Array = [{"steps": 0, "toes": 0.0, "jerk": 0.0}, {"steps": 0, "toes": 0.0, "jerk": 0.0}]
	var last: Array = [[], []]
	var pace: Array = [[], []]
	for f in roundi(seconds / DT):
		var both: Array = [_own, _other]
		var planted: Array = both.map(func(s: Seen) -> Array:
			return s.rig.legs.map(func(l: WalkerRig.Leg) -> bool: return l.planted))
		_tick(Vector2.ZERO)
		for i in 2:
			var now: Array = []
			var got: Dictionary = out[i]
			for k in 6:
				var leg: WalkerRig.Leg = both[i].rig.legs[k]
				got.steps += 1 if planted[i][k] and not leg.planted else 0
				now.append([leg.at, leg.knee, leg.foot.global_position])
			if not last[i].is_empty():
				var moved: Array = []
				for k in 6:
					moved.append([now[k][0] - last[i][k][0], now[k][1] - last[i][k][1], now[k][2] - last[i][k][2]])
					got.toes = maxf(got.toes, moved[k][0].length())
					if not pace[i].is_empty():
						for joint in [1, 2]:
							got.jerk = maxf(got.jerk, (moved[k][joint] - pace[i][k][joint]).length())
				pace[i] = moved
			last[i] = now
	return out


func _put(at: Vector3, yaw: float) -> void:
	_state = PlayerMotor.new_state()
	_body.position = at
	_body.velocity = Vector3.ZERO
	_yaw = yaw
	_snaps.clear()
	_snap()
	_own = _fresh(_own)
	_other = _fresh(_other)


func _fresh(was: Seen) -> Seen:
	if was:
		remove_child(was.model)
		was.model.queue_free()
	var out := Seen.new()
	out.model = ModFiles.scene(DIR + ".glb").instantiate()
	add_child(out.model)
	out.rig = WalkerRig.make(out.model, {"first": "guns", "turrets": {"guns": DIR + "_turret_twin.glb"}})
	return out


## One physics tick of the body and one frame of each who sees it.
func _tick(move: Vector2) -> void:
	_seq += 1
	_now += DT
	PlayerMotor.step(_body, [_seq, move.x, move.y, _yaw, 0.0, 0, [], 0], _stats, _state, DT)
	_draw(_own, _body.position, _yaw, _state)
	if _seq % NetConst.SNAPSHOT_EVERY == 0:
		_snap()
	# The others draw it a little late, between two snapshots (Player._interpolate_remote).
	var t := _now - NetConst.INTERP_DELAY
	var p: Vector3 = _snaps[-1][1]
	var y: float = _snaps[-1][2]
	for i in range(_snaps.size() - 1, 0, -1):
		var a: Array = _snaps[i - 1]
		var b: Array = _snaps[i]
		if a[0] <= t and t <= b[0]:
			var k: float = (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			p = (a[1] as Vector3).lerp(b[1], k)
			y = lerp_angle(a[2], b[2], k)
			break
	PlayerMotor.unpack_state(_other.motor, _snaps[-1][3])
	_draw(_other, p, y, _other.motor)


func _snap() -> void:
	_snaps.append([_now, _body.position, _yaw, PlayerMotor.pack_state(_state if not _state.is_empty() else PlayerMotor.new_state())])
	if _snaps.size() > 30:
		_snaps.pop_front()


func _draw(who: Seen, at: Vector3, yaw: float, motor: Dictionary) -> void:
	var hangs := SurfaceWalk.normal(motor)
	who.rig.update(DT, at + Vector3.UP * SurfaceWalk.RIDE * _size, hangs if hangs != Vector3.ZERO else Vector3.UP,
		PlayerMotor.aim_dir(yaw, 0.0), bool(motor["grounded"]), _size, SurfaceWalk.leaping(motor))


func _box(center: Vector3, size: Vector3, turn: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var still := StaticBody3D.new()
	still.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	still.add_child(shape)
	still.position = center
	still.rotation = turn
	add_child(still)
	return still


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
