class_name WalkerRig
extends Node
## Client: moves a many-legged machine with a turret on top (CharacterDef.rig) without a single clip: every foot stands
## where it was put down until its turn to step, the body hangs between the feet on springs, and the turret looks where
## the player aims. Whatever it runs on, floor, wall or ceiling, the feet find by themselves.
##
## The model is made of plain nodes: "Body" with "TurretMount" on it, and legs "Leg_<name>_Thigh" > "..._Shin" >
## "..._Foot", each with its origin in its joint and its toes on the ground (y = 0). A leg whose name starts with L is on
## the left, with R on the right; the number after it counts from the front. A turret is a scene of its own with a node
## "Gun" that tilts, "Muzzle_<n>" on it and, for one that spins, "Barrels".

## A foot is down: where, how hard (0 to 1).
signal stepped(at: Vector3, strength: float)
## The turret has been changed.
signal swapped()
## The front legs come down (slam()).
signal slammed()
## The feet leave the ground (a jump, a leap, an edge): they are still where they stood.
signal took_off()
## A leap begins, from the ground or in the air.
signal leapt()
## The body meets a surface again. hard: 0 to 1.
signal landed(hard: float)
## Dead, its belly meets the ground.
signal collapsed()

# The gait: two sets of three legs in turn. How far the body goes in one round of all legs, metres, standing start and at
# FULL_SPEED, and the share of the round a foot stays down.
const STRIDE_SLOW := 0.95
const STRIDE_FAST := 2.9
const FULL_SPEED := 7.0
const DUTY_SLOW := 0.68
const DUTY_FAST := 0.56
## The feet of a set come down one after the other, not as one: front first, by this share of the round.
const RIPPLE := 0.045
## Seconds a step takes, at least and at most.
const SWING_LEAST := 0.1
const SWING_MOST := 0.3
const LIFT_SLOW := 0.15
const LIFT_FAST := 0.26
## The foot passes over what lies between its places by this much, metres, and swings this far out to the side.
const PASS_OVER := 0.14
const ROUND_ABOUT := 0.1
## No two steps are alike: a foot misses its place by up to this, metres, and is down by up to this share of its time earlier.
const STRAY := 0.05
const UNEVEN := 0.08
## Ground steeper than this against the body (cosine) is stepped on only if there is none better within CHOICE metres.
const STEEP := 0.75
const CHOICE := 0.24
## A foot whose place has moved this far since it stepped to it, metres, is put right when the body stands.
const TIDY := 0.1
## The body stands: it goes slower than this, metres a second.
const STILL := 0.1
## A foot never lands farther from its place than this, metres.
const LEAD_MOST := 1.0
## How far over and under a foot's place its ground is looked for, metres.
const FEEL_UP := 1.0
const FEEL_DOWN := 1.0

# Springs: how fast (radians a second) and how damped (1: not a swing).
const BODY_SPRING := Vector2(14.0, 0.55)
const LEAN_SPRING := Vector2(10.0, 0.62)
const FOOT_SPRING := Vector2(17.0, 0.5)
## The body turns to another surface no faster than this, radians a second, and gets up to it in about a tenth of one.
const TURN_MOST := 7.0
## Its weight goes on when what it moves for changes its pace by more than this in a moment, metres a second: that share of
## the rest the springs take up.
const JOLT := 0.6
const INERTIA := 0.75
const AIM_SPRING := Vector2(30.0, 0.72)
const RECOIL_SPRING := Vector2(24.0, 0.55)
## The turret's springs are too stiff for the step of a slow frame: under some 29 frames a second they would swing wider
## and wider until the gun is nowhere. A longer frame is taken in steps of at most this, seconds.
const SPRING_STEP := 1.0 / 60.0

## Seconds one turret takes to give its place to the next.
const SWAP_TIME := 0.2
## Seconds without a shot after which the first turret comes back.
const BACK_TO_FIRST := 1.6
## slam(): seconds the front legs are up before they come down.
const SLAM_AT := 0.38
## Seconds of sinking onto its belly in death and of getting up again.
const FALL_TIME := 2.8
const UNFOLD_TIME := 0.95
## The legs give out one after another: [share of the fall at which one starts to give and at which it has given, how much
## of the height goes with it]. The last ones go at once, and it drops the rest of the way.
const GIVING_OUT: Array = [[0.0, 0.3, 0.17], [0.2, 0.52, 0.2], [0.44, 0.76, 0.23], [0.72, 1.0, 0.4]]
## How far the hull comes down until its belly lies on the ground, as the model is built, metres.
const BELLY := 0.57
## How far a dead leg's foot slides out from under the load, metres: the least and the most, no two legs alike.
const SPLAY := Vector2(0.24, 0.52)
## How far such a foot tips over towards the body: it no longer stands on its toes.
const LIMP := 1.5
const NEVER := 1.0e9
## Barrel heat, 0 to 1, lost in a second.
const COOLING := 0.22
const HEAT_SHADER := preload("res://src/client/walker_heat.gdshader")
const SEAM_SHADER := preload("res://src/client/walker_seams.gdshader")


class Leg:
	var thigh: Node3D
	var shin: Node3D
	var foot: Node3D
	# At rest, in the model's space.
	var bases: Array[Basis] = []
	var frames: Array[Basis] = []  # each segment's axes: across, along, their cross
	var hip := Vector3.ZERO
	var home := Vector3.ZERO  # where the toes stand
	var out := Vector3.ZERO  # away from the body, level
	var lengths := Vector3.ZERO
	var phase := 0.0
	var front := 0.0  # 1 in front, -1 behind
	var order := 0.0  # 0 to 1: legs do things one after another
	# Now, in the world.
	var at := Vector3.ZERO
	var normal := Vector3.UP
	var planted := true
	var swing := 0.0  # 0 to 1 of the step under way
	var time := 0.2
	var from := Vector3.ZERO
	var from_normal := Vector3.UP
	var to := Vector3.ZERO
	var goal := Vector3.ZERO  # where `to` is on its way to
	var to_normal := Vector3.UP
	var lift := 0.2
	var over := 0.0  # the least lift that passes over what is in its way
	var shown_lift := 0.2
	var upright := 0.0  # 1: the foot stands straight up, to pass its shin over an edge
	var caught := false  # its shin has met something since the foot was put down
	var knee := Vector3.ZERO
	var ankle := Vector3.ZERO
	var peel := Vector3.ZERO  # how the foot is tipped in a step: heel first off, toes first down
	var stray := Vector3.ZERO  # how far this step misses its place
	var held := false  # what it steps to is ground, not air
	var aimed := Vector3.ZERO  # the place it last stepped to, before the ground was felt there
	var felt := false  # it found something right under its toes when it was put down
	var before := 0.0  # the gait's phase the frame before
	var slid := 0.0  # how much of its SPLAY it has slid out, dead
	# In the air: the toes in the body's space, on a spring.
	var loose := Vector3.ZERO
	var loose_speed := Vector3.ZERO


class Turret:
	var node: Node3D
	var gun: Node3D
	var gun_rest := Transform3D.IDENTITY
	var barrels: Node3D
	var muzzles: Array[Node3D] = []
	# Barrels of their own ("Barrel_<n>", with Muzzle_<n>): each kicks back as it fires.
	var slides: Array[Node3D] = []
	var rests: Array[Vector3] = []
	var back: Array[float] = []
	var back_speed: Array[float] = []
	var heat := 0.0  # 0 to 1: how red its barrels are
	var hot: Array[MeshInstance3D] = []
	var glows: Array[ShaderMaterial] = []  # the overlay of each of `hot`


