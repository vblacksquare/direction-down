extends RefCounted
## Client: the ploughland round the landing of the Barren Fields, what is under the feet for the first thirty metres.
## Four fields meet at the threshing floor (barren_fields_more.py makes the floor itself): two stand in stubble and two
## are turned to clods, each ploughed its own way. Between them the ways to the far things run in two ruts, and the
## wind has laid tongues of dust over all of it. None of it is higher than a foot's sole and a half, so nothing here
## stops a walker; only the look is here, the ground of the game is flat under it.

const Drift := preload("barren_fields_drift.gdshader")
## The fields begin where the floor's stones end and reach this far, ragged by some metres.
const FROM := 11.8
const TO := 29.0
const ACROSS := 1.15
const STEP := 0.75
const RIDGE := 0.1
const HALF := 0.34
## The ways keep this much of the ploughing off them.
const PATH := 2.3
## Where the wind comes from, radians.
const WIND := 0.45

const TROUGH := Color(0.082, 0.064, 0.047)
const CREST := Color(0.152, 0.12, 0.081)
const RUT := Color(0.058, 0.046, 0.034)
const LIP := Color(0.18, 0.143, 0.097)
const DUST := Color(0.192, 0.16, 0.108)
const STUB_FOOT := Color(0.12, 0.092, 0.052)
const STUB_TOP := Color(0.385, 0.312, 0.17)
const CLOD := Color(0.078, 0.06, 0.043)


static func build(holder: Node3D, level: Level, ways: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 613
	var earth := SurfaceTool.new()
	earth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stubble: Array[Transform3D] = []
	var clods: Array[Transform3D] = []
	for quarter in 4:
		_field(earth, level, ways, quarter, rng, stubble, clods)
	for way: Array in ways:
		_ruts(earth, level, way, rng)
	var dust := SurfaceTool.new()
	dust.begin(Mesh.PRIMITIVE_TRIANGLES)
	_dust(dust, level, rng)
	var still := _material(0.0)
	var drawn := MeshInstance3D.new()
	drawn.mesh = earth.commit()
	drawn.material_override = still
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(drawn)
	var blown := MeshInstance3D.new()
	blown.mesh = dust.commit()
	var grains := _material(0.0)
	grains.set_shader_parameter("ragged", true)
	blown.material_override = grains
	blown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(blown)
	_many(holder, _tuft_mesh(), _material(0.3), stubble)
	_many(holder, _clod_mesh(), still, clods)
	_stragglers(holder, level, ways, rng)


static func _material(swing: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Drift
	material.set_shader_parameter("swing", swing)
	return material


## Is the spot open ground, away from the ways: nothing is ploughed through a wall or a path.
static func _open(level: Level, ways: Array, p: Vector2, keep: float) -> bool:
	if level.height_at(p.x, p.y) > level.layout.terrain_at(p.x, p.y) + 0.22:
		return false
	for way: Array in ways:
		for k in way.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, way[k], way[k + 1]).distance_to(p) < keep:
				return false
	# Before the first stretch of a way begins, it still comes from the floor.
	for way: Array in ways:
		var start: Vector2 = way[0]
		if Geometry2D.get_closest_point_to_segment(p, Vector2.ZERO, start).distance_to(p) < keep:
			return false
	return true


static func _ground(level: Level, p: Vector2, up: float) -> Vector3:
	return Vector3(p.x, level.layout.terrain_at(p.x, p.y) + up, p.y)


## One of the four fields: furrows along one axis; stubble on the ridges of two, clods on the others.
static func _field(st: SurfaceTool, level: Level, ways: Array, quarter: int, rng: RandomNumberGenerator,
		stubble: Array[Transform3D], clods: Array[Transform3D]) -> void:
	var sx := 1.0 if quarter == 0 or quarter == 3 else -1.0
	var sz := 1.0 if quarter < 2 else -1.0
	var along_x := quarter % 2 == 0
	var reaped := quarter == 0 or quarter == 2
	var across := 1.3
	while across < TO + 3.0:
		var u := 0.4
		var run: Array = []  # [point, ridge height]
		while u < TO + 3.0:
			var wave := (LevelNoise.value(u * 0.11, across * 0.7, 301 + quarter) - 0.5) * 0.7
			var p := Vector2(sx * u, sz * (across + wave)) if along_x else Vector2(sx * (across + wave), sz * u)
			var r := p.length()
			var rim := TO + (LevelNoise.value(p.x * 0.13, p.y * 0.13, 317) - 0.5) * 9.0
			var inner := FROM + (LevelNoise.value(p.x * 0.45, p.y * 0.45, 331) - 0.5) * 2.4
			var whole := LevelNoise.value(u * 0.23, across * 3.1, 311 + quarter) > 0.2
			if whole and r > inner and r < rim and _open(level, ways, p, PATH):
				var h := RIDGE * (0.55 + 0.9 * LevelNoise.value(p.x * 0.31, p.y * 0.31, 307)) * clampf((rim - r) / 4.0, 0.15, 1.0)
				run.append([p, h])
			else:
				_ridge(st, level, run)
				run = []
			u += STEP
		_ridge(st, level, run)
		across += ACROSS * (0.85 + 0.3 * LevelNoise.value(across * 1.9, float(quarter), 329))
	# What stands or lies on them, by the same lines.
	across = 1.3
	while across < TO + 3.0:
		var u := 0.4
		while u < TO + 3.0:
			u += rng.randf_range(0.24, 0.36) if reaped else rng.randf_range(0.45, 0.9)
			var wave := (LevelNoise.value(u * 0.11, across * 0.7, 301 + quarter) - 0.5) * 0.7
			var aside := rng.randf_range(-0.07, 0.07) if reaped else rng.randf_range(-0.5, 0.5)
			var p := (Vector2(sx * u, sz * (across + wave + aside)) if along_x
					else Vector2(sx * (across + wave + aside), sz * u))
			var r := p.length()
			var rim := TO - 1.0 + (LevelNoise.value(p.x * 0.13, p.y * 0.13, 317) - 0.5) * 9.0
			if r < FROM + 0.4 or r > rim or not _open(level, ways, p, PATH):
				continue
			# Whole patches are bare: eaten, blown away, never come up.
			if LevelNoise.value(p.x * 0.19, p.y * 0.19, 341) < (0.33 if reaped else 0.42):
				continue
			var size := rng.randf_range(0.7, 1.3)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.7, 1.25), size))
			var list := stubble if reaped else clods
			list.append(Transform3D(basis, _ground(level, p, RIDGE * (0.55 if reaped else 0.2))))
		across += ACROSS * (0.85 + 0.3 * LevelNoise.value(across * 1.9, float(quarter), 329))


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.y < 0.0:
		n = -n
	for corner: Array in [[a, ca], [b, cb], [c, cc]]:
		st.set_color(corner[1])
		st.set_normal(n)
		st.add_vertex(corner[0])


