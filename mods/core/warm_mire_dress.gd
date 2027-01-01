extends RefCounted
## Client: what makes the Warm Mire breathe, laid on a built level (hook "level.dressed"): the sunken slabs of the
## crossings, reeds along the banks, soft steam lying on the water and bubbles coming up through it. Looks alone: the
## land (warm_mire_land.gd) holds who walks there.

const Land := preload("warm_mire_land.gd")
const WATER := preload("warm_mire_water.gdshader")
const TreeView := preload("tree_view.gd")

## The drowned trees (tools/blender/mire_trees.py): weathered wood, pale and fine in the grain, greened from below,
## shelf fungi on it and rags of olive moss.
const TREES := {
	"dead": {"tint": Vector3(1.34, 1.34, 1.24), "colour_kept": 0.36, "moss_amount": 0.55,
			"moss_tint": Vector3(1.15, 1.22, 0.85), "normal_depth": 0.55, "soften": 0.34},
	# The bark that is left on the fallen giant.
	"bark": {"tint": Vector3(1.05, 1.02, 0.92), "colour_kept": 0.55, "moss_amount": 0.8, "moss_tint": Vector3(1.15, 1.22, 0.85)},
	# The wood of a break, and the shelf fungi: ochre against the grey.
	"end": {"tint": Vector3(1.12, 0.9, 0.6), "colour_kept": 0.85, "moss_amount": 0.06},
	"leaf": {"leaf_dark": Color(0.11, 0.125, 0.07), "leaf_mid": Color(0.2, 0.22, 0.115), "leaf_lit": Color(0.34, 0.36, 0.18),
			"moss_dark": Color(0.15, 0.165, 0.09), "moss_lit": Color(0.41, 0.42, 0.22)},
}

## Everything is kept in squares of this side, metres, so that what is far off is not drawn.
const CHUNK := 48.0
const REED_STEP := 2.2
const REED_SEEN := 120.0
const STEAM_STEP := 11.0
const STEAM_SEEN := 130.0
const BUBBLE_STEP := 5.5
const BUBBLE_SEEN := 45.0
const SLAB_SEEN := 150.0
const PAD_STEP := 2.6
const PAD_SEEN := 80.0
## The stones of the old quay under the landing lie this far apart, and reach this far from its middle.
const QUAY_STEP := 3.3
const QUAY_REACH := 21.0
const ROCK := "res://mods/core/level/warm_mire/textures/rock_albedo.png"

const STEAM_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled, cull_disabled, fog_disabled;
// A soft bank of steam over the bog: a billboard whose edge is eaten by slow noise. It fades where it meets the ground,
// close to the eye (it never blinds) and far off, where the haze takes over.
uniform vec3 color : source_color = vec3(0.56, 0.53, 0.4);
uniform float strength = 0.4;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
varying vec3 at;
varying float seed;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	seed = hash(base.xz);
	// It drifts to and fro and rises and sinks, like slow breath.
	base.x += sin(TIME * 0.11 + seed * 40.0) * 2.4;
	base.z += cos(TIME * 0.083 + seed * 71.0) * 2.4;
	base.y += sin(TIME * 0.23 + seed * 17.0) * 0.22;
	at = base;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * sx, 0.0), vec4(0.0, sy, 0.0, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0), vec4(base, 1.0));
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float round = max(1.0 - dot(q, q), 0.0);
	vec2 p = UV * vec2(3.2, 1.7) + vec2(seed * 30.0 + TIME * 0.035, seed * 11.0 - TIME * 0.012);
	float n = noise(p) * 0.65 + noise(p * 2.3 + 7.0) * 0.35;
	float a = round * round * smoothstep(0.22, 0.75, n) * strength;
	float scene = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	a *= clamp((-view.z / view.w + VERTEX.z) * 0.9, 0.0, 1.0);
	float dist = length(at - CAMERA_POSITION_WORLD);
	a *= smoothstep(5.0, 16.0, dist) * (1.0 - smoothstep(75.0, 125.0, dist));
	// Seen from high above a flat card would read as a white patch: there it thins away.
	a *= 1.0 - 0.8 * smoothstep(0.2, 0.5, (CAMERA_POSITION_WORLD.y - at.y) / max(dist, 1.0));
	ALBEDO = color * (0.85 + 0.25 * UV.y);
	ALPHA = a;
}
"""

const BUBBLE_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled, cull_disabled;
// A bubble that comes up through the black water, swells and bursts into a widening ring.
uniform vec3 color : source_color = vec3(0.36, 0.32, 0.2);
varying float seed;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	seed = fract(sin(dot(base.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float t = fract(TIME * (0.16 + 0.12 * seed) + seed * 7.0);
	float a = 0.0;
	if (t < 0.22) {
		// The dome: a dim body with a lit side.
		float size = 0.3 * smoothstep(0.0, 0.22, t);
		float body = 1.0 - smoothstep(size - 0.03, size, r);
		float shine = 1.0 - smoothstep(0.0, size * 0.55, length(UV * 2.0 - 1.0 - vec2(-size * 0.3, -size * 0.3)));
		a = body * (0.4 + 0.5 * shine);
	} else if (t < 0.55) {
		float k = (t - 0.22) / 0.33;
		float size = 0.3 + 0.65 * k;
		a = (1.0 - smoothstep(0.02, 0.09, abs(r - size))) * (1.0 - k) * 0.75;
	}
	ALBEDO = color;
	ALPHA = a;
}
"""