## func(from: Vector3, to: Vector3) -> {"position", "normal"} or {}: what the feet feel. The level, by default.
var probe := Callable()
## What the owner sees of the player's health and trouble.
## 0..1: crouched over its legs, ready to spring (the lobby).
var braced := 0.0
var weak := false
var stunned := false
var alive := true
## How long, in the animation's time, the barrels still go round by themselves.
var spin_for := 0.0
## The turret it goes back to after a shot of another, as long as this names one; "": its first. Told anew, it comes up.
var resting := "":
	set(ability):
		if resting != ability:
			resting = ability
			_since_shot = NEVER
## Stands about on a pedestal: it looks round now and then.
var idles := false
## Lies down to rest, its legs folded this far (0 to 1), its turret hanging; its lights stay on.
var rest := 0.0
## Sound of a foot coming down (ModApi.sound).
var step_sound := "step"
## Running over its usual pace (overdrive): its lights burn harder and the seams of its hull glow.
var overdriven := false
var drive_color := Color(0.55, 0.88, 1.0)

var legs: Array[Leg] = []
var _model: Node3D
var _body: Node3D
var _mount: Node3D
var _body_rest := Transform3D.IDENTITY
var _glows: Array[ShaderMaterial] = []
var _glow_full: Array[float] = []

# The body: where it is drawn, and its springs.
var _placed := false
var _centre := Vector3.ZERO
var _velocity := Vector3.ZERO
var _raw_velocity := Vector3.ZERO
var _pull := Vector3.ZERO  # smoothed acceleration
var _up := Vector3.UP
var _up_speed := 0.0
var _heading := Vector3.FORWARD
var _turning := 0.0  # radians a second
var _turn_to_aim := false
var _off := Vector3.ZERO
var _off_speed := Vector3.ZERO
var _lean := Vector3.ZERO
var _lean_speed := Vector3.ZERO
var _grounded := true
var _was_grounded := true
var _air_time := 0.0
var _phase := 0.0
var _clock := 0.0
var _scale := 1.0
var _fold := 0.0  # 1: folded up, dead
var _dying := 0.0  # 0 to 1 of the fall in death
var _sprawled := false  # it went down dead: its legs lie about it, not folded under it
var _spasm := 0.0  # what a short circuit does to its servos, 1 fading to 0
var _spasm_way := 1.0
var _light := 1.0
var _slam := -1.0
var _fidget := 3.0
var _glance := Vector2.ZERO
var _glance_goal := Vector2.ZERO

var _turrets: Dictionary = {}  # ability id -> Turret
var _shown := ""
var _next := ""
var _swap := 1.0  # 0 to 1
var _first := ""
var _since_shot := NEVER
var _aim := Vector3.FORWARD
var _turn := 0.0
var _turn_speed := 0.0
var _tilt := 0.0
var _tilt_speed := 0.0
var _kick := 0.0
var _kick_speed := 0.0
var _spin := 0.0
var _muzzle := 0
var _shots: Array = []  # recoils to come: [seconds left, power, is a shove of the whole body]
var _drive := 0.0
var _seams: Array = []  # [mesh, surface, material] the glow of the seams is laid on
var _was_leaping := false


## A rig for the model, or null if it has no legs to move. rig: CharacterDef.rig.
static func make(model: Node3D, rig: Dictionary) -> WalkerRig:
	if model == null or rig.is_empty() or model.find_child("Body", true, false) == null:
		return null
	var out := WalkerRig.new()
	out.name = "WalkerRig"
	out._read(model)
	if out.legs.is_empty():
		out.free()
		return null
	model.add_child(out)
	for ability: String in rig.get("turrets", {}):
		out._add_turret(ability, rig.turrets[ability])
	out.step_sound = str(rig.get("step_sound", out.step_sound))
	out._first = str(rig.get("first", ""))
	if out._first == "" and not out._turrets.is_empty():
		out._first = out._turrets.keys()[0]
	out._show(out._first)
	# What draws its own effects on it (hex_fx.gd) hooks itself on: func(rig: WalkerRig).
	var attach: Variant = rig.get("attach")
	if attach is Callable and (attach as Callable).is_valid():
		(attach as Callable).call(out)
	return out


func _read(model: Node3D) -> void:
	_model = model
	_body = model.find_child("Body", true, false)
	_mount = model.find_child("TurretMount", true, false)
	_body_rest = _in_model(_body)
	for thigh: Node3D in model.find_children("Leg_*_Thigh", "Node3D", true, false):
		var id := thigh.name.trim_prefix("Leg_").trim_suffix("_Thigh")
		var leg := Leg.new()
		leg.thigh = thigh
		leg.shin = model.find_child("Leg_%s_Shin" % id, true, false)
		leg.foot = model.find_child("Leg_%s_Foot" % id, true, false)
		if leg.shin == null or leg.foot == null:
			continue
		var joints: Array[Vector3] = []
		for node: Node3D in [thigh, leg.shin, leg.foot]:
			var t := _in_model(node)
			joints.append(t.origin)
			leg.bases.append(t.basis)
		leg.hip = joints[0]
		leg.home = _toes(leg.foot, joints[2])
		joints.append(leg.home)
		leg.out = ((leg.home - leg.hip) * Vector3(1.0, 0.0, 1.0)).normalized()
		leg.lengths = Vector3(joints[0].distance_to(joints[1]), joints[1].distance_to(joints[2]), joints[2].distance_to(joints[3]))
		var across := leg.out.cross(Vector3.UP).normalized()
		for i in 3:
			leg.frames.append(_axes(across, joints[i + 1] - joints[i]))
		var number := maxi(int(id.substr(1)), 1)
		# Three at a time: the front and the rear one of a side with the middle one of the other.
		var left := id.begins_with("L")
		leg.phase = 0.0 if (number % 2 == 1) == left else 0.5
		leg.front = -signf(leg.home.z) if absf(leg.home.z) > 0.2 else 0.0
		leg.phase -= leg.front * RIPPLE
		leg.order = fposmod(number * 0.31 + (0.0 if left else 0.47), 1.0)
		legs.append(leg)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_light_up(mi)


func _in_model(node: Node3D) -> Transform3D:
	var t := node.transform
	var up := node.get_parent()
	while up != _model and up is Node3D and node != _model:
		t = (up as Node3D).transform * t
		up = up.get_parent()
	return t


## The lowest point of the foot's mesh, in the model's space.
func _toes(foot: Node3D, ankle: Vector3) -> Vector3:
	var place := _in_model(foot)
	var sum := Vector3.ZERO
	var count := 0
	var low := INF
	if foot is MeshInstance3D and (foot as MeshInstance3D).mesh:
		var points: Array[Vector3] = []
		Perf.read_back("walker foot")
		for v in (foot as MeshInstance3D).mesh.get_faces():
			points.append(place * v)
			low = minf(low, points[-1].y)
		for p in points:
			if p.y < low + 0.01:
				sum += p
				count += 1
	return sum / count if count > 0 else ankle * Vector3(1.0, 0.0, 1.0)


## Its glowing surfaces get materials of their own, so that they can go out with it.
func _light_up(mi: MeshInstance3D) -> void:
	for i in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(i) as ShaderMaterial
		if mat == null or not mat.resource_name.contains("glow"):
			continue
		var own: ShaderMaterial = null
		for known in _glows:
			if known.get_meta("of") == mat:
				own = known
		if own == null:
			own = mat.duplicate()
			own.set_meta("of", mat)
			_glows.append(own)
			_glow_full.append(float(mat.get_shader_parameter("emission_energy")))
		mi.set_surface_override_material(i, own)


