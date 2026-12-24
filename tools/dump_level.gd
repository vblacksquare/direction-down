extends Node
## Writes a generated level to a folder as raw arrays, for tools/blender/preview_level.py: the way to look at the
## level without opening a Godot window. Meshes, texture weights and the scatter are the ones the client builds.
##
## Usage: HOME=$(mktemp -d) godot --headless --path . --script res://tools/tests/run.gd -- res://tools/dump_level.gd \
##     --out=/tmp/level --seed=7 [--planet=ID] [--at=X,Z] [--radius=70] [--tide=HEIGHT] [--relief=KIND]
## Without --at the scatter is written round the structure nearest to the spawn.

var _out := ""


func _ready() -> void:
	Mods.load_all("client")
	var run_seed := int(Net.arg("seed", "7"))
	_out = Net.arg("out", "/tmp/level")
	DirAccess.make_dir_recursive_absolute(_out)
	var level := Level.new()
	add_child(level)
	var info := {"planet": Net.arg("planet", "")}
	if Net.has_arg("relief"):
		info["data"] = {"relief": Net.arg("relief")}
	level.build(run_seed, true, info)
	var layout := level.layout
	var view: TerrainView = level.get_node("Terrain")
	var meta := {"seed": run_seed, "n": layout.samples(), "half": layout.outer_half(), "placements": [], "groups": [],
		"vista": [], "textures": PlanetDef.dress("textures"), "air": {}}
	for key: String in level.air:
		var v: Variant = level.air[key]
		meta.air[key] = [v.r, v.g, v.b] if v is Color else v
	if level.tide:
		meta["tide"] = float(Net.arg("tide", str(level.tide.clock.rules.low)))
	meta["objects"] = {}
	for def: MapObjectDef in Content.map_objects.values():
		if def.model != "":
			meta.objects[def.id] = {"glb": ProjectSettings.globalize_path(def.model), "scale": def.scale,
				"color": _rgb(def.color), "trim": _rgb(def.trim), "paints": {},
				"glow": _rgb(Content.rarity_color(def.rarity) if def.rarity != "" else def.glow)}
			for surface: String in def.paints:
				meta.objects[def.id].paints[surface] = _rgb(def.paints[surface])
	var by_id := {}
	for p in Content.level_piece_list():
		by_id[p.id] = p
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and by_id.has(pl.id) and by_id[pl.id].glb != "":
			meta.placements.append({"id": pl.id, "glb": ProjectSettings.globalize_path(by_id[pl.id].glb), "rot": pl.rot,
				"x": pl.center.x, "y": pl.center.y + pl.lift, "z": pl.center.z, "props": pl.props,
				"structure": by_id[pl.id].has_tag(LevelPieceDef.TAG_STRUCTURE)})
	var vista := level.get_node_or_null("Vista")
	if vista:
		for c: Node3D in vista.get_children():
			if c.scene_file_path != "":
				meta.vista.append({"glb": ProjectSettings.globalize_path(c.scene_file_path), "x": c.position.x, "y": c.position.y,
					"z": c.position.z, "yaw": c.rotation.y})
	_floats("terrain", layout.terrain)
	_floats("water", layout.water)
	var land: Array = (level.get_node("FarGround") as MeshInstance3D).mesh.surface_get_arrays(0)
	_bytes("far_v", (land[Mesh.ARRAY_VERTEX] as PackedVector3Array).to_byte_array())
	_bytes("far_i", (land[Mesh.ARRAY_INDEX] as PackedInt32Array).to_byte_array())
	_floats("density", view.grass)
	_bytes("colors", view.colors.to_byte_array())
	_bytes("splat_a", view.splat_a)
	_bytes("splat_b", view.splat_b)
	var at := _place(level, meta.placements)
	meta["at"] = [at.x, at.z]
	_scatter(level, at, float(Net.arg("radius", "70")), meta)
	_bytes("meta.json", JSON.stringify(meta).to_utf8_buffer(), "")
	print("[dump] seed %d at (%.1f, %.1f) -> %s" % [run_seed, at.x, at.z, _out])
	get_tree().quit()


func _rgb(c: Color) -> Array:
	return [c.r, c.g, c.b]


func _place(level: Level, placements: Array) -> Vector3:
	if Net.has_arg("at"):
		var a := Net.arg("at").split(",")
		return Vector3(float(a[0]), level.height_at(float(a[0]), float(a[1])), float(a[1]))
	var best := Vector3.ZERO
	var dist := INF
	for p: Dictionary in placements:
		if p.structure and p.props and Vector2(p.x, p.z).length() < dist:
			dist = Vector2(p.x, p.z).length()
			best = Vector3(p.x, p.y, p.z)
	return best


func _scatter(level: Level, at: Vector3, radius: float, meta: Dictionary) -> void:
	var scatter: LevelScatter = level.get_node("Scatter")
	var groups := {}
	var reach := ceili(radius / LevelScatter.CHUNK)
	var c0 := floori((at.x + level.outer_half) / LevelScatter.CHUNK)
	var c1 := floori((at.z + level.outer_half) / LevelScatter.CHUNK)
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var got := scatter._compute_chunk(Vector2i(c0 + dx, c1 + dz))
			for g: String in got:
				if not groups.has(g):
					groups[g] = [got[g][0], PackedFloat32Array(), got[g][2], got[g][3]]
				var all: PackedFloat32Array = groups[g][1]
				all.append_array(got[g][1])
				groups[g][1] = all
	var k := 0
	for g: String in groups:
		var mesh: Mesh = groups[g][0]
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] == null or arrays[Mesh.ARRAY_INDEX].is_empty():
			index.resize(verts.size())
			for i in verts.size():
				index[i] = i
		else:
			index = arrays[Mesh.ARRAY_INDEX]
		_bytes("g%d_v" % k, verts.to_byte_array())
		_bytes("g%d_n" % k, (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).to_byte_array())
		_bytes("g%d_i" % k, index.to_byte_array())
		_bytes("g%d_c" % k, (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).to_byte_array())
		if arrays[Mesh.ARRAY_TEX_UV] != null and not arrays[Mesh.ARRAY_TEX_UV].is_empty():
			_bytes("g%d_uv" % k, (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).to_byte_array())
			_bytes("g%d_uv2" % k, (arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array).to_byte_array())
		_floats("g%d_b" % k, groups[g][1])
		var params := {}
		var mat: Material = scatter._materials[groups[g][2]]
		if mat is ShaderMaterial:
			for u: Dictionary in mat.shader.get_shader_uniform_list():
				var v: Variant = mat.get_shader_parameter(u.name)
				if v is float:
					params[u.name] = v
		meta.groups.append({"name": g, "kind": groups[g][2], "range": groups[g][3], "params": params})
		k += 1


func _floats(name: String, data: PackedFloat32Array) -> void:
	_bytes(name, data.to_byte_array())


func _bytes(name: String, data: PackedByteArray, ext: String = ".bin") -> void:
	var f := FileAccess.open(_out.path_join(name + ext), FileAccess.WRITE)
	f.store_buffer(data)
	f.close()
