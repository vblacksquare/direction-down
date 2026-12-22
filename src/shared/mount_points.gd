class_name MountPoints
extends RefCounted
## The places on a model where accessories go (the wrist, the nape, the blade's flat...), read from
## <model>.mounts.json next to the .glb, the slots armour takes and the areas particles rise from. For the hero tools/gen_mounts.gd writes that file. Nothing here knows
## about heroes: any model with a skeleton can have one.

const BODY := "body"
const WEAPON := "weapon"
const ARMOR := "armor"
## An accessory lies on the surface: the point's Y looks out of it, its Z up the body (or toward the blade).
const SURFACE := "surface"
## An accessory goes round a limb: the point's Y runs along the limb.
const RING := "ring"
## A piece of armour: a mesh over the body, bending with it (armor_mesh).
const SHELL := "shell"


class Point:
	## "nape", "wrist.L": a pair of points shares the name before the side.
	var id := ""
	## BODY, WEAPON or ARMOR.
	var part := BODY
	## SURFACE, RING or SHELL (which has no bone, transform or size).
	var kind := SURFACE
	var bone := ""
	## In the bone's space.
	var transform := Transform3D()
	## Metres. SURFACE: the room there is, width, thickness, height. RING: half the limb's width,
	## the band's height (0: as it looks best), half the limb's depth.
	var size := Vector3.ONE


## A part of the surface: samples of it, evenly spread.
class Zone:
	var area := 0.0  # m^2, how many particles it gets
	var weapon := false
	var bones: PackedStringArray = []  # of each sample
	var places: PackedVector3Array = []  # in the bone's space
	var normals: PackedVector3Array = []


## Area name -> Zone, or the names of the areas it is made of.
var areas: Dictionary = {}
var _armor_path := ""
var _armor: MeshLibrary
## Point id -> Point, in the file's order, which is also the order accessories without a place of their own fill.
var points: Dictionary = {}

static var _cache: Dictionary = {}


## The points of the model at model_path (a .glb); none when it has no file.
static func of(model_path: String) -> MountPoints:
	if not _cache.has(model_path):
		var path := model_path.get_basename() + ".mounts.json"
		var found := MountPoints.new()
		if FileAccess.file_exists(path):
			found._read(path)
		_cache[model_path] = found
	return _cache[model_path]


## The points a name means: the point itself, or both sides of a pair ("knee" is "knee.L" and "knee.R").
func named(name: String) -> Array[Point]:
	var out: Array[Point] = []
	for id: String in [name, name + ".L", name + ".R"]:
		if points.has(id):
			out.append(points[id])
	return out


## What an item's place may be, best first: the points of that name, or of a row ("thigh_ring" is thigh_ring_01,
## thigh_ring_02..., on both legs; "thigh_ring.L" on the left).
func choices(name: String) -> Array:
	var one := named(name)
	if not one.is_empty():
		return [one]
	var side := name.right(2) if name.ends_with(".L") or name.ends_with(".R") else ""
	var out: Array = []
	while true:
		var next := named("%s_%02d%s" % [name.trim_suffix(side), out.size() + 1, side])
		if next.is_empty():
			return out
		out.append(next)
	return out


## The parts an area means ("leg.L", "blade_edge"; "leg" is both). None: there is no such area.
func zones(name: String) -> Array[Zone]:
	var out: Array[Zone] = []
	for id: String in [name, name + ".L", name + ".R"]:
		if areas.get(id) is Zone:
			out.append(areas[id])
		elif areas.has(id):
			for part: String in areas[id]:
				out.append_array(zones(part))
	return out


## The placeholder of an armour slot, bound to the bones as the model's own mesh is. Null without one.
func armor_mesh(id: String) -> Mesh:
	if _armor == null and ResourceLoader.exists(_armor_path):
		_armor = load(_armor_path)
	return _armor.get_item_mesh(_armor.find_item_by_name(id)) if _armor and _armor.find_item_by_name(id) >= 0 else null


## Gives every item its points: item id -> Array[Point]. An item takes the first of its ItemDef.mounts that is
## free, else the first free point of all but the armour slots; one that finds none is left out. Items that keep what they hold in
## `before` (an earlier result) stay where they are, so a new item never moves the others.
func assign(item_ids: Array, before: Dictionary = {}) -> Dictionary:
	var out := {}
	var taken := {}
	var take := func(item_id: String, places: Array[Point]) -> void:
		out[item_id] = places
		for p in places:
			taken[p.id] = true
	var free := func(places: Array[Point]) -> bool:
		return not places.is_empty() and places.all(func(p: Point) -> bool: return not taken.has(p.id))
	for item_id: String in item_ids:
		if before.has(item_id):
			take.call(item_id, before[item_id])
	# Items with places of their own choose before the ones that go anywhere.
	for item_id: String in item_ids:
		var def: ItemDef = Content.items.get(item_id)
		if out.has(item_id) or def == null:
			continue
		for name: String in def.mounts:
			for places: Array[Point] in choices(name):
				if free.call(places):
					take.call(item_id, places)
					break
			if out.has(item_id):
				break
	for item_id: String in item_ids:
		if out.has(item_id):
			continue
		for id: String in points:
			if not taken.has(id) and (points[id] as Point).kind != SHELL:
				var one: Array[Point] = [points[id]]
				take.call(item_id, one)
				break
	return out


func _read(path: String) -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY or int(data.get("version", 0)) != 1:
		push_warning("[mounts] bad file %s" % path)
		return
	for d: Dictionary in data.points:
		var p := Point.new()
		p.id = d.id
		p.part = d.part
		p.kind = d.kind
		points[p.id] = p
		if p.kind == SHELL:
			continue
		p.bone = d.bone
		var q: Array = d.rotation
		p.transform = Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized()), _vector(d.position))
		p.size = _vector(d.size)
	_armor_path = path.trim_suffix(".mounts.json") + ".armor.res"
	for d: Dictionary in data.get("areas", []):
		if d.has("of"):
			areas[d.id] = d.of
			continue
		var z := Zone.new()
		z.area = d.area
		z.weapon = d.part == WEAPON
		for bone: String in d.points:
			var n: Array = d.points[bone]
			for i in range(0, n.size(), 6):
				z.bones.append(bone)
				z.places.append(Vector3(n[i], n[i + 1], n[i + 2]) / 10000.0)
				z.normals.append(Vector3(n[i + 3], n[i + 4], n[i + 5]) / 100.0)
		areas[d.id] = z


static func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
