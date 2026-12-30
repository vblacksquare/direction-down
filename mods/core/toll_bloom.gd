extends Node3D
## Client: how Toll dies (toll_fx.gd's Shroud, on the figure). Hanging on his sword he falls to dust from the hands and the
## hem inward and the wind takes it; the sword goes last. His skull drops, rolls over and lies there, broken open at the
## crown, and out of the break a blue flower comes up and opens. Raised again he gathers out of the same dust, head first.
## Looks only. The skull is made by tools/blender/toll_skull.py, the flower here, by formula.

const Me := preload("toll_bloom.gd")
const SKULL := "res://mods/core/models/toll_skull.glb"

## Seconds from his death: he falls to dust in this time, the sword that much later; the skull lets go; the light wakes in it.
const DUST := Vector2(1.15, 2.75)
const SWORD_LATE := 0.55
const FALLS := 2.35
## Seconds from when it has come to rest: the stem comes up, the leaves unfold, the flower opens; and how long one looks.
const GROWS := Vector2(0.35, 1.75)
const LEAFS := Vector2(1.0, 2.4)
const OPENS := Vector2(1.55, 3.9)
const LOOK := 5.6
## Seconds he takes to gather again.
const GATHERS := 0.85

## The skull in his hood: its foot in the model's rest pose, metres, and how much larger it is than it was made.
const IN_HOOD := Vector3(0.0, 1.606, -0.045)
const SIZE := 1.25
## How it lies: turned half back to whoever stood behind him, tipped a little; and how high its foot is then.
const LIES := Vector3(0.62, PI - 0.80, 0.24)
const GRAVITY := 7.0
const HOPS: Array[float] = [0.075, 0.018]  # how high it jumps up again, metres
const ROLLS := Vector3(0.05, 0.0, -0.10)  # and how far it gets meanwhile
## In the skull as it was made: where the stem has its root and where it comes out of the crown.
const ROOT := Vector3(-0.012, 0.135, 0.0)
const BREAK := Vector3(-0.018, 0.235, -0.014)

const WIND := Vector3(0.75, 0.42, 0.35)
const ASH := Color(0.40, 0.39, 0.38, 0.30)
const BONE := Color(0.40, 0.355, 0.295)
## It lies so deep in the ground, metres.
const SUNK := 0.022
const PETAL := Color(0.085, 0.135, 0.40)
const PALE := Color(0.46, 0.60, 0.86)
const STAMEN := Color(0.86, 0.80, 0.58)
const GREEN := Color(0.13, 0.21, 0.17)
const LIGHT := Color(0.42, 0.60, 1.0)

## Put into the shader of his own surfaces (toon_textured.gdshader), so that nothing else about them changes: what has gone is
## not drawn, what is about to go is ash, stands off and is drawn away by the wind.
const GOING := """
uniform float gone = 0.0;
uniform vec3 wind = vec3(0.0);
float going(vec3 at) {
	float ragged = space_noise(at * 11.0) * 0.6 + space_noise(at * 34.0) * 0.4;
	float out_there = clamp(distance(at, vec3(0.0, 1.74, -0.04)) / 1.72, 0.0, 1.0);
	return gone * 1.16 - (1.0 - out_there) * 0.78 - ragged * 0.30;
}
"""
const GOING_VERTEX := """
	float loose = smoothstep(-0.10, 0.03, going(rest));
	VERTEX += (wind + NORMAL * 0.25 * space_noise(rest * 23.0)) * loose * loose * 0.16;
"""
const GOING_FRAGMENT := """
	float passed = going(rest);
	if (passed > 0.0) { discard; }
	float ashen = smoothstep(-0.16, -0.02, passed);
	float lip = smoothstep(-0.022, -0.004, passed);
"""

