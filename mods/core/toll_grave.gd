extends Node3D
## Client: the graveyard of Toll's duel (toll.gd). Dead earth opens round the two, headstones, crosses and an iron fence
## come up out of it one after the other, candles and lanterns light themselves, mist lies between the stones, and the bell
## over the gate tolls. When the duel is over it all sinks again; when he has won it the cracks flare up and the souls go
## over to him. Looks only: nobody runs into the stones, and the server keeps the others out.
## The pieces are made by tools/blender/toll_grave.py.

const MODEL := "res://mods/core/models/toll_grave.glb"
const STONE := Color(0.36, 0.37, 0.40)
const DARK_STONE := Color(0.27, 0.28, 0.33)
const PAINT := {"iron": Color(0.13, 0.13, 0.15), "brass": Color(0.42, 0.33, 0.17), "wax": Color(0.78, 0.70, 0.54), "wood": Color(0.21, 0.17, 0.16)}
const SOUL := Color(0.34, 0.74, 0.60)
const WARM := Color(1.0, 0.62, 0.26)
const DUSK := Color(0.42, 0.36, 0.62)

## [piece, degrees round the middle (0: straight ahead of him, to the left), metres from it as a share of the radius, turn of
## its own in degrees, size]. The front is open to the eye; behind him only what is low.
const PLAN := [
	["gate", 0, 1.22, 0, 1.0], ["mourner", 47, 1.40, -8, 1.15], ["tree", -48, 1.50, 40, 1.0],
	["fence_a", 32, 1.18, 0, 0.95], ["fence_b", -32, 1.18, 0, 0.95], ["fence_b", 58, 1.18, 0, 0.95], ["fence_a", -58, 1.18, 0, 0.95],
	["fence_a", 84, 1.18, 0, 0.95], ["fence_b", -84, 1.18, 0, 0.95], ["fence_b", 110, 1.18, 0, 0.9], ["fence_a", -110, 1.18, 0, 0.9],
	["fence_a", 135, 1.18, 0, 0.8], ["fence_b", -135, 1.18, 0, 0.8], ["fence_b", 160, 1.18, 0, 0.75], ["fence_a", -160, 1.18, 0, 0.75],
	["stone_skull", 29, 1.02, 9, 1.0], ["cross", -31, 1.04, -7, 1.05], ["stone_round", 56, 1.00, -10, 0.95], ["stone_broken", -60, 1.00, 12, 1.0],
	["tomb", 92, 1.02, 84, 0.72], ["stone_skull", -90, 1.02, 6, 0.9], ["stone_round", 124, 1.02, 14, 0.8], ["stone_broken", 152, 1.03, -8, 0.85],
	["stone_round", -120, 1.02, -13, 0.85], ["stone_broken", -150, 1.03, 8, 0.8],
	["stone_round", -14, 1.70, 9, 1.05], ["stone_skull", 15, 1.75, -5, 1.0], ["cross", 68, 1.50, 10, 1.0], ["stone_round", -76, 1.48, 16, 0.95],
	["lantern", 20, 1.12, 100, 1.0], ["lantern", -20, 1.12, -80, 1.0], ["lantern", 142, 1.12, 60, 0.85], ["lantern", -140, 1.12, -60, 0.85],
	["candles", 41, 0.93, 0, 1.0], ["candles", -45, 0.93, 70, 0.95], ["candles", 72, 0.94, 140, 0.9], ["candles", -75, 0.93, 200, 1.0],
	["candles", 109, 0.95, 20, 0.9], ["candles", -105, 0.94, 260, 0.9], ["candles", -134, 0.95, 30, 0.85],
]
## Where the flames of the candles and of the lantern stand, and where the bell hangs, in the pieces' own metres (y up, the
## face to -Z).
const CANDLES := [Vector3(0.0, 0.41, -0.02), Vector3(0.13, 0.30, 0.05), Vector3(-0.13, 0.25, -0.04), Vector3(0.06, 0.20, -0.14), Vector3(-0.07, 0.32, 0.12)]
const LANTERN := Vector3(0.38, 1.70, 0.0)
const BELL := Vector3(0.0, 2.50, 0.0)
## How much larger than life it all is, and which of it has a grave before it.
const LARGER := {"gate": 1.05, "mourner": 1.2, "tree": 1.05}
const GRAVES := ["stone_round", "stone_skull", "stone_broken", "cross"]
const MOUND := Color(0.25, 0.205, 0.19)
const DEEP := 0.5  # how far a piece is under the ground at first, besides its own height

