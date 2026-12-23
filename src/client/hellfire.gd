class_name Hellfire
extends Node3D
## Client, looks only: the planet burning after the ship's shot (Evacuation, EvacuationView). Made of things with a
## shape: a quad over the screen that chars the land and fills the sky with smoke (hellfire.gdshader), a wall of flame
## tongues that runs with the front and the fires it leaves (hellfire_flames), columns of smoke (hellfire_smoke), the
## ring of dust the shot throws out and the smoke at its foot (hellfire_soft), sparks and ash in the air
## (hellfire_embers). The level's own fog and light turn with it (Level.show_burning, air()). The colours and pictures
## are LOOK, which a mod changes with the hook "finale.look".

## The quad over the screen: over the void fog, under the shot (OrbitalSight). The flames and smoke are drawn over it.
const PRIORITY := VoidFog.PRIORITY + 3
const SHAPES_PRIORITY := PRIORITY + 1
## The soft smoke of the shot is drawn over its beam (OrbitalSight draws it at PRIORITY + 2).
const SOFT_PRIORITY := PRIORITY + 3
## Clumps of flame in each row of the wall at the front, the usual way and with the volumetric fog switched off in the
## settings; the second number of every pair below is for that too.
const WALL := [340, 190]
const WALL_ROWS := [2, 1]
## Patches of standing fire, each of a few clumps.
const PATCHES := [430, 190]
## Columns of smoke, and the puffs of each.
const COLUMNS := [22, 11]
const PUFFS := [32, 18]
## Puffs in the ring of dust.
const WAVE := [420, 200]
## Puffs of the smoke at the shot's foot, sliding down the beam and rolling out over the ground.
const FOOT := [260, 130]
## Sparks and flakes of ash about the camera with the "particle amount" setting at its most.
const EMBERS := 2600
## Patches and columns are no nearer to the centre than this and no further out than this, metres.
const PATCHES_FROM := 13.0
const PATCHES_TO := 560.0
const COLUMNS_FROM := 95.0
const COLUMNS_TO := 470.0
## Great fires far out over the land past the map, a shape against the glow wherever one looks.
const BEYOND := [150, 80]
const BEYOND_FROM := 420.0
const BEYOND_TO := 950.0
## Past this, metres from the centre, a clump is drawn with fewer triangles and no outline.
const FAR_FROM := 190.0
## The fires are kept in this many wedges round the centre, so that what is behind one is not drawn.
const WEDGES := 8
## The picture of the light the fires throw on the ground: pixels a side, metres from the centre to its edge.
const GLOW_SIZE := 320
const GLOW_HALF := 600.0
## The ground's lowest points are looked for this far apart, metres.
const GROUND_SAMPLE := 8.0
## How long the air takes to turn after the shot, seconds.
const TURN_TIME := 1.6

## The keys of LOOK that are pictures -> the uniform each goes to.
const PICTURES := {"noise": "noise_tex", "cracks": "crack_tex"}

## The pictures (made by tools/blender/fire_textures.py) and the colours; every key but "noise", "cracks" and
## "light_color" is a uniform of the shaders.
const LOOK := {
	"noise": "res://mods/core/textures/fire_noise.png",
	"cracks": "res://mods/core/textures/fire_cracks.png",
	"char_color": Color(0.165, 0.125, 0.135),
	"ash_color": Color(0.39, 0.31, 0.31),
	"ember_color": Color(1.0, 0.55, 0.16),
	"ember_deep": Color(0.54, 0.09, 0.03),
	"flame_core": Color(1.0, 0.56, 0.07),
	"flame_color": Color(0.93, 0.27, 0.025),
	"flame_edge": Color(0.5, 0.045, 0.035),
	"outline_color": Color(0.1, 0.012, 0.02),
	"smoke_color": Color(0.16, 0.105, 0.12),
	"sky_color": Color(0.28, 0.18, 0.23),
	"zenith_color": Color(0.23, 0.22, 0.32),
	"horizon_color": Color(0.4, 0.13, 0.085),
	"dust_color": Color(0.55, 0.4, 0.34),
	"light_color": Color(1.0, 0.5, 0.3),
}

