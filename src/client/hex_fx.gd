extends RefCounted
## Client: what Hex (mods/core/hex.gd) looks like when it fires, leaps and strikes. A cold, heavy machine: steel,
## white-blue sparks, hot metal that cools, dust, casings and short hard light, and none of the ghost liquid of the
## ghostly heroes. Every effect is a VfxDef of its own, so a mod can redraw or recolour one (docs/modding.md); what is
## thrown about lives in FxMotes. Looks only.

## White-blue of a fresh spark, the orange it may cool to, and what the ground, the guns and the vents give off.
const COLD := Color(0.45, 0.7, 1.0)
const EMBER := Color(1.0, 0.4, 0.09)
const DUST := Color(0.4, 0.37, 0.335, 0.75)
const SMOKE := Color(0.13, 0.14, 0.165, 0.75)
const STEAM := Color(0.74, 0.8, 0.88, 0.55)
const BRASS := Color(0.34, 0.25, 0.1)
## A bit's alpha is how hot it leaves (mote_bit.gdshader): stone is cold.
const STONE := Color(0.1, 0.1, 0.112, 0.0)

## How far behind its muzzle the guns throw out their casings, metres, of the machine at its size (hex.gd SIZE).
const BREECH := 0.35
## The rails of the rail turret, from the muzzle back, and half the gap between them, as modelled
## (tools/blender/spider_robot.py): times the size it is drawn at.
const RAILS := 0.78
const RAIL_GAP := 0.046
## Metres beside the rail's line at which it still shows a body it went through (hex.gd catches them so).
const RAIL_WIDE := 0.35
## Seconds the overrun's wave takes to reach the end of its circle.
const WAVE_TIME := 0.22
## Vents on the body at rest: the pack on its back and the sides of the hull, with the way each blows.
const VENTS: Array = [[Vector3(0.11, 0.97, 0.66), Vector3(0.2, 1.0, 0.5)], [Vector3(-0.11, 0.97, 0.66), Vector3(-0.2, 1.0, 0.5)],
	[Vector3(0.56, 0.98, 0.14), Vector3(1.0, 0.6, 0.2)], [Vector3(-0.56, 0.98, 0.14), Vector3(-1.0, 0.6, 0.2)]]
## Where a wreck shorts out: the hips of the legs, the ring under the turret and the pack, with the way the sparks fly.
const WIRES: Array = [[Vector3(-0.5, 0.86, -0.52), Vector3(-0.8, 0.3, -0.6)], [Vector3(0.5, 0.86, -0.52), Vector3(0.8, 0.3, -0.6)],
	[Vector3(-0.68, 0.86, 0.0), Vector3(-1.0, 0.35, 0.0)], [Vector3(0.68, 0.86, 0.0), Vector3(1.0, 0.35, 0.0)],
	[Vector3(-0.5, 0.86, 0.52), Vector3(-0.8, 0.3, 0.6)], [Vector3(0.5, 0.86, 0.52), Vector3(0.8, 0.3, 0.6)],
	[Vector3(0.16, 1.2, -0.12), Vector3(0.3, 1.0, -0.3)], [Vector3(-0.1, 1.05, 0.7), Vector3(-0.1, 0.8, 0.7)]]

const SHADERS := {
	"core": """shader_type spatial;
// The rail's line: a strip turned to the camera, blinding in the middle, thinning as it ages.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;
uniform vec4 color : source_color;
uniform float width = 0.08;
uniform float age = 0.0;
uniform float bright = 1.0;
void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 side = cross(way, CAMERA_POSITION_WORLD - at);
	side = dot(side, side) > 0.000001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	float wide = max(width * (1.0 - 0.75 * age), length(CAMERA_POSITION_WORLD - at) * 0.0016);
	VERTEX = (VIEW_MATRIX * vec4(at + side * (UV.y * 2.0 - 1.0) * wide * 0.5, 1.0)).xyz;
}
void fragment() {
	float across = clamp(1.0 - abs(UV.y * 2.0 - 1.0), 0.0, 1.0);
	float left = 1.0 - age;
	ALBEDO = (color.rgb * across * across * 2.2 + vec3(3.2) * smoothstep(0.55, 0.95, across)) * left * left * bright;
}
""",
	"ion": """shader_type spatial;
// The air the rail has split: two strands that wind round its line, widen, drift up and break apart.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;
uniform vec4 color : source_color;
uniform float age = 0.0;

varying float seen;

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
	// VERTEX: the point of the line; NORMAL: its way; UV.x: metres along it; UV2.x: the strand's turn.
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 a = normalize(cross(way, abs(way.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 b = cross(way, a);
	float s = UV.x;
	float turn = s * 6.5 + UV2.x + age * 3.5;
	float radius = (0.07 + 0.27 * sqrt(clamp(age, 0.0, 1.0))) * (0.6 + 0.8 * noise(vec2(s * 1.3, UV2.x)));
	vec3 round_way = a * cos(turn) + b * sin(turn);
	vec3 point = at + round_way * radius + vec3(0.0, age * age * 0.16, 0.0)
		+ (b * (noise(vec2(s * 0.9, age * 2.0 + UV2.x)) - 0.5) + a * (noise(vec2(s * 0.7 + 5.0, age * 2.0)) - 0.5)) * age * 0.3;
	vec3 along = way + (b * cos(turn) - a * sin(turn)) * radius * 6.5;
	vec3 side = cross(along, CAMERA_POSITION_WORLD - point);
	side = dot(side, side) > 0.000001 ? normalize(side) : a;
	float wide = 0.03 + 0.09 * age;
	// Seen along the line it would pile up over the crosshair: faint there, for its shooter most of all.
	seen = 1.0 - 0.8 * smoothstep(0.9, 0.995, abs(dot(way, normalize(CAMERA_POSITION_WORLD - point))));
	VERTEX = (VIEW_MATRIX * vec4(point + side * (UV.y * 2.0 - 1.0) * wide, 1.0)).xyz;
}

void fragment() {
	float across = clamp(1.0 - abs(UV.y * 2.0 - 1.0), 0.0, 1.0);
	float grain = noise(vec2(UV.x * 3.5, UV2.x * 7.0 + 1.0));
	// It dissolves in patches.
	float there = smoothstep(age * 1.15 - 0.2, age * 1.15 + 0.1, grain);
	vec3 c = mix(vec3(1.4, 1.7, 2.0), color.rgb * 0.8, smoothstep(0.0, 0.3, age));
	ALBEDO = c * across * there * (1.0 - age) * (1.0 - age * 0.4) * 1.3 * seen;
}
""",
	"hole": """shader_type spatial;
// Metal or stone struck white-hot: a scorched hole with a rim that cools from white through orange to dull red, or with
// `claws` the short scratches a claw leaves. Lies on the surface.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform float age = 0.0;
uniform float seed = 0.0;
uniform bool claws = false;
uniform float bright = 1.0;

float hash(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float heat;
	float soot;
	if (claws) {
		float line = 0.0;
		for (int i = 0; i < 3; i++) {
			float n = float(i);
			float off = (n - 1.0) * 0.34 + (hash(seed + n) - 0.5) * 0.12;
			float long_ = 0.55 + 0.4 * hash(seed + n * 3.1);
			float bend = (hash(seed + n * 5.3) - 0.5) * 0.3 * p.x * p.x;
			float thick = 0.07 * clamp(1.0 - abs(p.x) / long_, 0.0, 1.0);
			line = max(line, 1.0 - smoothstep(thick * 0.5, thick + 0.01, abs(p.y - off - bend)));
		}
		heat = line;
		soot = line * 0.8;
	} else {
		float a = atan(p.y, p.x + 0.00001);
		float ragged = 0.07 * sin(a * 5.0 + seed) + 0.05 * sin(a * 11.0 + seed * 2.3);
		float r = length(p) + ragged;
		heat = smoothstep(0.14, 0.27, r) * (1.0 - smoothstep(0.3, 0.55, r));
		// Cracks of heat running out of it.
		float crack = 1.0 - smoothstep(0.0, 0.09, abs(sin(a * 4.0 + seed * 3.0 + r * 6.0)));
		heat = max(heat, crack * (1.0 - smoothstep(0.35, 0.95, r)) * 0.8);
		soot = max((1.0 - smoothstep(0.2, 0.34, r)), (1.0 - smoothstep(0.3, 0.9, r)) * 0.7);
	}
	float cool = clamp(age * 1.25, 0.0, 1.0);
	vec3 hot = mix(vec3(2.6, 2.4, 2.2), vec3(2.2, 0.75, 0.14), smoothstep(0.0, 0.25, cool));
	hot = mix(hot, vec3(0.45, 0.04, 0.01), smoothstep(0.25, 0.85, cool));
	float glow = heat * (1.0 - smoothstep(0.55, 1.0, age)) * bright;
	float fade = 1.0 - smoothstep(0.7, 1.0, age);
	ALBEDO = mix(vec3(0.012, 0.011, 0.012), hot, clamp(glow, 0.0, 1.0));
	ALPHA = clamp(max(soot * 0.85, glow), 0.0, 1.0) * fade;
}
""",
	"ring": """shader_type spatial;
// A front of light running over the ground to the edge of an area, and the edge held faint for a moment after it: what
// it shows is what it reaches. UV: -1 to 1 across the circle.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 color : source_color;
uniform float front = 0.0;
uniform float fade = 1.0;
uniform float metres = 5.0;

void fragment() {
	float r = length(UV) * metres;
	float at = front * metres;
	float band = smoothstep(at - 1.1, at, r) * (1.0 - smoothstep(at, at + 0.12, r));
	float edge = smoothstep(metres - 0.16, metres - 0.05, r) * (1.0 - smoothstep(metres - 0.03, metres + 0.02, r));
	float lit = band * band * band * (1.0 - front * 0.55) * 0.9 + edge * step(0.999, front) * 0.45;
	ALBEDO = color.rgb * lit * fade;
}
""",
	"mark": """shader_type spatial;
// Where the shell will come down: a thin ring exactly as wide as the burst, four ticks turning on it, and a second ring
// that closes on the middle as the shell nears. UV: -1 to 1 across the circle.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 color : source_color;
uniform float left = 1.0;
uniform float metres = 5.0;
uniform float shown = 1.0;

void fragment() {
	float r = length(UV) * metres;
	float a = atan(UV.y, UV.x + 0.00001) + TIME * 0.7;
	float edge = 1.0 - smoothstep(0.03, 0.08, abs(r - (metres - 0.06)));
	float dashes = 0.45 + 0.55 * step(0.35, fract(a * 16.0 / TAU));
	float tick = (1.0 - smoothstep(0.05, 0.09, abs(fract(a * 4.0 / TAU) - 0.5) * r * TAU / 4.0))
		* step(metres - 0.8, r) * step(r, metres);
	float closing = 1.0 - smoothstep(0.02, 0.07, abs(r - max(metres * left, 0.25)));
	float middle = 1.0 - smoothstep(0.1, 0.18, r);
	float inside = smoothstep(metres * 0.6, metres, r) * step(r, metres) * 0.07;
	float lit = edge * dashes * 0.9 + tick * 0.9 + closing * 0.55 + middle + inside;
	ALBEDO = color.rgb * lit * shown;
}
""",
	"cracks": """shader_type spatial;
// The ground split by the overrun: cracks that open as the blow reaches them, white-hot for a moment, then dark, then
// gone. UV.x: share of the radius from the middle; UV.y: across the crack.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color;
uniform float age = 0.0;
uniform float run = 0.22;
uniform float bright = 1.0;

void fragment() {
	float since = age - UV.x * run;
	if (since < 0.0) {
		discard;
	}
	float across = clamp(1.0 - abs(UV.y * 2.0 - 1.0), 0.0, 1.0);
	float hot = exp(-since * 7.0);
	vec3 c = mix(vec3(0.008, 0.009, 0.012), color.rgb * 2.2 + vec3(0.5), clamp(hot * smoothstep(0.45, 0.95, across) * bright, 0.0, 1.0));
	ALBEDO = c;
	ALPHA = smoothstep(0.0, 0.3, across) * (1.0 - smoothstep(1.1, 1.9, age));
}
""",
	"slab": """shader_type spatial;
// Ground heaved up by the overrun: a jagged slab that bursts out as the wave passes and sinks back. Instance custom:
// (seconds until it rises, height, seed).
render_mode skip_vertex_transform, specular_disabled;
uniform float age = 0.0;

void vertex() {
	float since = age - INSTANCE_CUSTOM.x;
	float up = clamp(since / 0.09, 0.0, 1.0);
	// Out past its height and back, then into the ground again.
	float over = 1.0 + 0.35 * sin(clamp(since / 0.22, 0.0, 1.0) * 3.14159);
	float sunk = smoothstep(0.55, 1.15, since);
	vec3 p = VERTEX;
	p.y = p.y * INSTANCE_CUSTOM.y * up * over - sunk * (INSTANCE_CUSTOM.y + 0.15);
	if (since < 0.0 || since > 1.15) {
		p = vec3(0.0);
	}
	mat4 seen = VIEW_MATRIX * MODEL_MATRIX;
	VERTEX = (seen * vec4(p, 1.0)).xyz;
	NORMAL = normalize((seen * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
""",
}

