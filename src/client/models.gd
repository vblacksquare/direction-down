class_name Models
## Loads .glb models built by tools/blender/build_models.py and colours them by meaning.
## A model has two materials: "body" (dark matte) and "neon" (glowing parts); the game replaces both,
## so mods and rarities can recolour the same model.

const PLAYER := "res://mods/core/models/player.glb"
## What the hero wears is gone once he has been taken apart so far (set_formed).
const WORN_GOES := 0.3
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
## The bones the hero's layers (SwingLayer, ThrowLayer, CastLayer, PoseFade) turn. A model that has them all is a
## hero: with the hero's clips it fights like him. Any other plays its own clips.
const HERO_BONES: Array[String] = ["hips", "spine", "chest", "neck", "head", "polearm",
		"shoulder.L", "upper_arm.L", "forearm.L", "hand.L", "shoulder.R", "upper_arm.R", "forearm.R", "hand.R",
		"thigh.L", "shin.L", "foot.L", "toe.L", "thigh.R", "shin.R", "foot.R", "toe.R"]
## What a chain of CharacterDef.swings does if it does not say: a light cloth.
const SWINGS := {"stiffness": 1.5, "drag": 0.4, "gravity": 0.6, "radius": 0.02, "tip": 0.1, "centre": "", "off": {},
	"behind": {}, "floor": 0.0, "fall": 0.0, "wind": 0.0}
const TOON_VAT := preload("res://src/client/toon_vat.gdshader")

## Nodes of a map object's model that move by themselves (MapObjectView), by part().
const PARTS: Array[String] = ["lid", "emblem"]

static var _meshes: Dictionary = {}
static var _parts: Dictionary = {}
## Animation textures made ahead (MatchPrep), by data path; each is taken once.
static var prepared_vat: Dictionary = {}


## The model as one mesh: every mesh of the file where it stands in it, the surfaces of one material drawn
## together, textured surfaces with their own materials. Null when the file is missing or holds no mesh.
## The nodes named in PARTS are left out unless `whole`.
static func mesh(path: String, whole: bool = false) -> Mesh:
	var key := path + "*" if whole else path
	if _meshes.has(key):
		return _meshes[key]
	var found: Mesh = null
	var scene := ModFiles.scene(path)
	if scene:
		var root := scene.instantiate()
		found = _joined(root, [] if whole else PARTS)
		if found:
			# A model with baked animation has its vertex ids where the texture's UVs were.
			_toon_surfaces(found, EnemyAnim.of(path) == null)
		root.free()
	if found == null:
		push_warning("[models] no mesh in %s" % path)
	_meshes[key] = found
	return found


## The meshes under `root` as one, but for the nodes called as in `skip`. A file of one mesh that stands at the origin
## gives that mesh, with its levels of detail.
static func _joined(root: Node, skip: Array) -> Mesh:
	var found := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		found.push_front(root)
	found = found.filter(func(mi: MeshInstance3D) -> bool: return mi.mesh is ArrayMesh and String(mi.name) not in skip)
	if found.is_empty():
		return null
	var first: MeshInstance3D = found[0]
	if found.size() == 1 and _placed(first, root).is_equal_approx(Transform3D.IDENTITY):
		return first.mesh
	var tools: Dictionary = {}  # [material, format] -> [SurfaceTool, material, surface name]
	for mi: MeshInstance3D in found:
		var at := _placed(mi, root)
		for i in mi.mesh.get_surface_count():
			var material := mi.get_active_material(i)
			var key := [material, (mi.mesh as ArrayMesh).surface_get_format(i)]
			if not tools.has(key):
				tools[key] = [SurfaceTool.new(), material, (mi.mesh as ArrayMesh).surface_get_name(i)]
			(tools[key][0] as SurfaceTool).append_from(mi.mesh, i, at)
	var out := ArrayMesh.new()
	for entry: Array in tools.values():
		(entry[0] as SurfaceTool).commit(out)
		out.surface_set_material(out.get_surface_count() - 1, entry[1])
		out.surface_set_name(out.get_surface_count() - 1, entry[2])
	return out


## Where a node of a model stands in it, seen from its root.
static func _placed(node: Node3D, root: Node) -> Transform3D:
	var out := Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != root:
		if at is Node3D:
			out = (at as Node3D).transform * out
		at = at.get_parent()
	return out


