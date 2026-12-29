extends Node
## Toll's cloth: the robe, the torn edges of his mantle and of his sleeves (mods/core/toll.gd ROBE, RAGS). It stirs while
## he stands, flies out in a blow, swings on when he stops, stays out of his trunk and is not flung by a teleport. Exits
## with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/toll_rags.gd

const STEP := 1.0 / 60.0
## [seconds, how fast he goes ahead, what he does as it begins].
const WAY := [[1.0, 0.0, "settle"], [3.0, 0.0, "stand"], [1.5, 8.0, "run"], [0.7, 0.0, "stop"], [1.0, 0.0, "rest"],
	[0.7, 0.0, "toll_cut"], [1.0, 0.0, "after"], [0.4, 0.0, "teleport"]]
const Toll := preload("res://mods/core/toll.gd")

var _failed := 0
var _model: Node3D
var _sk: Skeleton3D
var _animator: PlayerAnimator
var _part := -1
var _left := 0.0
var _speed := 0.0
var _kinds: Dictionary = {}  # "robe", "mantle", "cuff" -> the last bones of its chains
var _held: Dictionary = {}  # last bone -> the bone of his body its chain hangs from
var _frames: Array = []  # [name of the part, {last bone: its end as its holder sees it}, the least way to his spine]


func _ready() -> void:
	Engine.max_fps = 0
	Mods.load_all("client")
	_model = Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Palette.PLAYER_NEON, 2.5), Models.path_of("toll"))
	add_child(_model)
	_sk = _model.find_children("*", "Skeleton3D", true, false)[0]
	_animator = PlayerAnimator.new(Models.animation_player(_model), "toll")
	_animator.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_sk.skeleton_updated.connect(_keep)  # the one moment the pose has the springs in it
	seed(1)
	_find_chains()


func _find_chains() -> void:
	var chains := 0
	for spec: Dictionary in Toll._swings():
		for first: String in spec.chains:
			var bone := _sk.find_bone(first)
			_check("the model has " + first, bone >= 0, true)
			if bone < 0:
				continue
			chains += 1
			var kind := first.get_slice("_", 0)
			var holder := _sk.get_bone_parent(bone)
			while _sk.get_bone_name(holder).get_slice("_", 0) == kind:
				holder = _sk.get_bone_parent(holder)
			while not _sk.get_bone_children(bone).is_empty():
				bone = _sk.get_bone_children(bone)[0]
			_kinds.get_or_add(kind, []).append(bone)
			_held[bone] = holder
	var there := 0
	for i in _sk.get_bone_count():
		var bone_name := _sk.get_bone_name(i)
		if bone_name.ends_with("_0") and bone_name.get_slice("_", 0) in Toll.RAGS:
			there += 1
	_check("every chain of rags swings", there, chains - Toll.ROBE.chains.size())


func _process(_delta: float) -> void:
	_left -= STEP
	if _left <= 0.0:
		_part += 1
		if _part == WAY.size():
			_finish()
			return
		_left += float(WAY[_part][0])
		if WAY[_part][2] == "toll_cut":
			_check("he can strike", _animator.play_action("toll_cut"), true)
		elif WAY[_part][2] == "teleport":
			_model.position += Vector3(30, 0, -20)
	_speed = move_toward(_speed, WAY[_part][1], 50.0 * STEP)
	_model.position.z -= _speed * STEP
	_animator.update(STEP, _model.position, -_model.basis.z, true)
	_animator.player.advance(STEP)
	_sk.advance(STEP)


func _keep() -> void:
	var ends := {}
	var nearest := INF
	var low := _sk.get_bone_global_pose(_sk.find_bone("spine")).origin
	var high := _sk.get_bone_global_pose(_sk.find_bone("neck")).origin
	for bone: int in _held:
		var end := _sk.get_bone_global_pose(bone) * Vector3(0, 0.07, 0)
		ends[bone] = _sk.get_bone_global_pose(_held[bone]).affine_inverse() * end
		if bone in _kinds.mantle:
			nearest = minf(nearest, end.distance_to(Geometry3D.get_closest_point_to_segment(end, low, high)))
	_frames.append([WAY[_part][2], ends, nearest])


## Metres a second the ends of a kind go against what they hang from, in one part of the way.
func _pace(kind: String, part: String) -> float:
	var sum := 0.0
	var count := 0
	for i in range(1, _frames.size()):
		if _frames[i][0] != part or _frames[i - 1][0] != part:
			continue
		for bone: int in _kinds[kind]:
			sum += (_frames[i][1][bone] as Vector3).distance_to(_frames[i - 1][1][bone]) / STEP
			count += 1
	return sum / maxi(count, 1)


func _finish() -> void:
	set_process(false)
	for kind: String in ["robe", "mantle", "cuff"]:
		var still := _pace(kind, "stand")
		_check("%s stirs while he stands" % kind, still > 0.15 and still < 1.0, true, still)
		_check("... more as he runs", _pace(kind, "run") > still * 2.0, true, _pace(kind, "run"))
		_check("... swings on as he stops", _pace(kind, "stop") > still * 1.4, true, _pace(kind, "stop"))
		_check("... and flies out in a blow", _pace(kind, "toll_cut") > 1.4, true, _pace(kind, "toll_cut"))
	var nearest := INF
	var flung := 0.0
	for i in range(1, _frames.size()):
		nearest = minf(nearest, _frames[i][2])
		if _frames[i][0] == "teleport" and _frames[i - 1][0] != "teleport":
			for k in range(i, i + 6):
				for bone: int in _held:
					flung = maxf(flung, (_frames[k][1][bone] as Vector3).distance_to(_frames[i - 1][1][bone]))
	# At a run it comes as near as 0.09 to 0.12 m, by the wind of the moment.
	_check("the mantle stays out of his trunk", nearest > 0.08, true, nearest)
	_check("a teleport does not fling the cloth", flung < 0.25, true, flung)
	print("[test] toll_rags: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, wanted: Variant, seen: Variant = null) -> void:
	if got != wanted:
		_failed += 1
		printerr("[test] FAILED %s: %s, not %s%s" % [what, got, wanted, "" if seen == null else " (%s)" % seen])
	elif OS.has_environment("VERBOSE"):
		print("[ok] %s %s" % [what, seen])
