class_name EvacuationView
extends Node3D
## Client: the way off the planet as the player sees it. During the boss fight the sight over the boss point unfolds with
## the health the boss has lost (BossView.state); then come the shot, the landing zone and the void fog, all by
## the run's clock from what the server sent once (Evacuation.state()). Nothing here hits or poisons.
## A test bot keeps the state and draws nothing.

## How much of the sight unfolds in a second, at most: a big hit plays out as a movement too. Faster once the boss is dead.
const DEPLOY_SPEED := 0.22
const DEPLOY_SPEED_LAST := 0.9
const FOLD_SPEED := 0.7
## It shows this much as soon as the boss is on its way.
const DEPLOY_FIRST := 0.1
## A part of the sight snaps in place at each of these (see orbital_sight.gdshader).
const PARTS: Array[float] = [0.1, 0.32, 0.55, 0.78, 0.98]
## Seconds: the sight is gone after the shot, the zone comes up under it, the fog appears.
const SIGHT_FADE := 0.4
const ZONE_FROM := 0.8
const ZONE_TIME := 1.6
const FOG_TIME := 3.0
## The shot shakes the camera, less the further away; metres.
const SHAKE_REACH := 160.0
## The fog is heard from this many metres.
const WIND_REACH := 45.0
## Seconds the clock may be off before it jumps instead of gliding.
const CLOCK_JUMP := 0.5
const FOG_COLOR := Color(0.62, 0.38, 1.0)

var world: World
## As Evacuation.state().
var state := {"stage": "none", "center": Vector3.ZERO, "radius": 9.0, "fires_at": 0.0, "ends_at": 0.0, "time": 1.0,
	"poison_time": 0.0, "rush": 1.0, "fog_from": 0.0}
var sight: OrbitalSight
var fog: VoidFog
## How much of the sight is unfolded, 0 to 1.
var deploy := 0.0
## World.run_time, running on evenly between the snapshots.
var clock := 0.0
var _killing := false
## The fog's own sound, louder the nearer it is; null without sound.
var _wind: AudioStreamPlayer
var _wind_loud := 1.0


func setup(p_world: World) -> void:
	world = p_world
	if world.is_bot:
		return
	sight = OrbitalSight.new()
	add_child(sight)
	fog = VoidFog.new()
	add_child(fog)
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
	if sight:
		sight.position = world.boss_view.point()


func apply(p_state: Dictionary) -> void:
	var before: String = state.stage
	state = p_state
	if state.stage == before:
		return
	clock = world.run_time
	_killing = Evacuation.fog_kills(state, clock)
	print("[client] evacuation: %s" % state.stage)
	if world.is_bot:
		return
	match state.stage:
		"charge":
			Sfx.play_at("orbital_charge", state.center)
		"open":
			# Whoever joins later finds the zone there.
			if before == "charge":
				_strike()
			_toast("HUD_EVACUATION_OPEN", Palette.PLAYER_NEON)
		"leaving":
			_toast("HUD_EVACUATION_FOG", FOG_COLOR)
			Sfx.play("evacuation_alarm")
			Music.set_boss(true)
	if before == "leaving":
		Music.set_boss(false)


## What the player in the zone is told ("" for nothing).
func prompt(p: Player) -> String:
	if world.run_over or not Evacuation.can_leave(state, p):
		return ""
	return Describe.t("HUD_EVACUATION_LEAVE") % [Binds.text(Binds.event_of("interact")), time_text(state.time)]


## The void fog is everywhere further than this from the zone's centre; INF without fog.
func fog_radius() -> float:
	return Evacuation.fog_radius(state, clock)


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
	if world.is_bot:
		return
	sight.advance(delta)
	_show_sight(delta)
	_show_fog()


func _show_sight(delta: float) -> void:
	var stage: String = world.boss_view.state.stage
	var before := deploy
	deploy = move_toward(deploy, wanted(), delta * _deploy_speed())
	for part in PARTS:
		if before < part and deploy >= part:
			Sfx.play_at("sight_part", sight.position)
	var marker := world.level.get_node_or_null("TargetMarker") as Node3D
	if marker:
		# The sight takes the place of the mark on the site.
		marker.visible = stage == "idle" and deploy <= 0.0
	var since := clock - float(state.fires_at)
	var fired: bool = state.stage in ["open", "leaving", "over"]
	var lock_on := 0.0
	if state.stage == "charge":
		lock_on = smoothstep(-1.4, -0.1, since)
	elif fired:
		lock_on = 1.0
	sight.show_sight(deploy, lock_on, 1.0 - smoothstep(0.0, SIGHT_FADE, since) if fired else 1.0)
	sight.show_shot(since if fired else -1.0)
	sight.show_zone(smoothstep(ZONE_FROM, ZONE_FROM + ZONE_TIME, since) if fired else 0.0, state.radius)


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
	if front == INF:
		fog.show_fog(Vector3.ZERO, 0.0, 0.0, 0.0)
		if _wind:
			_wind.volume_linear = 0.0
		return
	var left := time_left()
	var kills := Evacuation.fog_kills(state, clock)
	if kills and not _killing:
		_toast("HUD_EVACUATION_POISON", Palette.DANGER)
		Sfx.play("evacuation_alarm")
	_killing = kills
	var up := smoothstep(0.0, FOG_TIME, state.time - left)
	var p := world.view_player()
	if _wind and p:
		var off := front - Vector2(p.position.x - state.center.x, p.position.z - state.center.z).length()
		_wind.volume_linear = _wind_loud * up * (1.0 - smoothstep(0.0, WIND_REACH, off))
	fog.show_fog(state.center, front, up,
		1.0 - smoothstep(state.poison_time, state.poison_time + 3.0, left))


## The shot lands.
func _strike() -> void:
	Sfx.play_at("orbital_strike", state.center)
	Fx.shockwave(self, state.center, state.radius * 1.6)
	var p := world.local_player
	if p:
		var near := 1.0 - clampf(p.position.distance_to(state.center) / SHAKE_REACH, 0.0, 1.0)
		p.shake = maxf(p.shake, near * 1.5)


func _toast(key: String, color: Color) -> void:
	if world.hud:
		world.hud.toast(tr(key), color)
