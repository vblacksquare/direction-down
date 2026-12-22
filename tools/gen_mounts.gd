extends SceneTree
## Writes mods/core/models/player.mounts.json: the hero's mount points (src/shared/mount_points.gd), found on the
## model itself, so run it again after rebuilding player.glb (tools/blender/hero.py) or changing the tables below.
##
## Usage: godot --headless --path . --script res://tools/gen_mounts.gd

const MODEL := "res://mods/core/models/player.glb"
const SKIP_SURFACES := ["ghost_hand"]
const TORSO := ["hips", "spine", "chest", "neck", "shoulder.L", "shoulder.R"]
const HEAD := ["head", "neck"]
const WEAPON_BONE := "polearm"
## How far out a ray toward the surface starts, metres, and how far its neighbours are, for a smoother normal.
const REACH := 0.4
const SPREAD := 0.015
## Part of a plate's thickness that is under the surface.
const SUNK := 0.3

## Plates: id, bone, a point inside, the way out (model space: the hero faces -Z, his left is -X), size
## (width, thickness, height), bones whose skin counts. Points with a side are written for the left.
const PLATES := [
	["chest", "chest", Vector3(0, 1.33, 0), Vector3(0, 0, -1), Vector3(0.12, 0.03, 0.09), TORSO],
	["upper_back", "chest", Vector3(0, 1.36, 0), Vector3(0, 0, 1), Vector3(0.05, 0.035, 0.13), TORSO],
	["lower_back", "spine", Vector3(0, 1.1, 0), Vector3(0, 0, 1), Vector3(0.14, 0.035, 0.07), TORSO],
	["nape", "neck", Vector3(0, 1.475, 0.02), Vector3(0, 0, 1), Vector3(0.045, 0.025, 0.045), TORSO],
	["back_of_head", "head", Vector3(0, 1.66, 0.02), Vector3(0, 0, 1), Vector3(0.07, 0.03, 0.05), HEAD + ["hair"]],
	["crown", "head", Vector3(0, 1.65, 0.02), Vector3(0, 1, 0), Vector3(0.06, 0.03, 0.08), HEAD + ["hair"]],
	["belly", "spine", Vector3(0, 1.12, 0), Vector3(0, 0, -1), Vector3(0.09, 0.025, 0.06), TORSO],
	["shoulder_blade.L", "chest", Vector3(-0.11, 1.34, 0), Vector3(0, 0, 1), Vector3(0.07, 0.03, 0.09), TORSO],
	["shoulder.L", "upper_arm.L", Vector3(-0.25, 1.36, 0.05), Vector3(-0.75, 0.65, 0), Vector3(0.09, 0.03, 0.08), ["shoulder.L", "upper_arm.L"]],
	["temple.L", "head", Vector3(0, 1.62, 0.0), Vector3(-1, 0, 0), Vector3(0.035, 0.02, 0.025), HEAD + ["hair"]],
	["hip.L", "hips", Vector3(-0.09, 0.93, 0.01), Vector3(-1, 0, 0), Vector3(0.07, 0.03, 0.09), ["hips", "thigh.L"]],
	["elbow.L", "forearm.L", Vector3(-0.355, 1.13, 0.07), Vector3(0, 0, 1), Vector3(0.05, 0.025, 0.06), ["upper_arm.L", "forearm.L"]],
	["hand_back.L", "hand.L", Vector3(-0.434, 0.9, 0.04), Vector3(-1, 0, 0), Vector3(0.05, 0.015, 0.045), ["hand.L"]],
	["palm.L", "hand.L", Vector3(-0.434, 0.9, 0.04), Vector3(1, 0, 0), Vector3(0.03, 0.008, 0.03), ["hand.L"]],
	["knee.L", "shin.L", Vector3(-0.086, 0.48, 0.02), Vector3(0, 0, -1), Vector3(0.08, 0.03, 0.09), ["thigh.L", "shin.L"]],
	["shin.L", "shin.L", Vector3(-0.09, 0.32, 0.03), Vector3(0, 0, -1), Vector3(0.055, 0.025, 0.13), ["shin.L"]],
	["foot.L", "foot.L", Vector3(-0.1, 0.05, -0.03), Vector3(0, 1, -0.4), Vector3(0.05, 0.02, 0.05), ["foot.L", "toe.L"]],
	["heel.L", "foot.L", Vector3(-0.098, 0.07, 0.05), Vector3(0, 0, 1), Vector3(0.04, 0.025, 0.05), ["foot.L", "shin.L"]],
]
## Bands: id, bone, metres along the bone, bones whose skin counts.
const BANDS := [
	["neck", "neck", 0.045, ["neck", "head", "chest"]],
	["waist", "hips", 0.05, ["hips", "spine"]],
	["biceps.L", "upper_arm.L", 0.12, ["upper_arm.L"]],
	["forearm.L", "forearm.L", 0.08, ["forearm.L"]],
	["wrist.L", "forearm.L", 0.185, ["forearm.L", "hand.L"]],
	["thigh.L", "thigh.L", 0.2, ["thigh.L"]],
	["ankle.L", "shin.L", 0.3, ["shin.L", "foot.L"]],
	["finger_thumb.L", "thumb.02.L", 0.012, ["thumb.02.L"]],
	["finger_index.L", "index.01.L", 0.018, ["index.01.L"]],
	["finger_middle.L", "middle.01.L", 0.02, ["middle.01.L"]],
	["finger_ring.L", "ring.01.L", 0.019, ["ring.01.L"]],
	["finger_pinky.L", "pinky.01.L", 0.015, ["pinky.01.L"]],
]
## The weapon, in its bone's space: the shaft along Y toward the blade, the edge at -X, the back at +X.
const WEAPON_PLATES := [
	["blade_flat.L", Vector3(-0.02, 0.95, 0), Vector3(0, 0, -1), Vector3(0.035, 0.008, 0.12)],
	["blade_flat.R", Vector3(-0.02, 0.95, 0), Vector3(0, 0, 1), Vector3(0.035, 0.008, 0.12)],
	["blade_edge", Vector3(0.0, 1.15, 0), Vector3(-1, 0, 0), Vector3(0.012, 0.012, 0.16)],
	["blade_back", Vector3(0.0, 1.05, 0), Vector3(1, 0, 0), Vector3(0.016, 0.014, 0.14)],
	["blade_tip", Vector3(0.06, 1.48, 0), Vector3(-0.3, 1, 0), Vector3(0.03, 0.02, 0.014)],
	["guard", Vector3(-0.02, 0.656, 0), Vector3(1, 0, 0), Vector3(0.04, 0.025, 0.02)],
	["butt", Vector3(0.0, -0.85, 0), Vector3(0, -1, 0), Vector3(0.022, 0.03, 0.022)],
]
## id, metres along the shaft from the left hand.
const WEAPON_BANDS := [
	["blade_base", 0.725],
	["socket", 0.6],
	["shaft_upper", 0.3],
	["shaft_lower", -0.6],
]
## Which points an item without a place of its own takes first: the ones best seen. The rest follow as written.
const FIRST := ["upper_back", "lower_back", "shoulder.L", "shoulder.R", "biceps.L", "biceps.R", "hip.R", "hip.L",
	"wrist.L", "wrist.R", "shin.L", "shin.R", "waist", "neck", "back_of_head"]

