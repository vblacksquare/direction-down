extends RefCounted
## What heroes wear of the cards they carry: the look of an item at its place on the body (ItemDef.worn_view), for the
## cards whose look means something on a hero. The models are one library (things.gd): a mesh called as the item, and one for
## each part of it that moves: "_hang" swings as he runs, "_flap" is cloth, "_flame" burns, "_spin" floats beside him.

const Things := preload("things.gd")
## What a band was made for, half the width of a limb; of a head; of a waist.
const FIT := 0.05
const CROWN := 0.14
const WAIST := 0.156

## Where a band goes that finds its own places taken, and the same for what hangs on the belt.
const LIMBS := ["wrist.L", "wrist.R", "forearm.R", "forearm.L", "biceps.L", "biceps.R", "thigh.R", "thigh.L", "shin_top.L", "shin_top.R"]
const BELT := ["belt_hang"]
const MASK := ["face", "hip.R", "hip.L"]
const BACK := ["mid_back", "lower_back", "upper_back"]

## Item -> "at": its mounts, best first; the rest is for Piece: "fit" (half the width a band was made for), "turn" (degrees
## a band's front is turned back round the limb), "stands" (it is upright on the place and looks ahead, not out of the body),
## "aside" (metres farther from the head), "size" (times as big as it was made), "lift" (metres off the body), "level" (it
## keeps level however the shoulder moves), "mirror" (made for the right side), "beat" (it beats like a heart), "smoke"
## (colour of the smoke it gives off), "arc" (its flame is an arc that jumps), "thrust" (its flame grows with the speed),
## "round" (how many float round the place, how far and how fast; "copies" of them at most).
const LOOKS := {
	# The head.
	"beggars_crown": {"at": ["crown_band"], "fit": CROWN},
	"clear_head": {"at": ["brow_band"], "fit": CROWN},
	"death_mask": {"at": MASK},
	"borrowed_face": {"at": MASK},
	"vow_ecstasy": {"at": MASK},
	"vow_silence": {"at": MASK},
	"last_breath": {"at": MASK},
	"mourning_veil": {"at": ["back_of_head"]},
	"grave_bloom": {"at": ["temple.L", "trapezius.L", "chest"]},
	"targeting_module": {"at": ["temple.R", "temple.L"], "mirror": true},
	# The chest.
	"glass_charm": {"at": ["pendant", "solar_plexus"]},
	"bounty_fuse": {"at": ["pendant", "solar_plexus"]},
	"winter_heart": {"at": ["chest", "belly", "shoulder_blade.L"], "beat": 0.8},
	"storm_heart": {"at": ["chest", "belly", "shoulder_blade.R"], "beat": 1.9},
	"stopped_heart": {"at": ["chest", "belly", "shoulder_blade.L"]},
	# The shoulders.
	"shoulder_launcher": {"at": ["trapezius.R", "trapezius.L"], "stands": true, "level": true, "aside": 0.1},
	"salvo_rack": {"at": ["trapezius.L", "trapezius.R"], "stands": true, "level": true, "aside": 0.08, "size": 0.8},
	"behemoth_barrel": {"at": ["trapezius.R", "trapezius.L"], "stands": true, "level": true, "aside": 0.08, "size": 0.85},
	"wake_candle": {"at": ["trapezius.L", "trapezius.R"], "stands": true, "level": true, "aside": 0.03},
	"cold_welcome": {"at": ["shoulder.L", "shoulder.R"]},
	"carrion_sense": {"at": ["shoulder.R", "shoulder.L"]},
	"thorn_plate": {"at": ["shoulder.L", "shoulder.R", "knee.L"]},
	# The back.
	"gravediggers_spade": {"at": ["back_slant.R", "back_slant.L"]},
	"moon_sickle": {"at": ["back_slant.L", "back_slant.R"], "size": 0.78},
	"oath_banner": {"at": ["upper_back"], "size": 0.66, "lift": 0.08},
	"arc_coil": {"at": ["upper_back", "mid_back", "lower_back"], "arc": true},
	"proud_shield": {"at": BACK},
	"safe_shell": {"at": BACK},
	"lost_parcel": {"at": BACK},
	"doomsday_clock": {"at": BACK},
	"mourners_lyre": {"at": ["lower_back", "mid_back", "upper_back"]},
	"rally_drum": {"at": ["lower_back", "mid_back", "upper_back"]},
	"afterburner": {"at": ["shoulder_blade", "calf"], "thrust": true},
	"executioner_eye": {"at": ["shoulder_blade.R", "shoulder_blade.L", "chest"]},
	"rust_mite": {"at": ["thigh_outer.R", "thigh_outer.L", "lat.R"]},
	# The belt.
	"soul_jar": {"at": BELT},
	"mad_censer": {"at": BELT, "smoke": Color(0.62, 0.45, 0.75, 0.3)},
	"ferrymans_chain": {"at": BELT},
	"funeral_bell": {"at": BELT},
	"ash_pouch": {"at": BELT, "smoke": Color(0.4, 0.36, 0.34, 0.25)},
	"rusted_key": {"at": BELT},
	"crooked_die": {"at": BELT},
	"last_stand": {"at": BELT},
	"sand_clock": {"at": BELT},
	"reprieve": {"at": BELT},
	"venom_gland": {"at": BELT},
	"tear_vial": {"at": BELT},
	"oil_flask": {"at": BELT},
	"grudge_ledger": {"at": BELT},
	"concussion_charge": {"at": BELT},
	"emergency_flask": {"at": BELT},
	"three_knives": {"at": ["thigh_outer.R", "thigh_outer.L", "belt_hang"]},
	"shared_agony": {"at": ["waist"], "fit": WAIST},
	# The arms and legs.
	"ember_ring": {"at": ["wrist.R"] + LIMBS},
	"rime_ring": {"at": ["wrist.L"] + LIMBS},
	"storm_ring": {"at": ["forearm.R"] + LIMBS},
	"hollow_ring": {"at": ["forearm.L"] + LIMBS},
	"traitors_ring": {"at": ["biceps.L"] + LIMBS},
	"seventh_bead": {"at": ["wrist.L"] + LIMBS},
	"black_ribbon": {"at": ["biceps.R"] + LIMBS},
	"vow_open_wound": {"at": ["forearm.R"] + LIMBS},
	"leech_vines": {"at": ["thigh.L", "thigh.R"] + LIMBS, "turn": 55.0},
	"dash_ward": {"at": ["forearm_outer.L", "forearm_outer.R"], "size": 0.7},
	"heavy_stance": {"at": ["shin"]},
	"hunter_step": {"at": ["toes"], "stands": true, "size": 1.12, "lift": -0.008},
	"static_soles": {"at": ["ankle"], "arc": true},
	"vow_weight": {"at": ["ankle.R", "ankle.L", "shin_band.R"]},
	# Beside the hero.
	"hungry_moons": {"at": ["orbit"], "round": {"count": 1, "copies": 3, "radius": 0.2, "speed": 1.1}},
	"restless_spirit": {"at": ["orbit"], "round": {"count": 1, "radius": 0.07, "speed": 0.7}},
	"hungry_skulls": {"at": ["orbit"], "round": {"count": 2, "radius": 0.17, "speed": 1.6}},
}