## A strip from one cross-section to the next: both have as many points, coloured by `colours`.
static func _band(st: SurfaceTool, a: PackedVector3Array, b: PackedVector3Array, colours: PackedColorArray) -> void:
	for k in a.size() - 1:
		_tri(st, a[k], a[k + 1], b[k + 1], colours[k], colours[k + 1], colours[k + 1])
		_tri(st, a[k], b[k + 1], b[k], colours[k], colours[k + 1], colours[k])


## Turned earth: a ridge with a broken back, never the same twice.
static func _ridge(st: SurfaceTool, level: Level, run: Array) -> void:
	if run.size() < 3:
		return
	var colours := PackedColorArray([TROUGH, CREST, CREST.lerp(TROUGH, 0.45), TROUGH])
	var before := PackedVector3Array()
	for k in run.size():
		var p: Vector2 = run[k][0]
		var next: Vector2 = run[mini(k + 1, run.size() - 1)][0]
		var back: Vector2 = run[maxi(k - 1, 0)][0]
		var side := (next - back).normalized().orthogonal()
		var end := 0.1 if k == 0 or k == run.size() - 1 else 1.0
		var h: float = run[k][1] * end
		var lean := (LevelNoise.value(p.x * 1.7, p.y * 1.7, 313) - 0.5) * 0.26
		var wide := HALF * (0.7 + 0.7 * LevelNoise.value(p.x * 0.9, p.y * 0.9, 319))
		var cut := PackedVector3Array([_ground(level, p - side * wide, -0.012), _ground(level, p + side * (lean - 0.07), h),
				_ground(level, p + side * (lean + 0.08), h * (0.35 + 0.6 * LevelNoise.value(p.x * 2.3, p.y * 2.3, 323))),
				_ground(level, p + side * wide, -0.012)])
		if k > 0:
			_band(st, before, cut, colours)
		before = cut


