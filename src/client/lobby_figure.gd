class_name LobbyFigure
extends Node3D
## One teammate on the lobby's stage: the hero in its skin on a ring of its own, at ease while waiting and in its
## fighting stance once ready. It forms out of ghost light as it comes, inside a narrow column of it that covers no
## neighbour, and goes back into it.

## Seconds it takes to come and to go.
const COMES := 0.9
const GOES := 0.6
## A walker stands smaller here than in a match: it is as wide as two heroes.
const WALKER_SIZE := 0.7
const SHAFT := preload("res://src/client/lobby_shaft.gdshader")
const SHAFT_TALL := 2.2
## The ring of one who waits, and of one who is ready, as a share of the usual glow.
const DIM := 0.1
const LIT := 1.0
const RING := 0.5

var character := ""
var skin_id := ""
var ready_now := false
## More than LIT while the countdown flares.
var flare := 0.0

var _hero: Node3D
var _animator: PlayerAnimator
var _rig: WalkerRig
var _size := 1.0
var _ring: MeshInstance3D
var _glow: ShaderMaterial
var _color: Color
var _lit := DIM
var _brace := 0.0
var _left := -1.0  # seconds of going left, -1 while it stays
var _came := COMES  # seconds since it began to form
var _column: MeshInstance3D
var _column_glow: ShaderMaterial


func _init(p_character: String, p_skin: String) -> void:
	character = p_character
	skin_id = p_skin


## Builds the body; `forming`: it comes out of ghost light, else it is simply there.
func build(forming: bool) -> void:
	var def := Content.character(character)
	_color = def.color if def else UiStyle.spirit
	var path := Models.path_of(def.id) if def else Models.PLAYER
	_size = def.size if def else 1.0
	if def and not def.rig.is_empty():
		_size *= WALKER_SIZE
	var mesh := TorusMesh.new()
	mesh.inner_radius = RING - 0.025
	mesh.outer_radius = RING
	mesh.rings = 48
	_glow = (Palette.glow(_color, 2.5) as ShaderMaterial).duplicate()
	_ring = MeshInstance3D.new()
	_ring.mesh = mesh
	_ring.material_override = _glow
	_ring.position.y = 0.01
	add_child(_ring)
	var made := MenuStage.make_hero(path, def.rig if def else {}, def.id if def else "", _size,
		Content.skins.get(skin_id))
	if made.is_empty():
		return
	_hero = made.node
	_animator = made.animator
	_rig = made.rig
	add_child(_hero)
	Models.set_ghost_presence(_hero, 1.0)
	if _rig:
		_rig.idles = true
		_rig.probe = _floor_under
		if forming:
			_rig.arrive()
	if forming:
		_came = 0.0
		if _rig == null:
			Models.set_formed(_hero, 0.0)
		_light_column()


func set_ready_now(on: bool) -> void:
	ready_now = on
	MenuStage.hold_stance(_animator, character, on)


## Goes back into ghost light and is gone; `at_once` without the show.
func leave(at_once: bool) -> void:
	if _left >= 0.0:
		return
	if at_once or _hero == null:
		queue_free()
		return
	_left = GOES
	_light_column()


func going() -> bool:
	return _left >= 0.0


func _process(delta: float) -> void:
	var ease_by := 1.0 - exp(-delta * 6.0)
	_lit = lerpf(_lit, LIT if ready_now else DIM, ease_by)
	_brace = lerpf(_brace, 1.0 if ready_now else 0.0, ease_by)
	if _glow:
		MenuStage.light_glow(_glow, _color, _lit + flare)
	if _animator:
		_animator.update(delta, global_position, -global_basis.z, true)
	if _rig:
		_rig.braced = _brace
		_rig.update(delta, global_position + Vector3.UP * SurfaceWalk.RIDE * _size, Vector3.UP, -global_basis.z,
			true, _size)
	_come(delta)
	if _left < 0.0:
		return
	_left -= delta
	var whole := clampf(_left / GOES, 0.0, 1.0)
	if _hero:
		# A skinned hero thins away as it came; what has no such shader sinks and shrinks.
		if _rig:
			_hero.scale = Vector3.ONE * maxf(whole, 0.02)
		else:
			Models.set_formed(_hero, whole)
	_ring.scale = Vector3.ONE * maxf(whole, 0.02)
	if _left <= 0.0:
		queue_free()


## The column of ghost light it comes out of and goes into: narrow, so that nobody beside it is hidden.
func _light_column() -> void:
	if _column:
		return
	var tube := CylinderMesh.new()
	tube.top_radius = RING * 0.4
	tube.bottom_radius = RING * 0.75
	tube.height = SHAFT_TALL
	tube.cap_top = false
	tube.cap_bottom = false
	_column_glow = ShaderMaterial.new()
	_column_glow.shader = SHAFT
	_column_glow.set_shader_parameter("tint", UiStyle.spirit)
	_column_glow.set_shader_parameter("tall", SHAFT_TALL)
	_column = MeshInstance3D.new()
	_column.mesh = tube
	_column.material_override = _column_glow
	_column.position.y = SHAFT_TALL * 0.5
	add_child(_column)


## Forms a newcomer, and lets the column go once nobody is coming or going.
func _come(delta: float) -> void:
	if _column == null:
		return
	var bright := 0.0
	if _left >= 0.0:
		bright = sin(PI * clampf(1.0 - _left / GOES, 0.0, 1.0))
	elif _came < COMES:
		_came += delta
		var share := clampf(_came / COMES, 0.0, 1.0)
		bright = sin(PI * share)
		if _hero and _rig == null:
			Models.set_formed(_hero, smoothstep(0.15, 1.0, share))
	else:
		_column.queue_free()
		_column = null
		return
	_column_glow.set_shader_parameter("bright", 0.5 * bright)


## A point just over its head, where a name can be written: over the head bone where it has one (a flying hero stands
## higher than the floor says).
func head() -> Vector3:
	if _rig == null and _hero:
		var skeletons := _hero.find_children("*", "Skeleton3D", true, false)
		var sk := skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
		if sk and sk.find_bone("head") >= 0:
			return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")).origin + Vector3.UP * 0.34 * _size
	return global_position + Vector3.UP * 1.3 * _size


func _floor_under(from: Vector3, to: Vector3) -> Dictionary:
	var top := global_position.y
	if from.y < top or to.y > top or is_equal_approx(from.y, to.y):
		return {}
	return {"position": from.lerp(to, (from.y - top) / (from.y - to.y)), "normal": Vector3.UP}
