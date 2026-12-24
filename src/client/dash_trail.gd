class_name DashTrail
extends SkeletonModifier3D
## What a dash leaves behind: liquid and gas kicked back from under the driving foot, images of the hero that fall
## apart where he has been, and streaks torn off his limbs and the air round him. No rings: everything points the way
## he went. Goes last on the skeleton, as it copies the finished pose. Player.play_dash() arms it, advance() it every
## frame.

## Images of the hero left on the way, metres between them, and seconds each takes to fall apart.
const IMAGES := 4
const IMAGE_EVERY := 1.35
const IMAGE_LIFE := 0.42
## Seconds a streak stays in the air, and for how long after the push they are drawn.
const STREAK_LIFE := 0.3
const DRAWN_FOR := 0.45
## Drawn slower than this (m/s) he leaves nothing; a longer step than JUMP (metres) is a teleport.
const FAST := 10.0
const JUMP := 4.0
## An ability that was used but has not pushed off by now (s) will not.
const ARMED_FOR := 0.6
## What streaks are torn off: [bone, a point in its space, half the width in metres].
const LIMBS := [["foot.R", Vector3.ZERO, 0.055], ["hand.R", Vector3.ZERO, 0.045], ["polearm", PlayerAnimator.BLADE_TIP, 0.04]]
## Streaks of plain air round the body, and half their width.
const WIND := 7
const WIND_WIDTH := 0.011
## The grass bends this far to the sides of his way, metres.
const PRESS := 0.7

var _sk: Skeleton3D
## Everything drawn stays in the world: it hangs on this node, outside the model.
var _world: Node3D
var _images: Array[Skeleton3D] = []
var _image_age: Array[float] = []
var _next_image := 0
var _look: ShaderMaterial  # of the images
var _hair_look: ShaderMaterial
var _streaks: MeshInstance3D
## Per streak: {"bone", "at", "width", "points": [[position, age], ...] oldest first}. The bone -1: beside the body.
var _lines: Array[Dictionary] = []
var _drops: GPUParticles3D
var _color := GroundRibbon.COLOR
var _size := 1.0  # of the streaks' width
var _duration := 1.0  # how long it stays
var _armed := 0.0
var _pushed := false
var _time := INF  # since the push
var _last := Vector3.INF
var _walked := 0.0  # since the last image
var _way := Vector3.FORWARD
var _grounded := false


## sk: the hero's skeleton, of which this is a child; world: what the trail hangs on, it must not be part of the model.
func setup(sk: Skeleton3D, world: Node) -> void:
	_sk = sk
	_world = Node3D.new()
	_world.name = "DashTrail"
	_world.top_level = true
	world.add_child(_world)
	_look = ShaderMaterial.new()
	_look.shader = preload("res://src/client/dash_image.gdshader")
	_hair_look = _look.duplicate()
	_hair_look.set_shader_parameter("strength", 0.3)
	for i in IMAGES:
		_images.append(_make_image())
		_image_age.append(INF)
	_streaks = MeshInstance3D.new()
	_streaks.mesh = ImmediateMesh.new()
	var streak := ShaderMaterial.new()
	streak.shader = preload("res://src/client/dash_streak.gdshader")
	_streaks.material_override = streak
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(_streaks)
	_drops = _make_drops()
	_world.add_child(_drops)
	_set_color(_color)
	active = false


## For the warm-up: everything a dash draws, standing where `body` (a hero's model under `stage`) does, or the first
## dash of a match has it all compiled.
static func sample(stage: Node3D, body: Node3D) -> void:
	var skeletons := body.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var trail := DashTrail.new()
	(skeletons[0] as Skeleton3D).add_child(trail)
	trail.setup(skeletons[0], stage)
	trail._push(Vector3.BACK)
	for i in IMAGES:
		trail._leave_image()
	for line in trail._lines:
		for i in 3:
			(line.points as Array).append([body.global_position + Vector3(0.1 * i, 1.0, 0.0), 0.0])
	trail.advance(0.0, false, Vector3.BACK, false)


## The next push leaves a trail of this colour; size widens its streaks, duration makes it stay longer.
func arm(color: Color, size: float = 1.0, duration: float = 1.0) -> void:
	_armed = ARMED_FOR
	_size = size
	_duration = duration
	_set_color(color)