var _look := LOOK.duplicate()
var _ground: ShaderMaterial
var _wall_material: ShaderMaterial
var _fires_material: ShaderMaterial
var _far_material: ShaderMaterial
var _smoke_material: ShaderMaterial
var _wave_material: ShaderMaterial
var _foot_material: ShaderMaterial
var _air: ShaderMaterial
var _materials: Array[ShaderMaterial] = []
var _wall: MultiMeshInstance3D
var _wave: MultiMeshInstance3D
var _foot: MultiMeshInstance3D
var _columns: MultiMeshInstance3D
var _embers: MultiMeshInstance3D
## One for every wedge: the near fires, then the far ones.
var _fires: Array[MultiMeshInstance3D] = []
## The level's ground, func(x, z), and how far from the middle it reaches.
var _height := Callable()
var _half := 0.0
## The height the land past the generated world is drawn at.
var _plain := 0.0
## What the fires, columns and rings were placed for: the centre and whether the settings ask for less.
var _placed_at := Vector3.INF
var _placed_low := false
var _turned := 0.0


func _init() -> void:
	if Hooks.has_handlers("finale.look"):
		_look = Hooks.emit("finale.look", {"part": "fire", "look": _look}).look
	_ground = _material(preload("res://src/client/hellfire.gdshader"), PRIORITY)
	var flames := preload("res://src/client/hellfire_flames.gdshader")
	var outline := preload("res://src/client/hellfire_outline.gdshader")
	_wall_material = _material(flames, SHAPES_PRIORITY, {"moving": true}, _material(outline, SHAPES_PRIORITY, {"moving": true}))
	_fires_material = _material(flames, SHAPES_PRIORITY, {}, _material(outline, SHAPES_PRIORITY))
	_far_material = _material(flames, SHAPES_PRIORITY)
	var smoke := preload("res://src/client/hellfire_smoke.gdshader")
	var soft := preload("res://src/client/hellfire_soft.gdshader")
	_smoke_material = _material(smoke, SHAPES_PRIORITY)
	_wave_material = _material(soft, SOFT_PRIORITY, {"wave": true})
	_foot_material = _material(soft, SOFT_PRIORITY)
	_air = _material(preload("res://src/client/hellfire_embers.gdshader"), SHAPES_PRIORITY)

	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var screen := MeshInstance3D.new()
	screen.mesh = quad
	screen.material_override = _ground
	# The shader puts it before the camera: always in view.
	screen.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	_add(screen)

	_wall = _crowd(_clump(5, 3), _wall_material, true)
	for far in 2:
		for i in WEDGES:
			_fires.append(_crowd(_clump(4, 2) if far else _clump(5, 3), _far_material if far else _fires_material, true))
	var puff := _puff()
	_columns = _crowd(puff, _smoke_material, true)
	_wave = _crowd(puff, _wave_material, true)
	_foot = _crowd(puff, _foot_material, true)
	# The wall, the columns, the ring and the foot move in their shaders: never culled by where they were put.
	for moved: MultiMeshInstance3D in [_wall, _columns, _wave, _foot]:
		moved.custom_aabb = screen.custom_aabb
	var spark := QuadMesh.new()
	spark.size = Vector2.ONE
	_embers = _crowd(spark, _air, false)
	_embers.custom_aabb = screen.custom_aabb
	visible = false


## Takes the level's ground: `height` is func(x, z) of the world, `half` how far from the middle it reaches, metres.
func settle(height: Callable, half: float) -> void:
	_height = height
	_half = half
	_placed_at = Vector3.INF
	_turned = 0.0
	var low := INF
	var steps := ceili((half - 1.0) * 2.0 / GROUND_SAMPLE)
	for i in steps + 1:
		for j in steps + 1:
			low = minf(low, float(height.call(lerpf(1.0 - half, half - 1.0, float(i) / steps),
				lerpf(1.0 - half, half - 1.0, float(j) / steps))))
	_plain = low - 1.0
	_ground.set_shader_parameter("plain_height", _plain)


