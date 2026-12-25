extends RefCounted
## The plan of the Barren Fields (PlanetDef.generator of planet_barren_fields.gd): the Commission's first settlement on
## burnt land. In the middle its yard, where the ship comes down under the mast; from the yard four dirt tracks run out,
## turning like a wheel, and between them lie the fields, divided by fences and ditches: ploughed and fallow ones, a few
## farmsteads, the sown ones where what came up was not sown, one with a ring of the ancients' stones ploughed round,
## one with the only tree. The land swells gently and every ploughed field has its long low furrows.
##
## Pieces are chosen by tag (never by id), so a piece of a mod with one of these tags and this planet in its `planets`
## takes its turn: bf_house (1x1), bf_longhouse, bf_barn, bf_silo (2x2), bf_shed, bf_well, bf_windpump, bf_yard,
## bf_table, bf_tools, bf_plough, bf_stones, bf_stake, bf_fence, bf_fence_sheet, bf_fence_broken, bf_gate (1x1, on the
## -z edge of their block), bf_tree (2x2), bf_mast and bf_ruin (3x3).
##
## Pure: the server and every client run it with the same result (one seeded RandomNumberGenerator, fixed order,
## only + - * / and sqrt in the ground). What the planet's device needs of it is left in Layout.notes["bf_sown"].

const BLOCK := LevelPieceDef.BLOCK
const MAP_BLOCKS := 41
const RING_BLOCKS := 10
const SALT := 0x42415252
## The yard in the middle, cells.
const YARD := Rect2i(26, 26, 9, 9)
## The land between the tracks, turning round the yard, cells: every side of these that lies on the yard or on
## another of them is a track.
const STRIPS: Array[Rect2i] = [Rect2i(10, 10, 25, 16), Rect2i(35, 10, 16, 25), Rect2i(26, 35, 25, 16), Rect2i(10, 26, 16, 25)]
const RING: Array[Rect2i] = [Rect2i(0, 0, 61, 10), Rect2i(0, 51, 61, 10), Rect2i(0, 10, 10, 41), Rect2i(51, 10, 10, 41)]
## The tracks, metres: [along z, where, from, to].
const TRACKS: Array = [[false, -45.0, -305.0, 45.0], [true, 45.0, -305.0, 45.0], [false, 45.0, -45.0, 305.0], [true, -45.0, -45.0, 305.0]]
const TRACK_HALF := 3.5
## A field is at least this many blocks on a side, and one larger than FIELD_MAX is always divided.
const FIELD_MIN := 6
const FIELD_MAX := 10
const SOWN := 4
const FARMS := 5
## The swell of the land, metres either way.
const SWELL := 2.6
const FURROW_PERIOD := 6.0
const FURROW_DEPTH := 0.45
## A sown field's ridges are closer, and the rows of stalks stand on them.
const ROW := 3.0
const ROW_DEPTH := 0.24
const DITCH_DEPTH := 0.7
## The ways the furrows of a field may run.
const WAYS: Array[Vector2] = [Vector2(1, 0), Vector2(0, 1), Vector2(0.9659258, 0.258819), Vector2(0.258819, 0.9659258),
	Vector2(-0.258819, 0.9659258), Vector2(0.8660254, 0.5)]