## pushed: the push-off is over and the burst carries him along `way`; grounded: he goes over the ground.
func advance(delta: float, pushed: bool, way: Vector3, grounded: bool) -> void:
	_grounded = grounded
	_armed = maxf(_armed - delta, 0.0)
	if pushed and not _pushed and _armed > 0.0:
		_armed = 0.0
		_push(way.normalized())
	_pushed = pushed
	if _time == INF:
		return
	delta /= _duration
	_time += delta
	for i in IMAGES:
		_image_age[i] += delta
		var left := 1.0 - _image_age[i] / IMAGE_LIFE
		_images[i].visible = left > 0.0
		if left > 0.0:
			for part: MeshInstance3D in _images[i].get_children():
				part.set_instance_shader_parameter("left", left)
	var alive := false
	for line in _lines:
		var points: Array = line.points
		for p: Array in points:
			p[1] += delta
		while not points.is_empty() and points[0][1] >= STREAK_LIFE:
			points.pop_front()
		alive = alive or not points.is_empty()
	_draw()
	active = _time < DRAWN_FOR
	if not active and not alive and not _images.any(func(image: Skeleton3D) -> bool: return image.visible):
		_time = INF


## How many images and streaks are to be seen now (for tests).
func shown() -> Vector2i:
	return Vector2i(_images.filter(func(image: Skeleton3D) -> bool: return image.visible).size(),
		_lines.filter(func(line: Dictionary) -> bool: return (line.points as Array).size() > 1).size())


func _push(way: Vector3) -> void:
	_way = way
	_time = 0.0
	_last = Vector3.INF
	_walked = IMAGE_EVERY  # the first image is the push itself
	active = true
	var much := float(Settings.values.effects_intensity) * EffectLoad.level
	_lines.clear()
	for limb: Array in LIMBS:
		var bone := _sk.find_bone(limb[0])
		if bone >= 0:
			_lines.append({"bone": bone, "at": limb[1], "width": limb[2], "points": []})
	var side := way.cross(Vector3.UP)
	var winds := roundi(WIND * much)
	for i in winds:
		var turn := TAU * (i + randf() * 0.7) / winds
		var out := randf_range(0.45, 0.95)
		_lines.append({"bone": -1, "at": side * cos(turn) * out + Vector3.UP * (0.95 + sin(turn) * out * 0.85)
			- way * randf_range(0.0, 0.9), "width": WIND_WIDTH * randf_range(0.6, 1.4), "points": []})
	var foot := _sk.global_position
	if _sk.find_bone("foot.R") >= 0:
		foot = _sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("foot.R")).origin
	if _grounded:
		foot = GroundMarks.on_ground(_world, foot)
	(_drops.process_material as ParticleProcessMaterial).direction = (Vector3.UP * 0.55 - way).normalized()
	_drops.global_position = foot + Vector3.UP * 0.06
	_drops.amount_ratio = clampf(much * float(Settings.values.particle_amount), 0.0, 1.0)
	_drops.restart()
	if randf() < much:
		GhostGas.kick(_world, foot + Vector3.UP * 0.12, -way)


func _process_modification_with_delta(delta: float) -> void:
	if _sk == null or _time > DRAWN_FOR or delta <= 0.0:
		return
	var at := _sk.global_position
	var step := at - _last if _last != Vector3.INF else Vector3.ZERO
	var first := _last == Vector3.INF
	_last = at
	if first:
		_leave_image()
	if step.length() > JUMP:
		for line in _lines:
			(line.points as Array).clear()
		return
	if not first and step.length() / delta < FAST:
		return
	for line in _lines:
		var point: Vector3 = at + line.at
		if line.bone >= 0:
			point = _sk.global_transform * (_sk.get_bone_global_pose(line.bone) * (line.at as Vector3))
		(line.points as Array).append([point, 0.0])
	_walked += step.length()
	if _walked >= IMAGE_EVERY:
		_leave_image()
	if _grounded:
		for i in ceili(step.length() / PRESS):
			GroundMarks.press(at - step.normalized() * PRESS * i, PRESS)