const RISE := 0.42  # seconds one takes to come up
const SPREAD := 0.75  # ... and from the first to the last
const SINK := 0.9
const FLARE := 1.4  # seconds the win shines
const WISPS := 9
const NEAR := 2.4  # metres from the camera within which no piece is drawn
const SEARCH := 6.0

## The earth: dead, cracked, with a light in the cracks. Ragged at its border, and open only as far as `grown`.
const EARTH := """shader_type spatial;
render_mode depth_draw_never, blend_mix, cull_back, specular_disabled, shadows_disabled;
#include \"res://src/client/painted_light.gdshaderinc\"
uniform float grown = 1.0;
uniform float fade = 1.0;
uniform float flare = 0.0;
uniform float beat = 0.0;
uniform vec4 soul : source_color;
varying vec3 at;
vec2 hash2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float hash1(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 23758.54); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1, 0)), f.x), mix(hash1(i + vec2(0, 1)), hash1(i + vec2(1, 1)), f.x), f.y);
}
// How far the nearest border between two cells is: the cracks.
float cracks(vec2 p) {
	vec2 n = floor(p); vec2 f = fract(p); vec2 mr = vec2(0.0); vec2 mg = vec2(0.0); float md = 8.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j)); vec2 r = g + hash2(n + g) - f; float d = dot(r, r);
		if (d < md) { md = d; mr = r; mg = g; }
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) {
		vec2 g = mg + vec2(float(i), float(j)); vec2 r = g + hash2(n + g) - f;
		if (dot(mr - r, mr - r) > 0.00001) md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
	}
	return md;
}
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	vec2 p = at.xz;
	float broad = noise(p * 0.55);
	float fine = noise(p * 3.1) * 0.6 + noise(p * 7.3) * 0.4;
	float edge = r + (noise(p * 1.1) - 0.5) * 0.17 + (fine - 0.5) * 0.10;
	float open = smoothstep(0.0, 0.05, grown * 0.93 - edge);
	vec2 bent = p * 0.95 + vec2(noise(p * 1.7), noise(p * 1.7 + 9.0)) * 0.75;
	float split = cracks(bent);
	// Only here and there is the ground split, and a split runs out thin at both its ends.
	float where = smoothstep(0.46, 0.72, noise(p * 0.7 + 31.0) * 0.75 + noise(p * 1.5 + 5.0) * 0.35);
	float thin = 0.004 + 0.038 * where;
	float gap = (1.0 - smoothstep(thin * 0.45, thin, split)) * smoothstep(0.02, 0.2, where);
	float halo = (1.0 - smoothstep(0.0, 0.26, split)) * where;
	float clod = noise(p * 5.2) * 0.5 + noise(p * 13.0) * 0.5;
	vec3 earth = mix(vec3(0.030, 0.024, 0.030), vec3(0.092, 0.074, 0.074), clod * 0.6 + broad * 0.4);
	earth = mix(earth, vec3(0.135, 0.120, 0.118), smoothstep(0.58, 0.76, clod) * 0.4);
	// Dead leaves and dry grass trodden into it.
	earth = mix(earth, vec3(0.120, 0.088, 0.062), smoothstep(0.66, 0.80, noise(p * vec2(9.0, 4.0) + 50.0)) * smoothstep(0.4, 0.7, broad) * 0.7);
	earth *= 1.0 - 0.5 * (1.0 - smoothstep(thin, thin + 0.06, split)) * where;
	ALBEDO = mix(earth, vec3(0.02, 0.035, 0.035), gap);
	// The light runs outward through the cracks with every stroke of the bell.
	float run = exp(-22.0 * (r - beat) * (r - beat)) * step(0.001, beat);
	float breath = 0.55 + 0.45 * sin(TIME * 1.7 + broad * 9.0);
	float inner = smoothstep(1.0, 0.25, r) * 0.55 + 0.45;
	float glow = gap * (0.42 + 0.40 * breath) * inner + halo * halo * 0.07 * breath + run * (gap * 1.5 + halo * 0.25);
	float opening = smoothstep(0.10, 0.0, abs(grown * 0.93 - edge)) * (1.0 - smoothstep(0.92, 1.0, grown));
	EMISSION = soul.rgb * (glow * (1.0 + flare * 2.2) + flare * halo * 0.45 + opening * 0.9);
	ROUGHNESS = 1.0;
	ALPHA = open * fade * smoothstep(1.0, 0.9, r);
}"""
## Mist in sheets one over the other, thick between the stones and thin where the two fight, softer where it meets something.
const MIST := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec4 low : source_color;
uniform vec4 high : source_color;
uniform float amount = 1.0;
uniform float lift = 0.0;
varying vec3 at;
float hash1(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 23758.54); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1, 0)), f.x), mix(hash1(i + vec2(0, 1)), hash1(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float a = 0.12 * TIME * (1.0 - 0.4 * lift);
	vec2 p = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * c * 4.0 + lift * 7.0;
	float n = noise(p + vec2(TIME * 0.10, 0.0)) * 0.55 + noise(p * 2.3 - vec2(0.0, TIME * 0.16)) * 0.30 + noise(p * 5.0 + TIME * 0.1) * 0.15;
	float ring = smoothstep(0.22, 0.62, r) * smoothstep(1.0, 0.84, r);
	float body = smoothstep(0.30 + 0.14 * lift, 0.66, n) * (0.22 + 0.78 * ring) * smoothstep(1.0, 0.86, r);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	float soft = clamp((VERTEX.z - behind.z / behind.w) / 0.35, 0.0, 1.0) * smoothstep(0.6, 2.2, -VERTEX.z);
	ALBEDO = mix(low.rgb, high.rgb, smoothstep(0.45, 0.8, n));
	ALPHA = body * soft * amount * (0.72 - 0.26 * lift);
}"""
## Flames and wandering lights, cards that face the eye. COLOR: its light. INSTANCE_CUSTOM: a number of its own, 0 a flame and 1
## a wandering light, how much it is lit, metres it wanders.
const FLAME := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 own;
void vertex() {
	own = INSTANCE_CUSTOM;
	float t = TIME + own.x * 40.0;
	vec3 at = MODEL_MATRIX[3].xyz;
	at += own.y * own.w * vec3(sin(t * 0.55), 0.35 * sin(t * 0.9 + 1.0), cos(t * 0.43));
	float size = length(MODEL_MATRIX[0].xyz) * own.z;
	vec3 side = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = own.y > 0.5 ? INV_VIEW_MATRIX[1].xyz : vec3(0.0, 1.0, 0.0);
	vec3 p = at + side * VERTEX.x * size + up * VERTEX.y * size;
	p += side * (UV.y < 0.5 ? 1.0 : 0.0) * (1.0 - own.y) * size * 0.14 * sin(t * 6.3 + sin(t * 3.1));
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = p;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float t = TIME + own.x * 40.0;
	float h = 0.5 - 0.5 * p.y;
	float wide = 0.34 * sqrt(clamp((h - 0.16) * 5.0, 0.0, 1.0)) * pow(clamp(1.0 - (h - 0.16) / 0.72, 0.0, 1.0), 0.75) * (0.9 + 0.1 * sin(t * 9.0));
	float tongue = smoothstep(0.0, 0.10, wide - abs(p.x));
	float heart = smoothstep(0.05, 0.22, wide - abs(p.x) - smoothstep(0.3, 0.8, h) * 0.12);
	float around = pow(max(1.0 - length(p * vec2(1.0, 0.9) + vec2(0.0, 0.25)), 0.0), 2.4) * 0.55;
	float r = length(p);
	float light = pow(max(1.0 - r, 0.0), 2.6) * 0.9 + smoothstep(0.22, 0.10, r);
	float shape = mix(tongue + around, light, own.y);
	float white = mix(heart, smoothstep(0.17, 0.05, r), own.y);
	ALBEDO = mix(COLOR.rgb, vec3(1.0, 0.97, 0.9), white * 0.75);
	ALPHA = clamp(shape, 0.0, 1.0) * COLOR.a * clamp(own.z, 0.0, 1.0);
}"""

static var _shaders: Dictionary = {}
static var _earth_mesh: ArrayMesh

var _player: Player
var _radius := 4.0
var _seconds := 8.0
var _time := 0.0
var _seen := false  # that the duel is on
var _ends := INF  # when it began to sink
var _flare := 0.0
var _beat := -1.0
var _press := 0.0
var _warm := false
var _pieces: Array[Dictionary] = []  # {"node", "at", "up", "high", "wait", "out"}
var _bell: Node3D
var _swing := 0.0
var _earth: ShaderMaterial
var _mists: Array[ShaderMaterial] = []
var _flames: MultiMesh
var _lit: Array[float] = []  # per flame: when it is lit
var _lamps: Array[OmniLight3D] = []


static func register(api: ModApi) -> void:
	api.vfx({"id": "toll_grave", "play": _open})


static func _open(parent: Node3D, args: Dictionary) -> Node:
	var node: Node3D = load("res://mods/core/toll_grave.gd").new()
	parent.add_child(node)
	node.setup(args)
	return node


static func material(code: String) -> ShaderMaterial:
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	var mat := ShaderMaterial.new()
	mat.shader = _shaders[code]
	return mat


func setup(args: Dictionary) -> void:
	_warm = args.has("warmup")
	_radius = float(args.get("radius", 4.0))
	_seconds = float(args.get("seconds", 8.0))
	position = args.position
	rotation.y = float(args.get("yaw", 0.0))
	var world: Node = get_parent()
	while world and not world is World:
		world = world.get_parent()
	if world:
		_player = (world as World).players.get(int(args.get("peer", 0)))
	name = "TollGrave%d" % int(args.get("peer", 0))
	if not _warm:
		position = _ground(position, 14.0)
	_lay_earth()
	_lay_mist()
	_raise()
	_light()
	_process(0.0)
	if _warm:
		return
	_toll()
	Sfx.play_at("toll_earth", global_position)
	Fx._wave(get_parent(), [global_position + Vector3.UP * 0.1, Vector3.UP], _radius * 1.5, Color(SOUL, 0.75), 0.8,
		{"light": 1.0, "width": 0.16, "streaked": 0.4, "lined": 0.0, "lip": 0.3, "ragged": 0.7})


## The ground at a place, in this node's parent's space.
func _ground(at: Vector3, reach := SEARCH) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * SEARCH * 0.5, at + Vector3.DOWN * reach, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position if hit else Vector3(at.x, global_position.y, at.z)


## The ground under a place of this node's own space, as its own height.
func _low(x: float, z: float) -> float:
	return 0.0 if _warm else _ground(to_global(Vector3(x, 0.0, z))).y - global_position.y


func _lay_earth() -> void:
	const RINGS := 9
	const SIDES := 32
	var reach := _radius * 1.32
	var points := PackedVector3Array([Vector3(0.0, _low(0.0, 0.0), 0.0)])
	var uvs := PackedVector2Array([Vector2(0.5, 0.5)])
	for ring in range(1, RINGS + 1):
		for k in SIDES:
			var way := Vector2.from_angle(TAU * k / SIDES) * ring / RINGS
			points.append(Vector3(way.x * reach, _low(way.x * reach, way.y * reach), way.y * reach))
			uvs.append(way * 0.5 + Vector2(0.5, 0.5))
	var faces := PackedInt32Array()
	for k in SIDES:
		faces.append_array([0, 1 + k, 1 + (k + 1) % SIDES])
		for ring in RINGS - 1:
			var a := 1 + ring * SIDES + k
			var b := 1 + ring * SIDES + (k + 1) % SIDES
			faces.append_array([a, a + SIDES, b, b, a + SIDES, b + SIDES])
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for i in range(0, faces.size(), 3):
		var n := (points[faces[i + 2]] - points[faces[i]]).cross(points[faces[i + 1]] - points[faces[i]])
		if n.y < 0.0:
			n = -n
			var swap := faces[i + 1]
			faces[i + 1] = faces[i + 2]
			faces[i + 2] = swap
		for k in 3:
			normals[faces[i + k]] += n
	for i in points.size():
		normals[i] = normals[i].normalized()
		points[i] += normals[i] * 0.05
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_earth = material(EARTH)
	_earth.set_shader_parameter("soul", SOUL)
	_earth.render_priority = -1
	_sheet(mesh, _earth)


func _lay_mist() -> void:
	for k in 3:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * _radius * 2.7
		var mat := material(MIST)
		mat.set_shader_parameter("low", Color(0.30, 0.27, 0.45))
		mat.set_shader_parameter("high", Color(0.55, 0.72, 0.70))
		mat.set_shader_parameter("lift", k * 0.5)
		_mists.append(mat)
		_sheet(plane, mat).position.y = 0.22 + 0.36 * k


func _sheet(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _raise() -> void:
	for plan: Array in PLAN:
		var node := _piece(plan[0])
		if node == null:
			continue
		var a := deg_to_rad(float(plan[1]))
		var way := Vector3(-sin(a), 0.0, -cos(a))
		var at := way * _radius * float(plan[2])
		at.y = _low(at.x, at.z)
		# Its face to the middle; a fence stands along the border either way.
		node.rotation = Vector3(0.0, a + PI + deg_to_rad(float(plan[3])), deg_to_rad(randf_range(-4.0, 4.0)) if plan[0] not in ["gate", "lantern", "tomb"] else 0.0)
		var size := float(plan[4]) * float(LARGER.get(plan[0], 1.15 if plan[0] in GRAVES else 1.0))
		node.scale = Vector3.ONE * size
		if plan[0] == "gate":
			_bell = _piece("bell")
			if _bell:
				remove_child(_bell)
				node.add_child(_bell)
				_bell.position = BELL
		_pieces.append({"node": node, "at": at, "high": (node.mesh.get_aabb().end.y + DEEP) * size, "out": false,
			"wait": 0.12 + SPREAD * (absf(float(plan[1])) / 180.0 * 0.7 + randf() * 0.3), "kind": plan[0]})


		if plan[0] in GRAVES and absf(float(plan[1])) < 95.0 and float(plan[2]) < 1.1:
			_mound(at, way, a, _pieces[-1].wait)


## The earth heaped over whoever lies before a stone.
func _mound(at: Vector3, way: Vector3, turn: float, wait: float) -> void:
	var node := MeshInstance3D.new()
	var heap := SphereMesh.new()
	heap.radius = 0.5
	heap.height = 1.0
	heap.radial_segments = 14
	heap.rings = 7
	node.mesh = heap
	node.material_override = Palette.vessel(MOUND, 0.5, 0.4)
	add_child(node)
	var spot := at - way * 0.75
	spot.y = _low(spot.x, spot.z)
	node.rotation = Vector3(0.0, turn + randf_range(-0.12, 0.12), 0.0)
	node.scale = Vector3(0.75, 0.6, 1.25) * randf_range(0.9, 1.1)
	_pieces.append({"node": node, "at": spot, "high": 0.5, "out": true, "wait": maxf(wait - 0.1, 0.05), "kind": "mound"})


func _piece(piece: String) -> MeshInstance3D:
	var found := Models.parts(MODEL).get(piece, {}) as Dictionary
	if found.is_empty():
		return null
	var node := MeshInstance3D.new()
	node.mesh = found.mesh
	var high: float = found.mesh.get_aabb().end.y
	for i in node.mesh.get_surface_count():
		var paint := Models._surface_name(node.mesh, i)
		var color: Color = PAINT.get(paint, DARK_STONE if piece in ["gate", "mourner", "cross"] else STONE)
		node.set_surface_override_material(i, Palette.vessel(color, maxf(high, 0.5), 0.0 if paint != "body" else 0.3))
	# The camera is often outside the fence: what stands right before it is not drawn.
	node.visibility_range_begin = NEAR
	node.visibility_range_begin_margin = 0.3
	add_child(node)
	return node


func _light() -> void:
	var places: Array[Array] = []  # [at, size, color, a flame 0 or a wanderer 1, when, how far it wanders]
	for piece in _pieces:
		var node: Node3D = piece.node
		var base := Transform3D(node.basis, piece.at)
		if piece.kind == "candles":
			for tip: Vector3 in CANDLES:
				places.append([base * tip + Vector3.UP * 0.05, randf_range(0.26, 0.34), WARM, 0.0, piece.wait + RISE + randf() * 0.35, 0.0])
		elif piece.kind == "lantern":
			places.append([base * LANTERN + Vector3.UP * 0.08, 0.55, SOUL, 0.0, piece.wait + RISE + 0.1, 0.0])
			if _lamps.size() < 2:
				_lamp(base * LANTERN, SOUL, 6.5)
	for k in WISPS:
		var way := Vector2.from_angle(TAU * (k + randf()) / WISPS) * _radius * randf_range(0.55, 1.1)
		places.append([Vector3(way.x, _low(way.x, way.y) + randf_range(0.5, 2.3), way.y), randf_range(0.22, 0.5), SOUL if k % 3 else Color(0.62, 0.50, 0.95), 1.0,
			0.7 + randf() * 0.9, randf_range(0.5, 1.2)])
	_lamp(Vector3(0.0, 2.2, 0.0), DUSK, _radius * 1.2)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_flames = MultiMesh.new()
	_flames.transform_format = MultiMesh.TRANSFORM_3D
	_flames.use_colors = true
	_flames.use_custom_data = true
	_flames.mesh = quad
	_flames.instance_count = places.size()
	for i in places.size():
		var p: Array = places[i]
		_flames.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(p[1])), p[0]))
		_flames.set_instance_color(i, p[2])
		_flames.set_instance_custom_data(i, Color(randf(), p[3], 1.0 if _warm else 0.0, p[5]))
		_lit.append(float(p[4]))
	var all := MultiMeshInstance3D.new()
	all.multimesh = _flames
	all.material_override = material(FLAME)
	all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	all.custom_aabb = AABB(Vector3(-1.5, -0.5, -1.5) * _radius, Vector3(3.0, 1.5, 3.0) * _radius)
	add_child(all)