var _sk: Skeleton3D
var _tris: Array = []  # [a, b, c, bones the corners follow most]
var _failed := false


func _init() -> void:
	var hero := (load(MODEL) as PackedScene).instantiate()
	_sk = hero.find_children("*", "Skeleton3D", true, false)[0]
	for mi: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
		_collect(mi)
	var points := {}
	for row: Array in PLATES:
		for side in _sides(row[0]):
			var m := Vector3(-1, 1, 1) if side == "R" else Vector3.ONE
			var up := Vector3.UP if absf((row[3] as Vector3).normalized().y) < 0.8 else Vector3.FORWARD
			_plate(points, _on(row[0], side), "body", _on(row[1], side), row[2] * m, row[3] * m, up, row[4],
				row[5].map(_on.bind(side)))
	for row: Array in BANDS:
		for side in _sides(row[0]):
			_ring(points, _on(row[0], side), "body", _on(row[1], side), row[2], row[3].map(_on.bind(side)))
	var pole := _rest(WEAPON_BONE)
	for row: Array in WEAPON_PLATES:
		var dir: Vector3 = row[2]
		var up := Vector3.UP if absf(dir.normalized().y) < 0.8 else Vector3.RIGHT
		_plate(points, row[0], "weapon", WEAPON_BONE, pole * row[1], pole.basis * dir, pole.basis * up, row[3], [WEAPON_BONE])
	for row: Array in WEAPON_BANDS:
		_ring(points, row[0], "weapon", WEAPON_BONE, row[1], [WEAPON_BONE])
	var list: Array = []
	for id: String in FIRST + points.keys():
		if points.has(id):
			list.append(JSON.stringify(points[id], "", false))
			points.erase(id)
	hero.free()
	if _failed:
		quit(1)
		return
	var path := MODEL.get_basename() + ".mounts.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\"version\": 1, \"points\": [\n\t%s\n]}\n" % ",\n\t".join(list))
	file.close()
	print("[mounts] %d points -> %s" % [list.size(), path])
	quit()


