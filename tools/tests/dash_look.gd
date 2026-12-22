extends Node
## How a dash looks: the hero whips round to its way and back, lands on time and runs on or stands up; the push leaves
## images, streaks and drops along the way he went, not a ring, and all of it is gone soon after. Exits with code 1 if
## a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/dash_look.gd

const DT := 1.0 / 60.0
const SPEED := 30.0
const WINDUP := 0.12
const TIME := 0.18

var _failed := 0
var _frames := 0
var _world: World
var _p: Player
var _trail: DashTrail
var _at := Vector3.ZERO


func _ready() -> void:
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_build()
	_check_def()
	_check_sideways()
	_check_landing()
	_check_plain_burst()
	_world.free()
	print("[test] dash_look: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _build() -> void:
	EffectLoad.reset()
	_world = World.new()
	_world.set_process(false)
	_world.set_physics_process(false)
	add_child(_world)
	_world._s_spawn_player(7, "Hero", {}, Vector3.ZERO, 0.0, 0.0, "spearman")
	_p = _world.players[7]
	_p.set_process(false)
	_p.animator.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_p.motor["grounded"] = true
	_trail = _p._dash_trail
	_run(0.3)


func _check_def() -> void:
	var def: AbilityDef = Content.abilities["dash"]
	_check("the dash has a look of its own, not the ring", def.play.is_valid(), true)
	_check("the images are not a part of the model", _p.visual.is_ancestor_of(_trail._world), false)
	var last: SkeletonModifier3D = null
	for child in _p._skeleton.get_children():
		if child is SkeletonModifier3D:
			last = child
	_check("they copy the finished pose", last == _trail, true)


func _check_sideways() -> void:
	_check("nothing is left before the push", _trail.shown(), Vector2i.ZERO)
	var from := _at
	_p.play_dash()
	_dash(Vector3.RIGHT)
	_run(WINDUP - DT)
	_check("the push-off leaves nothing yet", _trail.shown(), Vector2i.ZERO)
	_check("he faces the way of the dash by then", _off(Vector3.RIGHT) < 0.1, true)
	_run(TIME + 2.0 * DT)
	_check("he plays the dash", _clip(), "dash")
	_check("images stay behind", _trail.shown().x, DashTrail.IMAGES)
	_check("... and streaks", _trail.shown().y >= DashTrail.LIMBS.size(), true)
	var astray := 0.0
	for image in _trail._images:
		astray = maxf(astray, absf(image.global_position.z - from.z))
	_check("... along his way", astray, 0.0, 0.01)
	var sharpest := 0.0
	for i in 30:
		var before := _facing()
		_run(DT)
		sharpest = maxf(sharpest, before.angle_to(_facing()))
	_check("he turns back to where he looks", _off(Vector3.FORWARD), 0.0, 0.05)
	_check("... not in one frame", sharpest < 0.6, true)
	_run(0.3)
	_check("all of it is gone soon", _trail.shown(), Vector2i.ZERO)
	_check("... and costs nothing then", _trail.active, false)


func _check_landing() -> void:
	_check("he stands", _clip(), "idle")
	_p.play_dash()
	_dash(Vector3.FORWARD)
	_run(WINDUP + TIME + 0.15)
	_check("stopping after it he stands up out of the landing", _clip(), "idle")
	_run(1.0)
	_p.play_dash()
	_dash(Vector3.FORWARD)
	_run(WINDUP + TIME + 0.2, 6.0)
	_check("running on he lands into the run", _clip(), "dash")
	_run(0.12, 6.0)
	_check("... and runs", _clip(), "run")
	var run := _p.animator.player
	_check("... from the middle of the cycle", run.current_animation_position > run.current_animation_length * 0.4, true)
	_run(1.0)


## A mod's ability that never asked for the trail does not get it.
func _check_plain_burst() -> void:
	_dash(Vector3.FORWARD)
	_run(WINDUP + TIME)
	_check("a burst without play_dash leaves nothing", _trail.shown(), Vector2i.ZERO)


# --- Helpers -------------------------------------------------------------------

func _dash(way: Vector3) -> void:
	PlayerMotor.burst(_p.motor, way, SPEED, TIME, true, WINDUP)


## The hero as another client sees him, for this long; speed: how fast he runs ahead once no burst carries him.
func _run(seconds: float, speed: float = 0.0) -> void:
	for i in roundi(seconds / DT):
		var m := _p.motor
		if float(m["burst_time"]) > 0.0:
			var winding := float(m["burst_wait"]) > 0.0
			_at += (m["burst_vel"] as Vector3).limit_length(PlayerMotor.WINDUP_SPEED if winding else INF) * DT
			var clock := "burst_wait" if winding else "burst_time"
			m[clock] = maxf(float(m[clock]) - DT, 0.0)
		else:
			_at += Vector3.FORWARD * speed * DT
		_p.visual.global_transform = Transform3D(Basis.IDENTITY, _at)
		_pose()


## Player._pose with a frame of this length, and the skeleton's last layer after it.
func _pose() -> void:
	_p._pose(DT)
	_p.animator.player.advance(DT)
	if _trail.active:
		_trail._process_modification_with_delta(DT)


func _facing() -> Vector3:
	return -_p.visual.global_basis.z


func _off(way: Vector3) -> float:
	return _facing().angle_to(way)


func _clip() -> String:
	return String(_p.animator.player.assigned_animation)


func _check(what: String, got: Variant, want: Variant, tolerance: float = -1.0) -> void:
	var ok: bool = absf(got - want) <= tolerance if tolerance >= 0.0 else got == want
	if not ok:
		_failed += 1
		print("[test] FAILED %s: %s, expected %s" % [what, got, want])
