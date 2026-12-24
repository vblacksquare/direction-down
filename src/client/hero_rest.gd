class_name HeroRest
extends RefCounted
## Client, looks only: a hero sitting out the way home (EndingShip), still and tired. A body of the game's bones is bent
## bone by bone: each is turned to point the way the pose names, in the model's space (it looks along -Z, its left is -X).
## A walker lies down on its folded legs (WalkerRig.rest). Any other body stands in its idle clip.

## The child that says which way a bone points; a bone without one points up.
const ALONG := {"hips": "spine", "spine": "chest", "chest": "neck", "neck": "head",
	"upper_arm.L": "forearm.L", "upper_arm.R": "forearm.R", "forearm.L": "hand.L", "forearm.R": "hand.R",
	"thigh.L": "shin.L", "thigh.R": "shin.R",
	"shin.L": "foot.L", "shin.R": "foot.R"}
## Helper bones of a body that turn part of the way with another: [helper, the bone it follows, how much].
const HELPERS: Array[Array] = [["elbow.L", "forearm.L", 0.5], ["elbow.R", "forearm.R", 0.5], ["wrist.L", "hand.L", 0.5],
	["wrist.R", "hand.R", 0.5], ["knee.L", "shin.L", 0.5], ["knee.R", "shin.R", 0.5], ["ankle.L", "foot.L", 0.5],
	["ankle.R", "foot.R", 0.5]]

## On the floor, knees drawn up, arms laid over them, the head down.
const SIT := {"height": 0.19, "bones": {
	"spine": Vector3(0.0, 0.97, -0.24), "chest": Vector3(0.0, 0.9, -0.44), "neck": Vector3(0.0, 0.78, -0.62),
	"head": Vector3(0.05, 0.72, -0.69),
	"thigh.L": Vector3(-0.16, 0.66, -0.73), "shin.L": Vector3(0.02, -0.92, -0.39), "foot.L": Vector3(-0.05, -0.3, -0.95),
	"thigh.R": Vector3(0.18, 0.62, -0.76), "shin.R": Vector3(-0.02, -0.9, -0.43), "foot.R": Vector3(0.08, -0.3, -0.95),
	"upper_arm.L": Vector3(-0.16, -0.66, -0.73), "forearm.L": Vector3(0.42, -0.02, -0.9), "hand.L": Vector3(0.5, -0.6, -0.6),
	"upper_arm.R": Vector3(0.2, -0.7, -0.69), "forearm.R": Vector3(-0.38, -0.08, -0.92), "hand.R": Vector3(-0.4, -0.7, -0.6)},
	"weapon": {"at": Vector3(-0.56, 0.04, -0.35), "yaw": -0.2}}
## One knee up, the other leg along the floor, leaning back on a hand, looking out.
const LEAN := {"height": 0.17, "bones": {
	"spine": Vector3(0.0, 0.98, 0.2), "chest": Vector3(0.0, 0.99, 0.12), "neck": Vector3(0.02, 0.96, -0.28),
	"head": Vector3(0.1, 0.94, -0.32),
	"thigh.L": Vector3(-0.12, 0.7, -0.7), "shin.L": Vector3(0.02, -0.95, -0.31), "foot.L": Vector3(-0.08, -0.3, -0.95),
	"thigh.R": Vector3(0.2, -0.08, -0.98), "shin.R": Vector3(0.05, -0.05, -1.0), "foot.R": Vector3(0.3, 0.5, -0.8),
	"upper_arm.R": Vector3(0.42, -0.74, 0.52), "forearm.R": Vector3(0.12, -0.99, 0.08), "hand.R": Vector3(0.3, -0.35, 0.88),
	"upper_arm.L": Vector3(-0.2, -0.6, -0.77), "forearm.L": Vector3(0.24, -0.18, -0.95), "hand.L": Vector3(0.1, -0.8, -0.6)},
	"weapon": {"at": Vector3(0.75, 0.04, -0.3), "yaw": 0.25}}
## On its feet, the weight gone out of the shoulders, the head down.
const STAND := {"height": 0.93, "bones": {
	"spine": Vector3(0.0, 0.99, -0.1), "chest": Vector3(0.0, 0.97, -0.24), "neck": Vector3(0.0, 0.86, -0.51),
	"head": Vector3(-0.08, 0.8, -0.6),
	"thigh.L": Vector3(-0.07, -1.0, -0.04), "shin.L": Vector3(-0.02, -1.0, 0.03),
	"thigh.R": Vector3(0.1, -0.99, -0.12), "shin.R": Vector3(0.02, -0.98, 0.18),
	"upper_arm.L": Vector3(-0.2, -0.98, -0.07), "forearm.L": Vector3(-0.1, -0.98, -0.16), "hand.L": Vector3(0.0, -1.0, -0.1),
	"upper_arm.R": Vector3(0.18, -0.98, -0.08), "forearm.R": Vector3(0.06, -0.98, -0.2), "hand.R": Vector3(0.0, -1.0, -0.1)},
	"weapon": {"at": Vector3(-0.42, 1.25, -0.12), "upright": true}}
