class_name GhostHand
extends Node3D
## A ghost hand by itself: the hero's right hand, glove and all, as a window into space, its forearm torn off into
## nothing. It opens and closes (set_curl) and takes hold of a polearm (hold). Made from the hero's model whoever it
## serves, so every character that throws has it.

const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]
const PARTS := ["ghost_arm", "grip", "steel", "belt"]
## Bigger than the hero's own, to be seen from behind him.
const SIZE := 1.45
## The forearm, by its share from the wrist to the elbow, is whole until the first and gone at the second.
const TORN := Vector2(0.1, 0.95)

## Spread all the way (curl -1), a finger this far beside the middle one (metres) turns away from it by so much.
const FAN := 1.6
const FAN_WIDTH := 0.04
## How far from pointing at its owner the forearm of a hand left on a polearm is turned (pass_over), radians.
const ASIDE := -1.3

static var _made: Dictionary = {}  # what prepare() took from the model; empty without one

var _sk: Skeleton3D
var _look: ShaderMaterial


## Takes the hand out of the hero's model, once. Slow enough to be felt in play: call it while loading.
static func prepare() -> bool:
	if not _made.is_empty():
		return true
	if not ResourceLoader.exists(Models.PLAYER):
		return false
	var root := (load(Models.PLAYER) as PackedScene).instantiate()
	var sk := root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var clips := Models.animation_player(root)
	if Models.is_hero(sk) and clips:
		_take(sk, clips.get_animation(AnimStates.IDLE))
	root.free()
	return not _made.is_empty()


static func _take(sk: Skeleton3D, stance: Animation) -> void:
	var bones: Array[String] = ["forearm.R", "hand.R"]
	for finger: String in FINGERS:
		for joint in range(1, 4):
			bones.append("%s.%02d.R" % [finger, joint])
	var mesh := _cut_out(sk, bones)
	if mesh == null:
		return
	var rests: Array[Transform3D] = []
	var fists: Array[Quaternion] = []
	for bone in bones:
		rests.append(sk.get_bone_global_rest(sk.find_bone(bone)))
		fists.append(_local(sk, stance, sk.find_bone(bone)).basis.get_rotation_quaternion())
	# The shaft in the closed hand, as the stance holds it, moved along itself until its origin is in the palm.
	var hand := _global(sk, stance, sk.find_bone("hand.R"))
	var shaft := rests[1] * hand.affine_inverse() * _global(sk, stance, sk.find_bone("polearm"))
	var palm := rests[1] * Vector3(0.0, CastLayer.PALM, 0.0)
	shaft = shaft.translated_local(Vector3(0.0, (shaft.affine_inverse() * palm).y, 0.0))
	_made = {"mesh": mesh, "bones": bones, "rests": rests, "fists": fists, "shaft": shaft}


