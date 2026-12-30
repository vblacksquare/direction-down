extends Node
## How the mage moves: her clips, the lean, the casts laid over the flight and the swinging cloak together, as a match
## shows them. She is taken through a flight, step by step, and what must hold is checked: she leans the way she goes, a
## cast does not stop her legs, the cloak lags behind and stays out of her. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ruda_motion.gd
## --dump=<file.json> writes every bone of every frame, for tools/blender/render_ruda.py --motion.
## --clips=<file.glb> plays the clips of that file instead of the model's own: new ones can be seen without importing.

const STEP := 1.0 / 60.0
## [seconds, velocity in her own directions (right, up, -forward), yaw she turns to, radians, what she does as it begins,
## how fast she turns if not at once].
const FLIGHT := [
	[1.2, Vector3.ZERO, 0.0, "ground"],
	[0.7, Vector3(0, 6, 0), 0.0, "up"],
	[0.9, Vector3.ZERO, 0.0, "hover"],
	[0.7, Vector3.ZERO, 0.0, "ruda_cast"],
	[6.6, Vector3(0, 0, -6), 0.0, "fly"],
	[0.7, Vector3(0, 0, -6), 0.0, "ruda_cast"],
	[1.1, Vector3(0, 0, -6), 0.0, "ruda_call"],
	[0.9, Vector3.ZERO, 0.0, "stop"],
	[1.0, Vector3(6, 0, 0), 0.0, "right"],
	[1.0, Vector3(-6, 0, 0), 0.0, "left"],
	[1.2, Vector3(0, 0, 6), 0.0, "back"],
	[0.8, Vector3(0, 0, 6), 0.0, "ruda_channel"],
	[0.8, Vector3.ZERO, 2.4, "turn"],
	[1.3, Vector3(0, 0, -6), 0.0, "bank", 2.2],
	[0.6, Vector3.ZERO, 2.4, "turn_back"],
	[0.8, Vector3.ZERO, 2.4, "hurt"],
	[1.8, Vector3.ZERO, 2.4, "ruda_burst"],
	[0.8, Vector3(0, -8, 0), 2.4, "down"],
	[1.0, Vector3.ZERO, 2.4, "land"],
	[1.0, Vector3.ZERO, 2.4, "ruda_call"],
	[1.0, Vector3(0, 0, -5), 2.4, "glide"],
	[0.7, Vector3.ZERO, 2.4, "rest"],
	[5.0, Vector3.ZERO, 2.4, "death"],
	[1.6, Vector3.ZERO, 2.4, "revive"],
	[1.6, Vector3(0, 18, 0), 2.4, "soar"],
	[0.8, Vector3.ZERO, 2.4, "poise"],
	[1.1, Vector3(0, -30, 0), 2.4, "plunge"],  # as a stun drops her from high up
	[0.6, Vector3.ZERO, 2.4, "poise"],
	[0.5, Vector3.ZERO, 2.4, "teleport"],
	[1.2, Vector3(0, 12, 0), 2.4, "ascend"],
	[5.6, Vector3(0, -16, 0), 2.4, "death_in_air"],
	[1.6, Vector3.ZERO, 2.4, "revive_again"],
]
## Steady flight: how far a knee or a foot may be from the middle of her hips as seen from behind, and how much each foot
## and the reaching hand move against the chest in any second of it at the least, metres.
const SIDEWAYS := 0.15
const ALIVE := 0.03
const HARD := 30.0  # metres a second she gains in a second, as PlayerMotor has it
const RudaDef := preload("res://mods/core/ruda.gd")
## What the cloak stays out of: from a bone to a bone, and how thick she is there (ruda.gd CLOAK).
const LIMBS := [["hips", "spine", 0.11], ["thigh.R", "shin.R", 0.085], ["thigh.L", "shin.L", 0.085], ["shin.R", "foot.R", 0.06],
	["shin.L", "foot.L", 0.06]]

var _failed := 0
var _model: Node3D
var _sk: Skeleton3D
var _animator: PlayerAnimator
var _part := -1
var _left := 0.0
var _time := 0.0
var _velocity := Vector3.ZERO
var _yaw := 0.0
var _grounded := true
var _frames: Array = []
var _parts: Array = []  # [name, first frame]
var _lights: Array[Vector2] = []  # of every frame: how far she flares, how much of her light is left
var _leans: Array[Vector2] = []  # of every frame: what the lean holds of her, radians
var _flinching: Array[bool] = []


