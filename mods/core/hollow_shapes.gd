extends RefCounted
## What of the Hollow (hollow_look.gd) is built as the level is, and only for the eyes: the broken rock of the two
## holes to the sky with the daylight falling through them, the great roots that run from the mouth down to the boss's
## hall and show the way, and the drag marks in the ancients' quarry. Client only.

const VEIN := "res://mods/core/hollow_vein.gdshader"
const SHAFT := "res://mods/core/hollow_shaft.gdshader"
## Daylight under a hole to the sky.
const DAY := Color(0.76, 0.84, 0.95)
## How high above the floor the broken rock of a hole goes.
const CHIMNEY := 58.0


## Everything, as children of `level`. `rock` is the cave's bare stone, `bark` the root's colour. Returns the material
## of the roots' light, for the beat.
static func build(level: Level, rock: Material, mod_dir: String) -> ShaderMaterial:
	var notes := level.layout.notes
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# The broken roof stays dry in every mood: wet, its great flat faces shine like glass.
	var dry := rock.duplicate() as ShaderMaterial
	dry.set_shader_parameter("wet", 0.0)
	for hole: Array in notes.get("holes", []):
		var middle: Vector2 = hole[0]
		_chimney(level, dry, middle, float(hole[1]), float(hole[2]), rng)
		_daylight(level, middle, float(hole[1]), float(hole[2]))
	var light := ShaderMaterial.new()
	light.shader = load(VEIN)
	var bark := _bark()
	var routes: Array = notes.get("routes", [])
	for i in routes.size():
		_trunk(level, routes[i], bark, light, 1.0 if i == 0 else -1.0, rng)
	_drag_marks(level, mod_dir, rng)
	return light


## The fallen roof: a ragged tube of rock that hangs inside the hole, from where it meets the vault up to the sky, with
## slabs broken half off it. It hides the steps of the height field behind it.
static func _chimney(level: Level, rock: Material, middle: Vector2, radius: float, floor_y: float,
		rng: RandomNumberGenerator) -> void:
	const AROUND := 40
	## [radius beyond the hole's, height above the floor (NAN: just under the vault there)].
	var rings: Array = [[6.5, NAN], [3.0, NAN], [0.4, NAN], [-1.4, 27.0], [-1.0, 31.0], [-1.3, 39.0], [-0.7, 43.0],
		[-0.9, 52.0], [1.2, CHIMNEY]]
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
				var over := level.layout.vault_at(at.x, at.y)
				y = floor_y + 24.0 if is_inf(over) else minf(over - 0.5, floor_y + 30.0)
				# The inner lip hangs a little clear of the vault: a broken edge.
				if k == 2:
					y -= 1.0 + 2.5 * LevelNoise.value(i * 0.4, 9.0, seed_of)
			elif k == rings.size() - 1:
				y += (LevelNoise.value(i * 0.33, 3.0, seed_of) - 0.5) * 9.0
			else:
				y += (LevelNoise.value(i * 0.45, k * 2.1, seed_of + 3) - 0.5) * 7.0
			ring.append(Vector3(at.x, y, at.y))
		points.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in rings.size() - 1:
		for i in AROUND:
			var j := (i + 1) % AROUND
			_face(st, points[k][i], points[k][j], points[k + 1][j])
			_face(st, points[k][i], points[k + 1][j], points[k + 1][i])
	# Slabs of the roof broken half off, leaning into the hole.
	for i in 34:
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0.0, sin(a))
		var high := floor_y + rng.randf_range(16.0, 48.0)
		var far := radius - 0.3 + (1.5 if high < floor_y + 26.0 else 0.0)
		var at := Vector3(middle.x, high, middle.y) + dir * far
		# Below the lip it would hang in the open air of the hall.
		var lip := level.layout.vault_at(at.x, at.z)
		if not is_inf(lip):
			at.y = maxf(at.y, minf(lip + 1.0, floor_y + 33.0))
		var size := Vector3(rng.randf_range(1.4, 3.6), rng.randf_range(0.7, 2.4), rng.randf_range(2.0, 5.2))
		var turn := Basis(Vector3.UP, atan2(dir.x, dir.z) + rng.randf_range(-0.5, 0.5)) \
			* Basis(Vector3.RIGHT, rng.randf_range(0.2, 1.0)) * Basis(Vector3.BACK, rng.randf_range(-0.5, 0.5))
		_lump(st, Transform3D(turn, at), size * 0.5, rng)
	# What is left of the roof at the very rim: broken teeth of rock against the sky.
	for i in 11:
		var a := TAU * i / 11.0 + rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var at := Vector3(middle.x, floor_y + CHIMNEY - rng.randf_range(1.0, 8.0), middle.y) + dir * (radius + 0.4)
		var turn := Basis(Vector3.UP, atan2(dir.x, dir.z) + rng.randf_range(-0.4, 0.4)) \
			* Basis(Vector3.RIGHT, rng.randf_range(-0.1, 0.6))
		_lump(st, Transform3D(turn, at), Vector3(rng.randf_range(0.8, 2.2), rng.randf_range(0.5, 1.6),
			rng.randf_range(1.8, 4.2)), rng)
	_add_mesh(level, st, rock)
	_hanging_roots(level, middle, radius, floor_y, rng)


