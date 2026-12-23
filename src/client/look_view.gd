class_name LookView
## Client: draws looks (LookDef) on bodies that are nodes: heroes and enemies with a view of their own. Enemies of the
## MultiMesh are drawn by EnemyView, with EnemyLooks.

const GLOW := preload("res://src/client/look_glow.gdshader")
const TINT := preload("res://src/client/look_tint.gdshader")


## Everything a body wears at once.
class Merged:
	var key := ""
	var tint := Color.WHITE
	var glow := Color(0.0, 0.0, 0.0, 0.0)  # alpha 0: none
	var scale := 1.0
	var hung: Array[LookDef] = []  # those with a model or a view


static var _merged: Dictionary = {}
static var _overlays: Dictionary = {}


## Another match may come with other looks.
static func forget() -> void:
	_merged.clear()
	_overlays.clear()


## The looks of these ids as one, null for none. Ids nobody registered on this computer are left out.
static func merged(ids: PackedStringArray) -> Merged:
	if ids.is_empty():
		return null
	var key := ",".join(ids)
	if not _merged.has(key):
		var out := Merged.new()
		out.key = key
		var light := Color(0.0, 0.0, 0.0, 0.0)
		for id in ids:
			var def: LookDef = Content.looks.get(id)
			if def == null:
				continue
			out.tint *= Color.WHITE.lerp(Color(def.tint, 1.0), def.tint.a)
			var strength := def.glow.a * def.glow_energy
			if strength > 0.0:
				light = Color(light.r + def.glow.r * strength, light.g + def.glow.g * strength,
					light.b + def.glow.b * strength, 1.0)
			out.scale *= def.scale
			if def.model != "" or def.view.is_valid():
				out.hung.append(def)
		out.glow = light
		_merged[key] = out
	return _merged[key]


## The material laid over the meshes of a body for the tint and the glow of a look, null when it has neither.
static func overlay(look: Merged) -> Material:
	if not _overlays.has(look.key):
		var out: ShaderMaterial = null
		if look.glow.a > 0.0:
			out = ShaderMaterial.new()
			out.shader = GLOW
			out.set_shader_parameter("glow_color", look.glow)
		if not look.tint.is_equal_approx(Color.WHITE):
			var tint := ShaderMaterial.new()
			tint.shader = TINT
			tint.set_shader_parameter("tint", Vector3(look.tint.r, look.tint.g, look.tint.b))
			tint.next_pass = out
			out = tint
		_overlays[look.key] = out
	return _overlays[look.key]


## Where a point of a LookDef is from the feet of a body `height` metres tall.
static func point_offset(point: Variant, height: float) -> Vector3:
	if point is Vector3:
		return point
	match str(point):
		"head": return Vector3(0.0, height, 0.0)
		"center": return Vector3(0.0, height * 0.5, 0.0)
		"", "feet": return Vector3.ZERO
	return Vector3(0.0, height, 0.0)


## The model or view of a look, ready to be hung; null when there is none to show.
static func hang(def: LookDef, world: Node, info: Dictionary) -> Node3D:
	var view := def.view if def.view.is_valid() else ModelView.view_of(def.model, {"height": 0.0, "scale": def.model_scale})
	return ViewNodes.make(view, world, info.merged({"kind": "look", "def_id": def.id}, true))


## Makes the meshes under `root` wear the look (null: nothing), and hangs its models: at a mount point of `points` on
## `skeleton`, or else at a place of a body `height` metres tall standing on the origin of `root`. Does nothing while
## the look stays the same, unless `again`: there are new meshes to dress, and the models stay as they hang.
static func dress(root: Node3D, look: Merged, world: Node, info: Dictionary, height: float,
		skeleton: Skeleton3D = null, points: MountPoints = null, again: bool = false) -> void:
	var had: Array = root.get_meta("look", ["", []])
	var key := look.key if look else ""
	var same: bool = had[0] == key
	if same and not again:
		return
	var hung: Array = had[1]
	if not same:
		for node: Node in hung:
			if is_instance_valid(node):
				node.get_parent().remove_child(node)
				node.queue_free()
		hung = []
	var material := overlay(look) if look else null
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		# Of a hero only the body and what is worn: not its trails and wards.
		if skeleton and mi.skin == null and not mi.has_meta("worn") and not mi.get_parent() is BoneAttachment3D:
			continue
		# What the look itself hangs keeps its own materials.
		if hung.any(func(node: Node) -> bool: return is_instance_valid(node) and node.is_ancestor_of(mi)):
			continue
		if material:
			if not mi.has_meta("unlooked"):
				mi.set_meta("unlooked", mi.material_overlay)
			mi.material_overlay = material
		elif mi.has_meta("unlooked"):
			mi.material_overlay = mi.get_meta("unlooked")
			mi.remove_meta("unlooked")
	if not same:
		for def: LookDef in (look.hung if look else []):
			var node := hang(def, world, info)
			if node == null:
				continue
			var at: Array = points.named(str(def.point)) if skeleton and points and def.point is String else []
			if not at.is_empty():
				var bone := BoneAttachment3D.new()
				skeleton.add_child(bone)
				bone.bone_name = at[0].bone
				node.transform = at[0].transform
				bone.add_child(node)
				hung.append(bone)
			else:
				node.position = point_offset(def.point, height)
				root.add_child(node)
				hung.append(node)
	root.set_meta("look", [key, hung])
	# A body freed while it wears an overlay has the renderer ask for materials that are gone: take it off first.
	if material and not root.has_meta("look_strips"):
		root.set_meta("look_strips", true)
		root.tree_exiting.connect(_strip.bind(root))


## Gives the meshes under `root` their own overlay back.
static func _strip(root: Node3D) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("unlooked"):
			mi.material_overlay = mi.get_meta("unlooked")
			mi.remove_meta("unlooked")
	# Should it come back, it is dressed anew.
	root.set_meta("look", ["", root.get_meta("look", ["", []])[1]])


## A hero's looks, as the Looks of its world have them. again: its model or what it wears is new.
static func dress_player(p: Player, again: bool = false) -> void:
	if p.visual == null or p.world.looks == null or p.world.is_bot or p._figure == null or p._figure.get_child_count() == 0:
		return
	var look := merged(p.world.looks.players.get(p.peer_id, [0, PackedStringArray()])[1])
	if look == null and not p.visual.has_meta("look"):
		return
	var model := p._figure.get_child(0) as Node3D
	if model == null:
		return
	if not model.has_meta("unlooked_scale"):
		model.set_meta("unlooked_scale", model.scale)
	model.scale = (model.get_meta("unlooked_scale") as Vector3) * (look.scale if look else 1.0)
	# A point above the feet rises with the body; a mount point rides its bone anyway.
	dress(p.visual, look, p.world, {"player": p.peer_id}, 1.8 * (look.scale if look else 1.0), p.skeleton(),
		MountPoints.of(Models.path_of(p.character)), again)