static func dress(ctx: Dictionary) -> void:
	var level: Level = ctx.level
	if not level.layout.has_meta("mire"):
		return
	var trees := TreeView.materials(TREES)
	# Bare of its bark: the straight grain of a broken tree, not the plates of a living one.
	(trees[TreeView.DEAD] as ShaderMaterial).set_shader_parameter("bark_albedo", load(TreeView.DIR + "wood_albedo.png"))
	TreeView.dress(level, trees)
	var ground: Variant = ctx.materials.get("terrain")
	if ground is ShaderMaterial:
		# The line the game draws along the top of a tide: here a dark rim of rot, not a crust of salt.
		(ground as ShaderMaterial).set_shader_parameter("wrack_color", Color(0.09, 0.075, 0.03))
	# The low sun would lay a white blot on the black water, which reads as a light to follow: the bog swallows it.
	var sun: Variant = ctx.get("sun")
	if sun is DirectionalLight3D:
		(sun as DirectionalLight3D).light_specular = 0.06
	# The planet's own water: warm and shallow, with the sky lying in it (warm_mire_water.gdshader).
	if ctx.materials.get("water") != null:
		var water := ShaderMaterial.new()
		water.shader = WATER
		ctx.materials.water = water
	var run_seed: int = level.layout.get_meta("mire").seed
	var root := Node3D.new()
	root.name = "MireDress"
	level.add_child(root)
	# The dark wet stone of the bog, not the pale stone of the structures.
	_slabs(root, level.layout.get_meta("mire").slabs, Color(0.62, 0.58, 0.45))
	_quay(root, level, run_seed)
	_reeds(root, level, run_seed)
	_pads(root, level, run_seed)
	_vents(root, level, run_seed)
	_steam(root, level, run_seed)
	_bubbles(root, level, run_seed)


## What is left of the quay the landing comes down on: heaved stones, each broken its own way, half grown over, thick
## in the middle and lost towards the edges. All one mesh, made anew for every world. Looks alone.
static func _quay(root: Node3D, level: Level, run_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "quay"])
	var centre := level.spawn_rect.get_center()
	var turned := rng.randf_range(-0.5, 0.5)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := ceili(QUAY_REACH / QUAY_STEP)
	for j in range(-steps, steps + 1):
		for i in range(-steps, steps + 1):
			var spot := Vector2(i + 0.5 * (j % 2), j).rotated(turned) * QUAY_STEP
			spot += Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6))
			var gone := rng.randf() < smoothstep(0.35, 1.0, spot.length() / QUAY_REACH) + 0.1
			var at := centre + spot
			# A slab of its own size, now and then heaved up at a slant, and the bits that broke off it.
			var reach := rng.randf_range(0.6, 1.75)
			var slant := 0.06 if rng.randf() < 0.18 else 0.025
			var bits := rng.randi_range(0, 3)
			var moss := rng.randf()
			var tone := Color.WHITE * rng.randf_range(0.68, 1.18)
			for n in bits + 1:
				var size := reach if n == 0 else reach * rng.randf_range(0.16, 0.36)
				var from := at if n == 0 else at + Vector2.from_angle(rng.randf() * TAU) * (reach + size + rng.randf() * 0.5)
				_broken(tool, level, rng, from, size, slant, tone, moss, gone)
	var stone := _rock(Color(1.42, 1.44, 1.24))
	stone.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quay := MeshInstance3D.new()
	quay.name = "Quay"
	quay.mesh = tool.commit()
	quay.material_override = stone
	quay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quay.visibility_range_end = SLAB_SEEN
	root.add_child(quay)


