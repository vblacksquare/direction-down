extends RefCounted
## The fallen roof over a hole of the Hollow to the sky: a ragged tube of rock from where it meets the vault up to the
## sky, with slabs broken half off it. It is drawn by hollow_shapes.gd and stood against by everybody: a body that
## climbs or flies meets the rock it sees and does not get over the top of the shaft into the rock behind the vault.
##
## Pure and part of the level (hollow_plan.gd): the server and every client make the same triangles.

## How high above the floor the broken rock of a hole goes.
const HEIGHT := 58.0
## How high above the floor the shaft is closed. Nobody sees the lid: it only stops who would climb out over the rim.
const LID := 48.0
## How far up into the rock of the vault the tube starts, so that nothing slips between the two.
const SEAL := 2.0
const AROUND := 40
const SALT := 0x43484D4E


## The triangles of the broken rock of one hole, three points each. `index` tells the two holes apart.
static func rock(layout: LevelGenerator.Layout, middle: Vector2, radius: float, floor_y: float,
		index: int) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = SALT + index
	## [radius beyond the hole's, height above the floor (NAN: by the vault there)].
	var rings: Array = [[6.5, NAN], [3.0, NAN], [0.4, NAN], [-1.4, 27.0], [-1.0, 31.0], [-1.3, 39.0], [-0.7, 43.0],
		[-0.9, 52.0], [1.2, HEIGHT]]
	var points: Array[PackedVector3Array] = []
	var seed_of := rng.randi() % 100000
	for k in rings.size():
		var ring := PackedVector3Array()
		for i in AROUND:
			# Twisted a little from ring to ring, and broken in two sizes, so that it reads as no stair.
			var a := TAU * (i + (LevelNoise.value(i * 0.7, k * 1.9, seed_of + 5) - 0.5) * 1.3) / AROUND
			var dir := Vector2.from_angle(a)
			var rough := LevelNoise.value(i * 0.55, k * 1.3, seed_of) - 0.5
			var fine := LevelNoise.value(i * 1.7, k * 2.9, seed_of + 7) - 0.5
			var r := radius + float(rings[k][0]) + rough * (3.8 if k > 1 else 3.2) + fine * 1.6
			var at := middle + dir * r
			var y := floor_y + float(rings[k][1])
			if is_nan(y):
				var over := layout.vault_at(at.x, at.y)
				y = floor_y + 24.0 if is_inf(over) else over - 0.5
				if k == 0:
					# Out of sight, up in the rock.
					y = floor_y + LID if is_inf(over) else over + SEAL
				elif k == 2:
					# The inner lip hangs a little clear of the vault: a broken edge.
					y = minf(y, floor_y + 30.0) - 1.0 - 2.5 * LevelNoise.value(i * 0.4, 9.0, seed_of)
				else:
					y = minf(y, floor_y + 30.0)
			elif k == rings.size() - 1:
				y += (LevelNoise.value(i * 0.33, 3.0, seed_of) - 0.5) * 9.0
			else:
				y += (LevelNoise.value(i * 0.45, k * 2.1, seed_of + 3) - 0.5) * 7.0
			ring.append(Vector3(at.x, y, at.y))
		points.append(ring)
	var out := PackedVector3Array()
	for k in rings.size() - 1:
		for i in AROUND:
			var j := (i + 1) % AROUND
			out.append_array([points[k][i], points[k][j], points[k + 1][j], points[k][i], points[k + 1][j],
				points[k + 1][i]])
	# Slabs of the roof broken half off, leaning into the hole.
	for i in 34:
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0.0, sin(a))
		var high := floor_y + rng.randf_range(16.0, LID - 3.0)
		var far := radius - 0.3 + (1.5 if high < floor_y + 26.0 else 0.0)
		var at := Vector3(middle.x, high, middle.y) + dir * far
		# Below the lip it would hang in the open air of the hall.
		var lip := layout.vault_at(at.x, at.z)
		if not is_inf(lip):
			at.y = maxf(at.y, minf(lip + 1.0, floor_y + 33.0))
		var size := Vector3(rng.randf_range(1.4, 3.6), rng.randf_range(0.7, 2.4), rng.randf_range(2.0, 5.2))
		var turn := Basis(Vector3.UP, atan2(dir.x, dir.z) + rng.randf_range(-0.5, 0.5)) \
			* Basis(Vector3.RIGHT, rng.randf_range(0.2, 1.0)) * Basis(Vector3.BACK, rng.randf_range(-0.5, 0.5))
		_lump(out, Transform3D(turn, at), size * 0.5, rng)
	# What is left of the roof at the very rim: broken teeth of rock against the sky.
	for i in 11:
		var a := TAU * i / 11.0 + rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var at := Vector3(middle.x, floor_y + HEIGHT - rng.randf_range(1.0, 8.0), middle.y) + dir * (radius + 0.4)
		var turn := Basis(Vector3.UP, atan2(dir.x, dir.z) + rng.randf_range(-0.4, 0.4)) \
			* Basis(Vector3.RIGHT, rng.randf_range(-0.1, 0.6))
		_lump(out, Transform3D(turn, at), Vector3(rng.randf_range(0.8, 2.2), rng.randf_range(0.5, 1.6),
			rng.randf_range(1.8, 4.2)), rng)
	return out


## The flat that closes the shaft, wider than the tube is there.
static func lid(middle: Vector2, radius: float, floor_y: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var centre := Vector3(middle.x, floor_y + LID, middle.y)
	for i in AROUND:
		var a := Vector2.from_angle(TAU * i / AROUND) * (radius + 8.0)
		var b := Vector2.from_angle(TAU * (i + 1) / AROUND) * (radius + 8.0)
		out.append_array([centre, centre + Vector3(a.x, 0.0, a.y), centre + Vector3(b.x, 0.0, b.y)])
	return out


## A rough block: a box with every corner knocked about.
static func _lump(out: PackedVector3Array, place: Transform3D, half: Vector3, rng: RandomNumberGenerator) -> void:
	var c: Array[Vector3] = []
	for i in 8:
		var corner := Vector3(half.x if i & 1 else -half.x, half.y if i & 2 else -half.y, half.z if i & 4 else -half.z)
		c.append(place * (corner * Vector3(rng.randf_range(0.45, 1.1), rng.randf_range(0.45, 1.1), rng.randf_range(0.6, 1.1))))
	for q: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		out.append_array([c[q[0]], c[q[1]], c[q[2]], c[q[0]], c[q[2]], c[q[3]]])
