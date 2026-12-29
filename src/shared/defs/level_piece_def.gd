class_name LevelPieceDef
extends RefCounted
## A piece of the level: a footprint of w x d blocks (one block is BLOCK metres) with a height field
## and optional box props. Pure data, the same on server and clients; the format is described in
## docs/level-blocks.md.
##
## Heights are in Godot space (Y up), on a 1 m grid of (w*10+1) * (d*10+1) samples, row-major, sample
## (i, j) at x = -w*5 + i, z = -d*5 + j from the piece origin (the footprint centre). Every sample on the
## border of the footprint is exactly 0.0, so any two pieces meet without a seam.

## Block edge, metres.
const BLOCK := 10.0
## Samples per block edge.
const STEPS := 10
## Rotating a piece by 90 degree steps is turning it about Y: (x, z) goes to (z, -x), as Node3D.rotation.y.
const QUARTER := PI * 0.5
## A border sample within this of 0 is taken as 0 (JSON rounding); anything else is a mistake.
const BORDER_TOLERANCE := 0.0001
## Tag of ordinary filler pieces; the generator places nothing else at random.
const TAG_TERRAIN := "terrain"
## Tags of special pieces the generator places by its own rules.
const TAG_WATER := "water"
const TAG_STRUCTURE := "structure"
## A megastructure: colossal (tens to hundreds of metres), placed by its own rules (few, far apart).
const TAG_MEGA := "mega"
const TAG_ROCKS := "rocks"
## A scene: a composition of one block that fills the middle distance (standing stones, a fallen column). Never a
## filler: the generator puts them in the place of plain ground after everything else (`scene_count`).
const TAG_SCENE := "scene"
## A vista: a composition of two blocks by two, one big subject seen from far off (a dead grove, a broken gate, a
## ridge). Placed as scenes are, before them, the first four round the arrival (`vista_count`).
const TAG_VISTA := "vista"
## Loose small things that stop nobody (grass, gravel, worn flags): the model is laid over the ground it stands on
## vertex by vertex (LevelDrape), so that a cluster metres across is nowhere under an uneven floor. No boxes.
const TAG_DRAPE := "drape"
## The ancients' paving is laid round it, as round a structure, and it is nothing else of one: no stone on the chart
## or slab on the loading plan, no sound of ruins (a landing).
const TAG_PAVED := "paved"
## The bottom of a pond is at most this far below its surface.
const MAX_WADE := 1.5

var id := ""
## Footprint in blocks, [w along X, d along Z].
var size := Vector2i(1, 1)
## Relative chance among the pieces that fit.
var weight := 1.0
var tags := PackedStringArray()
## res:// path of the visual model, "" for none (the game then builds a mesh from the heights).
var glb := ""
var heights := PackedFloat32Array()
## Solid props standing on the terrain, each [cx, cy, cz, sx, sy, sz] (centre and size, relative to the origin), with
## `false` as a seventh for one overhead (a roof): it collides but is not the ground.
var boxes: Array = []
## A still water surface at this height (below 0, relative to the macro relief under the piece's centre)
## over the whole footprint; NAN for none. The bottom stays within MAX_WADE of it: the hero wades.
var water_level := NAN
## Only levels of these planets (PlanetDef) have it; empty: the first planet, and others that take common pieces.
var planets := PackedStringArray()
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	var s: Array = d.get("size", [1, 1])
	size = Vector2i(int(s[0]), int(s[1])) if s.size() == 2 else Vector2i.ZERO
	weight = float(d.get("weight", weight))
	tags = PackedStringArray(d.get("tags", [TAG_TERRAIN]))
	planets = PackedStringArray(d.get("planets", []))
	glb = str(d.get("glb", glb))
	heights = PackedFloat32Array(d.get("heights", []))
	boxes = d.get("boxes", [])
	var wl: Variant = d.get("water_level")
	water_level = float(wl) if typeof(wl) in [TYPE_FLOAT, TYPE_INT] else NAN
	mod_id = p_mod_id
	if problems().is_empty():
		_snap_border()


func area() -> int:
	return size.x * size.y


func has_tag(tag: String) -> bool:
	return tag in tags


## A megastructure: tagged `mega`, or (the tag forgotten) an id that starts with `mega_`.
func is_mega() -> bool:
	return has_tag(TAG_MEGA) or id.begins_with("mega_")


