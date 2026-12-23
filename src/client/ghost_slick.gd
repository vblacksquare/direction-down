class_name GhostSlick
extends GroundRibbon
## The layer of ghostly liquid under a sliding hero's sneakers: it swells up round both soles, carries him along,
## and leaves a trail that dries up and breaks into drops (ghost_slick.gdshader). advance() it every frame,
## sliding or not.

## Seconds the liquid takes to well up under the shoes once a slide begins.
const SPREAD := 0.14
## How far ahead of the hero's origin it begins (past the front shoe) and how long it is, metres: this much of it
## stays fresh while the slide lasts.
const REACH := 0.85
const LENGTH := 1.65
## The end of a fresh slick runs out over this much of it, metres.
const TAIL := 0.35
## Where the shoes stand in the slide's clips, metres: behind the slick's front, and to the right of the middle.
const FRONT_SHOE := Vector2(0.33, -0.12)
const REAR_SHOE := Vector2(1.27, 0.14)
## Seconds the trail takes to dry up.
const LIFE := 0.7
## Half the ribbon's width, metres: the slick at its widest, with room for its wobble.
const HALF := 0.56
## The grass is pressed down this far round the hero, metres.
const PRESS := 0.8

var _on := false
var _time := 0.0  # since the slide began
var _spray: GPUParticles3D
var _splash: GPUParticles3D


func _init() -> void:
	super(preload("res://src/client/ghost_slick.gdshader"), HALF, 14)
	(material_override as ShaderMaterial).set_shader_parameter("color", Fx.color_of("slide_slick", COLOR))
	var look := material_override as ShaderMaterial
	look.set_shader_parameter("front_shoe", FRONT_SHOE)
	look.set_shader_parameter("rear_shoe", REAR_SHOE)
	_spray = _drops(18, 0.4, 0.6, 0.16)
	_splash = _drops(22, 0.45, 0.9, 0.3)
	_splash.one_shot = true
	_splash.explosiveness = 1.0


## sliding: the hero slides now; pos: where he is drawn (his feet); forward: the way he slides.
func advance(delta: float, sliding: bool, pos: Vector3, forward: Vector3) -> void:
	if sliding and not _on:
		_samples.clear()
		_time = 0.0
		_rise = 0.0
		_last = pos
	_on = sliding
	if _on:
		if pos.distance_to(_last) > JUMP:
			_samples.clear()
		_time += delta
		_follow_slope(delta, pos)
		_pour(pos, Vector3(forward.x, 0.0, forward.z).normalized())
	_spray.emitting = _on
	if not _samples.is_empty():
		var head: float = _samples[-1][2]
		for s in _samples:
			if not _on or head - float(s[2]) > LENGTH:
				s[3] += delta / LIFE
	_drop_dried()
	_draw()


## The slick is under the hero now: the first time all of it, then as far as he has moved on.
func _pour(pos: Vector3, forward: Vector3) -> void:
	var along := forward + Vector3.UP * _rise
	var front := pos + along * REACH
	if _samples.is_empty():
		var points := ceili(LENGTH / STEP)
		for i in points + 1:
			var back := LENGTH * (1.0 - float(i) / points)
			# Dried up toward its very end, so that it ends in a ragged tail, not a straight cut.
			_samples.append(_sample(front - along * back, forward, -back,
				0.95 * (1.0 - smoothstep(0.0, TAIL, LENGTH - back))))
		_throw(_splash, _laid(pos))
		if is_inside_tree():
			_splash.restart()
	elif (front - (_samples[-2][0] as Vector3)).dot(forward) > 0.0:
		_extend(front, forward)
	GroundMarks.press(pos, PRESS)
	(material_override as ShaderMaterial).set_shader_parameter("grow", smoothstep(0.0, 1.0, _time / SPREAD))
	# Off the rear shoe, where the liquid tears away.
	_throw(_spray, _laid(pos + along * (REACH - REAR_SHOE.x) + forward.cross(Vector3.UP) * REAR_SHOE.y))
