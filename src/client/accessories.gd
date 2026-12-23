class_name Accessories
extends Node
## The items a hero carries that ask to be shown on him (ItemDef.mounts, ItemDef.particles): each one is a
## placeholder at its mount point (MountPoints), a band round a limb, a plate on the body or the weapon, or a piece
## of armour over the body, in the colour of the item's rarity, and sparks from the areas it names. A child of the
## skeleton; the placeholders ride its bones, so the ones on the polearm vanish from the hand with it.

## Client switches: --show-mounts marks every point, --show-armor puts every piece of armour on,
## --show-areas=blade_edge,leg.L lets sparks rise from these areas, whatever the hero carries.
const SHOW_POINTS := "show-mounts"
const SHOW_ARMOR := "show-armor"
const SHOW_AREAS := "show-areas"
const COLORS := {MountPoints.BODY: Color(0.2, 0.95, 1.0), MountPoints.WEAPON: Color(1.0, 0.7, 0.2),
	MountPoints.ARMOR: Color(0.62, 0.66, 0.75)}
const ENERGY := 0.6
## Of the band's mesh (_band_mesh).
const BAND_HEIGHT := 0.28

static var _band: TorusMesh
static var _plate: BoxMesh

## Item id -> Array[MountPoints.Point].
var placed: Dictionary = {}
## Item id (or shown area) -> AreaParticles.
var sparks: Dictionary = {}
## The World the hero is in, for the views of items (ItemDef.view); null in a menu.
var world: Node
## A mod has switched the placeholders off for this body ("player.dressed").
var off := false

var _points: MountPoints
var _skeleton: Skeleton3D
var _skin: Skin
var _bones: Dictionary = {}  # bone name -> BoneAttachment3D
var _nodes: Dictionary = {}  # item id -> Array[Node3D]


static func attach(sk: Skeleton3D, model_path: String) -> Accessories:
	var out := Accessories.new()
	out._skeleton = sk
	out._points = MountPoints.of(model_path)
	for child in sk.get_children():
		if child is MeshInstance3D and child.skin:
			out._skin = child.skin
	sk.add_child(out)
	for p: MountPoints.Point in out._points.points.values():
		if Net.has_arg(SHOW_ARMOR if p.kind == MountPoints.SHELL else SHOW_POINTS):
			out._put(p, COLORS[p.part])
	for area in Net.arg(SHOW_AREAS).split(",", false):
		out._spark(area, [area], COLORS[MountPoints.WEAPON])
	return out


## Whether a switch asks for something to be shown on heroes who carry nothing.
static func showing_all() -> bool:
	return Net.has_arg(SHOW_POINTS) or Net.has_arg(SHOW_ARMOR) or Net.has_arg(SHOW_AREAS)


## Whether an item shows on the hero: only one that names its places or areas does.
static func wearable(def: ItemDef) -> bool:
	return def != null and not def.hidden and not (def.mounts.is_empty() and def.particles.is_empty())


## Shows these items (item id -> copies). Copies of one item share its placeholder.
func show_items(items: Dictionary) -> void:
	if showing_all() or off:
		return
	var ids := items.keys().filter(func(id: String) -> bool:
		return int(items[id]) > 0 and wearable(Content.items.get(id)))
	var now := _points.assign(ids, placed)
	for id: String in placed:
		if not now.has(id):
			for node: Node in _nodes[id]:
				node.queue_free()
			_nodes.erase(id)
	for id: String in now:
		if not _nodes.has(id):
			var color := _color_of(id)
			_nodes[id] = now[id].map(func(p: MountPoints.Point) -> Node3D:
				var own := _own_node(id, p, color)
				return own if own else _put(p, color))
	placed = now
	for id: String in sparks.keys():
		if id not in ids:
			(sparks[id] as Node).queue_free()
			sparks.erase(id)
	for id: String in ids:
		var def: ItemDef = Content.items[id]
		if not sparks.has(id) and not def.particles.is_empty():
			_spark(id, def.particles, def.particle_color if def.particle_color.a > 0.0 else _color_of(id))