static var _shaders: Dictionary = {}
static var _glow: StandardMaterial3D
static var _slab: ArrayMesh

## Which barrel's side the next casing of the twin guns leaves from.
var _side := 1.0


## Where Hex's effects of this player hang; null where nothing is drawn (a bot).
static func root(p: Player) -> Node3D:
	return null if p.world.is_bot else p.world.fx_root()


func register(api: ModApi) -> void:
	api.ground_mark({"id": "hex_cracks", "shape": "crack", "size": 14.0, "color": Color(0.03, 0.03, 0.036, 0.95),
		"life": 24.0, "fade": 0.5, "count": 16})
	var light := Color(0.55, 0.82, 1.0)
	api.vfx({"id": "hex_tracer", "color": Color(0.66, 0.84, 1.0), "play": _draw_shot})
	api.vfx({"id": "hex_round", "color": Color(0.82, 0.88, 1.0), "play": _draw_round})
	api.vfx({"id": "hex_rail_charge", "color": light, "play": _draw_rail_charge})
	api.vfx({"id": "rail_beam", "color": light, "play": _draw_rail})
	api.vfx({"id": "hex_mortar_fire", "color": light, "play": _draw_mortar_fire})
	api.vfx({"id": "hex_shell_trail", "color": Color(0.5, 0.54, 0.6, 0.45), "play": _draw_shell_trail})
	api.vfx({"id": "hex_mortar_mark", "color": light, "play": _draw_mortar_mark})
	api.vfx({"id": "hex_mortar_blast", "color": Color(1.0, 0.66, 0.36), "play": _draw_mortar_blast})
	api.vfx({"id": "hex_push_off", "color": COLD, "play": _draw_push_off})
	api.vfx({"id": "hex_landing", "color": COLD, "play": _draw_landing})
	api.vfx({"id": "hex_smear", "color": Color(0.42, 0.58, 0.76), "play": _draw_smear})
	api.vfx({"id": "hex_overrun", "color": light, "play": _draw_overrun})
	api.vfx({"id": "hex_overrun_burst", "color": light, "play": _draw_overrun_burst})
	api.vfx({"id": "hex_vent", "color": STEAM, "play": _draw_vent})
	api.vfx({"id": "hex_short", "color": COLD, "play": _draw_short})
	api.vfx({"id": "hex_collapse", "color": DUST, "play": _draw_collapse})
	api.vfx({"id": "hex_warm", "play": _draw_unmet})


## CharacterDef.rig "attach": what the machine shows by itself, in a child of its rig.
func attach(rig: WalkerRig) -> void:
	var gear := Gear.new()
	gear.name = "WalkerGear"
	gear.rig = rig
	rig.add_child(gear)


# --- Shared --------------------------------------------------------------------

static func _world(parent: Node) -> World:
	return parent.get_parent() as World


