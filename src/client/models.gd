class_name Models
## Loads .glb models built by tools/blender/build_models.py and colours them by meaning.
## A model has two materials: "body" (dark matte) and "neon" (glowing parts); the game replaces both,
## so mods and rarities can recolour the same model.

const PLAYER := "res://mods/core/models/player.glb"
## The hero's surfaces that are ghostly, or turn ghostly at the neck: the skin.
const GHOSTLY: Array[String] = ["ghost_arm", "ghost", "ghost_hand", "face_liquid", "skin"]
## Collision spheres keeping the swinging hair off the head, neck and shoulders: bone -> radius.
const HAIR_COLLIDERS := {"hair_col_head": 0.105, "hair_col_neck": 0.075, "hair_col_shoulder_l": 0.06,
		"hair_col_shoulder_r": 0.06}
## How the hair swings: (stiffness, drag, gravity). Stiff and damped, so the locks keep their shape and
## sway together instead of flying out one by one.
const HAIR_FEEL := Vector3(3.0, 0.8, 0.2)
## The same for the torn strips of the jeans round the ghost leg: spheres down the shin.
const RAG_COLLIDERS := {"rag_col_0": 0.062, "rag_col_1": 0.055, "rag_col_2": 0.046}
const CHEST := "res://mods/core/models/chest.glb"
const TOON_VAT := preload("res://src/client/toon_vat.gdshader")

static var _meshes: Dictionary = {}


## The first mesh of the model, or null when the file is missing or holds no mesh.
static func mesh(path: String) -> Mesh:
	if _meshes.has(path):
		return _meshes[path]
	var found: Mesh = null
	var root := _scene(path)
	if root:
		var mi := _first_mesh_instance(root)
		if mi:
			found = mi.mesh
			_toon_surfaces(found)
		root.free()
	if found == null:
		push_warning("[models] no mesh in %s" % path)
	_meshes[path] = found
	return found


## The model's node tree, or null. A .pck packed by tools/pack_mod.gd has the .glb itself, not Godot's import
## of it: that is read at run time.
static func _scene(path: String) -> Node:
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		return scene.instantiate() if scene else null
	if path.get_extension() != "glb" or not FileAccess.file_exists(path):
		return null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_buffer(FileAccess.get_file_as_bytes(path), path.get_base_dir(), state) != OK:
		return null
	return document.generate_scene(state)


## A node with the model, its surfaces using the given materials. Null when the model can't be loaded.
static func instance(path: String, body: Material, neon: Material) -> MeshInstance3D:
	var m := mesh(path)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = m
	set_materials(mi, body, neon)
	return mi


## Replaces the "body" and "neon" surfaces; any other surface (the hero's skin, clothes, hair) keeps the
## material it was exported with.
static func set_materials(mi: MeshInstance3D, body: Material, neon: Material) -> void:
	for i in mi.mesh.get_surface_count():
		var mat := _replacement(mi.mesh, i, body, neon)
		if mat:
			mi.set_surface_override_material(i, mat)


## A copy of the mesh with its surfaces set to the given materials (for MultiMesh, which has no
## per-surface overrides).
static func with_materials(m: Mesh, body: Material, neon: Material) -> ArrayMesh:
	var copy := m.duplicate() as ArrayMesh
	for i in copy.get_surface_count():
		var mat := _replacement(copy, i, body, neon)
		if mat:
			copy.surface_set_material(i, mat)
	return copy


## A copy of the mesh playing the model's vertex animation on a MultiMesh: "body" and "neon" surfaces take
## the given materials, the others are cel shaded as before, and all of them sample the texture.
static func animated(m: Mesh, anim: EnemyAnim, texture: Texture2D, body: ShaderMaterial,
		neon: ShaderMaterial) -> ArrayMesh:
	var copy := m.duplicate() as ArrayMesh
	for i in copy.get_surface_count():
		var mat := _replacement(copy, i, body, neon) as ShaderMaterial
		if mat == null:
			var own := copy.surface_get_material(i) as ShaderMaterial
			if own == null or own.shader != Palette.TOON:
				push_warning("[models] surface '%s' can't be animated" % _surface_name(copy, i))
				continue
			mat = own.duplicate() as ShaderMaterial
			mat.shader = TOON_VAT
		set_vat(mat, anim, texture)
		copy.surface_set_material(i, mat)
	copy.custom_aabb = anim.bounds
	return copy


