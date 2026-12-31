extends RefCounted
## Client: what Toll's abilities look like (toll.gd). Grey steel and a pale grave light, no neon: the arc of his
## sword, the chain, and the figure that thins out as he runs. Looks only.

const Me := preload("toll_fx.gd")
const TollGrave := preload("toll_grave.gd")
const TollBloom := preload("toll_bloom.gd")

const STEEL := Color(0.80, 0.84, 0.80)
const SOUL := Color(0.72, 0.86, 0.80)
const IRON := Color(0.34, 0.35, 0.33)

## The part of the blade that leaves the light, metres from the right fist to the point (tools/blender/toll_clips.py).
const BLADE := Vector2(0.62, 1.33)
## Seconds the blade draws its trail before and after it lands: [cut, wide].
const TRAIL := [Vector2(0.085, 0.09), Vector2(0.10, 0.10)]
const TRAIL_LIFE := [0.20, 0.30]

## The air the blade has torn: hard and pale along its point, a cold light within, streaks that run after it and the ribbon
## going to rags from its old end. UV.x: 1 where the blade is, 0 where it ends; UV.y: 0 at the hilt, 1 at the point.
const TORN := """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 steel : source_color;
uniform vec4 soul : source_color;
uniform float heavy = 0.0;
float hash1(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 23758.54); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1, 0)), f.x), mix(hash1(i + vec2(0, 1)), hash1(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float streak = noise(vec2(UV.x * 2.5, UV.y * 26.0)) * 0.6 + noise(vec2(UV.x * 6.0, UV.y * 60.0)) * 0.4;
	float rag = smoothstep(-0.05, 0.30, UV.x - streak * 0.75 * (1.0 - UV.x));
	float across = smoothstep(0.02, 0.55, UV.y);
	float point = smoothstep(0.86, 0.96, UV.y) * smoothstep(1.0, 0.985, UV.y);
	float body = across * rag * UV.x * (0.45 + 0.55 * streak);
	vec3 c = mix(soul.rgb * 0.72, steel.rgb, smoothstep(0.35, 0.9, UV.x * across + 0.25 * streak));
	ALBEDO = mix(c, vec3(1.0, 0.99, 0.94), max(point, smoothstep(0.86, 1.0, UV.x) * across) * 0.9);
	ALPHA = clamp(body * (0.62 + 0.25 * heavy) + point * rag * 0.95, 0.0, 1.0);
}"""

