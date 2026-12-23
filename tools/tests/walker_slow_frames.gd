extends Node
## The turret of a character with a rig (WalkerRig) when the game draws few frames a second: the gun keeps pointing where
## the player aims, kicks back and settles, and never leaves its socket. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/walker_slow_frames.gd

const DIR := "res://mods/core/models/spider_robot"
## Frames a second; 0: every frame takes a time of its own, from 5 to 90 ms.
const RATES := [120, 60, 30, 25, 20, 12, 0]
## Radians the gun may be off the aim once the view has stood still for a moment.
const OFF_MOST := 0.06
## Metres the muzzle may be from the middle of the body.
const REACH_MOST := 3.0

var _failed := 0
var _frames := 0


func _ready() -> void:
	Mods.load_all("server")
	var still := StaticBody3D.new()
	still.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	still.add_child(shape)
	still.position.y = -0.5
	add_child(still)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for rate: int in RATES:
		_play(rate)
	print("[test] walker_slow_frames: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Looks from place to place for a while, firing on every other one, and measures the gun at the end of each look.
func _play(rate: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var model := ModFiles.scene(DIR + ".glb").instantiate() as Node3D
	add_child(model)
	var rig := WalkerRig.make(model, {"first": "guns", "turrets": {"guns": DIR + "_turret_twin.glb",
		"rail": DIR + "_turret_rail.glb"}})
	var centre := Vector3.UP * SurfaceWalk.RIDE
	var off := 0.0
	var reach := 0.0
	var lost := 0
	for look in 24:
		var aim := PlayerMotor.aim_dir(rng.randf_range(-PI, PI), rng.randf_range(-0.3, 0.7))
		var fires := look % 2 == 1
		var left := 2.4
		var shot := 0.0
		while left > 0.0:
			var delta := 1.0 / rate if rate > 0 else rng.randf_range(0.005, 0.09)
			left -= delta
			shot -= delta
			if fires and left > 1.0 and shot <= 0.0:
				shot = 0.12
				rig.fire("guns", 0.55)
			rig.update(delta, centre, Vector3.UP, aim, true)
			var muzzle := rig.muzzle_transform(Vector3.ZERO)
			if not muzzle.is_finite() or not rig._mount.global_transform.is_finite():
				lost += 1
			else:
				reach = maxf(reach, muzzle.origin.distance_to(centre))
		var way := -rig.muzzle_transform(Vector3.ZERO).basis.z
		off = maxf(off, way.angle_to(aim) if way.is_finite() else PI)
	var what := "%d frames a second" % rate if rate > 0 else "uneven frames"
	_check("%s: the gun is there in every frame (gone in %d)" % [what, lost], lost == 0)
	_check("%s: it points where the player aims (off by %.3f)" % [what, off], off < OFF_MOST)
	_check("%s: its muzzle stays by the body (%.2f m at most)" % [what, reach], reach < REACH_MOST)
	model.free()


func _check(what: String, good: bool) -> void:
	print("  %s %s" % ["ok    " if good else "FAILED", what])
	if not good:
		_failed += 1