func _lamp(at: Vector3, color: Color, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.4
	lamp.light_energy = 0.0
	add_child(lamp)
	_lamps.append(lamp)


func _toll() -> void:
	_swing = 1.0
	_beat = 0.0
	Sfx.play_at("toll_bell", global_position + Vector3.UP * 2.0)


## He has won it: the light breaks out of the ground, and what was the other's goes over to him.
func win() -> void:
	if _ends < INF:
		return
	_ends = _time + FLARE * 0.55
	_flare = 1.0
	_toll()
	Fx._wave(get_parent(), [global_position + Vector3.UP * 0.12, Vector3.UP], _radius * 1.35, Color(SOUL, 0.9), 0.9,
		{"light": 1.0, "width": 0.2, "streaked": 0.5, "lined": 0.0, "lip": 0.4, "ragged": 0.6})
	if is_instance_valid(_player):
		var motes := FxMotes.of(get_parent())
		for i in FxMotes.some(46.0, global_position):
			var way := Vector2.from_angle(randf() * TAU) * _radius * randf_range(0.2, 1.0)
			var from := to_global(Vector3(way.x, 0.2, way.y))
			var life := randf_range(0.45, 0.85)
			var to := (_player.middle() - from) / life
			motes.puff(from, to + Vector3.UP * randf_range(0.5, 2.0), Color(SOUL if i % 4 else Color(0.66, 0.55, 0.95), 0.34), life, 0.14, 0.34, 0.0, 0.0, 0.8, randf() * 0.35)


func _process(delta: float) -> void:
	_time += delta
	_flare = maxf(_flare - delta / FLARE, 0.0)
	_watch()
	var gone := clampf((_time - _ends) / SINK, 0.0, 1.0) if _ends < INF else 0.0
	if gone >= 1.0:
		queue_free()
		return
	var grown := 1.0 if _warm else smoothstep(0.0, 0.7, _time)
	_earth.set_shader_parameter("grown", grown)
	_earth.set_shader_parameter("fade", 1.0 - gone)
	_earth.set_shader_parameter("flare", _flare)
	if _beat >= 0.0:
		_beat += delta * 0.9
		if _beat > 1.3:
			_beat = -1.0
	_earth.set_shader_parameter("beat", maxf(_beat, 0.0))
	for mat in _mists:
		mat.set_shader_parameter("amount", (1.0 if _warm else smoothstep(0.3, 1.5, _time)) * (1.0 - gone) * float(Settings.values.effects_intensity))
	for piece in _pieces:
		_move(piece, gone)
	_burn(gone)
	if _bell:
		_swing = maxf(_swing - delta * 0.16, 0.0)
		_bell.rotation.x = sin(_time * 4.6) * 0.62 * _swing * _swing
	_press -= delta
	if _press <= 0.0 and not _warm and gone <= 0.0:
		_press = GroundMarks.LIFE * 0.6
		GroundMarks.press(global_position, _radius * 1.1 * maxf(grown, 0.4))


## The duel ends with its mark on him, sooner than its time if the other falls or he does.
func _watch() -> void:
	if _warm or _ends < INF:
		return
	var on := is_instance_valid(_player) and _player.alive and _player.effects.has(Effects.index_of("toll_duel"))
	_seen = _seen or on
	if not on and (_seen or _time > 1.5) or _time > _seconds + 0.5:
		# A win is told of apart, and may come a moment after the end.
		_ends = _time + 0.25


func _move(piece: Dictionary, gone: float) -> void:
	var node: MeshInstance3D = piece.node
	var up := 1.0
	if not _warm:
		var t := clampf((_time - piece.wait) / RISE, 0.0, 1.0)
		up = 1.0 - pow(1.0 - t, 3.0) * (1.0 - 1.9 * t)  # a little too far, and back
		if t > 0.0 and not piece.out:
			piece.out = true
			_break_out(piece)
	var late := clampf(gone * 1.5 - 0.5 * fmod(float(piece.wait) * 7.0, 1.0), 0.0, 1.0)
	up -= late * late
	node.visible = up > 0.01
	node.position = piece.at + Vector3.DOWN * float(piece.high) * (1.0 - up)


## Earth flies where one comes through.
func _break_out(piece: Dictionary) -> void:
	if piece.kind == "candles":
		return
	var motes := FxMotes.of(get_parent())
	var at := to_global(piece.at)
	for i in FxMotes.some(3.0, at):
		var way := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
		motes.puff(at + way * 0.3, way * 1.6 + Vector3.UP * randf_range(0.5, 1.4), Color(0.24, 0.20, 0.23, 0.34), randf_range(0.6, 1.0), 0.25, 1.0, 3.0, 0.2)
	for i in FxMotes.some(4.0, at):
		var way := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
		motes.bit(at + way * 0.2, way * 2.4 + Vector3.UP * randf_range(2.5, 5.0), Color(0.15, 0.125, 0.14), Vector3.ONE * randf_range(0.04, 0.11), 1.1, at.y + 0.03)


func _burn(gone: float) -> void:
	if _warm:
		return
	for i in _lit.size():
		var own := _flames.get_instance_custom_data(i)
		var lit := smoothstep(0.0, 0.3, _time - _lit[i]) * (1.0 - smoothstep(0.0, 0.5, gone)) * (1.0 + _flare * 0.7)
		if not is_equal_approx(own.b, lit):
			own.b = lit
			_flames.set_instance_custom_data(i, own)
	var shine := smoothstep(0.4, 1.2, _time) * (1.0 - gone)
	for i in _lamps.size():
		_lamps[i].light_energy = shine * (0.9 + 0.12 * sin(_time * 7.0 + i * 2.0) + _flare * 2.5) * (1.1 if i < _lamps.size() - 1 else 0.45)