## A structure of any size, megastructures included.
func is_structure() -> bool:
	return has_tag(TAG_STRUCTURE) or is_mega()


func has_water() -> bool:
	return not is_nan(water_level)


## A structure (tower, ruins), or any piece with solid props or water: its macro relief offset is kept flat
## under it, so its props stand on the ground they were built for.
func needs_flat_offset() -> bool:
	return has_water() or not boxes.is_empty() or is_structure()


## Samples along X and along Z.
func columns() -> int:
	return size.x * STEPS + 1


func rows() -> int:
	return size.y * STEPS + 1


## Why the piece cannot be used, one line each; empty when it is fine.
func problems() -> Array[String]:
	var out: Array[String] = []
	if id == "":
		out.append("a piece without an id")
		return out
	if size.x < 1 or size.y < 1:
		out.append("size must be [w, d] with both at least 1")
		return out
	if weight < 0.0 or not is_finite(weight):
		out.append("weight must be 0 or more")
	var want := columns() * rows()
	if heights.size() != want:
		out.append("%d heights, a %dx%d piece needs %d" % [heights.size(), size.x, size.y, want])
		return out
	for h in heights:
		if not is_finite(h):
			out.append("heights must be finite numbers")
			break
	if out.is_empty() and border_error() > BORDER_TOLERANCE:
		out.append("the border of the footprint must be exactly 0.0 (found %.4f)" % border_error())
	if has_water():
		if water_level >= 0.0:
			out.append("water_level must be below 0")
		elif heights.size() == columns() * rows() and _lowest() < water_level - MAX_WADE:
			out.append("the bottom is more than %.1f m below the water" % MAX_WADE)
	for b: Variant in boxes:
		if typeof(b) != TYPE_ARRAY or (b as Array).size() < 6 or (b as Array).size() > 7:
			out.append("a box is [cx, cy, cz, sx, sy, sz] (and false for one overhead)")
			break
		var bb: Array = b
		if float(bb[3]) <= 0.0 or float(bb[4]) <= 0.0 or float(bb[5]) <= 0.0:
			out.append("a box has a size of 0 or less")
			break
	return out


func _lowest() -> float:
	var low := INF
	for h in heights:
		low = minf(low, h)
	return low


## The largest height on the footprint border.
func border_error() -> float:
	var w := columns()
	var d := rows()
	var worst := 0.0
	for j in d:
		for i in w:
			if i == 0 or j == 0 or i == w - 1 or j == d - 1:
				worst = maxf(worst, absf(heights[j * w + i]))
	return worst


## The piece turned `steps` quarter turns about Y (the way its model is rotated in the scene):
## {"size": Vector2i, "heights": PackedFloat32Array, "boxes": Array}.
func rotated(steps: int) -> Dictionary:
	var sz := size
	var h := heights
	var bx: Array = boxes
	for k in posmod(steps, 4):
		h = _turn_heights(h, sz)
		bx = bx.map(_turn_box)
		sz = Vector2i(sz.y, sz.x)
	return {"size": sz, "heights": h, "boxes": bx}


## Only the props of rotated().
func rotated_boxes(steps: int) -> Array:
	var bx: Array = boxes
	for k in posmod(steps, 4):
		bx = bx.map(_turn_box)
	return bx


## One quarter turn: the sample the turned grid has at (i', j') is the old one at (10w - j', i').
static func _turn_heights(src: PackedFloat32Array, sz: Vector2i) -> PackedFloat32Array:
	var old_w := sz.x * STEPS + 1
	var new_w := sz.y * STEPS + 1
	var new_d := old_w
	var out := PackedFloat32Array()
	out.resize(new_w * new_d)
	for j in new_d:
		for i in new_w:
			out[j * new_w + i] = src[i * old_w + (sz.x * STEPS - j)]
	return out


static func _turn_box(b: Array) -> Array:
	var out := [b[2], b[1], -float(b[0]), b[5], b[4], b[3]]
	if b.size() > 6:
		out.append(b[6])
	return out


## Forces the border to exactly 0.0 (the check allows a tolerance for JSON rounding).
func _snap_border() -> void:
	var w := columns()
	var d := rows()
	for j in d:
		for i in w:
			if i == 0 or j == 0 or i == w - 1 or j == d - 1:
				heights[j * w + i] = 0.0
