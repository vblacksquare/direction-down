extends RefCounted
## Counts what a fight makes: nodes added to the tree, and materials and meshes not seen before among them. A node,
## a material or a mesh made for every hit is what freezes a frame in chaos; these counts do not depend on how busy
## the machine is. A node taken out of the tree and put back, as a pool does, is not made again and is not counted.
## start(), then take() for the numbers since the last one.

var _tree: SceneTree
var _added: Array[Node] = []
var _seen: Dictionary = {}
## Instance ids of the nodes counted already.
var _old: Dictionary = {}
var _nodes := 0
var _materials := 0
var _meshes := 0
## "class script" -> nodes added.
var _kinds: Dictionary = {}


func start(tree: SceneTree) -> void:
	_tree = tree
	tree.node_added.connect(_on_added)
	# Looked at as the frame ends: by then whoever made a node has given it its mesh and materials.
	tree.process_frame.connect(_look)


func stop() -> void:
	_tree.node_added.disconnect(_on_added)
	_tree.process_frame.disconnect(_look)


func take() -> Dictionary:
	_look()
	var out := {"nodes": _nodes, "materials": _materials, "meshes": _meshes, "kinds": _kinds}
	_nodes = 0
	_materials = 0
	_meshes = 0
	_kinds = {}
	return out


## The commonest kinds of what take() gave, as text.
static func top(kinds: Dictionary, count := 6) -> String:
	var keys: Array = kinds.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return kinds[a] > kinds[b])
	return ", ".join(keys.slice(0, count).map(func(k: String) -> String: return "%s x%d" % [k, kinds[k]]))


func _on_added(node: Node) -> void:
	if _old.has(node.get_instance_id()):
		return
	_old[node.get_instance_id()] = true
	_nodes += 1
	_added.append(node)


func _look() -> void:
	for node: Variant in _added:
		if not is_instance_valid(node):
			continue
		var script: Script = node.get_script()
		var kind: String = node.get_class()
		if script:
			kind += " " + script.resource_path.get_file()
		elif node.get_parent() and node.get_parent().get_script():
			kind += " in " + (node.get_parent().get_script() as Script).resource_path.get_file()
		_kinds[kind] = _kinds.get(kind, 0) + 1
		if node is GeometryInstance3D:
			_of(node)
	_added.clear()


func _of(node: GeometryInstance3D) -> void:
	var materials: Array = [node.material_override, node.material_overlay]
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = (node as MeshInstance3D).mesh
		for i in (node as MeshInstance3D).get_surface_override_material_count():
			materials.append((node as MeshInstance3D).get_surface_override_material(i))
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh:
		mesh = (node as MultiMeshInstance3D).multimesh.mesh
	elif node is CPUParticles3D:
		mesh = (node as CPUParticles3D).mesh
	elif node is GPUParticles3D:
		mesh = (node as GPUParticles3D).draw_pass_1
		materials.append((node as GPUParticles3D).process_material)
	if mesh:
		if not _seen.has(mesh.get_instance_id()):
			_seen[mesh.get_instance_id()] = true
			_meshes += 1
		for i in mesh.get_surface_count():
			materials.append(mesh.surface_get_material(i))
	for material: Variant in materials:
		if material and not _seen.has((material as Material).get_instance_id()):
			_seen[(material as Material).get_instance_id()] = true
			_materials += 1