## The mesh node called `part` of a model made of several (the lid of a chest): {"mesh", "origin"}, or {}.
static func part(path: String, part_name: String) -> Dictionary:
	var found: Dictionary = parts(path).get(part_name, {})
	if not found.is_empty():
		_toon_surfaces(found.mesh)  # one shaded before is left as it is
	return found


## Every mesh node of a file by its name, as `part` gives them but not shaded yet: the file is taken apart once, however
## many things it holds (the library of what heroes wear has two hundred).
static func parts(path: String) -> Dictionary:
	if not _parts.has(path):
		var found := {}
		var scene := ModFiles.scene(path)
		if scene:
			var root := scene.instantiate()
			for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
				if not found.has(String(mi.name)):
					found[String(mi.name)] = {"mesh": mi.mesh, "origin": mi.position}
			root.free()
		_parts[path] = found
	return _parts[path]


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
		if mat == null and _is_textured(copy.surface_get_material(i)):
			# The instance colour (hit flash, effects, looks) reaches a textured surface as vertex colour.
			mat = copy.surface_get_material(i).duplicate()
			(mat as BaseMaterial3D).vertex_color_use_as_albedo = true
		if mat:
			copy.surface_set_material(i, mat)
	return copy


static func _is_textured(material: Material) -> bool:
	return material is BaseMaterial3D and (material as BaseMaterial3D).albedo_texture != null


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
			mat.set_shader_parameter("charged", own.resource_name.begins_with("charge"))
		set_vat(mat, anim, texture)
		copy.surface_set_material(i, mat)
	copy.custom_aabb = anim.bounds
	return copy


## Points a material that includes vat.gdshaderinc at a model's animation.
static func set_vat(mat: ShaderMaterial, anim: EnemyAnim, texture: Texture2D) -> void:
	mat.set_shader_parameter("vat_texture", texture)
	mat.set_shader_parameter("vat_ids_per_row", anim.ids_per_row)
	mat.set_shader_parameter("vat_rows_per_frame", anim.rows_per_frame)
	mat.set_shader_parameter("vat_grounded", anim.grounded)


## The vertex animation texture of a model, or null when its data is missing or damaged.
static func vat_texture(anim: EnemyAnim) -> ImageTexture:
	if prepared_vat.has(anim.data_path):
		var made: ImageTexture = prepared_vat[anim.data_path]
		prepared_vat.erase(anim.data_path)
		return made
	var image := vat_image(anim)
	return ImageTexture.create_from_image(image) if image else null


## The pixels of it, unpacked. Arithmetic and reading alone: on any thread.
static func vat_image(anim: EnemyAnim) -> Image:
	# Of vertices: two texels of half floats a vertex and frame. Of bones: three of floats a bone and frame.
	var width := anim.ids_per_row * (3 if anim.bones else 2)
	var height := anim.frames - anim.rows_per_frame if anim.bones else anim.frames * anim.rows_per_frame
	var size := width * height * (16 if anim.bones else 8)
	Perf.read(anim.data_path)
	var packed := FileAccess.get_file_as_bytes(anim.data_path)
	var data := packed.decompress(size, FileAccess.COMPRESSION_GZIP) if not packed.is_empty() else packed
	if data.size() != size:
		push_warning("[models] bad vertex animation in %s" % anim.data_path)
		return null
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBAF if anim.bones else Image.FORMAT_RGBAH, data)


## A copy of the mesh carrying, in CUSTOM0, normals averaged over every vertex at the same place across all
## surfaces. The outline (Palette.outline) pushes the hull along them, so it stays closed at hard edges and
## where one material meets another. Cached per mesh.
static func with_outline_normals(m: Mesh) -> ArrayMesh:
	if m.has_meta("outlined"):
		return m.get_meta("outlined")
	var surfaces: Array[Array] = []
	var sums: Dictionary = {}  # snapped position -> summed normal
	for i in m.get_surface_count():
		Perf.read_back("outline normals")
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
	while not _rest_positions_step(m):
		pass
	return m.get_meta("rest_positions")


