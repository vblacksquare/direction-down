class_name FaceSteam
extends GPUParticles3D
## Steam rising off the hero's blank face: soft wisps born in front of it that drift up and thin out. They
## live in the world, not on the head, so a running hero leaves them trailing behind. The emitter follows
## the head bone's position and turn, since the particles' own directions are in the world.

## A point on the face's front in the skeleton's rest pose (the model faces -Z).
const FACE_FRONT := Vector3(0.0, 1.6, -0.1)

## How much of it rises, 0 to 1: none off a dead face.
var strength := 1.0
var _skeleton: Skeleton3D
var _bone := -1


## Adds the steam to the skeleton, riding on its head bone.
static func attach(sk: Skeleton3D) -> FaceSteam:
	var steam := FaceSteam.new()
	steam._skeleton = sk
	steam._bone = sk.find_bone("head")
	sk.add_child(steam)
	return steam


func _init() -> void:
	top_level = true
	amount = 18
	lifetime = 1.9
	local_coords = false
	draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	visibility_aabb = AABB(Vector3(-2.0, -1.0, -2.0), Vector3(4.0, 4.0, 4.0))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.04, 0.07, 0.01)
	process.direction = Vector3.UP
	process.spread = 28.0
	process.initial_velocity_min = 0.08
	process.initial_velocity_max = 0.2
	process.gravity = Vector3(0.0, 0.1, 0.0)
	process.damping_min = 0.15
	process.damping_max = 0.3
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.3
	process.turbulence_noise_scale = 3.0
	process.turbulence_influence_min = 0.03
	process.turbulence_influence_max = 0.05
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -25.0
	process.angular_velocity_max = 25.0
	process.scale_min = 0.6
	process.scale_max = 1.1
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.45))
	grow.add_point(Vector2(1.0, 1.5))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	process.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.18, 0.6, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	process.color_ramp = fade_tex
	process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	var puff := ShaderMaterial.new()
	puff.shader = Palette.STEAM
	quad.material = puff
	draw_pass_1 = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _ready() -> void:
	if _skeleton:
		_skeleton.skeleton_updated.connect(_follow)
		_follow()


func _follow() -> void:
	if _bone < 0 or not is_inside_tree():  # the skeleton may update once more while its scene is taken away
		return
	amount_ratio = float(Settings.values.particle_amount) * EffectLoad.level * strength
	emitting = strength > 0.0
	var rest := _skeleton.get_bone_global_rest(_bone)
	var point := _skeleton.get_bone_global_pose(_bone) * rest.affine_inverse() * FACE_FRONT
	global_position = _skeleton.global_transform * point
