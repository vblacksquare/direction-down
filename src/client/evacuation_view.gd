class_name EvacuationView
extends Node3D
## Client: the way off the planet as the player sees it. During the boss fight the sight over the boss point unfolds with
## the health the boss has lost (BossView.state) and locks on; then come the landing zone, the void fog, the departure and
## the shot that burns the sector, all by the run's clock from what the server sent once (Evacuation.state()). Nothing
## here hits or poisons.
## Where the way off has no gun (rule "end": "swallowed") neither sight nor fire is shown, and where the zone is not at
## the boss point (rule "at") it is drawn by itself over there. Every frame the hook "evacuation.view" tells a mod how
## far it has gone, for what it draws round it.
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
## How much of "share" (hook "evacuation.view") the countdown takes; the rest goes while the ship leaves.
const SHARE_COUNTDOWN := 0.8
## The most the share grows in a second: a countdown cut short runs on as a movement, not a jump.
const SHARE_SPEED := 0.12

var world: World
## As Evacuation.state().
## Nobody is seen at all: the picture of an ending has the place to itself (RunEnding).
var hides_all := false
var state := {"stage": "none", "center": Vector3.ZERO, "radius": 9.0, "opens_at": 0.0, "leaves_at": 0.0, "ends_at": 0.0,
	"time": 1.0, "ready_time": 0.0, "hurried": false, "poison_time": 0.0, "rush": 1.0, "fog_from": 0.0, "fog_start": 0.0,
	"burn": 1.0, "saved": [], "at": "boss", "end": "fire", "hold_at": Vector3.ZERO, "hold_radius": 0.0,
	"holding": [], "holders": [], "span": 1.0}
var sight: OrbitalSight
## What closes in: VoidFog, or SwallowFront where the way off has no gun.
var fog: Node3D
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
## Draws the landing zone where that is not at the boss point; null until it is needed.
var _pad: OrbitalSight
## As the hook "evacuation.view" was last told it, and whether it was told anything since the last evacuation.
var _share := 0.0
var _told := false
## How far the local player has held "interact" towards taking or letting go of the boss point, 0 to 1. Its own count:
## the server decides.
var hold_ratio := 0.0
var _pressed := 0.0
var _press_spent := false
var _was_holding := false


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
	if _pad:
		_pad.queue_free()
		_pad = null
	if sight:
		sight.position = world.boss_view.point()
		sight.settle(world.level.height_at, sight.position)
		fire.settle(world.level.height_at, world.level.outer_half)


func apply(p_state: Dictionary) -> void:
	var before: String = state.stage
	var voters: Array = state.get("home", [])
	var front := fog_radius()
	var holders: int = (state.get("holding", []) as Array).size()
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
	if (state.get("holding", []) as Array).size() > holders and not world.is_bot:
		Sfx.play_at("sight_part", state.hold_at)
	if state.stage == before:
		return
	clock = world.run_time
	_killing = Evacuation.fog_kills(state, clock)
	_since = _since_departure()
	print("[client] evacuation: %s" % state.stage)
	if world.is_bot:
		return
	var gun := not gunless()
	match state.stage:
		"charge":
			if gun:  # without one it stays quiet: the boss is still dying, the alarm comes with the countdown
				Sfx.play_at("sight_part", state.center)
		"open":
			if gun:
				Sfx.play_at("sight_part", state.center)
				_toast("HUD_EVACUATION_OPEN", Palette.PLAYER_NEON)
		"leaving":
			if gun:  # without one the bar says what falls, and a toast would only say it twice
				_toast("HUD_EVACUATION_FOG", FOG_COLOR)
			Sfx.play("evacuation_alarm")
			Music.set_boss(true, _track())
		"burning":
			_toast("HUD_EVACUATION_BURN" if gun else "HUD_COLLAPSE_END", Palette.DANGER)
			if before == "leaving" and not state.saved.is_empty():
				Sfx.play("ship_liftoff")
	if before == "leaving":
		Music.set_boss(false)


## Whether the way off has no gun: nothing is aimed and nothing is fired. Before the boss is dead, by what the boss that
## may stand here asks for.
func gunless() -> bool:
	if state.stage != "none":
		return str(state.get("end", "fire")) == "swallowed"
	var bosses := _bosses()
	return not bosses.is_empty() and bosses.all(func(id: String) -> bool:
		var def: EnemyDef = Content.enemies.get(id)
		return def != null and str(def.boss.get("evacuation", {}).get("end", "fire")) == "swallowed")