func _ready() -> void:
	Engine.max_fps = 0
	Mods.load_all("client")
	_model = Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Palette.PLAYER_NEON, 2.5), Models.path_of("ruda"))
	add_child(_model)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--clips="):
			_take_clips(a.trim_prefix("--clips="))
	_sk = _model.find_children("*", "Skeleton3D", true, false)[0]
	_animator = PlayerAnimator.new(Models.animation_player(_model), "ruda")
	# Every frame is a step of the same length, however fast the computer draws them.
	_animator.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_sk.skeleton_updated.connect(_keep)
	seed(1)  # the same one of her two casts comes first every time


func _process(_delta: float) -> void:
	_left -= STEP
	if _left <= 0.0:
		_part += 1
		if _part == FLIGHT.size():
			_finish()
			return
		_left += float(FLIGHT[_part][0])
		_parts.append([FLIGHT[_part][3], _frames.size()])
		_begin(FLIGHT[_part][3])
	var part: Array = FLIGHT[_part]
	if part[3] == "ruda_channel" and (_frames.size() - int(_parts[_part][1])) % 6 == 5:
		_animator.play_action("ruda_channel")  # every pulse of the beam plays it again
	_yaw = rotate_toward(_yaw, part[2], (part[4] if part.size() > 4 else 9.0) * STEP)
	_velocity = _velocity.move_toward(Basis(Vector3.UP, _yaw) * (part[1] as Vector3), HARD * STEP)
	_model.position += _velocity * STEP
	if _model.position.y <= 0.0:
		_model.position.y = 0.0
		_velocity.y = maxf(_velocity.y, 0.0)
	_grounded = _model.position.y <= 0.0 and _velocity.y <= 0.0
	_model.basis = Basis(Vector3.UP, _yaw)
	_time += STEP
	_animator.update(STEP, _model.position, -_model.basis.z, _grounded, "", false, "fly")
	_animator.player.advance(STEP)
	_sk.advance(STEP)


func _take_clips(path: String) -> void:
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	_check("the file of clips opens", gltf.append_from_file(path, state), OK)
	var scene := gltf.generate_scene(state)
	var from: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var to := Models.animation_player(_model)
	var library := to.get_animation_library("")
	for clip in from.get_animation_list():
		if library.has_animation(clip):
			library.remove_animation(clip)
		library.add_animation(clip, from.get_animation(clip).duplicate())
	scene.free()


func _begin(what: String) -> void:
	if what.begins_with("ruda_"):
		_check("she can " + what, _animator.play_action(what), true)
	elif what == "hurt":
		_animator.hurt(1.0)
	elif what.begins_with("death"):
		_animator.die()
	elif what.begins_with("revive"):
		_animator.revive()
	elif what == "teleport":
		_model.position += Vector3(25, 0, -10)


## She leans the way she goes, her legs trail behind, and she comes back to upright.
func _check_carriage() -> void:
	var level := _lean(_end("hover"))
	var fly := _lean(_end("fly")) - level
	_check("she leans into the flight", fly.y > 25.0, true, fly)
	_check("her legs trail behind", _legs_back(_end("fly")) > 30.0, true, _legs_back(_end("fly")))
	_check_long_flight()
	for side: Array in [["right", 1.0], ["left", -1.0]]:
		var way := _lean(_end(side[0])) - level
		_check("she leans to the " + str(side[0]), way.x * float(side[1]) > 14.0, true, way)
	var back := _lean(_end("back")) - level
	_check("she leans back when she backs off", back.y < -10.0, true, back)
	# Over the turn itself: at any one frame of it the long flight's own sway is as big as the bank.
	var bank := Vector2.ZERO
	var turning := _index("bank")
	for i in range(_first(turning) + 20, _first(turning) + 60):
		bank += (_lean(i) - level) / 40.0
	_check("she banks into a right turn", bank.x > 5.0, true, bank)
	# The lean itself: her torso arches back as she stops, and each clip holds it in a way of its own.
	for part: String in ["stop", "land", "rest", "revive"]:
		var left := rad_to_deg(_leans[_end(part)].length())
		_check("she is upright again after: " + part, left < 4.0, true, left)


