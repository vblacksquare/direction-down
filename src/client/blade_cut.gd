class_name BladeCut
extends GroundRibbon
## The gash the dragged blade leaves in the ground while its hero slides, and the ghostly liquid welling up in
## it: a ribbon laid where the blade's point has been (blade_cut.gdshader). advance() it every frame, sliding or
## not.

## Seconds a stretch of the cut lasts: torn, filled, dried up. Shorter than PlayerMotor.SLIDE_REST, so the last
## cut is gone before the next one starts.
const LIFE := 1.3
## Half the ribbon's width, metres: room for the cracks and what spills over.
const HALF := 0.3
## The grass is pressed down this far round the blade, metres.
const PRESS := 0.6
## The blade cuts from the moment its point is this near the height of the hero's feet, metres. (Not the ground's
## height under it: the hero does not tilt with a slope, so going up it the point hangs above the ground.)
const BITE := 0.05

var _sliding := false
var _cutting := false  # the blade has bitten in this slide
var _spray: GPUParticles3D
var _splash: GPUParticles3D


func _init() -> void:
	super(preload("res://src/client/blade_cut.gdshader"), HALF, 2)
	(material_override as ShaderMaterial).set_shader_parameter("color", Fx.color_of("slide_cut", COLOR))
	_spray = _drops(26, 0.4, 0.8, 0.05)
	_splash = _drops(26, 0.45, 1.1, 0.05)
	_splash.one_shot = true
	_splash.explosiveness = 1.0


## sliding: the hero slides now; pos: where he is drawn (his feet); forward: the way he slides; tip: the blade's
## point, in world space.
func advance(delta: float, sliding: bool, pos: Vector3, forward: Vector3, tip: Vector3) -> void:
	if sliding and not _sliding:
		_rise = 0.0
		_last = pos
	_sliding = sliding
	_cutting = _cutting and sliding
	for s in _samples:
		s[3] += delta / LIFE
	if sliding:
		if pos.distance_to(_last) > JUMP:
			_samples.clear()
			_cutting = false
		_follow_slope(delta, pos)
		var on := Vector3(tip.x, pos.y + _rise * (tip - pos).dot(forward), tip.z)
		var bites := not _cutting and tip.y - pos.y < BITE
		if bites:
			_cutting = true
			_samples.clear()
		if _cutting:
			_extend(on, forward)
			GroundMarks.press(on, PRESS)
			_throw(_spray, _samples[-1][0])
		if bites:
			_throw(_splash, _samples[-1][0])
			_splash.restart()
	_spray.emitting = _cutting
	_drop_dried()
	_draw()