## One surface of with_rest_positions, which of the hero's mesh takes several frames: true when there is no more.
static func _rest_positions_step(m: Mesh) -> bool:
	if m.has_meta("rest_positions"):
		return true
	var out: ArrayMesh = m.get_meta("rest_building") if m.has_meta("rest_building") else ArrayMesh.new()
	m.set_meta("rest_building", out)
	var i := out.get_surface_count()
	if i < m.get_surface_count():
		Perf.read_back("rest positions")
		var arrays := m.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		arrays[Mesh.ARRAY_CUSTOM0] = verts.to_byte_array().to_float32_array()
		var flags := Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() == verts.size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], _lods(m, i, verts.size()), flags)
		out.surface_set_material(i, m.surface_get_material(i))
		out.surface_set_name(i, (m as ArrayMesh).surface_get_name(i))
		# A surface the engine refuses would be asked for again and again.
		if out.get_surface_count() > i and i + 1 < m.get_surface_count():
			return false
	m.set_meta("rest_positions", out)
	m.remove_meta("rest_building")
	return true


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
		if not (name.is_empty() or name.begins_with("body") or name.begins_with("neon")) \
				or (name.is_empty() and _is_textured(m.surface_get_material(i))):
			return true
	return false


static func is_neon(m: Mesh, surface: int) -> bool:
	return _surface_name(m, surface).begins_with("neon")


## The game's material for a "body" or "neon" surface, null for a surface that keeps its own.
static func _replacement(m: Mesh, surface: int, body: Material, neon: Material) -> Material:
	var name := _surface_name(m, surface)
	if name.begins_with("neon"):
		return neon
	if name.begins_with("body") or (name.is_empty() and not _is_textured(m.surface_get_material(surface))):
		return body
	return null


static func _surface_name(m: Mesh, surface: int) -> String:
	var mat := m.surface_get_material(surface)
	var name := mat.resource_name if mat else ""
	if name.is_empty() and m is ArrayMesh:
		name = (m as ArrayMesh).surface_get_name(surface)
	return name


## What player() makes of a hero's mesh once and keeps with it, in steps MatchPrep takes ahead of the first hero:
## one that returns false has more to do and is to be called again. A mod's own character needs them for the surfaces
## that are painted or ghostly (_character): read back from the graphics card all at once, they are a long frame.
static func player_steps(path: String) -> Array[Callable]:
	var own := path != PLAYER and path != ""
	if not own and not ResourceLoader.exists(PLAYER):
		return []
	# Held from one call to the next: what is half done is kept with the meshes.
	var held: Array[PackedScene] = []
	var each := func(work: Callable) -> bool:
		if held.is_empty():
			held.append(ModFiles.scene(path) if own else load(PLAYER) as PackedScene)
		var scene := held[0]
		if scene == null:
			return true
		var root := scene.instantiate()
		var meshes := root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			meshes.append(root)
		var done := true
		for mi: MeshInstance3D in meshes:
			if mi.mesh == null:
				continue
			var got: Variant = work.call(mi)
			if got is bool and not got:
				done = false
				break
		root.free()
		return done
	if own:
		return [
			each.bind(func(mi: MeshInstance3D) -> void: _dress_own(mi.mesh)),
			each.bind(func(mi: MeshInstance3D) -> bool:
				return not _wants_rest(mi, path) or _rest_positions_step(mi.mesh)),
		]
	return [
		each.bind(func(mi: MeshInstance3D) -> void: _dress_hero(mi.mesh)),
		each.bind(func(mi: MeshInstance3D) -> bool: return _rest_positions_step(mi.mesh)),
	]


## Whether _character gives this mesh of the character at `path` its rest positions: ghostly or painted (_paint).
static func _wants_rest(mi: MeshInstance3D, path: String) -> bool:
	if mi.skin and _has_ghostly(mi.mesh):
		return true
	for def: CharacterDef in Content.characters.values():
		if def.model == path and not def.surfaces.is_empty():
			for i in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_material(i) is BaseMaterial3D and def.surfaces.has(_surface_name(mi.mesh, i)):
					return true
			return false
	return false


static func _dress_hero(m: Mesh) -> void:
	if m.has_meta("toon"):
		return
	_toon_surfaces(m)
	_hero_skin(m)
	m.set_meta("toon", true)