## The land burns out to `front` metres from `center` (the server's circle; what is seen is ragged, and later runs on
## to the horizon), `since` seconds after the shot; speed: how fast that circle widens, m/s.
func show_fire(center: Vector3, front: float, since: float, speed: float) -> void:
	visible = since >= 0.0
	_turned = smoothstep(0.0, TURN_TIME, since) if visible else 0.0
	if not visible:
		return
	var low: bool = not Settings.values.volumetric_fog
	if _placed_at != center or _placed_low != low:
		_place(center, maxf(speed, 1.0), low)
	_count_embers(Graphics.particles(EMBERS))
	var shot := OrbitalSight.shot_share(since)
	for m in _materials:
		m.set_shader_parameter("shot", shot)
		m.set_shader_parameter("center", center)
		m.set_shader_parameter("front", front)
		m.set_shader_parameter("since", since)
		m.set_shader_parameter("speed", speed)


## How the level's own air is to look now (Level.show_burning): {"amount": 0 to 1, "haze": Color, "light": Color}.
func air() -> Dictionary:
	return {"amount": _turned, "haze": _look.horizon_color, "light": _look.light_color}


## One of each, a hundredth of a metre wide, at the node's own place: the loading draws them once (EffectWarmup), so
## that their pipelines are not built as the shot lands.
func warm() -> void:
	for crowd: MultiMeshInstance3D in [_wall, _columns, _wave, _foot, _embers] + _fires:
		var mm := crowd.multimesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.01), Vector3.ZERO))
		if mm.use_custom_data:
			mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 0.0))
	show()


func _material(shader: Shader, priority: int, values: Dictionary = {}, next: ShaderMaterial = null) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = priority
	m.next_pass = next
	for key: String in _look:
		if not PICTURES.has(key):
			m.set_shader_parameter(key, _look[key])
			continue
		var picture := ModFiles.texture(str(_look[key]))
		if picture == null:
			push_warning("[finale] no picture %s" % _look[key])
		m.set_shader_parameter(PICTURES[key], picture)
	for key: String in values:
		m.set_shader_parameter(key, values[key])
	# The terrain under the flames.
	GroundBlend.register(m)
	_materials.append(m)
	return m


func _add(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _crowd(mesh: Mesh, material: ShaderMaterial, custom: bool) -> MultiMeshInstance3D:
	var crowd := MultiMeshInstance3D.new()
	crowd.multimesh = MultiMesh.new()
	crowd.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	crowd.multimesh.use_custom_data = custom
	crowd.multimesh.mesh = mesh
	crowd.material_override = material
	_add(crowd)
	return crowd


func _count_embers(count: int) -> void:
	var mm := _embers.multimesh
	if mm.instance_count == count:
		return
	mm.instance_count = count
	# The shader places every one by its number: the transforms only have to be there.
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)


## Puts the wall, the patches of fire, the columns and the ring round `center`, the same for the same centre.
func _place(center: Vector3, speed: float, low: bool) -> void:
	_placed_at = center
	_placed_low = low
	var way := 1 if low else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(center.x), roundi(center.z)))
	_place_wall(WALL[way], WALL_ROWS[way], rng)
	_place_fires(center, PATCHES[way], BEYOND[way], rng)
	_place_columns(center, speed, COLUMNS[way], PUFFS[way], rng)
	_place_wave(WAVE[way], rng)
	_place_foot(FOOT[way], rng)


func _place_wall(count: int, rows: int, rng: RandomNumberGenerator) -> void:
	var mm := _wall.multimesh
	mm.instance_count = count * rows
	_wall_material.set_shader_parameter("ring_count", count)
	(_wall_material.next_pass as ShaderMaterial).set_shader_parameter("ring_count", count)
	for row in rows:
		for i in count:
			var n := row * count + i
			mm.set_instance_transform(n, Transform3D.IDENTITY)
			mm.set_instance_custom_data(n, Color((i + 0.5 * row + rng.randf_range(-0.3, 0.3)) * TAU / count,
				row, rng.randf(), 0.0))


