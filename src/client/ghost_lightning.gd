class_name GhostLightning
extends MeshInstance3D
## A bolt of lightning made of ghostly liquid, the space his arm is made of, thrown from the hero's right hand: it is at its target almost at
## once, writhes there while the charge lasts, splashes over what it hit, then goes slack, breaks into drops and
## is gone. The shape is built once; its life is the shader's (ghost_lightning.gdshader). It frees itself.
## Only the look: the server has hit already.

## Metres per second the liquid runs out from the hand; a far target is reached in REACH_TIME all the same.
const SPEED := 260.0
const REACH_TIME := 0.07
## Seconds it holds after reaching the target, and seconds it takes to dry up after that.
const HOLD := 0.14
const DRY := 0.3
## The drops outlive it by this much.
const DROPS_TIME := 0.5

## Half the width of the bolt at the hand and at the target, metres.
const HALF_WIDTH := 0.19
const HALF_WIDTH_END := 0.24
## Metres between its kinks (more on a long bolt, so there are never more than MAX_KINKS) and how far a kink
## throws it aside.
const KINK := 0.9
const MAX_KINKS := 48
const KINK_ASIDE := 0.42
## Branches: one for this many metres of the bolt, up to MAX_BRANCHES.
const BRANCH_EVERY := 3.0
const MAX_BRANCHES := 7
## The splash where it hits and the one round the hand it leaves (GhostSplash.burst).
const SPLASH := 1.25
const HAND_SPLASH := 0.4
## Its light on what is round the hand and the target: brightness, metres, seconds. Left out in a crowded fight, below
## this EffectLoad.level.
const LIGHT := 5.0
const LIGHT_RANGE := 6.0
const LIGHT_TIME := 0.22
const LIGHT_LOAD := 0.6
## The near end follows the hand no further than this, metres: more is a teleport.
const MAX_PULL := 2.5
const COLOR := Color(0.3, 0.85, 1.0)  # of the drops
const SHADER := preload("res://src/client/ghost_lightning.gdshader")

## The same for every burst of drops: made once, not at every hit.
static var _drop: SphereMesh
static var _shrink: Curve

var _look: ShaderMaterial
var _color: Variant = null  # a mod's, or null
var _hand: Callable  # () -> Vector3, where the hand is now; may be invalid
var _from := Vector3.ZERO
var _way := Vector3.ZERO  # from there to the target
var _length := 0.0
var _time := 0.0
var _reached := 0.0  # the moment it gets there
var _start := randf() * 50.0  # of the shader's clock
var _skin := 0.0  # metres before its end where the body it hit begins
var _power := 1.0
var _hand_splash: GhostSplash
var _drops: CPUParticles3D
var _splashed := false
var _dripped := false


## Strikes from `from` to `to` (global). hand: a Callable that tells where the hand is, for the bolt to stay on it.
## skin: how far before `to`, the middle of the body it hits, that body begins. power: how thick and bright it is.
static func strike(parent: Node3D, from: Vector3, to: Vector3, hand := Callable(), skin: float = 0.0,
		power: float = 1.0) -> GhostLightning:
	if from.distance_to(to) < 0.05:
		return null
	var bolt := GhostLightning.new()
	bolt._hand = hand
	bolt._skin = skin
	bolt._power = power
	parent.add_child(bolt)
	bolt._build(from, to)
	return bolt


## A mod's colour (Fx): the liquid, its splashes, its drops and its light.
func tint(color: Color) -> void:
	_color = color
	_look.set_shader_parameter("tint", color)
	if is_instance_valid(_hand_splash):
		_hand_splash.tint(color)
	_drops.material_override = Palette.unshaded(color)
	for lamp: OmniLight3D in find_children("*", "OmniLight3D", false, false):
		lamp.light_color = color


## The bolt's way, from zero to `to`: kinks thrown aside by turns, their corners rounded, as liquid would.
static func path(to: Vector3) -> PackedVector3Array:
	var length := to.length()
	var dir := to / length
	var side := across(dir)
	var up := side.cross(dir)
	var kinks := clampi(ceili(length / KINK), 3, MAX_KINKS)
	var aside := minf(KINK_ASIDE * maxf(1.0, length / kinks / KINK), length * 0.08)
	var raw := PackedVector3Array([Vector3.ZERO])
	var turn := 1.0 if randf() < 0.5 else -1.0
	for i in range(1, kinks):
		var p := to * ((i + randf_range(-0.3, 0.3)) / kinks)
		p += side * turn * aside * randf_range(0.4, 1.0) + up * aside * randf_range(-0.9, 0.9)
		raw.append(p)
		turn = -turn
	raw.append(to)
	var out := PackedVector3Array([Vector3.ZERO])
	for i in range(1, raw.size() - 1):
		out.append(raw[i].lerp(raw[i - 1], 0.2))
		out.append(raw[i].lerp(raw[i + 1], 0.2))
	out.append(to)
	return out


func _build(from: Vector3, to: Vector3) -> void:
	global_transform = Transform3D(Basis.IDENTITY, from)
	_from = from
	var way := to - from
	_way = way
	_length = way.length()
	_reached = minf(_length / SPEED, REACH_TIME)
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	material_override = _look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var im := ImmediateMesh.new()
	mesh = im
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var main := path(way)
	ribbon(im, main, 0.0, HALF_WIDTH * _power, HALF_WIDTH_END * _power, _length)
	_branches(im, main, way / _length)
	im.surface_end()
	# The shader widens and moves the ribbon.
	extra_cull_margin = MAX_PULL + 1.0

	_hand_splash = GhostSplash.burst(get_parent(), from, -way, HAND_SPLASH * _power)
	_light(Vector3.ZERO)
	_drops = drop_burst(self, clampi(roundi(_length * 1.5), 6, 40), Vector3.DOWN, 180.0, Vector2(0.2, 1.1))
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_drops.emission_points = main
	_process(0.0)


