extends RefCounted
## Client: the edge of the Threshold's decks, built from the level itself wherever ground ends at the void: a worn kerb
## with a thin line of the hole's light along it, so that where a deck ends is read at a glance, the face of the deck
## under it and its broken belly. Only seen: nothing here stops anybody.

## The edge in cross section, from the deck outwards and down: [out from the edge (m), height over the deck (m), colour
## of the band that leads here]. The last two points get their depth from a noise, the belly is torn.
const PROFILE := [[-0.75, 0.02, 0], [-0.55, 0.15, 0], [0.45, 0.15, 0], [0.62, -0.12, 1], [0.56, -0.85, 1],
	[0.22, -1.05, 2], [-0.1, -2.4, 3], [-1.7, -3.3, 2]]
const COLOURS := [Color(1.12, 1.1, 1.08), Color(0.78, 0.8, 0.86), Color(0.34, 0.36, 0.44), Color(0.6, 0.62, 0.7)]
## The square of ground one mesh of the edge covers, metres.
const CELL := 60.0


## `stone` draws the edge, `light` the line on it.
static func build(level: Level, stone: Material, light: Material) -> void:
	var lines := _loops(level.layout)
	var meshes := {}  # square -> [SurfaceTool of the stone, of the light]
	for line: Array in lines:
		_extrude(line, meshes)
	for square: Vector2i in meshes:
		for i in 2:
			var st: SurfaceTool = meshes[square][i]
			var mi := MeshInstance3D.new()
			mi.name = "Rim"
			mi.mesh = st.commit()
			mi.material_override = stone if i == 0 else light
			if i == 1:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			level.add_child(mi)


## The boundary of the ground as closed lines: [[point, way out (flat, unit)], ...] each.
static func _loops(layout: LevelGenerator.Layout) -> Array:
	var n := layout.samples()
	var half := layout.outer_half()
	var t := layout.terrain
	var abyss := layout.abyss
	var edges := {}  # key of two samples -> [a, b, the third corner of the one triangle that has them]
	for j in n - 1:
		for i in n - 1:
			var k := j * n + i
			var h00 := t[k]
			var h10 := t[k + 1]
			var h01 := t[k + n]
			var h11 := t[k + n + 1]
			if h00 < abyss and h10 < abyss and h01 < abyss:
				continue
			var halves := LevelGenerator.ground_halves(h00, h10, h01, h11, abyss)
			var other := halves & 4 != 0
			if halves & 1 != 0:
				_triangle(edges, k, k + 1, k + n if other else k + n + 1)
			if halves & 2 != 0:
				_triangle(edges, k + 1 if other else k, k + n + 1, k + n)
	var next := {}  # sample -> the samples its boundary edges lead to
	var outward := {}  # sample -> the sum of the ways out of its edges
	for key: int in edges:
		var e: Array = edges[key]
		var a := Vector2(e[0] % n, e[0] / n)
		var b := Vector2(e[1] % n, e[1] / n)
		var c := Vector2(e[2] % n, e[2] / n)
		var out := (b - a).orthogonal().normalized()
		if out.dot(c - a) > 0.0:
			out = -out
		for pair: Array in [[e[0], e[1]], [e[1], e[0]]]:
			if not next.has(pair[0]):
				next[pair[0]] = []
				outward[pair[0]] = Vector2.ZERO
			next[pair[0]].append(pair[1])
			outward[pair[0]] += out
	var loops: Array = []
	var used := {}
	for start: int in next:
		for first: int in next[start]:
			if used.has(_key(start, first)):
				continue
			var line: Array = [start]
			var here := start
			var to := first
			while to >= 0:
				used[_key(here, to)] = true
				here = to
				line.append(here)
				to = -1
				for further: int in next[here]:
					if not used.has(_key(here, further)):
						to = further
						break
			var points: Array = []
			for s: int in line:
				points.append([Vector3(s % n - half, t[s], s / n - half), (outward[s] as Vector2).normalized()])
			loops.append(_smooth(points))
	return loops


static func _key(a: int, b: int) -> int:
	return mini(a, b) * 10000000 + maxi(a, b)