func _add_turret(ability: String, path: String) -> void:
	var scene := ModFiles.scene(path)
	var node := scene.instantiate() as Node3D if scene else null
	if node == null or _mount == null:
		push_warning("[walker] no turret in %s" % path)
		return
	Models.dress(node)
	Skins.paint(node, Skins.of(_model))  # before its glow takes materials of its own
	_mount.add_child(node)
	node.visible = false
	var t := Turret.new()
	t.node = node
	t.gun = node.find_child("Gun", true, false)
	if t.gun:
		t.gun_rest = t.gun.transform
	t.barrels = node.find_child("Barrels", true, false)
	for m: Node3D in node.find_children("Muzzle_*", "Node3D", true, false):
		t.muzzles.append(m)
	for barrel: Node3D in node.find_children("Barrel_*", "Node3D", true, false):
		t.slides.append(barrel)
		t.rests.append(barrel.position)
		t.back.append(0.0)
		t.back_speed.append(0.0)
	for mi: MeshInstance3D in node.find_children("Barrel*", "MeshInstance3D", true, false):
		t.hot.append(mi)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		_light_up(mi)
	_turrets[ability] = t


# --- What it is told -----------------------------------------------------------

## Fires the turret of this ability, which takes the place of the one that is up. delay: seconds until the shot. any: from
## a barrel drawn by lot, not from the next one in turn.
func fire(ability: String, power: float = 1.0, delay: float = 0.0, any: bool = false) -> void:
	_since_shot = 0.0
	if not _turrets.has(ability):
		return
	_show(ability)
	var t: Turret = _turrets[ability]
	_muzzle = (randi() if any else _muzzle + 1) % maxi(t.muzzles.size(), 1)
	if delay <= 0.0:
		_recoil(power)
	else:
		_shots.append([delay, power, false])


## A blow of its own gun so heavy that the whole machine gives on its legs: pushed back and down, in `delay` seconds.
func brace(power: float, delay: float = 0.0) -> void:
	if delay <= 0.0:
		_shove(power)
	else:
		_shots.append([delay, power, true])


## Its barrels get this much hotter (0 to 1 is cold to red).
func warm(ability: String, amount: float) -> void:
	var t: Turret = _turrets.get(ability)
	if t:
		t.heat = minf(t.heat + amount, 1.0)


## How hot the barrels of the turret that is up are.
func heat() -> float:
	var t: Turret = _turrets.get(_shown)
	return t.heat if t else 0.0


## Seconds since it last fired.
func quiet() -> float:
	return _since_shot


## Where the next shot leaves the turret and the way its barrel points (-Z), or the given place looking along the aim.
func muzzle_transform(fallback: Vector3) -> Transform3D:
	var t: Turret = _turrets.get(_next)
	if t == null or t.muzzles.is_empty() or not _placed:
		return Transform3D(Basis.looking_at(_aim) if absf(_aim.y) < 0.99 else Basis.IDENTITY, fallback)
	return t.muzzles[_muzzle % t.muzzles.size()].global_transform.orthonormalized()


## A point of the model at rest, on the body as it hangs now (a vent, a seam).
func on_body(point: Vector3) -> Vector3:
	return _body.global_transform * (_body_rest.affine_inverse() * point)


func up() -> Vector3:
	return _up


func size_scale() -> float:
	return _scale


## Where the toes are now; only of the front legs with `front`.
func feet(front: bool = false) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for leg in legs:
		if not front or leg.front > 0.0:
			out.append(leg.at)
	return out


## The ground under each foot: [place, normal]; a foot with none under it is left out.
func footholds() -> Array:
	var out: Array = []
	for leg in legs:
		var hit := _probe(leg.at + _up * 0.6 * _scale, leg.at - _up * 0.7 * _scale)
		if not hit.is_empty():
			out.append([hit.position, hit.normal])
	return out


## Where the next shot leaves the turret, or `fallback`.
func muzzle(fallback: Vector3) -> Vector3:
	var t: Turret = _turrets.get(_next)
	if t == null or t.muzzles.is_empty() or not _placed:
		return fallback
	return t.muzzles[_muzzle % t.muzzles.size()].global_position


## Rears up and brings its front legs down SLAM_AT seconds later. ability: the turret that comes up meanwhile.
func slam(ability: String = "") -> void:
	_slam = 0.0
	if ability != "":
		_since_shot = 0.0
		_show(ability)


## A blow of this strength (about 1) from `way`.
func jolt(way: Vector3, power: float) -> void:
	_off_speed += way.normalized() * 1.6 * power * _scale
	_lean_speed += way.normalized() * 2.2 * power


## Unfolds from nothing: it enters the world.
func arrive() -> void:
	_fold = 1.0
	_light = 0.0
	_sprawled = false
	_placed = false


## A short circuit somewhere in it: its servos jerk and its lights flare up. power: 0 to 1.
func short_out(power: float) -> void:
	_spasm = maxf(_spasm, power)
	_spasm_way = 1.0 if randf() < 0.5 else -1.0
	if not _sprawled or _dying < 1.0:
		_lean_speed += (_heading.cross(_up) * randf_range(-1.0, 1.0) + _heading * randf_range(-0.6, 0.6)) * 1.1 * power


## How far gone it is, 0 to 1: 1 is dead, lying on its belly.
func fallen() -> float:
	return _dying


func _shove(power: float) -> void:
	_off_speed -= (_aim * 1.1 * power + _up * 0.9 * power) * _scale
	_lean_speed -= (_aim - _up * _aim.dot(_up)) * 1.7 * power


func _show(ability: String) -> void:
	if ability == _next or not _turrets.has(ability):
		return
	_next = ability
	_swap = 0.0 if _shown != "" else 0.4
	swapped.emit()


func _recoil(power: float) -> void:
	_kick_speed += 4.2 * power
	_off_speed -= _aim * 0.75 * power * _scale
	_lean_speed -= _aim * 0.9 * power
	var t: Turret = _turrets.get(_next)
	if t and not t.slides.is_empty():
		t.back_speed[_muzzle % t.slides.size()] += 3.6 * minf(power * 2.0, 1.4)


# --- Every frame ---------------------------------------------------------------

## centre: the middle of the body it moves for; n: the normal of what it is on; aim: where it looks; scale: how big it is
## drawn; flight: where a leap is taking it (its velocity), else zero.
func update(delta: float, centre: Vector3, n: Vector3, aim: Vector3, grounded: bool, scale: float = 1.0,
		leaping: bool = false) -> void:
	_scale = scale
	if not _placed or centre.distance_to(_centre) > 4.0 * scale:
		_place(centre, n, aim)
	delta = minf(delta, 0.05)
	if delta <= 0.0:
		return
	_clock += delta
	_aim = aim.normalized()
	_grounded = grounded
	_feel_motion(delta, centre)
	_steer(delta, n, leaping)
	_step_state(delta)
	var place := _body_place(delta)
	if leaping and not _was_leaping:
		leapt.emit()
	_was_leaping = leaping
	if grounded:
		if not _was_grounded:
			_land()
		_air_time = 0.0
		_walk(delta, place)
	else:
		if _was_grounded:
			_take_off(place)
			took_off.emit()
		_air_time += delta
		_dangle(delta, place, leaping)
	_was_grounded = grounded
	_set_body(place)
	for leg in legs:
		_bend(leg, place)
		_clear_shin(leg, delta)
	_turn_turret(delta)
	_step_turrets(delta)
	_shine(delta)