## Roots the fall tore, hanging from the lip of a hole into the light.
static func _hanging_roots(level: Level, middle: Vector2, radius: float, floor_y: float,
		rng: RandomNumberGenerator) -> void:
	var bark := _bark()
	for i in 14:
		var a := TAU * i / 14.0 + rng.randf_range(-0.2, 0.2)
		var at := middle + Vector2.from_angle(a) * (radius + rng.randf_range(-0.4, 1.4))
		var over := level.layout.vault_at(at.x, at.y)
		var top := floor_y + 24.0 if is_inf(over) else minf(over + 1.0, floor_y + 30.0)
		var long := rng.randf_range(3.0, 11.0)
		var thick := rng.randf_range(0.1, 0.34)
		var run: Array = []
		for k in 6:
			var t := k / 5.0
			var sway := Vector2.from_angle(a + PI) * t * t * rng.randf_range(0.6, 1.8)
			run.append([Vector3(at.x + sway.x + rng.randf_range(-0.25, 0.25), top - long * t,
				at.y + sway.y + rng.randf_range(-0.25, 0.25)), thick * (1.0 - 0.85 * t), 0.0])
		_tube(level, run, bark, 5, 1.0, 0.0)


## A flat-shaded triangle.
static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)


## A rough block: a box with every corner knocked about.
static func _lump(st: SurfaceTool, place: Transform3D, half: Vector3, rng: RandomNumberGenerator) -> void:
	var c: Array[Vector3] = []
	for i in 8:
		var corner := Vector3(half.x if i & 1 else -half.x, half.y if i & 2 else -half.y, half.z if i & 4 else -half.z)
		c.append(place * (corner * Vector3(rng.randf_range(0.45, 1.1), rng.randf_range(0.45, 1.1), rng.randf_range(0.6, 1.1))))
	for q: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		_face(st, c[q[0]], c[q[1]], c[q[2]])
		_face(st, c[q[0]], c[q[2]], c[q[3]])


static func _add_mesh(level: Level, st: SurfaceTool, material: Material) -> MeshInstance3D:
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level.add_child(mi)
	return mi


