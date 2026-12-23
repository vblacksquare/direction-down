class_name LightningStroke
extends Node3D
## Client: a stroke of lightning far off: the bolt from the clouds to the ground, the cloud it lights up, and a flash over
## the whole land from its side. Looks only.

const HEIGHT := 260.0
const LIFE := 0.6
## The bolt's width as a share of its distance: a hair on the horizon, however far.
const WIDTH := 0.006
const FLASH := 2.4
const COLOR := Color(0.72, 0.84, 1.0)
## Further than this it stays in the clouds.
const HIDDEN_FROM := 620.0
## Brightness over its life: it strikes twice.
const BEAT := [[0.0, 1.0], [0.07, 0.75], [0.1, 0.12], [0.15, 0.9], [0.22, 0.45], [0.6, 0.0]]

var _age := 0.0
var _shine := 1.0
var _materials: Array[ShaderMaterial] = []
var _lamp: DirectionalLight3D


## at: the ground it strikes; eye: from where it is seen; shine 0 to 1: how bright (the "effects intensity").
static func strike(parent: Node, at: Vector3, eye: Vector3, p_seed: int, shine: float = 1.0) -> LightningStroke:
	var out := LightningStroke.new()
	out._shine = shine
	parent.add_child(out)
	out._build(at, eye, p_seed)
	out._process(0.0)
	return out


static func beat(age: float) -> float:
	for i in range(1, BEAT.size()):
		if age < BEAT[i][0]:
			return lerpf(BEAT[i - 1][1], BEAT[i][1], inverse_lerp(BEAT[i - 1][0], BEAT[i][0], age))
	return 0.0


func _build(at: Vector3, eye: Vector3, p_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	var far := Vector2(at.x - eye.x, at.z - eye.z).length()
	var side := (at - eye).cross(Vector3.UP).normalized()
	if side == Vector3.ZERO:
		side = Vector3.RIGHT
	var top := at + Vector3(rng.randf_range(-40.0, 40.0), HEIGHT, rng.randf_range(-40.0, 40.0))
	if far < HIDDEN_FROM:
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_branch(mesh, rng, top, at, side, maxf(far * WIDTH, 0.25), 1.0, 2)
		mesh.surface_end()
		_add(mesh, 0.0)
	var cloud := QuadMesh.new()
	cloud.size = Vector2.ONE * 520.0
	var glow := _add(cloud, 1.0)
	glow.position = top
	glow.basis = Basis(side, Vector3.UP, side.cross(Vector3.UP))
	_lamp = DirectionalLight3D.new()
	_lamp.light_color = COLOR
	_lamp.light_specular = 0.0
	_lamp.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_lamp)
	var way := (eye - top) * Vector3(1.0, 0.0, 1.0)
	way = way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	_lamp.basis = Basis.looking_at(way + Vector3.DOWN * 0.7)


func _add(mesh: Mesh, halo: float) -> MeshInstance3D:
	var look := ShaderMaterial.new()
	look.shader = preload("res://src/client/lightning.gdshader")
	look.set_shader_parameter("color", COLOR)
	look.set_shader_parameter("halo", halo)
	_materials.append(look)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = look
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## A jagged line with others leaving it; `forks` generations of them.
func _branch(mesh: ImmediateMesh, rng: RandomNumberGenerator, from: Vector3, to: Vector3, side: Vector3, width: float,
		light: float, forks: int) -> void:
	var steps := 14 if forks == 2 else 6
	var stray := from.distance_to(to) / steps * 0.5
	var last := from
	for i in range(1, steps + 1):
		var p := from.lerp(to, float(i) / steps)
		if i < steps:
			p += side * rng.randf_range(-stray, stray) + Vector3.UP * rng.randf_range(-stray, stray) * 0.4
		var w := side * width * 0.5
		for v: Array in [[last - w, 0.0], [last + w, 1.0], [p + w, 1.0], [last - w, 0.0], [p + w, 1.0], [p - w, 0.0]]:
			mesh.surface_set_uv(Vector2(v[1], light))
			mesh.surface_add_vertex(v[0])
		if forks > 0 and i < steps - 1 and rng.randf() < 0.3:
			var way := side * rng.randf_range(0.4, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0) + Vector3.DOWN * 0.8
			_branch(mesh, rng, p, p + way.normalized() * from.distance_to(to) * rng.randf_range(0.15, 0.35), side,
				width * 0.55, light * 0.5, forks - 1)
		last = p


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFE:
		queue_free()
		return
	var now := beat(_age) * _shine
	if not Settings.values.flashes:
		# No flicker and no light on the land: the stroke shows faintly and fades.
		now = Access.FAINT * _shine * (1.0 - _age / LIFE)
	for m in _materials:
		m.set_shader_parameter("power", now)
	_lamp.light_energy = FLASH * now * (1.0 if Settings.values.flashes else 0.0)
	_lamp.visible = now * FLASH > 0.01