## What it holds on to has moved and turned (a teammate): it goes along, feet and all, so that only its own movement over
## that is left for its legs. Call before update().
func carried(move: Transform3D) -> void:
	if not _placed:
		return
	var turn := move.basis
	_centre = move * _centre
	_heading = turn * _heading
	_up = turn * _up
	for leg in legs:
		leg.at = move * leg.at
		leg.from = move * leg.from
		leg.to = move * leg.to
		leg.goal = move * leg.goal
		leg.aimed = move * leg.aimed
		leg.normal = turn * leg.normal
		leg.from_normal = turn * leg.from_normal
		leg.to_normal = turn * leg.to_normal


func _place(centre: Vector3, n: Vector3, aim: Vector3) -> void:
	_placed = true
	_centre = centre
	_velocity = Vector3.ZERO
	_raw_velocity = Vector3.ZERO
	_up_speed = 0.0
	_pull = Vector3.ZERO
	_up = n
	_heading = _level(aim, n, _heading)
	_off = n * -0.6 * _fold * _scale
	_off_speed = Vector3.ZERO
	_lean = Vector3.ZERO
	_lean_speed = Vector3.ZERO
	_was_grounded = _grounded
	var place := Transform3D(_axes_of(_up, _heading), centre - n * SurfaceWalk.RIDE * _scale)
	for leg in legs:
		leg.planted = true
		leg.loose = _home(leg)
		var spot := _feel(place, leg, place * (leg.loose * _scale))
		leg.at = spot.position
		leg.normal = spot.normal
		leg.aimed = place * (leg.loose * _scale)
		leg.felt = _touches(leg)


func _feel_motion(delta: float, centre: Vector3) -> void:
	var v := (centre - _centre) / delta
	_centre = centre
	if v.length() > 60.0:
		v = _velocity
	var was := _velocity
	var change := v - _raw_velocity
	if _was_grounded and _grounded and change.length() > JOLT and change.length() < 25.0:
		_off_speed -= (change - change.limit_length(JOLT)) * INERTIA * _scale
	_raw_velocity = v
	_velocity = _velocity.lerp(v, 1.0 - exp(-delta * 28.0))
	_pull = _pull.lerp(((_velocity - was) / delta).limit_length(90.0), 1.0 - exp(-delta * 16.0))


## Turns the body: its back to the surface, its front the way it goes or looks.
func _steer(delta: float, n: Vector3, leaping: bool) -> void:
	var want := n
	if not _grounded:
		# In the air it turns its feet to what it is about to meet.
		var ahead := _probe(_centre, _centre + _velocity * (0.45 if leaping else 0.3))
		want = ahead.normal if not ahead.is_empty() else Vector3.UP
	var pace := 13.0 if _grounded or leaping else 5.0
	var most := minf(_up.angle_to(want) * pace, TURN_MOST)
	_up_speed = minf(lerpf(_up_speed, most, 1.0 - exp(-delta * 22.0)), most)
	var up := SurfaceWalk.turned(_up, want, _up_speed * delta)
	_heading = (Quaternion(_up, up) * _heading if _up.dot(up) > -0.99 else _heading)
	_up = up
	_heading = _level(_heading, _up, Vector3.FORWARD)
	var looks := _level(_aim, _up, _heading)
	var along := _velocity - _up * _velocity.dot(_up)
	var goal := _heading
	if along.length() > 1.0 * _scale:
		# It goes with either end first, whichever is nearer to where the turret looks.
		goal = along.normalized()
		if goal.dot(looks) < -0.35:
			goal = -goal
		if _up.y > 0.7:
			goal = (goal + looks * 0.9).normalized()
		_turn_to_aim = false
	else:
		var apart := _heading.angle_to(looks)
		if apart > 0.75:
			_turn_to_aim = true
		elif apart < 0.08:
			_turn_to_aim = false
		if _turn_to_aim:
			goal = looks
	var by := _heading.signed_angle_to(goal, _up) * (1.0 - exp(-delta * 8.0))
	by = clampf(by, -9.0 * delta, 9.0 * delta)
	_turning = lerpf(_turning, by / delta, 1.0 - exp(-delta * 20.0))
	_heading = _heading.rotated(_up, by).normalized()


func _step_state(delta: float) -> void:
	# Death: its legs give out one by one and it sinks onto its belly; getting up it pushes itself over the mark and settles.
	_spasm = move_toward(_spasm, 0.0, delta * 5.0)
	if alive:
		if _dying > 0.0:
			for leg in legs:
				leg.slid = 0.0
		_dying = 0.0
		_fold = move_toward(_fold, rest, delta / UNFOLD_TIME)
		_sprawled = _sprawled and _fold > rest
	elif _dying < 1.0:
		_sprawled = true
		if _grounded:  # in the air there is nothing to sink onto
			_dying = minf(_dying + delta / FALL_TIME, 1.0)
			_fold = maxf(_fold, _given(_dying))
			if _dying >= 1.0:
				_off_speed += _up * 0.5 * _scale  # it bounces a little
				collapsed.emit()
	if _slam >= 0.0:
		var before := _slam
		_slam += delta
		if before < SLAM_AT and _slam >= SLAM_AT:
			_off_speed -= _up * 4.0 * _scale
			_lean_speed += _heading * 5.0
			slammed.emit()
		if _slam > SLAM_AT + 0.25:
			_slam = -1.0
	for shot: Array in _shots.duplicate():
		shot[0] -= delta
		if shot[0] <= 0.0:
			if shot[2]:
				_shove(shot[1])
			else:
				_recoil(shot[1])
			_shots.erase(shot)
	if idles:
		_fidget -= delta
		if _fidget <= 0.0:
			_fidget = randf_range(1.6, 3.8)
			_glance_goal = Vector2(randf_range(-0.7, 0.7), randf_range(-0.12, 0.3)) if randf() < 0.65 else Vector2.ZERO
			if randf() < 0.45:
				_tap()
	_glance = _glance.lerp(_glance_goal, 1.0 - exp(-delta * 7.0))


## How much of its height is lost at this share of the fall, 0 to 1.
static func _given(share: float) -> float:
	var out := 0.0
	for leg: Array in GIVING_OUT.slice(0, -1):
		out += smoothstep(leg[0], leg[1], share) * float(leg[2])
	var last: Array = GIVING_OUT[-1]
	return out + pow(clampf(inverse_lerp(last[0], last[1], share), 0.0, 1.0), 2.0) * float(last[2])


## One of the front feet knocks on the ground.
func _tap() -> void:
	var fronts := legs.filter(func(l: Leg) -> bool: return l.front > 0.0 and l.planted)
	if not fronts.is_empty():
		var leg: Leg = fronts.pick_random()
		_begin_step(leg, 0.24, 0.14)