func _place_fires(center: Vector3, count: int, beyond: int, rng: RandomNumberGenerator) -> void:
	var lists: Array = []
	for i in _fires.size():
		lists.append([])
	var glow := PackedFloat32Array()
	glow.resize(GLOW_SIZE * GLOW_SIZE)
	var turn := rng.randf() * TAU
	for i in count:
		# The golden angle spreads them round; the first are the nearest, and they lie closer together there.
		var dist := lerpf(PATCHES_FROM, PATCHES_TO, pow((i + rng.randf()) / count, 0.72))
		var angle := turn + i * 2.39996 + rng.randf_range(-0.4, 0.4)
		var at := Vector2(center.x, center.z) + Vector2.from_angle(angle) * dist
		if maxf(absf(at.x), absf(at.y)) > _half - 3.0:
			continue
		# Now and then a great fire, taller than the rest.
		var great := rng.randf() < 0.11 and dist > 40.0
		var clumps := rng.randi_range(5, 9) if great else rng.randi_range(2, 6)
		var reach := rng.randf_range(2.0, 6.0) * (2.0 if great else 1.0)
		var list: Array = lists[(WEDGES if dist > FAR_FROM else 0)
			+ int(fposmod(angle, TAU) / TAU * WEDGES) % WEDGES]
		var strength := 0.0
		for j in clumps:
			var p := at + Vector2.from_angle(rng.randf() * TAU) * reach * sqrt(rng.randf())
			var wide := rng.randf_range(1.5, 3.6) * (2.0 if great else 1.0)
			var tall := wide * rng.randf_range(2.0, 3.3)
			var y := float(_height.call(p.x, p.y)) if _height.is_valid() else center.y
			list.append([Transform3D(Basis.from_scale(Vector3(wide, tall, wide)), Vector3(p.x, y - 0.15, p.y)),
				Color(rng.randf(), rng.randf_range(0.25, 1.0) if j > 0 else rng.randf_range(0.7, 1.0), 0.0, 0.0)])
			strength += wide * tall
		_light_up(glow, at - Vector2(center.x, center.z), reach * 2.4 + 7.0, clampf(strength / 90.0, 0.3, 1.0))
	for i in beyond:
		var angle := turn + i * 2.39996 + rng.randf_range(-0.4, 0.4)
		var dist := lerpf(BEYOND_FROM, BEYOND_TO, (i + rng.randf()) / beyond)
		var at := Vector2(center.x, center.z) + Vector2.from_angle(angle) * dist
		var y := _plain
		if maxf(absf(at.x), absf(at.y)) <= _half - 3.0 and _height.is_valid():
			y = float(_height.call(at.x, at.y))
		var list: Array = lists[WEDGES + int(fposmod(angle, TAU) / TAU * WEDGES) % WEDGES]
		for j in rng.randi_range(2, 4):
			var p := at + Vector2.from_angle(rng.randf() * TAU) * 11.0 * sqrt(rng.randf())
			var wide := rng.randf_range(6.0, 13.0)
			list.append([Transform3D(Basis.from_scale(Vector3(wide, wide * rng.randf_range(1.6, 3.0), wide)),
				Vector3(p.x, y - 0.5, p.y)), Color(rng.randf(), rng.randf_range(0.6, 1.0), 0.0, 0.0)])
	for i in _fires.size():
		var list: Array = lists[i]
		var mm := _fires[i].multimesh
		mm.instance_count = list.size()
		for n in list.size():
			mm.set_instance_transform(n, list[n][0])
			mm.set_instance_custom_data(n, list[n][1])
	var picture := Image.create_from_data(GLOW_SIZE, GLOW_SIZE, false, Image.FORMAT_RF, glow.to_byte_array())
	_ground.set_shader_parameter("glow_tex", ImageTexture.create_from_image(picture))
	_ground.set_shader_parameter("glow_half", GLOW_HALF)