## Tells the cards above, all of them registered by now, where they are worn and how they look there.
static func register() -> void:
	for id: String in LOOKS:
		var def: ItemDef = Content.items[id]
		def.mounts = Array(LOOKS[id].at)
		def.worn_view = view
		def.worn_files = Things.FILES


static func view(world: World, info: Dictionary) -> Node3D:
	return Piece.new(world, info, LOOKS.get(info.def_id, {}))


## One item at one place. Out of the camera's reach it stands still.
class Piece:
	extends Node3D

	## Metres from the camera: farther it is not moved, not drawn.
	const MOVED := 28.0
	const DRAWN := 60.0
	## Things bigger than this cast a shadow, metres.
	const SHADOW := 0.24
	## The bands whose limb goes up from the body's middle; the others' points look down the arm or the leg.
	const UPWARD := ["crown", "brow", "neck", "chest", "waist", "belly"]
	const GRAVITY := 9.8
	## A thing swings as if on a string this long, metres, and comes to rest at this rate; never farther than so from
	## hanging straight, and never into the body.
	const STRING := 0.3
	const CALM := 1.6
	const WIDEST := 0.5  # cosine
	const OFF_BODY := 0.03
	## The same on a band, whose rim stands off a limb that may lean: it need not follow the limb.
	const OFF_LIMB := -0.8
	## What moves this far in one frame has been put there, metres.
	const JUMP := 2.0

	## How much of a level thing's lean is taken away.
	const LEVEL := 0.85

	var _look: Dictionary
	var _world: World
	var _skeleton: Skeleton3D
	var _frame := Node3D.new()
	var _hang: Node3D
	var _flap: MeshInstance3D
	var _flame: Node3D
	var _floating: Array[Node3D] = []
	var _drawn := 1
	## Where the thing on the string is and its speed, the cloth's push and the last place, all in the world.
	var _bob := Vector3.ZERO
	var _speed := Vector3.ZERO
	var _push := Vector3.ZERO
	var _last := Vector3.INF
	var _age := randf() * 20.0
	var _smoke := 0.0
	var _off := OFF_BODY

	func _init(world: World, info: Dictionary, look: Dictionary) -> void:
		_look = look
		_world = world
		_frame.basis = _basis_at(info)
		_off = OFF_LIMB if info.at == MountPoints.RING else OFF_BODY
		_frame.position.x = float(look.get("aside", 0.0)) * (1.0 if str(info.point).ends_with(".L") else -1.0)
		_frame.position.y = float(look.get("lift", 0.0))
		add_child(_frame)
		var id: String = info.def_id
		_part(id, _frame)
		_hang = _joint(id + "_hang")
		_flap = _part(id + "_flap", _frame)
		if look.has("round"):
			for i in int(look.round.get("copies", look.round.count)):
				var one := Node3D.new()
				one.top_level = true
				one.visible = i < int(look.round.count)
				_part(id + "_spin", one)
				_joint(id + "_flame", one)
				add_child(one)
				_floating.append(one)
			_drawn = look.round.count
		else:
			_flame = _joint(id + "_flame", _hang if _hang else _frame)
			if _flame and _hang:
				_flame.position -= _hang.position  # made in the item's space, it burns in that of what swings
		set_process(_hang != null or _flap != null or _flame != null or look.has("beat") or look.has("round") or look.has("level"))

	func _enter_tree() -> void:
		var up: Node = get_parent()
		while up and not up is Skeleton3D:
			up = up.get_parent()
		_skeleton = up

	## The item's space, X across, Y up and Z out of the body, at the point.
	func _basis_at(info: Dictionary) -> Basis:
		var id: String = info.point
		if info.at == MountPoints.RING:
			var size: Vector3 = info.size / float(_look.get("fit", FIT))
			# The front of the band, turned that far back round the limb.
			var turn := deg_to_rad(float(_look.get("turn", 0.0))) * (1.0 if id.ends_with(".L") else -1.0)
			var fit := Basis.from_scale(Vector3(size.x, (size.x + size.z) * 0.5, size.z)) * Basis(Vector3.UP, turn)
			return fit if UPWARD.any(func(part: String) -> bool: return id.begins_with(part)) else Basis(Vector3.BACK, PI) * fit
		var big := Basis.from_scale(Vector3.ONE * float(_look.get("size", 1.0)))
		if info.at == MountPoints.FREE or _look.get("stands", false):
			return big
		var out := Basis(Vector3.LEFT, Vector3.BACK, Vector3.UP) * big
		return out * Basis.from_scale(Vector3(-1.0, 1.0, 1.0)) if _look.get("mirror", false) and id.ends_with(".L") else out

	func _part(part: String, parent: Node3D) -> MeshInstance3D:
		var mi := Things.node(part, parent)
		if mi == null:
			return null
		mi.visibility_range_end = DRAWN
		if mi.mesh.get_aabb().get_longest_axis_size() < SHADOW or part.ends_with("_flame") or part.ends_with("_spin"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi

	## A part that turns or grows about its own origin.
	func _joint(part: String, parent: Node3D = _frame) -> Node3D:
		var mi := _part(part, parent)
		if mi == null:
			return null
		var joint := Node3D.new()
		joint.position = mi.position
		mi.position = Vector3.ZERO
		mi.reparent(joint, false)
		parent.add_child(joint)
		return joint

	## Several of the item: those that float come in their number.
	func on_copies(n: int) -> void:
		_drawn = clampi(n, 1, _floating.size()) if _look.has("round") and _look.round.has("copies") else _drawn
		for i in _floating.size():
			_floating[i].visible = i < _drawn

	func _process(delta: float) -> void:
		var here := global_position
		var camera := get_viewport().get_camera_3d()
		if camera == null or camera.global_position.distance_squared_to(here) > MOVED * MOVED:
			return
		if _last == Vector3.INF or _last.distance_to(here) > JUMP:
			_settle(here)
		delta = minf(delta, 0.05)
		_age += delta
		var speed := (here - _last) / maxf(delta, 0.001)
		_last = here
		if _look.has("level") and _skeleton:
			_keep_level()
		if _hang:
			_swing(delta)
		if _flap:
			_wave(delta, speed)
		if _flame:
			_burn(speed.length())
		if _look.has("beat"):
			_frame.scale = Vector3.ONE * _beat(_age * float(_look.beat)) * float(_look.get("size", 1.0))
		if not _floating.is_empty():
			_float(delta, here)
		if _look.has("smoke"):
			_smoulder(delta)

	func _settle(here: Vector3) -> void:
		_last = here
		_speed = Vector3.ZERO
		_push = Vector3.ZERO
		if _hang:
			_bob = _hang.global_position + Vector3.DOWN * STRING
		for i in _floating.size():
			_floating[i].global_position = _place(i, here)

	## Upright beside the body and looking where the body does: the skeleton's -Z.
	func _keep_level() -> void:
		var body := _skeleton.global_basis.orthonormalized()
		var level := Basis(-body.x, body.y, -body.z).get_rotation_quaternion()
		var own := global_basis.orthonormalized().get_rotation_quaternion()
		_frame.basis = Basis(own.inverse() * own.slerp(level, LEVEL)).scaled(Vector3.ONE * float(_look.get("size", 1.0)))

	## A weight on a string; the thing turns with the string.
	func _swing(delta: float) -> void:
		var pivot := _hang.global_position
		var frame := _frame.global_basis.orthonormalized()
		var was := _bob
		_speed = (_speed + Vector3.DOWN * GRAVITY * delta) * exp(-CALM * delta)
		var way := (_bob + _speed * delta - pivot).normalized()
		if way.y > -WIDEST:
			way = (Vector3(way.x, 0.0, way.z).normalized() * sqrt(1.0 - WIDEST * WIDEST) + Vector3.DOWN * WIDEST)
		var out := frame.z
		if way.dot(out) < _off:
			way = (way + out * (_off - way.dot(out))).normalized()
		_bob = pivot + way * STRING
		_speed = (_bob - was) / maxf(delta, 0.001)
		_hang.basis = _hung((frame.inverse() * way).normalized())

	## How a thing hangs whose string goes that way, with its face still out of the body.
	static func _hung(down: Vector3) -> Basis:
		var ahead := (Vector3.BACK + down * down.z * -1.0).normalized()
		return Basis(ahead.cross(down).normalized(), -down, ahead)

	## Cloth stays behind.
	func _wave(delta: float, speed: Vector3) -> void:
		_push = _push.lerp((-speed * 0.045).limit_length(0.32), 1.0 - exp(-7.0 * delta))
		var push := _frame.global_basis.orthonormalized().inverse() * _push
		push.z = maxf(push.z, 0.0)
		_flap.set_instance_shader_parameter("push", push)

	func _burn(speed: float) -> void:
		var flicker := sin(_age * 17.0) * 0.5 + sin(_age * 29.0 + 1.7) * 0.5
		if _look.get("arc", false):
			# An arc jumps: now here, now not, now the other way round.
			var beat := int(_age * 14.0)
			var dice := hash(beat)
			_flame.visible = dice % 5 > 1
			_flame.scale = Vector3(1.0 if dice % 2 else -1.0, 0.7 + 0.6 * float(dice % 7) / 7.0, 1.0)
			return
		var long := 1.0 + flicker * 0.14
		if _look.get("thrust", false):
			long *= clampf(0.35 + speed * 0.11, 0.35, 1.7)
		_flame.scale = Vector3(1.0 - flicker * 0.06, long, 1.0 - flicker * 0.06)
		if _hang and not _look.get("thrust", false):
			_flame.global_basis = Basis.from_scale(_flame.global_basis.get_scale().abs())  # a flame points up

	## Two knocks, then a rest.
	static func _beat(age: float) -> float:
		var t := fposmod(age, 1.0)
		return 1.0 + 0.07 * exp(-pow((t - 0.12) * 14.0, 2.0)) + 0.045 * exp(-pow((t - 0.36) * 14.0, 2.0))

	func _place(i: int, here: Vector3) -> Vector3:
		var ring: Dictionary = _look.round
		var turn := _age * float(ring.speed) + TAU * i / maxi(_drawn, 1)
		var size := global_basis.get_scale().x
		return here + Vector3(cos(turn), sin(_age * 1.7 + i) * 0.35, sin(turn)) * float(ring.radius) * size

	## They come along late and look where they go.
	func _float(delta: float, here: Vector3) -> void:
		var size := global_basis.get_scale().x
		var facing := global_basis.z
		facing.y = 0.0
		var ahead := Basis.looking_at(-facing.normalized()) if facing.length() > 0.01 else Basis.IDENTITY
		for i in _drawn:
			var one := _floating[i]
			var to := _place(i, here)
			var at := one.global_position.lerp(to, 1.0 - exp(-6.0 * delta))
			at = to + (at - to).limit_length(1.2)
			var lean := (at - one.global_position) / maxf(delta, 0.001)
			var tilt := Basis(ahead.x, clampf(lean.dot(ahead.z) * 0.05, -0.5, 0.5))
			one.global_transform = Transform3D((tilt * ahead * Basis(Vector3.UP, sin(_age * 0.9 + i * 2.0) * 0.35)).scaled(Vector3.ONE * size), at)

	func _smoulder(delta: float) -> void:
		if _world == null or not is_visible_in_tree():
			return
		_smoke -= delta
		if _smoke > 0.0:
			return
		_smoke = randf_range(0.2, 0.4)
		var root := _world.fx_root()
		var from := (_hang if _hang else self) as Node3D
		if FxMotes.some(1.0, from.global_position) > 0:
			FxMotes.of(root).puff(root.to_local(from.global_position), Vector3(randf_range(-0.1, 0.1), 0.35, randf_range(-0.1, 0.1)),
				_look.smoke, 1.5, 0.05, 0.24, 1.0, 0.25)