## Where the body stands this frame, its springs included: the model's origin, on the ground under it.
func _body_place(delta: float) -> Transform3D:
	var s := _scale
	var speed := _velocity.length()
	var run := clampf(speed / (FULL_SPEED * s), 0.0, 1.0)
	var rise := smoothstep(0.0, 1.0, 1.0 - _fold) if alive else 1.0 - _fold
	var height := sin(_clock * 1.9) * 0.012 * (1.0 - run) - 0.05 * run
	# Twice a round the weight goes from three legs to the other three: it sinks into them and is pushed up again.
	if _grounded:
		height += cos(_phase * 2.0 * TAU) * 0.035 * smoothstep(0.05, 0.6, run)
	if weak and alive:
		height += -0.09 + sin(_clock * 23.0) * 0.006
	if stunned:
		height -= 0.16
	height -= 0.24 * braced
	if alive and _fold > 0.0:  # up past the mark, then down to it
		height += sin(rise * PI) * 0.16 * smoothstep(0.4, 1.0, rise)
	height -= (BELLY if _sprawled else 0.6) * (1.0 - rise)
	if not alive and _dying > 0.0 and _dying < 0.75:  # the servos that are left strain under the weight
		height += sin(_clock * 31.0) * 0.006
	var goal := _up * height * s
	if _grounded:
		goal += _sway() * 0.6
	if _slam >= 0.0 and _slam < SLAM_AT:
		goal += _up * 0.16 * s
	_off_speed += ((goal - _off) * BODY_SPRING.x * BODY_SPRING.x - _off_speed * 2.0 * BODY_SPRING.x * BODY_SPRING.y) * delta
	_off += _off_speed * delta
	_off = _off.limit_length(0.75 * s)
	# Its weight lags behind what drives it, and it leans the way it runs.
	var lean := -_pull * 0.0075 + _velocity / s * 0.014
	if _grounded:
		lean += _slope() * 0.55
	if _slam >= 0.0 and _slam < SLAM_AT:
		lean -= _heading * 0.7 * smoothstep(0.0, 0.2, _slam)
	if weak and alive:
		lean += _heading.cross(_up) * (0.09 + 0.03 * sin(_clock * 3.1)) + _heading * 0.05
	if stunned:
		lean += (_heading * sin(_clock * 5.0) + _heading.cross(_up) * cos(_clock * 4.1)) * 0.07
	if not alive:
		# Over to the leg that is giving out, now this side, now that; it comes to lie nearly level.
		var side := sin(_dying * TAU * 1.25) * 0.2 * (1.0 - _dying) + 0.07 * _dying
		lean += _heading.cross(_up) * side + _heading * (0.12 * sin(_dying * PI) + 0.03 * _dying)
	lean -= _up * lean.dot(_up)
	lean = lean.limit_length(0.6)
	_lean_speed += ((lean - _lean) * LEAN_SPRING.x * LEAN_SPRING.x - _lean_speed * 2.0 * LEAN_SPRING.x * LEAN_SPRING.y) * delta
	_lean += _lean_speed * delta
	_lean -= _up * _lean.dot(_up)
	var up := (_up + _lean.limit_length(0.6)).normalized()
	var axes := _axes_of(up, _level(_heading, up, _heading))
	# It leans about its hips, not about the ground: the origin goes the other way.
	var hips := _centre - _up * SurfaceWalk.RIDE * s + _up * 0.75 * s + _off
	return Transform3D(axes, hips - up * 0.75 * s)


## How far the middle of the feet that stand is from under the body: the weight goes over them.
func _sway() -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for leg in legs:
		if leg.planted:
			sum += leg.at
			count += 1
	if count < 2:
		return Vector3.ZERO
	var off := sum / count - _centre
	off -= _up * off.dot(_up)
	return off.limit_length(0.16 * _scale)


## How the feet's ground is tilted against the surface the body goes by, as a lean.
func _slope() -> Vector3:
	var middle := Vector3.ZERO
	for leg in legs:
		middle += leg.to if not leg.planted else leg.at
	middle /= legs.size()
	var across := _heading.cross(_up)
	var tilt := Vector2.ZERO
	var spread := Vector2(0.001, 0.001)
	for leg in legs:
		var d := (leg.at if leg.planted else leg.to) - middle
		var x := d.dot(_heading)
		var y := d.dot(across)
		tilt += Vector2(x, y) * d.dot(_up)
		spread += Vector2(x * x, y * y)
	tilt /= spread
	return -(_heading * clampf(tilt.x, -0.6, 0.6) + across * clampf(tilt.y, -0.6, 0.6))


# --- Legs ----------------------------------------------------------------------

## The toes' place in the body's space, as far in as the legs are folded.
func _home(leg: Leg) -> Vector3:
	var home := leg.home
	var fold := _folded(leg)
	if _sprawled:
		return home + leg.out * lerpf(SPLAY.x, SPLAY.y, leg.order) * fold
	var tucked := leg.hip * Vector3(1.0, 0.0, 1.0) + leg.out * 0.12
	home = home.lerp(tucked + Vector3.UP * 0.12, fold * 0.85)
	if stunned:
		home += leg.out * 0.14
	return home


## How far folded, or given out, this leg is: each in its own time.
func _folded(leg: Leg) -> float:
	return smoothstep(0.0, 1.0, clampf(_fold * 1.5 - leg.order * 0.5, 0.0, 1.0))


func _walk(delta: float, place: Transform3D) -> void:
	var s := _scale
	var along := _velocity - _up * _velocity.dot(_up)
	var speed := along.length() / s + absf(_turning) * 0.9
	var run := clampf(speed / FULL_SPEED, 0.0, 1.0)
	# One drawn smaller than it was built has farther to go for its legs: at a run it reaches out longer for its size, or
	# it would only scuttle.
	var short := lerpf(1.0, sqrt(minf(s, 1.0)), run)
	var stride := lerpf(STRIDE_SLOW, STRIDE_FAST, sqrt(run)) / short
	var rate := speed / stride
	var duty := lerpf(DUTY_SLOW, DUTY_FAST, run)
	var moving := speed > 0.35
	_phase = fposmod(_phase + rate * delta, 1.0)
	# The ground the feet find goes by the body without its springs.
	var stands := Transform3D(_axes_of(_up, _heading), _centre - _up * SurfaceWalk.RIDE * s)
	var swinging := legs.filter(func(l: Leg) -> bool: return not l.planted).size()
	var down := duty / maxf(rate, 0.01)
	for leg in legs:
		var home := stands * (_home(leg) * s)
		var p := fposmod(_phase + leg.phase, 1.0)
		if leg.planted:
			var away := leg.at.distance_to(home)
			# How far its place has gone since it stepped there. Not how far the foot is from it: the ground is rarely
			# just there, and a step to the same spot would put the foot where it already is.
			var moved := leg.aimed.distance_to(home)
			# Its turn, unless it has only just come down out of turn.
			var due := moving and p < leg.before and away > stride * duty * 0.2 * s
			# Out of reach: at once if enough others stand, and whoever else is in the air once it cannot hold on.
			var reach := leg.at.distance_to(place * (leg.hip * s)) / ((leg.lengths.x + leg.lengths.y + leg.lengths.z) * s)
			# What it stood on is there no more (a container that has been opened).
			var bare := not moving and leg.felt and swinging < 3 and not _touches(leg)
			var torn := (reach > 0.93 and swinging < 3 or reach > 0.985) and moved > TIDY * 0.5 * s
			var untidy := not moving and moved > TIDY * s and swinging < 3 and not _neighbour_steps(leg)
			if _slam >= 0.0 and leg.front > 0.0 and _slam < SLAM_AT * 0.5:
				_begin_step(leg, SLAM_AT - _slam, 0.95)
				swinging += 1
			elif alive and (due or torn or untidy or bare) or not alive and moved > 0.25 * s and swinging < 4:
				var time := clampf((1.0 - duty) / maxf(rate, 0.01), SWING_LEAST * short, SWING_MOST)
				_begin_step(leg, time if moving else 0.2, lerpf(LIFT_SLOW, LIFT_FAST, run) * (0.55 if weak and leg.order < 0.35 else 1.0))
				swinging += 1
			elif not alive:
				_slide(leg, stands)
		leg.before = p
		if leg.planted:
			continue
		leg.swing = minf(leg.swing + delta / leg.time, 1.0)
		# Down where its place will be in the middle of its next stand.
		var left := (1.0 - leg.swing) * leg.time
		var ahead := left + (down * 0.5 if moving else 0.0)
		var lead := along * ahead
		var turn := clampf(_turning * ahead, -0.6, 0.6)
		var spot := stands.origin + (home - stands.origin).rotated(_up, turn) + lead.limit_length(LEAD_MOST * s)
		if moving:
			spot += (leg.stray - _up * leg.stray.dot(_up)) * s
		if leg.swing < 0.75 or not leg.held:
			var ground := _foothold(stands, leg, spot, along)
			leg.goal = ground.position
			leg.to_normal = ground.normal
			leg.held = ground.held
			leg.aimed = spot
		leg.to = leg.to.lerp(leg.goal, 1.0 if leg.swing < 0.4 else 1.0 - exp(-delta * 50.0))
		_clear(leg)
		_swing(leg, place.basis * leg.out)
		if leg.swing >= 1.0:
			_set_down(leg, run)


