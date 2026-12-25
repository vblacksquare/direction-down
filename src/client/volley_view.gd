class_name VolleyView
extends Node3D
## Looks only: what a volley (EnemyAttackDef) is about to fire, before each of its salvos: it grows where it leaves, or
## is brought there from where it was taken up. The shots themselves are the server's (ProjectileView).

## As ProjectileView draws them, so that what is seen here is what flies off.
const SIZE := ProjectileView.DRAW_SCALE

var _shot: Node3D
## How big it is drawn when whole: a node of the mod's own has its size already.
var _size := SIZE
## Seconds since the telegraph appeared at which the salvos still to come leave.
var _leave: Array[float] = []
## How long one is made ready before it leaves.
var _ready_for := 0.0
## Where it is taken up, from the muzzle.
var _pickup := Vector3.ZERO


func setup(world: Node, data: Dictionary) -> void:
	var def: EnemyAttackDef = Content.enemy_attacks.get(data.get("attack", ""))
	var projectile: ProjectileDef = Content.projectiles.get(def.projectile) if def else null
	if projectile == null or not data.has("muzzle"):
		return
	position = data.muzzle
	_pickup = data.get("pickup", data.muzzle) - data.muzzle
	# For one who joined meanwhile the windup is what is left of it, and so is the active time.
	var between := def.duration / maxi(def.salvos.size() - 1, 1)
	for k in range(int(data.get("fired", 0)), def.salvos.size()):
		_leave.append(float(data.windup) + maxf(float(data.active) - between * (def.salvos.size() - 1 - k), 0.0))
	_ready_for = maxf(float(data.windup), 0.01)
	if projectile.view.is_valid():
		_shot = ViewNodes.make(projectile.view, world, {"kind": "projectile", "def_id": projectile.id,
			"radius": projectile.radius, "color": projectile.color})
		_size = 1.0
	if _shot == null:
		var ball := MeshInstance3D.new()
		ball.mesh = ProjectileLook.mesh(projectile, projectile.radius)
		ProjectileLook.dress(ball, projectile)
		_shot = ball
		_size = SIZE
	add_child(_shot)
	draw(0.0)


## `seconds` since the telegraph appeared.
func draw(seconds: float) -> void:
	if _shot == null:
		return
	while not _leave.is_empty() and seconds >= _leave[0]:
		var gone: float = _leave.pop_front()
		_ready_for = maxf(_leave[0] - gone, 0.01) if not _leave.is_empty() else 0.0
	_shot.visible = not _leave.is_empty()
	if not _shot.visible:
		return
	var k := clampf(1.0 - (_leave[0] - seconds) / _ready_for, 0.0, 1.0)
	# What grows in place gathers slowly at first; what is brought is soon whole, and flung at the last.
	var grown := k * k if _pickup == Vector3.ZERO else smoothstep(0.1, 0.5, k)
	_shot.position = _pickup * (1.0 - k * k * k * k)
	_shot.basis = Basis(Vector3(0.3, 1.0, 0.2).normalized(), seconds * 3.0).scaled(Vector3.ONE * _size * maxf(grown, 0.01))
