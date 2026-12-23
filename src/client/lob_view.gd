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
var _balls: Array[MeshInstance3D] = []


func setup(from: Vector3, to: Vector3, seconds: float, projectile: ProjectileDef) -> void:
	_from = from
	_to = to
	_seconds = maxf(seconds, 0.1)
	_rise = maxf(ARC_MIN, Vector2(to.x - from.x, to.z - from.z).length() * ARC_PER_METRE)
	var material := Palette.glow(projectile.color, 8.0)
	for k in TRAIL:
		var sphere := SphereMesh.new()
		sphere.radius = projectile.radius * (1.0 - 0.2 * k)
		sphere.height = sphere.radius * 2.0
		sphere.radial_segments = 8
		sphere.rings = 4
		var ball := MeshInstance3D.new()
		ball.mesh = sphere
		ball.material_override = material
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
