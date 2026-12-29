class_name EvacuationView
extends Node3D
## Client: the way off the planet as the player sees it. During the boss fight the sight over the boss point unfolds with
## the health the boss has lost (BossView.state) and locks on; then come the landing zone, the void fog, the departure and
## the shot that burns the sector, all by the run's clock from what the server sent once (Evacuation.state()). Nothing
## here hits or poisons.
## A test bot keeps the state and draws nothing.

## How much of the sight unfolds in a second, at most: a big hit plays out as a movement too. Faster once the boss is dead.
const DEPLOY_SPEED := 0.22
const DEPLOY_SPEED_LAST := 0.9
const FOLD_SPEED := 0.7
## It shows this much as soon as the boss is on its way.
const DEPLOY_FIRST := 0.1
## A part of the sight snaps in place at each of these (see orbital_sight.gdshader).
const PARTS: Array[float] = [0.1, 0.32, 0.55, 0.78, 0.98]
## Seconds: the sight and the zone are gone after the shot, the zone comes up, the fog appears.
const SIGHT_FADE := 0.4
const ZONE_TIME := 1.6
const FOG_TIME := 3.0
## How fast the fog makes up for a countdown that changed: all but a twentieth of the way in 3 / EBB_RATE seconds.
const EBB_RATE := 3.0
## The last seconds before the shot: the sight flares, and the gun is heard winding up (as long as its sound).
const ALARM_TIME := 10.0
const WINDUP := 3.0
const HUSH := 0.8
## Who leaves is gone this many seconds after the departure; the camera goes up with them to where the sector is seen
## burning, metres behind and above the zone.
const GONE_AFTER := 0.7
## Strikes of the ship's machinery before it takes off with everybody aboard, one a second.
const STRIKES := 3
const VIEW_BACK := 58.0
const VIEW_UP := 46.0
## The shot shakes the camera, less the further away; metres.
const SHAKE_REACH := 160.0
## The fog is heard from this many metres.
const WIND_REACH := 45.0
## Seconds the clock may be off before it jumps instead of gliding.
const CLOCK_JUMP := 0.5
const FOG_COLOR := Color(0.62, 0.38, 1.0)

var world: World
## As Evacuation.state().
var state := {"stage": "none", "center": Vector3.ZERO, "radius": 9.0, "opens_at": 0.0, "leaves_at": 0.0, "ends_at": 0.0,
	"time": 1.0, "ready_time": 0.0, "hurried": false, "poison_time": 0.0, "rush": 1.0, "fog_from": 0.0, "fog_start": 0.0,
	"burn": 1.0, "saved": []}
var sight: OrbitalSight
var fog: VoidFog
var fire: Hellfire
## How much of the sight is unfolded, 0 to 1.
var deploy := 0.0
## World.run_time, running on evenly between the snapshots.
var clock := 0.0
var _killing := false
## Metres the fog is still short of where the server has it, after the countdown changed under it.
var _ebb := 0.0
## Seconds since the run ended: the run's clock stands, the fire goes on.
var _after := 0.0
## Seconds since the departure in the last frame.
var _since := -INF
## The fog's own sound, louder the nearer it is; null without sound.
var _wind: AudioStreamPlayer
## The last second the ship has struck, and the time that was left then.
var _struck := STRIKES + 1
var _struck_at := 0.0
var _wind_loud := 1.0
## Under a vault: where the camera goes up to, and the departure it was chosen for (its "ends_at").
var _perch := Vector3.ZERO
var _perch_for := -INF


## `rest`, if given, is awaited between the parts and may let a frame be drawn behind the loading screen: then this
## has to be awaited too.
func setup(p_world: World, rest := Callable()) -> void:
	world = p_world
	if world.is_bot:
		return
	sight = OrbitalSight.new()
	add_child(sight)
	fog = VoidFog.new()
	add_child(fog)
	if rest.is_valid():
		await rest.call()
	fire = Hellfire.new()
	add_child(fire)
	var heard := Node.new()  # not a Node3D: it is heard from all round
	add_child(heard)
	_wind = Sfx.loop("void_fog", heard) as AudioStreamPlayer
	if _wind:
		_wind_loud = _wind.volume_linear
		_wind.volume_linear = 0.0
	level_changed()


## The level has been replaced.
func level_changed() -> void:
	deploy = 0.0
	_perch_for = -INF
	if sight:
		sight.position = world.boss_view.point()
		sight.settle(world.level.height_at, sight.position)
		fire.settle(world.level.height_at, world.level.outer_half)


