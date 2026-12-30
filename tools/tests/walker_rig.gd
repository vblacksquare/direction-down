extends Node
## The legs of a character with a rig (WalkerRig), over the floor, up a wall, round its top and along a ceiling: a foot that
## is down stays where it is, reaches the ground and never leaves its leg behind; turrets change, point where the player
## aims and give their muzzles. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/walker_rig.gd [--dump=<file.json>]
##   --dump: also writes where every part of the model is, 60 times a second, for tools/blender/render_hex_motion.py.

const DT := NetConst.PHYS_DT
const BLOCKS := [
	# centre, size
	[Vector3(0.0, -0.5, 0.0), Vector3(120.0, 1.0, 120.0)],
	[Vector3(0.0, 1.6, -9.0), Vector3(9.0, 3.2, 6.0)],
	[Vector3(0.0, 2.5, -19.5), Vector3(9.0, 5.0, 1.0)],
	[Vector3(0.0, 5.5, -16.5), Vector3(9.0, 1.0, 7.0)],
	[Vector3(7.0, 0.12, 3.0), Vector3(1.2, 0.24, 1.2)],
	[Vector3(9.0, 0.2, 1.8), Vector3(1.4, 0.4, 1.0)],
	[Vector3(11.0, 0.15, 3.4), Vector3(1.0, 0.3, 1.6)],
]
## What the player does: [seconds, move, yaw, pitch, buttons, what else]. The view turns to yaw and pitch smoothly.
const SCRIPT := [
	[1.2, Vector2.ZERO, 0.0, 0.0, 0, "arrive"],
	[0.8, Vector2.ZERO, 0.9, 0.25, 0, ""],
	[0.6, Vector2.ZERO, 0.0, 0.0, 0, ""],
	[1.5, Vector2(0.0, -1.0), 0.0, 0.0, 0, ""],
	[0.9, Vector2(0.0, -1.0), 0.0, 0.0, 0, "guns"],
	[1.0, Vector2(0.0, -1.0), 0.0, 0.0, 0, ""],
	[0.5, Vector2.ZERO, 0.0, 0.0, 0, ""],
	[1.0, Vector2.ZERO, 0.0, 0.2, 0, "rail"],
	[3.6, Vector2(0.0, -1.0), 0.0, 0.0, 0, ""],
	[0.5, Vector2.ZERO, 0.0, 0.0, 0, ""],
	[0.1, Vector2.ZERO, 0.0, 0.0, NetConst.BTN_JUMP, ""],
	[1.0, Vector2.ZERO, 0.0, 0.0, 0, ""],
	[1.2, Vector2(1.0, 0.0), 0.0, 0.0, 0, ""],
	[0.9, Vector2.ZERO, 0.0, 0.0, 0, ""],
	[1.6, Vector2.ZERO, 0.0, 0.0, 0, "slam"],
	[1.0, Vector2.ZERO, 0.4, 0.1, 0, "spray"],
	[0.8, Vector2.ZERO, 0.0, 0.0, 0, "leap"],
	[0.8, Vector2.ZERO, 0.0, 0.0, 0, "die"],
	[2.6, Vector2.ZERO, 0.0, 0.0, 0, ""],
	[1.4, Vector2.ZERO, 0.0, 0.0, 0, "revive"],
]

var _body: CharacterBody3D
var _model: Node3D
var _rig: WalkerRig
var _state := {}
var _stats := {}
var _failed := 0
var _frames := 0
var _dump := {}
var _parts: Array[Node3D] = []