const SKULL_LOOK := """shader_type spatial;
#include \"res://src/client/toon_light.gdshaderinc\"
#include \"res://src/client/hero_space.gdshaderinc\"
uniform vec4 bone : source_color;
uniform vec4 light : source_color;
uniform float lit = 0.0;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float edge = 1.0 - COLOR.r;
	float deep = 1.0 - COLOR.g;
	float stain = space_noise(at * 24.0) * 0.6 + space_noise(at * 71.0) * 0.4;
	vec3 c = bone.rgb * mix(0.72, 1.08, stain);
	c = mix(c, c * vec3(0.72, 0.60, 0.47), smoothstep(0.52, 0.72, space_noise(at * 14.0 + 3.0)) * 0.55);
	c = mix(c, c * 1.35 + 0.03, edge * 0.55);
	c *= mix(1.0, 0.16, smoothstep(0.12, 0.75, deep));
	// Inside it is dark, and then the flower's light is there.
	float within = 1.0 - smoothstep(0.80, 0.98, length((at - vec3(0.0, 0.162, 0.018)) / vec3(0.086, 0.090, 0.110)));
	c *= 1.0 - 0.80 * within;
	ALBEDO = c;
	EMISSION = light.rgb * lit * (within * 0.09 + 0.05 * smoothstep(0.3, 0.9, deep));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}"""