## Flying on, which the camera behind her shows most of the time: the legs trail along the way she goes, neither knee nor
## foot stuck out to a side, and in no second of it does she hang frozen.
func _check_long_flight() -> void:
	var fly := _index("fly")
	var from := _first(fly) + 60  # by then the springs are where the flight holds them
	var aside := 0.0
	for i in range(from, _last(fly) + 1):
		for limb: String in ["shin.R", "foot.R", "shin.L", "foot.L"]:
			aside = maxf(aside, absf(_at(i, limb).x - _at(i, "hips").x))
	_check("from behind her legs stay under her hips", aside < SIDEWAYS, true, aside)
	var least := {"foot.R": INF, "foot.L": INF, "hand.R": INF}
	for start in range(from, _last(fly) - 58, 15):
		for limb: String in least:
			var moved := 0.0
			for i in range(start + 1, start + 60):
				moved = maxf(moved, (_at(i, limb) - _at(i, "chest")).distance_to(_at(start, limb) - _at(start, "chest")))
			least[limb] = minf(least[limb], moved)
	for limb: String in least:
		_check("a long flight moves every second: " + limb, float(least[limb]) > ALIVE, true, least[limb])


## The hand is where the spell leaves it when it leaves it, and the legs fly on.
func _check_spells() -> void:
	var before := {"ruda_cast": RudaDef.RELEASE, "ruda_channel": 0.6}
	for part in _parts.size():
		var what: String = _parts[part][0]
		if before.has(what):
			var i := _first(part) + roundi(float(before[what]) * 60.0)
			var ahead := maxf(-(_at(i, "hand.L") - _at(i, "chest")).z, -(_at(i, "hand.R") - _at(i, "chest")).z)
			_check("%s (%d): a hand is thrown forward as the spell leaves" % [what, part], ahead > 0.3, true, ahead)
	# She has two ways to call the fire, by turns, and both throw her wide open: one of them a hand over the hood.
	var ways: Array[String] = []
	for part in _parts.size():
		if _parts[part][0] == "ruda_call":
			var i := _first(part) + roundi(RudaDef.FIRE_AT * 60.0)
			var wide := _at(i, "hand.L").distance_to(_at(i, "hand.R"))
			_check("her arms are thrown wide as the fire goes out (%d)" % part, wide > 0.85, true, wide)
			ways.append("over" if maxf(_at(i, "hand.L").y, _at(i, "hand.R").y) - _at(i, "neck").y > 0.15 else "wide")
	ways.sort()
	_check("... by turns with a hand over her head and without", ways, ["over", "wide"])
	# The sea: both arms dragged up, held, and dropped with all of her as it opens, one arm trailing above the fall.
	var burst := _first(_index("ruda_burst"))
	var up := burst + roundi((RudaDef.BURST_AT - 0.06) * 60.0)
	var high := minf(_at(up, "hand.L").y, _at(up, "hand.R").y) - _at(up, "neck").y
	_check("both arms are up before the sea opens", high > 0.0, true, high)
	var open := burst + roundi((RudaDef.BURST_AT + 0.08) * 60.0)
	var down := minf(_at(open, "hand.L").y, _at(open, "hand.R").y) - _at(open, "neck").y
	var apart := _at(open, "hand.L").distance_to(_at(open, "hand.R"))
	_check("... and one is thrown down and wide as it does", down < -0.2 and apart > 0.85, true, Vector2(down, apart))
	var held := _index("ruda_channel")
	var drift := 0.0
	for i in range(_first(held) + 20, _last(held)):
		drift = maxf(drift, (_at(i, "hand.R") - _at(i, "chest")).distance_to(_at(i - 1, "hand.R") - _at(i - 1, "chest")))
	_check("held, the beam's hand stays out and does not start over", drift < 0.05, true, drift)
	var bow := _end("ruda_channel")
	var apart_ahead := (_at(bow, "hand.L") - _at(bow, "hand.R")).z
	_check("the left hand is drawn back from the beam, to her hood",
			apart_ahead > 0.3 and _at(bow, "hand.L").distance_to(_at(bow, "head")) < 0.4, true,
			Vector2(apart_ahead, _at(bow, "hand.L").distance_to(_at(bow, "head"))))
	var most_drawn := 0.0
	for i in range(_first(_index("ruda_call", _end("land"))), _last(_index("ruda_call", _end("land")))):
		most_drawn = maxf(most_drawn, absf(_knee(i, "L") - _knee(_end("land"), "L")))
	_check("where she stays, her legs join in", most_drawn > 30.0, true, most_drawn)
	# Flying on, her knee folds and straightens of itself: a cast may not take it out of that range.
	var folds := Vector2(INF, -INF)
	for i in range(_first(_index("fly")) + 60, _end("fly") + 1):
		folds = Vector2(minf(folds.x, _knee(i)), maxf(folds.y, _knee(i)))
	for part in [_index("fly") + 1, _index("ruda_call")]:  # the casts in the middle of the flight
		var least_back := INF
		var most_bent := 0.0
		for i in range(_first(part), _last(part)):
			least_back = minf(least_back, _legs_back(i))
			most_bent = maxf(most_bent, maxf(folds.x - _knee(i), _knee(i) - folds.y))
		_check("%s in flight leaves her legs flying" % _parts[part][0], least_back > 18.0 and most_bent < 12.0, true,
				Vector2(least_back, most_bent))


