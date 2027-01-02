extends Node
## Run by tools/old_solids.sh inside a checkout of the commit the solids are taken from: writes, into the repository
## SOLIDS_REPO, the faces each model of SOLIDS_MODELS had there, as `<model>.solid.res` and as the numbers
## tools/blender/tree_kit.py reads (faces, heights, size).

var _frames := 0
var _written := 0


func _ready() -> void:
	Mods.load_all("server")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	var repo := OS.get_environment("SOLIDS_REPO")
	var wanted: Dictionary = {}
	for path: String in FileAccess.get_file_as_string(OS.get_environment("SOLIDS_MODELS")).split("\n", false):
		wanted["res://" + path] = true
	var planets: Array = [null]
	planets.append_array(Content.planets.values())
	var done := 0
	for planet in planets:
		for piece in PlanetDef.pieces_of(planet):
			if not wanted.has(piece.glb):
				continue
			wanted.erase(piece.glb)
			var faces := PieceSolid._faces(ModFiles.scene(piece.glb))
			var under: String = piece.glb.trim_prefix("res://").get_basename()
			_mesh(repo.path_join(under + ".solid.res"), faces)
			_numbers(repo.path_join("tools/blender/solids/%s.npz" % under.get_file()), faces, piece)
			done += 1
	for path: String in wanted:
		printerr("[solids] no piece draws %s here" % path)
	print("[solids] %d models, %d files written" % [done, _written])
	get_tree().quit(0 if wanted.is_empty() else 1)


func _mesh(to: String, faces: PackedVector3Array) -> void:
	if FileAccess.file_exists(to):
		var there := ResourceLoader.load(to, "", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
		if there != null and there.get_faces() == faces:
			return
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
	ResourceSaver.save(mesh, to, ResourceSaver.FLAG_COMPRESS)
	_written += 1


## A numpy .npz: a zip of .npy arrays.
func _numbers(to: String, faces: PackedVector3Array, piece: LevelPieceDef) -> void:
	var heights := PackedFloat32Array()
	for h in piece.heights:
		heights.append(h)
	var size := PackedInt64Array([piece.size.x, piece.size.y])
	var arrays := {
		"faces.npy": _npy("<f4", faces.size() * 3, faces.to_byte_array()),
		"heights.npy": _npy("<f4", heights.size(), heights.to_byte_array()),
		"size.npy": _npy("<i8", size.size(), size.to_byte_array()),
	}
	if FileAccess.file_exists(to):
		var there := ZIPReader.new()
		if there.open(to) == OK:
			var same := arrays.keys().all(func(name: String) -> bool:
				return there.file_exists(name) and there.read_file(name) == arrays[name])
			there.close()
			if same:
				return
	var zip := ZIPPacker.new()
	zip.open(to)
	for name: String in arrays:
		zip.start_file(name)
		zip.write_file(arrays[name])
		zip.close_file()
	zip.close()
	_written += 1


func _npy(type: String, count: int, data: PackedByteArray) -> PackedByteArray:
	var header := "{'descr': '%s', 'fortran_order': False, 'shape': (%d,), }" % [type, count]
	# The data starts on a multiple of 64 bytes, after ten of magic and length, and the header ends in a newline.
	header += " ".repeat(63 - (10 + header.length()) % 64) + "\n"
	var out := PackedByteArray([0x93])
	out.append_array("NUMPY".to_ascii_buffer())
	out.append_array(PackedByteArray([1, 0, header.length() & 0xff, header.length() >> 8]))
	out.append_array(header.to_ascii_buffer())
	out.append_array(data)
	return out
