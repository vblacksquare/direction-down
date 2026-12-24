class_name ViewControl
## Client: what a mod's "camera.update" may take over besides distance and field of view: the camera's whole transform,
## hiding the followed hero, seeing through what stands in his way, and aiming that suits such a camera. The aim is
## still the yaw and pitch of the input frame, so the server learns it the way it always does. Applied last, over the
## camera's arm, the spectator camera and the evacuation's. A cutscene's camera (Scenes) goes over the mod's.

## Metres above the ground under the cursor that shots fly at, unless "aim_height" says otherwise.
const CURSOR_HEIGHT := 1.0
## Metres ahead of the hero a gamepad's right stick aims.
const STICK_REACH := 10.0
const RAY_LENGTH := 600.0


## The keys "camera.update" is given beside camera, distance, fov and delta; see the hook's description.
static func offer(ctx: Dictionary, local: Player, followed: Player) -> Dictionary:
	var at := followed.visual.global_position if followed.visual else followed.position
	var yaw := local.yaw + local.orbit.x
	var pitch := local.pitch + local.orbit.y
	if followed != local:
		yaw = local.camera_rig.global_rotation.y
		pitch = local.camera_rig.global_rotation.x
	ctx.merge({"transform": null, "hide_hero": false, "see_through": true, "aim": null, "aim_dir": null,
		"aim_cursor": false, "aim_height": CURSOR_HEIGHT, "move_yaw": null, "at": at, "eye": followed.eye(at, yaw), "yaw": yaw,
		"pitch": pitch, "pad": Gamepad.active, "stick": Gamepad.shape(Gamepad.stick(true),
			float(Settings.values.pad_deadzone_right), 1.0) if Gamepad.active else Vector2.ZERO,
		"placing": local.zone_aim != null and local.zone_aim.active()})
	return ctx


## Every frame, after the camera stands where the game puts it. ctx: what "camera.update" left, {} with no handler.
static func apply(local: Player, followed: Player, ctx: Dictionary) -> void:
	var camera := local.camera
	var transform: Variant = ctx.get("transform")
	var hide := bool(ctx.get("hide_hero", false))
	var scenes := local.world.scenes
	var scene: Dictionary = scenes.camera_pose(camera) if scenes and scenes.player else {}
	if not scene.is_empty():
		transform = scene.transform
		camera.fov = scene.fov
		hide = bool(scene.hide_hero)
	if transform is Transform3D:
		var wanted: Transform3D = transform
		camera.global_transform = Transform3D(wanted.basis.orthonormalized(), wanted.origin)
	local.hide_for_camera(followed if hide else null)
	var clears := not hide and scene.is_empty() and bool(ctx.get("see_through", true))
	var at := followed.visual.global_position if followed.visual else followed.position
	var above := followed.middle() - followed.position
	var middle: Variant = at + above if clears else null
	EnemyVeil.look_at(middle, followed.size_scale(), above.length())
	if local.world.enemy_view:
		local.world.enemy_view.watch(middle, followed.size_scale())
	var point: Variant = null
	local.move_yaw = NAN
	if followed == local and local.alive and not local.world.paused and scene.is_empty():
		point = _aim(local, ctx)
		var move: Variant = ctx.get("move_yaw")
		if move is float or move is int:
			local.move_yaw = float(move)
		elif point is Vector3 and transform is Transform3D:
			# The keys go by the screen: up is up, wherever the aim points.
			local.move_yaw = heading((transform as Transform3D).basis)
	if local.world.hud:
		# The crosshair stands where the aim is; the middle of the screen means nothing to such a camera.
		var seen := point is Vector3 and not camera.is_position_behind(point)
		local.world.hud.place_crosshair(camera.unproject_position(point) if seen else null)


