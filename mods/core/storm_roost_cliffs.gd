extends RefCounted
## The faces of the Storm Roost's cliffs, on a client. The ground is a field of heights a metre apart: its cliffs are
## flat sheets three metres deep with a rim like a saw. Over them lies a skin of rock that follows each cliff's edge as
## one smooth line: turf hanging over the rim, broad hard beds standing out of thin soft ones, ribs, white streaks
## under the nests and broken stone at the foot. Looks only: nothing here is solid.

## The heights whose contour lines run along the cliffs: the gullies' walls, then the two climbs between shelves. A
## line is skinned only where the face does not already reach down past the line before it.
const Rock := preload("storm_roost_rock.gdshader")
const Relic := preload("res://src/client/relic.gdshader")

const LEVELS: Array[float] = [-4.5, 3.5, 10.0]
## The grid the lines are traced on and the least height of a face worth skinning, metres.
const CELL := 2
const LEAST := 3.0
## How far either side of its line a face is measured, and in what steps, metres.
const REACH := 4.0
const STEP := 0.4
## A face is ground that falls more than SHEER over three steps, this many steps or fewer from its line.
const SHEER := 1.1
const SEEK := 5
## The skin covers the cliffs inside the border and this far past it, in meshes this wide, metres.
const PAST := 24.0
const CHUNK := 96.0
## The most points of a line one thread skins at a go.
const STRETCH := 24
## The furthest the rock stands out of the ground at its foot and higher up, metres.
const NEAR_FOOT := 0.3
const OVERHEAD := 1.5
## A walker climbs ground that rises no steeper than 45 degrees; where it does, they stop. Up to BODY metres over that
## place the rock stands no further out of it than HELD: their middle stops some 0.25 m short of it and they are 0.4 m
## across from there, so no more than 0.3 m of them is ever inside the rock.
const BODY := 2.0
const HELD := 0.15
## The furthest a quad may stand out past the foot half way along it before it is split, and how often it may be.
const ASTRAY := 0.35
const SPLITS := 2
## The fewest points of a closed line that is skinned, and the furthest behind its foot a face may stand, metres.
const RING := 9
const BEHIND := 3.5
## No rock is skinned this close to a way cut out of a trap (storm_roost_plan.gd): it would roof over a way 4 m wide.
const BESIDE := 4.0
## The most a bed may hang out over the one under it, metres.
const HANG := 0.4
## Beds: a hard one and a soft one by turns, their thickness and how far they stand out of the ground, metres.
const HARD := Vector2(1.2, 2.5)
const SOFT := Vector2(0.3, 0.6)
const ROCK := Color(0.9, 0.93, 0.97)
const TURF := Color(0.95, 0.98, 0.9)
const LIME := Color(1.75, 1.72, 1.6)
const STRAW: Array[Color] = [Color(0.25, 0.23, 0.17), Color(0.19, 0.2, 0.16), Color(0.25, 0.25, 0.23)]


## The slots of a chunk's mesh data: the rock of the faces, the turf of the rim and the hanging straw.
const FACE := 0
const TURF_SLOT := 3
const STRAW_SLOT := 6
## How much of the meadow grows on what faces up: little on the faces, all of it on the rim.
const FACE_MOSS := 0.16


## The rock of the pieces is shaded like that of the cliffs, on this planet alone: their material is every planet's, so
## what the level drew with it is given a copy with the planet's own shader.
static func shade_pieces(level: Node3D) -> void:
	var rock := float(LevelTextures.LAYERS.find("rock"))
	var made := {}
	for node: Node in level.get_children():
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var look := mi.mesh.surface_get_material(0) as ShaderMaterial
		if look == null or look.shader != Relic or look.get_shader_parameter("layer") != rock:
			continue
		if not made.has(look):
			var own := look.duplicate() as ShaderMaterial
			own.shader = Rock
			own.set_shader_parameter("meet", 0.4)
			GroundBlend.register(own)
			GroundColors.apply(own)
			made[look] = own
		mi.set_surface_override_material(0, made[look])


static func build(layout: LevelGenerator.Layout) -> Node3D:
	var skin := _Skin.new()
	skin.layout = layout
	return skin.make()