## The hero: its skinned model (tools/blender/hero.py) with the skeleton, the AnimationPlayer holding its
## animations (see PlayerAnimator), "body" and "neon" surfaces set to the given materials, and the bone
## chains of the hair and of the jeans' rags swinging on SpringBoneSimulator3D nodes, kept off the body by
## collision spheres. Null when the model is missing.
## path: the character's own model (CharacterDef.model) instead; one that can't be used gives the hero.
static func player(body: Material, neon: Material, path: String = PLAYER) -> Node3D:
	if path != PLAYER and path != "":
		var own := _character(path, body, neon)
		if own:
			return own
		push_warning("[models] no character in %s: the hero stands in" % path)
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
		_dress_hero(mi.mesh)
		mi.mesh = with_rest_positions(mi.mesh)
		mi.mesh.set_meta("hero", true)
		set_materials(mi, body, neon)
		for i in mi.mesh.get_surface_count():
			if is_neon(mi.mesh, i) and neon:
				mi.set_surface_override_material(i, neon.duplicate())  # each hero's goes out by itself (set_neon)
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


## The model of a character: its own (CharacterDef.model) or the hero's.
static func path_of(character_id: String) -> String:
	var def: CharacterDef = Content.characters.get(character_id)
	return def.model if def and def.model != "" else PLAYER


static func is_hero(sk: Skeleton3D) -> bool:
	return HERO_BONES.all(func(bone: String) -> bool: return sk.find_bone(bone) >= 0)


## A mod's character. Its "body" and "neon" surfaces take the given materials, a surface with a texture keeps the
## material it came with unless CharacterDef.surfaces says otherwise, the others are cel shaded in their colour. Null when
## there is nothing to show.
static func _character(path: String, body: Material, neon: Material) -> Node3D:
	var scene := ModFiles.scene(path)
	var root := scene.instantiate() as Node3D if scene else null
	if root == null:
		return null
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	meshes = meshes.filter(func(mi: MeshInstance3D) -> bool: return mi.mesh != null)
	if meshes.is_empty():
		root.free()
		return null
	dress(root)
	for mi: MeshInstance3D in meshes:
		if mi.skin and _has_ghostly(mi.mesh):
			mi.mesh = with_rest_positions(mi.mesh)
		set_materials(mi, body, neon)
		for i in mi.mesh.get_surface_count():
			var part := mi.mesh.surface_get_material(i) as ShaderMaterial
			if part and part.resource_name in GHOSTLY:
				mi.set_surface_override_material(i, part.duplicate())
	var painted := false
	var hung := false
	for def: CharacterDef in Content.characters.values():
		if def.model != path:
			continue
		if not painted and not def.surfaces.is_empty():
			painted = true
			_paint(root, meshes, def.surfaces)
		if not hung and not def.swings.is_empty():
			hung = true
			_hang(root, def.swings)
	return root


## Puts the cel shading with pictures (toon_textured.gdshader) on the surfaces named in CharacterDef.surfaces.
static func _paint(root: Node, meshes: Array, surfaces: Dictionary) -> void:
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	var sk := skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
	var bone := sk.find_bone("hand.R") if sk else -1
	var left := surfaces.keys()
	for mi: MeshInstance3D in meshes:
		for i in mi.mesh.get_surface_count():
			var name := _surface_name(mi.mesh, i)
			var from := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if from == null or not surfaces.has(name):
				continue
			left.erase(name)
			if not mi.has_meta("painted"):
				mi.set_meta("painted", true)
				mi.mesh = with_rest_positions(mi.mesh)
			var look: Dictionary = surfaces[name]
			if bone >= 0 and not look.has("hand"):
				var hand := sk.get_bone_global_rest(bone)
				look = look.merged({"hand": hand.origin + hand.basis.y.normalized() * CastLayer.PALM})
			mi.set_surface_override_material(i, Palette.toon_textured(from, look))
	if not left.is_empty():
		push_warning("[models] no textured surface named %s" % ", ".join(left))


## The light on a body with CharacterDef.surfaces: flare, 0 to 1, is how far it blazes up for a spell; left, 0 to 1, how
## much of it is there at all.
static func set_flare(hero: Node, flare: float, left: float = 1.0) -> void:
	for mi in _drawn_under(hero):
		if mi.has_meta("painted"):
			mi.set_instance_shader_parameter("flare", clampf(flare, 0.0, 1.0))
			mi.set_instance_shader_parameter("glow_left", clampf(left, 0.0, 1.0))