## The farmsteads, on six blocks by six: [tag, x, z, width, depth, quarter turns (a front faces +z, +x, -z, -x)].
const STEADS: Array = [
	[["bf_longhouse", 0, 0, 2, 2, 0], ["bf_house", 4, 0, 1, 1, 0], ["bf_silo", 4, 3, 2, 2, 0], ["bf_shed", 0, 3, 1, 1, 1],
		["bf_yard", 2, 3, 1, 1, 1], ["bf_well", 0, 5, 1, 1, 0], ["bf_table", 2, 2, 1, 1, 0], ["bf_tools", 3, 5, 1, 1, 2],
		["bf_gate", 3, 0, 1, 1, 0]],
	[["bf_barn", 0, 0, 2, 2, 0], ["bf_house", 5, 1, 1, 1, 3], ["bf_house", 5, 3, 1, 1, 3], ["bf_windpump", 0, 4, 1, 1, 0],
		["bf_yard", 2, 3, 1, 1, 0], ["bf_yard", 1, 2, 1, 1, 3], ["bf_table", 3, 2, 1, 1, 1], ["bf_shed", 3, 5, 1, 1, 2],
		["bf_tools", 5, 5, 1, 1, 0], ["bf_gate", 3, 0, 1, 1, 0]],
	[["bf_longhouse", 0, 0, 2, 2, 0], ["bf_longhouse", 4, 2, 2, 2, 3], ["bf_house", 0, 4, 1, 1, 1], ["bf_well", 2, 3, 1, 1, 0],
		["bf_shed", 3, 0, 1, 1, 0], ["bf_yard", 2, 5, 1, 1, 2], ["bf_table", 1, 2, 1, 1, 0], ["bf_gate", 4, 0, 1, 1, 0]],
	[["bf_barn", 3, 0, 2, 2, 0], ["bf_house", 0, 0, 1, 1, 0], ["bf_house", 0, 2, 1, 1, 1], ["bf_house", 0, 4, 1, 1, 1],
		["bf_well", 2, 2, 1, 1, 0], ["bf_windpump", 5, 3, 1, 1, 0], ["bf_yard", 3, 4, 1, 1, 1], ["bf_tools", 2, 5, 1, 1, 0],
		["bf_gate", 1, 0, 1, 1, 0]],
]
## What stands in the yard round the landing: [tag, x, z, width, depth, quarter turns] in the yard's blocks.
const HOME: Array = [
	["bf_mast", 3, 0, 3, 3, 0], ["bf_house", 0, 1, 1, 1, 1], ["bf_house", 0, 4, 1, 1, 1], ["bf_shed", 0, 6, 1, 1, 1],
	["bf_house", 1, 8, 1, 1, 2], ["bf_house", 7, 8, 1, 1, 2], ["bf_house", 8, 5, 1, 1, 3], ["bf_well", 7, 1, 1, 1, 0],
	["bf_table", 6, 4, 1, 1, 1], ["bf_yard", 1, 7, 1, 1, 0], ["bf_yard", 6, 7, 1, 1, 2], ["bf_tools", 2, 2, 1, 1, 1],
	["bf_tools", 6, 2, 1, 1, 3], ["bf_stake", 3, 8, 1, 1, 0], ["bf_stake", 8, 3, 1, 1, 1],
]


