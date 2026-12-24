class_name LobbyFigure
extends Node3D
## One teammate on the lobby's stage: the hero in its skin on a ring of its own, at ease while waiting and in its
## fighting stance once ready. It forms out of ghost light as it comes, and goes back into it.

## Seconds it takes to go.
const GOES := 0.6
## The ring of one who waits, and of one who is ready, as a share of the usual glow.
const DIM := 0.1
const LIT := 1.0
const RING := 0.5

var character := ""
var skin_id := ""
## Metres from the floor to over its head.
var height := 1.9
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


func _init(p_character: String, p_skin: String) -> void:
	character = p_character
	skin_id = p_skin


## Builds the body; `forming`: it comes out of ghost light, else it is simply there.
func build(forming: bool) -> void:
	var def := Content.character(character)
	_color = def.color if def else UiStyle.spirit
	var path := Models.path_of(def.id) if def else Models.PLAYER
	_size = def.size if def else 1.0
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
	height = 1.9 * _size if _rig == null else 1.45 * _size
	add_child(_hero)
	Models.set_ghost_presence(_hero, 1.0)
	if _rig:
		_rig.idles = true
		_rig.probe = _floor_under
		if forming:
			_rig.arrive()
	elif _animator and forming:
		_animator.appear.call_deferred(true)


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
	var middle := global_position + Vector3.UP * height * 0.5
	GhostGas.gather(get_parent(), func() -> Variant: return middle, GOES, true)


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


func _floor_under(from: Vector3, to: Vector3) -> Dictionary:
	var top := global_position.y
	if from.y < top or to.y > top or is_equal_approx(from.y, to.y):
		return {}
	return {"position": from.lerp(to, (from.y - top) / (from.y - to.y)), "normal": Vector3.UP}