func _sides(id: String) -> Array:
	return ["L", "R"] if id.ends_with(".L") else [""]


func _on(name: String, side: String) -> String:
	return name.trim_suffix(".L") + ".R" if side == "R" and name.ends_with(".L") else name


func _rest(bone: String) -> Transform3D:
	return _sk.get_bone_global_rest(_sk.find_bone(bone))


## The mesh is modelled in the skeleton's rest pose, so its vertices are where the rest pose has them.
func _collect(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(s).resource_name in SKIP_SURFACES:
			continue
		var arrays := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / verts.size()
		var main: Array[String] = []
		for v in verts.size():
			var best := 0
			for k in per:
				if weights[v * per + k] > weights[v * per + best]:
					best = k
			var bind := bones[v * per + best]
			var bone := String(mi.skin.get_bind_name(bind))
			main.append(bone if bone != "" else _sk.get_bone_name(mi.skin.get_bind_bone(bind)))
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, index.size(), 3):
			var a := index[i]
			var b := index[i + 1]
			var c := index[i + 2]
			_tris.append([verts[a], verts[b], verts[c], main[a]])


func _of(bones: Array) -> Array:
	return _tris.filter(func(t: Array) -> bool:
		return t[3] in bones or "hair" in bones and (t[3] as String).begins_with("hair"))


## The outermost surface met on the way out: [position, normal], or [].
func _hit(tris: Array, inside: Vector3, out: Vector3) -> Array:
	var from := inside + out * REACH
	var best := REACH
	var found: Array = []
	for t: Array in tris:
		var at: Variant = Geometry3D.ray_intersects_triangle(from, -out, t[0], t[1], t[2])
		if at != null and from.distance_to(at) < best:
			best = from.distance_to(at)
			var n := ((t[1] - t[0]) as Vector3).cross(t[2] - t[0]).normalized()
			found = [at, n if n.dot(out) > 0.0 else -n]
	return found


func _plate(points: Dictionary, id: String, part: String, bone: String, inside: Vector3, out: Vector3, up: Vector3,
		size: Vector3, bones: Array) -> void:
	out = out.normalized()
	var tris := _of(bones)
	var hit := _hit(tris, inside, out)
	if hit.is_empty():
		_fail(id)
		return
	var side := up.cross(out).normalized()
	var over := out.cross(side)
	var normal := out  # leans to the way out: single triangles are noisy
	for d: Vector3 in [Vector3.ZERO, side, -side, over, -over]:
		var near := _hit(tris, inside + d * SPREAD, out)
		if not near.is_empty():
			normal += near[1]
	normal = normal.normalized()
	var x := normal.cross(up).normalized()
	var frame := Transform3D(Basis(x, normal, x.cross(normal)), hit[0] + normal * size.y * (0.5 - SUNK))
	_add(points, id, part, "surface", bone, _rest(bone).affine_inverse() * frame, size)


## A band fits the slice of the limb: its middle and its half sizes across.
func _ring(points: Dictionary, id: String, part: String, bone: String, along: float, bones: Array) -> void:
	var to_bone := _rest(bone).affine_inverse()
	var box := Rect2()
	var any := false
	for t: Array in _of(bones):
		for k in 3:
			var a: Vector3 = to_bone * t[k]
			var b: Vector3 = to_bone * t[(k + 1) % 3]
			if (a.y - along) * (b.y - along) > 0.0 or a.y == b.y:
				continue
			var p := a.lerp(b, (along - a.y) / (b.y - a.y))
			var flat := Vector2(p.x, p.z)
			box = box.expand(flat) if any else Rect2(flat, Vector2.ZERO)
			any = true
	if not any:
		_fail(id)
		return
	var mid := box.get_center()
	_add(points, id, part, "ring", bone, Transform3D(Basis(), Vector3(mid.x, along, mid.y)),
		Vector3(box.size.x * 0.5, 0.0, box.size.y * 0.5))


func _add(points: Dictionary, id: String, part: String, kind: String, bone: String, t: Transform3D, size: Vector3) -> void:
	var q := t.basis.get_rotation_quaternion()
	points[id] = {"id": id, "part": part, "kind": kind, "bone": bone,
		"position": _short([t.origin.x, t.origin.y, t.origin.z]), "rotation": _short([q.x, q.y, q.z, q.w]),
		"size": _short([size.x, size.y, size.z])}


func _short(a: Array) -> Array:
	return a.map(func(x: float) -> float: return snappedf(x, 0.0001))


func _fail(id: String) -> void:
	printerr("[mounts] no surface for %s" % id)
	_failed = true