## Turns the local player's aim as the mod asked; returns the point aimed at, null if it asked for nothing.
static func _aim(local: Player, ctx: Dictionary) -> Variant:
	var point: Variant = null
	if ctx.get("aim") is Vector3:
		point = ctx.aim
	elif ctx.get("aim_dir") is Vector3:
		if not (ctx.aim_dir as Vector3).is_zero_approx():
			point = local.eye() + (ctx.aim_dir as Vector3).normalized() * STICK_REACH
	elif bool(ctx.get("aim_cursor", false)):
		point = _stick_point(local, ctx) if ctx.get("pad", false) else _cursor_point(local, ctx)
	if point is Vector3:
		var aim := angles(local, point)
		local.yaw = aim.x
		local.pitch = aim.y
	return point


## Yaw (x) and pitch (y) that point the local player's aim at `point`. It aims from the shoulder, which turns with the
## yaw, hence the rounds.
static func angles(local: Player, point: Vector3) -> Vector2:
	var yaw := local.yaw
	var pitch := local.pitch
	for i in 4:
		var d := point - local.eye(local.position, yaw)
		var flat := Vector2(d.x, d.z).length()
		if flat > 0.05:
			yaw = atan2(-d.x, -d.z)
		pitch = clampf(atan2(d.y, flat), -1.4, 1.3)
	return Vector2(yaw, pitch)


## The yaw a camera with this basis looks along, a camera straight above too.
static func heading(basis: Basis) -> float:
	var right := basis.x
	return atan2(-right.z, right.x)


## The ray of the mouse cursor through a camera that stands at `from` with vertical field of view `fov`.
static func cursor_ray(viewport: Viewport, from: Transform3D, fov: float) -> Vector3:
	var size := viewport.get_visible_rect().size
	var at := viewport.get_mouse_position() if size.x > 0.0 else Vector2.ZERO
	var half := tan(deg_to_rad(fov) * 0.5)
	var x := (at.x / maxf(size.x, 1.0) * 2.0 - 1.0) * half * size.x / maxf(size.y, 1.0)
	var y := (1.0 - at.y / maxf(size.y, 1.0) * 2.0) * half
	return (from.basis * Vector3(x, y, -1.0)).normalized()


## The first point of the level along a ray, else where it meets the height `floor_y`, else null.
static func ground_hit(world: World, origin: Vector3, dir: Vector3, floor_y: float) -> Variant:
	var space := world.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + dir * RAY_LENGTH, 1))
	if not hit.is_empty():
		return hit.position
	return Plane(Vector3.UP, floor_y).intersects_ray(origin, dir)


static func _cursor_point(local: Player, ctx: Dictionary) -> Variant:
	var camera := local.camera
	var from := camera.global_transform
	var hit: Variant = ground_hit(local.world, from.origin,
		cursor_ray(camera.get_viewport(), from, camera.fov), local.position.y)
	if hit == null:
		return null
	# A place for a zone is the ground itself; shots fly at chest height over it.
	return hit + Vector3.UP * (0.0 if ctx.get("placing", false) else float(ctx.get("aim_height", CURSOR_HEIGHT)))


## The right stick aims its way as the screen shows it; let go, the walking stick does; still, the aim stays.
static func _stick_point(local: Player, ctx: Dictionary) -> Variant:
	var stick: Vector2 = ctx.get("stick", Vector2.ZERO)
	if stick == Vector2.ZERO:
		stick = Gamepad.shape(Gamepad.stick(false), float(Settings.values.pad_deadzone_left), 1.0).normalized()
	var turn := heading(local.camera.global_basis)
	var dir := Basis(Vector3.UP, turn) * Vector3(stick.x, 0.0, stick.y)
	if stick == Vector2.ZERO:
		dir = Basis(Vector3.UP, local.yaw) * Vector3.FORWARD
	var reach := STICK_REACH * (stick.length() if ctx.get("placing", false) and stick != Vector2.ZERO else 1.0)
	var at := local.position + dir * reach
	if ctx.get("placing", false) and local.world.level:
		return Vector3(at.x, local.world.level.height_at(at.x, at.z), at.z)
	# Level with the eye: flat ahead.
	return Vector3(at.x, local.eye().y, at.z)