## The boss of this planet's fight, or all that may stand here while nobody has woken one.
func _bosses() -> Array:
	var here := str(world.boss_view.state.def_id)
	return [here] if here != "" else BossFight.bosses(PlanetDef.current.id if PlanetDef.current else "")


## What plays through the countdown: the fight's own track goes on where the fight itself made the way off (without a
## gun), the common one elsewhere.
func _track() -> String:
	if gunless():
		for id: String in _bosses():
			var def: EnemyDef = Content.enemies.get(id)
			var own := str(def.boss.get("music", "")) if def else ""
			if own != "":
				return own
	return Music.BOSS


## The translation key of what the HUD calls a way off without a gun (rule "title").
func title() -> String:
	var named := str(state.get("title", ""))
	return named if named != "" else "HUD_COLLAPSE_FALLING"


## Where the ship waits when that is not where the fight was, for the HUD's mark over it, or null. `p`: whose screen.
func dock(p: Player) -> Variant:
	if state.stage not in ["charge", "open", "leaving"] or str(state.get("at", "boss")) != "landing" \
			or world.run_over or p == null or not p.alive or p.motor.get("holding", false) \
			or Evacuation.in_zone(state, p.position):
		return null
	return state.center


## What a player at the boss point is told of its place ("" for nothing).
func hold_prompt(p: Player) -> String:
	if world.run_over or state.stage not in ["open", "leaving"] or not p.alive:
		return ""
	if p.motor.get("holding", false):
		return Describe.t("HUD_HOLD_RELEASE") % Binds.hint("interact")
	if not Evacuation.can_hold(state, p) or Revival.nearest(world, p) != null:
		return ""
	return Describe.t("HUD_HOLD_TAKE") % Binds.hint("interact")


## Follows the local player's key towards their taking or letting go of the place.
func _count_press(delta: float) -> void:
	var p := world.local_player
	var holds: bool = p != null and bool(p.motor.get("holding", false))
	if holds != _was_holding:
		_was_holding = holds
		_press_spent = true
		_pressed = 0.0
	if p == null or not p.presses_interact():
		_press_spent = false
		_pressed = 0.0
	elif _press_spent or hold_prompt(p) == "" or world.paused:
		_pressed = 0.0
	else:
		_pressed += delta
	hold_ratio = clampf(_pressed / Evacuation.HOLD_TIME, 0.0, 1.0)


## How far the way off has gone, 0 to 1: with the countdown to SHARE_COUNTDOWN, the rest as the ship leaves.
func _progress() -> float:
	match str(state.stage):
		"leaving":
			return SHARE_COUNTDOWN * clampf((clock - float(state.leaves_at)) / maxf(float(state.get("span", 1.0)), 0.01),
				0.0, 1.0)
		"burning", "over":
			var whole := maxf(Evacuation.LIFT + float(state.burn), 0.01)
			return lerpf(SHARE_COUNTDOWN, 1.0, clampf(_since_departure() / whole, 0.0, 1.0))
	return 0.0


## Tells whoever draws round the way off how far it has gone, and once that it is gone.
func _tell(delta: float) -> void:
	var on: bool = state.stage != "none"
	if not on and not _told:
		return
	var goal := _progress()
	# Who comes in the middle of it sees it as far as it is.
	_share = goal if not _told or not on else clampf(move_toward(_share, goal, SHARE_SPEED * delta), 0.0, 1.0)
	_told = on
	if Hooks.has_handlers("evacuation.view"):
		Hooks.emit("evacuation.view", {"world": world, "state": state, "time_left": time_left(), "share": _share})


## What the player in the zone is told ("" for nothing).
func prompt(p: Player) -> String:
	if world.run_over:
		return ""
	var key := Binds.hint("interact")
	var goes := Journey.goes_on(world.level_info())
	if goes and state.stage == "leaving" and p.alive and Evacuation.in_zone(state, p.position):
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
	var words := "HUD_EVACUATION_LEAVE"
	if goes:
		words = "HUD_EVACUATION_LEAVE_LAST" if Journey.next_is_end(world.level_info()) else "HUD_EVACUATION_LEAVE_NEXT"
	return Describe.t(words) % [key, time_text(time)]


## Where the ship is bound, as the HUD words it ("" without a journey or before the countdown): the vote of those in
## the zone, which are those it would take now.
func course() -> String:
	if not Journey.goes_on(world.level_info()) or state.stage not in ["leaving", "burning"]:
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
	var way := "HOME" if home else "LAST" if Journey.next_is_end(world.level_info()) else "NEXT"
	if state.stage == "burning":
		return Describe.t("HUD_EVACUATION_BOUND_" + way)
	return Describe.t("HUD_EVACUATION_COURSE_" + way) % [votes, aboard.size()]


