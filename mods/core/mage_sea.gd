extends Node3D
## The mage's ultimate as it is drawn: a crown of venous blood goes up, the ground sinks in it as its front rolls outward
## and throws up geysers, and while it stays a slow heart beats in it, bubbles burst, drops rise and runes stand in the light
## along its edge. At last it thins and drains away. Clients only; it follows the ground by itself (GroundBlend).

const MageFx := preload("mage_fx.gd")
const SURFACE := preload("mage_sea.gdshader")
const CURTAIN := preload("mage_curtain.gdshader")
const MOTES := preload("mage_motes.gdshader")

## Seconds it takes to flood the ground and to drain away.
const RISES := 1.1
const DRAINS := 2.4
## How high it stands, metres.
const LEVEL := 0.28
## A beat of the heart in it, seconds, and how fast that runs outward, m/s.
const BEAT := 1.35
const RUNS := 15.0
## The geysers: how far out (share of the radius) and how tall, metres; each goes up as the front gets to it.
const GEYSERS := [[0.0, 4.2], [0.30, 2.6], [0.36, 2.2], [0.42, 2.9], [0.56, 2.4], [0.62, 3.0], [0.70, 2.0], [0.78, 2.6], [0.84, 2.1]]
## Mist, bubbles, drops.
const MOTE_CARDS: Array[int] = [22, 54, 70]
const RED := Color(1.0, 0.07, 0.09)

var _radius := 18.0
var _seconds := 15.0
var _time := 0.0
var _warmup := false
var _surface: ShaderMaterial
var _curtain: ShaderMaterial
var _motes: ShaderMaterial
var _light: OmniLight3D
var _geysers: Array = []  # [node, seconds it starts at]


static func play(parent: Node3D, args: Dictionary) -> Node:
	var sea := new()
	sea._radius = float(args.get("radius", 18.0))
	sea._seconds = maxf(float(args.get("duration", 15.0)), RISES + DRAINS + 0.1)
	sea.position = args.position
	sea._warmup = args.has("warmup")
	parent.add_child(sea)
	return sea


func _ready() -> void:
	var surface := MageFx.on_ground(self, MageFx.disc_mesh(), SURFACE, Vector3.ZERO, _radius)
	_surface = surface.material_override
	_surface.render_priority = Level.WATER_PRIORITY + 1  # what flies and burns over it is drawn later
	_curtain = MageFx.on_ground(self, MageFx.strip_mesh(), CURTAIN, Vector3.ZERO, _radius).material_override
	_motes = MageFx.on_ground(self, MageFx.strewn_mesh(MOTE_CARDS), MOTES, Vector3.ZERO, _radius).material_override
	for material: ShaderMaterial in [_surface, _curtain, _motes]:
		material.set_shader_parameter("noise", MageFx.NOISE)
	for material: ShaderMaterial in [_surface, _curtain]:
		material.set_shader_parameter("sigil", MageFx.SIGIL)
	_surface.set_shader_parameter("level", LEVEL)
	_motes.set_shader_parameter("level", LEVEL)
	_motes.set_shader_parameter("rises", RISES)
	var share := clampf(Graphics.particles(100) / 100.0, 0.3, 1.0)
	_motes.set_shader_parameter("share", share)
	_light = MageFx.lamp(self, RED, _radius * 1.25)
	_light.position.y = 2.6
	for i in GEYSERS.size():
		if i > 0 and (_warmup or float(i) / GEYSERS.size() > share):
			break
		_geyser(i)
	if not _warmup:
		GroundMarks.burn(global_position, _radius - 0.8, RISES)  # the grass drowns as the blood gets to it
	_show()


func _geyser(i: int) -> void:
	var out: float = GEYSERS[i][0]
	var tall: float = GEYSERS[i][1] * sqrt(_radius / 18.0)
	var turn := i * 2.399963 + 0.6
	var at := Vector3(cos(turn), 0.0, sin(turn)) * out * _radius
	if is_instance_valid(get_viewport()) and out > 0.0:
		at.y = _ground(global_position + at) - global_position.y
	const FALL := 13.0
	var speed := sqrt(2.0 * FALL * tall)
	var jet := MageFx.spray(self, Vector3i(20, 40, 5) if i > 0 else Vector3i(46, 80, 8), {"old": 1.0, "size": 1.0 + tall * 0.45,
		"speed": speed, "spread": 0.20 if i > 0 else 0.42, "gravity": FALL, "slow": speed / FALL * 8.0})
	jet.position = at + Vector3.UP * LEVEL
	(jet.material_override as ShaderMaterial).set_shader_parameter("floor_y", global_position.y + at.y - 0.2)
	_geysers.append([jet, RISES * (1.0 - sqrt(1.0 - out)) + 0.02])


func _ground(at: Vector3) -> float:
	return GroundMarks.on_ground(self, at).y


func _process(delta: float) -> void:
	_time += delta
	if _time >= _seconds:
		queue_free()
		return
	_show()


func _show() -> void:
	var gone := clampf(_time / RISES, 0.0, 1.0)
	var flood := 1.0 - (1.0 - gone) * (1.0 - gone)
	var drained := clampf((_time - (_seconds - DRAINS)) / DRAINS, 0.0, 1.0)
	var since := fmod(maxf(_time - 0.25, 0.0), BEAT)
	var beat := exp(-since * 4.0) * (1.0 - drained)
	var fresh := 1.0 - smoothstep(0.5, 2.6, _time)
	_tell(_surface, {"time": _time, "flood": flood, "drained": smoothstep(0.0, 1.0, drained), "beat": beat, "beat_at": since * RUNS,
		"shown": (0.22 + 0.9 * fresh) * (1.0 - drained)})
	_tell(_curtain, {"time": _time, "flood": flood, "strength": smoothstep(0.1, 0.5, gone) * (0.42 + 0.9 * fresh + 0.25 * beat) * (1.0 - drained)})
	_tell(_motes, {"time": _time, "strength": 1.0 - drained})
	_light.light_energy = (5.0 * fresh * smoothstep(0.0, 0.12, _time) * Access.flash() + 0.9 + 0.8 * beat) * (1.0 - drained)
	for g: Array in _geysers:
		var jet: MeshInstance3D = g[0]
		var t: float = _time - float(g[1])
		jet.visible = _warmup or t > 0.0 and t < 2.4
		if jet.visible:
			(jet.material_override as ShaderMaterial).set_shader_parameter("time", t)


static func _tell(material: ShaderMaterial, values: Dictionary) -> void:
	for key: String in values:
		material.set_shader_parameter(key, values[key])