## The cold day that falls through a hole: a broad soft light on the floor, a wash on the broken rock above, the shaft
## of it in the dusty air and the dust itself.
static func _daylight(level: Level, middle: Vector2, radius: float, floor_y: float) -> void:
	var fall := SpotLight3D.new()
	fall.position = Vector3(middle.x, floor_y + 42.0, middle.y)
	fall.rotation.x = -PI * 0.5
	fall.spot_range = 60.0
	fall.spot_angle = rad_to_deg(atan((radius + 6.0) / 42.0))
	fall.spot_attenuation = 0.3
	fall.spot_angle_attenuation = 1.3
	fall.light_color = DAY
	fall.light_energy = 2.4
	fall.shadow_enabled = false
	level.add_child(fall)
	var wash := OmniLight3D.new()
	wash.position = Vector3(middle.x, floor_y + 36.0, middle.y)
	wash.omni_range = 34.0
	wash.omni_attenuation = 0.8
	wash.light_color = DAY
	wash.light_energy = 1.6
	wash.shadow_enabled = false
	level.add_child(wash)
	var material := ShaderMaterial.new()
	material.shader = load(SHAFT)
	material.set_shader_parameter("tint", DAY)
	for part: Array in [[0.5, 0.8, 0.07], [0.3, 0.5, 0.06]]:
		var cone := CylinderMesh.new()
		cone.top_radius = radius * float(part[0])
		cone.bottom_radius = radius * float(part[1])
		cone.height = 46.0
		cone.radial_segments = 32
		cone.rings = 6
		cone.cap_top = false
		cone.cap_bottom = false
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		var own := material.duplicate() as ShaderMaterial
		own.set_shader_parameter("strength", float(part[2]))
		mi.material_override = own
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(middle.x, floor_y + 23.0, middle.y)
		level.add_child(mi)
	var dust := CPUParticles3D.new()
	dust.amount = 90
	dust.lifetime = 14.0
	dust.preprocess = 14.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(radius * 0.45, 9.0, radius * 0.45)
	dust.position = Vector3(middle.x, floor_y + 11.0, middle.y)
	dust.direction = Vector3.DOWN
	dust.spread = 30.0
	dust.gravity = Vector3.ZERO
	dust.initial_velocity_min = 0.08
	dust.initial_velocity_max = 0.3
	var speck := QuadMesh.new()
	speck.size = Vector2(0.06, 0.06)
	var pale := StandardMaterial3D.new()
	pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pale.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pale.albedo_color = Color(DAY, 0.4)
	pale.albedo_texture = _soft_dot()
	# A mote at the lens would be a square the size of a hand.
	pale.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	pale.distance_fade_min_distance = 2.0
	pale.distance_fade_max_distance = 6.0
	speck.material = pale
	dust.mesh = speck
	level.add_child(dust)


static func _soft_dot() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var dot := GradientTexture2D.new()
	dot.gradient = fade
	dot.width = 16
	dot.height = 16
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	return dot


static func _bark() -> StandardMaterial3D:
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.2, 0.155, 0.135)
	bark.roughness = 0.9
	bark.cull_mode = BaseMaterial3D.CULL_DISABLED
	return bark


## A great root along a way through the cave, up where wall turns into vault, thicker the deeper it goes, its light
## running down it towards the boss's hall.
static func _trunk(level: Level, line: PackedVector2Array, bark: Material, light: Material, side: float,
		rng: RandomNumberGenerator) -> void:
	var whole := 0.0
	for i in line.size() - 1:
		whole += line[i].distance_to(line[i + 1])
	var runs: Array = [[]]
	var done := 0.0
	for i in line.size() - 1:
		var from := line[i]
		var span := line[i + 1] - from
		var length := span.length()
		var way := span / maxf(length, 0.01)
		var across := way.orthogonal() * side
		var steps := ceili(length / 1.5)
		for s in steps:
			var along := done + length * s / steps
			var share := along / whole
			var off := 3.4 + sin(along * 0.11) * 2.2 + sin(along * 0.29 + 1.7) * 0.9
			var at := from + way * (length * s / steps) + across * off
			var over := level.layout.vault_at(at.x, at.y)
			var ground := level.layout.terrain_at(at.x, at.y)
			# Where the roof is open to the sky or so high that the root would be lost, it is broken off.
			if is_inf(over) or over - ground > 34.0 or over - ground < 4.0:
				if not runs[-1].is_empty():
					runs.append([])
				continue
			var thick := lerpf(0.32, 0.95, share) * (1.0 + 0.16 * sin(along * 0.73) + 0.1 * sin(along * 1.9))
			runs[-1].append([Vector3(at.x, over - thick * 0.45, at.y), thick, along])
		done += length
	for run: Array in runs:
		if run.size() < 3:
			continue
		_tube(level, run, bark, 7, 1.0, 0.0)
		# The thread of light lies along its underside.
		_tube(level, run, light, 4, 0.1, 0.96)
		# Lesser roots that leave it and go up into the stone.
		for i in range(4, run.size() - 4, 7):
			var at: Vector3 = run[i][0]
			var end := at + Vector3(rng.randf_range(-4.0, 4.0), 0.0, rng.randf_range(-4.0, 4.0))
			var over := level.layout.vault_at(end.x, end.z)
			if is_inf(over) or over > at.y + 14.0:
				continue
			end.y = over + 0.3
			var bend := at.lerp(end, 0.5) + Vector3(rng.randf_range(-1.0, 1.0), -rng.randf_range(0.2, 1.2), 0.0)
			_tube(level, [[at, float(run[i][1]) * 0.6, 0.0], [bend, float(run[i][1]) * 0.36, 0.0], [end, 0.06, 0.0]], bark, 5,
				1.0, 0.0)