func apply(p_state: Dictionary) -> void:
	var before: String = state.stage
	var voters: Array = state.get("home", [])
	var front := fog_radius()
	var turned: bool = before == "leaving" and p_state.stage == "leaving" \
		and bool(state.get("hurried", false)) != bool(p_state.get("hurried", false))
	state = p_state
	# The fog draws back, or in, as a movement and not as a jump.
	if turned:
		_ebb = front - Evacuation.fog_radius(state, clock)
	elif state.stage != "leaving":
		_ebb = 0.0
	if state.get("home", []).size() > voters.size():
		_toast("HUD_EVACUATION_VOTED", Palette.PLAYER_NEON)
	if state.stage == before:
		return
	clock = world.run_time
	_killing = Evacuation.fog_kills(state, clock)
	_since = _since_departure()
	print("[client] evacuation: %s" % state.stage)
	if world.is_bot:
		return
	match state.stage:
		"charge":
			Sfx.play_at("sight_part", state.center)
		"open":
			Sfx.play_at("sight_part", state.center)
			_toast("HUD_EVACUATION_OPEN", Palette.PLAYER_NEON)
		"leaving":
			_toast("HUD_EVACUATION_FOG", FOG_COLOR)
			Sfx.play("evacuation_alarm")
			Music.set_boss(true)
		"burning":
			_toast("HUD_EVACUATION_BURN", Palette.DANGER)
			if before == "leaving" and not state.saved.is_empty():
				Sfx.play("ship_liftoff")
	if before == "leaving":
		Music.set_boss(false)


## What the player in the zone is told ("" for nothing).
func prompt(p: Player) -> String:
	if world.run_over:
		return ""
	var key := Binds.hint("interact")
	if Journey.on() and state.stage == "leaving" and p.alive and Evacuation.in_zone(state, p.position):
		# Nothing is offered while a press would not count as a vote yet.
		if world.run_time - float(state.leaves_at) < Evacuation.SAME_WISH:
			return ""
		return Describe.t("HUD_EVACUATION_VOTE_ON" if (state.get("home", []) as Array).has(p.peer_id)
			else "HUD_EVACUATION_VOTE_HOME") % key
	if not Evacuation.can_leave(state, p):
		return ""
	# With everybody here the countdown is cut short as it starts.
	var time := float(state.time)
	if Evacuation.all_in_zone(state, world.players.values()):
		time = minf(time, state.ready_time)
	return Describe.t("HUD_EVACUATION_LEAVE_NEXT" if Journey.on() else "HUD_EVACUATION_LEAVE") % [key, time_text(time)]


## Where the ship is bound, as the HUD words it ("" without a journey or before the countdown): the vote of those in
## the zone, which are those it would take now.
func course() -> String:
	if not Journey.on() or state.stage not in ["leaving", "burning"]:
		return ""
	var aboard: Array = state.get("saved", [])
	if state.stage == "leaving":
		aboard = []
		for p: Player in world.players.values():
			if p.alive and Evacuation.in_zone(state, p.position):
				aboard.append(p.peer_id)
	var voters: Array = state.get("home", [])
	var votes := aboard.filter(func(id: int) -> bool: return id in voters).size()
	var home := Evacuation.goes_home(voters, aboard)
	if state.stage == "burning":
		return Describe.t("HUD_EVACUATION_BOUND_HOME" if home else "HUD_EVACUATION_BOUND_NEXT")
	return Describe.t("HUD_EVACUATION_COURSE_HOME" if home else "HUD_EVACUATION_COURSE_NEXT") % [votes, aboard.size()]


## Whether this player has left the planet: nobody sees them any more.
func took(p: Player) -> bool:
	return state.stage in ["burning", "over"] and state.saved.has(p.peer_id) and _since_departure() > GONE_AFTER


## The camera of whoever left (or watches one who did) rises from `own` and looks down at the burning sector.
func camera_from(own: Transform3D, followed: Player) -> Transform3D:
	if state.stage not in ["burning", "over"] or not state.saved.has(followed.peer_id):
		return own
	var back := Vector3(own.basis.z.x, 0.0, own.basis.z.z).normalized()
	if back == Vector3.ZERO:
		back = Vector3.BACK
	var eye: Vector3 = state.center + back * VIEW_BACK + Vector3.UP * VIEW_UP
	if world.level.has_vault():
		# Chosen once, as the ship leaves: chosen anew with every turn of the view, it leapt from wall to wall.
		if _perch_for != float(state.ends_at):
			_perch_for = float(state.ends_at)
			_perch = _eye_under_vault(back)
		eye = _perch
	var above := Transform3D(Basis.looking_at(state.center + Vector3.UP * 4.0 - eye), eye)
	return own.interpolate_with(above, smoothstep(0.0, Evacuation.LIFT, _since_departure()))


