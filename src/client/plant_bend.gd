class_name PlantBend
## Client: the bodies the grass, flowers and bushes make way for. The scatter's materials are watched here
## (LevelScatter), AmbientLife says where the bodies are, the shaders do the rest (bend.gdshaderinc).

## As many as the shaders take.
const MAX := 12

static var _materials: Array[WeakRef] = []
static var _count := 0


static func watch(material: ShaderMaterial) -> void:
	_materials = _materials.filter(func(w: WeakRef) -> bool: return w.get_ref() != null)
	_materials.append(weakref(material))
	material.set_shader_parameter("bend_count", 0)


## Each body: feet (x, y, z) and the radius plants keep clear of, w. Only the first MAX count.
static func set_bodies(bodies: PackedVector4Array) -> void:
	var count := mini(bodies.size(), MAX)
	if count == 0 and _count == 0:
		return
	_count = count
	var sent := bodies.duplicate()
	sent.resize(MAX)
	for w in _materials:
		var material: ShaderMaterial = w.get_ref()
		if material:
			material.set_shader_parameter("bend_bodies", sent)
			material.set_shader_parameter("bend_count", count)


static func count() -> int:
	return _count