## Two ruts from the floor's edge along a way, their lips thrown up.
static func _ruts(st: SurfaceTool, level: Level, way: Array, rng: RandomNumberGenerator) -> void:
	var start: Vector2 = way[0]
	var points: Array[Vector2] = [start.normalized() * 10.2]
	points.append_array(way)
	var colours := PackedColorArray([TROUGH, LIP, RUT, RUT, LIP, TROUGH])
	var cuts := [[-0.3, -0.012], [-0.19, 0.055], [-0.09, 0.016], [0.09, 0.016], [0.19, 0.055], [0.3, -0.012]]
	var walked := 0.0
	var before: Array = [PackedVector3Array(), PackedVector3Array()]
	var phase := rng.randf() * 100.0
	for k in points.size() - 1:
		var a := points[k]
		var b := points[k + 1]
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, 0.01)
		var u := 0.0
		while u < length and walked < 36.0:
			var p := a + dir * u + dir.orthogonal() * (LevelNoise.value(walked * 0.09, phase, 353) - 0.5) * 1.1
			var fade := clampf((36.0 - walked) / 10.0, 0.0, 1.0)
			var open := level.height_at(p.x, p.y) <= level.layout.terrain_at(p.x, p.y) + 0.22
			for wheel in 2:
				var mid := p + dir.orthogonal() * (0.72 if wheel == 0 else -0.72)
				var cut := PackedVector3Array()
				for c: Array in cuts:
					cut.append(_ground(level, mid + dir.orthogonal() * float(c[0]), float(c[1]) * fade - 0.006 * (1.0 - fade)))
				if open and not before[wheel].is_empty():
					_band(st, before[wheel], cut, colours)
				before[wheel] = cut if open else PackedVector3Array()
			u += 0.65
			walked += 0.65


## Tongues of dust the wind has drawn out, thick at the end it comes from.
static func _dust(st: SurfaceTool, level: Level, rng: RandomNumberGenerator) -> void:
	var down := Vector2.from_angle(WIND)
	var side := down.orthogonal()
	for k in 58:
		# The last of them lie over the floor itself, on the side the wind comes from.
		var p := (Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(6.5, 31.0) if k < 46
				else -down.rotated(rng.randf_range(-1.0, 1.0)) * rng.randf_range(4.5, 11.0))
		var long := rng.randf_range(1.0, 3.2)
		var wide := long * rng.randf_range(0.2, 0.34)
		var high := rng.randf_range(0.045, 0.085)
		if level.height_at(p.x, p.y) > level.layout.terrain_at(p.x, p.y) + 0.22:
			continue
		# Over the floor's stones it lies on their tops.
		var lift := 0.048 * clampf((12.5 - p.length()) / 2.0, 0.0, 1.0)
		var top := _ground(level, p - down * long * 0.35, high + lift)
		# A crown and a rim: between them the dust thins out to grains.
		var crown: Array[Vector3] = []
		var rim: Array[Vector3] = []
		for i in 14:
			var a := TAU * i / 14.0
			var ragged := 1.0 + rng.randf_range(-0.22, 0.22)
			var out := (down * cos(a) * long + side * sin(a) * wide) * ragged
			crown.append(_ground(level, p - down * long * 0.16 + out * 0.55, high * 0.66 + lift))
			rim.append(_ground(level, p + out * 1.15, 0.006 + lift))
		var mid := Color(DUST, 0.82)
		var edge := Color(DUST.lerp(TROUGH, 0.25), 0.04)
		var peak := Color(DUST, 1.0)
		for i in 14:
			var j := (i + 1) % 14
			_tri(st, top, crown[i], crown[j], peak, mid, mid)
			_tri(st, crown[i], rim[i], rim[j], mid, edge, edge)
			_tri(st, crown[i], rim[j], crown[j], mid, edge, mid)