## Under a vault there is no sky to rise into, and from above the rock nothing of the sector is seen: the camera goes
## as far back and as high as the cave lets it, turning aside from a wall that stands near.
func _eye_under_vault(back: Vector3) -> Vector3:
	var level := world.level
	var center: Vector3 = state.center
	var way := back
	var reach := 0.0
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, PI]:
		var aside := back.rotated(Vector3.UP, turn)
		var far := 0.0
		while far < VIEW_BACK and level.room(center.x + aside.x * (far + 2.0), center.z + aside.z * (far + 2.0)) > 9.0:
			far += 2.0
		# A turn has to be well worth it.
		if far > reach + 6.0:
			reach = far
			way = aside
	var eye := center + way * reach
	# Low enough to look in under the broken roof that hangs over a hole, not down on it from above.
	eye.y = level.height_at(eye.x, eye.z) + minf(level.room(eye.x, eye.z) - 2.5, reach * 0.36 + 3.0)
	# Nor may the rock between stand before what is looked at.
	var aim := center.y + 4.0
	for i in range(3, 11):
		var share := i / 10.0
		var between := center.lerp(eye, share)
		eye.y = minf(eye.y, aim + (level.ceiling(between.x, between.z, 1.0) - 1.0 - aim) / share)
	# Short of whatever else is in the way: hanging rock, a column.
	var from := Vector3(center.x, aim, center.z)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, eye, 1))
	if not hit.is_empty() and from.distance_to(hit.position) > 12.0:
		eye = (hit.position as Vector3).move_toward(from, 1.0)
	return eye


## The void fog is everywhere further than this from the zone's centre; INF without fog.
func fog_radius() -> float:
	return Evacuation.fog_radius(state, clock) + _ebb


func time_left() -> float:
	return Evacuation.time_left(state, clock)


static func time_text(seconds: float) -> String:
	var t := ceili(seconds)
	return "%d:%02d" % [t / 60, t % 60]


func _process(delta: float) -> void:
	if world == null:
		return
	clock += delta
	if absf(clock - world.run_time) > CLOCK_JUMP:
		clock = world.run_time
	else:
		clock = lerpf(clock, world.run_time, 1.0 - exp(-4.0 * delta))
	if world.run_over:
		clock = minf(clock, world.run_time)
		_after += delta
	else:
		_after = 0.0
	_ebb *= exp(-EBB_RATE * delta)
	if world.is_bot:
		return
	sight.advance(delta)
	_show_sight(delta)
	_show_fog()
	_show_fire()
	_strike_machinery()


## Everybody is aboard: the ship's own machinery strikes each of the last seconds, three at most.
func _strike_machinery() -> void:
	var left: float = float(state.ends_at) - clock
	if state.stage != "leaving" or not state.hurried or world.run_over:
		_struck = STRIKES + 1
		return
	# The count began again (a vote cuts it anew): so do the strikes.
	if left > _struck_at + 0.5:
		_struck = STRIKES + 1
	var second := ceili(left)
	if second >= 1 and second <= STRIKES and second < _struck:
		_struck = second
		_struck_at = left
		Sfx.play("ship_strike")


## Seconds since the ship took those in the zone; below 0 before it has.
func _since_departure() -> float:
	return clock + _after - float(state.ends_at) if state.stage in ["leaving", "burning", "over"] else -INF