## Lets the chains of CharacterDef.swings swing, each entry on a simulator of its own.
static func _hang(root: Node, swings: Array) -> void:
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var sk := skeletons[0] as Skeleton3D
	for entry: Dictionary in swings:
		var spec := SWINGS.merged(entry, true)
		var first: Array = (spec.get("chains", []) as Array).filter(func(bone: String) -> bool: return sk.find_bone(bone) >= 0)
		var sim := SpringBoneSimulator3D.new()
		sim.setting_count = first.size()
		for i in first.size():
			var last := sk.find_bone(first[i])
			while sk.get_bone_children(last).size() == 1:
				last = sk.get_bone_children(last)[0]
			sim.set_root_bone_name(i, first[i])
			sim.set_end_bone_name(i, sk.get_bone_name(last))
			sim.set_extend_end_bone(i, true)
			sim.set_end_bone_length(i, spec.tip)
			sim.set_radius(i, spec.radius)
			sim.set_stiffness(i, spec.stiffness)
			sim.set_drag(i, spec.drag)
			sim.set_gravity(i, spec.gravity)
			if spec.centre != "":
				sim.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_BONE)
				sim.set_center_bone_name(i, spec.centre)
		for bone_name: String in spec.off:
			var bone := sk.find_bone(bone_name)
			if bone < 0:
				continue
			# Down the bone to where the next one begins.
			var next := sk.get_bone_children(bone)
			var long := sk.get_bone_rest(next[0]).origin.length() if not next.is_empty() else 0.0
			var body := SpringBoneCollisionCapsule3D.new()
			body.bone_name = bone_name
			body.radius = spec.off[bone_name]
			body.height = long + 2.0 * body.radius
			body.position_offset = Vector3(0.0, long * 0.5, 0.0)
			sim.add_child(body)
		for bone_name: String in spec.behind:
			var bone := sk.find_bone(bone_name)
			if bone < 0:
				continue
			var inward := sk.get_bone_global_rest(bone).basis.orthonormalized().inverse()
			var back := SpringBoneCollisionPlane3D.new()
			back.bone_name = bone_name
			back.position_offset = inward * (Vector3.BACK * float(spec.behind[bone_name]))
			back.rotation_offset = Quaternion(Vector3.UP, inward * Vector3.BACK)
			sim.add_child(back)
		if spec.floor > 0.0:  # PlayerAnimator takes it away while the body is in the air
			var ground := SpringBoneCollisionPlane3D.new()
			ground.position.y = spec.floor
			sim.add_child(ground)
		if spec.wind > 0.0:
			var air := ClothWind.new()
			air.setup(sk, sim, first, spec.gravity, spec.wind)
			sk.add_child(air)
		sk.add_child(sim)
		if spec.fall > 0.0 and spec.centre == "":
			# The chains are simulated round this; PlayerAnimator takes it down with a body that drops fast.
			var centre := Node3D.new()
			centre.top_level = true
			centre.set_meta("fall", float(spec.fall))
			sk.add_child(centre)
			for i in first.size():
				sim.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_NODE)
				sim.set_center_node(i, sim.get_path_to(centre))


## Cel shades a model of a mod's: a surface with a texture keeps the material it came with.
static func dress(root: Node) -> void:
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for mi: MeshInstance3D in meshes:
		if mi.mesh:
			_dress_own(mi.mesh)


static func _dress_own(m: Mesh) -> void:
	if not m.has_meta("toon"):
		_toon_surfaces(m, true)
		m.set_meta("toon", true)


static func _has_ghostly(m: Mesh) -> bool:
	for i in m.get_surface_count():
		if _surface_name(m, i) in GHOSTLY or _surface_name(m, i) == "hair":
			return true
	return false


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