static func _triangle(edges: Dictionary, a: int, b: int, c: int) -> void:
	for e: Array in [[a, b, c], [b, c, a], [c, a, b]]:
		var key := _key(e[0], e[1])
		if edges.has(key):
			edges.erase(key)
		else:
			edges[key] = e


## Takes the metre stairs out of an edge, twice over, keeping the ends of an open one.
static func _smooth(points: Array) -> Array:
	var count := points.size()
	var closed: bool = count > 2 and (points[0][0] as Vector3).is_equal_approx(points[count - 1][0])
	for pass_of in 3:
		var out: Array = []
		for i in count:
			if not closed and (i == 0 or i == count - 1):
				out.append(points[i])
				continue
			var before: Array = points[i - 1] if i > 0 else points[count - 2]
			var after: Array = points[i + 1] if i < count - 1 else points[1]
			var mid: Vector3 = points[i][0] * 0.5 + (before[0] + after[0]) * 0.25
			var way: Vector2 = (points[i][1] * 2.0 + before[1] + after[1]).normalized()
			out.append([mid, way])
		points = out
	return points


static func _extrude(line: Array, meshes: Dictionary) -> void:
	for i in line.size() - 1:
		var a: Vector3 = line[i][0]
		var b: Vector3 = line[i + 1][0]
		var out_a := Vector3(line[i][1].x, 0.0, line[i][1].y)
		var out_b := Vector3(line[i + 1][1].x, 0.0, line[i + 1][1].y)
		var square := Vector2i(floori((a.x + b.x) * 0.5 / CELL), floori((a.z + b.z) * 0.5 / CELL))
		if not meshes.has(square):
			var pair: Array = [SurfaceTool.new(), SurfaceTool.new()]
			for st: SurfaceTool in pair:
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
			meshes[square] = pair
		var from: Array[Vector3] = _section(a, out_a)
		var to: Array[Vector3] = _section(b, out_b)
		var out := (out_a + out_b).normalized()
		for p in PROFILE.size() - 1:
			# Across the profile, turned a quarter: up on the kerb, outwards on the face, down under the belly.
			var step := Vector2(float(PROFILE[p + 1][0]) - float(PROFILE[p][0]), float(PROFILE[p + 1][1]) - float(PROFILE[p][1]))
			var normal := (out * -step.y + Vector3.UP * step.x).normalized()
			_quad(meshes[square][0], from[p], to[p], to[p + 1], from[p + 1], normal, COLOURS[PROFILE[p + 1][2]])
		# The line of light: along most of the edge, gone where the kerb has worn through.
		if _worn(a) > 0.28:
			var lift := Vector3(0.0, 0.156, 0.0)
			_quad(meshes[square][1], a + out_a * 0.22 + lift, b + out_b * 0.22 + lift, b + out_b * 0.36 + lift,
				a + out_a * 0.36 + lift, Vector3.UP, Color.WHITE)


static func _worn(at: Vector3) -> float:
	return 0.5 + 0.5 * sin(at.x * 0.37 + sin(at.z * 0.23) * 2.0) * cos(at.z * 0.41 - at.x * 0.11)


## The profile's points at one point of the edge.
static func _section(at: Vector3, out: Vector3) -> Array[Vector3]:
	var torn := 0.5 + 0.5 * sin(at.x * 1.9 + at.z * 2.7)
	var points: Array[Vector3] = []
	for p in PROFILE.size():
		var down: float = PROFILE[p][1]
		if p >= PROFILE.size() - 2:
			down -= torn * (1.6 if p == PROFILE.size() - 2 else 1.0)
		points.append(at + out * float(PROFILE[p][0]) + Vector3(0.0, down, 0.0))
	return points


## Two flat triangles facing `normal`, whichever way their corners go round.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, colour: Color) -> void:
	var corners := [a, b, c, a, c, d]
	# Godot's front faces go round clockwise: their cross product points away from the viewer.
	if (b - a).cross(c - a).dot(normal) + (c - a).cross(d - a).dot(normal) > 0.0:
		corners = [a, c, b, a, d, c]
	for v: Vector3 in corners:
		st.set_color(colour)
		st.set_normal(normal)
		st.add_vertex(v)
