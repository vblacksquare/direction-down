class_name AlarmView
extends Node3D
## Client side of Alarms. An alarm going up is told without words as much as with them: its sound over the whole map,
## a pulse of its colour round the screen, flares rising far off, and a mark by the difficulty that stays for the run.
## Who joins later gets only the mark. The sky, sun and fog of the level are left alone.

const PULSE_SECONDS := 3.0
const PULSES := 3
const FLARE_SECONDS := 9.0
const FLARE_HEIGHT := 70.0
const FLARE_WIDTH := 0.7
## Flares stand this far from the local player, metres.
const FLARE_NEAR := 30.0
const FLARE_FAR := 90.0

const VIGNETTE := """shader_type canvas_item;
uniform vec3 tint : source_color;
uniform float strength = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float edge = smoothstep(0.55, 1.35, length(p));
	COLOR = vec4(tint, edge * strength);
}"""

var world: World
var _layer: CanvasLayer
var _glow: ColorRect
var _glow_time := PULSE_SECONDS
## id -> the mark by the difficulty.
var _marks: Dictionary = {}
var _flares: Array[Node3D] = []


func setup(p_world: World) -> void:
	world = p_world
	_layer = CanvasLayer.new()
	_layer.layer = 0
	add_child(_layer)
	_glow = ColorRect.new()
	_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = VIGNETTE
	_glow.material = material
	_glow.visible = false
	_layer.add_child(_glow)


## For a new run.
func reset() -> void:
	for mark: Control in _marks.values():
		mark.queue_free()
	_marks.clear()
	_glow.visible = false
	_glow_time = PULSE_SECONDS
	for flare in _flares:
		flare.queue_free()
	_flares.clear()


## Ids of the alarms that are up, as far as this client has been told.
func raised() -> Array:
	return _marks.keys()


## `quiet`: it went up before this player could see it.
func raise(id: String, quiet: bool) -> void:
	var def: AlarmDef = Content.alarms.get(id)
	if def == null or world.hud == null or _marks.has(id):
		return
	var mark := Mark.new()
	mark.color = def.color
	_marks[id] = mark
	world.hud.add_danger_mark(mark)
	if quiet:
		return
	if def.sound != "":
		Sfx.play(def.sound)
	if def.message_key != "":
		world.hud.toast(tr(def.message_key), def.color)
	(_glow.material as ShaderMaterial).set_shader_parameter("tint", def.color)
	_glow_time = 0.0
	_glow.visible = true
	_raise_flares(def)


func _raise_flares(def: AlarmDef) -> void:
	var here := world.local_player.position if world.local_player else Vector3.ZERO
	var limit := world.level.outer_half - 4.0
	for k in def.flares:
		var turn := TAU * (k + randf() * 0.6) / def.flares
		var far := randf_range(FLARE_NEAR, FLARE_FAR)
		var at := Vector3(clampf(here.x + cos(turn) * far, -limit, limit), 0.0, clampf(here.z + sin(turn) * far, -limit, limit))
		at.y = world.level.height_at(at.x, at.z)
		var flare := Flare.new()
		flare.color = def.color
		flare.delay = 0.12 * k
		flare.position = at
		add_child(flare)
		_flares.append(flare)


func _process(delta: float) -> void:
	if _glow.visible:
		_glow_time += delta
		var share := _glow_time / PULSE_SECONDS
		_glow.visible = share < 1.0
		(_glow.material as ShaderMaterial).set_shader_parameter("strength",
			0.55 * absf(sin(share * PI * PULSES)) * (1.0 - share * 0.6))
	_flares = _flares.filter(func(f: Variant) -> bool: return is_instance_valid(f))


## A column of light going up from the ground, then thinning away.
class Flare:
	extends Node3D

	var color := Color.ORANGE
	var delay := 0.0
	var _time := 0.0
	var _beam: MeshInstance3D
	var _material: StandardMaterial3D

	func _ready() -> void:
		var mesh := CylinderMesh.new()
		mesh.top_radius = FLARE_WIDTH * 0.3
		mesh.bottom_radius = FLARE_WIDTH
		mesh.height = 1.0
		mesh.radial_segments = 6
		mesh.rings = 1
		mesh.cap_top = false
		mesh.cap_bottom = false
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_material.disable_fog = true
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_beam = MeshInstance3D.new()
		_beam.mesh = mesh
		_beam.material_override = _material
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam.visible = false
		add_child(_beam)

	func _process(delta: float) -> void:
		_time += delta
		var t := _time - delay
		if t < 0.0:
			return
		if t >= FLARE_SECONDS:
			queue_free()
			return
		var height := FLARE_HEIGHT * minf(t / 0.7, 1.0)
		_beam.visible = true
		_beam.scale = Vector3(1.0, height, 1.0)
		_beam.position.y = height * 0.5
		_material.albedo_color = Color(color, 0.75 * (1.0 - smoothstep(FLARE_SECONDS * 0.4, FLARE_SECONDS, t)))


## A raised horn: the sign by the difficulty that the planet is up in arms.
class Mark:
	extends Control

	var color := Color.ORANGE
	var _time := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(22, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_time += delta
		# Beats hard for a while, then slowly.
		var fast := 1.0 - clampf(_time / 12.0, 0.0, 1.0)
		modulate.a = 0.75 + 0.25 * sin(_time * lerpf(2.0, 9.0, fast))
		if Engine.get_process_frames() % 3 == 0:
			queue_redraw()

	func _draw() -> void:
		var h := size.y
		draw_colored_polygon(PackedVector2Array([Vector2(1, h * 0.35), Vector2(12, 0), Vector2(12, h), Vector2(1, h * 0.65)]), color)
		for k in 2:
			draw_arc(Vector2(12, h * 0.5), 4.0 + 4.0 * k, -0.9, 0.9, 8, color, 1.6, true)
