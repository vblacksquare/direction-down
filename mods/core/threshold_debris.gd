extends Node3D
## Client: what moves over the Threshold: the pieces torn off the station that fall into the hole (threshold_debris.gdshader)
## and the dust that streams along the decks (threshold_debris_dust.gdshader). The shaders do the moving, by the hole's
## own clock; there is as much of it as the "particle amount" setting allows.

const Site := preload("threshold_site.gd")
const MODEL := "res://mods/core/models/threshold_debris.glb"
const DEBRIS := "res://mods/core/threshold_debris.gdshader"
const DUST := "res://mods/core/threshold_debris_dust.gdshader"
## Pieces of each kind, motes of dust, veils of it.
const EACH := 230
const MOTES := 900
const PUFFS := 46
## Where the thread of what falls joins the disk: aside of the hole, in radii of its shadow (right, up).
const JOIN := Vector2(-2.25, 0.42)
## Where the thread of it starts and bends, ways from the eye (north is -z).
const THREAD_FROM := Vector3(-0.93, -0.2, -0.3)
const THREAD_BEND := Vector3(-0.72, -0.14, -0.68)

var _materials: Array[ShaderMaterial] = []
var _debris: ShaderMaterial


func _ready() -> void:
	name = "Debris"
	var rng := RandomNumberGenerator.new()
	rng.seed = 2027
	_debris = ShaderMaterial.new()
	_debris.shader = load(DEBRIS)
	_debris.set_shader_parameter("hole_dir", Site.HOLE_DIR.normalized())
	_debris.set_shader_parameter("thread_from", THREAD_FROM.normalized())
	_debris.set_shader_parameter("thread_bend", THREAD_BEND.normalized())
	_materials.append(_debris)
	var scene := ModFiles.scene(MODEL)
	if scene:
		var model := scene.instantiate()
		for piece: Node in model.find_children("*", "MeshInstance3D", true, false):
			_scatter((piece as MeshInstance3D).mesh, _debris, Graphics.particles(EACH), rng)
		model.free()
	else:
		push_warning("[threshold] no model %s" % MODEL)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	for puffs: bool in [false, true]:
		var dust := ShaderMaterial.new()
		dust.shader = load(DUST)
		dust.set_shader_parameter("puffs", puffs)
		dust.set_shader_parameter("hole_dir", Site.HOLE_DIR.normalized())
		_materials.append(dust)
		_scatter(quad, dust, Graphics.particles(PUFFS if puffs else MOTES), rng)


## clock: the hole's own seconds; share: how far the station is swallowed.
func show_state(clock: float, share: float, boost: float, calm: float) -> void:
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter("clock", clock)
		material.set_shader_parameter("dusk", share)
		material.set_shader_parameter("boost", boost)
		material.set_shader_parameter("calm", calm)
	if _debris:
		var hole := Site.HOLE_DIR.normalized()
		var right := hole.cross(Vector3.UP).normalized()
		var up := right.cross(hole)
		var size := Site.HOLE_RADIUS * (1.0 + 2.0 * pow(share, 1.25))
		_debris.set_shader_parameter("sink_dir", (hole + (right * JOIN.x + up * JOIN.y) * size).normalized())


func _scatter(mesh: Mesh, material: ShaderMaterial, count: int, rng: RandomNumberGenerator) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
		many.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shaders put them far from where they are said to be.
	node.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
	add_child(node)