## A broken stone at `at`: a ragged ring, longer one way, with a bite out of it here and there. What is gone draws
## the same numbers and lays nothing.
static func _broken(tool: SurfaceTool, level: Level, rng: RandomNumberGenerator, at: Vector2, reach: float,
		slant: float, tone: Color, moss: float, gone: bool) -> void:
	var corners := rng.randi_range(7, 11)
	var long := Vector2(rng.randf_range(0.8, 1.35), rng.randf_range(0.5, 1.0))
	var turn := rng.randf() * TAU
	var ring := PackedVector2Array()
	for k in corners:
		var angle := TAU * (k + rng.randf_range(-0.45, 0.45)) / corners
		var far := rng.randf_range(0.45, 0.65) if rng.randf() < 0.16 else rng.randf_range(0.78, 1.18)
		ring.append((Vector2.from_angle(angle) * reach * far * long).rotated(turn))
	var tilt := Vector2(rng.randf_range(-slant, slant), rng.randf_range(-slant, slant))
	# Some stand proud of the ground, others are all but swallowed by it.
	var high := rng.randf_range(-0.02, 0.08) + tilt.length() * reach * 0.2
	var shades: Array[Color] = []
	for k in corners + 1:
		var grown := rng.randf() < moss * 0.55
		shades.append(tone * Color(0.6, 0.76, 0.45) if grown else tone * rng.randf_range(0.85, 1.1))
	var y := level.layout.terrain_at(at.x, at.y)
	if not gone and absf(y) < 0.15:
		_stone(tool, Vector3(at.x, y + high, at.y), ring, tilt, shades)


## One stone of the quay: a flat top, a worn edge that catches the light, and a side down into the ground.
static func _stone(tool: SurfaceTool, middle: Vector3, ring: PackedVector2Array, tilt: Vector2,
		shades: Array[Color]) -> void:
	var corner := func(k: int, wide: float, drop: float) -> Vector3:
		var p := ring[k % ring.size()] * wide
		return middle + Vector3(p.x, p.x * tilt.x + p.y * tilt.y - drop, p.y)
	var face := func(points: Array, colors: Array, normal: Vector3) -> void:
		for n in points.size():
			tool.set_color(colors[n])
			tool.set_normal(normal)
			tool.add_vertex(points[n])
	var up := Vector3(-tilt.x, 1.0, -tilt.y).normalized()
	var heart: Color = shades[ring.size()]
	for k in ring.size():
		var a: Color = shades[k]
		var b: Color = shades[(k + 1) % ring.size()]
		var out := Vector3(ring[k].x + ring[(k + 1) % ring.size()].x, 0.0, ring[k].y + ring[(k + 1) % ring.size()].y)
		out = out.normalized()
		var lip_a: Vector3 = corner.call(k, 0.86, 0.0)
		var lip_b: Vector3 = corner.call(k + 1, 0.86, 0.0)
		var edge_a: Vector3 = corner.call(k, 1.0, 0.06)
		var edge_b: Vector3 = corner.call(k + 1, 1.0, 0.06)
		var foot_a: Vector3 = corner.call(k, 1.04, 0.6)
		var foot_b: Vector3 = corner.call(k + 1, 1.04, 0.6)
		face.call([middle, lip_a, lip_b], [heart, a, b], up)
		var worn := (up + out * 0.6).normalized()
		face.call([lip_a, edge_a, edge_b, lip_a, edge_b, lip_b], [a, a * 1.18, b * 1.18, a, b * 1.18, b], worn)
		face.call([edge_a, foot_a, foot_b, edge_a, foot_b, edge_b], [a * 0.7, a * 0.45, b * 0.45, a * 0.7, b * 0.45, b * 0.7],
			out)


