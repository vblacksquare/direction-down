class_name EnemyAppearFx
extends Node3D
## Client: the game's two ways for an enemy to come into the world, "enemy_rise" (the ground cracks with a dim cold
## light, earth and stones are thrown up, soft dust settles) and "enemy_condense" (cold mist and sparks gather), for
## Fx. One under each parent: the cracks are one MultiMesh, the rest a FxMotes of its own, so that a wave of spawns
## takes nothing from the rings of the weapons. A wave is also capped: beyond FULL_AT_ONCE effects under way, and far
## from the camera, one is only its crack and a puff or two.
##
## args: "position" (the feet), "radius" and "height" of the body, metres, "seconds" it takes to appear, "size" (of the
## whole effect), "color" (of its cold light), "flat" (not on the terrain: the crack lies level at the feet).

const NAME := "EnemyAppearFx"
const CRACKS := 128
## Full effects under way at once; fewer in a busy fight (EffectLoad).
const FULL_AT_ONCE := 14
## Beyond these many under way a cheap one is only its crack.
const PUFFS_UP_TO := 60
const FAR := 45.0
## The cracks stay this long past the appearance.
const LINGER := 1.5
const COLD := Color(0.32, 0.62, 1.0)
const DUST := Color(0.23, 0.22, 0.225, 0.3)
const EARTH: Array[Color] = [Color(0.075, 0.062, 0.055), Color(0.11, 0.095, 0.085), Color(0.16, 0.16, 0.17)]
const MIST := Color(0.2, 0.28, 0.4, 0.34)

var _now := 0.0
var _cracks: MultiMeshInstance3D
var _look: ShaderMaterial
var _next := 0
var _cracks_until := 0.0
## When each effect under way ends: the full ones, and all of them.
var _full: Array[float] = []
var _all: Array[float] = []
var _motes: FxMotes


static func of(parent: Node3D) -> EnemyAppearFx:
	var found := parent.get_node_or_null(NAME) as EnemyAppearFx
	if found and not found.is_queued_for_deletion():
		return found
	var out := EnemyAppearFx.new()
	out.name = NAME
	parent.add_child(out)
	return out


func _init() -> void:
	_look = ShaderMaterial.new()
	_look.shader = preload("res://src/client/enemy_appear.gdshader")
	_look.render_priority = Level.WATER_PRIORITY - 1  # under everything else that is see-through
	GroundBlend.register(_look)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = GroundTracks._patch(8)
	mm.instance_count = CRACKS
	mm.visible_instance_count = 0
	_cracks = MultiMeshInstance3D.new()
	_cracks.multimesh = mm
	_cracks.material_override = _look
	_cracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Their height is known to the shader only.
	_cracks.custom_aabb = FxMotes.ANYWHERE
	_cracks.visible = false
	add_child(_cracks)
	_motes = FxMotes.new()
	_motes.name = FxMotes.NAME
	add_child(_motes)


func _process(delta: float) -> void:
	_now += delta
	if _cracks.visible:
		_look.set_shader_parameter("now", _now)
		if _now > _cracks_until:
			_cracks.visible = false
			_cracks.multimesh.visible_instance_count = 0
			_next = 0


## How much of an effect to show near `at`: 0 the crack alone, 1 a little, 2 all of it. Takes its place in the count.
func _room(at: Vector3, seconds: float) -> int:
	_full = _full.filter(func(end: float) -> bool: return end > _now)
	_all = _all.filter(func(end: float) -> bool: return end > _now)
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var near := camera == null or camera.global_position.distance_squared_to(to_global(at)) <= FAR * FAR
	var under_way := _all.size()
	_all.append(_now + seconds)
	if near and _full.size() < ceili(FULL_AT_ONCE * EffectLoad.level):
		_full.append(_now + seconds)
		return 2
	return 1 if near and under_way < PUFFS_UP_TO else 0