static func _ray(parent: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	if not parent.is_inside_tree() or from.is_equal_approx(to):
		return {}
	return parent.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


## The height of the ground under `at`, at most `deep` metres down; far below where there is none.
static func _floor(parent: Node3D, at: Vector3, deep: float = 6.0) -> float:
	var hit := _ray(parent, at + Vector3.UP * 0.1, at + Vector3.DOWN * deep)
	return (hit.position as Vector3).y + 0.01 if not hit.is_empty() else -1.0e6


static func _jitter(by: float) -> Vector3:
	return Vector3(randf_range(-by, by), randf_range(-by, by), randf_range(-by, by))


## Two ways lying on the surface with this normal.
static func _flat(normal: Vector3) -> Array[Vector3]:
	var a := normal.cross(Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT).normalized()
	return [a, normal.cross(a)]


## A way along the surface with this normal, turned by `angle`.
static func _round(normal: Vector3, angle: float) -> Vector3:
	var axes := _flat(normal)
	return axes[0] * cos(angle) + axes[1] * sin(angle)


static func _material(name: String) -> ShaderMaterial:
	if not _shaders.has(name):
		var shader := Shader.new()
		shader.code = SHADERS[name]
		_shaders[name] = shader
	var m := ShaderMaterial.new()
	m.shader = _shaders[name]
	return m


## A mesh of an effect that stays for `seconds`; `step` gets its age, 0 to 1, every frame.
static func _lasting(parent: Node3D, mesh: Mesh, material: Material, seconds: float, step: Callable) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var tween := mi.create_tween()
	tween.tween_method(step, 0.0, 1.0, seconds)
	tween.tween_callback(mi.queue_free)
	return mi


static func _param(material: ShaderMaterial, name: String) -> Callable:
	return func(v: float) -> void: material.set_shader_parameter(name, v)


## Sparks thrown off a surface: along `lean` and out of it, white-blue with some that are orange.
static func _scatter(motes: FxMotes, at: Vector3, normal: Vector3, lean: Vector3, count: int, slow: float, fast: float,
		color: Color, size: float = 1.0) -> void:
	for i in count:
		var way := (lean + normal * 0.7 + _jitter(0.85)).normalized()
		motes.spark(at + normal * 0.03, way * randf_range(slow, fast), color if randf() < 0.6 else EMBER,
			randf_range(0.12, 0.4), 0.016 * size, 0.028, 14.0, 2.5)


## Chips of the ground thrown up.
static func _chips(motes: FxMotes, at: Vector3, normal: Vector3, count: int, speed: float, floor_y: float,
		size: float = 1.0) -> void:
	for i in count:
		var way := (normal + _jitter(0.9)).normalized()
		var side := randf_range(0.035, 0.085) * size
		motes.bit(at + normal * 0.05, way * randf_range(speed * 0.4, speed), STONE,
			Vector3(side, side * randf_range(0.5, 1.0), side * randf_range(0.6, 1.4)), randf_range(0.8, 1.6), floor_y, 16.0, 16.0)


## A circle of the ground `radius` wide round `center`, following what lies under it along `normal`. UV: -1 to 1.
static func _disc(parent: Node3D, center: Vector3, normal: Vector3, radius: float, segments: int = 48) -> ArrayMesh:
	var axes := _flat(normal)
	var rings := [0.0, 0.3, 0.55, 0.75, 0.9, 1.0, 1.04]
	var rows: Array = []
	for share: float in rings:
		var row: Array = []
		for i in segments + 1:
			var a := TAU * i / segments
			var flat := Vector2(cos(a), sin(a)) * share
			var at := center + (axes[0] * flat.x + axes[1] * flat.y) * radius
			var hit := _ray(parent, at + normal * 2.2, at - normal * 3.0)
			if not hit.is_empty():
				at = hit.position
			row.append([at + normal * 0.07, flat])
		rows.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings.size() - 1:
		for i in segments:
			for corner: Array in [rows[r][i], rows[r + 1][i], rows[r + 1][i + 1], rows[r][i], rows[r + 1][i + 1], rows[r][i + 1]]:
				st.set_uv(corner[1])
				st.add_vertex(corner[0])
	return st.commit()


## A front of light running out to `radius` in `seconds`, and the edge it leaves.
static func _ring(parent: Node3D, center: Vector3, normal: Vector3, radius: float, seconds: float, color: Color) -> Node:
	var m := _material("ring")
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("metres", radius)
	var whole := seconds + 0.5
	return _lasting(parent, _disc(parent, center, normal, radius), m, whole, func(k: float) -> void:
		var share := clampf(k * whole / seconds, 0.0, 1.0)
		m.set_shader_parameter("front", 1.0 - (1.0 - share) * (1.0 - share) if share < 1.0 else 1.0)
		m.set_shader_parameter("fade", 1.0 - smoothstep(seconds, whole, k * whole)))


## A hole burnt into a surface, or the scratches of a claw along `along`.
static func _hole(parent: Node3D, at: Vector3, normal: Vector3, size: float, seconds: float, claws: bool = false,
		along: Vector3 = Vector3.ZERO) -> Node:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var m := _material("hole")
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("claws", claws)
	m.set_shader_parameter("bright", lerpf(0.5, 1.0, Access.flash()))
	var node := _lasting(parent, quad, m, seconds, _param(m, "age"))
	var x := along - normal * along.dot(normal)
	x = x.normalized() if x.length_squared() > 0.01 else _round(normal, randf() * TAU)
	node.transform = Transform3D(Basis(x, normal.cross(x), normal), at + normal * 0.015)
	return node


## For the warm-up of a match alone: what the others draw only where a shot or a blow meets a surface.
func _draw_unmet(parent: Node3D, args: Dictionary) -> Node:
	_hole(parent, args.position, Vector3.UP, 1.0, 1.0)
	return _ring(parent, args.position, Vector3.UP, 1.0, 1.0, args.color)


# --- The guns ------------------------------------------------------------------

func _draw_shot(parent: Node3D, args: Dictionary) -> Node:
	return _fire(parent, args, false)


func _draw_round(parent: Node3D, args: Dictionary) -> Node:
	return _fire(parent, args, true)


## One round of the guns or of the rotary: the flash and the tongue of fire at the muzzle, the casing, the tracer, and
## what it does where it ends.
func _fire(parent: Node3D, args: Dictionary, rotary: bool) -> Node:
	var from: Vector3 = args.get("from", args.position)
	var to: Vector3 = args.get("to", args.position)
	if from.distance_to(to) < 0.05:
		return null
	var color: Color = args.color
	var size := float(args.size)
	var shine := float(args.shine)
	var way := from.direction_to(to)
	var motes := FxMotes.of(parent)
	var world := _world(parent)
	var body := false
	if world and world.enemy_view:
		var met: Array = world.enemy_view.ray_hit(from, to + way * 0.6)
		if int(met[1]) >= 0:
			body = true
			to = (met[0] as Vector3) - way * world.enemy_view.radius_of(met[1]) * 0.7
			way = from.direction_to(to)
	var flash := Color(color, Access.flash() * shine)
	var muzzle := from + way * 0.07
	# Wide: from the shoulder the turret hides its middle, and the rays have to show round it.
	motes.star(muzzle + Vector3.UP * (0.07 if rotary else 0.0), flash,
		(randf_range(1.15, 1.55) if rotary else randf_range(0.85, 1.2)) * size, 0.05 if rotary else 0.06)
	for i in 3 if rotary else 2:
		motes.spark(muzzle, (way + _jitter(0.14)).normalized() * randf_range(9.0, 17.0), color.lerp(EMBER, randf() * 0.8),
			randf_range(0.04, 0.07), 0.055 * size, 0.022, 0.0, 9.0)
	# The muzzle brake blows out to both sides and up.
	var aside := way.cross(Vector3.UP)
	aside = aside.normalized() if aside.length_squared() > 0.01 else Vector3.RIGHT
	for i in FxMotes.some(4.0, from):
		var out := (aside * (1.0 if i % 2 else -1.0) + Vector3.UP * randf_range(0.2, 0.7) + _jitter(0.2)).normalized()
		motes.spark(muzzle - way * 0.1, out * randf_range(6.0, 11.0) * (1.25 if rotary else 1.0), color.lerp(EMBER, randf()),
			randf_range(0.05, 0.13 if rotary else 0.11), 0.035 * size, 0.03, 8.0, 7.0)
	if not rotary or randf() < 0.5:
		motes.lamp(muzzle + way * 0.15, color, 2.4 * shine, 5.0, 0.07)
	if randf() < FxMotes.share(from) * 0.4:
		motes.puff(muzzle, way * randf_range(0.6, 1.4) + _jitter(0.2), Color(SMOKE, 0.3), randf_range(0.35, 0.6), 0.07,
			0.34 * size, 4.0, 0.5)
	# Thin and fast: a round is seen for a few frames, its line for none.
	motes.tracer(from + way * 0.12, to, Color(color.lerp(EMBER, 0.18 if rotary else 0.0), 0.75 + 0.25 * shine),
		(0.042 if rotary else 0.058) * size, 260.0 if rotary else 340.0, 3.2 if rotary else 5.0)
	_casing(parent, motes, from, way, rotary, size)
	if body:
		for i in FxMotes.some(5.0, to):
			motes.spark(to, (-way * 0.7 + _jitter(1.0)).normalized() * randf_range(2.5, 7.5), color if i % 3 else EMBER,
				randf_range(0.1, 0.3), 0.016 * size, 0.028, 12.0, 3.0)
		for i in FxMotes.some(2.0, to):
			motes.spark(to, (way + _jitter(0.4)).normalized() * randf_range(5.0, 10.0), color, randf_range(0.08, 0.18),
				0.014 * size, 0.035, 6.0, 4.0)
		motes.star(to, Color(color, 0.8 * flash.a), 0.34 * size, 0.06)
		return motes
	var hit := _ray(parent, to - way * 0.5, to + way * 0.5)
	if hit.is_empty():
		return motes
	var n: Vector3 = hit.normal
	var at: Vector3 = hit.position
	_scatter(motes, at, n, way.bounce(n) * 0.7, FxMotes.some(5.0 if rotary else 9.0, at), 3.0, 9.0, color, 1.5 * size)
	motes.star(at + n * 0.08, Color(color, flash.a), (0.42 if rotary else 0.6) * size, 0.06)
	for i in FxMotes.some(0.8 if rotary else 1.6, at):
		motes.puff(at + n * 0.2, n * randf_range(0.8, 2.0) + _jitter(0.35), DUST, randf_range(0.6, 1.0), 0.22 * size,
			randf_range(0.7, 1.05) * size, 3.5, 0.25)
	_chips(motes, at, n, FxMotes.some(0.6 if rotary else 1.2, at), 3.5, at.y - (0.0 if n.y > 0.7 else 3.0), 0.7 * size)
	return motes


func _casing(parent: Node3D, motes: FxMotes, from: Vector3, way: Vector3, rotary: bool, size: float) -> void:
	if FxMotes.some(1.0, from) == 0:
		return
	var side := way.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.01 else Vector3.RIGHT
	var over := side.cross(way)
	_side = -_side
	var out := side * (1.0 if rotary else _side)
	var breech := from - way * BREECH + out * 0.13
	motes.bit(breech, out * randf_range(1.3, 2.4) + over * randf_range(1.5, 2.6) - way * randf_range(0.0, 0.9),
		Color(BRASS, 0.4), Vector3(0.024, 0.024, 0.066) * size, 1.3, _floor(parent, breech), 15.0, 19.0)


# --- The rail ------------------------------------------------------------------

## Light gathering along the rails while the turret comes up. args: rig (WalkerRig or null), seconds.
func _draw_rail_charge(parent: Node3D, args: Dictionary) -> Node:
	var charge := Charge.new()
	charge.rig = args.get("rig") as WalkerRig
	charge.at = args.position
	charge.color = args.color
	charge.seconds = maxf(float(args.get("seconds", WalkerRig.SWAP_TIME)) * float(args.duration), 0.05)
	parent.add_child(charge)
	return charge


## The shot: a blinding line, the air it split winding round it, a blow of sparks and smoke at the muzzle, a glowing
## hole where it ends, and a burst out of the back of every body it went through.
func _draw_rail(parent: Node3D, args: Dictionary) -> Node:
	var from: Vector3 = args.get("from", args.position)
	var to: Vector3 = args.get("to", args.position)
	if from.distance_to(to) < 0.1:
		return null
	var color: Color = args.color
	var size := float(args.size)
	var time := float(args.duration)
	var shine := float(args.shine)
	var flash := Access.flash()
	var way := from.direction_to(to)
	var motes := FxMotes.of(parent)
	var length := from.distance_to(to)
	var line := _strip(from, way, length, 2.0, [0.0])
	for part: Array in [[0.085 * size, 0.3, 1.0], [0.55 * size, 0.16, 0.22]]:  # the line, and the glare round it
		var m := _material("core")
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("width", part[0])
		m.set_shader_parameter("bright", float(part[2]) * shine * lerpf(0.5, 1.0, flash))
		_unculled(_lasting(parent, line, m, float(part[1]) * time, _param(m, "age")))
	var ion := _material("ion")
	ion.set_shader_parameter("color", color)
	var trail := _lasting(parent, _strip(from, way, length, maxf(0.14, length / 420.0), [0.0, PI]), ion, 1.25 * time,
		_param(ion, "age"))
	_unculled(trail)
	# The muzzle: a flash, fire thrown on, jets out of both sides and smoke that hangs.
	var side := _flat(way)[0]
	motes.star(from + way * 0.1, Color(color, flash * shine), 2.1 * size, 0.1)
	motes.lamp(from + way * 0.3, color, 4.5 * shine, 9.0, 0.2)
	for i in FxMotes.some(12.0, from):
		motes.spark(from, (way + _jitter(0.2)).normalized() * randf_range(10.0, 24.0), color, randf_range(0.08, 0.2),
			0.022 * size, 0.022, 4.0, 6.0)
	for way_out: Vector3 in [side, -side]:
		for i in FxMotes.some(5.0, from):
			motes.spark(from - way * 0.2, (way_out + _jitter(0.25)).normalized() * randf_range(5.0, 11.0), color.lerp(EMBER, randf()),
				randf_range(0.1, 0.22), 0.02 * size, 0.025, 6.0, 7.0)
		motes.puff(from - way * 0.15, way_out * 2.2 + _jitter(0.3), SMOKE, 0.9, 0.12, 0.7 * size, 3.5, 0.3)
	for i in FxMotes.some(5.0, from):
		motes.puff(from + way * randf_range(0.0, 0.5), way * randf_range(1.0, 4.0) + _jitter(0.4), SMOKE,
			randf_range(0.8, 1.4) * time, 0.14, randf_range(0.55, 0.85) * size, 3.0, 0.25)
	_rail_end(parent, motes, to, way, color, size, time, shine)
	_rail_bodies(parent, motes, from, way, length, color, size)
	return trail


func _rail_end(parent: Node3D, motes: FxMotes, to: Vector3, way: Vector3, color: Color, size: float, time: float,
		shine: float) -> void:
	var hit := _ray(parent, to - way * 0.6, to + way * 0.6)
	if hit.is_empty():
		return
	var at: Vector3 = hit.position
	var n: Vector3 = hit.normal
	_hole(parent, at, n, 0.95 * size, 2.4 * time)
	motes.star(at + n * 0.1, Color(color, Access.flash() * shine), 1.1 * size, 0.1)
	motes.lamp(at + n * 0.4, color, 3.0 * shine, 6.0, 0.25)
	_scatter(motes, at, n, way.bounce(n) * 0.4, FxMotes.some(22.0, at), 4.0, 12.0, color, 1.3 * size)
	for i in FxMotes.some(6.0, at):
		motes.puff(at + n * 0.1, (n + _jitter(0.7)).normalized() * randf_range(1.0, 3.0), DUST, randf_range(0.9, 1.6) * time,
			0.2, randf_range(0.7, 1.1) * size, 3.0, 0.2)
	_chips(motes, at, n, FxMotes.some(8.0, at), 6.0, at.y - (0.0 if n.y > 0.7 else 4.0), size)


func _rail_bodies(parent: Node3D, motes: FxMotes, from: Vector3, way: Vector3, length: float, color: Color,
		size: float) -> void:
	var world := _world(parent)
	if world == null or world.enemy_view == null:
		return
	var view := world.enemy_view
	for slot: int in view.living(from, length + 3.0):
		var middle: Variant = view.centre_of(slot)
		if middle == null:
			continue
		var wide := view.radius_of(slot)
		var along := ((middle as Vector3) - from).dot(way)
		if along <= 0.0 or along >= length or ((middle as Vector3) - from - way * along).length() > wide * 1.2 + RAIL_WIDE:
			continue
		var into := from + way * (along - wide)
		var out := from + way * (along + wide * 1.15)
		view.jolt(slot, Vector3(way.x, 0.0, way.z).normalized(), 1.6)
		motes.star(into, Color(color, 0.8 * Access.flash()), 0.7 * size, 0.07)
		motes.star(out, Color(color, Access.flash()), 1.25 * size, 0.11, 0.012)
		# What it carries out of the far side.
		motes.tracer(out, out + way * 1.7, Color(color, 0.8), 0.13 * size, 1.0e5, 1.0e5, 0.13, 0.012)
		for i in FxMotes.some(14.0, out):
			motes.spark(out, (way + _jitter(0.38)).normalized() * randf_range(6.0, 18.0), color if i % 4 else EMBER,
				randf_range(0.14, 0.36), 0.034 * size, 0.03, 10.0, 4.0, 0.012)
		for i in FxMotes.some(3.0, out):
			motes.puff(out, way * randf_range(2.0, 6.0) + _jitter(0.6), Color(SMOKE, 0.5), randf_range(0.5, 0.9), 0.15,
				0.6 * size, 4.0, 0.15, 0.0, 0.012)


## A strip along a line for the "core" and "ion" shaders: a vertex every `step` metres, once for each strand's turn.
static func _strip(from: Vector3, way: Vector3, length: float, step: float, strands: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := maxi(ceili(length / step), 1)
	for turn: float in strands:
		for i in count:
			var a := length * i / count
			var b := length * (i + 1) / count
			for corner: Vector2 in [Vector2(a, 0.0), Vector2(b, 0.0), Vector2(b, 1.0), Vector2(a, 0.0), Vector2(b, 1.0),
					Vector2(a, 1.0)]:
				st.set_normal(way)
				st.set_uv(corner)
				st.set_uv2(Vector2(turn, 0.0))
				st.add_vertex(from + way * corner.x)
	return st.commit()


## Its shader puts its vertices beside where they are: the box of the mesh is too thin to go by.
static func _unculled(mi: MeshInstance3D) -> void:
	mi.custom_aabb = mi.mesh.get_aabb().grow(1.0)


# --- The mortar ----------------------------------------------------------------

## The hollow thump: a flash in the mouth of the tube, smoke out of it and round it, and dust the legs stamp out.
## args: dir (the way the tube points), ground (under the machine).
func _draw_mortar_fire(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var dir: Vector3 = args.get("dir", Vector3.UP)
	var ground: Vector3 = args.get("ground", at + Vector3.DOWN * 1.2)
	var color: Color = args.color
	var size := float(args.size)
	var time := float(args.duration)
	var motes := FxMotes.of(parent)
	var flash := Access.flash() * float(args.shine)
	motes.star(at + dir * 0.1, Color(color.lerp(EMBER, 0.5), flash), 1.0 * size, 0.08)
	motes.lamp(at + dir * 0.3, color.lerp(EMBER, 0.5), 3.0 * flash, 6.0, 0.16)
	for i in FxMotes.some(16.0, at):
		motes.puff(at + dir * randf_range(0.0, 0.2), (dir + _jitter(0.22)).normalized() * randf_range(1.5, 8.0), SMOKE,
			randf_range(1.1, 2.0) * time, 0.22 * size, randf_range(0.75, 1.3) * size, 3.2, 0.35)
	# A ring of smoke round the mouth.
	for i in FxMotes.some(10.0, at):
		motes.puff(at, _round(dir, TAU * i / 10.0 + randf() * 0.3) * randf_range(2.0, 3.0) + dir * 0.8,
			Color(SMOKE, 0.45), randf_range(0.5, 0.8), 0.1, 0.42 * size, 4.5, 0.2)
	for i in FxMotes.some(6.0, at):
		motes.spark(at, (dir + _jitter(0.3)).normalized() * randf_range(5.0, 12.0), EMBER, randf_range(0.15, 0.4), 0.014,
			0.025, 12.0, 3.0)
	for i in FxMotes.some(14.0, ground):
		var out := _round(Vector3.UP, TAU * i / 14.0 + randf() * 0.4)
		motes.puff(ground + out * 0.7 + Vector3.UP * 0.1, out * randf_range(2.0, 4.0), DUST, randf_range(0.5, 0.9), 0.15,
			0.6 * size, 4.0, 0.2)
	return motes


## The faint trail of the shell; called every few metres of its flight. args: dir (its velocity).
func _draw_shell_trail(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var velocity: Vector3 = args.get("dir", Vector3.ZERO)
	var color: Color = args.color
	var motes := FxMotes.of(parent)
	motes.puff(at, _jitter(0.25), color, 0.95 * float(args.duration), 0.18 * float(args.size), 0.62 * float(args.size),
		2.0, 0.2)
	if velocity.length_squared() > 1.0:
		motes.tracer(at - velocity * 0.035, at, Color(0.7, 0.85, 1.0, 0.7), 0.1, 1.0e5, 1.0e5, 0.16)
	return motes


## Where the shell will come down, for its shooter. args: radius, seconds.
func _draw_mortar_mark(parent: Node3D, args: Dictionary) -> Node:
	var radius := float(args.get("radius", 5.0))
	var seconds := float(args.get("seconds", 1.0))
	var m := _material("mark")
	m.set_shader_parameter("color", args.color)
	m.set_shader_parameter("metres", radius)
	return _lasting(parent, _disc(parent, args.position, Vector3.UP, radius), m, maxf(seconds, 0.1), func(k: float) -> void:
		m.set_shader_parameter("left", 1.0 - k)
		m.set_shader_parameter("shown", clampf(k * seconds / 0.12, 0.0, 1.0)))


## An explosion with weight: the flash, fire that turns to smoke, a ring of dust running to the edge of what it hurt,
## clods, sparks, and smoke that lingers. args: radius.
func _draw_mortar_blast(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var radius := float(args.get("radius", 5.0)) * float(args.size)
	var color: Color = args.color
	var time := float(args.duration)
	var motes := FxMotes.of(parent)
	var flash := Access.flash() * float(args.shine)
	if radius < 0.1:  # it flew its time out without bursting
		return motes
	var under := _ray(parent, at + Vector3.UP * 0.6, at + Vector3.DOWN * 2.5)
	var ground: Vector3 = under.get("position", at)
	var normal: Vector3 = under.get("normal", Vector3.UP)
	var floor_y := ground.y if not under.is_empty() else -1.0e6
	motes.star(at + Vector3.UP * 0.9, Color(1.0, 0.86, 0.66, flash), radius * 1.15, 0.11)
	motes.star(at + Vector3.UP * 0.6, Color(color, flash), radius * 0.75, 0.2, 0.02)
	motes.lamp(at + Vector3.UP * 1.0, color, 8.0 * flash, radius * 2.6, 0.32)
	# The fireball, and the smoke it turns into, which hangs over the place.
	for i in FxMotes.some(18.0, at):
		var way := (_jitter(1.0) + Vector3.UP * 0.6).normalized()
		motes.puff(at + way * 0.5 + Vector3.UP * 0.6, way * randf_range(3.0, 12.0), Color(color * Color(0.9, 0.55, 0.32), 0.95),
			randf_range(0.38, 0.65) * time, radius * 0.22, randf_range(0.45, 0.68) * radius, 5.0, 0.8, 4.0 * float(args.shine))
	for i in FxMotes.some(18.0, at):
		var way := (_jitter(0.9) + Vector3.UP * 0.9).normalized()
		motes.puff(at + way * 0.8 + Vector3.UP * 0.6, way * randf_range(1.0, 5.0), Color(SMOKE, 0.88), randf_range(2.4, 3.8) * time,
			radius * 0.25, randf_range(0.55, 0.85) * radius, 1.6, 0.25, 0.0, 0.08)
	if not under.is_empty():
		# The dust comes to rest at the edge of the burst: it goes speed / drag metres.
		var count := FxMotes.some(36.0, at)
		for i in count:
			var out := _round(normal, TAU * (i + randf() * 0.5) / maxi(count, 1))
			motes.puff(ground + out * 0.5 + normal * 0.5, out * (radius - 0.9) * 5.0 * randf_range(0.92, 1.04), DUST,
				randf_range(1.1, 1.7) * time, 0.7, randf_range(1.6, 2.3), 5.0, 0.15)
		_ring(parent, ground, normal, radius, 0.2 * time, color.lerp(Color(0.8, 0.9, 1.0), 0.5))
	_chips(motes, ground, normal, FxMotes.some(30.0, at), 13.0, floor_y, 3.0)
	_scatter(motes, ground, normal, Vector3.UP * 0.5, FxMotes.some(40.0, at), 8.0, 22.0, color, 2.8)
	return motes


# --- The leap ------------------------------------------------------------------

## The claws push off: sparks and dust where each stood. args: footholds ([place, normal] each), up.
func _draw_push_off(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var up: Vector3 = args.get("up", Vector3.UP)
	var color: Color = args.color
	var size := float(args.size)
	var motes := FxMotes.of(parent)
	var holds: Array = args.get("footholds", [])
	if holds.is_empty():
		holds = [[at, up]]
	for hold: Array in holds:
		var foot: Vector3 = hold[0]
		var n: Vector3 = hold[1]
		var out := foot - at
		out = (out - n * out.dot(n)).normalized()
		_scatter(motes, foot, n, out * 0.8, FxMotes.some(7.0, foot), 2.5, 8.0, color, size)
		for i in FxMotes.some(2.0, foot):
			motes.puff(foot + n * 0.1, out * randf_range(1.2, 3.0) + n * randf_range(0.2, 0.8), DUST,
				randf_range(0.6, 1.0) * float(args.duration), 0.18, randf_range(0.6, 0.95) * size, 3.5, 0.1)
		_chips(motes, foot, n, FxMotes.some(1.5, foot), 4.0, foot.y - (0.0 if n.y > 0.7 else 4.0), size)
	motes.lamp(at + up * 0.4, color, 1.6 * float(args.shine), 4.0, 0.1)
	return motes


## The claws bite in: sparks skim off the surface, scratches glow in it and dust rolls out. args: footholds, up, hard.
func _draw_landing(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var up: Vector3 = args.get("up", Vector3.UP)
	var hard := float(args.get("hard", 1.0))
	var color: Color = args.color
	var size := float(args.size)
	var motes := FxMotes.of(parent)
	var holds: Array = args.get("footholds", [])
	if holds.is_empty():
		holds = [[at, up]]
	for hold: Array in holds:
		var foot: Vector3 = hold[0]
		var n: Vector3 = hold[1]
		var out := foot - at
		out = (out - n * out.dot(n)).normalized()
		_scatter(motes, foot, n, out * 1.6 - n * 0.4, FxMotes.some(9.0 * hard, foot), 3.0, 9.0, color, size)
		motes.star(foot + n * 0.06, Color(color, 0.7 * Access.flash()), 0.4 * size, 0.07)
		_hole(parent, foot, n, 0.8 * size, 1.5 * float(args.duration), true, out)
		for i in FxMotes.some(2.0 * hard, foot):
			motes.puff(foot + n * 0.1, out * randf_range(1.5, 3.5) + n * randf_range(0.1, 0.6), DUST,
				randf_range(0.6, 1.1) * float(args.duration), 0.16, randf_range(0.6, 1.0) * size, 3.5, 0.1)
		_chips(motes, foot, n, FxMotes.some(1.5 * hard, foot), 4.0, foot.y - (0.0 if n.y > 0.7 else 4.0), size)
	var count := FxMotes.some(14.0 * hard, at)
	var ground: Vector3 = holds[0][0]
	ground = at + up * (ground - at).dot(up)
	for i in count:
		var out := _round(up, TAU * (i + randf()) / maxi(count, 1))
		motes.puff(ground + out * 0.5 + up * 0.1, out * randf_range(3.0, 5.5) * hard, DUST,
			randf_range(0.5, 0.9) * float(args.duration), 0.2, 0.75 * size, 4.0, 0.1)
	motes.lamp(ground + up * 0.4, color, 2.0 * hard * float(args.shine), 4.5, 0.12)
	return motes


## The steel light it drags through the air in a leap. args: lines ([from, to] each).
func _draw_smear(parent: Node3D, args: Dictionary) -> Node:
	var color: Color = args.color
	var motes := FxMotes.of(parent)
	var lines: Array = args.get("lines", [[args.get("from", args.position), args.get("to", args.position)]])
	for line: Array in lines:
		motes.tracer(line[0], line[1], Color(color, 0.45 * float(args.shine)), 0.17 * float(args.size), 1.0e5, 1.0e5,
			0.2 * float(args.duration))
	return motes


# --- The overrun ---------------------------------------------------------------

## The front claws strike and the ground splits: cracks and heaved stone run out to the edge of what it hurts, more of
## it ahead. args: radius, up, dir (ahead), claws (where the front feet strike).
func _draw_overrun(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var radius := float(args.get("radius", 7.0)) * float(args.size)
	var up: Vector3 = args.get("up", Vector3.UP)
	var ahead: Vector3 = args.get("dir", Vector3.FORWARD)
	ahead -= up * ahead.dot(up)
	ahead = ahead.normalized() if ahead.length_squared() > 0.01 else _round(up, 0.0)
	var color: Color = args.color
	var time := float(args.duration)
	var motes := FxMotes.of(parent)
	var flash := Access.flash() * float(args.shine)
	var claws: Array = args.get("claws", [])
	if claws.is_empty():
		var side := up.cross(ahead)
		claws = [at + ahead * 1.2 + side * 0.6, at + ahead * 1.2 - side * 0.6]
	# The strike.
	for claw: Vector3 in claws:
		motes.star(claw + up * 0.3, Color(color, flash), 2.2, 0.11)
		_scatter(motes, claw, up, ahead * 1.2, FxMotes.some(22.0, claw), 5.0, 14.0, color, 1.6)
		for i in FxMotes.some(7.0, claw):
			motes.puff(claw + up * 0.2, (up + ahead * 0.6 + _jitter(0.8)).normalized() * randf_range(1.5, 5.0), DUST,
				randf_range(0.8, 1.4) * time, 0.25, randf_range(0.9, 1.5), 3.0, 0.15)
		_chips(motes, claw, up, FxMotes.some(8.0, claw), 9.0, at.y, 1.5)
		_hole(parent, claw, up, 1.2, 2.0 * time)
	motes.lamp(at + up * 1.6, color, 3.0 * flash, radius * 1.3, 0.25)
	_cracks(parent, at, up, ahead, radius, color, time)
	_slabs(parent, at, up, ahead, radius)
	_ring(parent, at, up, radius, WAVE_TIME * time, color)
	# Dust and stones thrown up as the wave passes.
	var count := FxMotes.some(34.0, at)
	for i in count:
		var out := _round(up, TAU * (i + randf() * 0.6) / maxi(count, 1))
		var far := radius - 0.6 - (i % 3) * 1.6
		motes.puff(at + out * far + up * 0.55, out * randf_range(1.0, 2.6) + up * randf_range(0.8, 2.6), DUST,
			randf_range(0.9, 1.6) * time, 0.6, randf_range(1.5, 2.5), 3.0, 0.1, 0.0, WAVE_TIME * far / radius)
	for i in FxMotes.some(44.0, at):
		var out := _round(up, randf() * TAU)
		var far := randf_range(1.0, radius - 0.4)
		var side := randf_range(0.09, 0.26)
		motes.bit(at + out * far + up * 0.1, out * randf_range(0.5, 2.5) + up * randf_range(3.0, 8.0), STONE,
			Vector3(side, side * 0.7, side), randf_range(1.0, 1.8), at.y, 17.0, 12.0, WAVE_TIME * far / radius)
	var world := _world(parent)
	if world and world.tracks:
		world.tracks.leave("hex_cracks", at, Vector2.ONE * radius * 2.0, randf() * TAU, "hex", WAVE_TIME)
	return motes


## The enemies it strikes are thrown off their feet, when the server says the blow has landed. args: radius.
func _draw_overrun_burst(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var motes := FxMotes.of(parent)
	var world := _world(parent)
	if world == null or world.enemy_view == null:
		return motes
	var radius := float(args.get("radius", 7.0))
	var shown := 0
	for slot: int in world.enemy_view.living(at, radius + 1.0):
		var middle: Variant = world.enemy_view.centre_of(slot)
		if middle == null or world.enemy_view.spared(slot):
			continue
		var away := Vector3((middle as Vector3).x - at.x, 0.0, (middle as Vector3).z - at.z).normalized()
		world.enemy_view.jolt(slot, away, 2.4)
		if shown >= 14:  # a crowd: some show it for all
			continue
		shown += 1
		for i in FxMotes.some(3.0, middle):
			motes.spark(middle, (away + Vector3.UP + _jitter(0.6)).normalized() * randf_range(4.0, 9.0), args.color,
				randf_range(0.15, 0.35), 0.02, 0.03, 14.0, 2.0)
		if FxMotes.some(1.0, middle) > 0:
			motes.puff((middle as Vector3) + Vector3.DOWN * 0.3, away * 2.0 + Vector3.UP * 1.5, DUST, 0.7, 0.25, 0.9, 3.0, 0.0)
	return motes


## Jagged cracks running out from the middle, longer and wider ahead, none past the radius.
func _cracks(parent: Node3D, at: Vector3, up: Vector3, ahead: Vector3, radius: float, color: Color, time: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axes := _flat(up)
	for i in 18:
		var angle := TAU * (i + randf_range(-0.3, 0.3)) / 18.0
		var way := axes[0] * cos(angle) + axes[1] * sin(angle)
		var front := clampf(way.dot(ahead), 0.0, 1.0)
		var reach := radius * lerpf(randf_range(0.62, 0.9), 1.0, front)
		_crack(parent, st, at, up, way, 0.7, reach, radius, 0.1 + 0.11 * front)
		if i % 2 == 0:  # a branch off it
			var from := reach * randf_range(0.35, 0.6)
			_crack(parent, st, at + way * from, up, way.rotated(up, 0.6 if i % 4 == 0 else -0.6), 0.0,
				minf(reach * 0.35, radius - from), radius, 0.07, from)
	var m := _material("cracks")
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("run", WAVE_TIME * time)
	m.set_shader_parameter("bright", lerpf(0.4, 1.0, Access.flash()))
	var whole := 2.0 * time
	_lasting(parent, st.commit(), m, whole, func(k: float) -> void: m.set_shader_parameter("age", k * 2.0))


## One crack from `start` to `reach` metres along `way` from `at`; `already`: metres of the radius behind `at`.
func _crack(parent: Node3D, st: SurfaceTool, at: Vector3, up: Vector3, way: Vector3, start: float, reach: float,
		radius: float, width: float, already: float = 0.0) -> void:
	var side := up.cross(way)
	var points: Array = []
	var far := start
	var off := 0.0
	while true:
		var point := at + way * far + side * off
		var hit := _ray(parent, point + up * 1.6, point - up * 2.5)
		if not hit.is_empty():
			point = hit.position
		var share := clampf((already + far) / radius, 0.0, 1.0)
		var thick := width * clampf(1.0 - (far - start) / maxf(reach - start, 0.1), 0.0, 1.0) + 0.015
		points.append([point + up * 0.045, share, thick * randf_range(0.45, 1.5)])
		if far >= reach:
			break
		far = minf(far + randf_range(0.2, 0.6), reach)
		off = clampf(off + randf_range(-0.36, 0.36), -0.5, 0.5)
	# The sides are shared from one length of it to the next, so that its bends have no gaps.
	var sides: Array = []
	for i in points.size():
		var along: Vector3 = (points[mini(i + 1, points.size() - 1)][0] as Vector3) - (points[maxi(i - 1, 0)][0] as Vector3)
		sides.append(up.cross(along).normalized() * float(points[i][2]))
	for i in points.size() - 1:
		for corner: Array in [[i, -1.0], [i + 1, -1.0], [i + 1, 1.0], [i, -1.0], [i + 1, 1.0], [i, 1.0]]:
			var k: int = corner[0]
			st.set_uv(Vector2(points[k][1], 0.5 + 0.5 * float(corner[1])))
			st.add_vertex((points[k][0] as Vector3) + (sides[k] as Vector3) * float(corner[1]))


## Slabs of ground heaved up in rings, leaning away from the middle: the biggest ahead, few behind.
func _slabs(parent: Node3D, at: Vector3, up: Vector3, ahead: Vector3, radius: float) -> void:
	var places: Array = []
	var share := FxMotes.share(at)
	for ring: Array in [[0.26, 9], [0.48, 13], [0.69, 17], [0.9, 23]]:
		var count: int = ring[1]
		for i in count:
			var angle := TAU * (i + randf_range(-0.35, 0.35)) / count
			var way := _round(up, angle)
			var front := clampf(way.dot(ahead) * 0.5 + 0.5, 0.0, 1.0)
			if front < 0.3 and i % 2 == 0 or share < 0.99 and randf() > maxf(share, 0.4):
				continue
			var far := radius * (float(ring[0]) + randf_range(-0.05, 0.05))
			var point := at + way * far
			var hit := _ray(parent, point + up * 1.6, point - up * 2.5)
			if not hit.is_empty():
				point = hit.position
			places.append([point, way, far, front])
	if places.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _slab_mesh()
	mm.instance_count = places.size()
	for i in places.size():
		var place: Array = places[i]
		var way: Vector3 = place[1]
		var front: float = place[3]
		var lean := (up + way * randf_range(0.35, 0.8)).normalized()
		var x := lean.cross(way).normalized()
		var wide := lerpf(0.5, 0.95, front) * randf_range(0.7, 1.3)
		mm.set_instance_transform(i, Transform3D(Basis(x * wide, lean, x.cross(lean) * wide * 0.7), place[0]))
		var tone := randf_range(0.8, 1.2)
		mm.set_instance_color(i, Color(0.095 * tone, 0.094 * tone, 0.1 * tone))
		mm.set_instance_custom_data(i, Color(WAVE_TIME * float(place[2]) / radius,
			lerpf(0.3, 0.85, front) * randf_range(0.7, 1.2), 0.0, 0.0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	var m := _material("slab")
	node.material_override = m
	node.custom_aabb = AABB(at - Vector3.ONE * (radius + 1.0), Vector3.ONE * (radius + 1.0) * 2.0)
	parent.add_child(node)
	var tween := node.create_tween()
	tween.tween_method(func(v: float) -> void: m.set_shader_parameter("age", v), 0.0, 1.5, 1.5)
	tween.tween_callback(node.queue_free)


## A jagged wedge a metre high, standing on its broad base.
static func _slab_mesh() -> ArrayMesh:
	if _slab:
		return _slab
	var base := [Vector3(-0.6, -0.1, -0.35), Vector3(0.55, -0.1, -0.5), Vector3(0.65, -0.1, 0.4), Vector3(-0.1, -0.1, 0.6),
		Vector3(-0.65, -0.1, 0.25)]
	var tips := [Vector3(-0.15, 1.0, 0.05), Vector3(0.28, 0.66, -0.08)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := [[base[0], base[1], tips[1]], [base[0], tips[1], tips[0]], [base[1], base[2], tips[1]],
		[base[2], base[3], tips[0]], [base[2], tips[0], tips[1]], [base[3], base[4], tips[0]], [base[4], base[0], tips[0]]]
	for face: Array in faces:
		var n := ((face[2] as Vector3) - (face[0] as Vector3)).cross((face[1] as Vector3) - (face[0] as Vector3)).normalized()
		for v: Vector3 in face:
			st.set_normal(n)
			st.set_color(Color.WHITE)
			st.add_vertex(v)
	_slab = st.commit()
	return _slab


# --- Vents ---------------------------------------------------------------------

## A breath of steam from a vent, or a wisp off hot barrels. args: dir.
func _draw_vent(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var dir: Vector3 = args.get("dir", Vector3.UP)
	var color: Color = args.color
	if args.get("warmup", false):
		_warm_rig_shaders(parent, at)
	var motes := FxMotes.of(parent)
	motes.puff(at, dir.normalized() * randf_range(1.2, 2.4) + _jitter(0.3), color, randf_range(0.45, 0.75) * float(args.duration),
		0.07 * float(args.size), randf_range(0.34, 0.5) * float(args.size), 3.5, 0.9)
	return motes


## The rig's own shaders (barrel heat, the seams of overdrive) are no effects of their own: they are drawn once as a
## match loads with this one, so that the first hot barrel does not freeze the game.
func _warm_rig_shaders(parent: Node3D, at: Vector3) -> void:
	for shader: Shader in [WalkerRig.HEAT_SHADER, WalkerRig.SEAM_SHADER]:
		var box := BoxMesh.new()
		box.size = Vector3.ONE * 0.1
		var m := ShaderMaterial.new()
		m.shader = shader
		var mi := _lasting(parent, box, m, 0.5, func(_k: float) -> void: pass)
		mi.position = at


# --- Death ---------------------------------------------------------------------

## A short circuit in the wreck: a crack of light, a spray of sparks that fall and a wisp of smoke. args: dir, power (0 to 1).
func _draw_short(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var dir := (args.get("dir", Vector3.UP) as Vector3).normalized()
	var color: Color = args.color
	var size := float(args.size)
	var power := float(args.get("power", 1.0))
	var motes := FxMotes.of(parent)
	motes.star(at + dir * 0.04, Color(color, 0.9), (0.18 + 0.4 * power) * size * Access.flash(), 0.05)
	if power > 0.35:
		motes.lamp(at + dir * 0.15, color, 2.4 * power * Access.flash(), 3.0, 0.1)
	for i in FxMotes.some(5.0 + 17.0 * power, at):
		var way := (dir + _jitter(0.75)).normalized()
		# Most are hot metal that falls to the ground, the rest snap off white-blue.
		var hot := randf() < 0.6
		motes.spark(at, way * randf_range(1.0, 2.6 + 2.6 * power), EMBER if hot else color,
			randf_range(0.4, 0.85) if hot else randf_range(0.12, 0.3), 0.014, 0.03, 9.0, 1.4, randf() * 0.07)
	if randf() < 0.3 + 0.5 * power:
		motes.puff(at, dir * 0.35 + Vector3.UP * 0.4, SMOKE, randf_range(0.8, 1.4), 0.06 * size, (0.35 + 0.35 * power) * size, 2.0, 0.6)
	return motes


## The hull comes down on its belly: dust pressed out from under it all round and sparks where metal meets stone.
## args: up.
func _draw_collapse(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var up: Vector3 = args.get("up", Vector3.UP)
	var size := float(args.size)
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(14.0, at):
		var way := _round(up, TAU * (i + randf()) / 14.0)
		motes.puff(at + (way * 0.55 + up * 0.08) * size, way * randf_range(1.2, 2.2) * size + up * 0.25, args.color,
			randf_range(0.7, 1.2), 0.14 * size, randf_range(0.5, 0.85) * size, 3.2, 0.12)
	for i in FxMotes.some(16.0, at):
		var way := _round(up, randf() * TAU)
		motes.spark(at + (way * 0.6 + up * 0.05) * size, way * randf_range(1.2, 3.4) + up * randf_range(0.4, 1.8),
			EMBER if randf() < 0.75 else COLD, randf_range(0.25, 0.6), 0.013, 0.028, 11.0, 1.8)
	return motes


# --- What the machine shows by itself ------------------------------------------

## A child of the rig: take-offs and landings, the smear of a leap, the vents while a heavier turret is up, the smoke
## of hot barrels and the short circuits of a dead one.
## Nothing for a rig no player stands in (the menu's).
class Gear extends Node:
	const VENT_EVERY := 0.09
	const SMOKE_EVERY := 0.11
	## Seconds of a leap's smear (hex.gd LEAP_TIME).
	const SMEAR_TIME := 0.45
	## Effect of the ultimate -> the turret that is up (hex.gd, ARM_EFFECTS and ARM_TURRETS).
	const ARMS := {"rotary": "overrun", "hex_rail_up": "rail_shot", "hex_mortar_up": "mortar_shot"}
	## Seconds the server may take to answer.
	const ASKED := 0.6
	## Seconds between two short circuits as it goes down, and while it lies there: least and most.
	const SHORT_EVERY := Vector2(0.07, 0.24)
	const LYING_EVERY := Vector2(1.4, 4.5)
	var rig: WalkerRig
	var _player: Player
	var _vent := 0.0
	var _smoke := 0.0
	var _next := 0
	var _leap := false  # this flight is a leap's
	var _smear := 0.0
	var _last: Array = []
	var _dead := false
	var _short := 0.0  # seconds until the next short circuit
	var _raised := 0.0

	## Its owner has asked for this turret: it comes up now, and stays if the server agrees within a moment.
	func raise(turret: String) -> void:
		rig.resting = turret
		_raised = ASKED

	func _ready() -> void:
		rig.took_off.connect(_on_took_off)
		rig.leapt.connect(_on_leapt)
		rig.landed.connect(_on_landed)
		rig.collapsed.connect(_on_collapsed)

	## The player whose figure this is, once there is one; null in the menu and on a bot.
	func _owner_now() -> Player:
		if _player == null:
			var up := get_parent()
			while up and not up is Player:
				up = up.get_parent()
			_player = up as Player
		if _player == null or _player.world == null or _player.world.is_bot or _player.world.fx_root() == null:
			return null
		return _player

	## An effect of the machine: the local player's own is never left out.
	func _show(p: Player, id: String, args: Dictionary) -> void:
		args.important = p.is_local
		Fx.play(id, p.world.fx_root(), args)

	func _middle() -> Vector3:
		return rig.on_body(Vector3(0.0, 0.85, 0.0))

	func _on_leapt() -> void:
		var p := _owner_now()
		if p == null or not p.alive:
			return
		_leap = true
		_smear = SMEAR_TIME
		_last = []
		var holds := rig.footholds()
		if not holds.is_empty():
			_show(p, "hex_push_off", {"position": _middle(), "up": rig.up(), "footholds": holds})

	func _on_took_off() -> void:
		var p := _owner_now()
		if p == null or not p.alive or _leap:
			return
		for hold: Array in rig.footholds():  # an ordinary jump: a little dust
			if randf() < 0.5 * FxMotes.share(hold[0]):
				FxMotes.of(p.world.fx_root()).puff((hold[0] as Vector3) + (hold[1] as Vector3) * 0.1, hold[1] * 0.6, Color(0.3, 0.28, 0.265, 0.4),
					0.6, 0.12, 0.5, 3.0, 0.0)

	func _on_landed(hard: float) -> void:
		var p := _owner_now()
		if p == null or not p.alive:
			return
		var holds := rig.footholds()
		if _leap or hard > 0.6:
			_show(p, "hex_landing", {"position": _middle(), "up": rig.up(), "footholds": holds,
				"hard": maxf(hard, 0.8 if _leap else hard)})
			p.kick_camera(Vector3(-9.0 * hard, 0.0, randf_range(-3.0, 3.0)))
		else:
			for hold: Array in holds:
				if randf() < 0.6 * FxMotes.share(hold[0]):
					FxMotes.of(p.world.fx_root()).puff((hold[0] as Vector3) + (hold[1] as Vector3) * 0.08, hold[1] * 0.5,
						Color(0.3, 0.28, 0.265, 0.4), 0.55, 0.12, 0.45, 3.0, 0.0)
		_leap = false
		_smear = 0.0

	func _on_collapsed() -> void:
		var p := _owner_now()
		if p == null or not p.visual.is_visible_in_tree():
			return
		_show(p, "hex_collapse", {"position": rig.on_body(Vector3(0.0, 0.6, 0.0)), "up": rig.up(), "size": rig.size_scale()})
		for i in 2:
			_spark_out(p, 0.8)

	## The wires of a dead one short out: hard at first, thick and fast as it sinks, then now and again as it lies.
	func _break_down(p: Player, delta: float) -> void:
		if not _dead:
			_dead = true
			_short = 0.12
			for i in 3:
				_spark_out(p, 1.0)
			return
		_short -= delta
		if _short > 0.0:
			return
		var lies := rig.fallen() >= 1.0
		var every := LYING_EVERY if lies else SHORT_EVERY
		_short = randf_range(every.x, every.y)
		_spark_out(p, randf_range(0.1, 0.35) if lies else randf_range(0.4, 0.95))

	func _spark_out(p: Player, power: float) -> void:
		var wire: Array = WIRES.pick_random()
		var at := rig.on_body(wire[0])
		rig.short_out(power)
		_show(p, "hex_short", {"position": at, "dir": rig.on_body(wire[0] + wire[1]) - at, "power": power,
			"size": rig.size_scale()})

	func _process(delta: float) -> void:
		var p := _owner_now()
		if p == null:
			return
		if _smear > 0.0:
			_smear -= delta
			_drag(p)
		var turret := ""
		for arm: String in ARMS:
			if p.alive and p.effects.has(Effects.index_of(arm)):
				turret = ARMS[arm]
		if turret == "" and _raised > 0.0:
			_raised -= delta  # the one who changed it sees it come up before the server has said so
		elif turret != rig.resting:
			rig.resting = turret
		rig.overdriven = turret != ""
		if p.alive:
			_dead = false
		if not p.visual.is_visible_in_tree():
			return
		if not p.alive:
			if not p.world.paused:
				_break_down(p, delta * p.time_rate())
			return
		_vent -= delta
		if rig.overdriven and _vent <= 0.0:
			_vent = VENT_EVERY
			_next = (_next + 1) % VENTS.size()
			var vent: Array = VENTS[_next]
			var at := rig.on_body(vent[0])
			Fx.play("hex_vent", p.world.fx_root(), {"position": at, "dir": rig.on_body(vent[0] + vent[1]) - at,
				"size": rig.size_scale()})
		# Barrels that have been firing long smoke when they stop, and a little as they go.
		_smoke -= delta
		if rig.heat() > 0.4 and _smoke <= 0.0:
			_smoke = SMOKE_EVERY * (1.0 if rig.quiet() > 0.2 else 2.5)
			var muzzle := rig.muzzle_transform(_middle())
			Fx.play("hex_vent", p.world.fx_root(), {"position": muzzle.origin, "dir": Vector3.UP + -muzzle.basis.z * 0.3,
				"size": 0.55 + 0.35 * rig.heat()})

	## The corners of the body drag light behind them while it flies.
	func _drag(p: Player) -> void:
		var now: Array = []
		for corner: Vector3 in [Vector3(0.62, 0.9, 0.3), Vector3(-0.62, 0.9, 0.3), Vector3(0.3, 1.2, 0.6), Vector3(-0.3, 1.2, 0.6)]:
			now.append(rig.on_body(corner))
		if _last.size() == now.size():
			var lines: Array = []
			for i in now.size():
				if (now[i] as Vector3).distance_to(_last[i]) < 3.0:
					lines.append([_last[i], now[i]])
			Fx.play("hex_smear", p.world.fx_root(), {"position": now[0], "lines": lines, "important": p.is_local})
		_last = now


## Arcs that crawl up the rails to the muzzle and a light that swells there, while the turret comes up.
class Charge extends MeshInstance3D:
	var rig: WalkerRig
	var at := Vector3.ZERO
	var color := Color.WHITE
	var seconds := 0.2
	var _time := 0.0
	var _mesh := ImmediateMesh.new()
	static var _look: StandardMaterial3D

	func _ready() -> void:
		if _look == null:
			_look = StandardMaterial3D.new()
			_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_look.disable_fog = true
			_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_look.cull_mode = BaseMaterial3D.CULL_DISABLED
			_look.vertex_color_use_as_albedo = true
		mesh = _mesh
		material_override = _look
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_step(0.0)

	func _process(delta: float) -> void:
		_step(delta)
		if _time >= seconds:
			queue_free()

	func _step(delta: float) -> void:
		_time += delta
		var k := clampf(_time / seconds, 0.0, 1.0)
		var t := rig.muzzle_transform(at) if is_instance_valid(rig) else Transform3D(Basis.IDENTITY, at)
		var ahead := -t.basis.z
		var up := t.basis.y
		var built := rig.size_scale() if is_instance_valid(rig) else 1.0
		var rails := RAILS * built
		var gap := RAIL_GAP * built
		var breech := t.origin - ahead * rails
		var tip := breech.lerp(t.origin, k)
		var shine := lerpf(0.4, 1.0, Access.flash())
		_mesh.clear_surfaces()
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		# The gap between the rails fills with light from the breech.
		_band(breech, tip, t.basis.x, up, 0.012 + 0.025 * k, Color(color, 1.0), shine * (1.0 + k))
		for bolt in 3:
			var last := breech.lerp(tip, randf()) + up * gap * (1.0 if bolt % 2 else -1.0)
			for i in range(1, 4):
				var share := clampf(((last - breech).dot(ahead) / rails) + randf_range(0.02, 0.12), 0.0, k)
				var next := breech + ahead * share * rails + up * gap * (1.0 if (i + bolt) % 2 else -1.0) \
					+ t.basis.x * randf_range(-0.05, 0.05)
				_band(last, next, t.basis.x, up, 0.006, Color(color, 1.0), shine * 1.6)
				last = next
		_mesh.surface_end()
		var motes := FxMotes.of(get_parent())
		var size := (0.12 + 0.5 * k * k) * Access.flash()
		motes.star(t.origin, Color(color, 0.8), size, 0.03)
		# Sparks drawn in to the muzzle.
		for i in FxMotes.some(2.0, t.origin):
			var from := t.origin + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized() * 0.45
			motes.spark(from, (t.origin - from) / 0.08, color, 0.08, 0.012, 0.018, 0.0, 0.01)

	func _band(a: Vector3, b: Vector3, x: Vector3, y: Vector3, wide: float, c: Color, bright: float) -> void:
		for side: Vector3 in [x * wide, y * wide]:
			for v: Vector3 in [a - side, a + side, b + side, a - side, b + side, b - side]:
				_mesh.surface_set_color(Color(c.r * bright, c.g * bright, c.b * bright, c.a))
				_mesh.surface_add_vertex(v)
