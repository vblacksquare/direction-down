extends RefCounted
## Client: the painted models of the cards' things, one library for what heroes wear (worn.gd) and for what cards put into
## the world (card_looks.gd, seekers.gd). tools/blender/worn makes them: a mesh called as the item, and one for each part of
## it that moves.

const MODELS := "res://mods/core/models/worn.glb"
## The colours of all of them, the alpha is the glow; and cloth and flames, cut out by their alpha.
const PAINT := "res://mods/core/models/worn.png"
const CUT := "res://mods/core/models/worn_cut.png"
const FILES := [MODELS, PAINT, CUT]

const PAINTED: Shader = preload("worn.gdshader")
const FLAMES: Shader = preload("worn_cut.gdshader")
const CLOTH: Shader = preload("worn_cloth.gdshader")

static var _looks: Dictionary = {}
static var _dressed: Dictionary = {}


## A mesh of the library, painted, and where its origin is in the item: {"mesh", "origin"}. Empty when there is none.
static func part(name: String) -> Dictionary:
	var made: Dictionary = Models.parts(MODELS).get(name, {})
	if not made.is_empty() and not _dressed.has(name):
		_dressed[name] = true
		var mesh: Mesh = made.mesh
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, _look_of(mesh.surface_get_material(i).resource_name, mesh))
	return made


## The part as a node, null when there is none.
static func node(name: String, parent: Node3D) -> MeshInstance3D:
	var made := part(name)
	if made.is_empty():
		return null
	var it := MeshInstance3D.new()
	it.mesh = made.mesh
	it.position = made.origin
	parent.add_child(it)
	return it


## VfxDef of its own, drawn only as a match loads (EffectWarmup): one of every material, so that the first card worn or put
## up does not wait for the renderer.
static func warm(parent: Node3D, args: Dictionary) -> Node:
	var root := Node3D.new()
	root.position = args.position
	parent.add_child(root)
	for name: String in ["field_sentry", "oath_banner_flap", "arc_coil_flame"]:
		var it := node(name, root)
		if it:
			it.position = Vector3.ZERO
	return root


## The materials go by the names the library gives them: "worn", "cloth", "cut_150" (a flame half as bright again as drawn).
static func _look_of(kind: String, mesh: Mesh) -> Material:
	# How far down a cloth hangs differs from one to the next.
	var key := kind if kind != "cloth" else "cloth_%d" % roundi(mesh.get_aabb().position.y * -100.0)
	if not _looks.has(key):
		var look := ShaderMaterial.new()
		look.shader = PAINTED if kind == "worn" else CLOTH if kind == "cloth" else FLAMES
		look.set_shader_parameter("paint", ModFiles.texture(PAINT if kind == "worn" else CUT))
		if kind == "cloth":
			look.set_shader_parameter("reach", maxf(-mesh.get_aabb().position.y, 0.05))
		elif kind != "worn":
			look.set_shader_parameter("glow", kind.get_slice("_", 1).to_int() / 100.0)
		_looks[key] = look
	return _looks[key]