func _process(delta: float) -> void:
	_time += delta
	var spent := _time - _reached - HOLD  # above zero: drying
	if spent > DRY + DROPS_TIME:
		queue_free()
		return
	_look.set_shader_parameter("clock", _start + _time)
	# A metre more than its length once it is there: the shader thins what is just behind the front.
	_look.set_shader_parameter("front", (_length + 1.0) * minf(1.0, _time / _reached))
	_look.set_shader_parameter("charge", 1.0 - smoothstep(_reached + HOLD * 0.4, _reached + HOLD + DRY * 0.4, _time))
	_look.set_shader_parameter("dry", clampf(spent / DRY, 0.0, 1.0))
	if spent <= 0.0 and _hand.is_valid():
		var pull := ((_hand.call() as Vector3) - _from).limit_length(MAX_PULL)
		_look.set_shader_parameter("pull", pull)
		if is_instance_valid(_hand_splash):
			_hand_splash.global_position = _from + pull
	if not _splashed and _time >= _reached:
		_splashed = true
		var dir := _way / _length
		var at := _way - dir * minf(_skin, _length * 0.5)
		var splash := GhostSplash.burst(get_parent(), _from + at, dir, SPLASH * _power)
		if _color != null:
			splash.tint(_color)
		_light(at - dir * 0.3)
	if not _dripped and spent >= 0.0:
		_dripped = true
		_drops.emitting = _drops.visible


## A flash of its light at `at` (from the hand).
func _light(at: Vector3) -> void:
	if EffectLoad.level < LIGHT_LOAD:
		return
	var lamp := OmniLight3D.new()
	lamp.light_color = COLOR if _color == null else _color
	lamp.omni_range = LIGHT_RANGE
	lamp.light_energy = LIGHT * _power * float(Settings.values.effects_intensity) * Access.flash()
	add_child(lamp)
	lamp.position = at
	var fade := lamp.create_tween()
	fade.tween_property(lamp, "light_energy", 0.0, LIGHT_TIME).set_ease(Tween.EASE_IN)
	fade.tween_callback(lamp.queue_free)


## Thin offshoots that leave the bolt forward and end in nothing.
func _branches(im: ImmediateMesh, main: PackedVector3Array, dir: Vector3) -> void:
	var count := clampi(roundi(_length / BRANCH_EVERY), 1, MAX_BRANCHES)
	var side := across(dir)
	for i in count:
		var root := main[clampi(roundi((i + randf_range(0.3, 0.9)) / count * (main.size() - 1)), 1, main.size() - 2)]
		var out := side.rotated(dir, randf() * TAU)
		var reach := minf(randf_range(0.7, 1.9), _length * 0.3)
		var points := PackedVector3Array([root])
		for k in range(1, 5):
			var bend := out * (0.55 if k % 2 == 1 else 0.95)
			points.append(points[-1] + (dir + bend).normalized() * reach * 0.25)
		ribbon(im, points, root.dot(dir), HALF_WIDTH * 0.5 * _power, 0.0)


## A ribbon for ghost_lightning.gdshader along points, `along` metres from the hand at its start. distance: for the
## bolt itself, how far apart its ends are; they are both held in place. 0: only the start is, the end writhes.
static func ribbon(im: ImmediateMesh, points: PackedVector3Array, along: float, width: float, width_end: float,
		distance: float = 0.0) -> void:
	var last := points.size() - 1
	var corners: Array[Array] = []  # [point, the way it runs, metres from the hand, half width, writhing]
	for i in last + 1:
		if i > 0:
			along += points[i].distance_to(points[i - 1])
		var way := (points[mini(i + 1, last)] - points[maxi(i - 1, 0)]).normalized()
		var t := float(i) / last
		var free := minf(1.0, 8.0 * t * (1.0 - t)) if distance > 0.0 else t
		corners.append([points[i], way, along, lerpf(width, width_end, t), free])
	# The kinks make the way longer than the distance: measure it in metres of distance, as `front` is.
	var stretch := distance / along if distance > 0.0 else 1.0
	for i in last:
		for c: Array in [[i, -1.0], [i, 1.0], [i + 1, 1.0], [i, -1.0], [i + 1, 1.0], [i + 1, -1.0]]:
			var v: Array = corners[c[0]]
			im.surface_set_normal(v[1])
			im.surface_set_uv(Vector2(float(v[2]) * stretch, c[1]))
			im.surface_set_uv2(Vector2(v[3], v[4]))
			im.surface_add_vertex(v[0])


static func across(dir: Vector3) -> Vector3:
	return dir.cross(Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT).normalized()


## Drops of the liquid under `parent`, thrown once when `emitting` is set.
static func drop_burst(parent: Node3D, count: int, dir: Vector3, spread: float, speed: Vector2) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var share := float(Settings.values.effects_intensity) * float(Settings.values.particle_amount) * EffectLoad.level
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.visible = share > 0.0
	p.amount = maxi(1, roundi(count * share))
	p.lifetime = DROPS_TIME
	p.direction = dir.normalized()
	p.spread = spread
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = Vector3(0.0, -14.0, 0.0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	if _drop == null:
		_shrink = Curve.new()
		_shrink.add_point(Vector2(0.0, 1.0))
		_shrink.add_point(Vector2(1.0, 0.0))
		_drop = SphereMesh.new()
		_drop.radius = 0.03
		_drop.height = 0.06
		_drop.radial_segments = 8
		_drop.rings = 4
		_drop.material = Palette.unshaded(COLOR)
	p.scale_amount_curve = _shrink
	p.mesh = _drop
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p