## The hero as he is this moment stays behind.
func _leave_image() -> void:
	_walked = 0.0
	if EffectLoad.level * float(Settings.values.effects_intensity) < 0.5 and _next_image % 2 == 1:
		_next_image = (_next_image + 1) % IMAGES
		return  # a busy fight: every other one
	var image := _images[_next_image]
	image.global_transform = _sk.global_transform
	for bone in _sk.get_bone_count():
		image.set_bone_pose(bone, _sk.get_bone_pose(bone))
	_image_age[_next_image] = 0.0
	_next_image = (_next_image + 1) % IMAGES


func _make_image() -> Skeleton3D:
	var image := Skeleton3D.new()
	for bone in _sk.get_bone_count():
		image.add_bone(_sk.get_bone_name(bone))
		image.set_bone_parent(bone, _sk.get_bone_parent(bone))
		image.set_bone_rest(bone, _sk.get_bone_rest(bone))
	image.visible = false
	_world.add_child(image)
	for mi: MeshInstance3D in _sk.find_children("*", "MeshInstance3D", false, false):
		if mi.skin == null or mi.mesh == null:
			continue
		var part := MeshInstance3D.new()
		part.mesh = mi.mesh
		part.skin = mi.skin
		part.transform = mi.transform
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		image.add_child(part)
		part.skeleton = NodePath("..")
		for i in mi.mesh.get_surface_count():
			var own := mi.mesh.surface_get_material(i)
			var kind := own.resource_name if own else ""
			# The hand that flies off with the polearm is not to be seen on him either.
			part.set_surface_override_material(i, _hidden() if kind == "ghost_hand" else
				_hair_look if kind == "hair" else _look)
		part.set_instance_shader_parameter("left", 0.0)
	return image


static func _hidden() -> Material:
	var none := StandardMaterial3D.new()
	none.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	none.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
	return none


## Long drops of the liquid thrown back from under the foot.
func _make_drops() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 34
	p.lifetime = 0.5
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-6.0, -2.0, -6.0), Vector3(12.0, 6.0, 12.0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.1
	process.spread = 32.0
	process.initial_velocity_min = 3.0
	process.initial_velocity_max = 10.0
	process.damping_min = 2.0
	process.damping_max = 6.0
	process.gravity = Vector3(0.0, -15.0, 0.0)
	process.scale_min = 0.4
	process.scale_max = 1.3
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	process.scale_curve = shrink_tex
	p.process_material = process
	var drop := SphereMesh.new()
	drop.radius = 0.022
	drop.height = 0.2
	drop.radial_segments = 6
	drop.rings = 4
	p.draw_pass_1 = drop
	return p


func _set_color(color: Color) -> void:
	_color = color
	if _look:
		_look.set_shader_parameter("color", color)
		_hair_look.set_shader_parameter("color", color)
		(_streaks.material_override as ShaderMaterial).set_shader_parameter("color", color)
		_drops.material_override = Palette.unshaded(color)


## The streaks as strips the shader turns to the camera. NORMAL: along the streak; UV: how much of its life is left,
## and the side (-1, 1); UV2: half the width here, and metres along it.
func _draw() -> void:
	var im := _streaks.mesh as ImmediateMesh
	im.clear_surfaces()
	var lines := _lines.filter(func(line: Dictionary) -> bool: return (line.points as Array).size() > 1)
	_streaks.visible = not lines.is_empty()
	if lines.is_empty():
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for line: Dictionary in lines:
		var points: Array = line.points
		var along := 0.0
		for i in points.size() - 1:
			var next := along + (points[i][0] as Vector3).distance_to(points[i + 1][0])
			for corner: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, -1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
				var k := i + corner.x
				var before: Vector3 = points[maxi(k - 1, 0)][0]
				var after: Vector3 = points[mini(k + 1, points.size() - 1)][0]
				var tangent := (after - before).normalized() if after != before else _way
				# Pointed at both ends.
				var share := float(k) / (points.size() - 1)
				var width: float = line.width * _size * smoothstep(0.0, 0.5, share) * (1.0 - smoothstep(0.85, 1.0, share) * 0.8)
				im.surface_set_normal(tangent)
				im.surface_set_uv(Vector2(1.0 - float(points[k][1]) / STREAK_LIFE, corner.y))
				im.surface_set_uv2(Vector2(width, next if corner.x == 1 else along))
				im.surface_add_vertex(points[k][0])
			along = next
	im.surface_end()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_world):
		_world.queue_free()