## The ground under it, dark where it lies.
const SHADE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform float amount = 0.0;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.004, 0.006, 0.010);
	ALPHA = amount * 0.85 * (1.0 - smoothstep(0.25, 1.0, r));
}"""

## Petals, stamens and leaves, bent out of flat strips: UV: across, -1 to 1, and along, 0 to 1. UV2: which way it grows
## (radians round the axis) and which ring it is of. The stalk is +Y; `open` 0 a bud, 1 a flower.
const PETALS := """shader_type spatial;
render_mode cull_disabled;
#include \"res://src/client/toon_light.gdshaderinc\"
#include \"res://src/client/hero_space.gdshaderinc\"
uniform vec4 deep : source_color;
uniform vec4 pale : source_color;
uniform vec4 stamen : source_color;
uniform float open = 0.0;
uniform float size = 1.0;
uniform float lit = 0.0;
uniform float leaf = 0.0;
varying float ring;
varying float shown;
varying float own;
vec3 bent(vec2 uv, float round_at, float which, float o, float some) {
	float v = max(uv.y, 0.0);
	float reach; float wide; float a; float b; float cup;
	if (leaf > 0.5) {
		reach = 0.115 + 0.035 * some; wide = 0.019 * pow(max(sin(3.14159 * pow(v, 0.62)), 0.0), 0.9);
		a = mix(0.10, 0.75, o); b = mix(0.05, 1.25 + 0.5 * some, o); cup = 0.35; reach *= mix(0.15, 1.0, o);
	} else if (which < 1.5) {
		reach = which < 0.5 ? 0.148 : 0.122;
		wide = (which < 0.5 ? 0.047 : 0.040) * pow(max(sin(3.14159 * pow(v, 0.74)), 0.0), 0.72);
		a = mix(0.62, which < 0.5 ? 0.72 : 0.38, o); b = mix(-1.02, (which < 0.5 ? 1.05 : 0.86) + 0.22 * (some - 0.5), o);
		cup = mix(1.0, 0.34, o); reach *= mix(0.62, 1.0, smoothstep(0.0, 0.7, o));
	} else {
		reach = 0.058 + 0.016 * some; wide = v > 0.84 ? 0.0052 : 0.0014;
		a = mix(0.05, 0.16 + 0.34 * some, o); b = mix(0.0, 0.35, o); cup = 0.0; reach *= mix(0.4, 1.0, o);
	}
	b = abs(b) < 0.02 ? 0.02 : b;
	float r = (which > 1.5 ? 0.004 : 0.001) + reach * (cos(a) - cos(a + b * v)) / b;
	float h = reach * (sin(a + b * v) - sin(a)) / b;
	float x = uv.x * wide;
	// The rim of an open petal is not quite even.
	float wave = leaf > 0.5 || which > 1.5 ? 0.0 : o * 0.0055 * sin(v * 9.0 + some * 20.0) * uv.x * uv.x * sin(uv.x * 2.0 + some * 6.0);
	float curl = mix(0.030, 0.085, o);
	float turn = x / curl * cup;
	float side = cup > 0.0 ? sin(turn) * curl / max(cup, 0.01) : x;
	float inward = cup > 0.0 ? (1.0 - cos(turn)) * curl / max(cup, 0.01) : 0.0;
	float slope = a + b * v;
	vec2 rh = vec2(r, h) + vec2(-cos(slope), sin(slope)) * (inward + wave);
	float c = cos(round_at); float s = sin(round_at);
	return vec3(c * rh.x - s * side, rh.y, s * rh.x + c * side) * size;
}
void vertex() {
	ring = UV2.y;
	own = fract(sin(UV2.x * 91.7 + UV2.y * 47.3) * 4375.5);
	float o = clamp(open * 1.45 - ring * 0.16 - own * 0.20, 0.0, 1.0);
	o = o * o * (3.0 - 2.0 * o);
	shown = o;
	vec3 p = bent(UV, UV2.x, ring, o, own);
	float d = 0.02;
	vec3 px = bent(UV + vec2(d, 0.0), UV2.x, ring, o, own) - bent(UV - vec2(d, 0.0), UV2.x, ring, o, own);
	vec3 py = bent(UV + vec2(0.0, UV.y > 0.9 ? 0.0 : d), UV2.x, ring, o, own) - bent(UV - vec2(0.0, UV.y > 0.9 ? d : 0.0), UV2.x, ring, o, own);
	VERTEX = p;
	vec3 n = cross(px, py);
	NORMAL = length(n) > 0.0000001 ? normalize(n) : vec3(0.0, 1.0, 0.0);
}
void fragment() {
	float v = UV.y;
	float across = abs(UV.x);
	if (leaf > 0.5) {
		float rib = 1.0 - smoothstep(0.0, 0.10, across);
		ALBEDO = deep.rgb * mix(0.75, 1.15, v) + rib * 0.03;
	} else if (ring > 1.5) {
		ALBEDO = mix(pale.rgb * 0.8, stamen.rgb, step(0.84, v));
		EMISSION = stamen.rgb * step(0.84, v) * lit * 0.35;
	} else {
		// White at the throat, then blue; darker veins fan out to the rim, and the rim itself is pale.
		float throat = 1.0 - smoothstep(0.05, 0.42, v + 0.10 * across);
		float vein = smoothstep(0.30, 0.0, abs(fract(UV.x * (3.2 - 0.8 * v) + 0.5) - 0.5)) * smoothstep(0.08, 0.4, v) * (1.0 - smoothstep(0.75, 1.0, v));
		vec3 c = mix(pale.rgb, deep.rgb, smoothstep(0.10, 0.85, v) * 0.92);
		c = mix(c, pale.rgb, smoothstep(0.80, 1.0, across) * 0.30 + (ring > 0.5 ? 0.16 : 0.0));
		c *= mix(0.86, 1.10, own) * (1.0 - 0.20 * vein);
		c = mix(c, c * vec3(1.35, 0.95, 1.10), smoothstep(0.7, 1.0, v) * 0.5);
		c = mix(c, vec3(0.80, 0.88, 0.98), throat * 0.6);
		ALBEDO = c;
		EMISSION = (c * (0.12 + 0.30 * throat)) * lit;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}"""

## The stem along a bow of four points. UV2.x: how far along it is; it is as long as `grown` says.
const STEM := """shader_type spatial;
#include \"res://src/client/toon_light.gdshaderinc\"
uniform vec4 deep : source_color;
uniform vec3 p0; uniform vec3 p1; uniform vec3 p2; uniform vec3 p3;
uniform float grown = 0.0;
vec3 bow(float t) { float u = 1.0 - t; return u*u*u*p0 + 3.0*u*u*t*p1 + 3.0*u*t*t*p2 + t*t*t*p3; }
void vertex() {
	float t = UV2.x * grown;
	vec3 along = normalize(bow(min(t + 0.01, 1.01)) - bow(t - 0.01));
	vec3 side = normalize(cross(along, vec3(0.31, 0.12, 0.94)));
	vec3 ahead = cross(side, along);
	vec3 n = side * cos(UV2.y) + ahead * sin(UV2.y);
	VERTEX = bow(t) + n * mix(0.0062, 0.0040, UV2.x) * smoothstep(0.0, 0.2, grown);
	NORMAL = n;
}
void fragment() {
	ALBEDO = deep.rgb * mix(0.8, 1.2, UV2.x);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}"""

static var _shaders: Dictionary = {}
static var _flower_mesh: ArrayMesh
static var _leaf_mesh: ArrayMesh
static var _stem_mesh: ArrayMesh

var player: Player
var _time := -1.0  # since his death; -1: he lives
var _back := -1.0  # since he was raised
var _was_gone := 0.0
var _surfaces: Array = []  # [mesh, surface, the material it had, the one that goes, whether it is the sword]
var _worn: Array[GeometryInstance3D] = []
var _sk: Skeleton3D
var _head := -1
var _skull: MeshInstance3D
var _bone: ShaderMaterial
var _shade: MeshInstance3D
var _up := Vector3.UP  # the ground's slope under it, in this node's space
var _from := Transform3D.IDENTITY
var _low := 0.0  # the ground under it, in this node's space
var _rested := INF
var _touched := 0
var _flower: Node3D
var _petals: ShaderMaterial
var _leaves: ShaderMaterial
var _stem: ShaderMaterial
var _glow: OmniLight3D
var _owed := 0.0
var _pollen := 0.0


static func shader(code: String) -> Shader:
	if not _shaders.has(code):
		var made := Shader.new()
		made.code = code
		_shaders[code] = made
	return _shaders[code]


static func _look(code: String, values: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader(code)
	for key: String in values:
		mat.set_shader_parameter(key, values[key])
	return mat


## The shader his surfaces turn to dust in, made out of their own.
static func dust() -> Shader:
	var code := Palette.TOON_TEXTURED.code
	code = code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode cull_disabled;")
	code = code.replace("varying vec3 rest;", "varying vec3 rest;\n" + GOING)
	code = code.replace("	rest = CUSTOM0.xyz;\n", "	rest = CUSTOM0.xyz;\n" + GOING_VERTEX)
	code = code.replace("void fragment() {\n", "void fragment() {\n" + GOING_FRAGMENT)
	code = code.replace("	ALBEDO = c;\n", "	ALBEDO = mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))) * 0.42 + 0.03, ashen);\n")
	code = code.replace("	EMISSION = light * left;\n", "	EMISSION = light * left + vec3(0.30, 0.45, 0.85) * lip * 0.10;\n")
	return shader(code)


## Everything there is to it, at once and still, for the warm-up.
static func shown() -> Node3D:
	var node: Node3D = Me.new()
	node.set_process(false)
	node._raise_flower()
	node._make_skull()
	node._set_flower(1.0, 1.0, 1.0)
	var body := MeshInstance3D.new()
	body.mesh = SphereMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = dust()
	mat.set_shader_parameter("gone", 0.4)
	body.material_override = mat
	node.add_child(body)
	return node


func _process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	if player.alive or player.waiting:
		if _time >= 0.0:
			_rise()
		if _back >= 0.0:
			_gather(delta)
		return
	if _time < 0.0:
		_die()
	_time += delta
	# Over before its time: the player has seen enough (Spectator), and it stays so.
	if player.farewell and not player.farewell.over():
		player.farewell.time = _time
	_go(clampf((_time - DUST.x) / (DUST.y - DUST.x), 0.0, 1.0), clampf((_time - DUST.x - SWORD_LATE) / (DUST.y - DUST.x), 0.0, 1.0))
	if _time >= DUST.x and _time < DUST.y + SWORD_LATE:
		_blow(delta)
	_drop(delta)
	if _time >= _rested:
		_bloom(delta, _time - _rested)


func _die() -> void:
	_forget()
	_time = 0.0
	_was_gone = 0.0
	_rested = INF
	_touched = 0
	_dress()
	if player.farewell == null:
		player.farewell = Farewell.new(FALLS + 1.0 + LOOK)
		_frame(player.visual.global_position + Vector3.UP * 0.5)


## Takes hold of what he is made of and what he wears.
func _dress() -> void:
	for sk: Skeleton3D in player.visual.find_children("*", "Skeleton3D", true, false):
		if sk.find_bone("head") >= 0 and sk.find_bone("sword") >= 0:
			_sk = sk
			_head = sk.find_bone("head")
	for mi: MeshInstance3D in player.visual.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or is_ancestor_of(mi):
			continue
		if mi.has_meta("painted"):
			for i in mi.mesh.get_surface_count():
				var had := mi.get_active_material(i) as ShaderMaterial
				if had == null or had.shader != Palette.TOON_TEXTURED:
					continue
				var going := had.duplicate() as ShaderMaterial
				going.shader = dust()
				going.set_shader_parameter("wind", mi.global_basis.orthonormalized().inverse() * WIND)
				_surfaces.append([mi, i, mi.get_surface_override_material(i), going, had.resource_name == "toll_sword"])
		elif mi.get_parent() is BoneAttachment3D or mi.has_meta("worn"):
			_worn.append(mi)


## So much of him has gone, and of his sword.
func _go(gone: float, sword: float) -> void:
	var on := gone > 0.0
	var was := _was_gone > 0.0
	_was_gone = gone
	for had: Array in _surfaces:
		if not is_instance_valid(had[0]):
			continue
		var mi := had[0] as MeshInstance3D
		if on != was:
			mi.set_surface_override_material(had[1], had[3] if on else had[2])
		if on:
			(had[3] as ShaderMaterial).set_shader_parameter("gone", sword if had[4] else gone)
	for thing in _worn:
		if is_instance_valid(thing):
			thing.transparency = smoothstep(0.1, 0.6, gone)


## The dust itself, off what goes just now: from the hands and the hem first, from the hood last.
func _blow(delta: float) -> void:
	if _sk == null or player.world == null or player.world.fx_root() == null:
		return
	_owed += delta * 85.0
	var motes := FxMotes.of(player.world.fx_root())
	var gone := (_time - DUST.x) / (DUST.y - DUST.x)
	while _owed >= 1.0:
		_owed -= 1.0
		var bones: Array = ["hand.R", "hand.L", "shin.R", "shin.L", "hips"] if gone < 0.35 else (["hips", "spine", "thigh.R", "thigh.L", "chest"] if gone < 0.7 else ["chest", "neck", "head", "sword"])
		var bone := _sk.find_bone(bones.pick_random())
		if bone < 0:
			continue
		var at := (_sk.global_transform * _sk.get_bone_global_pose(bone)).origin
		at += Vector3(randf_range(-0.17, 0.17), randf_range(-0.12, 0.16), randf_range(-0.17, 0.17))
		var away := WIND * randf_range(0.7, 1.9) + Vector3(randf_range(-0.3, 0.3), randf_range(0.0, 0.5), randf_range(-0.3, 0.3))
		if randf() < 0.45:
			motes.puff(at, away, ASH, randf_range(0.9, 1.7), 0.03, 0.26, 0.5, 0.15)
		else:
			motes.puff(at, away * 1.2, Color(PALE, 0.8) if randf() < 0.22 else Color(ASH, 0.9), randf_range(1.0, 2.2), 0.018, 0.006, 0.35, 0.12)


func _make_skull() -> void:
	if _skull:
		return
	_skull = MeshInstance3D.new()
	_skull.name = "TollSkull"
	var scene := (load(SKULL) as PackedScene).instantiate()
	_skull.mesh = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	scene.free()
	_bone = _look(SKULL_LOOK, {"bone": BONE, "light": LIGHT})
	_skull.material_override = _bone
	add_child(_skull)
	_shade = MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(0.52, 0.46)
	_shade.mesh = sheet
	_shade.material_override = _look(SHADE, {})
	add_child(_shade)


## Where the skull is in his hood now, in this node's space.
func _in_hood() -> Transform3D:
	var hood := _sk.global_transform * _sk.get_bone_global_pose(_head) * _sk.get_bone_global_rest(_head).affine_inverse()
	return global_transform.affine_inverse() * hood * Transform3D(Basis.from_scale(Vector3.ONE * SIZE), IN_HOOD)


static func lying() -> Basis:
	return Basis(Vector3.UP, LIES.y) * Basis(Vector3.RIGHT, LIES.x) * Basis(Vector3.BACK, LIES.z)


## The lowest point of the skull as it lies under its own middle, metres.
func _foot() -> float:
	var turned := lying()
	var lowest := 0.0
	for p: Vector3 in FEET:
		lowest = minf(lowest, (turned * p).y * SIZE)
	return -lowest - SUNK


## It stands on these, in the skull as it was made: the chin, the corners of the jaw and the back of the head.
const FEET: Array[Vector3] = [Vector3(0.0, 0.002, -0.100), Vector3(0.062, 0.022, -0.010), Vector3(-0.062, 0.022, -0.010), Vector3(0.0, 0.075, 0.090)]


func _drop(_delta: float) -> void:
	if _sk == null or _time < DUST.x:
		return
	_make_skull()
	if _time < FALLS:
		_from = _in_hood()
		_skull.transform = _from
		_skull.visible = _was_gone > 0.45
		return
	_skull.visible = true
	_low = _ground(_from.origin + ROLLS)
	var end := _low + _foot()
	var t := _time - FALLS
	var high := maxf(_from.origin.y - end, 0.0)
	var way := sqrt(2.0 * high / GRAVITY)
	var y := maxf(high - 0.5 * GRAVITY * t * t, 0.0)
	var all := way
	for i in HOPS.size():
		var up := sqrt(2.0 * HOPS[i] / GRAVITY)
		if t > all and t < all + up * 2.0:
			var k := t - all - up
			y = HOPS[i] - 0.5 * GRAVITY * k * k
		if t >= all and _touched == i:
			_touched += 1
			_knocks(i)
		all += up * 2.0
	var along := clampf(t / all, 0.0, 1.0)
	var turned := 1.0 - pow(1.0 - along, 1.7)
	var flat := _from.origin.lerp(_from.origin + ROLLS, turned)
	var basis_now := _from.basis.get_rotation_quaternion().slerp(lying().get_rotation_quaternion(), turned)
	# It nods once more as it comes to rest.
	var nod := sin(maxf(t - all, 0.0) * 13.0) * 0.05 * exp(-maxf(t - all, 0.0) * 5.0) if t > all else 0.0
	_skull.transform = Transform3D((Basis(basis_now) * Basis(Vector3.RIGHT, nod)).scaled(Vector3.ONE * SIZE), Vector3(flat.x, end + y, flat.z))
	_shade.transform = Transform3D(Basis(Quaternion(Vector3.UP, _up)), Vector3(flat.x, _low, flat.z) + _up * 0.035)
	(_shade.material_override as ShaderMaterial).set_shader_parameter("amount", clampf(1.0 - y * 2.2, 0.0, 1.0) * minf(t * 4.0, 1.0))
	if along >= 1.0 and _rested == INF:
		_rested = _time
		if player.farewell and not player.farewell.over():
			player.farewell.length = _time + LOOK
	var middle := global_transform * (_skull.transform * Vector3(0.0, 0.20, 0.0))
	_frame(middle)


func _knocks(hop: int) -> void:
	var at := global_transform * Vector3(_from.origin.x, _low, _from.origin.z)
	Sfx.play_at("toll_skull", at, -7.0 * hop)
	if player.world == null or player.world.fx_root() == null:
		return
	var motes := FxMotes.of(player.world.fx_root())
	for n in FxMotes.some(9.0 - 5.0 * hop, at):
		var a := Vector2.from_angle(randf() * TAU)
		motes.puff(at + Vector3.UP * 0.03, Vector3(a.x, 0.3, a.y) * randf_range(0.3, 0.9), ASH, randf_range(0.6, 1.1), 0.05, 0.28, 3.0, 0.1)


## The ground under a place of this node's space, as a height in it.
func _ground(at: Vector3) -> float:
	var place := global_transform * at
	var ray := PhysicsRayQueryParameters3D.create(place + Vector3.UP * 0.6, place + Vector3.DOWN * 4.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return 0.0
	_up = (global_basis.inverse() * (hit.normal as Vector3)).normalized()
	return (global_transform.affine_inverse() * (hit.position as Vector3)).y


## Where one looks at it from: close, a little from above, over nothing that stands in the way.
func _frame(middle: Vector3) -> void:
	if player.farewell == null:
		return
	var size := global_basis.get_scale().y
	var eye := middle + global_basis.orthonormalized() * Vector3(0.34, 0.27, 0.88) * size
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(middle, eye, 1))
	if hit:
		eye = (hit.position as Vector3).lerp(middle, 0.25)
	var k := 1.0 if player.farewell.eye == Vector3.ZERO else 0.12
	player.farewell.at = player.farewell.at.lerp(middle + Vector3.UP * 0.07 * size, k)
	player.farewell.eye = player.farewell.eye.lerp(eye, k)


func _raise_flower() -> void:
	if _flower:
		return
	_stem = _look(STEM, {"deep": GREEN})
	var stem := MeshInstance3D.new()
	stem.mesh = _tube()
	stem.material_override = _stem
	stem.custom_aabb = AABB(Vector3.ONE * -1.0, Vector3.ONE * 3.0)
	add_child(stem)
	_flower = Node3D.new()
	add_child(_flower)
	_petals = _look(PETALS, {"deep": PETAL, "pale": PALE, "stamen": STAMEN})
	var head := MeshInstance3D.new()
	head.mesh = _head_mesh()
	head.material_override = _petals
	head.custom_aabb = AABB(Vector3.ONE * -0.3, Vector3.ONE * 0.6)
	_flower.add_child(head)
	_leaves = _look(PETALS, {"deep": GREEN, "pale": GREEN, "stamen": GREEN, "leaf": 1.0, "size": 1.0})
	var leaves := MeshInstance3D.new()
	leaves.name = "Leaves"
	leaves.mesh = _leaf_ring()
	leaves.material_override = _leaves
	leaves.custom_aabb = head.custom_aabb
	add_child(leaves)
	_glow = OmniLight3D.new()
	_glow.light_color = LIGHT
	_glow.omni_range = 1.9
	_glow.light_energy = 0.0
	_glow.shadow_enabled = false
	_flower.add_child(_glow)
	_glow.position = Vector3(0.0, 0.10, 0.0)


## The stem is so far up, the leaves so far out, the flower so far open.
func _set_flower(grown: float, leafed: float, opened: float) -> void:
	var here := _skull.transform
	var root := here * ROOT
	var out := here * BREAK
	var size := SIZE
	var t := Time.get_ticks_msec() / 1000.0
	# It leans to whoever looks and never stands quite still.
	var sway := Vector3(sin(t * 0.9), 0.0, sin(t * 0.67 + 1.3)) * 0.007 * opened
	var tip := out + Vector3(0.020, 0.150, 0.050) * size + sway
	var points: Array[Vector3] = [root, out + Vector3(-0.012, 0.030, -0.018) * size, out + Vector3(-0.028, 0.125, 0.0) * size + sway * 0.4, tip]
	for i in 4:
		_stem.set_shader_parameter("p%d" % i, points[i])
	_stem.set_shader_parameter("grown", grown)
	var at := points[0].bezier_interpolate(points[1], points[2], points[3], grown)
	var ahead := points[0].bezier_derivative(points[1], points[2], points[3], maxf(grown, 0.01)).normalized()
	# As a bud it hangs its head a little, and lifts it to open.
	var axis := (ahead + Vector3(-0.34, 0.0, 0.10) * opened + Vector3(0.25, -0.25, 0.1) * (1.0 - opened) * grown).normalized()
	_flower.transform = Transform3D(Basis(Quaternion(Vector3.UP, axis)).scaled(Vector3.ONE * size * smoothstep(0.25, 0.8, grown)), at)
	_flower.visible = grown > 0.25
	_petals.set_shader_parameter("open", opened)
	var lit := smoothstep(0.0, 0.6, opened) * (0.92 + 0.08 * sin(t * 1.4))
	_petals.set_shader_parameter("lit", 0.35 * smoothstep(0.3, 1.0, grown) + 0.65 * lit)
	_glow.light_energy = 0.10 * grown + 0.55 * lit
	_bone.set_shader_parameter("lit", minf(grown * 1.5, 1.0) * (0.75 + 0.25 * lit))
	var leaves := get_node("Leaves") as Node3D
	leaves.visible = leafed > 0.0
	leaves.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), points[0].bezier_interpolate(points[1], points[2], points[3], 0.42))
	_leaves.set_shader_parameter("open", leafed)


func _bloom(delta: float, since: float) -> void:
	_raise_flower()
	var grown := smoothstep(GROWS.x, GROWS.y, since)
	var opened := clampf((since - OPENS.x) / (OPENS.y - OPENS.x), 0.0, 1.0)
	if since >= OPENS.x and since - delta < OPENS.x:
		Sfx.play_at("toll_bloom", global_transform * _skull.position)
	_set_flower(grown, smoothstep(LEAFS.x, LEAFS.y, since), opened)
	if player.world == null or player.world.fx_root() == null:
		return
	# A breath of light as it opens, and then a mote now and again.
	_pollen += delta * (15.0 * smoothstep(0.25, 0.5, opened) * (1.0 - smoothstep(0.75, 1.0, opened)) + 1.6 * smoothstep(0.9, 1.0, opened))
	var motes := FxMotes.of(player.world.fx_root())
	while _pollen >= 1.0:
		_pollen -= 1.0
		var at := _flower.global_position + _flower.global_basis.y * 0.05 + Vector3(randf_range(-0.06, 0.06), 0.0, randf_range(-0.06, 0.06))
		motes.puff(at, Vector3(randf_range(-0.12, 0.16), randf_range(0.10, 0.26), randf_range(-0.12, 0.12)), Color(PALE, 0.85), randf_range(1.6, 2.8), 0.010, 0.004, 0.3, 0.02, 1.0)


## He is raised: the flower lets its petals go and what was dust comes back to him, head first.
func _rise() -> void:
	player.farewell = null
	if player.waiting or _time < DUST.x:
		_forget()
		return
	_back = 0.0
	_time = -1.0
	if _flower and _flower.visible and player.world and player.world.fx_root():
		var motes := FxMotes.of(player.world.fx_root())
		for n in 16:
			var a := Vector2.from_angle(randf() * TAU) * randf_range(0.3, 0.9)
			motes.puff(_flower.global_position, Vector3(a.x, randf_range(0.3, 1.0), a.y), Color(PALE if n % 3 == 0 else PETAL.lightened(0.25), 0.95), randf_range(0.8, 1.5), 0.034, 0.010, 1.6, -0.25, 0.3)


func _gather(delta: float) -> void:
	_back += delta
	var left := 1.0 - clampf(_back / GATHERS, 0.0, 1.0)
	if left <= 0.0:
		_forget()
		return
	_go(minf(left, 0.999), minf(left, 0.999))
	if _flower:
		_set_flower(clampf(1.0 - _back * 5.0, 0.0, 1.0), clampf(1.0 - _back * 5.0, 0.0, 1.0), clampf(1.0 - _back * 6.0, 0.0, 1.0))
	if _skull and _sk:
		# The skull goes up into the hood that forms round it.
		_skull.transform = _skull.transform.interpolate_with(_in_hood(), 1.0 - exp(-delta * 14.0))
		_skull.visible = left > 0.35
		_shade.visible = false


## Everything as it was.
func _forget() -> void:
	_go(0.0, 0.0)
	_time = -1.0
	_back = -1.0
	_surfaces.clear()
	_worn.clear()
	for child in get_children():
		child.queue_free()
	_skull = null
	_shade = null
	_flower = null
	_glow = null


# ---------------------------------------------------------------- the meshes: flat strips the shader bends

static func _strips(strips: Array, wide: int, long: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for strip: Vector2 in strips:
		for j in long + 1:
			for i in wide + 1:
				st.set_uv(Vector2(2.0 * i / wide - 1.0, float(j) / long))
				st.set_uv2(strip)
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(i * 0.001, j * 0.001, strip.x * 0.001))
		for j in long:
			for i in wide:
				var a := base + j * (wide + 1) + i
				for k: int in [a, a + 1, a + wide + 1, a + 1, a + wide + 2, a + wide + 1]:
					st.add_index(k)
		base += (wide + 1) * (long + 1)
	return st.commit()


static func _head_mesh() -> ArrayMesh:
	if _flower_mesh == null:
		var strips: Array = []
		for i in 6:
			strips.append(Vector2(TAU * i / 6.0, 0.0))
		for i in 5:
			strips.append(Vector2(TAU * i / 5.0 + 0.4, 1.0))
		for i in 13:
			strips.append(Vector2(TAU * i / 13.0 * 5.0 + 0.1, 2.0))
		_flower_mesh = _strips(strips, 8, 12)
	return _flower_mesh


static func _leaf_ring() -> ArrayMesh:
	if _leaf_mesh == null:
		_leaf_mesh = _strips([Vector2(0.5, 0.0), Vector2(2.3, 0.0), Vector2(4.4, 0.0)], 4, 10)
	return _leaf_mesh


static func _tube() -> ArrayMesh:
	if _stem_mesh == null:
		const SIDES := 6
		const LONG := 18
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in LONG + 1:
			for i in SIDES + 1:
				st.set_uv2(Vector2(float(j) / LONG, TAU * i / SIDES))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(i * 0.001, j * 0.001, 0.0))
		for j in LONG:
			for i in SIDES:
				var a := j * (SIDES + 1) + i
				for k: int in [a, a + SIDES + 1, a + 1, a + 1, a + SIDES + 1, a + SIDES + 2]:
					st.add_index(k)
		_stem_mesh = st.commit()
	return _stem_mesh
