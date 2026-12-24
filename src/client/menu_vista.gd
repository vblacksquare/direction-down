class_name MenuVista
extends Node3D
## What stands far off behind the menu's stage: the ancients' own far pieces (the models the levels have beyond their
## edge) as silhouettes in the haze, at several depths, with one small warm light, and mist creeping over the ground.
## Composed for the camera of the stage: the weight on the right, where the column of buttons is not, nothing tall over
## the hero's head, the planet left clear. The models are read on a thread, and come out of the haze when they are there:
## the menu waits for none of them.

const FOLDER := "res://mods/core/level/planet1/vista/"
const SHADER := preload("res://src/client/menu_vista.gdshader")
const MIST := preload("res://src/client/menu_mist.gdshader")
## Seconds the silhouettes take to come out of the haze.
const SURFACE := 0.9
## Metres the foot of every piece is under the ground.
const SINK := 0.6
## The file; degrees to the right of where the camera looks; metres off; degrees its top stands over the horizon;
## degrees it is turned from facing the camera; how much of its tone shows.
const PIECES: Array[Array] = [
	["mountains_a", -17.0, 235.0, 1.5, 10.0, 0.5],
	["mountains_b", 21.0, 230.0, 1.8, 0.0, 0.52],
	["spire_a", -9.0, 210.0, 4.6, 0.0, 0.52],
	["ring_a", 17.5, 175.0, 6.6, 28.0, 0.78],
	["hull_a", 14.0, 130.0, 1.7, -20.0, 0.9],
	["spire_b", 23.0, 105.0, 7.1, 0.0, 0.97],
	["spire_c", 30.5, 92.0, 3.6, 180.0, 0.98],
]
## The piece the light is in, and how high in it (of its height).
const LIT := "spire_b"
const LIT_AT := 0.46
const WARM := Color(1.0, 0.66, 0.32)

## The camera the whole is composed for.
var eye := Vector3.ZERO
var _waiting: Dictionary = {}  # piece name -> path
var _materials: Array[ShaderMaterial] = []
var _shown := 0.0
var _mist: MeshInstance3D
var _drift := 0.0


func _init(p_eye: Vector3 = Vector3.ZERO) -> void:
	name = "Vista"
	eye = p_eye


func _ready() -> void:
	for piece: Array in PIECES:
		var path: String = FOLDER + str(piece[0]) + ".glb"
		if not ModFiles.exists(path):
			continue
		if ModFiles.is_imported(path):
			ResourceLoader.load_threaded_request(path)
		_waiting[piece[0]] = path
	var plane := PlaneMesh.new()
	plane.size = Vector2(110.0, 56.0)
	var material := ShaderMaterial.new()
	material.shader = MIST
	_mist = MeshInstance3D.new()
	_mist.name = "Mist"
	_mist.mesh = plane
	_mist.material_override = material
	_mist.position = Vector3(0.0, 0.14, -30.0)
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mist)


## The ground mist is a setting of the graphics.
func apply_graphics() -> void:
	_mist.visible = bool(Settings.values.volumetric_fog)


## Whether all of it stands there, out of the haze.
func settled() -> bool:
	return _waiting.is_empty() and _shown >= 1.0


func _process(delta: float) -> void:
	if not _waiting.is_empty():
		_take_loaded()
	if _shown < 1.0 and _waiting.is_empty():
		_shown = minf(_shown + delta / SURFACE, 1.0) if Settings.values.menu_motion else 1.0
		for material in _materials:
			material.set_shader_parameter("shown", _shown)
	if Settings.values.menu_motion:
		_drift += delta
		(_mist.material_override as ShaderMaterial).set_shader_parameter("drift", _drift)


## Stands the pieces up once every one of them has been read, so that they come out of the haze together.
func _take_loaded() -> void:
	for path: String in _waiting.values():
		if ModFiles.is_imported(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	for piece: Array in PIECES:
		if not _waiting.has(piece[0]):
			continue
		var path: String = _waiting[piece[0]]
		var scene := (ResourceLoader.load_threaded_get(path) if ModFiles.is_imported(path) else ModFiles.scene(path)) as PackedScene
		if scene:
			_stand(scene, piece)
	_waiting.clear()


func _stand(scene: PackedScene, piece: Array) -> void:
	var node := scene.instantiate() as Node3D
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	var top := 0.0
	for mesh: MeshInstance3D in meshes:
		var box := _within(mesh, node) * mesh.mesh.get_aabb()
		top = maxf(top, box.end.y)
	if top <= 0.0:
		node.free()
		return
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("body", float(piece[5]))
	material.set_shader_parameter("shown", _shown)
	_materials.append(material)
	for mesh: MeshInstance3D in meshes:
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var azimuth := deg_to_rad(float(piece[1]))
	var far: float = piece[2]
	var tall := eye.y + far * tan(deg_to_rad(float(piece[3]))) + SINK
	var scale_by := tall / top
	node.scale = Vector3.ONE * scale_by
	node.position = Vector3(eye.x + sin(azimuth) * far, -SINK, eye.z - cos(azimuth) * far)
	node.rotation.y = -azimuth + deg_to_rad(float(piece[4]))
	add_child(node)
	if piece[0] == LIT:
		_light(node, meshes, top * LIT_AT, far)


## One window that is still lit, on the side of the spire that faces the camera.
func _light(node: Node3D, meshes: Array[Node], height: float, far: float) -> void:
	# Where the spire is at that height: it leans.
	var middle := Vector3.ZERO
	var count := 0
	for mesh: MeshInstance3D in meshes:
		var within := _within(mesh, node)
		for surface in mesh.mesh.get_surface_count():
			for vertex: Vector3 in mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var at := within * vertex
				if absf(at.y - height) < height * 0.12:
					middle += at
					count += 1
	if count == 0:
		return
	var there := node.transform * Vector3(middle.x / count, height, middle.z / count)
	var dot := GradientTexture2D.new()
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.gradient = Gradient.new()
	dot.gradient.offsets = PackedFloat32Array([0.0, 0.16, 0.4, 1.0])
	dot.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.disable_fog = true
	glow.albedo_texture = dot
	glow.albedo_color = WARM
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * far * 0.012
	quad.material = glow
	var light := MeshInstance3D.new()
	light.name = "Window"
	light.mesh = quad
	# In front of the spire's own walls.
	light.position = there + (eye - there).normalized() * far * 0.04
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(light)


## Where a mesh sits within the model's root.
static func _within(mesh: Node3D, root: Node3D) -> Transform3D:
	var xf := mesh.transform
	var up := mesh.get_parent()
	while up != root:
		xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf


## Left before they were read: the threads are waited for.
func _exit_tree() -> void:
	for path: String in _waiting.values():
		if ModFiles.is_imported(path):
			ResourceLoader.load_threaded_get(path)
	_waiting.clear()