## Leaves lying on the water by the banks, in rafts.
static func _pads(root: Node3D, level: Level, run_seed: int) -> void:
	var layout := level.layout
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "pads"])
	var chunks := {}
	var half := level.map_half
	var z := -half
	while z < half:
		var x := -half
		while x < half:
			var at := Vector2(x + rng.randf_range(-1.2, 1.2), z + rng.randf_range(-1.2, 1.2))
			var turn := rng.randf() * TAU
			var size := rng.randf_range(0.55, 1.35)
			var shade := rng.randf_range(0.7, 1.15)
			x += PAD_STEP
			var y := layout.terrain_at(at.x, at.y)
			if y > Land.LEVEL - 0.07 or y < Land.LEVEL - 0.5 \
					or LevelNoise.fbm(at.x, at.y, 13.0, 2, run_seed + 99) < 0.57:
				continue
			# Over the drawn water (water.gdshader lifts its sheet by 8 cm).
			var basis := Basis(Vector3.UP, turn).scaled(Vector3(size, 1.0, size))
			_keep(chunks, at, Transform3D(basis, Vector3(at.x, Land.LEVEL + 0.09, at.y)), Color(shade, shade, shade))
		z += PAD_STEP
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	material.metallic_specular = 0.15
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_plant(root, chunks, _pad_mesh(), material, PAD_SEEN)


## A few round leaves, each with its notch, one of them turned up at the rim.
static func _pad_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for leaf in 5:
		var around := TAU * leaf / 5.0 + rng.randf_range(-0.4, 0.4)
		var at := Vector3(cos(around), 0.0, sin(around)) * (rng.randf_range(0.3, 1.0) if leaf > 0 else 0.0)
		at.y = leaf * 0.004
		var radius := rng.randf_range(0.2, 0.46)
		var notch := rng.randf() * TAU
		var tone := Color(0.13, 0.19, 0.12).lerp(Color(0.22, 0.23, 0.13), rng.randf())
		var up := 0.09 if leaf == 2 else 0.012
		for k in 8:
			var a := notch + 0.3 + (TAU - 0.6) * k / 8.0
			var b := notch + 0.3 + (TAU - 0.6) * (k + 1) / 8.0
			for corner: Array in [[at, tone * 0.75], [at + Vector3(cos(b) * radius, up, sin(b) * radius), tone],
					[at + Vector3(cos(a) * radius, up, sin(a) * radius), tone]]:
				tool.set_color(Color(corner[1], 1.0))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(corner[0])
	return tool.commit()


## Where the warm breath comes up: every mud cone smokes from its mouth.
static func _vents(root: Node3D, level: Level, run_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "vents"])
	var chunks := {}
	for pl: Dictionary in level.layout.placements:
		if not str(pl.id).begins_with("wm_land_cone"):
			continue
		var at := Vector2(pl.center.x, pl.center.z)
		var mouth := level.layout.terrain_at(at.x, at.y)
		for n in 3:
			var wide := 3.0 + 2.6 * n + rng.randf_range(-0.5, 0.5)
			var high := 2.6 + 1.6 * n
			var drift := Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.7, 0.7)) * n
			var basis := Basis.from_scale(Vector3(wide, high, 1.0))
			_keep(chunks, at + drift, Transform3D(basis, Vector3(at.x + drift.x, mouth + 1.4 + 2.2 * n, at.y + drift.y)),
				Color.WHITE)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material := _material(STEAM_SHADER)
	material.set_shader_parameter("strength", 0.6)
	_plant(root, chunks, quad, material, STEAM_SEEN)


static func _rock(tone: Color) -> StandardMaterial3D:
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = ModFiles.texture(ROCK)
	stone.albedo_color = tone
	stone.vertex_color_use_as_albedo = true
	stone.roughness = 0.96
	stone.uv1_triplanar = true
	stone.uv1_world_triplanar = true
	stone.uv1_scale = Vector3.ONE * 0.22
	return stone


