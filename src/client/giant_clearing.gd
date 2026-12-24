class_name GiantClearing
## Client: a body too wide to stand beside the hero (a boss, a golem) is not faded whole when it covers him, as the
## small ones are (EnemyVeil), nor when the camera stands between its legs or in its belly: only what lies between the
## camera and the hero, or near the camera, is left out (giant_clearing.gdshaderinc). EnemyView draws such a body on
## its type's burning layer while the camera is near it, whose shaders are swapped here for ones that can do this. So
## the ordinary enemies cost no more than before, and the giants only near by.

## Metres of a model's width from which its body is a giant's.
const WIDE := 2.5
## The bulk of a body round its middle, in its hit radius: inside of it the camera sees none of its ink.
const BULK := 1.4
## Metres past the hero, from the camera, a giant is still drawn open; and at least this far from the camera.
const PAST := 2.0
const NEAR := 6.0

static var _body: Shader
static var _ink: Shader


## Half the width in metres of the body of an enemy `height` tall with this model, 0 when it is no giant's.
static func half_width(model: Mesh, height: float) -> float:
	if model == null:
		return 0.0
	var box := model.get_aabb()
	var width := maxf(box.size.x, box.size.z) * height / maxf(box.end.y, 0.01)
	return width * 0.5 if width > WIDE else 0.0


## Gives a giant's burning layer (EnemyBurn.layer) the shaders that open. `scale`: from model units to metres.
static func dress(layer: MultiMeshInstance3D, def: EnemyDef, scale: float) -> void:
	if _body == null:
		_body = _variant(EnemyBurn.SHADER)
		_ink = _variant(EnemyBurn.OUTLINE)
	var materials: Array[ShaderMaterial] = []
	if layer.material_override:
		materials.append(layer.material_override as ShaderMaterial)
	else:
		for i in layer.multimesh.mesh.get_surface_count():
			materials.append((layer.multimesh.mesh as ArrayMesh).surface_get_material(i) as ShaderMaterial)
	materials.append(layer.material_overlay as ShaderMaterial)
	for material in materials:
		material.shader = _ink if material.shader == EnemyBurn.OUTLINE else _body
		material.set_shader_parameter("core_radius", def.radius * BULK / scale)
		material.set_shader_parameter("core_height", def.height / scale)


## Whether a giant standing at `at`, `half` metres to each side, is near enough the camera at `eye`, which looks at
## the hero at `hero` (null: at nobody), for any of it to be left out.
static func near(eye: Vector3, hero: Variant, at: Vector3, half: float) -> bool:
	var reach := NEAR
	if hero is Vector3:
		reach = maxf(reach, eye.distance_to(hero) + PAST)
	return Vector2(at.x - eye.x, at.z - eye.z).length_squared() < (half + reach) * (half + reach)


static func _variant(of: Shader) -> Shader:
	var out := Shader.new()
	out.code = of.code.replace("shader_type spatial;", "shader_type spatial;\n#define CLEARS")
	return out