class _Plan:
	extends RefCounted
	var rng := RandomNumberGenerator.new()
	var seed := 0
	var layout: LevelGenerator.Layout
	## Tag -> pieces with it, sorted by id.
	var by_tag: Dictionary = {}
	var pieces_by_id: Dictionary = {}
	## Cells (Vector2i) something stands on.
	var taken: Dictionary = {}
	## {"rect": Rect2i, "role", "way": Vector2}
	var fields: Array[Dictionary] = []
	## The lines between fields: {"z": along z or x, "at", "from", "to" (metres), "kind": "fence", "ditch" or ""}.
	var lines: Array[Dictionary] = []
	## Level ground: {"rect": Rect2 (metres), "y", "blend"}.
	var pads: Array[Dictionary] = []
	var sown: Array[Dictionary] = []
	var _swell := PackedFloat32Array()
	var _tones := PackedFloat32Array()

	## The lower edge of the block `c`, metres.
	func edge(c: int) -> float:
		return (c - layout.total * 0.5) * BLOCK

	## The middle of the block `c`.
	func at(c: int) -> float:
		return edge(c) + BLOCK * 0.5

	func rect_of(r: Rect2i) -> Rect2:
		return Rect2(edge(r.position.x), edge(r.position.y), r.size.x * BLOCK, r.size.y * BLOCK)

	func pick(tag: String, size: Vector2i = Vector2i.ONE) -> LevelPieceDef:
		var found: Array = by_tag.get(tag, []).filter(func(p: LevelPieceDef) -> bool: return p.size == size)
		if found.is_empty():
			return null
		var sum := 0.0
		for p: LevelPieceDef in found:
			sum += p.weight
		var roll := rng.randf() * sum
		for p: LevelPieceDef in found:
			roll -= p.weight
			if roll <= 0.0:
				return p
		return found.back()

	## Puts `piece` with its corner in `cell`, if nothing stands there yet.
	func reserve(piece: LevelPieceDef, cell: Vector2i, rot: int) -> bool:
		if piece == null:
			return false
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		for z in range(cell.y, cell.y + size.y):
			for x in range(cell.x, cell.x + size.x):
				if taken.has(Vector2i(x, z)) or x < 0 or z < 0 or x >= layout.total or z >= layout.total:
					return false
		for z in range(cell.y, cell.y + size.y):
			for x in range(cell.x, cell.x + size.x):
				taken[Vector2i(x, z)] = true
		var mid := layout.total * 0.5
		var pl := {"id": piece.id, "cell": cell, "rot": rot, "size": size,
			"center": Vector3((cell.x + size.x * 0.5 - mid) * BLOCK, 0.0, (cell.y + size.y * 0.5 - mid) * BLOCK),
			"kind": "piece", "lift": 0.0, "props": true}
		if piece.boxes.is_empty():  # lies on the ground: the loading screen's plan does not show it
			pl["overlay"] = true
		layout.placements.append(pl)
		return true

	func shuffle(list: Array) -> void:
		for k in range(list.size() - 1, 0, -1):
			var o := rng.randi() % (k + 1)
			var held: Variant = list[k]
			list[k] = list[o]
			list[o] = held

	# --- The plan ------------------------------------------------------------------------------------------------

	func run() -> void:
		for strip in STRIPS:
			_divide(strip)
		_spawn()
		_choose_roles()
		_home()
		for f in fields:
			match f.role:
				"farm": _farm(f)
				"sown": _sown(f)
				"ruin": _ruin(f)
				"tree": _tree(f)
		_fences()
		for f in fields:
			if f.role == "ploughed" or f.role == "fallow" or f.role == "target":
				_field_things(f)
		_ground()

	## Divides a strip of land into fields, and the lines between them into fences, ditches and open ways.
	func _divide(r: Rect2i) -> void:
		var can_x := r.size.x >= FIELD_MIN * 2
		var can_z := r.size.y >= FIELD_MIN * 2
		var big := r.size.x > FIELD_MAX or r.size.y > FIELD_MAX
		if not (can_x or can_z) or (not big and (r.get_area() <= 80 or rng.randf() < 0.5)):
			fields.append({"rect": r, "role": "", "way": WAYS[rng.randi() % WAYS.size()]})
			return
		var along_x := can_x and (r.size.x >= r.size.y or not can_z)
		var side := r.size.x if along_x else r.size.y
		var cut := rng.randi_range(FIELD_MIN, side - FIELD_MIN)
		var a := r
		var b := r
		if along_x:
			a.size.x = cut
			b.position.x += cut
			b.size.x -= cut
		else:
			a.size.y = cut
			b.position.y += cut
			b.size.y -= cut
		var roll := rng.randf()
		var kind := "fence" if roll < 0.55 else ("ditch" if roll < 0.85 else "")
		var whole := rect_of(r)
		if along_x:
			lines.append({"z": true, "at": edge(b.position.x), "from": whole.position.y, "to": whole.end.y, "kind": kind})
		else:
			lines.append({"z": false, "at": edge(b.position.y), "from": whole.position.x, "to": whole.end.x, "kind": kind})
		_divide(a)
		_divide(b)

	func _spawn() -> void:
		var mid := layout.total / 2
		for z in range(mid - 1, mid + 2):
			for x in range(mid - 1, mid + 2):
				var cell := Vector2i(x, z)
				taken[cell] = true
				layout.placements.append({"id": "flat", "cell": cell, "rot": 0, "size": Vector2i.ONE,
					"center": Vector3(at(x), 0.0, at(z)), "kind": "spawn", "lift": 0.0, "props": true})
		pads.append({"rect": rect_of(YARD), "y": 0.0, "blend": 30.0})

	func _middle(f: Dictionary) -> Vector2:
		return rect_of(f.rect).get_center()

	## The first of `order` that is free, at least `from` metres from the landing and `apart` from the given ones.
	func _take(order: Array, role: String, from: float, apart: float, others: Array[Vector2]) -> Dictionary:
		for f: Dictionary in order:
			if f.role != "":
				continue
			var m := _middle(f)
			if m.length() < from or others.any(func(o: Vector2) -> bool: return o.distance_to(m) < apart):
				continue
			f.role = role
			others.append(m)
			return f
		return {}

	func _choose_roles() -> void:
		var order := fields.duplicate()
		shuffle(order)
		_choose_target(order)
		var sown_at: Array[Vector2] = []
		for k in SOWN:
			if _take(order, "sown", 75.0, 110.0, sown_at).is_empty():
				_take(order, "sown", 60.0, 70.0, sown_at)
		var taken_at: Array[Vector2] = []
		_take(order, "ruin", 70.0, 0.0, taken_at)
		var farm_at: Array[Vector2] = []
		for k in FARMS:
			if _take(order, "farm", 65.0, 100.0, farm_at).is_empty():
				_take(order, "farm", 60.0, 60.0, farm_at)
		var none: Array[Vector2] = []
		_take(order, "tree", 60.0, 0.0, none)
		for f: Dictionary in order:
			if f.role == "":
				f.role = "ploughed" if rng.randf() < 0.7 else "fallow"

	## The boss's site: three blocks by three in the middle of a field far from the landing.
	func _choose_target(order: Array) -> void:
		var side := LevelGenerator.TARGET_BLOCKS
		var best: Dictionary = {}
		var corner := Vector2i.ZERO
		for f: Dictionary in order:
			var r: Rect2i = f.rect
			var c := r.position + (r.size - Vector2i.ONE * side) / 2
			c = c.clamp(Vector2i.ONE * (RING_BLOCKS + 1), Vector2i.ONE * (RING_BLOCKS + MAP_BLOCKS - side - 1))
			if Vector2(at(c.x + 1), at(c.y + 1)).length() >= 140.0:
				best = f
				corner = c
				break
		best.role = "target"
		var lo := Vector2(edge(corner.x), edge(corner.y))
		layout.target_rect = Rect2(lo, Vector2.ONE * side * BLOCK)
		layout.target_cell = corner
		var middle := layout.target_rect.get_center()
		layout.placements.append({"id": "flat", "cell": corner, "rot": 0, "size": Vector2i(side, side),
			"center": Vector3(middle.x, 0.0, middle.y), "kind": "target", "lift": 0.0, "props": true})
		for z in range(corner.y, corner.y + side):
			for x in range(corner.x, corner.x + side):
				taken[Vector2i(x, z)] = true
		pads.append({"rect": layout.target_rect.grow(6.0), "y": _swell_at(middle.x, middle.y), "blend": 14.0})

	func _home() -> void:
		for e: Array in HOME:
			var cell := YARD.position + Vector2i(e[1], e[2])
			reserve(pick(e[0], Vector2i(e[3], e[4])), cell, e[5])

	## A farmstead in the middle of its field, the whole of it turned a random number of quarter turns, on level ground.
	func _farm(f: Dictionary) -> void:
		var r: Rect2i = f.rect
		var origin := r.position + (r.size - Vector2i(6, 6)) / 2
		var q := rng.randi() % 4
		var made := int(f.get("stead", 0))
		for other in fields:
			if other.has("stead"):
				made += 1
		f.stead = made % STEADS.size()
		for e: Array in STEADS[f.stead]:
			var x: int = e[1]
			var z: int = e[2]
			var w: int = e[3]
			var d: int = e[4]
			var rot: int = e[5]
			for k in q:  # a quarter turn of the six by six, as the pieces turn
				var nx := z
				var nz := 6 - x - w
				x = nx
				z = nz
				var held := w
				w = d
				d = held
				rot = (rot + 1) % 4
			var piece_size := Vector2i(e[3], e[4])
			reserve(pick(e[0], piece_size), origin + Vector2i(x, z), rot)
		var ground := rect_of(Rect2i(origin, Vector2i(6, 6)))
		var middle := ground.get_center()
		pads.append({"rect": ground.grow(1.0), "y": _swell_at(middle.x, middle.y), "blend": 12.0})

	## A sown field: the patch of rows round its store, and the one furrow the plough cut through them from the side the
	## landing is on. The plough still lies at its end.
	func _sown(f: Dictionary) -> void:
		var r: Rect2i = f.rect
		var cell := r.position + r.size / 2
		var store := Vector2(at(cell.x), at(cell.y))
		var field := rect_of(r)
		var half := Vector2(minf(minf(store.x - field.position.x, field.end.x - store.x) - 5.0, 29.0),
			minf(minf(store.y - field.position.y, field.end.y - store.y) - 5.0, 29.0))
		var axis := rng.randi() % 2
		var from_side := -1.0 if store[axis] > 0.0 else 1.0
		f.way = WAYS[axis]
		f.store = store
		var mouth := store[axis] + from_side * (half[axis] + 3.0)
		sown.append({"store": store, "half": half, "axis": axis, "mouth": mouth})
		var back := Vector2i.ZERO
		back[axis] = roundi(from_side)
		reserve(pick("bf_plough"), cell + back, axis)
		taken[cell] = true  # the store (barren_fields_sowing.gd) stands here
		# Two marks at the mouth of the plough's furrow.
		var off := Vector2i.ZERO
		off[1 - axis] = 1
		var mouth_cell := cell
		mouth_cell[axis] = int(floorf(mouth / BLOCK + layout.total * 0.5))
		reserve(pick("bf_stake"), mouth_cell + off, rng.randi() % 4)

	func _ruin(f: Dictionary) -> void:
		var r: Rect2i = f.rect
		var cell := r.position + (r.size - Vector2i(3, 3)) / 2
		reserve(pick("bf_ruin", Vector2i(3, 3)), cell, rng.randi() % 4)
		var ground := rect_of(Rect2i(cell, Vector2i(3, 3)))
		var middle := ground.get_center()
		f.ring = middle
		pads.append({"rect": ground.grow(-2.0), "y": _swell_at(middle.x, middle.y), "blend": 14.0})

	func _tree(f: Dictionary) -> void:
		var r: Rect2i = f.rect
		var cell := r.position + (r.size - Vector2i(2, 2)) / 2
		reserve(pick("bf_tree", Vector2i(2, 2)), cell, rng.randi() % 4)
		var ground := rect_of(Rect2i(cell, Vector2i(2, 2)))
		var middle := ground.get_center()
		pads.append({"rect": ground.grow(-4.0), "y": _swell_at(middle.x, middle.y), "blend": 12.0})
		reserve(pick("bf_yard"), cell + Vector2i(2, 1), 1)

	## The fences along the lines that have one: a piece to a block, with a gap every third or fourth.
	func _fences() -> void:
		var mid := layout.total * 0.5
		for line in lines:
			if line.kind != "fence":
				continue
			var roll := rng.randf()
			var tag := "bf_fence" if roll < 0.55 else ("bf_fence_sheet" if roll < 0.75 else "bf_fence_broken")
			var across := int(floorf(float(line.at) / BLOCK + mid + 0.01))
			var first := int(floorf(float(line.from) / BLOCK + mid + 0.01))
			var last := int(floorf(float(line.to) / BLOCK + mid + 0.01))
			var gap := rng.randi() % 4
			for c in range(first, last):
				gap += 1
				if gap >= 3 and rng.randf() < 0.6:
					gap = 0
					continue
				var piece := tag if rng.randf() < 0.8 else "bf_fence_broken"
				# A fence lies on the -z edge of its block; a quarter turn brings it to -x.
				var cell := Vector2i(across, c) if line.z else Vector2i(c, across)
				reserve(pick(piece), cell, 1 if line.z else 0)

	## What was left in an open field: stones heaped at its corners, marks, now and then a plough or a cart.
	func _field_things(f: Dictionary) -> void:
		var r: Rect2i = f.rect
		var inner := r.grow(-1)
		var corners: Array[Vector2i] = [inner.position, Vector2i(inner.end.x - 1, inner.position.y),
			Vector2i(inner.position.x, inner.end.y - 1), inner.end - Vector2i.ONE]
		shuffle(corners)
		reserve(pick("bf_stones"), corners[0], rng.randi() % 4)
		if rng.randf() < 0.6:
			reserve(pick("bf_stake"), corners[1], rng.randi() % 4)
		if rng.randf() < 0.5:
			reserve(pick("bf_stones"), corners[2], rng.randi() % 4)
		for k in 2:
			var cell := Vector2i(rng.randi_range(inner.position.x, inner.end.x - 1), rng.randi_range(inner.position.y, inner.end.y - 1))
			var roll := rng.randf()
			if f.role == "ploughed":
				if roll < 0.2:
					reserve(pick("bf_plough"), cell, rng.randi() % 4)
				elif roll < 0.6:
					reserve(pick("bf_tools"), cell, rng.randi() % 4)
			elif roll < 0.12:
				reserve(pick("bf_yard"), cell, rng.randi() % 4)
			elif roll < 0.4:
				reserve(pick("bf_fence_broken"), cell, rng.randi() % 4)

	# --- The ground -----------------------------------------------------------------------------------------------

	## The swell of the land on a lattice ten metres apart: none round the landing and at the edge of the world.
	func _make_swell() -> void:
		var side := layout.total + 1
		var outer := layout.outer_half()
		_swell.resize(side * side)
		for j in side:
			var z := j * float(BLOCK) - outer
			for i in side:
				var x := i * float(BLOCK) - outer
				var far := sqrt(x * x + z * z)
				var rim := outer - maxf(absf(x), absf(z))
				var h := (LevelNoise.fbm(x, z, 150.0, 3, seed + 11) - 0.5) * 2.0 * SWELL * 1.6
				_swell[j * side + i] = clampf(h, -SWELL, SWELL) * LevelNoise.smooth(55.0, 110.0, far) * LevelNoise.smooth(0.0, 60.0, rim)

	func _swell_at(x: float, z: float) -> float:
		var side := layout.total + 1
		var outer := layout.outer_half()
		var gx := clampf((x + outer) / BLOCK, 0.0, layout.total - 0.001)
		var gz := clampf((z + outer) / BLOCK, 0.0, layout.total - 0.001)
		var i := int(gx)
		var j := int(gz)
		var fx := gx - i
		var fz := gz - j
		fx = fx * fx * (3.0 - 2.0 * fx)
		fz = fz * fz * (3.0 - 2.0 * fz)
		var a := lerpf(_swell[j * side + i], _swell[j * side + i + 1], fx)
		var b := lerpf(_swell[(j + 1) * side + i], _swell[(j + 1) * side + i + 1], fx)
		return lerpf(a, b, fz)

	## The samples from (x0, z0) to (x1, z1), metres: [first i, last i, first j, last j].
	func _span(r: Rect2) -> Array[int]:
		var n := layout.samples()
		var outer := layout.outer_half()
		return [maxi(int(ceilf(r.position.x + outer)), 0), mini(int(floorf(r.end.x + outer)), n - 1),
			maxi(int(ceilf(r.position.y + outer)), 0), mini(int(floorf(r.end.y + outer)), n - 1)]

	func _ground() -> void:
		var n := layout.samples()
		_tones.resize(layout.terrain.size())
		_tones.fill(0.0)
		for f in fields:
			_field_ground(rect_of(f.rect), f)
		for k in RING.size():
			_field_ground(rect_of(RING[k]), {"role": "ploughed", "way": WAYS[(seed + k * 7) % WAYS.size()]})
		_field_ground(rect_of(YARD), {"role": "yard", "way": WAYS[0]})
		for line in lines:
			if line.kind == "ditch":
				_ditch(line)
		for t: Array in TRACKS:
			_track(t)
		# The landing's and the boss's site last: a farmstead next to them does not tilt them.
		for k in range(pads.size() - 1, -1, -1):
			_level(pads[k])
		for s in sown:
			_plough_furrow(s)
		layout.tones = _tones
		var outer := layout.outer_half()
		for pl: Dictionary in layout.placements:
			if pl.kind == "spawn":
				continue
			var c: Vector3 = pl.center
			var y := layout.terrain[clampi(roundi(c.z + outer), 0, n - 1) * n + clampi(roundi(c.x + outer), 0, n - 1)]
			pl.lift = y
			if pl.kind != "piece":
				continue
			var piece: LevelPieceDef = pieces_by_id[pl.id]
			for b: Array in piece.rotated_boxes(pl.rot):
				if b.size() < 7 or bool(b[6]):
					layout.boxes.append([c.x + b[0], float(b[1]) + y, c.z + b[2], b[3], b[4], b[5]])

	## The swell of a field and its furrows: straight ones, rings round the ancients' stones, or the closer rows of a
	## sown field. A headland is left round every field.
	func _field_ground(r: Rect2, f: Dictionary) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var span := _span(r)
		var role: String = f.role
		var way: Vector2 = f.way
		var ring: Vector2 = f.get("ring", Vector2.ZERO)
		var store: Vector2 = f.get("store", Vector2.ZERO)
		var period := ROW if role == "sown" else FURROW_PERIOD
		var depth := ROW_DEPTH if role == "sown" else FURROW_DEPTH
		if role == "yard" or role == "fallow":
			depth = 0.0 if role == "yard" else 0.1
		for j in range(span[2], span[3] + 1):
			var z := j - outer
			var head_z := minf(z - r.position.y, r.end.y - z)
			for i in range(span[0], span[1] + 1):
				var x := i - outer
				var k := j * n + i
				var h := _swell_at(x, z)
				var head := minf(minf(x - r.position.x, r.end.x - x), head_z)
				var w := clampf((head - 3.0) / 3.0, 0.0, 1.0)
				if role == "ruin":
					var d := sqrt((x - ring.x) * (x - ring.x) + (z - ring.y) * (z - ring.y))
					w *= clampf((d - 14.0) / 3.0, 0.0, 1.0)
				if w > 0.0 and depth > 0.0:
					var u := x * -way.y + z * way.x
					if role == "ruin":
						u = sqrt((x - ring.x) * (x - ring.x) + (z - ring.y) * (z - ring.y))
					elif role == "sown":
						u = (x - store.x) * -way.y + (z - store.y) * way.x + ROW * 0.5
					var t := u / period
					t -= floorf(t)
					var s := 1.0 - absf(2.0 * t - 1.0)
					s = s * s * (3.0 - 2.0 * s) - 0.5
					h += s * depth * w
					_tones[k] = s * w * (0.7 if role == "fallow" else 1.5)
				layout.terrain[k] = h

	## A ditch along a line between fields, with a level crossing every forty metres or so.
	func _ditch(line: Dictionary) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var from := float(line.from)
		var to := float(line.to)
		var at_line := float(line.at)
		var r := Rect2(at_line - 3.0, from, 6.0, to - from) if line.z else Rect2(from, at_line - 3.0, to - from, 6.0)
		var span := _span(r)
		var crossing := 12.0 + LevelNoise.hash2(int(at_line), int(from), seed) * 16.0
		for j in range(span[2], span[3] + 1):
			for i in range(span[0], span[1] + 1):
				var along := (j - outer) if line.z else (i - outer)
				var off := absf(((i - outer) if line.z else (j - outer)) - at_line)
				var deep := clampf((2.8 - off) / 2.0, 0.0, 1.0)
				deep = deep * deep * (3.0 - 2.0 * deep)
				deep *= clampf((minf(along - from, to - along) - 5.0) / 4.0, 0.0, 1.0)
				var t := (along - from - crossing) / 40.0
				t -= floorf(t)
				deep *= clampf((minf(t, 1.0 - t) * 40.0 - 3.0) / 3.0, 0.0, 1.0)
				if deep > 0.0:
					var k := j * n + i
					layout.terrain[k] -= DITCH_DEPTH * deep
					_tones[k] = lerpf(_tones[k], -1.0, deep)

	## A dirt track: beaten pale down two ruts.
	func _track(t: Array) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var along_z: bool = t[0]
		var at_line: float = t[1]
		var from: float = t[2]
		var to: float = t[3]
		var r := Rect2(at_line - TRACK_HALF, from, TRACK_HALF * 2.0, to - from) if along_z \
			else Rect2(from, at_line - TRACK_HALF, to - from, TRACK_HALF * 2.0)
		var span := _span(r)
		for j in range(span[2], span[3] + 1):
			for i in range(span[0], span[1] + 1):
				var off := absf(((i - outer) if along_z else (j - outer)) - at_line)
				var rut := 1.0 - clampf(absf(off - 1.5) / 1.0, 0.0, 1.0)
				var k := j * n + i
				_tones[k] = 0.45 - 0.75 * rut if off < TRACK_HALF - 0.5 else 0.2
				layout.terrain[k] -= 0.08 * rut

	## Levels the ground of `pad.rect` to `pad.y`, climbing back to the land over `pad.blend` metres.
	func _level(pad: Dictionary) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var r: Rect2 = pad.rect
		var blend: float = pad.blend
		var y: float = pad.y
		var span := _span(r.grow(blend))
		for j in range(span[2], span[3] + 1):
			var z := j - outer
			var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
			for i in range(span[0], span[1] + 1):
				var x := i - outer
				var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
				var d := sqrt(dx * dx + dz * dz)
				if d >= blend:
					continue
				var t := d / blend
				var keep := t * t * (3.0 - 2.0 * t)
				var k := j * n + i
				layout.terrain[k] = lerpf(y, layout.terrain[k], keep)
				_tones[k] *= keep

	## The one furrow the plough cut through a sown field: the way in that wakes nothing.
	func _plough_furrow(s: Dictionary) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var axis: int = s.axis
		var store: Vector2 = s.store
		var mouth: float = s.mouth
		var lo := minf(mouth, store[axis])
		var hi := maxf(mouth, store[axis])
		var r := Rect2(lo, store.y - 2.0, hi - lo, 4.0) if axis == 0 else Rect2(store.x - 2.0, lo, 4.0, hi - lo)
		var span := _span(r)
		for j in range(span[2], span[3] + 1):
			for i in range(span[0], span[1] + 1):
				var off := absf(((j - outer) - store.y) if axis == 0 else ((i - outer) - store.x))
				var k := j * n + i
				var flat := _swell_at(i - outer, j - outer)
				layout.terrain[k] = flat - (0.16 if off < 1.5 else 0.0)
				_tones[k] = 0.85 if off < 1.5 else -0.5


## PlanetDef.generator.
static func generate(run_seed: int, pieces: Array[LevelPieceDef], _rules: Dictionary) -> LevelGenerator.Layout:
	var plan := _Plan.new()
	plan.seed = (run_seed ^ SALT) & 0x7fffffff
	plan.rng.seed = plan.seed
	plan.layout = LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
	plan.layout.placements.clear()
	var sorted := pieces.duplicate()
	sorted.sort_custom(func(a: LevelPieceDef, b: LevelPieceDef) -> bool: return a.id < b.id)
	for p: LevelPieceDef in sorted:
		plan.pieces_by_id[p.id] = p
		if p.weight <= 0.0:
			continue
		for tag: String in p.tags:
			if not plan.by_tag.has(tag):
				plan.by_tag[tag] = []
			plan.by_tag[tag].append(p)
	plan._make_swell()
	plan.run()
	plan.layout.notes["bf_sown"] = plan.sown
	plan.layout.lowest = -SWELL - 1.5
	plan.layout.highest = SWELL + 1.0
	return plan.layout