## Points a material that includes vat.gdshaderinc at a model's animation.
static func set_vat(mat: ShaderMaterial, anim: EnemyAnim, texture: Texture2D) -> void:
	mat.set_shader_parameter("vat_texture", texture)
	mat.set_shader_parameter("vat_ids_per_row", anim.ids_per_row)
	mat.set_shader_parameter("vat_rows_per_frame", anim.rows_per_frame)


## The vertex animation texture of a model, or null when its data is missing or damaged.
static func vat_texture(anim: EnemyAnim) -> ImageTexture:
	var width := anim.ids_per_row * 2
	var height := anim.frames * anim.rows_per_frame
	var size := width * height * 8  # RGBA half floats
	var packed := FileAccess.get_file_as_bytes(anim.data_path)
	var data := packed.decompress(size, FileAccess.COMPRESSION_GZIP) if not packed.is_empty() else packed
	if data.size() != size:
		push_warning("[models] bad vertex animation in %s" % anim.data_path)
		return null
	return ImageTexture.create_from_image(Image.create_from_data(width, height, false, Image.FORMAT_RGBAH, data))


## A copy of the mesh carrying, in CUSTOM0, normals averaged over every vertex at the same place across all
## surfaces. The outline (Palette.outline) pushes the hull along them, so it stays closed at hard edges and
## where one material meets another. Cached per mesh.
static func with_outline_normals(m: Mesh) -> ArrayMesh:
	if m.has_meta("outlined"):
		return m.get_meta("outlined")
	var surfaces: Array[Array] = []
	var sums: Dictionary = {}  # snapped position -> summed normal
	for i in m.get_surface_count():
		var arrays := m.surface_get_arrays(i)
		surfaces.append(arrays)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for v in verts.size():
			var key := verts[v].snapped(Vector3.ONE * 0.0005)
			sums[key] = sums.get(key, Vector3.ZERO) + normals[v]
	var out := ArrayMesh.new()
	var flags := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	for i in surfaces.size():
		var arrays := surfaces[i]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var custom := PackedFloat32Array()
		custom.resize(verts.size() * 4)
		for v in verts.size():
			var n := (sums[verts[v].snapped(Vector3.ONE * 0.0005)] as Vector3).normalized()
			custom[v * 4] = n.x
			custom[v * 4 + 1] = n.y
			custom[v * 4 + 2] = n.z
		arrays[Mesh.ARRAY_CUSTOM0] = custom
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		out.surface_set_material(i, m.surface_get_material(i))
		if m is ArrayMesh:
			out.surface_set_name(i, (m as ArrayMesh).surface_get_name(i))
	m.set_meta("outlined", out)
	return out


## A copy of a skinned mesh carrying each vertex's rest position in CUSTOM0: shaders get VERTEX already posed,
## and what they draw at a place of the body has to stay there. Keeps the levels of detail. Cached per mesh.
static func with_rest_positions(m: Mesh) -> Mesh:
	if m.has_meta("rest_positions"):
		return m.get_meta("rest_positions")
	var out := ArrayMesh.new()
	for i in m.get_surface_count():
		var arrays := m.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		arrays[Mesh.ARRAY_CUSTOM0] = verts.to_byte_array().to_float32_array()
		var flags := Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() == verts.size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], _lods(m, i, verts.size()), flags)
		out.surface_set_material(i, m.surface_get_material(i))
		out.surface_set_name(i, (m as ArrayMesh).surface_get_name(i))
	m.set_meta("rest_positions", out)
	return out


## The levels of detail of a surface, as add_surface_from_arrays takes them: edge length -> indices.
static func _lods(m: Mesh, surface: int, vertex_count: int) -> Dictionary:
	var out := {}
	for lod: Dictionary in RenderingServer.mesh_get_surface(m.get_rid(), surface).get("lods", []):
		var data: PackedByteArray = lod["index_data"]
		var indices := PackedInt32Array()
		if vertex_count > 65535:
			indices = data.to_int32_array()
		else:  # 16 bit indices
			indices.resize(data.size() / 2)
			for k in indices.size():
				indices[k] = data.decode_u16(k * 2)
		out[lod["edge_length"]] = indices
	return out


## True when some surface keeps the colours it was exported with (anything but "body" and "neon").
static func has_own_colors(m: Mesh) -> bool:
	for i in m.get_surface_count():
		var name := _surface_name(m, i)
		if not (name.is_empty() or name.begins_with("body") or name.begins_with("neon")):
			return true
	return false