## The foot of a leg that gives out slides from under the load, over the ground.
func _slide(leg: Leg, stands: Transform3D) -> void:
	var gone := _folded(leg)
	var by := stands.basis * leg.out * lerpf(SPLAY.x, SPLAY.y, leg.order) * (gone - leg.slid) * _scale
	if by.length_squared() < 0.0000000001:
		return
	leg.slid = gone
	leg.aimed += by
	var ground := _feel(stands, leg, leg.at + by)
	# Not up a wall or over an edge: there it stays where it is.
	if ground.held and (ground.normal as Vector3).dot(leg.normal) > STEEP and leg.at.distance_to(ground.position) < 0.05 * _scale:
		leg.at = ground.position
		leg.normal = ground.normal


func _neighbour_steps(leg: Leg) -> bool:
	for other in legs:
		if other != leg and not other.planted and other.home.distance_to(leg.home) < 1.1:
			return true
	return false


func _begin_step(leg: Leg, time: float, lift: float) -> void:
	leg.planted = false
	leg.swing = 0.0
	leg.time = maxf(time, 0.05)
	leg.lift = lift
	leg.from = leg.at
	leg.from_normal = leg.normal
	leg.to = leg.at
	leg.goal = leg.at
	leg.to_normal = leg.normal
	leg.held = false
	leg.over = 0.0
	leg.caught = false
	leg.stray = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * STRAY
	leg.time *= 1.0 - randf() * UNEVEN


## Where a foot is best put near `spot`: not on the side of a bump when there is a flat place beside it.
func _foothold(place: Transform3D, leg: Leg, spot: Vector3, along: Vector3) -> Dictionary:
	var best := _feel(place, leg, spot)
	if best.held and (best.normal as Vector3).dot(_up) > STEEP:
		return best
	var forward := along.normalized() if along.length_squared() > 0.1 else _heading
	var worth: float = (best.normal as Vector3).dot(_up) if best.held else -1.0
	for way: Vector3 in [forward, -forward, place.basis * -leg.out, place.basis * leg.out]:
		var other := _feel(place, leg, spot + way * CHOICE * _scale)
		if other.held and (other.normal as Vector3).dot(_up) > worth + 0.15:
			best = other
			worth = (other.normal as Vector3).dot(_up)
	return best


## How high the foot has to go to pass over what lies between its places.
func _clear(leg: Leg) -> void:
	if leg.swing > 0.6:
		return
	var up := _up
	for share: float in [0.3, 0.55, 0.8]:
		if share < leg.swing:
			continue
		var at := leg.from.lerp(leg.to, share)
		var hit := _probe(at + up * FEEL_UP * _scale, at)
		if not hit.is_empty():
			var needs := ((hit.position as Vector3) - at).dot(up) + PASS_OVER * _scale
			leg.over = maxf(leg.over, needs / (_scale * maxf(sin(PI * pow(share, 0.78)), 0.3)))
	leg.over = minf(leg.over, 1.0)


## The foot is off quickly, reaches out in an arc and stabs down.
func _swing(leg: Leg, out: Vector3) -> void:
	var w := leg.swing
	# It leaves the ground before it goes forward and is over its place before it comes down.
	var over := clampf((w - 0.06) / 0.86, 0.0, 1.0)
	over = over * over * over * (over * (over * 6.0 - 15.0) + 10.0)
	var rise := sin(PI * pow(w, 0.78))
	var up := leg.from_normal.lerp(leg.to_normal, w)
	up = up.normalized() if up.length_squared() > 0.01 else _up
	leg.shown_lift = maxf(leg.lift, leg.over) if w < 0.1 else lerpf(leg.shown_lift, maxf(leg.lift, leg.over), 0.35)
	var way := leg.to - leg.from
	leg.at = leg.from.lerp(leg.to, over) + (up * 0.4 + _up * 0.6) * rise * leg.shown_lift * _scale
	leg.at += out * sin(PI * w) * ROUND_ABOUT * minf(way.length() / _scale, 1.0) * _scale
	leg.peel = way.limit_length(1.0) * sin(TAU * w) * 0.55
	leg.normal = up


func _set_down(leg: Leg, run: float) -> void:
	leg.planted = true
	leg.to = leg.goal
	leg.at = leg.to
	leg.normal = leg.to_normal
	leg.peel = Vector3.ZERO
	leg.felt = _touches(leg)
	leg.slid = _folded(leg) if _sprawled else 0.0
	if not leg.held:
		return
	var strength := lerpf(0.35, 1.0, run)
	# The body gives a little to each step, over the leg that takes it.
	_off_speed -= _up * 0.09 * strength * (2.2 if weak and leg.order < 0.35 else 1.0) * _scale
	var side := leg.at - _centre
	_lean_speed += (side - _up * side.dot(_up)).normalized() * 0.1 * strength
	stepped.emit(leg.at, strength)


## Whether there is anything right where the toes are.
func _touches(leg: Leg) -> bool:
	var off := leg.normal * 0.05 * _scale
	return not _probe(leg.at + off, leg.at - off).is_empty()


## The ground for a foot at `spot`: under it, round the edge if there is none, or on the wall in its way.
func _feel(place: Transform3D, leg: Leg, spot: Vector3) -> Dictionary:
	var s := _scale
	var hip := place * (leg.hip * s)
	var over := spot + _up * FEEL_UP * s
	# A wall between the body and the spot: up on it.
	var wall := _probe(hip, over)
	if not wall.is_empty():
		var on_wall := _probe(hip, hip.lerp(spot, 1.15) + _up * 0.3 * s)
		if not on_wall.is_empty():
			wall = on_wall
		return {"position": wall.position, "normal": wall.normal, "held": true}
	var hit := _probe(over, spot - _up * FEEL_DOWN * s)
	if not hit.is_empty():
		return {"position": hit.position, "normal": hit.normal, "held": true}
	# Past an edge: back under it, onto the other side.
	var below := spot - _up * 0.45 * s
	hit = _probe(below, below + (place.origin - spot).normalized() * 1.3 * s)
	if not hit.is_empty() and hip.distance_to(hit.position) < (leg.lengths.x + leg.lengths.y + leg.lengths.z) * 0.97 * s:
		return {"position": hit.position, "normal": hit.normal, "held": true}
	return {"position": spot - _up * 0.12 * s, "normal": _up, "held": false}


func _probe(from: Vector3, to: Vector3) -> Dictionary:
	if probe.is_valid():
		return probe.call(from, to)
	if from.is_equal_approx(to) or not _model.is_inside_tree():
		return {}
	return _model.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _take_off(place: Transform3D) -> void:
	var back := place.affine_inverse()
	for leg in legs:
		leg.loose = back * leg.at / _scale
		# The legs push off to their full length before they come up.
		leg.loose_speed = Vector3.DOWN * (3.4 - leg.front * 0.8) + leg.out * -0.6
	_off_speed += _up * 0.6 * _scale