## A round patch of light into the picture: `at` metres from the centre, `radius` metres wide, 0 to 1 strong.
func _light_up(glow: PackedFloat32Array, at: Vector2, radius: float, strength: float) -> void:
	var per := GLOW_SIZE / (GLOW_HALF * 2.0)
	var middle := (at + Vector2.ONE * GLOW_HALF) * per
	var r := radius * per
	for y in range(maxi(floori(middle.y - r), 0), mini(ceili(middle.y + r), GLOW_SIZE - 1) + 1):
		for x in range(maxi(floori(middle.x - r), 0), mini(ceili(middle.x + r), GLOW_SIZE - 1) + 1):
			var near := 1.0 - Vector2(x + 0.5, y + 0.5).distance_to(middle) / r
			if near > 0.0:
				var i := y * GLOW_SIZE + x
				glow[i] = minf(glow[i] + near * near * strength, 1.0)


## Columns of smoke at places of their own round `center`, each starting as the fire gets there.
func _place_columns(center: Vector3, speed: float, count: int, puffs: int, rng: RandomNumberGenerator) -> void:
	var mm := _columns.multimesh
	mm.instance_count = count * puffs
	var turn := rng.randf() * TAU
	for i in count:
		# The golden angle and a square root spread them evenly; the first are the nearest.
		var dist := lerpf(COLUMNS_FROM, COLUMNS_TO, sqrt(float(i) / count)) + rng.randf_range(-14.0, 14.0)
		var angle := turn + i * 2.39996 + rng.randf_range(-0.3, 0.3)
		var x := center.x + cos(angle) * dist
		var z := center.z + sin(angle) * dist
		var inside := maxf(absf(x), absf(z)) < _half - 1.0
		var y := float(_height.call(x, z)) if _height.is_valid() and inside else center.y
		var thick := rng.randf_range(3.6, 7.0) + dist * 0.012
		var top := rng.randf_range(80.0, 150.0)
		var starts := dist / speed + rng.randf_range(0.15, 0.7)
		for k in puffs:
			var n := i * puffs + k
			mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, Vector3(x, y, z)))
			mm.set_instance_custom_data(n, Color((k + rng.randf_range(-0.25, 0.25)) / puffs, top, thick, starts))


func _place_wave(count: int, rng: RandomNumberGenerator) -> void:
	var mm := _wave.multimesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color((i + rng.randf_range(-0.4, 0.4)) * TAU / count, rng.randf(), 0.0, 0.0))


## The puffs round the shot's foot: each on a way of its own out from the beam, in turn down it (hellfire_soft).
func _place_foot(count: int, rng: RandomNumberGenerator) -> void:
	var mm := _foot.multimesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(i * 2.39996 + rng.randf_range(-0.3, 0.3),
			(i + rng.randf()) / count, rng.randf(), 0.0))