## The cloak lags behind, lives in the wind and stays out of her and of the ground.
func _check_cloak() -> void:
	var tips := func(i: int) -> Vector3:
		return (_at(i, "cloak_in_3.R") + _at(i, "cloak_in_3.L")) * 0.5 - _at(i, "chest")
	_check("the cloak streams behind her", tips.call(_end("fly")).z > 0.5, true, tips.call(_end("fly")))
	for side: Array in [["right", -1.0], ["left", 1.0]]:
		var way: Vector3 = tips.call(_end(side[0]))
		_check("the cloak lags as she goes " + str(side[0]), way.x * float(side[1]) > 0.35, true, way)
	var most := -INF
	var least := INF
	for i in range(_first(_index("bank")) + 40, _last(_index("bank"))):
		most = maxf(most, _at(i, "cloak_in_3.R").y)
		least = minf(least, _at(i, "cloak_in_3.R").y)
	_check("the cloak waves in the wind", most - least > 0.06, true, most - least)
	var inside := 0
	var deepest := 0.0
	var lowest := INF
	for i in _frames.size():
		var gap := INF
		for bone in _sk.get_bone_count():
			var bone_name := _sk.get_bone_name(bone)
			# (The first two bones of a chain are where it hangs on her: her back takes them where it goes.)
			if not bone_name.begins_with("cloak") or "_0." in bone_name or "_1." in bone_name:
				continue
			var at := _at(i, bone_name)
			lowest = minf(lowest, (_frames[i][0] as Transform3D * at).y)
			for limb: Array in LIMBS:
				var near := Geometry3D.get_closest_point_to_segment(at, _at(i, limb[0]), _at(i, limb[1]))
				gap = minf(gap, at.distance_to(near) - float(limb[2]))
		deepest = minf(deepest, gap)
		inside += 1 if gap < -0.02 else 0
	_check("the cloak stays out of her", inside < _frames.size() / 50, true, "%d frames, %.3f m deep" % [inside, deepest])
	_check("the cloak stays out of the ground", lowest > -0.02, true, lowest)


## A blow turns her face and her shoulders from it, briefly, and her arms follow late.
func _check_flinch() -> void:
	var from := _first(_index("hurt")) - 1
	var turned := 0.0
	var early := 0.0
	var later := 0.0
	for i in range(from + 1, from + 30):
		if i < from + 22:
			turned = maxf(turned, rad_to_deg(_turn_of(i, "head").angle_to(_turn_of(from, "head"))))
		for side: String in [".R", ".L"]:
			var moved := (_at(i, "hand" + side) - _at(i, "chest")).distance_to(_at(from, "hand" + side) - _at(from, "chest"))
			if i < from + 4:
				early = maxf(early, moved)
			else:
				later = maxf(later, moved)
	_check("a blow turns her head", turned > 25.0, true, turned)
	_check("... and her arms follow it late", later > 0.1 and early < later * 0.6, true, Vector2(early, later))
	_check("... and the flinch is over in a third of a second", _flinching[from + 30], false)