func _land() -> void:
	# How hard it comes down is the fall's speed, whatever the size; how far it gives is the body's.
	var hard := clampf(-_velocity.dot(_up) / 12.0, 0.12, 1.0)
	if _velocity.length() > 14.0:
		hard = 1.0
	_off_speed -= _up * lerpf(1.2, 5.2, hard) * _scale
	_lean_speed += _pull.limit_length(1.0) * -1.5 * hard
	_phase = 0.0
	for leg in legs:
		_begin_step(leg, lerpf(0.05, 0.11, leg.order), 0.04)
	landed.emit(hard)


## In the air the legs hang on springs: stretched by the jump, drawn up, spread to land.
func _dangle(delta: float, place: Transform3D, leaping: bool) -> void:
	var s := _scale
	var back := place.affine_inverse()
	var v := back.basis * _velocity
	var sinking := clampf(-_velocity.dot(_up) / 9.0, -1.0, 1.0)
	var soon := _probe(_centre, _centre + _velocity * 0.16 - _up * 0.9 * s)
	for leg in legs:
		var goal := _home(leg)
		if leaping:
			# An arrow: the hind legs trail, the front ones are held ready to grab.
			goal = leg.hip + leg.out * (0.75 if leg.front > 0.0 else 0.5) + Vector3(0.0, -0.45, -0.5 * leg.front + 0.3)
		else:
			goal += leg.out * lerpf(-0.24, 0.16, sinking * 0.5 + 0.5) + Vector3.UP * lerpf(0.02, 0.36, sinking * 0.5 + 0.5)
			goal -= v.limit_length(8.0) * Vector3(0.03, 0.0, 0.03)
			goal += Vector3(sin(_clock * 6.0 + leg.order * TAU), cos(_clock * 5.0 + leg.order * TAU), 0.0) * 0.025
		if not soon.is_empty():
			# They reach for what comes.
			goal = goal.lerp(leg.home + leg.out * 0.1 + Vector3.DOWN * 0.12, 0.8)
		if not alive:
			goal = goal.lerp(leg.hip + leg.out * 0.35 + Vector3.DOWN * 0.5, 0.7)
		leg.loose_speed += ((goal - leg.loose) * FOOT_SPRING.x * FOOT_SPRING.x
			- leg.loose_speed * 2.0 * FOOT_SPRING.x * FOOT_SPRING.y) * delta
		leg.loose += leg.loose_speed * delta
		leg.at = place * (leg.loose * s)
		leg.normal = place.basis.y
		leg.peel = Vector3.ZERO
		leg.planted = false
		leg.swing = 1.0


## Sets the three segments of a leg so that its toes are at leg.at.
func _bend(leg: Leg, place: Transform3D) -> void:
	var s := _scale
	var hip := place * (leg.hip * s)
	var out := place.basis * leg.out
	var up := place.basis.y
	var l1 := leg.lengths.x * s
	var l2 := leg.lengths.y * s
	var l3 := leg.lengths.z * s
	var toes := leg.at
	var full := (l1 + l2 + l3) * 0.985
	if toes.distance_to(hip) > full:
		toes = hip + (toes - hip).normalized() * full
	# The foot stands on the ground, tipped towards the hip; the farther it has to reach, the more.
	var home := (hip - toes).normalized()
	var limp := out * LIMP * _folded(leg) if _sprawled else Vector3.ZERO
	var stands := (leg.normal * 0.85 + up * 0.35 + home * 0.3 + leg.peel - limp
		+ (up + out * 0.5) * leg.upright * 2.5).normalized()
	# Tipped no more than it takes to bring the ankle within reach, and no less: by steps the knee would jump each time
	# the breathing of the body takes a stretched leg across one.
	var reach := (l1 + l2) * 0.985
	var span := toes.distance_to(hip)
	var tip := (span * span + l3 * l3 - reach * reach) / maxf(2.0 * span * l3, 0.000001)
	stands = SurfaceWalk.turned(home, stands, acos(clampf(tip, -1.0, 1.0)))
	var ankle := toes + stands * l3
	var way := ankle - hip
	var far := clampf(way.length(), absf(l1 - l2) + 0.02 * s, (l1 + l2) * 0.998)
	way = way.normalized() if way.length_squared() > 0.000001 else out
	var pole := up + out * 0.35
	pole = pole - way * pole.dot(way)
	pole = pole.normalized() if pole.length_squared() > 0.0001 else up
	var near := clampf((l1 * l1 + far * far - l2 * l2) / (2.0 * l1 * far), -1.0, 1.0)
	var knee := hip + way * near * l1 + pole * sqrt(1.0 - near * near) * l1
	ankle = hip + way * far
	var across := way.cross(pole).normalized()
	leg.knee = knee
	leg.ankle = ankle
	_aim_segment(leg, 0, leg.thigh, hip, knee - hip, across)
	_aim_segment(leg, 1, leg.shin, knee, ankle - knee, across)
	_aim_segment(leg, 2, leg.foot, ankle, toes - ankle, across)


## A leg over an edge stands its foot up until the edge is no longer in its shin.
func _clear_shin(leg: Leg, delta: float) -> void:
	var cut := _grounded and leg.held and (not _probe(leg.knee, leg.ankle).is_empty()
		or not _probe(leg.ankle, leg.ankle.lerp(leg.at, 0.7)).is_empty())
	if cut:
		leg.upright = lerpf(leg.upright, 1.0, 1.0 - exp(-delta * 25.0))
		leg.caught = leg.planted
	# Standing, a shin that has been caught stays up: let down again it would only be caught again, over and over.
	elif not (leg.caught and leg.planted and _velocity.length() < STILL * _scale):
		leg.upright = move_toward(leg.upright, 0.0, delta * 1.2)


func _aim_segment(leg: Leg, i: int, node: Node3D, at: Vector3, way: Vector3, across: Vector3) -> void:
	node.global_transform = Transform3D((_axes(across, way) * leg.frames[i].transposed() * leg.bases[i]).scaled(Vector3.ONE * _scale), at)


func _set_body(place: Transform3D) -> void:
	_body.global_transform = Transform3D(place.basis.scaled(Vector3.ONE * _scale), place.origin) * _body_rest


# --- The turret ----------------------------------------------------------------

func _turn_turret(delta: float) -> void:
	if _mount == null:
		return
	var aim := _mount.global_basis.orthonormalized().inverse() * _aim
	var droop := _fold if not alive else rest
	var turn := _turn
	if Vector2(aim.x, aim.z).length() > 0.12:  # straight up or down it stays as it is turned
		turn = atan2(-aim.x, -aim.z)
	turn += _glance.x
	var tilt := clampf(asin(clampf(aim.y, -1.0, 1.0)) + _glance.y, -0.5, 1.35)
	tilt = lerpf(tilt, -0.45, droop)
	if stunned:
		turn += sin(_clock * 7.0) * 0.2
		tilt = -0.25
	if not alive:
		turn = _turn + _spasm * 0.35 * _spasm_way
		tilt += _spasm * 0.3
	var steps := _spring_steps(delta)
	var dt := delta / steps
	for i in steps:
		var way := wrapf(turn - _turn, -PI, PI)
		_turn_speed += (way * AIM_SPRING.x * AIM_SPRING.x - _turn_speed * 2.0 * AIM_SPRING.x * AIM_SPRING.y) * dt
		_turn_speed = clampf(_turn_speed, -28.0, 28.0)
		_turn = wrapf(_turn + _turn_speed * dt, -PI, PI)
		_tilt_speed += ((tilt - _tilt) * AIM_SPRING.x * AIM_SPRING.x - _tilt_speed * 2.0 * AIM_SPRING.x * AIM_SPRING.y) * dt
		_tilt += _tilt_speed * dt


