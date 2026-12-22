class_name Accessories
extends Node
## The items a hero carries, shown on him: each one is a placeholder at its mount point (MountPoints), a band
## round a limb or a plate on the body or the weapon, in the colour of the item's rarity. A child of the
## skeleton; the placeholders ride its bones, so the ones on the polearm vanish from the hand with it.

## Client switch --show-mounts: every point is marked, whatever the hero carries. Body and weapon colours.
const SHOW_ALL := "show-mounts"
const BODY_COLOR := Color(0.2, 0.95, 1.0)
const WEAPON_COLOR := Color(1.0, 0.7, 0.2)
const ENERGY := 0.6

static var _band: TorusMesh
static var _plate: BoxMesh

## Item id -> Array[MountPoints.Point].
var placed: Dictionary = {}

var _points: MountPoints
var _skeleton: Skeleton3D
var _bones: Dictionary = {}  # bone name -> BoneAttachment3D
var _nodes: Dictionary = {}  # item id -> Array[MeshInstance3D]


static func attach(sk: Skeleton3D, model_path: String) -> Accessories:
	var out := Accessories.new()
	out._skeleton = sk
	out._points = MountPoints.of(model_path)
	sk.add_child(out)
	if Net.has_arg(SHOW_ALL):
		for p: MountPoints.Point in out._points.points.values():
			out._put(p, BODY_COLOR if p.part == MountPoints.BODY else WEAPON_COLOR)
	return out


## Whether an item is an accessory: not a hidden one, nor a character's own weapon (it is in the hands).
static func wearable(def: ItemDef) -> bool:
	return def != null and not def.hidden and (def.chest_allowed or not def.mounts.is_empty())


## Shows these items (item id -> copies). Copies of one item share its placeholder.
func show_items(items: Dictionary) -> void:
	if Net.has_arg(SHOW_ALL):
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
			var rarity: RarityDef = Content.rarities.get((Content.items[id] as ItemDef).rarity)
			var color := rarity.color if rarity else Color.WHITE
			_nodes[id] = now[id].map(func(p: MountPoints.Point) -> MeshInstance3D: return _put(p, color))
	placed = now


## Copies of what hangs on the weapon, for the weapon drawn away from the body: in the weapon bone's space.
func weapon_copies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for bone: BoneAttachment3D in _bones.values():
		for node in bone.get_children():
			if node.get_meta("part") == MountPoints.WEAPON and not node.is_queued_for_deletion():
				out.append(node.duplicate() as Node3D)
	return out


func _put(p: MountPoints.Point, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = p.id.replace(".", "_")
	node.set_meta("part", p.part)
	node.material_override = Palette.glow(color, ENERGY)
	node.transform = p.transform
	if p.kind == MountPoints.RING:
		node.mesh = _band_mesh()
		node.scale = Vector3(p.size.x, (p.size.x + p.size.z) * 0.5, p.size.z)
	else:
		node.mesh = _plate_mesh()
		node.scale = p.size
	_bone(p.bone).add_child(node)
	return node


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


## Standing on the surface, sunk into it a little: bodies are not flat.
static func _plate_mesh() -> BoxMesh:
	if _plate == null:
		_plate = BoxMesh.new()
	return _plate