## Stubble: cut stalks of one root, each a thin blade.
static func _tuft_mesh() -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 29
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 8:
		var foot := Vector3(rng.randf_range(-0.07, 0.07), -0.04, rng.randf_range(-0.07, 0.07))
		var head := Vector3(foot.x * 2.0 + rng.randf_range(-0.03, 0.03), rng.randf_range(0.07, 0.17),
				foot.z * 2.0 + rng.randf_range(-0.03, 0.03))
		var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * 0.011
		_tri(st, foot - side, foot + side, head + side * 0.6, STUB_FOOT, STUB_FOOT, STUB_TOP)
		_tri(st, foot - side, head + side * 0.6, head - side * 0.6, STUB_FOOT, STUB_TOP, STUB_TOP)
	return st.commit()


## Lumps the share threw over: a few to one root, none of them a shape one could name.
static func _clod_mesh() -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lump in 3:
		var at := Vector3(rng.randf_range(-0.16, 0.16), 0.0, rng.randf_range(-0.16, 0.16)) if lump > 0 else Vector3.ZERO
		var big := 1.0 if lump == 0 else rng.randf_range(0.4, 0.65)
		var low: Array[Vector3] = []
		var high: Array[Vector3] = []
		for k in 5:
			var a := TAU * k / 5.0 + rng.randf_range(-0.4, 0.4)
			var r := rng.randf_range(0.08, 0.15) * big
			low.append(at + Vector3(cos(a) * r, -0.02, sin(a) * r))
			high.append(at + Vector3(cos(a) * r * 0.62, rng.randf_range(0.035, 0.085) * big, sin(a) * r * 0.62))
		var top := at + Vector3(0.015, 0.07 * big, -0.01)
		for k in 5:
			var j := (k + 1) % 5
			_tri(st, low[k], low[j], high[j], CLOD.darkened(0.3), CLOD.darkened(0.3), CLOD)
			_tri(st, low[k], high[j], high[k], CLOD.darkened(0.3), CLOD, CLOD)
			_tri(st, high[k], high[j], top, CLOD, CLOD, CLOD.lightened(0.1))
	return st.commit()


static func _many(holder: Node3D, mesh: Mesh, material: Material, list: Array[Transform3D]) -> void:
	if list.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = list.size()
	for i in list.size():
		multi.set_instance_transform(i, list[i])
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = multi
	drawn.material_override = material
	drawn.visibility_range_end = 110.0
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(drawn)


## A few stalks of the last sowing nobody cut, knee high, their ears hanging.
static func _straggler_mesh(seed: int) -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ear := STUB_TOP.darkened(0.22)
	for k in 7:
		var foot := Vector3(rng.randf_range(-0.16, 0.16), -0.03, rng.randf_range(-0.16, 0.16))
		var bend := Vector3(rng.randf_range(-0.14, 0.14), 0.0, rng.randf_range(-0.14, 0.14))
		var neck := foot + bend + Vector3(0.0, rng.randf_range(0.36, 0.72), 0.0)
		var head := neck + bend * 0.9 + Vector3(0.0, 0.05, 0.0)
		var tip := head + bend * 0.8 + Vector3(0.0, -0.1, 0.0)
		var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * 0.008
		_tri(st, foot - side, foot + side, neck, STUB_FOOT, STUB_FOOT, STUB_TOP)
		_tri(st, neck - side * 0.6, neck + side * 0.6, head, STUB_TOP, STUB_TOP, STUB_TOP)
		_tri(st, neck, head + side * 1.7, tip, STUB_TOP, ear, ear)
		_tri(st, neck, head - side * 1.7, tip, STUB_TOP, ear, ear)
	return st.commit()


## Bunches of them here and there at the floor's edge and in the fields: taller than the stubble, and they stir.
static func _stragglers(holder: Node3D, level: Level, ways: Array, rng: RandomNumberGenerator) -> void:
	var lists: Array = [[] as Array[Transform3D], [] as Array[Transform3D]]
	for bunch in 18:
		var p := Vector2.from_angle(TAU * (bunch + rng.randf_range(-0.3, 0.3)) / 18.0) * rng.randf_range(11.0, 25.0)
		if not _open(level, ways, p, 1.6):
			continue
		for k in rng.randi_range(3, 8):
			var q := p + Vector2(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.6, 0.6))
			var size := rng.randf_range(0.7, 1.25)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size, size))
			(lists[rng.randi() % 2] as Array[Transform3D]).append(Transform3D(basis, _ground(level, q, 0.0)))
	var material := _material(0.9)
	for i in lists.size():
		_many(holder, _straggler_mesh(51 + i), material, lists[i])