func _turn_of(i: int, bone_name: String) -> Quaternion:
	return (_frames[i][1][_sk.find_bone(bone_name)] as Transform3D).basis.get_rotation_quaternion()


## However fast she drops, the cloak stays behind her shoulders, never over the hood; a teleport does not fling it.
func _check_drop() -> void:
	var tips := ["cloak_in_3.R", "cloak_in_3.L", "cloak_out_3.R", "cloak_out_3.L"]
	var highest := -INF
	for i in range(_first(_index("plunge")), _last(_index("plunge") + 1)):
		for tip: String in tips:
			highest = maxf(highest, _at(i, tip).y - _at(i, "chest").y)
	_check("the cloak does not fly over her head in a drop", highest < 0.0, true, highest)
	var at := _first(_index("teleport"))
	var flung := 0.0
	for i in range(at, at + 6):
		for tip: String in tips:
			flung = maxf(flung, _at(i, tip).distance_to(_at(at - 1, tip)))
	_check("a teleport does not fling the cloak", flung < 0.25, true, flung)


## Nothing jumps, nothing sinks.
func _check_body() -> void:
	var fastest := 0.0
	var who := ""
	var lowest := INF
	for i in range(1, _frames.size()):
		for bone in _sk.get_bone_count():
			var now: Vector3 = (_frames[i][1][bone] as Transform3D).origin
			var step := now.distance_to((_frames[i - 1][1][bone] as Transform3D).origin)
			if step > fastest:
				fastest = step
				who = "%s, %.2f s" % [_sk.get_bone_name(bone), i / 60.0]
			if _sk.get_bone_name(bone) != "root":
				lowest = minf(lowest, (_frames[i][0] as Transform3D * now).y)
	_check("nothing jumps", fastest < 0.6, true, "%.2f m in a frame: %s" % [fastest, who])
	_check("nothing sinks into the ground", lowest > -0.03, true, lowest)
	_check("she is up again", _at(_end("revive"), "head").y > 1.4, true, _at(_end("revive"), "head"))


## Dead she sits on the ground, the knees drawn up and the head on them, and her light goes out little by little. Killed
## in the air she falls first, and all of that comes on the ground.
func _check_death() -> void:
	for how: String in ["death", "death_in_air"]:
		var from := _first(_index(how))
		var down := from
		while _at(down, "hips").y + (_frames[down][0] as Transform3D).origin.y > 0.25 and down < _end(how):
			down += 1
		_check("%s: she comes down on her seat" % how, down < _end(how) and _frames[down][0].origin.y < 0.05, true, (down - from) / 60.0)
		var last := _end(how)
		var knees := (_at(last, "shin.R") + _at(last, "shin.L")) * 0.5
		_check("... and sits with her knees drawn up", [_at(last, "hips").y < 0.2, knees.y > 0.33], [true, true], [_at(last, "hips"), knees])
		_check("... her head on them", _at(last, "head").distance_to(knees) < 0.25, true, _at(last, "head"))
		_check("... one hand on the ground", _at(last, "hand.R").y < 0.12, true, _at(last, "hand.R"))
		_check("... her light still there as she sits down", _lights[down].y > 0.6, true, _lights[down].y)
		_check("... and gone in the end", _lights[last].y, 0.0)
	var falling := _first(_index("death_in_air")) + 20
	_check("in the air she only falls", (_at(falling, "hand.R").y > _at(falling, "chest").y), true, _at(falling, "hand.R"))
	_check("alive again she glows", _lights[_end("revive_again")].y > 0.9, true, _lights[_end("revive_again")].y)


## The top of her cloak is no spring's: every clip says where it is. A bone that rests all through a clip loses its
## track on import, and keeps what the clip before left in it.
func _check_tracks() -> void:
	var clips := Models.animation_player(_model)
	var lost: Array[String] = []
	for clip in clips.get_animation_library("").get_animation_list():
		if clip == &"RESET":
			continue
		var held: Array[String] = []
		var animation := clips.get_animation_library("").get_animation(clip)
		for t in animation.get_track_count():
			if animation.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				held.append(animation.track_get_path(t).get_concatenated_subnames())
		for bone: String in ["cloak_in_0.R", "cloak_out_0.R", "cloak_in_0.L", "cloak_out_0.L"]:
			if bone not in held:
				lost.append("%s in %s" % [bone, clip])
	_check("every clip places the top of her cloak", lost.is_empty(), true, lost.slice(0, 6))