## A clump of flame tongues on its foot, one high and one wide: a tall one in the middle and smaller ones about it,
## leaning out. `sides` round each, `detail` 3 for the smooth outline and 2 for the far one. UV.y runs from the root
## to the tip of each tongue, UV2.x numbers them.
static func _clump(sides: int, detail: int) -> ArrayMesh:
	# [height, radius] along a tongue, the root first.
	var shape: Array = [[0.0, 0.5], [0.12, 0.92], [0.27, 1.0], [0.45, 0.7], [0.64, 0.4], [0.82, 0.18], [1.0, 0.0]] if detail >= 3 \
		else [[0.0, 0.65], [0.25, 1.0], [0.6, 0.45], [1.0, 0.0]]
	# [where, height, radius, lean outwards]
	var tongues: Array = [[Vector2(0.0, 0.0), 1.0, 0.36, 0.0], [Vector2(0.37, 0.1), 0.66, 0.26, 0.2],
		[Vector2(-0.29, -0.22), 0.55, 0.25, 0.18]]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var numbers := PackedVector2Array()
	var indices := PackedInt32Array()
	for t in tongues.size():
		var tongue: Array = tongues[t]
		var foot: Vector2 = tongue[0]
		var high: float = tongue[1]
		var wide: float = tongue[2]
		var lean: Vector2 = foot.normalized() * float(tongue[3])
		var first := vertices.size()
		for i in shape.size():
			var h: float = shape[i][0]
			var r: float = shape[i][1] * wide
			var below: Array = shape[maxi(i - 1, 0)]
			var above: Array = shape[mini(i + 1, shape.size() - 1)]
			var slope := (float(above[1]) - float(below[1])) * wide / maxf((float(above[0]) - float(below[0])) * high, 0.001)
			for s in sides:
				var a := TAU * s / sides + t * 0.7
				var out := Vector3(cos(a), 0.0, sin(a))
				var axis := foot + lean * h * h
				vertices.append(Vector3(axis.x, h * high, axis.y) + out * r)
				normals.append((out + Vector3(0.0, -slope, 0.0)).normalized())
				uvs.append(Vector2(float(s) / sides, h))
				numbers.append(Vector2(t * 0.27, 0.0))
		for i in shape.size() - 1:
			for s in sides:
				var a := first + i * sides + s
				var b := first + i * sides + (s + 1) % sides
				var c := a + sides
				var d := b + sides
				indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = numbers
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A lump of smoke one metre in radius: a ball swollen into round billows, smooth over, so that the bands of its
## shading run in clean curves.
static func _puff() -> ArrayMesh:
	var g := (1.0 + sqrt(5.0)) * 0.5
	var corners: Array[Vector3] = []
	for c: Vector3 in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g),
			Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1),
			Vector3(-g, 0, -1), Vector3(-g, 0, 1)]:
		corners.append(c.normalized())
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2],
		[10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11],
		[6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var tris: Array = []
	for f: Array in faces:
		tris.append([corners[f[0]], corners[f[1]], corners[f[2]]])
	for cut in 2:
		var finer: Array = []
		for t: Array in tris:
			var ab: Vector3 = (t[0] + t[1]).normalized()
			var bc: Vector3 = (t[1] + t[2]).normalized()
			var ca: Vector3 = (t[2] + t[0]).normalized()
			finer.append_array([[t[0], ab, ca], [t[1], bc, ab], [t[2], ca, bc], [ab, bc, ca]])
		tris = finer
	# The billows stand out about the corners of the ball, some more than others.
	var swell := func(p: Vector3) -> Vector3:
		var out := 0.0
		for i in corners.size():
			var toward := maxf(p.dot(corners[i]), 0.0)
			out = maxf(out, pow(toward, 7.0) * (0.22 + 0.26 * fposmod(i * 0.618, 1.0)))
		return p * (0.82 + out)
	var vertices := PackedVector3Array()
	var normals: Array[Vector3] = []
	var indices := PackedInt32Array()
	var numbered := {}
	for t: Array in tris:
		var ids: Array[int] = []
		for p: Vector3 in t:
			var key := Vector3i((p * 1000.0).round())
			if not numbered.has(key):
				numbered[key] = vertices.size()
				vertices.append(swell.call(p))
				normals.append(Vector3.ZERO)
			ids.append(numbered[key])
		var normal := (vertices[ids[1]] - vertices[ids[0]]).cross(vertices[ids[2]] - vertices[ids[0]])
		if normal.dot(t[0]) < 0.0:
			normal = -normal
		for id in ids:
			normals[id] += normal
		# Godot winds its front faces clockwise.
		var clockwise := (vertices[ids[1]] - vertices[ids[0]]).cross(vertices[ids[2]] - vertices[ids[0]]).dot(t[0]) < 0.0
		indices.append_array(PackedInt32Array([ids[0], ids[1], ids[2]] if clockwise else [ids[0], ids[2], ids[1]]))
	var smooth := PackedVector3Array()
	for n: Vector3 in normals:
		smooth.append(n.normalized())
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = smooth
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