## The mage does not sit: she kneels in the air a little over the floor, hands in her lap, the hood low.
const MAGE_KNEEL := {"height": 0.72, "bones": {
	"spine": Vector3(0.0, 0.98, -0.18), "chest": Vector3(0.0, 0.93, -0.36), "neck": Vector3(0.0, 0.8, -0.6),
	"head": Vector3(0.0, 0.7, -0.71),
	"thigh.L": Vector3(-0.08, -0.62, -0.78), "shin.L": Vector3(-0.02, -0.34, 0.94), "foot.L": Vector3(0.0, -0.2, 0.98),
	"thigh.R": Vector3(0.08, -0.7, -0.71), "shin.R": Vector3(0.02, -0.42, 0.91), "foot.R": Vector3(0.0, -0.3, 0.95),
	"upper_arm.L": Vector3(-0.2, -0.96, -0.2), "forearm.L": Vector3(0.3, -0.62, -0.72), "hand.L": Vector3(0.4, -0.5, -0.77),
	"upper_arm.R": Vector3(0.2, -0.96, -0.2), "forearm.R": Vector3(-0.3, -0.66, -0.69), "hand.R": Vector3(-0.4, -0.55, -0.73)},
	"float": 0.03}
## ... or she hangs upright clear of the deck and looks down, one knee drawn a little forward. Her back and arms are
## not named: they stay as her hover clip has them, the hands clasped behind her. A slumped back would tip them up.
const MAGE_HANG := {"height": 1.22, "clip": "hover", "bones": {
	"neck": Vector3(0.0, 0.83, -0.56), "head": Vector3(0.06, 0.74, -0.67),
	"thigh.L": Vector3(-0.03, -0.99, -0.12), "shin.L": Vector3(0.0, -0.96, 0.28), "foot.L": Vector3(0.0, -0.93, 0.37),
	"thigh.R": Vector3(0.03, -0.93, -0.36), "shin.R": Vector3(0.0, -0.85, 0.53), "foot.R": Vector3(0.0, -0.9, 0.44)},
	"float": 0.035}

## The bones' poses of the biped, one after another for heroes of one party so that no two sit alike.
const BIPED: Array[Dictionary] = [SIT, LEAN, STAND]
const MAGE: Array[Dictionary] = [MAGE_KNEEL, MAGE_HANG]
## Seconds into the clip (idle, or the pose's own) the rest of the body is taken at.
const CLIP_AT := 0.4
## Breathing: radians the chest moves by, and seconds of a breath.
const BREATH := 0.012
const BREATH_TIME := 4.6

var model: Node3D
var _skeleton: Skeleton3D
var _rig: WalkerRig
var _player: AnimationPlayer
var _pose: Dictionary = {}
var _chest := -1
var _chest_rest := Quaternion.IDENTITY
var _phase := 0.0


## `p_model`: a hero's model, already in the tree and standing on the floor at its parent's origin. `turn`: how many of
## the same build sat down before it. `rig`: CharacterDef.rig.
func _init(p_model: Node3D, rig: Dictionary, turn: int) -> void:
	model = p_model
	_phase = turn * 0.37
	_rig = WalkerRig.make(model, rig)
	if _rig:
		_rig.rest = 0.72
		var floor_y := (model.get_parent() as Node3D).global_position.y
		_rig.probe = func(from: Vector3, to: Vector3) -> Dictionary:
			if from.y >= floor_y and to.y <= floor_y:
				return {"position": from.lerp(to, (from.y - floor_y) / maxf(from.y - to.y, 0.001)), "normal": Vector3.UP}
			return {}
		return
	var found := model.find_children("*", "Skeleton3D", true, false)
	if not found.is_empty():
		_skeleton = found[0]
		if ALONG.keys().all(func(bone: String) -> bool: return _skeleton.find_bone(bone) >= 0):
			var choices := MAGE if _skeleton.find_bone("cloak_in_0.L") >= 0 else BIPED
			_pose = choices[turn % choices.size()]
	_player = Models.animation_player(model)
	if _player:
		var clip := str(_pose.get("clip", ""))  # the parts the pose does not name stay as this clip has them
		_player.play(clip if clip != "" and _player.has_animation(clip) else AnimStates.IDLE)
		_player.seek(CLIP_AT, true)
		_player.pause()
	if not _pose.is_empty():
		_bend(_pose)
		_chest = _skeleton.find_bone("chest")
		_chest_rest = _skeleton.get_bone_pose_rotation(_chest)


