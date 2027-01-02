extends Node
## Run by tools/soften.sh before it softens the models under SHARP_MODELS (folders and files, apart by spaces): writes
## `<model>.sharp.res` (PieceSolid.SHARP) next to every one of them that a level piece draws and that is still sharp.

var _frames := 0


func _ready() -> void:
	Mods.load_all("server")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	var wanted := OS.get_environment("SHARP_MODELS").split(" ", false)
	var planets: Array = [null]
	planets.append_array(Content.planets.values())
	var done: Dictionary = {}
	for planet in planets:
		for piece: LevelPieceDef in PlanetDef.pieces_of(planet):
			var path := piece.glb.trim_prefix("res://")
			if done.has(path) or piece.boxes.is_empty() or not _among(path, wanted) or _is_soft(piece.glb) \
					or ResourceLoader.exists(piece.glb.get_basename() + PieceSolid.OWN):
				continue
			done[path] = true
			var faces := PieceSolid._faces(ModFiles.scene(piece.glb))
			if not faces.is_empty():
				ResourceSaver.save(mesh_of(faces), piece.glb.get_basename() + PieceSolid.SHARP, ResourceSaver.FLAG_COMPRESS)
	print("[sharp] %d models" % done.size())
	get_tree().quit()


static func _among(path: String, wanted: PackedStringArray) -> bool:
	for one in wanted:
		if path == one or path.get_base_dir() == one.trim_suffix("/"):
			return true
	return false


## Whether soft_edges.py has marked the model.
static func _is_soft(glb: String) -> bool:
	var file := FileAccess.open(glb, FileAccess.READ)
	if file == null:
		return true
	file.seek(12)
	var length := file.get_32()
	file.get_32()
	var head: Dictionary = JSON.parse_string(file.get_buffer(length).get_string_from_utf8())
	return (head.asset.get("extras", {}) as Dictionary).has("soft_edges")


static func mesh_of(faces: PackedVector3Array) -> ArrayMesh:
	var index := PackedInt32Array()
	var points := PackedVector3Array()
	var seen: Dictionary = {}
	for v in faces:
		if not seen.has(v):
			seen[v] = points.size()
			points.append(v)
		index.append(seen[v])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