## Where a bone is in the model, in frame i.
func _at(i: int, bone_name: String) -> Vector3:
	return (_frames[i][1][_sk.find_bone(bone_name)] as Transform3D).origin


## How far the torso leans in frame i, degrees: x to the right, y forward.
func _lean(i: int) -> Vector2:
	var up := _at(i, "neck") - _at(i, "hips")
	return Vector2(rad_to_deg(atan2(up.x, up.y)), rad_to_deg(atan2(-up.z, up.y)))


## How far back the legs hang from plumb in frame i, degrees.
func _legs_back(i: int) -> float:
	var down := (_at(i, "foot.L") + _at(i, "foot.R")) * 0.5 - _at(i, "hips")
	return rad_to_deg(atan2(down.z, -down.y))


## How far a knee is bent in frame i, degrees.
func _knee(i: int, side: String = "R") -> float:
	return rad_to_deg((_at(i, "shin." + side) - _at(i, "thigh." + side)).angle_to(_at(i, "foot." + side) - _at(i, "shin." + side)))


## The first part of that name, or the first one after the frame `after`.
func _index(part: String, after: int = -1) -> int:
	return _parts.find_custom(func(p: Array) -> bool: return p[0] == part and int(p[1]) > after)


func _first(part: int) -> int:
	return _parts[part][1]


func _last(part: int) -> int:
	return (_parts[part + 1][1] if part + 1 < _parts.size() else _frames.size()) - 1


## The last frame of the first part of that name.
func _end(part: String) -> int:
	return _last(_index(part))


## The skeleton as it is drawn, after every layer and the springs.
func _keep() -> void:
	if _part < 0 or _part >= FLIGHT.size():
		return
	var pose: Array[Transform3D] = []
	for bone in _sk.get_bone_count():
		pose.append(_sk.get_bone_global_pose(bone))
	_frames.append([_model.global_transform, pose])
	_lights.append(_light())
	_leans.append(_animator._drift.leaning())
	_flinching.append(_animator._flinch.playing())


func _light() -> Vector2:
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("painted"):
			var flare: Variant = mi.get_instance_shader_parameter("flare")
			var left: Variant = mi.get_instance_shader_parameter("glow_left")
			return Vector2(flare if flare != null else 0.0, left if left != null else 1.0)
	return Vector2(-1.0, -1.0)


## Her surfaces are in the game's cel shading with her own pictures; her light flares up with a spell and goes out with her.
func _check_light() -> void:
	var known: Array = Palette.TOON_TEXTURED.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name)
	_check("what a character may set are uniforms", CharacterDef.SURFACE_KEYS.filter(func(k: String) -> bool: return k not in known), [])
	var seen := {}
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as ShaderMaterial
			if mat and mat.shader == Palette.TOON_TEXTURED:
				seen[mat.resource_name] = ["albedo_texture", "normal_texture", "orm_texture", "glow_texture"].all(
					func(key: String) -> bool: return mat.get_shader_parameter(key) is Texture2D)
				var hand: Vector3 = mat.get_shader_parameter("hand")
				_check("the flare is hottest in her hand", hand.distance_to(_sk.get_bone_global_rest(_sk.find_bone("hand.R")).origin) < 0.2,
						true, hand)
				_check("the shader knows where a point of her is at rest", (mi.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_CUSTOM0) != 0, true)
	_check("steel and cloth are cel shaded with their pictures", seen, {"ruda_steel": true, "ruda_cloth": true})
	for spell: String in ["ruda_cast", "ruda_call", "ruda_channel", "ruda_burst"]:
		var at := _first(_index(spell)) + 12
		_check("she flares up for " + spell, _lights[at], Vector2.ONE)
	_check("... and it dies down", [_lights[_end("fly")].x, _lights[_end("stop")].x], [0.0, 0.0])
	_check("her light goes out in death and comes back", [_lights[_end("death")], _lights[_end("revive")]],
			[Vector2.ZERO, Vector2(0.0, 1.0)])