## Every frame: breathing, and a walker's legs finding the floor.
func advance(time: float, delta: float) -> void:
	if _rig:
		var at := (model.get_parent() as Node3D).global_transform
		_rig.update(delta, at.origin + Vector3.UP * SurfaceWalk.RIDE, Vector3.UP, -at.basis.z + Vector3.DOWN * 0.3, true)
		return
	var breath := sin((time / BREATH_TIME + _phase) * TAU)
	if _chest >= 0:
		_skeleton.set_bone_pose_rotation(_chest, _chest_rest * Quaternion(Vector3.RIGHT, breath * BREATH))
	if _pose.has("float"):
		model.position.y = float(_pose.height) - _hips_rest() + sin((time / 6.0 + _phase) * TAU) * float(_pose.float)


func _hips_rest() -> float:
	var hips := _skeleton.find_bone("hips")
	return _skeleton.get_bone_global_rest(hips).origin.y


func _bend(pose: Dictionary) -> void:
	# The skeleton's space against the model's.
	var to_model := Transform3D.IDENTITY
	var node: Node = _skeleton
	while node != model and node is Node3D:
		to_model = (node as Node3D).transform * to_model
		node = node.get_parent()
	var into := to_model.basis.inverse()
	for bone: String in ["hips", "spine", "chest", "neck", "head", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R",
			"forearm.R", "hand.R", "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]:
		var want: Variant = (pose.bones as Dictionary).get(bone)
		var i := _skeleton.find_bone(bone)
		if i >= 0 and want is Vector3:
			_point(i, _along(bone, i), (into * (want as Vector3)).normalized())
	for helper: Array in HELPERS:
		var i := _skeleton.find_bone(helper[0])
		var of := _skeleton.find_bone(helper[1])
		if i < 0 or of < 0:
			continue
		var turned := _skeleton.get_bone_pose_rotation(of) * _skeleton.get_bone_rest(of).basis.get_rotation_quaternion().inverse()
		var rest := _skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		_skeleton.set_bone_pose_rotation(i, Quaternion.IDENTITY.slerp(turned, float(helper[2])) * rest)
	model.position.y = float(pose.height) - _hips_rest()
	if pose.has("weapon"):
		_lay_weapon(pose.weapon, to_model)


## The way bone `i` points at rest, in its own space.
func _along(bone: String, i: int) -> Vector3:
	var next := _skeleton.find_bone(ALONG.get(bone, ""))
	if next >= 0:
		return _skeleton.get_bone_rest(next).origin.normalized()
	var rest := _skeleton.get_bone_global_rest(i)
	var parent := _skeleton.get_bone_parent(i)
	var way := Vector3.UP
	if bone.begins_with("hand"):
		way = (rest.origin - _skeleton.get_bone_global_rest(parent).origin).normalized()
	elif bone.begins_with("foot"):
		way = Vector3(0.0, -0.45, -0.9).normalized()
	return rest.basis.inverse() * way


func _point(i: int, along: Vector3, want: Vector3) -> void:
	var now := _skeleton.get_bone_global_pose(i).basis.orthonormalized()
	var turned := Basis(Quaternion((now * along).normalized(), want)) * now
	var parent := _skeleton.get_bone_parent(i)
	var above := _skeleton.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	_skeleton.set_bone_pose_rotation(i, (above.inverse() * turned).get_rotation_quaternion())


## The polearm is set down beside its owner, or stood up and leant on.
func _lay_weapon(how: Dictionary, to_model: Transform3D) -> void:
	var i := _skeleton.find_bone("polearm")
	if i < 0:
		return
	var rest := _skeleton.get_bone_global_rest(i)
	var basis := Basis(Vector3.UP, float(how.get("yaw", 0.0))) * (to_model.basis * rest.basis).orthonormalized()
	if how.get("upright", false):
		basis = Basis(Vector3.RIGHT, PI * 0.5) * (to_model.basis * rest.basis).orthonormalized()
	# Where the hips went down, the model came down with them: the place is named from the floor.
	var at := (how.at as Vector3) - Vector3(0.0, model.position.y, 0.0)
	var wanted := to_model.affine_inverse() * Transform3D(basis, at)
	var parent := _skeleton.get_bone_parent(i)
	_skeleton.set_bone_pose(i, _skeleton.get_bone_global_pose(parent).affine_inverse() * wanted)