func _crack(at: Vector3, half: float, life: float, flat: bool, color: Color) -> void:
	var mm := _cracks.multimesh
	var i := _next
	_next = (i + 1) % CRACKS
	mm.visible_instance_count = maxi(mm.visible_instance_count, i + 1)
	mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(half, 1.0, half)), at))
	mm.set_instance_custom_data(i, Color(_now, life, 1.0 if flat else 0.0, randf()))
	_look.set_shader_parameter("glow", color)
	_look.set_shader_parameter("now", _now)
	_cracks_until = maxf(_cracks_until, _now + life)
	_cracks.visible = true


static func _around(spread: float) -> Vector3:
	var a := randf() * TAU
	return Vector3(cos(a), 0.0, sin(a)) * spread


## A walker coming up: the crack, two heaves of earth and stones, and dust as it shakes itself off.
static func rise(parent: Node3D, args: Dictionary) -> Node:
	var fx := of(parent)
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var size := float(args.get("size", 1.0))
	var radius := maxf(float(args.get("radius", 0.5)), 0.2) * size
	var height := maxf(float(args.get("height", 0.8)), 0.3) * size
	var seconds := maxf(float(args.get("seconds", 0.9)), 0.2)
	var color: Variant = args.get("color")
	var cold: Color = color if color != null else COLD
	var warm := bool(args.get("warmup", false))
	var room := fx._room(at, seconds + LINGER)
	fx._crack(at, maxf(radius * 2.5, 0.9), seconds + LINGER, bool(args.get("flat", false)), cold)
	if room == 0:
		return fx
	var motes := fx._motes
	var big := clampf(radius / 0.5, 0.7, 2.8)
	if room == 1:
		for i in 2:
			motes.puff(at + _around(radius * 0.6), _around(0.5) + Vector3(0.0, 0.5, 0.0), DUST, seconds,
				0.3 * big, 1.1 * big, 2.5, 0.15, 0.0, seconds * 0.35 * i)
		return fx
	var up := seconds * EnemyAppearView.UP_AT
	# The two heaves (EnemyAppearView.body).
	for heave: Array in [[0.02 * seconds, 1.0], [0.4 * seconds, 0.65]]:
		var wait: float = heave[0]
		var force: float = heave[1]
		for i in maxi(FxMotes.some(10.0 * big * force, at), 1 if warm else 0):
			var out := _around(1.0)
			var speed := randf_range(0.8, 2.3) * sqrt(big)
			var chip := randf_range(0.04, 0.11) * sqrt(big) * (0.6 + force * 0.4)
			motes.bit(at + out * radius * randf_range(0.5, 1.1) + Vector3(0.0, 0.05, 0.0),
				out * speed * 0.8 + Vector3(0.0, randf_range(1.6, 3.8) * sqrt(big) * force, 0.0), EARTH[i % EARTH.size()],
				Vector3(chip, chip * randf_range(0.6, 1.0), chip * randf_range(0.7, 1.3)), randf_range(0.8, 1.5), at.y,
				13.0, randf_range(6.0, 16.0), wait + randf() * 0.08)
		for i in maxi(FxMotes.some(4.0 * force, at), 1 if warm else 0):
			var out := _around(1.0)
			motes.puff(at + out * radius * 0.7 + Vector3(0.0, 0.1, 0.0), out * randf_range(0.3, 0.9) + Vector3(0.0, 0.8 * force, 0.0),
				DUST, randf_range(0.8, 1.3), 0.25 * big, randf_range(0.8, 1.3) * big, 2.8, 0.1, 0.0, wait)
	# Cold light seeping out of the cracks.
	for i in maxi(FxMotes.some(7.0, at), 1 if warm else 0):
		var out := _around(radius * randf_range(0.2, 1.4))
		motes.spark(at + out + Vector3(0.0, 0.04, 0.0), Vector3(out.x * 0.15, randf_range(0.5, 1.4), out.z * 0.15),
			cold.darkened(0.25), randf_range(0.4, 0.9), 0.012, 0.035, -0.4, 1.6, randf() * up)
	# Shaking itself off: a low ring of dust and grit, which then settles.
	for i in maxi(FxMotes.some(7.0, at), 1 if warm else 0):
		var out := Vector3(cos(TAU * i / 7.0), 0.0, sin(TAU * i / 7.0))
		motes.puff(at + out * radius + Vector3(0.0, height * randf_range(0.05, 0.3), 0.0), out * randf_range(1.0, 1.8),
			Color(DUST, 0.22), randf_range(1.0, 1.6), 0.22 * big, 0.95 * big, 3.2, -0.04, 0.0, up)
	for i in FxMotes.some(5.0 * big, at):
		var out := _around(1.0)
		motes.bit(at + out * radius * 0.6 + Vector3(0.0, height * randf_range(0.4, 0.8), 0.0),
			out * randf_range(1.0, 2.0) + Vector3(0.0, 0.8, 0.0), EARTH[i % EARTH.size()],
			Vector3.ONE * randf_range(0.025, 0.06), 1.0, at.y, 12.0, 10.0, up + randf() * 0.15)
	motes.lamp(at + Vector3(0.0, 0.35, 0.0), cold, 0.9, radius * 4.0 + 1.0, seconds)
	return fx