## In the menu she shows her own spells, and what an item lets her throw leaves her own hand.
func _check_menu() -> void:
	var stage := MenuStage.new()
	add_child(stage)
	stage.show_model(Models.path_of("ruda"), {}, "ruda")
	for ability: String in ["ignition", "artery"]:
		stage.preview("cast", ability)
		_check("the menu shows her " + ability, stage.animator._over.playing(), true)
		stage.animator._over.stop()
	_check("a bolt of an item's is cast", stage.animator.cast() and stage.animator._over.playing(), true)
	var from: Array[Vector3] = []
	stage.animator.cast_released.connect(func(hand: Vector3) -> void: from.append(hand))
	for i in 20:
		stage.animator.update(STEP, Vector3.ZERO, Vector3.FORWARD, true)
	_check("... and leaves her hand", from.size() == 1 and from[0].y > 0.5, true, from)
	stage.preview("heavy", "blood_sea")
	_check("the menu shows her burst", stage.animator.player.current_animation, "mod/ruda_burst")
	stage.show_model(Models.path_of("ruda"), {}, "ruda")
	stage.preview("heavy")
	_check("she takes the choice with a burst", stage.animator.player.current_animation, "mod/ruda_burst")
	stage.show_model(Models.PLAYER)
	stage.show_model(Models.path_of("ruda"), {}, "ruda")
	stage.stance(true)
	for i in 90:
		stage.animator.update(STEP, Vector3.ZERO, Vector3.FORWARD, true)
		stage.animator.player.advance(STEP)
		stage.stance(true)  # as the lobby says it again with every change
	var player := stage.animator.player
	_check("ready, she breathes on instead of freezing", [str(player.current_animation), player.speed_scale], ["ready", 1.0])
	stage.free()
	_check_way_home()


## Aboard at the end of a run the second of her kind hangs clear of the deck, at rest.
func _check_way_home() -> void:
	var deck := Node3D.new()
	add_child(deck)
	var model := Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Color.WHITE), Models.path_of("ruda"))
	deck.add_child(model)
	var rest := HeroRest.new(model, {}, 1)
	rest.advance(0.0, STEP)
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	sk.force_update_all_bone_transforms()
	var at := func(bone: String) -> Vector3:
		return deck.to_local(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin)
	for side: String in [".L", ".R"]:
		var hand: Vector3 = at.call("hand" + side)
		var elbow: Vector3 = at.call("forearm" + side)
		_check("on the way home her %s hand is under the hood" % side, hand.y < (at.call("head") as Vector3).y - 0.1, true, hand)
		_check("... and its elbow under the shoulder", elbow.y < at.call("upper_arm" + side).y - 0.08, true, elbow)
		_check("... and that foot clear of the deck", at.call("foot" + side).y > 0.15, true, at.call("foot" + side))
	deck.free()


func _finish() -> void:
	set_process(false)
	_sk.skeleton_updated.disconnect(_keep)
	print("[test] ruda_motion: %d frames" % _frames.size())
	_check_carriage()
	_check_spells()
	_check_cloak()
	_check_drop()
	_check_flinch()
	_check_body()
	_check_death()
	_check_tracks()
	_check_light()
	_check_menu()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dump="):
			_dump(a.trim_prefix("--dump="))
	print("[test] ruda_motion: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _dump(path: String) -> void:
	var names: Array[String] = []
	for bone in _sk.get_bone_count():
		names.append(_sk.get_bone_name(bone))
	var frames: Array = []
	for f: Array in _frames:
		frames.append([_flat(f[0]), (f[1] as Array).map(_flat)])
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify({"bones": names, "parts": _parts, "frames": frames}))


## A transform as twelve numbers: its three columns and the origin.
static func _flat(t: Transform3D) -> Array:
	var out: Array = []
	for v: Vector3 in [t.basis.x, t.basis.y, t.basis.z, t.origin]:
		for k in 3:
			out.append(snappedf(v[k], 0.00001))
	return out


func _check(what: String, got: Variant, want: Variant, seen: Variant = null) -> void:
	if got == want:
		return
	_failed += 1
	print("[test] FAILED %s: %s" % [what, "%s, not %s" % [got, want] if seen == null else str(seen)])