class _Skin:
	extends RefCounted
	var layout: LevelGenerator.Layout
	## [bottom, top, hard] of every bed, from the floor of the gullies to above the highest shelf.
	var beds: Array = []
	## Where nests stand: what runs down the rock under them is white.
	var nests := PackedVector2Array()
	## The ways cut out of traps: the two ends of each.
	var cuts := PackedVector2Array()


	## One line's skin: what its thread alone writes to.
	class _Line:
		extends RefCounted
		## Chunk -> vertices, normals and colours of each slot, nine arrays.
		var chunks: Dictionary = {}
		var rng := RandomNumberGenerator.new()

	func make() -> Node3D:
		var rng := RandomNumberGenerator.new()
		rng.seed = 0x436C6966
		cuts = layout.get_meta("sr_cuts", cuts)
		var y := -10.0
		var hard := true
		while y < 17.0:
			var thick := rng.randf_range(HARD.x, HARD.y) if hard else rng.randf_range(SOFT.x, SOFT.y)
			beds.append([y, y + thick, hard])
			y += thick
			hard = not hard
		for placement: Dictionary in layout.placements:
			var id: String = placement.get("id", "")
			if id.contains("nest") or id.contains("hatchery") or id.contains("column") or id.contains("mother"):
				var centre: Vector3 = placement["center"]
				nests.append(Vector2(centre.x, centre.z))
		var traced: Array = []
		traced.resize(LEVELS.size())
		LevelTerrain.each(LEVELS.size(), func(level: int) -> void:
			traced[level] = _lines(LEVELS[level])
		, true)
		# Lines are skinned a stretch at a time, so that one long line does not keep one thread while the rest wait.
		var work: Array = []
		for level in LEVELS.size():
			for line: PackedVector2Array in traced[level]:
				for from in range(0, line.size() - 1, STRETCH):
					work.append([line, level, from])
		var skins: Array = []
		skins.resize(work.size())
		LevelTerrain.each(work.size(), func(k: int) -> void:
			var skin := _Line.new()
			skin.rng.seed = 0x536B696E + k
			_skin(work[k][0], work[k][1], work[k][2], skin)
			skins[k] = skin.chunks
		, true)
		return _meshes(skins)

	func _height(p: Vector2) -> float:
		return layout.terrain_at(p.x, p.y)

	## The contour lines of a height, traced over a grid and chained.
	func _lines(height: float) -> Array:
		var n := layout.samples()
		var half := layout.outer_half()
		var reach := layout.map_half() + PAST
		var first := maxi(int(half - reach), 0)
		var cells := int(float(n - 1 - first * 2) / CELL)
		var points := {}
		var links := {}
		var ground := layout.terrain
		var corner := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		for j in cells:
			var row := (first + j * CELL) * n + first
			var next := row + CELL * n
			for i in cells:
				var a0 := ground[row + i * CELL] - height
				var a1 := ground[row + i * CELL + CELL] - height
				var a2 := ground[next + i * CELL + CELL] - height
				var a3 := ground[next + i * CELL] - height
				if (a0 > 0.0) == (a1 > 0.0) and (a1 > 0.0) == (a2 > 0.0) and (a2 > 0.0) == (a3 > 0.0):
					continue
				corner[0] = a0
				corner[1] = a1
				corner[2] = a2
				corner[3] = a3
				# The crossed edges of the cell, each with a key that its neighbour shares.
				var crossed: Array[int] = []
				for k in 4:
					var a := corner[k]
					var b := corner[(k + 1) & 3]
					if (a > 0.0) == (b > 0.0):
						continue
					var x := i + (1 if k == 1 else 0)
					var z := j + (1 if k == 2 else 0)
					var key := (z * (cells + 1) + x) * 2 + (k & 1)
					crossed.append(key)
					if not points.has(key):
						var from := Vector2(i + (1 if k == 1 or k == 2 else 0), j + (1 if k >= 2 else 0))
						var to := Vector2(i + (1 if k == 0 or k == 1 else 0), j + (1 if k == 1 or k == 2 else 0))
						var p := from.lerp(to, a / (a - b)) * CELL
						points[key] = p + Vector2(first - half, first - half)
				for s in range(0, crossed.size() - 1, 2):
					for pair: Array in [[crossed[s], crossed[s + 1]], [crossed[s + 1], crossed[s]]]:
						if not links.has(pair[0]):
							links[pair[0]] = []
						links[pair[0]].append(pair[1])
		return _chain(points, links)

	func _chain(points: Dictionary, links: Dictionary) -> Array:
		var lines: Array = []
		var used := {}
		var keys: Array = links.keys()
		# Open lines from their ends first, then the rings.
		keys.sort_custom(func(a: int, b: int) -> bool:
			var of_a: Array = links[a]
			var of_b: Array = links[b]
			return of_a.size() < of_b.size() if of_a.size() != of_b.size() else a < b)
		for start: int in keys:
			if used.has(start):
				continue
			var line := PackedVector2Array()
			var key := start
			while key >= 0:
				used[key] = true
				line.append(points[key])
				var next := -1
				for other: int in links[key]:
					if not used.has(other):
						next = other
						break
				key = next
			if line.size() > 2:
				if (links[start] as Array).size() > 1 and line[0].distance_to(line[line.size() - 1]) <= CELL * 1.5:
					line.append(line[0])
				# A loop round a bump a step or two across has no face of its own: skinned, it reaches out past the far side.
				if line[0] == line[line.size() - 1] and line.size() < RING:
					continue
				lines.append(_smoothed(_smoothed(_smoothed(line))))
		return lines

	func _smoothed(line: PackedVector2Array) -> PackedVector2Array:
		var out := line.duplicate()
		for k in range(1, line.size() - 1):
			out[k] = line[k - 1] * 0.25 + line[k] * 0.5 + line[k + 1] * 0.25
		return out

	## The skin of one stretch of a line: for every point of it a profile of the face, then quads between neighbours.
	## Where the face stops the skin goes into the ground: a point is such an end if either neighbour has no face.
	func _skin(line: PackedVector2Array, level: int, from: int, skin: _Line) -> void:
		var to := mini(from + STRETCH, line.size() - 1)
		# The stretch and one point more on either side, to know its ends.
		var profiles: Array[Dictionary] = []
		for k in range(from - 1, to + 2):
			profiles.append(_face_at(line, level, k))
		var before := PackedVector3Array()
		for k in range(from, to + 1):
			var at := k - from + 1
			var profile := profiles[at]
			if profile.is_empty():
				before = PackedVector3Array()
				continue
			var ends := 1.0 if profiles[at - 1].is_empty() or profiles[at + 1].is_empty() else 0.0
			var verts := _points(profile, ends)
			if not before.is_empty():
				_span(before, verts, profiles[at - 1], profile, level, skin, SPLITS)
				if (k & 1) == 0:
					_rubble(profile, skin)
			before = verts

	## The skin from one profile to the next. Where they turn a corner or stand at feet far apart, a quad straight across
	## would hang in open ground: a profile in the middle takes it round, and where there is none the skin breaks off.
	func _span(a: PackedVector3Array, b: PackedVector3Array, from: Dictionary, to: Dictionary, level: int, skin: _Line,
			splits: int) -> void:
		var from_p: Vector2 = from["p"]
		var from_out: Vector2 = from["out"]
		var from_foot: float = from["foot"]
		var to_p: Vector2 = to["p"]
		var to_out: Vector2 = to["out"]
		var to_foot: float = to["foot"]
		var one := from_p + from_out * from_foot
		var other := to_p + to_out * to_foot
		var turns := from_out.dot(to_out) < 0.9 or absf(from_foot - to_foot) > 0.5
		if turns or one.distance_to(other) > 2.5:
			var out := (from_out + to_out).normalized()
			var mid := _profile((from_p + to_p) * 0.5, out, level)
			var astray: bool = mid.is_empty() and one.distance_to(other) > 2.5
			if not mid.is_empty():
				var mid_p: Vector2 = mid["p"]
				var mid_foot: float = mid["foot"]
				astray = ((one + other) * 0.5 - mid_p - out * mid_foot).dot(out) > ASTRAY
			if astray:
				if splits > 0 and not mid.is_empty():
					var verts := _points(mid, 0.0)
					_span(a, verts, from, mid, level, skin, splits - 1)
					_span(verts, b, mid, to, level, skin, splits - 1)
				return
		_wall(a, b, from, to, skin)
		_hang(a[2], b[2], to, skin)

	## The profile at a point of a line; empty past either end of it and where there is no face.
	func _face_at(line: PackedVector2Array, level: int, k: int) -> Dictionary:
		if k < 0 or k >= line.size():
			return {}
		var p := line[k]
		var along := (line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]).normalized()
		var out := Vector2(-along.y, along.x)
		if _height(p + out * 2.0) > _height(p - out * 2.0):
			out = -out
		return _profile(p, out, level)

	## The face at `p`, looking `out` downhill: empty where there is no face of this level.
	func _profile(p: Vector2, out: Vector2, level: int) -> Dictionary:
		var ground := PackedFloat32Array()
		var steps := int(REACH * 2.0 / STEP) + 1
		ground.resize(steps)
		for k in steps:
			ground[k] = _height(p + out * (k * STEP - REACH))
		var top := -INF
		var bottom := INF
		for k in steps:
			if k < steps >> 1:
				top = maxf(top, ground[k])
			else:
				bottom = minf(bottom, ground[k])
		if top - bottom < LEAST or top < LEVELS[level] + 0.5 or bottom > LEVELS[level] - 0.5:
			return {}
		if level > 0 and bottom < LEVELS[level - 1] - 0.5:
			return {}
		# Only over ground that stops a walker: a way up is as deep from end to end, and no skin may stand across it.
		var steep := false
		for k in range((steps >> 1) - SEEK, (steps >> 1) + SEEK):
			steep = steep or ground[k] - ground[k + 3] > SHEER
		if not steep:
			return {}
		# The outermost step too steep to climb, at the foot of this face.
		var foot := -1
		for k in range((steps >> 1) - SEEK, mini((steps >> 1) + SEEK + 4, steps - 1)):
			if ground[k] - ground[k + 1] > STEP:
				foot = k + 1
		if foot < 0:
			return {}
		var at := p + out * (foot * STEP - REACH)
		for k in range(0, cuts.size(), 2):
			if Geometry2D.get_closest_point_to_segment(at, cuts[k], cuts[k + 1]).distance_to(at) < BESIDE:
				return {}
		return {"p": p, "out": out, "ground": ground, "top": top, "bottom": bottom,
			"foot": foot * STEP - REACH, "foot_y": ground[foot],
			"crest": _leaves(ground, top - 0.35), "rib": maxf(LevelNoise.fbm(p.x, p.y, 9.0, 2, 71) - 0.47, 0.0) * 6.5}

	## How far out of the line the ground falls below `y`.
	func _leaves(ground: PackedFloat32Array, y: float) -> float:
		for k in range(1, ground.size()):
			if ground[k] <= y:
				var t := (ground[k - 1] - y) / maxf(ground[k - 1] - ground[k], 0.001)
				return (k - 1 + clampf(t, 0.0, 1.0)) * STEP - REACH
		return REACH

	## The points of one profile, from the turf behind the rim down to below the foot. `ends` 1 at an end of a strip:
	## there the skin goes into the ground.
	func _points(profile: Dictionary, ends: float) -> PackedVector3Array:
		var p: Vector2 = profile["p"]
		var out: Vector2 = profile["out"]
		var ground: PackedFloat32Array = profile["ground"]
		var top: float = profile["top"]
		var bottom: float = profile["bottom"]
		var crest: float = profile["crest"]
		var verts := PackedVector3Array()
		var ragged := LevelNoise.fbm(p.x, p.y, 3.0, 2, 73) - 0.5
		# Turf behind the rim, its edge hanging out past it.
		for d: Array in [[-1.9, 0.02], [-0.7, 0.12]]:
			var q: Vector2 = p + out * (crest + float(d[0]))
			verts.append(Vector3(q.x, _height(q) + float(d[1]) - ends * 0.3, q.y))
		var lip_y := top - 0.12 - ends * 0.6
		var lip := p + out * _held(profile, crest + (0.45 + ragged * 0.6) * (1.0 - ends) - 0.3 * ends, lip_y)
		verts.append(Vector3(lip.x, lip_y, lip.y))
		var under_y := top - 0.55 - ends * 0.6
		var under := p + out * _held(profile, crest + 0.25 - 0.55 * ends, under_y)
		verts.append(Vector3(under.x, under_y, under.y))
		var y_top := top - 0.55
		var wobble := (LevelNoise.fbm(p.x, p.y, 17.0, 2, 79) - 0.5) * 1.6
		var rib: float = profile["rib"]
		var above := crest
		for k in range(beds.size() - 1, -1, -1):
			var bed: Array = beds[k]
			# A bed wholly above or below the face is folded away: its points lie on the one before.
			if float(bed[0]) + wobble - 0.55 > y_top or float(bed[1]) + wobble + 0.55 < bottom - 0.6:
				var last := verts[verts.size() - 1]
				verts.append(last)
				verts.append(last)
				verts.append(last)
				continue
			var hard: bool = bed[2]
			var edge := (LevelNoise.fbm(p.x, p.y, 4.5, 2, 103 + k) - 0.5) * 1.1
			var low := clampf(float(bed[0]) + wobble + edge, bottom - 0.6, y_top)
			var stand := 0.1
			# Blocks: the joints of a hard bed cut it into pieces a few metres long, each standing a little differently.
			var block := LevelNoise.fbm(p.x, p.y, 2.6, 1, 131 + k) - 0.5
			if hard:
				stand = 0.45 + (LevelNoise.fbm(p.x, p.y, 7.0, 2, 83 + k) - 0.5) * 2.2 + block * 1.3 + rib
			# Where a hero walks the rock hardly leaves the ground that stops them; over their head it may hang out.
			var furthest := lerpf(NEAR_FOOT, OVERHEAD, clampf((low - bottom - 1.5) / 3.0, 0.0, 1.0))
			stand = clampf(stand, 0.08, furthest)
			# A bed stands upright from where its foot leaves the ground: on a slope the beds make steps.
			var reach := maxf(_leaves(ground, maxf(low, bottom + 0.25)) + lerpf(stand, -0.35, ends), above - HANG)
			above = reach
			var high := clampf(float(bed[1]) + wobble + edge, bottom - 0.6, y_top)
			var broken := (LevelNoise.fbm(p.x, p.y, 3.4, 1, 151 + k) - 0.5) * (1.1 if hard else 0.0) * (1.0 - ends)
			# Its head, the break across its middle and its foot.
			for ring: Array in [[high, -0.16], [lerpf(low, high, 0.5 + block * 0.6), broken], [low, 0.0]]:
				var q := p + out * _held(profile, reach + float(ring[1]), ring[0])
				verts.append(Vector3(q.x, ring[0], q.y))
		return verts

	## How far out of the line a point of the face at height `y` stands: no further than HELD past the place a walker
	## stops, as high as their body. Nothing solid is there, and they would go into the rock.
	func _held(profile: Dictionary, out: float, y: float) -> float:
		if y <= float(profile["foot_y"]) + BODY:
			out = minf(out, float(profile["foot"]) + HELD)
		return maxf(out, float(profile["foot"]) - BEHIND)

	func _bucket(at: Vector2, skin: _Line) -> Array:
		var key := Vector2i(floori(at.x / CHUNK), floori(at.y / CHUNK))
		if not skin.chunks.has(key):
			skin.chunks[key] = _empty()
		return skin.chunks[key]

	func _empty() -> Array:
		var out: Array = []
		for slot in 3:
			out.append(PackedVector3Array())
			out.append(PackedVector3Array())
			out.append(PackedColorArray())
		return out

	## A triangle facing `front`, into a slot of a chunk; lit as if it faced `lit`, or its own way.
	func _triangle(bucket: Array, slot: int, a: Vector3, b: Vector3, c: Vector3, front: Vector3, colour: Color,
			lit := Vector3.ZERO) -> void:
		var normal := (c - a).cross(b - a)
		if normal.length_squared() < 0.000004:
			return
		if normal.dot(front) < 0.0:
			var held := b
			b = c
			c = held
			normal = -normal
		normal = normal.normalized() if lit == Vector3.ZERO else lit
		# What is seen from below would get no light at all and stand out as black slits: it is lit like a wall.
		if normal.y < 0.1:
			normal = Vector3(normal.x, 0.1, normal.z).normalized()
		var verts: PackedVector3Array = bucket[slot]
		var normals: PackedVector3Array = bucket[slot + 1]
		var colours: PackedColorArray = bucket[slot + 2]
		verts.append(a)
		verts.append(b)
		verts.append(c)
		for k in 3:
			normals.append(normal)
			colours.append(colour)
		bucket[slot] = verts
		bucket[slot + 1] = normals
		bucket[slot + 2] = colours

	func _wall(a: PackedVector3Array, b: PackedVector3Array, from: Dictionary, to: Dictionary, skin: _Line) -> void:
		var p: Vector2 = to["p"]
		var out: Vector2 = ((from["out"] as Vector2) + (to["out"] as Vector2)).normalized()
		var across := Vector3(out.x, 0.0, out.y)
		var bucket := _bucket(p, skin)
		var white := 0.0
		for nest in nests:
			var away := p.distance_to(nest)
			if away < 14.0:
				white = maxf(white, (1.0 - away / 14.0) * 1.8)
		white = clampf(white + (LevelNoise.fbm(p.x, p.y, 2.2, 2, 89) - 0.66) * 6.0, 0.0, 1.0)
		var shade := 0.9 + (LevelNoise.fbm(p.x, p.y, 23.0, 2, 97) - 0.5) * 0.55
		var here := LevelNoise.fbm(p.x, p.y, 2.4, 1, 163) - 0.5
		var top: float = to["top"]
		for k in a.size() - 1:
			var colour := ROCK * shade
			if k < 2:
				colour = TURF
			elif k >= 4:
				var bed := beds.size() - 1 - int((k - 4) / 3.0)
				var part := posmod(k - 4, 3)
				if part < 2:
					var hard: bool = beds[bed][2]
					var tone := 0.9 + 0.22 * fmod(bed * 7, 5.0) / 4.0 + here * 0.35 * (1.0 if part == 0 else -1.0)
					colour *= tone if hard else 0.6
				else:
					# The shelf of a bed catches the light.
					colour *= 1.16
			if k >= 3 and white > 0.0:
				var high := clampf(1.0 - (top - a[k].y) / 6.0, 0.0, 1.0)
				colour = colour.lerp(LIME, white * high * (0.7 if (k & 1) == 0 else 0.4))
			colour.a = 1.0
			# A profile runs from the turf down to the foot: what faces out of it lies left of that way, so that the
			# underside of an overhang faces down.
			var way := a[k + 1] - a[k] + b[k + 1] - b[k]
			var front := across * -way.y + Vector3.UP * way.dot(across)
			var slot := TURF_SLOT if k < 2 else FACE
			# One light for the whole quad, from the way the profile runs and never from how deep the next one stands: lit
			# from its own corners, a quad between two blocks turns aside into shade and the face shows dark squares.
			var lit := (across * absf(way.y) + Vector3.UP * way.dot(across)).normalized()
			if lit == Vector3.ZERO:
				lit = across
			_triangle(bucket, slot, a[k], b[k], b[k + 1], front, colour, lit)
			_triangle(bucket, slot, a[k], b[k + 1], a[k + 1], front, colour, lit)

	## Grass that hangs over the rim between two points of its edge.
	func _hang(from: Vector3, to: Vector3, profile: Dictionary, skin: _Line) -> void:
		var out: Vector2 = profile["out"]
		var front := Vector3(out.x, 0.25, out.y)
		var bucket := _bucket(profile["p"], skin)
		var rng := skin.rng
		var along := to - from
		var tufts := int(along.length() / 0.45) + 1
		for t in tufts:
			if rng.randf() < 0.45:
				continue
			var root := from.lerp(to, rng.randf()) + Vector3(out.x, 0.0, out.y) * rng.randf_range(-0.05, 0.12)
			var colour := STRAW[posmod(rng.randi(), STRAW.size())]
			for blade in 3:
				var side := along.normalized() * rng.randf_range(0.02, 0.055)
				var tip := root + Vector3(out.x, 0.0, out.y) * rng.randf_range(0.08, 0.35)
				tip += along.normalized() * rng.randf_range(-0.25, 0.25) + Vector3.DOWN * rng.randf_range(0.25, 0.85)
				_triangle(bucket, STRAW_SLOT, root - side, root + side, tip, front, colour)

	## A broken stone or two at the foot of the face.
	func _rubble(profile: Dictionary, skin: _Line) -> void:
		var rng := skin.rng
		if rng.randf() < 0.45:
			return
		var p: Vector2 = profile["p"]
		var out: Vector2 = profile["out"]
		var bottom: float = profile["bottom"]
		var reach := _leaves(profile["ground"], bottom + 0.3) + rng.randf_range(0.2, 1.1)
		var q := p + out * reach
		var centre := Vector3(q.x, _height(q), q.y)
		# Ankle high: a walker goes through it.
		var size := rng.randf_range(0.2, 0.5)
		var bucket := _bucket(q, skin)
		var ring := PackedVector3Array()
		var turn := rng.randf() * TAU
		for k in 5:
			var a := turn + k * TAU / 5.0 + rng.randf_range(-0.3, 0.3)
			ring.append(centre + Vector3(cos(a), 0.0, sin(a)) * size * rng.randf_range(0.8, 1.5)
				+ Vector3.UP * rng.randf_range(-0.1, 0.25) * size)
		var head := centre + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0.5, 0.75), rng.randf_range(-0.4, 0.4)) * size
		var colour := ROCK * rng.randf_range(0.78, 1.05)
		colour.a = 1.0
		for k in 5:
			var mid := (ring[k] + ring[posmod(k + 1, 5)]) * 0.5
			_triangle(bucket, FACE, ring[k], ring[posmod(k + 1, 5)], head, mid - centre + Vector3.UP * 0.3, colour)

	func _meshes(skins: Array) -> Node3D:
		var chunks := {}
		for part: Dictionary in skins:
			for key: Vector2i in part:
				if not chunks.has(key):
					chunks[key] = _empty()
				var into: Array = chunks[key]
				var from: Array = part[key]
				for k in into.size():
					into[k].append_array(from[k])
		var root := Node3D.new()
		root.name = "RoostCliffs"
		var rock := StandardMaterial3D.new()
		rock.resource_name = "rock"
		rock.vertex_color_use_as_albedo = true
		rock.albedo_color = Color(0.2, 0.22, 0.27)
		var straw := StandardMaterial3D.new()
		straw.vertex_color_use_as_albedo = true
		straw.vertex_color_is_srgb = true
		straw.roughness = 1.0
		straw.metallic_specular = 0.1
		straw.cull_mode = BaseMaterial3D.CULL_DISABLED
		var faces: Array[MeshInstance3D] = []
		var rims: Array[MeshInstance3D] = []
		for key: Vector2i in chunks:
			var bucket: Array = chunks[key]
			for slot: int in [FACE, TURF_SLOT, STRAW_SLOT]:
				if (bucket[slot] as PackedVector3Array).is_empty():
					continue
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = bucket[slot]
				arrays[Mesh.ARRAY_NORMAL] = bucket[slot + 1]
				arrays[Mesh.ARRAY_COLOR] = bucket[slot + 2]
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				mesh.surface_set_material(0, straw if slot == STRAW_SLOT else rock)
				var mi := MeshInstance3D.new()
				mi.mesh = mesh
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if slot == STRAW_SLOT:
					mi.visibility_range_end = 90.0
				elif slot == FACE:
					faces.append(mi)
				else:
					rims.append(mi)
				root.add_child(mi)
		RelicMaterials.dress(root)
		# The faces of the rock, which no ground climbs, and the turf of the rim, the ground's own colour.
		var made: Array[Material] = [null, null]
		for mi in faces + rims:
			var look := mi.get_surface_override_material(0) as ShaderMaterial
			if look == null:
				break
			var turf := 1 if mi in rims else 0
			if made[turf] == null:
				var own := look.duplicate() as ShaderMaterial
				own.shader = Rock
				own.set_shader_parameter("moss", 1.0 if turf == 1 else FACE_MOSS)
				own.set_shader_parameter("meet", float(turf))
				own.set_shader_parameter("grain", float(turf))
				GroundColors.apply(own)
				made[turf] = own
			mi.set_surface_override_material(0, made[turf])
		return root