## A flyer gathering: mist and sparks drawn in to its middle, a small cold flash as it is whole.
static func condense(parent: Node3D, args: Dictionary) -> Node:
	var fx := of(parent)
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var size := float(args.get("size", 1.0))
	var radius := maxf(float(args.get("radius", 0.5)), 0.2) * size
	var height := maxf(float(args.get("height", 0.8)), 0.3) * size
	var seconds := maxf(float(args.get("seconds", 0.9)), 0.2)
	var color: Variant = args.get("color")
	var cold: Color = color if color != null else COLD
	var warm := bool(args.get("warmup", false))
	var room := fx._room(at, seconds + LINGER)
	var motes := fx._motes
	var middle := at + Vector3(0.0, height * 0.5, 0.0)
	var big := clampf(maxf(radius, height * 0.5) / 0.5, 0.7, 2.8)
	# A puff thrown with drag d comes to rest v / d further on: aimed to stop at the middle.
	var drag := 3.0
	var mist := 9 if room == 2 else 2
	for i in maxi(FxMotes.some(mist, at), 1 if warm or room == 0 else 0):
		var from := Vector3(randfn(0.0, 1.0), randfn(0.0, 0.6), randfn(0.0, 1.0)).normalized() * randf_range(1.0, 1.7) * (radius + 0.35)
		motes.puff(middle + from, -from * drag * 0.95, MIST, seconds * randf_range(0.85, 1.25), 0.95 * big, 0.3 * big,
			drag, 0.05, 0.25, seconds * 0.3 * randf())
	if room < 2:
		return fx
	drag = 3.6
	for i in maxi(FxMotes.some(12.0, at), 1 if warm else 0):
		var from := Vector3(randfn(0.0, 1.0), randfn(0.0, 0.8), randfn(0.0, 1.0)).normalized() * randf_range(1.6, 2.6) * (radius + 0.3)
		motes.spark(middle + from, -from * drag, cold, seconds * randf_range(0.45, 0.7), 0.016, 0.045, 0.0, drag,
			seconds * 0.45 * randf())
	for i in maxi(FxMotes.some(5.0, at), 1 if warm else 0):
		var from := Vector3(randfn(0.0, 1.0), randfn(0.0, 0.7), randfn(0.0, 1.0)).normalized() * randf_range(2.0, 3.0) * (radius + 0.3)
		motes.tracer(middle + from, middle + from * 0.15, Color(cold, 0.4), 0.012, from.length() * 2.6, from.length() * 0.3,
			0.0, seconds * 0.55 * randf())
	motes.star(middle, cold.lightened(0.35), (radius + 0.2) * 1.4, 0.22, seconds * 0.82)
	motes.lamp(middle, cold, 1.4, radius * 5.0 + 1.5, seconds + 0.15)
	return fx