## The triangles of the hero's mesh that hang on these bones, in one surface bound to them alone.
static func _cut_out(sk: Skeleton3D, bones: Array[String]) -> Mesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var on := PackedInt32Array()
	var weights := PackedFloat32Array()
	var index := PackedInt32Array()
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.mesh == null:
			continue
		var bone_of: Array[int] = []  # bind -> index in bones, -1
		for i in mi.skin.get_bind_count():
			var bone := String(mi.skin.get_bind_name(i))
			if bone == "" and mi.skin.get_bind_bone(i) >= 0:
				bone = sk.get_bone_name(mi.skin.get_bind_bone(i))
			bone_of.append(bones.find(bone))
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mat == null or mat.resource_name not in PARTS:
				continue
			Perf.read_back("ghost hand")
			var arrays := mi.mesh.surface_get_arrays(s)
			var from: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var facing: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var shares: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := binds.size() / from.size()
			var place := PackedInt32Array()
			place.resize(from.size())
			for v in from.size():
				var best := v * per
				for j in range(best + 1, (v + 1) * per):
					if shares[j] > shares[best]:
						best = j
				var bone := bone_of[binds[best]]
				place[v] = -1
				if bone >= 0:
					place[v] = vertices.size()
					vertices.append(from[v])
					normals.append(facing[v])
					on.append_array([bone, 0, 0, 0])
					weights.append_array([1.0, 0.0, 0.0, 0.0])
			var old: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t in range(0, old.size(), 3):
				if place[old[t]] >= 0 and place[old[t + 1]] >= 0 and place[old[t + 2]] >= 0:
					index.append_array([place[old[t]], place[old[t + 1]], place[old[t + 2]]])
	if index.is_empty():
		return null
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vertices
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_BONES] = on
	out[Mesh.ARRAY_WEIGHTS] = weights
	out[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return Models.with_rest_positions(mesh)


## A bone at the start of a clip, on its parent and in the skeleton's space.
static func _local(sk: Skeleton3D, anim: Animation, bone: int) -> Transform3D:
	var rest := sk.get_bone_rest(bone)
	var pos := rest.origin
	var rot := rest.basis.get_rotation_quaternion()
	for i in anim.get_track_count():
		if sk.find_bone(anim.track_get_path(i).get_concatenated_subnames()) != bone:
			continue
		if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			rot = anim.rotation_track_interpolate(i, 0.0)
		elif anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
			pos = anim.position_track_interpolate(i, 0.0)
	return Transform3D(Basis(rot), pos)


static func _global(sk: Skeleton3D, anim: Animation, bone: int) -> Transform3D:
	var out := Transform3D()
	while bone >= 0:
		out = _local(sk, anim, bone) * out
		bone = sk.get_bone_parent(bone)
	return out


func _init() -> void:
	top_level = true
	if not prepare():
		return
	var rests: Array[Transform3D] = _made.rests
	var bones: Array[String] = _made.bones
	_sk = Skeleton3D.new()
	add_child(_sk)
	var skin := Skin.new()
	for i in bones.size():
		_sk.add_bone(bones[i])
		# forearm > hand > the first joint of each finger > the next ones
		var parent := i - 1 if i < 2 or (i - 2) % 3 > 0 else 1
		if parent >= 0:
			_sk.set_bone_parent(i, parent)
		_sk.set_bone_rest(i, rests[parent].affine_inverse() * rests[i] if parent >= 0 else rests[i])
		skin.add_bind(i, rests[i].affine_inverse())
	_sk.reset_bone_poses()
	var wrist := rests[1].origin
	# As the hero's own arm at full mana, the sky centred on the palm.
	_look = Palette.ghost((_made.shaft as Transform3D).origin)
	_look.set_shader_parameter("presence", 1.0)
	_look.set_shader_parameter("torn_from", wrist.lerp(rests[0].origin, TORN.x))
	_look.set_shader_parameter("torn_to", wrist.lerp(rests[0].origin, TORN.y))
	var mi := MeshInstance3D.new()
	mi.mesh = _made.mesh
	mi.skin = skin
	mi.material_override = _look
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sk.add_child(mi)
	mi.skeleton = NodePath("..")
	set_curl(0.0)
	set_shown(0.0)


## 0: open; 1: closed round a shaft; below 0: spread wide.
func set_curl(curl: float) -> void:
	if _sk == null:
		return
	var fists: Array[Quaternion] = _made.fists
	for i in range(2, _sk.get_bone_count()):
		var open := _sk.get_bone_rest(i).basis.get_rotation_quaternion()
		var turned := open.slerp(fists[i], curl)
		if curl < 0.0 and (i - 2) % 3 == 0:
			turned = _fanned(i, -curl) * turned
		_sk.set_bone_pose_rotation(i, turned)


## The turn of a finger's first joint away from the middle finger, in the plane of the palm.
func _fanned(bone: int, spread: float) -> Quaternion:
	var rests: Array[Transform3D] = _made.rests
	var side: Vector3 = _made.shaft.basis.y.normalized()
	var down := rests[0].origin.direction_to(rests[1].origin)
	var normal := side.cross(down).normalized()
	var middle := rests[2 + 3 * FINGERS.find("middle")].origin
	var aside := clampf((rests[bone].origin - middle).dot(side) / FAN_WIDTH, -1.0, 1.0)
	return Quaternion((rests[1].basis.orthonormalized().inverse() * normal).normalized(), -aside * FAN * spread)


## 0: not there; 1: all of it.
func set_shown(shown: float) -> void:
	visible = shown > 0.01
	if _look:
		_look.set_shader_parameter("fade", clampf(shown, 0.0, 1.0))


func _turn_to_viewer() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera:
		turn_sky(camera.global_position)


## Turns the space inside it to whoever looks from `eye` (global), as it lies in the hero seen from behind.
func turn_sky(eye: Vector3) -> void:
	var way := eye - global_position
	if _look == null or Vector2(way.x, way.z).is_zero_approx():
		return
	var upright := Basis(Vector3.UP, atan2(way.x, way.z)).inverse()
	_look.set_shader_parameter("sky_turn", upright * global_basis.orthonormalized())


## How solid it is, 0 to 1: what is behind it shows through the less.
func set_presence(presence: float) -> void:
	if _look:
		_look.set_shader_parameter("presence", presence)


## Metres from the middle of the palm to the fingertips of the open hand, at the hero's own size.
static func reach() -> float:
	if not prepare():
		return 0.0
	var rests: Array[Transform3D] = _made.rests
	var palm: Vector3 = _made.shaft.origin
	var down := rests[0].origin.direction_to(rests[1].origin)
	var out := 0.0
	for rest in rests:
		out = maxf(out, (rest.origin - palm).dot(down))
	return out * 1.2  # the last joints' own length


## Hangs the hand in the air, fingers down and `scale_by` times the hero's own size, the middle of its fist at `at`.
func hang(at: Vector3, turn: float, scale_by: float) -> void:
	if _sk == null:
		return
	var rests: Array[Transform3D] = _made.rests
	var shaft: Transform3D = _made.shaft
	# From the hand's own space: up is to the elbow, x along what it would hold.
	var up := rests[1].origin.direction_to(rests[0].origin)
	var side := (shaft.basis.y - up * shaft.basis.y.dot(up)).normalized()
	var own := Transform3D(Basis(side, up, side.cross(up)), shaft.origin)
	global_transform = Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3.ONE * scale_by), at) \
			* own.affine_inverse()
	_turn_to_viewer()


