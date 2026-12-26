extends MeshInstance3D
## Clients, looks only: the thread of light from a pale gazer's eye to whom it is looking at (salt_fauna.gd), and the
## glint at the eye it comes from. Both go from amber to red and swell as the look takes hold, and go with the telegraph.
## Drawn over the picture, not added to it: added light is lost against a pale sky and a white floor.

const FROM := Color(1.0, 0.55, 0.08, 0.45)
const TO := Color(0.95, 0.06, 0.02, 0.9)

var _world: World
var _telegraph: Dictionary
var _eye_at := 0.73
var _time := 0.0
var _look := StandardMaterial3D.new()
var _glint := MeshInstance3D.new()


func setup(world: World, telegraph: Dictionary, eye_at: float) -> void:
	_world = world
	_telegraph = telegraph
	_eye_at = eye_at
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mesh = box
	_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_look.disable_fog = true
	material_override = _look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	var ball := SphereMesh.new()
	ball.radial_segments = 8
	ball.rings = 4
	ball.radius = 1.0
	ball.height = 2.0
	_glint.mesh = ball
	_glint.material_override = _look
	_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glint.top_level = true
	add_child(_glint)


func _process(delta: float) -> void:
	_time += delta
	var caster := _world.drawn_enemy(int(_telegraph.get("enemy", -1)))
	var seen: Player = _world.players.get(int(_telegraph.values.get("peer", 0)))
	visible = not caster.is_empty() and seen != null
	if not visible:
		return
	var def: EnemyDef = Content.enemies.get("salt_watcher")
	var height: float = def.height * float(caster.size)
	var from: Vector3 = caster.position + Vector3(0.0, height * _eye_at, 0.0) \
		+ PlayerMotor.aim_dir(float(caster.yaw), 0.0) * 0.62 * float(caster.size)
	var to := seen.position + Vector3(0.0, 1.1, 0.0)
	if from.distance_squared_to(to) < 0.04:
		visible = false
		return
	var held := clampf(_time / maxf(float(_telegraph.windup), 0.1), 0.0, 1.0)
	var thick := lerpf(0.03, 0.11, held * held)
	_glint.global_position = from
	_glint.scale = Vector3.ONE * lerpf(0.06, 0.2, held) * float(caster.size)
	global_position = (from + to) * 0.5
	look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT)
	scale = Vector3(thick, thick, from.distance_to(to))
	_look.albedo_color = FROM.lerp(TO, held)