## The crossings the ancients laid and the bog took: one batch for each of the three stones in every square.
static func _slabs(root: Node3D, slabs: Array, tone: Color) -> void:
	var stone := _rock(tone)
	for which: int in Land.SLABS.size():
		var scene := ModFiles.scene(Land.SLAB_DIR + Land.SLABS[which] + ".glb")
		if scene == null:
			continue
		var model := scene.instantiate() as Node3D
		var found := model.find_children("*", "MeshInstance3D", true, false)
		if not found.is_empty():
			var part := found[0] as MeshInstance3D
			var chunks := {}
			for slab: Array in slabs:
				if slab[0] == which:
					var at: Transform3D = slab[1]
					_keep(chunks, Vector2(at.origin.x, at.origin.z), at * part.transform, Color.WHITE)
			_plant(root, chunks, part.mesh, stone, SLAB_SEEN)
		model.free()


## Stands of reed where the ground meets the water.
static func _reeds(root: Node3D, level: Level, run_seed: int) -> void:
	var layout := level.layout
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "reeds"])
	var chunks := {}
	var half := level.map_half + 20.0
	var z := -half
	while z < half:
		var x := -half
		while x < half:
			var at := Vector2(x + rng.randf_range(-0.9, 0.9), z + rng.randf_range(-0.9, 0.9))
			var turn := rng.randf() * TAU
			var size := rng.randf_range(0.7, 1.25)
			var shade := rng.randf_range(0.75, 1.2)
			x += REED_STEP
			var y := layout.terrain_at(at.x, at.y)
			if y < Land.LEVEL - 0.3 or y > Land.LEVEL + 0.24:
				continue
			# In stands, with open bank between them.
			if LevelNoise.fbm(at.x, at.y, 17.0, 2, run_seed + 91) < 0.49:
				continue
			if level.spawn_rect.grow(1.0).has_point(at) or level.height_at(at.x, at.y) > y + 0.2:
				continue
			var basis := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
			_keep(chunks, at, Transform3D(basis, Vector3(at.x, y - 0.05, at.y)), Color(shade, shade, shade * 0.95))
		z += REED_STEP
	var material := ShaderMaterial.new()
	material.shader = preload("res://src/client/plant.gdshader")
	material.set_shader_parameter("sway", 0.1)
	material.set_shader_parameter("fade_start", REED_SEEN - 30.0)
	material.set_shader_parameter("fade_end", REED_SEEN - 4.0)
	_plant(root, chunks, _reed_mesh(), material, REED_SEEN)


## A tussock: fine blades that rise from one root and arch over, and a few stiff stalks with a head.
static func _reed_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5151
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot := Color(0.05, 0.055, 0.035)
	for n in 30:
		var around := rng.randf() * TAU
		var out := Vector3(cos(around), 0.0, sin(around))
		var spot := out * rng.randf_range(0.0, 0.32)
		var height := rng.randf_range(0.55, 1.7)
		var reach := rng.randf_range(0.18, 0.8)
		var side := out.cross(Vector3.UP).rotated(Vector3.UP, rng.randf_range(-0.9, 0.9))
		# Pale straw and grey-green, the two of the bog.
		var tip := Color(0.32, 0.29, 0.18) if n % 3 else Color(0.19, 0.25, 0.19)
		tip *= rng.randf_range(0.8, 1.15)
		tip.a = 1.0
		# Up and then over: each blade is bent by its own weight, the longest the most.
		var at: Array[Vector3] = [spot,
			spot + out * reach * 0.18 + Vector3(0.0, height * 0.58, 0.0),
			spot + out * reach * 0.55 + Vector3(0.0, height * 0.93, 0.0),
			spot + out * reach + Vector3(0.0, height * (0.98 - reach * 0.42), 0.0)]
		var tone: Array[Color] = [foot, foot.lerp(tip, 0.55), foot.lerp(tip, 0.85), tip]
		var wide: Array[float] = [0.022, 0.019, 0.012, 0.0]
		for i in 3:
			var corners: Array = [[at[i] - side * wide[i], tone[i]], [at[i] + side * wide[i], tone[i]],
				[at[i + 1] + side * wide[i + 1], tone[i + 1]]]
			if i < 2:
				corners.append_array([[at[i] - side * wide[i], tone[i]], [at[i + 1] + side * wide[i + 1], tone[i + 1]],
					[at[i + 1] - side * wide[i + 1], tone[i + 1]]])
			for corner: Array in corners:
				tool.set_color(corner[1])
				tool.add_vertex(corner[0])
	for n in 2:
		# A bulrush: a thin stalk, nearly straight, and a short dark spindle near its top.
		var spot := Vector3(rng.randf_range(-0.2, 0.2), 0.0, rng.randf_range(-0.2, 0.2))
		var lean := Vector3(rng.randf_range(-0.22, 0.22), 0.0, rng.randf_range(-0.22, 0.22))
		var top := spot + lean + Vector3(0.0, rng.randf_range(1.5, 2.0), 0.0)
		var side := Vector3(0.011, 0.0, 0.0).rotated(Vector3.UP, rng.randf() * TAU)
		for corner: Array in [[spot - side, foot], [spot + side, foot], [top, Color(0.23, 0.24, 0.16)]]:
			tool.set_color(corner[1])
			tool.add_vertex(corner[0])
		var under := spot.lerp(top, 0.78)
		var over := spot.lerp(top, 0.94)
		var middle := under.lerp(over, 0.5)
		for k in 3:
			var a := Vector3(0.03, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 3.0)
			var b := Vector3(0.03, 0.0, 0.0).rotated(Vector3.UP, TAU * (k + 1) / 3.0)
			for point: Vector3 in [under, middle + a, middle + b, middle + a, over, middle + b]:
				tool.set_color(Color(0.085, 0.055, 0.032))
				tool.add_vertex(point)
	return tool.commit()