## Puts the hand where it holds a polearm that is at `pole`, `along` metres from its origin toward the blade.
func hold(pole: Transform3D, along: float) -> void:
	if _sk == null:
		return
	global_transform = _holding(pole, along)
	_turn_to_viewer()


func _holding(pole: Transform3D, along: float, size: float = SIZE) -> Transform3D:
	return pole.orthonormalized().translated_local(Vector3(0.0, along, 0.0)) \
			* Transform3D(Basis().scaled(Vector3.ONE * size), Vector3.ZERO) * (_made.shaft as Transform3D).affine_inverse()


## On its way from the hero's own right hand, which is at `hand` (the bone, global), to a polearm it takes hold of
## (hold()): share 0 to 1. There it is `size` times the hero's own, and its torn forearm sticks out to the side for
## whoever looks from `owner`, a point in the world.
func pass_over(hand: Transform3D, pole: Transform3D, along: float, size: float, owner: Vector3, share: float) -> void:
	if _sk == null:
		return
	var rests: Array[Transform3D] = _made.rests
	var arm := (_made.shaft as Transform3D).basis.inverse() * (rests[0].origin - rests[1].origin)
	var way := pole.orthonormalized().affine_inverse() * owner
	var turned := pole.orthonormalized().rotated_local(Vector3.UP, atan2(way.x, way.z) - atan2(arm.x, arm.z) + ASIDE)
	var from := hand * rests[1].affine_inverse()
	var to := _holding(turned, along, size)
	var at := from.interpolate_with(to, share)
	# The model's origin is at the hero's feet: it is the palm that goes straight there, not that.
	var palm: Vector3 = _made.shaft.origin
	at.origin += (from * palm).lerp(to * palm, share) - at * palm
	global_transform = at
	_turn_to_viewer()