## The weapon is drawn away from the body from now on, by `node` in the weapon bone's space, until that is freed:
## what hangs on it goes along.
func follow_weapon(node: Node3D) -> void:
	for copy in weapon_copies():
		node.add_child(copy)
	for s: AreaParticles in sparks.values():
		s.weapon_away = node


## Copies of what hangs on the weapon, in the weapon bone's space.
func weapon_copies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for bone: BoneAttachment3D in _bones.values():
		for node in bone.get_children():
			if node.get_meta("part") == MountPoints.WEAPON and not node.is_queued_for_deletion():
				if not node.has_meta("view_of"):
					out.append(node.duplicate() as Node3D)
					continue
				# A node of a mod may hold what a copy would not: it is made anew.
				var of: Array = node.get_meta("view_of")
				var again := _view_node(of[0], of[1], of[2])
				if again:
					out.append(again)
	return out


func _color_of(item_id: String) -> Color:
	return Content.rarity_color((Content.items[item_id] as ItemDef).rarity)


func _spark(key: String, areas: Array, color: Color) -> void:
	var made := AreaParticles.attach(_skeleton, _points, areas, color)
	if made:
		sparks[key] = made


func _put(p: MountPoints.Point, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = p.id.replace(".", "_")
	node.set_meta("part", p.part)
	if p.kind == MountPoints.SHELL:
		# Armour is a big surface: shaded like the clothes, it would glare if it glowed.
		node.material_override = Palette.solid(color.darkened(0.35))
		node.mesh = _points.armor_mesh(p.id)
		node.skin = _skin
		_skeleton.add_child(node)
		node.skeleton = node.get_path_to(_skeleton)
		return node
	node.material_override = Palette.glow(color, ENERGY)
	node.transform = p.transform
	if p.kind == MountPoints.RING:
		node.mesh = _band_mesh()
		var height := p.size.y / BAND_HEIGHT if p.size.y > 0.0 else (p.size.x + p.size.z) * 0.5
		node.scale = Vector3(p.size.x, height, p.size.z)
	else:
		node.mesh = _plate_mesh()
		node.scale = p.size
	_bone(p.bone).add_child(node)
	return node


## The node of the item's view at a mount point, null when it has none. Pieces of armour over the body (SHELL) are
## the game's: a view has no bone to ride there.
func _own_node(item_id: String, p: MountPoints.Point, color: Color) -> Node3D:
	var def: ItemDef = Content.items.get(item_id)
	if def == null or not def.view.is_valid() or p.kind == MountPoints.SHELL:
		return null
	var holder := _view_node(item_id, p, color)
	if holder:
		_bone(p.bone).add_child(holder)
	return holder


func _view_node(item_id: String, p: MountPoints.Point, color: Color) -> Node3D:
	var holder := ViewNodes.make((Content.items[item_id] as ItemDef).view, world, {"kind": "worn",
		"def_id": item_id, "point": p.id, "size": p.size, "color": color})
	if holder == null:
		return null
	holder.name = p.id.replace(".", "_")
	holder.set_meta("part", p.part)
	holder.set_meta("worn", true)
	holder.set_meta("view_of", [item_id, p, color])
	holder.transform = p.transform
	for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		mi.set_meta("worn", true)
	return holder


func _bone(bone: String) -> BoneAttachment3D:
	if not _bones.has(bone):
		var at := BoneAttachment3D.new()
		_skeleton.add_child(at)
		at.bone_name = bone
		_bones[bone] = at
	return _bones[bone]


## Round a limb of half width 1.
static func _band_mesh() -> TorusMesh:
	if _band == null:
		_band = TorusMesh.new()
		_band.inner_radius = 0.96
		_band.outer_radius = 1.24
		_band.rings = 24
		_band.ring_segments = 8
	return _band


static func _plate_mesh() -> BoxMesh:
	if _plate == null:
		_plate = BoxMesh.new()
	return _plate