## How many steps a frame of this length is taken in by the turret's springs.
static func _spring_steps(delta: float) -> int:
	return maxi(ceili(delta / SPRING_STEP - 0.01), 1)


func _step_turrets(delta: float) -> void:
	_since_shot += delta
	var steps := _spring_steps(delta)
	var dt := delta / steps
	for i in steps:
		_kick_speed += (-_kick * RECOIL_SPRING.x * RECOIL_SPRING.x - _kick_speed * 2.0 * RECOIL_SPRING.x * RECOIL_SPRING.y) * dt
		_kick += _kick_speed * dt
	spin_for = maxf(spin_for - delta, 0.0)
	var goal := 34.0 if spin_for > 0.0 else 0.0
	_spin = lerpf(_spin, goal, 1.0 - exp(-delta * (6.0 if goal > 0.0 else 1.6)))
	var at_rest := resting if _turrets.has(resting) else _first
	if alive and _next != at_rest and _since_shot > BACK_TO_FIRST and (spin_for <= 0.0 or at_rest != _first):
		_show(at_rest)
	if _swap < 1.0:
		_swap = minf(_swap + delta / SWAP_TIME, 1.0)
		if _shown != _next and _swap >= 0.4:
			if _turrets.has(_shown):
				(_turrets[_shown] as Turret).node.visible = false
			_shown = _next
			(_turrets[_shown] as Turret).node.visible = true
			_off_speed -= _up * 0.7 * _scale  # it snaps into the socket
	var t: Turret = _turrets.get(_shown)
	if t == null:
		return
	# Down into the socket with a twist, and the next one up past the mark.
	var sunk := 0.0
	var twist := 0.0
	if _swap < 0.4:
		sunk = pow(_swap / 0.4, 2.0)
		twist = sunk * 1.6
	elif _swap < 1.0:
		var k := (_swap - 0.4) / 0.6
		sunk = 1.0 - _overshoot(k)
		twist = -1.9 * (1.0 - _overshoot(k))
	var size := maxf(1.0 - 0.8 * sunk, 0.05)
	t.node.transform = Transform3D(Basis(Vector3.UP, _turn + twist).scaled(Vector3(lerpf(1.0, size, 0.5), size, lerpf(1.0, size, 0.5))),
		Vector3.DOWN * 0.26 * maxf(sunk, 0.0))
	if t.gun:
		var rest := t.gun_rest
		# One that rests raised (a mortar) follows the aim only in part.
		var raised := rest.basis.get_euler().x
		var tilt := _tilt if raised < 0.3 else _tilt * 0.35
		t.gun.transform = Transform3D(Basis(Vector3.RIGHT, tilt + clampf(_kick, 0.0, 0.3) * 0.5) * rest.basis, rest.origin)
		t.gun.translate_object_local(Vector3(0.0, 0.0, clampf(_kick, -0.05, 0.3)))
	if t.barrels:
		t.barrels.rotate_object_local(Vector3.FORWARD, _spin * delta)
	for i in t.slides.size():
		for step in steps:
			t.back_speed[i] += (-t.back[i] * 676.0 - t.back_speed[i] * 31.0) * dt
			t.back[i] = clampf(t.back[i] + t.back_speed[i] * dt, -0.02, 0.11)
		t.slides[i].position = t.rests[i] + Vector3(0.0, 0.0, t.back[i])
	for turret: Turret in _turrets.values():
		_cool(turret, delta)


## Red barrels: an overlay of light from their tips down, there only while they are warm.
func _cool(t: Turret, delta: float) -> void:
	if t.heat <= 0.0:
		return
	t.heat = maxf(t.heat - delta * COOLING, 0.0)
	var shows := t.heat > 0.12
	if shows and t.glows.is_empty():
		for mi in t.hot:
			var look := ShaderMaterial.new()
			look.shader = HEAT_SHADER
			var box := mi.mesh.get_aabb()
			look.set_shader_parameter("tip", box.position.z)
			look.set_shader_parameter("root", box.end.z)
			t.glows.append(look)
	for i in t.glows.size():
		t.hot[i].material_overlay = t.glows[i] if shows else null
		t.glows[i].set_shader_parameter("heat", t.heat)


## The seams of the hull light up when it runs over its pace: a second pass on its dark surfaces.
func _show_seams() -> void:
	var on := _drive > 0.01
	if on and _seams.is_empty() and _body is MeshInstance3D:
		var body := _body as MeshInstance3D
		for i in body.mesh.get_surface_count():
			var mat := body.get_active_material(i) as ShaderMaterial
			if mat == null or not mat.resource_name.contains("frame"):
				continue
			var own := mat.duplicate() as ShaderMaterial
			var glow := ShaderMaterial.new()
			glow.shader = SEAM_SHADER
			own.next_pass = glow
			_seams.append([body, i, own])
	for seam: Array in _seams:
		var mesh := seam[0] as MeshInstance3D
		mesh.set_surface_override_material(seam[1], seam[2] if on else null)
		var glow := (seam[2] as ShaderMaterial).next_pass as ShaderMaterial
		glow.set_shader_parameter("amount", _drive)
		glow.set_shader_parameter("tint", drive_color)


static func _overshoot(k: float) -> float:
	var c := 2.2
	return 1.0 + (c + 1.0) * pow(k - 1.0, 3.0) + c * pow(k - 1.0, 2.0)


## Its lights: they gutter out as it goes down dead and flare up with every short circuit; uneasy when it is badly hurt.
func _shine(delta: float) -> void:
	_light = move_toward(_light, 1.0 if alive else 0.0, delta / (0.7 if alive else FALL_TIME))
	var light := _light
	if not alive and _light > 0.0 or stunned:
		light *= 0.35 + 0.65 * absf(sin(_clock * 31.0) * sin(_clock * 13.0))
	elif weak:
		light *= 0.55 + 0.45 * absf(sin(_clock * 4.0))
	light += clampf(_kick, 0.0, 0.3) * 1.5 + (_spin / 34.0) * 0.5
	if not alive:
		light += _spasm * 0.8
	var drive := 1.0 if overdriven and alive else 0.0
	if drive > 0.0 or _drive > 0.0:
		_drive = move_toward(_drive, drive, delta * (4.0 if drive > 0.0 else 1.4))
		light *= 1.0 + _drive * (1.2 + 0.4 * sin(_clock * 11.0))
		_show_seams()
	for i in _glows.size():
		_glows[i].set_shader_parameter("emission_energy", _glow_full[i] * light)


# --- Vectors -------------------------------------------------------------------

## The axes of a segment: across the leg's plane, along the segment, and their cross.
static func _axes(across: Vector3, way: Vector3) -> Basis:
	var y := way.normalized()
	var x := (across - y * across.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


## A body with this up and front (-Z).
static func _axes_of(up: Vector3, front: Vector3) -> Basis:
	var z := -front.normalized()
	var x := up.cross(z).normalized()
	return Basis(x, up, x.cross(up))


## `v` laid on the plane across `n`; what is left of `other` if `v` stands on it.
static func _level(v: Vector3, n: Vector3, other: Vector3) -> Vector3:
	for way: Vector3 in [v, other, Vector3.FORWARD, Vector3.RIGHT]:
		var flat := way - n * way.dot(n)
		if flat.length_squared() > 0.02:
			return flat.normalized()
	return n.cross(Vector3.UP).normalized()