static func is_neon(m: Mesh, surface: int) -> bool:
	return _surface_name(m, surface).begins_with("neon")


## The game's material for a "body" or "neon" surface, null for a surface that keeps its own.
static func _replacement(m: Mesh, surface: int, body: Material, neon: Material) -> Material:
	var name := _surface_name(m, surface)
	if name.begins_with("neon"):
		return neon
	if name.begins_with("body") or name.is_empty():
		return body
	return null


static func _surface_name(m: Mesh, surface: int) -> String:
	var mat := m.surface_get_material(surface)
	var name := mat.resource_name if mat else ""
	if name.is_empty() and m is ArrayMesh:
		name = (m as ArrayMesh).surface_get_name(surface)
	return name


## The hero: its skinned model (tools/blender/hero.py) with the skeleton, the AnimationPlayer holding its
## animations (see PlayerAnimator), "body" and "neon" surfaces set to the given materials, and the bone
## chains of the hair and of the jeans' rags swinging on SpringBoneSimulator3D nodes, kept off the body by
## collision spheres. Null when the model is missing.
static func player(body: Material, neon: Material) -> Node3D:
	if not ResourceLoader.exists(PLAYER):
		return null
	var scene := load(PLAYER) as PackedScene
	if scene == null:
		return null
	var root := scene.instantiate() as Node3D
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if skeletons.is_empty() or meshes.is_empty():
		push_warning("[models] no skinned hero in %s" % PLAYER)
		root.free()
		return null
	for mi: MeshInstance3D in meshes:
		if not mi.mesh.has_meta("toon"):
			_toon_surfaces(mi.mesh)
			_hero_skin(mi.mesh)
			mi.mesh.set_meta("toon", true)
		mi.mesh = with_rest_positions(mi.mesh)
		set_materials(mi, body, neon)
		for i in mi.mesh.get_surface_count():
			var arm := mi.mesh.surface_get_material(i)
			# each hero fades its own ghostly parts and surges its own leg (see set_ghost_presence, set_leg_surge)
			if arm and arm.resource_name in GHOSTLY:
				var own := arm.duplicate() as ShaderMaterial
				if own.next_pass:
					own.next_pass = own.next_pass.duplicate()
				mi.set_surface_override_material(i, own)
				if own.resource_name == "ghost_hand":  # hidden until the third blow sends it out, and never too faint then
					own.set_shader_parameter("fade", 0.0)
					own.set_shader_parameter("surge", 0.35)
	var sk := skeletons[0] as Skeleton3D
	sk.add_child(Tremor.new())  # the right arm shakes as the ghostly parts fade (see set_ghost_presence)
	FaceSteam.attach(sk)  # steam off the blank face
	# the hair swings relative to the chest, stiff enough to keep its shape, pushed back by the run
	var wind := HairWind.new()
	sk.add_child(wind)
	wind.sim = _swing(sk, "hair", 2, 0.04, 0.012, HAIR_FEEL, HAIR_COLLIDERS, "chest")
	_swing(sk, "rag", 1, 0.1, 0.012, Vector3(2.2, 0.25, 0.8), RAG_COLLIDERS)
	return root


## Swings the chains "<prefix>_<k>_0" … "<prefix>_<k>_<last>" on a simulator of their own. The last bone
## is extended by tip metres; feel is (stiffness, drag, gravity); colliders is bone name -> sphere radius.
## With a centre bone the chains swing relative to it instead of the world: its own motion does not count.
static func _swing(sk: Skeleton3D, prefix: String, last: int, tip: float, radius: float, feel: Vector3,
		colliders: Dictionary, centre := "") -> SpringBoneSimulator3D:
	var chains := 0
	while sk.find_bone("%s_%d_0" % [prefix, chains]) >= 0:
		chains += 1
	var sim := SpringBoneSimulator3D.new()
	sim.setting_count = chains
	for i in chains:
		sim.set_root_bone_name(i, "%s_%d_0" % [prefix, i])
		sim.set_end_bone_name(i, "%s_%d_%d" % [prefix, i, last])
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_length(i, tip)
		sim.set_radius(i, radius)
		sim.set_stiffness(i, feel.x)
		sim.set_drag(i, feel.y)
		sim.set_gravity(i, feel.z)
		if centre != "":
			sim.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_BONE)
			sim.set_center_bone_name(i, centre)
	for bone: String in colliders:
		if sk.find_bone(bone) < 0:
			continue
		var col := SpringBoneCollisionSphere3D.new()
		col.bone_name = bone
		col.radius = colliders[bone]
		sim.add_child(col)
	sk.add_child(sim)
	return sim


