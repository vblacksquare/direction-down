class_name AimAssist
## Help for aiming with a gamepad, on the client only: near an enemy the camera turns slower, and while the player
## walks or turns it is pulled a little towards it. It only moves the camera; the server checks hits as ever.
## Settings.pad_aim_assist is the strength, 0 is off. A mod changes or cancels it in the "pad.aim_assist" hook
## {player, target (position or null), scale, pull, strength, cancel}.

## Enemies farther than this are not helped with, metres.
const RANGE := 45.0
const PLAYER_RADIUS := 0.4
## How much of the turning speed is taken away at full strength, with the crosshair on an enemy.
const SLOW := 0.55
## The pull at full strength, rad/s.
const PULL := 0.35
## How far outside an enemy's outline the slowing and the pull reach, radians.
const SLOW_MARGIN := 0.07
const PULL_MARGIN := 0.105


## {scale, pull}: what to multiply the turning with and what to add to it this frame (yaw, pitch; radians).
static func for_player(player: Player, moving: bool, delta: float) -> Dictionary:
	var out := {"scale": 1.0, "pull": Vector2.ZERO}
	var strength := float(Settings.values.pad_aim_assist)
	var world := player.world
	if strength <= 0.0 or not player.alive or world.paused or world.enemy_view == null:
		return out
	var from := player.eye()
	var space := player.get_world_3d().direct_space_state if player.is_inside_tree() else null
	var targets: Array = world.enemy_view.aim_targets(from, RANGE, world.boss_view,
		Basis.from_euler(Vector3(player.pitch, player.yaw, 0.0)) * Vector3.FORWARD)
	# Players of other teams are aimed at like enemies.
	if world.teams.active:
		var mine := world.teams.team_of(player.peer_id)
		for other: Player in world.players.values():
			if other.alive and Teams.apart(mine, world.teams.team_of(other.peer_id)):
				targets = targets + [[other.middle(), PLAYER_RADIUS * other.size_scale()]]
	var target := pick(from, player.yaw, player.pitch, targets, space)
	if target.is_empty():
		return out
	out = assist(from, player.yaw, player.pitch, target, strength, moving, delta)
	if Hooks.has_handlers("pad.aim_assist"):
		var ctx := Hooks.emit("pad.aim_assist", {"player": player, "target": target[0], "scale": out.scale,
			"pull": out.pull, "strength": strength, "cancel": false})
		out = {"scale": 1.0, "pull": Vector2.ZERO} if ctx.cancel else {"scale": ctx.scale, "pull": ctx.pull}
	return out


## The target [centre, radius] the crosshair is nearest to, counted from its outline, of those a wall does not
## hide; [] when none is near.
static func pick(from: Vector3, yaw: float, pitch: float, targets: Array, space: PhysicsDirectSpaceState3D = null) -> Array:
	var ahead := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD
	var best: Array = []
	var best_off := PULL_MARGIN
	for t: Array in targets:
		var to: Vector3 = t[0] - from
		var dist := to.length()
		if dist < 0.5 or dist > RANGE:
			continue
		var off := ahead.angle_to(to) - atan2(float(t[1]), dist)
		if off >= best_off:
			continue
		if space and space.intersect_ray(PhysicsRayQueryParameters3D.create(from, t[0], 1)):
			continue
		best = t
		best_off = off
	return best


static func assist(from: Vector3, yaw: float, pitch: float, target: Array, strength: float, moving: bool,
		delta: float) -> Dictionary:
	var to: Vector3 = target[0] - from
	var ahead := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD
	var off := ahead.angle_to(to) - atan2(float(target[1]), to.length())
	var near := clampf(1.0 - off / SLOW_MARGIN, 0.0, 1.0)
	var out := {"scale": 1.0 - SLOW * strength * near, "pull": Vector2.ZERO}
	if not moving or off >= PULL_MARGIN:
		return out
	var want := Vector2(wrapf(atan2(-to.x, -to.z) - yaw, -PI, PI), atan2(to.y, Vector2(to.x, to.z).length()) - pitch)
	# Never past the middle of the enemy.
	out.pull = want.limit_length(PULL * strength * delta)
	return out
