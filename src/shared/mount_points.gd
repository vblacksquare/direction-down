class_name MountPoints
extends RefCounted
## The places on a model where accessories go (the wrist, the nape, the blade's flat...), read from
## <model>.mounts.json next to the .glb. For the hero tools/gen_mounts.gd writes that file. Nothing here knows
## about heroes: any model with a skeleton can have one.

const BODY := "body"
const WEAPON := "weapon"
## An accessory lies on the surface: the point's Y looks out of it, its Z up the body (or toward the blade).
const SURFACE := "surface"
## An accessory goes round a limb: the point's Y runs along the limb.
const RING := "ring"


class Point:
	## "nape", "wrist.L": a pair of points shares the name before the side.
	var id := ""
	## BODY or WEAPON.
	var part := BODY
	## SURFACE or RING.
	var kind := SURFACE
	var bone := ""
	## In the bone's space.
	var transform := Transform3D()
	## Metres. SURFACE: the room there is, width, thickness, height. RING: half the limb's width, 0, half its depth.
	var size := Vector3.ONE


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


## Gives every item its points: item id -> Array[Point]. An item takes the first of its ItemDef.mounts that is
## free, else the first free point of all; one that finds none is left out. Items that keep what they hold in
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
			var places := named(name)
			if free.call(places):
				take.call(item_id, places)
				break
	for item_id: String in item_ids:
		if out.has(item_id):
			continue
		for id: String in points:
			if not taken.has(id):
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
		p.bone = d.bone
		var q: Array = d.rotation
		p.transform = Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized()), _vector(d.position))
		p.size = _vector(d.size)
		points[p.id] = p


static func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