## Everything drawn under `hero`, but for what has no mesh: an effect or a mod's part hung on him may have none.
static func _drawn_under(hero: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh:
			out.append(mi)
	return out


## How solid the hero's ghostly parts are, 0 to 1: 1 hides what is behind them, 0 is barely visible. All of
## them, the head, the neck, the arm, the leg and the flying hand, are always equally solid. They start at 0.5.
## The right arm trembles by as much as they are see-through: not at all at 1.
## hero is what player() returned, or a parent of it.
static func set_ghost_presence(hero: Node, presence: float) -> void:
	for tremor: Tremor in hero.find_children("*", "Tremor", true, false):
		tremor.strength = 1.0 - clampf(presence, 0.0, 1.0)
	for mi in _drawn_under(hero):
		for i in mi.mesh.get_surface_count():
			var part := mi.get_surface_override_material(i) as ShaderMaterial
			if part and part.resource_name in GHOSTLY:
				if part.next_pass:  # the skin: its next pass is the neck turned into space
					part = part.next_pass as ShaderMaterial
				part.set_shader_parameter("presence", clampf(presence, 0.0, 1.0))


## How bright the hero's glowing parts are, the burning hem and the lines on the polearm: 0 (out) to 1.
static func set_neon(hero: Node, left: float) -> void:
	for mi in _drawn_under(hero):
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(i) as ShaderMaterial
			if mat and is_neon(mi.mesh, i):
				if not mat.has_meta("energy"):
					mat.set_meta("energy", mat.get_shader_parameter("emission_energy"))
				mat.set_shader_parameter("emission_energy", float(mat.get_meta("energy")) * clampf(left, 0.0, 1.0))


## How much of the hero is there, 0 to 1, as he comes into being out of gas (hero_forming.gdshaderinc), and how far he has
## been taken apart in the air since, 0 to 1. What he wears shows once he is whole, and goes with the body under it; the
## ghost hand that outlives him (PlayerAnimator) is not his to hide.
static func set_formed(hero: Node, formed: float, undone: float = 0.0) -> void:
	var whole := formed >= 1.0 and undone <= 0.0
	for mi in _drawn_under(hero):
		if mi.get_parent().get_parent() is GhostHand:
			continue
		if mi.skin and mi.mesh.has_meta("hero"):
			mi.set_instance_shader_parameter("formed", clampf(formed, 0.0, 1.0))
			mi.set_instance_shader_parameter("undone", clampf(undone, 0.0, 1.0))
			if whole == mi.has_meta("forming"):
				_swap_forming(mi, not whole)
		elif mi.skin or mi.get_parent() is BoneAttachment3D or mi.has_meta("worn"):
			mi.visible = formed >= 1.0 and undone < WORN_GOES


## The surfaces in the plain cel shading take the shader that can be half there, or get back what they had.
static func _swap_forming(mi: MeshInstance3D, on: bool) -> void:
	if not on:
		var had: Dictionary = mi.get_meta("forming")
		mi.remove_meta("forming")
		for i: int in had:
			if is_neon(mi.mesh, i):  # the hero's own: its light may have changed meanwhile
				(mi.get_surface_override_material(i) as ShaderMaterial).shader = Palette.TOON
			else:
				mi.set_surface_override_material(i, had[i])
		return
	var had := {}
	for i in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(i) as ShaderMaterial
		if mat == null or mat.shader != Palette.TOON:
			continue
		had[i] = mi.get_surface_override_material(i)
		if not is_neon(mi.mesh, i):
			mat = mat.duplicate()
			mi.set_surface_override_material(i, mat)
		mat.shader = Palette.TOON_FORMING
	mi.set_meta("forming", had)


## How much of the ghost hand that flies off with the polearm is shown, 0 (not at all) to 1.
static func set_ghost_hand(hero: Node, shown: float) -> void:
	for mi in _drawn_under(hero):
		for i in mi.mesh.get_surface_count():
			var hand := mi.get_surface_override_material(i) as ShaderMaterial
			if hand and hand.resource_name == "ghost_hand":
				hand.set_shader_parameter("fade", clampf(shown, 0.0, 1.0))


## A burst of power through the hero's ghost leg, 0 to 1: at 1 it turns solid and blazes. For the dash.
static func set_leg_surge(hero: Node, surge: float) -> void:
	for mi in _drawn_under(hero):
		for i in mi.mesh.get_surface_count():
			var leg := mi.get_surface_override_material(i) as ShaderMaterial
			if leg and leg.resource_name == "ghost":
				leg.set_shader_parameter("surge", clampf(surge, 0.0, 1.0))


## The hero's polearm by itself, to be drawn away from the body: the triangles of the skinned model that hang on
## the "polearm" bone, in that bone's space (the shaft along Y toward the blade). hero is what player() returned,
## or a parent of it. Null when there is none.
static func polearm(hero: Node) -> Node3D:
	while not polearm_step(hero):
		pass
	for mi in _drawn_under(hero):
		if mi.skin == null:
			continue
		var bind := _bind_of(mi, "polearm")
		if bind < 0:
			continue
		var whole: Mesh = mi.get_meta("whole", mi.mesh)
		var part: ArrayMesh = whole.get_meta("polearm")
		if part.get_surface_count() == 0:
			continue
		var own := MeshInstance3D.new()
		own.mesh = part
		own.transform = mi.skin.get_bind_pose(bind)  # the vertices stay in the model's space
		var root := Node3D.new()
		root.add_child(own)
		return root
	return null


## Cuts the polearm out of the hero's mesh, one surface a call (a loading screen takes them over several frames):
## true when there is no more to cut.
static func polearm_step(hero: Node) -> bool:
	for mi in _drawn_under(hero):
		if mi.skin == null:
			continue
		var bind := _bind_of(mi, "polearm")
		if bind < 0:
			continue
		var whole: Mesh = mi.get_meta("whole", mi.mesh)
		if whole.has_meta("polearm"):
			continue
		var work: Array = whole.get_meta("polearm_building") if whole.has_meta("polearm_building") else [ArrayMesh.new(), 0]
		whole.set_meta("polearm_building", work)
		if work[1] < whole.get_surface_count():
			_part_surface(work[0], mi, whole, bind, work[1])
			work[1] += 1
		if work[1] < whole.get_surface_count():
			return false
		whole.set_meta("polearm", work[0])
		whole.remove_meta("polearm_building")
	return true


## The bind of a skinned mesh's skin for a bone, -1 without one.
static func _bind_of(mi: MeshInstance3D, bone_name: String) -> int:
	var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	for i in mi.skin.get_bind_count():
		var bone := String(mi.skin.get_bind_name(i))
		if bone == "" and sk and mi.skin.get_bind_bone(i) >= 0:
			bone = sk.get_bone_name(mi.skin.get_bind_bone(i))
		if bone == bone_name:
			return i
	return -1


## Whether the hero's polearm is hidden (hide_polearm): something else is drawn in its place.
static func polearm_hidden(hero: Node) -> bool:
	return _drawn_under(hero).any(func(mi: MeshInstance3D) -> bool: return mi.has_meta("whole"))


## Hides or shows again what of the hero's skinned model hangs on the "polearm" bone, for a weapon drawn in its place.
## hero is what player() returned, or a parent of it.
static func hide_polearm(hero: Node, hidden: bool) -> void:
	while hidden and not unarmed_step(hero):
		pass
	for mi in _drawn_under(hero):
		if mi.skin == null or hidden == mi.has_meta("whole"):
			continue
		var bind := _bind_of(mi, "polearm")
		if bind < 0:
			continue
		var next: Mesh
		if hidden:
			var whole := mi.mesh
			next = whole.get_meta("unarmed")
			mi.set_meta("whole", whole)
		else:
			next = mi.get_meta("whole")
			mi.remove_meta("whole")
		var overrides: Array[Material] = []
		for i in mi.mesh.get_surface_count():
			overrides.append(mi.get_surface_override_material(i))
		mi.mesh = next
		for i in overrides.size():
			mi.set_surface_override_material(i, overrides[i])


## Makes the hero's mesh as it is while a weapon is drawn in its polearm's place (hide_polearm), one surface a call (a
## loading screen takes them over several frames): true when there is no more to make. Each surface is read back from
## the graphics card: all of them at once are a long frame.
static func unarmed_step(hero: Node) -> bool:
	for mi in _drawn_under(hero):
		if mi.skin == null:
			continue
		var bind := _bind_of(mi, "polearm")
		if bind < 0:
			continue
		var whole := mi.get_meta("whole", mi.mesh) as ArrayMesh
		if whole.has_meta("unarmed"):
			continue
		var work: Array = whole.get_meta("unarmed_building") if whole.has_meta("unarmed_building") else [ArrayMesh.new(), 0]
		whole.set_meta("unarmed_building", work)
		if work[1] < whole.get_surface_count():
			_shrunk_surface(work[0], whole, bind, work[1])
			work[1] += 1
		if work[1] < whole.get_surface_count():
			return false
		var out: ArrayMesh = work[0]
		for key: StringName in whole.get_meta_list():
			if key in [&"hero", &"toon"]:
				out.set_meta(key, whole.get_meta(key))
		whole.set_meta("unarmed", out)
		whole.remove_meta("unarmed_building")
	return true


## One surface of a skinned mesh into `out`, its triangles on one bind shrunk to nothing, so that every surface of
## the copy keeps its place.
static func _shrunk_surface(out: ArrayMesh, m: ArrayMesh, bind: int, s: int) -> void:
	Perf.read_back("unarmed hero")
	var arrays := m.surface_get_arrays(s)
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / count
	var on := PackedByteArray()
	on.resize(count)
	for v in count:
		for j in range(v * per, (v + 1) * per):
			if bones[j] == bind and weights[j] > 0.5:
				on[v] = 1
				break
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for t in range(0, index.size(), 3):
		if on[index[t]] and on[index[t + 1]] and on[index[t + 2]]:
			index[t + 1] = index[t]
			index[t + 2] = index[t]
	arrays[Mesh.ARRAY_INDEX] = index
	var format := m.surface_get_format(s)
	var flags := 0
	for i in 4:
		flags |= format & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + i * Mesh.ARRAY_FORMAT_CUSTOM_BITS))
	flags |= format & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	out.surface_set_material(s, m.surface_get_material(s))
	out.surface_set_name(s, m.surface_get_name(s))


