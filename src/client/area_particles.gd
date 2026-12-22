class_name AreaParticles
extends MultiMeshInstance3D
## Sparks rising from areas of a model (MountPoints.areas): a whole leg, only the blade's edge... They are born on
## the surface as it is posed right now and live in the world, so a moving hero trails them. A child of the
## skeleton. One draw call; the few dozen sparks are moved here, which also works in every renderer.

## Sparks per square metre of the area, and the fewest and the most an area has at once.
const DENSITY := 140.0
const FEWEST := 14
const MOST := 160
const LIFE := 0.9
const SIZE := 0.035
## Metres a second: off the surface, and up.
const OUT := 0.12
const RISE := 0.3
## A bone shrunk below this is put away (ThrowLayer hides the polearm so).
const HIDDEN := 0.5

## The weapon drawn away from the body, in the weapon bone's space: while it is there its sparks come from it.
var weapon_away: Node3D
var color := Color.WHITE
## How many are in the air.
var shown := 0

var _skeleton: Skeleton3D
var _zones: Array[MountPoints.Zone] = []
var _sums: PackedFloat32Array = []  # of the zones' areas
var _poses: Dictionary = {}  # bone name -> its pose, in the skeleton's space
var _bones: Dictionary = {}  # bone name -> index
var _at: PackedVector3Array = []
var _speed: PackedVector3Array = []
var _age: PackedFloat32Array = []  # below 0: waits that long to be born; from 1 on: gone
var _rng := RandomNumberGenerator.new()


## names: areas of `points`; ones it does not have are left out. Null when none is left.
static func attach(sk: Skeleton3D, points: MountPoints, names: Array, p_color: Color) -> AreaParticles:
	var out := AreaParticles.new()
	var total := 0.0
	for name: String in names:
		for zone in points.zones(name):
			if zone not in out._zones:
				out._zones.append(zone)
				total += zone.area
				out._sums.append(total)
				for bone in zone.bones:
					out._bones[bone] = sk.find_bone(bone)
	if out._zones.is_empty():
		out.free()
		return null
	out._skeleton = sk
	out.color = p_color
	out._make(clampi(roundi(total * DENSITY), FEWEST, MOST))
	sk.add_child(out)
	return out


static func make_multimesh(count: int) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var look := ShaderMaterial.new()
	look.shader = preload("res://src/client/area_particles.gdshader")
	quad.material = look
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = count
	return mm


func _make(count: int) -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = make_multimesh(count)
	multimesh.visible_instance_count = 0
	_at.resize(count)
	_speed.resize(count)
	_age.resize(count)
	for i in count:
		_age[i] = -_rng.randf()


func _ready() -> void:
	# The pose as the skeleton's modifiers leave it can only be read then.
	_skeleton.skeleton_updated.connect(_read_pose)
	_read_pose()


func _read_pose() -> void:
	for bone: String in _bones:
		_poses[bone] = _skeleton.get_bone_global_pose(_bones[bone])


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	advance(delta)


func advance(delta: float) -> void:
	var count := mini(roundi(_age.size() * float(Settings.values.particle_amount) * EffectLoad.level), _age.size())
	var middle := _skeleton.global_position
	global_transform = Transform3D(Basis(), middle)
	var box := AABB()
	shown = 0
	for i in _age.size():
		var was := _age[i]
		var age := was + delta / LIFE
		if age >= 1.0 or was < 0.0 and age >= 0.0:
			age = -1.0 if i >= count or not _born(i) else fposmod(age, 1.0)
		_age[i] = age
		if age < 0.0:
			continue
		_at[i] += _speed[i] * delta
		var here := _at[i] - middle
		var size := SIZE * (1.0 - 0.6 * age)
		multimesh.set_instance_transform(shown, Transform3D(Basis.from_scale(Vector3.ONE * size), here))
		multimesh.set_instance_color(shown, Color(color, smoothstep(0.0, 0.15, age) * (1.0 - age)))
		box = box.expand(here) if shown > 0 else AABB(here, Vector3.ZERO)
		shown += 1
	multimesh.visible_instance_count = shown
	custom_aabb = box.grow(SIZE)


## Puts spark i on the surface. False when that place is not there now.
func _born(i: int) -> bool:
	var zone := _zones[mini(_sums.bsearch(_rng.randf() * _sums[-1]), _zones.size() - 1)]
	var k := _rng.randi() % zone.bones.size()
	var from: Transform3D
	if zone.weapon and is_instance_valid(weapon_away):
		from = weapon_away.global_transform
	else:
		from = _skeleton.global_transform * (_poses[zone.bones[k]] as Transform3D)
		if from.basis.x.length() < HIDDEN:
			return false
	_at[i] = from * zone.places[k]
	_speed[i] = (from.basis * zone.normals[k]).normalized() * OUT + Vector3.UP * RISE * _rng.randf_range(0.5, 1.0)
	return true