## Whether this player has left the planet: nobody sees them any more.
func took(p: Player) -> bool:
	return hides_all or state.stage in ["burning", "over"] and state.saved.has(p.peer_id) and _since_departure() > GONE_AFTER


## The camera of whoever left (or watches one who did) rises from `own` and looks down at the burning sector.
func camera_from(own: Transform3D, followed: Player) -> Transform3D:
	if state.stage not in ["burning", "over"] or not state.saved.has(followed.peer_id):
		return own
	var back := Vector3(own.basis.z.x, 0.0, own.basis.z.z).normalized()
	var look: Vector3 = state.center + Vector3.UP * 4.0
	if str(state.get("end", "fire")) == "swallowed":
		# What is left behind is seen from beyond the dock: the boss point, and what swallows it.
		var away: Vector3 = state.center - state.hold_at
		if Vector2(away.x, away.z).length() > 1.0:
			back = Vector3(away.x, 0.0, away.z).normalized()
			look = state.center.lerp(state.hold_at, 0.5) + Vector3.UP * 4.0
	if back == Vector3.ZERO:
		back = Vector3.BACK
	var eye: Vector3 = state.center + back * VIEW_BACK + Vector3.UP * VIEW_UP
	if world.level.has_vault():
		# Chosen once, as the ship leaves: chosen anew with every turn of the view, it leapt from wall to wall.
		if _perch_for != float(state.ends_at):
			_perch_for = float(state.ends_at)
			_perch = _eye_under_vault(back)
		eye = _perch
	var above := Transform3D(Basis.looking_at(look - eye), eye)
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
	_count_press(delta)
	_tell(delta)
	sight.advance(delta)
	if _pad:
		_pad.advance(delta)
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
	var gun := not gunless()
	var before := deploy
	deploy = move_toward(deploy, wanted() if gun else 0.0, delta * _deploy_speed())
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
	var mark := 1.0 if gun and (deploy > 0.0 or (stage == "idle" and BossFight.has_point())) else 0.0
	var left := 1.0 - smoothstep(0.0, SIGHT_FADE, shot)
	# A breath before the shot: the light dies down, then it falls.
	var hush := smoothstep(-HUSH, -HUSH * 0.4, shot) if shot < 0.0 else 0.0
	sight.show_sight(deploy, lock_on if gun else 0.0, mark * left, smoothstep(-ALARM_TIME, 0.0, shot) if gun else 0.0,
		hush if gun else 0.0)
	sight.show_shot(shot if gun else -1.0)
	var zone := smoothstep(0.0, ZONE_TIME, opened) if state.stage in ["open", "leaving", "burning", "over"] else 0.0
	# Without a shot to hide behind, the zone stays while the ship takes off with it.
	if not gun:
		left = 1.0 - smoothstep(Evacuation.LIFT, Evacuation.LIFT + 2.0, _since_departure())
	var pad := _zone_sight()
	pad.show_zone(zone * left, state.radius, smoothstep(0.0, Evacuation.LIFT * 0.6, _since_departure()))
	if pad != sight:
		sight.show_zone(0.0, state.radius)


## What draws the landing zone: the sight, or where the zone is elsewhere (rule "at") one of its own over there, of which
## nothing but the zone is shown.
func _zone_sight() -> OrbitalSight:
	var at: Vector3 = state.center
	if state.stage == "none" or at.distance_to(sight.position) < 0.5:
		if _pad:
			_pad.show_zone(0.0, state.radius)
		return sight
	if _pad == null:
		_pad = OrbitalSight.new()
		add_child(_pad)
	if _pad.position != at:
		_pad.position = at
		_pad.settle(world.level.height_at, at)
	return _pad


## The gun winds up, the shot lands, the fire runs over the sector.
func _show_fire() -> void:
	var before := _since
	_since = _since_departure()
	if gunless():
		fire.show_fire(state.center, 0.0, -1.0, 1.0)
		world.level.show_burning(fire.air())
		return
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


## The front that is drawn for this way off: by what becomes of those who stay.
func _choose_front() -> void:
	var swallowed := str(state.get("end", "fire")) == "swallowed"
	if swallowed == fog is SwallowFront:
		return
	fog.queue_free()
	fog = SwallowFront.new(world) if swallowed else VoidFog.new()
	add_child(fog)


func _show_fog() -> void:
	_choose_front()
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