## The triangles of a skinned mesh that go with one bind of its skin, unskinned, with the materials shown now. The
## ghost hand that rides the polearm is left out.
static func _part_surface(out: ArrayMesh, mi: MeshInstance3D, mesh_of: Mesh, bind: int, s: int) -> void:
	var mat := mi.get_active_material(s)
	Perf.read_back("polearm")
	var arrays := mesh_of.surface_get_arrays(s)
	if arrays.is_empty() or arrays[Mesh.ARRAY_BONES] == null or (mat and mat.resource_name == "ghost_hand"):
		return
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / count
	var place := PackedInt32Array()  # old vertex -> new, -1: not on the bone
	place.resize(count)
	var kept := PackedInt32Array()
	for v in count:
		place[v] = -1
		for j in range(v * per, (v + 1) * per):
			if bones[j] == bind and weights[j] > 0.5:
				place[v] = kept.size()
				kept.append(v)
				break
	if kept.is_empty():
		return
	var index := PackedInt32Array()
	var old: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for t in range(0, old.size(), 3):
		if place[old[t]] >= 0 and place[old[t + 1]] >= 0 and place[old[t + 2]] >= 0:
			index.append_array([place[old[t]], place[old[t + 1]], place[old[t + 2]]])
	var part: Array = []
	part.resize(Mesh.ARRAY_MAX)
	for kind in Mesh.ARRAY_MAX:
		if arrays[kind] == null or kind in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_INDEX]:
			continue
		var stride: int = arrays[kind].size() / count
		var data: Variant = arrays[kind].duplicate()
		data.resize(kept.size() * stride)
		for v in kept.size():
			for j in stride:
				data[v * stride + j] = arrays[kind][kept[v] * stride + j]
		part[kind] = data
	part[Mesh.ARRAY_INDEX] = index
	var custom := 0
	for i in 4:
		custom |= (mesh_of as ArrayMesh).surface_get_format(s) & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + i * Mesh.ARRAY_FORMAT_CUSTOM_BITS))
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part, [], {}, custom)
	out.surface_set_material(out.get_surface_count() - 1, mat)


## The hero's AnimationPlayer, or null; one without an idle, which stands in for every clip a model lacks, is of no
## use.
static func animation_player(hero: Node) -> AnimationPlayer:
	for player: AnimationPlayer in hero.find_children("*", "AnimationPlayer", true, false):
		if player.has_animation(AnimStates.IDLE):
			return player
	return null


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
## keep_textured: a surface with a texture stays as it is (the cel shading has none).
static func _toon_surfaces(m: Mesh, keep_textured: bool = false) -> void:
	if not m is ArrayMesh:
		return
	for i in m.get_surface_count():
		var mat := m.surface_get_material(i) as BaseMaterial3D
		if mat == null or (keep_textured and mat.albedo_texture):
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
	Perf.read_back("surface middle")
	var verts: PackedVector3Array = m.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	for v in verts.size():
		box = AABB(verts[v], Vector3.ZERO) if v == 0 else box.expand(verts[v])
	return box.get_center()
