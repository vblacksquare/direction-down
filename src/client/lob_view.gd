class_name LobView
extends Node3D
## Looks only: the shell of an announced shot (EnemyAttackDef.lob), arcing from the muzzle into the marked spot so
## that it arrives as the blow lands. The server decides the hit; this flies on the client's own clock.

## How high the arc rises over the straight line, metres per metre of distance, and at least.
const ARC_PER_METRE := 0.3
const ARC_MIN := 4.0
const TRAIL := 4
const TRAIL_GAP := 0.05

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _seconds := 1.0
var _time := 0.0
var _rise := ARC_MIN
var _tumbles := false
var _glows := false
var _balls: Array[MeshInstance3D] = []


func setup(from: Vector3, to: Vector3, seconds: float, projectile: ProjectileDef) -> void:
	_from = from
	_to = to
	_seconds = maxf(seconds, 0.1)
	_rise = maxf(ARC_MIN, Vector2(to.x - from.x, to.z - from.z).length() * ARC_PER_METRE)
	_tumbles = projectile.shape == "rock"
	_glows = projectile.glow > 0.0 and not _tumbles
	# A glowing shot leaves smaller ones of itself behind; a solid one flies alone.
	for k in TRAIL if projectile.glow > 0.0 else 1:
		var ball := MeshInstance3D.new()
		var radius := projectile.radius * (1.0 - 0.2 * k)
		ball.mesh = ProjectileLook.mesh(projectile, radius)
		ProjectileLook.dress(ball, projectile, radius)
		add_child(ball)
		_balls.append(ball)
	_place()


func _process(delta: float) -> void:
	_time += delta
	_place()
	if _time >= _seconds:
		visible = false
		set_process(false)


func _place() -> void:
	for k in _balls.size():
		var share := clampf((_time - TRAIL_GAP * k) / _seconds, 0.0, 1.0)
		_balls[k].position = _from.lerp(_to, share) + Vector3(0.0, sin(share * PI) * _rise, 0.0)
		# A glowing one trails its tail behind it along the arc.
		var way := _to - _from + Vector3(0.0, cos(share * PI) * PI * _rise, 0.0)
		if _glows and way.length_squared() > 0.01:
			_balls[k].basis = ShotNodes.along(way)
		elif _tumbles:
			_balls[k].basis = ProjectileLook.tumble(Vector3(1.0, 0.3, 0.2).normalized(), 0.0, _time)
