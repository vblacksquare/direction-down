class_name ThrowCharge
extends Node3D
## The charge that gathers on a weapon held back for a throw (WeaponDef.charge_time), on whoever holds it: ghostly
## liquid creeps along the shaft from the butt to the blade as the charge grows, in thin threads that slowly turn round
## it. Full, they flare up softly, and a faint light runs in them until the weapon goes: that is how one sees that it is
## ready.

## The shaft, from the polearm's own origin, metres.
const BUTT := -0.85
const TIP := ThrownView.TIP
const STRANDS := 2
const STEPS := 56
## How far from the shaft the strands wind, half their width, metres, and how many times they go round.
const WOUND := 0.05
const HALF_WIDTH := 0.011
const TURNS := 2.0
## The threads turn round the shaft this fast, radians per second, and what flows in them goes at this share of the
## speed it has in a bolt.
const SPIN := 0.8
const FLOW := 0.12
## At a full charge the liquid stands off the shaft this many times as far, more in the first moment.
const FULL_SPREAD := 1.2
const FLASH_SPREAD := 1.7
const FLASH_TIME := 0.5
## The light inside the threads at a full charge, and in the first moment of it.
const CORE := 0.3
const CORE_FLASH := 0.7
## A little way into the wind-up nothing shows yet: an ordinary throw stays as it was.
const LIGHT_RANGE := 4.0
const LIGHT := 0.4
const LIGHT_FULL := 0.9
const LIGHT_FLASH := 2.0
const SPLASH := 0.3
const DROPS := 5
const FADE := 0.12

## Where the splash goes, which outlives the charge; null: beside this. Not into the hero's model: what recolours the
## model goes through every mesh in it.
var splashes: Node3D
## What is shown now, 0 to 1.
var charge := 0.0
var _strands: MeshInstance3D
var _look: ShaderMaterial
var _light: OmniLight3D
var _drops: CPUParticles3D
var _clock := randf() * 50.0
var _full_for := -1.0  # seconds since the charge was full, below 0: it is not
var _shown := 0.0


func _init() -> void:
	top_level = true
	_look = ShaderMaterial.new()
	_look.shader = GhostLightning.SHADER
	_look.set_shader_parameter("even", 1.0)
	_strands = MeshInstance3D.new()
	_strands.material_override = _look
	_strands.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_strands.extra_cull_margin = 0.5  # the shader widens the ribbons
	_strands.mesh = _wind()
	add_child(_strands)
	_light = OmniLight3D.new()
	_light.light_color = GhostLightning.COLOR
	_light.omni_range = LIGHT_RANGE
	_light.position.y = TIP * 0.8
	add_child(_light)
	_drops = GhostLightning.drop_burst(self, DROPS, Vector3.UP, 180.0, Vector2(0.1, 0.5))
	_drops.one_shot = false
	_drops.explosiveness = 0.0
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_drops.emission_box_extents = Vector3(0.04, (TIP - BUTT) * 0.4, 0.04)
	_drops.position.y = (TIP + BUTT) * 0.5
	visible = false


## Strands wound round the shaft, one ribbon each.
static func _wind() -> ImmediateMesh:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in STRANDS:
		var points := PackedVector3Array()
		for i in STEPS + 1:
			var t := float(i) / STEPS
			var turn := TAU * (t * TURNS + float(strand) / STRANDS)
			# They close in on the point of the blade.
			var out := WOUND * minf(1.0, (1.0 - t) * 5.0 + 0.1)
			points.append(Vector3(cos(turn) * out, lerpf(BUTT, TIP, t), sin(turn) * out))
		GhostLightning.ribbon(im, points, 0.0, HALF_WIDTH, HALF_WIDTH * 0.3, TIP - BUTT)
	im.surface_end()
	return im


## Every frame. pole: where the polearm is; now: the charge, 0 to 1; held: whether it is still held back. True in the
## frame it gets full.
func advance(delta: float, pole: Transform3D, now: float, held: bool) -> bool:
	_shown = move_toward(_shown, 1.0 if held and now > 0.0 else 0.0, delta / FADE)
	if held:
		charge = now
	visible = _shown > 0.0
	if not visible:
		charge = 0.0
		_full_for = -1.0
		_drops.emitting = false
		return false
	global_transform = pole.orthonormalized()
	_clock += delta
	var full := charge >= 1.0 and held
	var just := full and _full_for < 0.0
	if just:
		_full_for = 0.0
		if is_inside_tree() and float(Settings.values.effects_intensity) > 0.0:
			GhostSplash.burst(splashes if splashes else get_parent(), global_transform * Vector3(0.0, TIP, 0.0), -global_basis.y, SPLASH)
	elif _full_for >= 0.0:
		_full_for += delta
	var flash := 1.0 - smoothstep(0.0, FLASH_TIME, _full_for) if _full_for >= 0.0 and Settings.values.flashes else 0.0
	var spread := lerpf(FULL_SPREAD, FLASH_SPREAD, flash) if _full_for >= 0.0 else 1.0
	_strands.basis = Basis(Vector3.UP, _clock * SPIN) * Basis.from_scale(Vector3(spread, 1.0, spread))
	_look.set_shader_parameter("clock", _clock * FLOW)
	# Past the end once it is full: the shader thins what is just behind the front.
	_look.set_shader_parameter("front", (TIP - BUTT + 0.5) * charge if _full_for < 0.0 else 1000.0)
	_look.set_shader_parameter("charge", 0.0 if _full_for < 0.0 else lerpf(CORE, CORE_FLASH, flash))
	_look.set_shader_parameter("dry", 1.0 - _shown)
	var bright := LIGHT * charge
	if _full_for >= 0.0:
		var flicker := 0.1 * sin(_clock * 2.0) if Settings.values.flashes else 0.0
		bright = lerpf(LIGHT_FULL * (0.9 + flicker), LIGHT_FLASH, flash)
	_light.light_energy = bright * _shown * float(Settings.values.effects_intensity)
	_drops.emitting = _full_for >= 0.0 and held
	return just