func _show_sight(delta: float) -> void:
	var stage: String = world.boss_view.state.stage
	var before := deploy
	deploy = move_toward(deploy, wanted(), delta * _deploy_speed())
	for part in PARTS:
		if before < part and deploy >= part:
			Sfx.play_at("sight_part", sight.position)
	var opened := clock - float(state.opens_at)
	var shot := _since_departure() - Evacuation.LIFT
	var lock_on := 0.0
	if state.stage == "charge":
		lock_on = smoothstep(-1.4, -0.1, opened)
	elif state.stage != "none":
		lock_on = 1.0
	# Before the fight only the mark is there, and only where a boss will come.
	var mark := 1.0 if deploy > 0.0 or (stage == "idle" and BossFight.has_point()) else 0.0
	var left := 1.0 - smoothstep(0.0, SIGHT_FADE, shot)
	# A breath before the shot: the light dies down, then it falls.
	var hush := smoothstep(-HUSH, -HUSH * 0.4, shot) if shot < 0.0 else 0.0
	sight.show_sight(deploy, lock_on, mark * left, smoothstep(-ALARM_TIME, 0.0, shot), hush)
	sight.show_shot(shot)
	var zone := smoothstep(0.0, ZONE_TIME, opened) if state.stage in ["open", "leaving", "burning", "over"] else 0.0
	sight.show_zone(zone * left, state.radius, smoothstep(0.0, Evacuation.LIFT * 0.6, _since_departure()))


## The gun winds up, the shot lands, the fire runs over the sector.
func _show_fire() -> void:
	var before := _since
	_since = _since_departure()
	var windup := Evacuation.LIFT - WINDUP
	if before < windup and _since >= windup and before > -INF:
		Sfx.play_at("orbital_charge", state.center)
	if before < Evacuation.LIFT and _since >= Evacuation.LIFT and before > -INF:
		_strike()
	if state.stage not in ["burning", "over"]:
		fire.show_fire(state.center, 0.0, -1.0, 1.0)
		world.level.show_burning(fire.air())
		return
	var share := Evacuation.fire_share(state, clock + _after)
	# The server's own circle, and how fast it widens: the fire seen runs about it, and on past the map.
	var spread := maxf(float(state.burn) * Evacuation.SPREAD, 0.01)
	fire.show_fire(state.center, state.fog_from * share, _since - Evacuation.LIFT, state.fog_from / spread)
	world.level.show_burning(fire.air())


## How much of the sight should be unfolded now. It never folds back while the boss lives, even if that heals.
func wanted() -> float:
	var boss: Dictionary = world.boss_view.state
	if state.stage != "none":
		return 1.0
	match boss.stage:
		"arriving":
			return DEPLOY_FIRST
		"fight":
			return maxf(deploy, lerpf(DEPLOY_FIRST, 1.0, 1.0 - clampf(boss.hp / maxf(boss.max_hp, 1.0), 0.0, 1.0)))
	return 0.0


func _deploy_speed() -> float:
	if state.stage != "none":
		return DEPLOY_SPEED_LAST
	return DEPLOY_SPEED if world.boss_view.state.stage in ["arriving", "fight"] else FOLD_SPEED


func _show_fog() -> void:
	var front := fog_radius()
	if state.stage == "burning":
		# The fog goes before the fire comes.
		var rest := 1.0 - smoothstep(0.0, Evacuation.LIFT, _since_departure())
		fog.show_fog(state.center, state.radius, rest, rest, world.level.air.border_color)
		if _wind:
			_wind.volume_linear = _wind_loud * rest
		return
	if front == INF:
		fog.hide()
		if _wind:
			_wind.volume_linear = 0.0
		return
	var left := time_left()
	var kills := Evacuation.fog_kills(state, clock)
	if kills and not _killing:
		_toast("HUD_EVACUATION_POISON", Palette.DANGER)
		Sfx.play("evacuation_alarm")
	_killing = kills
	var up := smoothstep(0.0, FOG_TIME, clock - float(state.leaves_at))
	var p := world.view_player()
	if _wind and p:
		var off := front - Vector2(p.position.x - state.center.x, p.position.z - state.center.z).length()
		_wind.volume_linear = _wind_loud * up * (1.0 - smoothstep(0.0, WIND_REACH, off))
	# A fog that does no harm never looks as if it did.
	var rage := 1.0 - smoothstep(state.poison_time, state.poison_time + 3.0, left) if state.poison_time > 0.0 else 0.0
	fog.show_fog(state.center, front, up, rage, world.level.air.border_color)


## The shot lands.
func _strike() -> void:
	Sfx.play_at("orbital_strike", state.center)
	Fx.shockwave(self, state.center, state.radius * 3.0)
	var p := world.local_player
	if p:
		var near := 1.0 - clampf(p.position.distance_to(state.center) / SHAKE_REACH, 0.0, 1.0)
		p.shake = maxf(p.shake, near * 1.5)


func _toast(key: String, color: Color) -> void:
	if world.hud:
		world.hud.toast(tr(key), color)