## A tube along `run`, [[middle, radius, metres along], ...]; `scale` of the radius, hung `low` of the radius down.
static func _tube(level: Level, run: Array, material: Material, sides: int, scale: float, low: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for i in run.size():
		var here: Vector3 = run[i][0]
		var next: Vector3 = run[mini(i + 1, run.size() - 1)][0]
		var last: Vector3 = run[maxi(i - 1, 0)][0]
		var way := (next - last).normalized()
		var out := way.cross(Vector3.UP).normalized()
		if out == Vector3.ZERO:
			out = Vector3.RIGHT
		var up := out.cross(way).normalized()
		var r: float = run[i][1]
		var middle := here + Vector3(0.0, -r * low, 0.0)
		var ring := PackedVector3Array()
		for k in sides:
			var a := TAU * k / sides
			ring.append(middle + (out * cos(a) + up * sin(a)) * r * scale)
		rings.append(ring)
	for i in run.size() - 1:
		for k in sides:
			var j := (k + 1) % sides
			for v: Array in [[i, k], [i, j], [i + 1, j], [i, k], [i + 1, j], [i + 1, k]]:
				var p := rings[v[0]][v[1]]
				var middle: Vector3 = run[v[0]][0] + Vector3(0.0, -float(run[v[0]][1]) * low, 0.0)
				st.set_uv(Vector2(float(run[v[0]][2]), float(v[1]) / sides))
				st.set_normal((p - middle).normalized())
				st.add_vertex(p)
	_add_mesh(level, st, material)


## In the quarry, the grooves left where blocks were hauled from the face to the winch.
static func _drag_marks(level: Level, mod_dir: String, rng: RandomNumberGenerator) -> void:
	var winch := Vector3.INF
	for pl: Dictionary in level.layout.placements:
		if pl.id == "hw_winch":
			winch = pl.center
	if winch == Vector3.INF:
		return
	var marks := ModFiles.texture(mod_dir.path_join("level/hollow/cave/drag.png"))
	var done := 0
	for pl: Dictionary in level.layout.placements:
		if done >= 7 or not pl.id in ["hw_cut_a", "hw_cut_b", "hw_woodpile"]:
			continue
		var span := Vector2(pl.center.x - winch.x, pl.center.z - winch.z)
		var length := span.length()
		if length < 9.0 or length > 34.0:
			continue
		done += 1
		var middle := Vector2(winch.x, winch.z) + span * 0.5
		var decal := Decal.new()
		decal.texture_albedo = marks
		decal.size = Vector3(length - 5.0, 5.0, rng.randf_range(2.2, 3.0))
		decal.position = Vector3(middle.x, level.height_at(middle.x, middle.y), middle.y)
		decal.rotation.y = -span.angle()
		decal.upper_fade = 0.1
		decal.lower_fade = 0.1
		level.add_child(decal)