static func _steam(root: Node3D, level: Level, run_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "steam"])
	var chunks := {}
	var half := level.map_half + 30.0
	var z := -half
	while z < half:
		var x := -half
		while x < half:
			var at := Vector2(x + rng.randf_range(-5.0, 5.0), z + rng.randf_range(-5.0, 5.0))
			var wide := rng.randf_range(8.0, 16.0)
			var high := rng.randf_range(1.6, 3.4)
			x += STEAM_STEP
			if level.layout.terrain_at(at.x, at.y) > Land.LEVEL - 0.25 \
					or LevelNoise.fbm(at.x, at.y, 41.0, 2, run_seed + 93) < 0.45:
				continue
			var basis := Basis.from_scale(Vector3(wide, high, 1.0))
			_keep(chunks, at, Transform3D(basis, Vector3(at.x, Land.LEVEL + high * 0.3, at.y)), Color.WHITE)
		z += STEAM_STEP
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_plant(root, chunks, quad, _material(STEAM_SHADER), STEAM_SEEN)


static func _bubbles(root: Node3D, level: Level, run_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "bubbles"])
	var chunks := {}
	var half := level.map_half
	var z := -half
	while z < half:
		var x := -half
		while x < half:
			var at := Vector2(x + rng.randf_range(-2.5, 2.5), z + rng.randf_range(-2.5, 2.5))
			var size := rng.randf_range(0.35, 0.95)
			x += BUBBLE_STEP
			if level.layout.terrain_at(at.x, at.y) > Land.LEVEL - 0.2 \
					or LevelNoise.fbm(at.x, at.y, 23.0, 2, run_seed + 97) < 0.55:
				continue
			# Just over the drawn water (water.gdshader lifts its sheet by 8 cm).
			var basis := Basis.from_scale(Vector3(size, 1.0, size))
			_keep(chunks, at, Transform3D(basis, Vector3(at.x, Land.LEVEL + 0.1, at.y)), Color.WHITE)
		z += BUBBLE_STEP
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	_plant(root, chunks, quad, _material(BUBBLE_SHADER), BUBBLE_SEEN)


static func _material(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


static func _keep(chunks: Dictionary, at: Vector2, transform: Transform3D, color: Color) -> void:
	var key := Vector2i((at / CHUNK).floor())
	if not chunks.has(key):
		chunks[key] = []
	chunks[key].append([transform, color])


## One MultiMesh per square.
static func _plant(root: Node3D, chunks: Dictionary, mesh: Mesh, material: Material, seen: float) -> void:
	for key: Vector2i in chunks:
		var centre := Vector3((key.x + 0.5) * CHUNK, 0.0, (key.y + 0.5) * CHUNK)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = mesh
		var list: Array = chunks[key]
		many.instance_count = list.size()
		for i in list.size():
			var transform: Transform3D = list[i][0]
			transform.origin -= centre
			many.set_instance_transform(i, transform)
			many.set_instance_color(i, list[i][1])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = material
		node.position = centre
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = seen + CHUNK * 0.75
		root.add_child(node)