## The wide blow: half a ring on the ground's plane that runs from one side to the other. UV.x along it, UV.y outward.
const ARC := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
uniform vec4 steel : source_color;
uniform float age = 0.0;
void fragment() {
	float head = smoothstep(0.0, 0.45, age) * 1.25;
	float behind = head - UV.x;
	float tail = smoothstep(0.0, 0.03, behind) * (1.0 - smoothstep(0.1, 0.75, behind));
	float brush = 0.75 + 0.25 * sin(UV.y * 23.0 + 2.0 * sin(UV.x * 9.0));
	float across = smoothstep(0.15, 0.85, UV.y) * smoothstep(1.0, 0.95, UV.y);
	float ends = smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.92, UV.x);
	ALBEDO = steel.rgb;
	ALPHA = tail * across * brush * ends * 0.5 * (1.0 - smoothstep(0.5, 1.0, age));
}"""
## The same half ring on its way without him: whole from end to end, hard along its front and torn behind.
const WAVE := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
uniform vec4 steel : source_color;
uniform vec4 soul : source_color;
uniform float age = 0.0;
void fragment() {
	float ends = smoothstep(0.0, 0.30, UV.x) * smoothstep(1.0, 0.70, UV.x);
	float edge = smoothstep(1.0, 0.95, UV.y);
	float rag = 0.55 + 0.45 * sin(UV.x * 61.0 + 5.0 * sin(UV.x * 17.0) + age * 20.0);
	float behind = smoothstep(0.35 + 0.35 * rag, 0.97, UV.y);
	ALBEDO = mix(soul.rgb * 0.8, steel.rgb, smoothstep(0.75, 0.95, UV.y));
	ALPHA = ends * edge * behind * (0.45 + 0.4 * smoothstep(0.88, 0.95, UV.y)) * smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.75, 1.0, age));
}"""
## Links seen from the side and from the edge in turn, drawn on a strip. UV.x counts them, UV.y goes across.
const CHAIN := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_prepass_alpha;
uniform vec4 iron : source_color;
uniform vec4 soul : source_color;
uniform float age = 0.0;
void fragment() {
	vec2 p = vec2(fract(UV.x) - 0.5, UV.y - 0.5) * 2.0;
	bool flat_one = mod(floor(UV.x), 2.0) < 1.0;
	float ring = abs(length(p * vec2(0.72, 1.15)) - 0.66) - 0.22;
	float bar = max(abs(p.y) - 0.17, abs(p.x) - 1.0);
	float d = flat_one ? ring : bar;
	float shade = 0.75 + 0.5 * (0.5 - UV.y);
	ALBEDO = mix(iron.rgb * shade, soul.rgb, smoothstep(0.35, 1.0, age) * 0.8);
	ALPHA = (1.0 - smoothstep(-0.03, 0.03, d)) * (1.0 - smoothstep(0.55, 1.0, age));
}"""

## A ghost in two passes. This one draws nothing and only keeps how near his outside is.
const OUTSIDE := """shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_always, shadows_disabled, fog_disabled;
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}"""
## And this one the figure: thin 0 as it was painted, 1 a hollow with a cold edge, in which mist goes up and which has no feet.
const GHOST := """shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, shadows_disabled;
#include \"res://src/client/toon_light.gdshaderinc\"
#include \"res://src/client/hero_space.gdshaderinc\"
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float brightness = 1.0;
uniform vec4 soul : source_color = vec4(0.72, 0.86, 0.80, 1.0);
uniform float thin : hint_range(0.0, 1.0) = 0.0;
varying vec3 rest;
void vertex() {
	rest = CUSTOM0.xyz;
}
void fragment() {
	vec3 painted = texture(albedo_texture, UV).rgb * albedo.rgb * brightness;
	float edge = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = space_cel(edge, 0.50) * 0.30 + space_cel(edge, 0.74) * 0.70;
	float mist = space_noise(rest * vec3(9.0, 4.0, 9.0) - vec3(0.0, TIME * 0.8, 0.0)) * 0.67
			+ space_noise(rest * vec3(19.0, 8.0, 19.0) - vec3(0.0, TIME * 1.3, 0.0)) * 0.33;
	float wisp = space_cel(mist, 0.56);
	float feet = smoothstep(0.02, 0.75, rest.y + (mist - 0.5) * 0.5);
	float grey = dot(painted, vec3(0.3, 0.6, 0.1));
	float hollow = (0.10 + 0.13 * wisp + 0.30 * grey + 0.62 * rim) * mix(0.12, 1.0, feet);
	ALBEDO = mix(painted, soul.rgb * (0.25 + grey), thin);
	EMISSION = soul.rgb * (0.05 + 0.10 * wisp + 0.42 * rim) * thin;
	ALPHA = mix(1.0, hollow, smoothstep(0.0, 1.0, thin));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}"""
## The shell round him while nothing can hurt him.
const WARD := Color(0.45, 0.95, 0.90)
## As long as this off the ground he still counts as on it (toll.gd AIR_GRACE).
const AIR_GRACE := 0.1

static var _shaders: Dictionary = {}


static func register(api: ModApi) -> void:
	api.vfx({"id": "toll_slash", "play": _slash})
	api.vfx({"id": "toll_arc", "play": _arc})
	api.vfx({"id": "toll_wave", "play": _wave})
	api.vfx({"id": "toll_echo", "play": _echo})
	api.vfx({"id": "toll_knell", "play": _knell, "warmup": false})
	api.vfx({"id": "toll_chain", "play": _chain})
	api.vfx({"id": "toll_shroud", "play": _shroud})
	api.vfx({"id": "toll_bloom", "play": _bloom})
	api.vfx({"id": "toll_loose", "play": _loose})
	api.vfx({"id": "toll_won", "play": _won, "warmup": false})
	TollGrave.register(api)


static func _material(code: String) -> ShaderMaterial:
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	var mat := ShaderMaterial.new()
	mat.shader = _shaders[code]
	return mat


static func _sheet(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## One blow: the ribbon behind the blade, and under the wide one the arc and the dust it raises. lands: seconds until the
## blade does; pace: how fast it goes.
static func swing(p: Player, wide: bool, reach: float, lands: float, pace: float) -> void:
	var parent := p.world.fx_root()
	if parent == null:
		return
	var trail: Vector2 = TRAIL[1 if wide else 0] / pace
	Fx.show("toll_slash", parent, {"position": p.position, "player": p, "starts": lands - trail.x, "ends": lands + trail.y, "heavy": wide})
	if wide:
		Fx.show("toll_arc", parent, {"position": p.position, "player": p, "radius": reach, "wait": maxf(lands - 0.10 / pace, 0.0)})


static func _slash(parent: Node3D, args: Dictionary) -> Node:
	var node := Slash.new()
	node.setup(args)
	parent.add_child(node)
	return node


## The ribbon behind the blade: it follows the bone "sword" of his figure from args.starts to args.ends.
class Slash extends Node3D:
	var _from := 0.0
	var _until := 0.1
	var _time := 0.0
	var _trail := BladeTrail.new()
	var _blade: BoneAttachment3D
	var _point := Vector3.INF
	var _stuck := 0.0
	var _due := 0.0  # time since the light was last drawn

	func setup(args: Dictionary) -> void:
		_from = float(args.get("starts", 0.0))
		_until = float(args.get("ends", 0.1))
		var look := Me._material(Me.TORN)
		look.set_shader_parameter("steel", Me.STEEL)
		look.set_shader_parameter("soul", Me.SOUL)
		look.set_shader_parameter("heavy", 1.0 if args.get("heavy", false) else 0.0)
		_trail.material_override = look
		_trail.life = Me.TRAIL_LIFE[1 if args.get("heavy", false) else 0]
		add_child(_trail)
		var player: Player = args.get("player")
		if player and player.visual:
			_blade = Me.blade_of(player.visual)

		# Drawn when the figure stands as this frame shows it: the light starts at the blade, not a frame behind it.
		if _blade:
			(_blade.get_parent() as Skeleton3D).skeleton_updated.connect(_draw)

	func _process(delta: float) -> void:
		_due += delta
		if not is_instance_valid(_blade) or _due > 0.1:
			_draw()
		if _time > _until + _trail.life:
			queue_free()

	func _draw() -> void:
		if _due <= 0.0:
			return
		var delta := _due
		_due = 0.0
		var at := _blade.global_transform if is_instance_valid(_blade) else Transform3D.IDENTITY
		var way := at.basis.y.normalized()
		var point := at.origin + way * Me.BLADE.y
		# Held for a moment in what it has met, the blade takes its light on with it afterwards.
		var stuck := _time >= _from and _time <= _until and _stuck < 0.2 and point.distance_to(_point) < 0.02
		_point = point
		if stuck:
			_stuck += delta
			return
		_time += delta
		_trail.fade(delta)
		if _time >= _from and _time <= _until and is_instance_valid(_blade):
			_trail.push(at.origin + way * Me.BLADE.x, point, _time)


## How hard the blade falls into the ground the next time, 1 as it does by itself.
static func strikes(p: Player, hard: float) -> void:
	var drag := p.visual.find_child("TollDrag", true, false) as Drag if p.visual else null
	if drag:
		drag.hard = hard


## The weight of the sword, for as long as he is there: its point ploughs the ground where it drags over it, and where it
## falls into it the earth flies and the view of whoever is near shakes. At a run his feet come down hard, too.
class Drag extends Node:
	## This near the ground the point is in it, metres; it falls into it out of this height, no slower than that, m/s.
	const NEAR := 0.22
	const HIGH := 0.6
	const FALLS := 5.0
	## Metres between two clods it turns up, and the most it can go in a frame: further he was put elsewhere.
	const CLOD := 0.13
	const LEAPS := 3.0
	const EARTH := Color(0.17, 0.145, 0.11, 0.0)  # alpha: how hot it leaves
	const DUST := Color(0.44, 0.41, 0.36, 0.26)
	## Slower than that he only shifts his feet, and from that speed on he runs and they raise the dust, m/s.
	const WALKS := 0.5
	const RUNS := 4.0
	## A foot has come down when its ankle is below the first height again after it was above the second, metres of an unscaled
	## figure (standing it is at 0.115). Not GroundTracks.Walker: in his run the right foot hangs a moment at 0.17 on its way
	## down, which that one takes for the step.
	const PLANTED := 0.125
	const LIFTED := 0.15
	## Shorter ways of a foot are no step, metres. At a walk he comes down so much more softly, dB.
	const LEAST := 0.3
	const SOFTLY := -5.0

	var player: Player
	var blade: BoneAttachment3D
	var hard := 1.0
	var _point := Vector3.INF
	var _high := false
	var _gone := 0.0
	var _feet: Array[BoneAttachment3D] = []
	var _up: Array[bool] = [false, false]
	var _stepped: Array[Vector3] = [Vector3.INF, Vector3.INF]  # where each foot came down the last time

	func _process(delta: float) -> void:
		if delta <= 0.0 or not is_instance_valid(player) or player.world == null or player.world.fx_root() == null:
			return
		if not is_instance_valid(blade):
			if player.visual == null:
				return
			blade = Me.blade_of(player.visual)
			_feet = [Me._held(player.visual, "foot.R", "TollFootR"), Me._held(player.visual, "foot.L", "TollFootL")]
			if blade == null:
				return
		var ghost := player.effects.has(Effects.index_of("toll_ghost"))
		if player.visual.is_visible_in_tree():
			_walks(Vector2(player.velocity.x, player.velocity.z).length(), ghost)
		var there := player.visual.is_visible_in_tree() and not ghost
		var point := blade.global_transform * Vector3(0.0, Me.BLADE.y, 0.0)
		var was := _point
		_point = point
		if not there or was == Vector3.INF or was.distance_to(point) > LEAPS or not bool(player.motor["grounded"]):
			return
		var level := player.world.level
		var ground := maxf(level.height_at(point.x, point.z), player.position.y - 0.4) if level else player.position.y
		var above := point.y - ground
		if above > HIGH:
			_high = true
		if above > NEAR:
			return
		var at := Vector3(point.x, ground, point.z)
		if _high:
			_high = false
			if (was.y - point.y) / delta >= FALLS:
				_thump(at)
				return
		_gone += Vector2(point.x - was.x, point.z - was.z).length()
		if _gone < CLOD:
			return
		_gone = 0.0
		var way := (point - was).normalized()
		var motes := FxMotes.of(player.world.fx_root())
		for i in FxMotes.some(1.0, at):
			motes.puff(at + Vector3.UP * 0.05, way * 0.6 + Vector3.UP * 0.3, DUST, randf_range(0.4, 0.7), 0.08, 0.45, 3.0, 0.2)
		for i in FxMotes.some(1.6, at):
			motes.bit(at, way * randf_range(0.5, 2.0) + Vector3(randf_range(-0.8, 0.8), randf_range(0.8, 2.2), randf_range(-0.8, 0.8)), EARTH,
				Vector3.ONE * randf_range(0.02, 0.045), 0.6, ground + 0.01)

	## The sound of the foot that has just come down, at the moment it is seen to; at a run the dust as well, but a ghost
	## raises none. The game's own steps, one every so many metres, are off for him (CharacterDef.own_steps).
	func _walks(speed: float, ghost: bool) -> void:
		var goes: bool = player.alive and bool(player.motor["grounded"]) and speed > WALKS
		for i in 2:
			if _feet[i] == null:
				continue
			var at := _feet[i].global_position
			var above := at.y - player.visual.global_position.y
			var height := above / player.visual.global_basis.get_scale().y
			# Followed every frame, also in the air: whether the foot was up.
			if height > LIFTED:
				_up[i] = true
			if not _up[i] or height > PLANTED:
				continue
			_up[i] = false
			if not goes:
				continue
			at.y -= above
			if Vector2(at.x - _stepped[i].x, at.z - _stepped[i].z).length() < LEAST:
				continue
			_stepped[i] = at
			# The foot by the sword is the heavier one.
			var loud := (0.0 if i == 0 else -2.5) + (0.0 if speed > RUNS else SOFTLY)
			Sfx.play_at("toll_step", at, loud)
			if player.is_local:
				Sfx.play("step", loud)
			if speed > RUNS and not ghost:
				var motes := FxMotes.of(player.world.fx_root())
				for n in FxMotes.some(3.0, at):
					var a := Vector2.from_angle(randf() * TAU)
					motes.puff(at + Vector3.UP * 0.04, Vector3(a.x, 0.35, a.y) * randf_range(0.5, 1.3), DUST, randf_range(0.35, 0.6), 0.10, 0.5, 4.0, 0.2)

	func _thump(at: Vector3) -> void:
		var motes := FxMotes.of(player.world.fx_root())
		for i in FxMotes.some(10.0 * hard, at):
			var a := Vector2.from_angle(randf() * TAU)
			var out := Vector3(a.x, 0.0, a.y)
			motes.puff(at + out * 0.15, out * randf_range(1.0, 3.4) * hard + Vector3.UP * randf_range(0.3, 1.2), DUST, randf_range(0.5, 0.9), 0.16, 0.95 * hard, 4.0, 0.25)
		for i in FxMotes.some(14.0 * hard, at):
			var a := Vector2.from_angle(randf() * TAU) * randf_range(0.4, 2.2)
			motes.bit(at, Vector3(a.x, randf_range(2.5, 6.0) * hard, a.y), EARTH, Vector3(randf_range(0.02, 0.06), randf_range(0.015, 0.03), randf_range(0.02, 0.05)), 1.1, at.y + 0.01)
		CombatFeel.quake(player.world, at, 0.45 + 0.375 * (hard - 1.0), 9.0)
		Sfx.play_at("toll_thump", at, 7.5 * (hard - 1.0))


## Where a blow lands: his foot stamps the dust up, earth and sparks fly the way the blade goes. way: 1 to his right, -1 to his
## left, 0 for the cut that comes down. met: whether the blade is in somebody.
static func land(p: Player, wide: bool, way: float, met: bool) -> void:
	var parent := p.world.fx_root()
	if parent == null:
		return
	var ahead := PlayerMotor.aim_dir(p.yaw, 0.0)
	var side := Vector3(-ahead.z, 0.0, ahead.x)
	var motes := FxMotes.of(parent)
	var blade := blade_of(p.visual) if p.visual else null
	var tip := blade.global_transform * Vector3(0.0, BLADE.y, 0.0) if blade else p.middle() + ahead * 1.6
	if bool(p.motor["grounded"]):
		var foot := p.position + ahead * 0.5 - side * 0.2
		for i in FxMotes.some(9.0 if wide else 5.0, foot):
			var a := Vector2.from_angle(randf() * TAU)
			var out := Vector3(a.x, 0.0, a.y)
			motes.puff(foot + out * 0.2, out * randf_range(1.5, 3.2) + Vector3.UP * 0.4, Color(0.44, 0.41, 0.36, 0.30), randf_range(0.35, 0.6), 0.16, 0.75, 4.0, 0.25)
		for i in FxMotes.some(7.0 if wide else 4.0, foot):
			motes.bit(foot + ahead * randf_range(0.2, 0.9) + side * randf_range(-0.4, 0.4), ahead * randf_range(0.5, 3.0) + side * way * randf_range(0.5, 3.0)
				+ Vector3.UP * randf_range(1.5, 4.0), Color(0.25, 0.22, 0.18, 0.0), Vector3.ONE * randf_range(0.02, 0.06), 0.8, p.position.y + 0.02)
	if met:
		motes.star(tip.lerp(p.middle() + ahead * 1.4, 0.4), Color(1.0, 0.97, 0.88), 1.5 if wide else 1.0, 0.10)
		for i in FxMotes.some(16.0 if wide else 9.0, tip):
			motes.spark(p.middle() + ahead * randf_range(1.0, 2.0) + side * randf_range(-0.4, 0.4), (side * way * randf_range(3.0, 9.0) + ahead * randf_range(1.0, 5.0)
				+ Vector3.UP * randf_range(-1.0, 4.0)), STEEL.lerp(Color(1.0, 0.8, 0.5), randf()), randf_range(0.15, 0.35), 0.024, 0.04)


## The bone of the blade as a node, one for every figure.
static func blade_of(figure: Node) -> BoneAttachment3D:
	return _held(figure, "sword", "TollBlade")


static func _held(figure: Node, bone: String, name: String) -> BoneAttachment3D:
	for sk: Skeleton3D in figure.find_children("*", "Skeleton3D", true, false):
		if sk.find_bone(bone) < 0:
			continue
		var found := sk.get_node_or_null(name) as BoneAttachment3D
		if found == null:
			found = BoneAttachment3D.new()
			found.name = name
			sk.add_child(found)
			found.bone_name = bone
		return found
	return null


## Half a ring on the ground's plane, from his right over the front to his left.
static func _half_ring() -> ArrayMesh:
	const N := 32
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in N:
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			# From his right over the front (-Z) to his left.
			var a := PI * (k + corner.x) / N
			var r := lerpf(0.35, 1.0, corner.y)
			st.set_uv(Vector2((k + corner.x) / N, corner.y))
			st.add_vertex(Vector3(cos(a) * r, 0.0, -sin(a) * r))
	return st.commit()


## args.player: whom it goes with; without him it stays where it is, turned by args.yaw.
static func _arc(parent: Node3D, args: Dictionary) -> Node:
	var mat := _material(ARC)
	mat.set_shader_parameter("steel", args.get("color", STEEL))
	var sheet := _sheet(_half_ring(), mat)
	parent.add_child(sheet)
	var radius := float(args.get("radius", 5.5))
	sheet.scale = Vector3(radius, 1.0, radius)
	var player: Player = args.get("player")
	var warmup: bool = args.has("warmup")
	var place := func() -> void:
		if player and is_instance_valid(player):
			sheet.position = player.position + Vector3.UP * 0.95
			sheet.rotation.y = player.yaw
		else:
			sheet.position = args.position + Vector3.UP * 0.95
			sheet.rotation.y = float(args.get("yaw", 0.0))
	place.call()
	var tween := sheet.create_tween()
	if not warmup:
		tween.tween_interval(maxf(float(args.get("wait", 0.0)), 0.001))
	tween.tween_callback(func() -> void:
		place.call()
		if warmup:
			return
		var motes := FxMotes.of(parent)
		for i in FxMotes.some(12.0, sheet.position):
			var a := sheet.rotation.y + randf_range(0.0, PI)
			var out := Vector3(cos(a), 0.0, -sin(a))
			motes.puff(sheet.position + out * radius * randf_range(0.4, 0.8) + Vector3.DOWN * 0.8, out * 2.5 + Vector3.UP * 0.6,
				Color(0.42, 0.40, 0.35, 0.3), 0.6, 0.2, 0.9, 3.0, 0.3))
	tween.tween_method(func(age: float) -> void: mat.set_shader_parameter("age", age), 0.0, 1.0, 0.34)
	tween.tween_callback(sheet.queue_free)
	return sheet


## The light of a wide blow goes on without the blade, from args.position to args.to.
static func _wave(parent: Node3D, args: Dictionary) -> Node:
	var mat := _material(WAVE)
	mat.set_shader_parameter("steel", STEEL)
	mat.set_shader_parameter("soul", args.get("color", SOUL))
	var sheet := _sheet(_half_ring(), mat)
	parent.add_child(sheet)
	var from: Vector3 = args.position
	var to: Vector3 = args.get("to", from + Vector3.FORWARD * 3.0)
	var way := to - from
	var radius := float(args.get("radius", 1.5))
	sheet.position = from
	if way.length() > 0.1:
		sheet.basis = Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT)
	sheet.scale = Vector3.ONE * radius
	var motes := FxMotes.of(parent)
	var tween := sheet.create_tween()
	tween.tween_method(func(age: float) -> void:
		mat.set_shader_parameter("age", age)
		# Its front is where it strikes: the ring is behind it.
		sheet.position = from + way * age - way.normalized() * radius
		if not args.has("warmup"):
			motes.puff(sheet.position + sheet.basis.x * randf_range(-0.8, 0.8), Vector3.UP * 0.4, Color(SOUL, 0.16), 0.5, 0.15, 0.6, 2.0, 0.2),
		0.0, 1.0, maxf(float(args.get("seconds", 0.4)), 0.05))
	tween.tween_callback(sheet.queue_free)
	return sheet


## Who he was a moment ago: his figure stays as it struck, a ghost, and strikes once more after args.wait seconds.
static func _echo(parent: Node3D, args: Dictionary) -> Node:
	var node := Node3D.new()
	parent.add_child(node)
	var world: Node = parent
	while world and not world is World:
		world = world.get_parent()
	var p: Player = (world as World).players.get(int(args.get("peer", 0))) if world else null
	if p and p.visual:
		_stand_in(node, p.visual)
	var wait := float(args.get("wait", 0.7))
	_arc(parent, args.merged({"color": SOUL, "wait": maxf(wait - 0.10, 0.0)}))
	var at: Vector3 = args.position
	var tween := node.create_tween()
	tween.tween_interval(wait + 0.08)
	tween.tween_callback(func() -> void:
		var motes := FxMotes.of(parent)
		for i in FxMotes.some(8.0, at):
			motes.puff(at + Vector3(randf_range(-0.3, 0.3), randf_range(0.2, 1.6), randf_range(-0.3, 0.3)), Vector3.UP * 0.5, Color(SOUL, 0.2), 0.6, 0.15, 0.6, 2.0, 0.2)
		node.queue_free())
	return node


## A copy of a figure in the pose it has now, as a ghost.
static func _stand_in(under: Node3D, figure: Node) -> void:
	for sk: Skeleton3D in figure.find_children("*", "Skeleton3D", true, false):
		var painted := sk.find_children("*", "MeshInstance3D", true, false).filter(func(mi: MeshInstance3D) -> bool:
			return mi.has_meta("painted") and mi.mesh != null and mi.skin != null)
		if painted.is_empty():
			continue
		var bones := Skeleton3D.new()
		for i in sk.get_bone_count():
			bones.add_bone(sk.get_bone_name(i))
			bones.set_bone_parent(i, sk.get_bone_parent(i))
			bones.set_bone_rest(i, sk.get_bone_rest(i))
			bones.set_bone_pose(i, sk.get_bone_pose(i))
		under.add_child(bones)
		bones.global_transform = sk.global_transform
		for mi: MeshInstance3D in painted:
			var copy := MeshInstance3D.new()
			copy.mesh = mi.mesh
			copy.skin = mi.skin
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bones.add_child(copy)
			copy.skeleton = NodePath("..")
			for i in mi.mesh.get_surface_count():
				# While he is a ghost himself, his own surfaces are ghostly ones: there is no paint to take over.
				var look := Shroud.ghost_of(mi.mesh.surface_get_material(i) as ShaderMaterial if mi.get_active_material(i) == null else mi.get_active_material(i) as ShaderMaterial)
				(look.next_pass as ShaderMaterial).set_shader_parameter("thin", 1.0)
				copy.set_surface_override_material(i, look)


## The bell that judges.
static func _knell(_parent: Node3D, args: Dictionary) -> Node:
	Sfx.play_at("toll_bell", args.position + Vector3.UP * 2.0)
	return null


## A duel is won: the graveyard gives up its light. What it brought stands on the icon of the duel.
static func _won(parent: Node3D, args: Dictionary) -> Node:
	var grave := parent.get_node_or_null("TollGrave%d" % int(args.get("peer", 0)))
	if grave and not grave.is_queued_for_deletion():
		grave.win()
	return null


## Whom the chain held him to is dead: the links burst and are his again.
static func _loose(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.position
	var motes := FxMotes.of(parent)
	motes.star(at, Color(SOUL, 0.8), 1.1, 0.16)
	for i in FxMotes.some(12.0, at):
		var way := Vector3(randf_range(-1.0, 1.0), randf_range(-0.2, 1.0), randf_range(-1.0, 1.0))
		motes.bit(at + way * 0.3, way * 4.0 + Vector3.UP * 1.5, IRON.lightened(0.2), Vector3(0.03, 0.09, 0.05), 0.8, at.y - 1.0)
		motes.spark(at, way * 7.0, SOUL, randf_range(0.2, 0.45))
	if not args.has("warmup"):
		Sfx.play_at("toll_links", at)
	return null


## The chain from his left hand to what it met, there for as long as it pulls. args.slot and seconds: it binds this enemy
## to him for so long.
static func _chain(parent: Node3D, args: Dictionary) -> Node:
	var node := Chain.new()
	# The server names whose it is by his id.
	var world: Node = parent
	while world and not world is World:
		world = world.get_parent()
	if world:
		args = args.merged({"player": (world as World).players.get(int(args.get("peer", 0)))})
	node.setup(args)
	parent.add_child(node)
	if args.get("met", false) and not args.has("warmup"):
		var motes := FxMotes.of(parent)
		for i in FxMotes.some(8.0, node.to):
			motes.spark(node.to, Vector3(randf() - 0.5, randf(), randf() - 0.5) * 6.0, SOUL, randf_range(0.2, 0.4))
	return node


class Chain extends MeshInstance3D:
	const LINK := 0.22  # metres of one
	const WIDE := 0.15
	const TIME := 0.5
	const OUT := 0.08  # seconds until it is all the way out

	var to := Vector3.ZERO
	var _from := Vector3.ZERO
	var _hand: Node3D
	var _player: Player
	var _slot := -1
	var _holds := false
	var _seconds := TIME
	var _time := 0.0
	var _look: ShaderMaterial

	func setup(args: Dictionary) -> void:
		_from = args.position
		to = args.get("to", _from + Vector3.RIGHT)
		_look = Me._material(Me.CHAIN)
		_look.set_shader_parameter("iron", Me.IRON)
		_look.set_shader_parameter("soul", Me.SOUL)
		material_override = _look
		mesh = ImmediateMesh.new()
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		top_level = not args.has("warmup")  # drawn where the warm-up looks
		var p: Player = args.get("player")
		_player = p
		_slot = int(args.get("slot", -1)) if p else -1
		_holds = p != null and args.get("holds", false)
		_seconds = float(args.get("seconds", TIME)) + (TIME if _holds else 0.0) if p else TIME
		if p and p.visual:
			_hand = Me._held(p.visual, "hand.L", "TollHand")
		_draw()

	func _process(delta: float) -> void:
		_time += delta
		if _slot >= 0 and _time < _seconds - TIME:
			var bound: Dictionary = _player.world.drawn_enemy(_slot) if is_instance_valid(_player) and _player.alive else {}
			if bound.is_empty() or float(bound.health) <= 0.0 or _holds and _let_go():
				_seconds = _time + TIME * 0.5  # it is over: the chain falls apart
			else:
				to = bound.position + Vector3.UP * 0.7 * float(bound.size)
		if _time >= _seconds:
			queue_free()
			return
		_draw()

	## Whether he hangs on it no more: his own client knows, the others see how far he is.
	func _let_go() -> bool:
		if _time < 0.3:
			return false
		return float(_player.motor.get("toll_hold", 0.0)) <= 0.0 if _player.is_local else _time > 1.0 and _player.position.distance_to(to) > 8.0

	func _draw() -> void:
		var drawn := mesh as ImmediateMesh
		drawn.clear_surfaces()
		var from := _hand.global_position if is_instance_valid(_hand) else _from
		var end := from.lerp(to, clampf(_time / OUT, 0.15, 1.0))
		# What he pulled in, or where he was drawn to: the chain is never longer than the way that is left.
		var way := end - from
		if way.length() < 0.3:
			return
		_look.set_shader_parameter("age", clampf(1.0 - (_seconds - _time) / TIME, 0.0, 1.0))
		var side := way.normalized().cross(Vector3.UP)
		side = (side.normalized() if side.length() > 0.05 else Vector3.RIGHT) * WIDE * 0.5
		var up := side.cross(way.normalized())
		var links := way.length() / LINK
		for across: Vector3 in [side, up]:
			drawn.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for k in 2:
				for edge in 2:
					drawn.surface_set_uv(Vector2(links * k, edge))
					drawn.surface_add_vertex(from + way * k + across * (edge * 2.0 - 1.0))
			drawn.surface_end()


## Stays with his figure (CharacterDef.aura): it thins out over the last of the two seconds of running, and as a ghost he is
## a hollow of pale light that runs off below in shreds, inside the shell that says nothing can hurt him.
static func _shroud(parent: Node3D, args: Dictionary) -> Node:
	if args.has("warmup"):
		var shown := _sheet(SphereMesh.new(), Shroud.ghost_of(null))
		parent.add_child(shown)
		return shown
	var node := Shroud.new()
	node.player = args.get("player")
	parent.add_child(node)
	var drag := Drag.new()
	drag.name = "TollDrag"
	drag.player = node.player
	node.add_child(drag)
	var bloom: Node3D = TollBloom.new()
	bloom.name = "TollBloom"
	bloom.player = node.player
	parent.add_child(bloom)
	return node


## Only for the warm-up: his death is drawn by the node above.
static func _bloom(parent: Node3D, _args: Dictionary) -> Node:
	var shown := TollBloom.shown()
	parent.add_child(shown)
	return shown


class Shroud extends Node3D:
	const PACE := 7.0
	const NEARLY := 0.3  # how thin he is just before
	const WORN := 0.8  # how thin what he wears gets, which has no ghostly look of its own
	const SHREDS := 22.0  # a second, at a run

	var player: Player
	var _thin := 0.0
	var _ghosts: Array[ShaderMaterial] = []
	var _own: Array = []  # [mesh, surface, the material it had put on]
	var _worn: Array[GeometryInstance3D] = []
	var _cast: Array[GeometryInstance3D] = []
	var _owed := 0.0
	var _tinted := false

	## The ghostly look of a painted surface: the first pass only says how near the figure is, so that the second shows its
	## outside and not the folds and bones behind it.
	static func ghost_of(from: ShaderMaterial) -> ShaderMaterial:
		var outside := Me._material(Me.OUTSIDE)
		outside.render_priority = -1
		var ghost := Me._material(Me.GHOST)
		ghost.set_shader_parameter("soul", Me.SOUL)
		if from:
			for what: String in ["albedo", "albedo_texture", "brightness"]:
				var value: Variant = from.get_shader_parameter(what)
				if value != null:
					ghost.set_shader_parameter(what, value)
		outside.next_pass = ghost
		return outside

	func _process(delta: float) -> void:
		if not is_instance_valid(player):
			return
		if not _tinted:
			_tinted = true
			player.tint_ward(Me.SOUL.lerp(Me.WARD, 0.6))
		if not player.alive:  # the body itself falls to dust now (toll_bloom.gd)
			if _thin > 0.0:
				_thin = 0.0
				_take_off()
			player.warded = false
			return
		var ghost: bool = player.alive and player.effects.has(Effects.index_of("toll_ghost"))
		if ghost and player.is_local:  # the server's word on a jump comes a moment later
			ghost = float(player.motor.get("toll_air", 0.0)) <= Me.AIR_GRACE
		var goal := 1.0 if ghost else 0.0
		if not ghost and player.alive and float(player.motor.get("toll_rest", 0.0)) <= 0.0 and bool(player.motor["grounded"]):
			goal = NEARLY * clampf(float(player.motor.get("toll_run", 0.0)) - 1.0, 0.0, 1.0)
		player.warded = ghost
		var was := _thin
		_thin = move_toward(_thin, goal, delta * PACE * maxf(absf(goal - _thin), 0.1))
		if was != _thin:
			_show(was)
		if not ghost or player.world == null or player.world.fx_root() == null:
			return
		_owed += delta * SHREDS * clampf(player.velocity.length() / 6.0, 0.2, 1.0)
		var motes := FxMotes.of(player.world.fx_root())
		while _owed >= 1.0:
			_owed -= 1.0
			var at := player.position + Vector3(randf_range(-0.28, 0.28), randf_range(0.05, 1.1), randf_range(-0.28, 0.28))
			motes.puff(at, -player.velocity * 0.10 + Vector3.UP * 0.35, Color(Me.SOUL, 0.13), 0.8, 0.10, 0.42, 2.0, 0.2)

	func _show(was: float) -> void:
		if was <= 0.0:
			_put_on()
		for ghost in _ghosts:
			ghost.set_shader_parameter("thin", _thin)
		for thing in _worn:
			if is_instance_valid(thing):
				thing.transparency = _thin * WORN
		for mi in _cast:
			if is_instance_valid(mi):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _thin > 0.5 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if _thin <= 0.0:
			_take_off()

	func _put_on() -> void:
		for mi: MeshInstance3D in get_parent().find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null:
				continue
			if mi.has_meta("painted"):
				for i in mi.mesh.get_surface_count():
					var had := mi.get_active_material(i) as ShaderMaterial
					if had == null:
						continue
					var outside := ghost_of(had)
					_own.append([mi, i, mi.get_surface_override_material(i)])
					_ghosts.append(outside.next_pass as ShaderMaterial)
					mi.set_surface_override_material(i, outside)
			elif mi.get_parent() is BoneAttachment3D or mi.has_meta("worn"):
				_worn.append(mi)
			else:
				continue
			if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				_cast.append(mi)

	func _take_off() -> void:
		for had: Array in _own:
			if is_instance_valid(had[0]):
				(had[0] as MeshInstance3D).set_surface_override_material(had[1], had[2])
		_own.clear()
		_ghosts.clear()
		_worn.clear()
		_cast.clear()