func _ready() -> void:
	Mods.load_all("server")
	for block: Array in BLOCKS:
		var still := StaticBody3D.new()
		still.collision_layer = 1
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = block[1]
		shape.shape = box
		still.add_child(shape)
		still.position = block[0]
		add_child(still)
	_body = CharacterBody3D.new()
	_body.collision_mask = 1
	_body.collision_layer = 2
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = SurfaceWalk.BODY_HEIGHT
	shape.shape = capsule
	shape.position.y = SurfaceWalk.RIDE
	_body.add_child(shape)
	add_child(_body)
	_body.position = Vector3(0.0, 0.0, 4.0)
	_state = PlayerMotor.new_state()
	_stats = StatBlock.compute({}, Content.innate_items())
	_stats["surface_walk"] = 1.0
	const DIR := "res://mods/core/models/spider_robot"
	_model = ModFiles.scene(DIR + ".glb").instantiate()
	add_child(_model)
	_rig = WalkerRig.make(_model, {"first": "guns", "turrets": {"guns": DIR + "_turret_twin.glb",
		"rail": DIR + "_turret_rail.glb", "mortar": DIR + "_turret_mortar.glb", "rotary": DIR + "_turret_rotary.glb"}})


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check("six legs", _rig.legs.size(), 6)
	_run()
	print("[test] walker_rig: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _run() -> void:
	var dump_to := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dump="):
			dump_to = arg.trim_prefix("--dump=")
	_parts.append_array(_model.find_children("*", "MeshInstance3D", true, false))
	_dump = {"fps": 60, "blocks": BLOCKS.map(func(b: Array) -> Array: return [_list(b[0]), _list(b[1])]), "frames": [], "shots": []}
	var yaw := 0.0
	var pitch := 0.0
	var slid := 0.0
	var slid_dead := 0.0
	var missed := 0.0
	var worst_at := 0.0
	var steps := 0
	var fewest := 6
	var hanging := 0
	var bad := 0
	var aim_off := 0.0
	var jerk := 0.0
	var seq := 0
	var now := 0.0
	var acted := 0.0
	var last_body := Vector3.ZERO
	var surfaces := {}
	for line: Array in SCRIPT:
		match line[5]:
			"arrive":
				_rig.arrive()
			"rail":
				_rig.fire("rail", 2.2, 0.25)
			"slam":
				_rig.slam("rotary")
			"spray":
				_rig.spin_for = 1.0
			"leap":
				SurfaceWalk.leap(_state, Vector3(-1.0, 0.35, 0.1).normalized(), 24.0, 0.4)
			"die":
				_rig.alive = false
			"revive":
				_rig.alive = true
		acted = now
		var shot := 0.0
		for i in roundi(float(line[0]) / DT):
			seq += 1
			now += DT
			yaw = lerp_angle(yaw, line[2], 0.12)
			pitch = lerpf(pitch, line[3], 0.12)
			if line[5] in ["guns", "spray"]:
				shot -= DT
				if shot <= 0.0:
					shot = 0.15 if line[5] == "guns" else 0.08
					_rig.fire("guns" if line[5] == "guns" else "rotary", 0.6)
			var move: Vector2 = line[1]
			PlayerMotor.step(_body, [seq, move.x, move.y, yaw, pitch, line[4], [], 0], _stats, _state, DT)
			var hangs := SurfaceWalk.normal(_state)
			surfaces[Vector3(hangs.round())] = true
			var before: Array = _rig.legs.map(func(l: WalkerRig.Leg) -> Array: return [l.planted, l.at])
			var aim := PlayerMotor.aim_dir(yaw, pitch)
			_rig.update(DT, _body.position + Vector3.UP * SurfaceWalk.RIDE, hangs if hangs != Vector3.ZERO else Vector3.UP, aim,
				_state.grounded, 1.0, SurfaceWalk.leaping(_state))
			var down := 0
			for k in 6:
				var leg := _rig.legs[k]
				down += 1 if leg.planted else 0
				if before[k][0] and leg.planted and seq > 1:
					if _rig.alive:
						slid = maxf(slid, leg.at.distance_to(before[k][1]))
					else:
						slid_dead = maxf(slid_dead, leg.at.distance_to(before[k][1]))
				if leg.planted and leg.held:
					steps += 1 if not before[k][0] else 0
					var off := _toes(leg).distance_to(leg.at)
					if off > missed:
						missed = off
						worst_at = now
					bad += 1 if off > 0.05 else 0
			if _state.grounded and _rig.alive:
				fewest = mini(fewest, down)
				hanging += 1 if down < 2 else 0
			var body: Vector3 = (_model.find_child("Body", true, false) as Node3D).global_position
			if now > 0.1:
				jerk = maxf(jerk, body.distance_to(last_body))
			last_body = body
			if seq % maxi(roundi(1.0 / (60.0 * DT)), 1) == 0 and dump_to != "":
				_dump.frames.append({"parts": _parts.map(_place_of), "at": _list(_body.position),
					"up": _list(SurfaceWalk.up(_state)), "act": line[5], "since": now - acted})
		if line[5] == "rail":
			# The turret's own node looks along -Z.
			var gun: Node3D = _rig._turrets[_rig._shown].gun
			aim_off = rad_to_deg((-gun.global_basis.z).normalized().angle_to(PlayerMotor.aim_dir(yaw, pitch)))
	_check("it was on the floor, walls and a ceiling", [surfaces.has(Vector3.ZERO), surfaces.has(Vector3.BACK),
		surfaces.has(Vector3.DOWN)], [true, true, true])
	_check("a foot that is down does not slide (m: %.4f)" % slid, slid < 0.0001, true)
	_check("... and under a dead one it gives way slowly (most in a frame, m: %.4f)" % slid_dead, slid_dead < 0.02, true)
	_check("it takes steps (%d)" % steps, steps > 100, true)
	_check("the toes are where the foot stands, all but some moments (worst %.2f m at %.2f s, %d frames)" % [missed, worst_at, bad],
		bad < 60, true)
	_check("it hardly ever has fewer than two feet down (fewest %d, frames %d)" % [fewest, hanging], hanging < 40, true)
	_check("the body goes without a jump (most in a frame, m: %.3f)" % jerk, jerk < 0.6, true)
	_check("the gun points where the player aims (degrees off: %.1f)" % aim_off, aim_off < 3.0, true)
	if dump_to != "":
		var names: Array = _parts.map(func(n: Node3D) -> String: return str(_model.get_path_to(n)))
		_dump["names"] = names
		var f := FileAccess.open(dump_to, FileAccess.WRITE)
		f.store_string(JSON.stringify(_dump))
		f.close()
		print("wrote %d frames to %s" % [_dump.frames.size(), dump_to])


## Where the drawn toes are: the end of the foot segment.
func _toes(leg: WalkerRig.Leg) -> Vector3:
	var in_foot := leg.bases[2].inverse() * (leg.home - _ankle(leg))
	return leg.foot.global_transform * in_foot


func _ankle(leg: WalkerRig.Leg) -> Vector3:
	return leg.home - leg.frames[2].y * leg.lengths.z


func _place_of(n: Node3D) -> Array:
	if not n.is_visible_in_tree():
		return []
	var t := n.global_transform
	return [_list(t.basis.x), _list(t.basis.y), _list(t.basis.z), _list(t.origin)].map(
		func(row: Array) -> Array: return row.map(func(v: float) -> float: return snappedf(v, 0.0001)))


func _list(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