## How solid the hero's ghostly parts are, 0 to 1: 1 hides what is behind them, 0 is barely visible. All of
## them, the head, the neck, the arm, the leg and the flying hand, are always equally solid. They start at 0.5.
## The right arm trembles by as much as they are see-through: not at all at 1.
## hero is what player() returned, or a parent of it.
static func set_ghost_presence(hero: Node, presence: float) -> void:
	for tremor: Tremor in hero.find_children("*", "Tremor", true, false):
		tremor.strength = 1.0 - clampf(presence, 0.0, 1.0)
	for mi: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var part := mi.get_surface_override_material(i) as ShaderMaterial
			if part and part.resource_name in GHOSTLY:
				if part.next_pass:  # the skin: its next pass is the neck turned into space
					part = part.next_pass as ShaderMaterial
				part.set_shader_parameter("presence", clampf(presence, 0.0, 1.0))


## How much of the ghost hand that flies off with the polearm is shown, 0 (not at all) to 1.
static func set_ghost_hand(hero: Node, shown: float) -> void:
	for mi: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var hand := mi.get_surface_override_material(i) as ShaderMaterial
			if hand and hand.resource_name == "ghost_hand":
				hand.set_shader_parameter("fade", clampf(shown, 0.0, 1.0))


## A burst of power through the hero's ghost leg, 0 to 1: at 1 it turns solid and blazes. For the dash.
static func set_leg_surge(hero: Node, surge: float) -> void:
	for mi: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var leg := mi.get_surface_override_material(i) as ShaderMaterial
			if leg and leg.resource_name == "ghost":
				leg.set_shader_parameter("surge", clampf(surge, 0.0, 1.0))


## The hero's AnimationPlayer, or null.
static func animation_player(hero: Node) -> AnimationPlayer:
	var found := hero.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null


## The hero's skin turns into space at the neck, unlike any other model's "skin".
static func _hero_skin(m: Mesh) -> void:
	for i in m.get_surface_count():
		var toon := m.surface_get_material(i) as ShaderMaterial
		if toon and toon.resource_name == "skin":
			var skin := Palette.hero_skin(toon.get_shader_parameter("albedo"))
			skin.resource_name = toon.resource_name
			(m as ArrayMesh).surface_set_material(i, skin)


## The materials the model was exported with (the hero's skin, clothes, hair) get the game's cel shading;
## a "ghost" surface (the hero's ghostly parts) is a window into space, a "blade" one is the self-lit energy metal.
static func _toon_surfaces(m: Mesh) -> void:
	if not m is ArrayMesh:
		return
	for i in m.get_surface_count():
		var mat := m.surface_get_material(i) as BaseMaterial3D
		if mat == null:
			continue
		if mat.resource_name.begins_with("face_liquid"):
			var face := Palette.face_space()
			face.resource_name = mat.resource_name
			(m as ArrayMesh).surface_set_material(i, face)
			continue
		if mat.resource_name == "hair":
			var hair := Palette.hair()
			hair.resource_name = mat.resource_name
			(m as ArrayMesh).surface_set_material(i, hair)
			continue
		if mat.resource_name.begins_with("ghost"):
			var ghost := Palette.ghost(_middle(m, i))
			ghost.resource_name = mat.resource_name  # the name tells the leg from the arm
			(m as ArrayMesh).surface_set_material(i, ghost)
			continue
		if mat.resource_name.begins_with("blade"):
			(m as ArrayMesh).surface_set_material(i, Palette.blade(mat.albedo_color))
			continue
		var toon := Palette.toon(mat.albedo_color, true)
		if mat.emission_enabled:
			toon.set_shader_parameter("emission", mat.emission)
			toon.set_shader_parameter("emission_energy", mat.emission_energy_multiplier)
		toon.resource_name = mat.resource_name  # the name says which surfaces the game replaces
		(m as ArrayMesh).surface_set_material(i, toon)


## The middle of a surface's bounds.
static func _middle(m: Mesh, surface: int) -> Vector3:
	var box := AABB()
	var verts: PackedVector3Array = m.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	for v in verts.size():
		box = AABB(verts[v], Vector3.ZERO) if v == 0 else box.expand(verts[v])
	return box.get_center()


static func _first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for child in node.get_children():
		var found := _first_mesh_instance(child)
		if found:
			return found
	return null
