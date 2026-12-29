extends RefCounted
## Client: what Toll's abilities look like (toll.gd). Grey steel and a pale grave light, no neon: the arc of his
## sword, the chain, and the figure that thins out as he runs. Looks only.

const Me := preload("toll_fx.gd")
const TollGrave := preload("toll_grave.gd")

const STEEL := Color(0.80, 0.84, 0.80)
const SOUL := Color(0.72, 0.86, 0.80)
const IRON := Color(0.34, 0.35, 0.33)

## The part of the blade that leaves the light, metres from the right fist to the point (tools/blender/toll_clips.py).
const BLADE := Vector2(0.62, 1.33)
## Seconds the blade draws its trail before and after it lands: [cut, wide].
const TRAIL := [Vector2(0.095, 0.11), Vector2(0.13, 0.16)]
const TRAIL_LIFE := [0.20, 0.30]

## The air the blade has torn: hard and pale along its point, a cold light within, streaks that run after it and the ribbon
## going to rags from its old end. UV.x: 1 where the blade is, 0 where it ends; UV.y: 0 at the hilt, 1 at the point.
const TORN := "shader_type spatial;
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
}"

## The wide blow: half a ring on the ground's plane that runs from one side to the other. UV.x along it, UV.y outward.
const ARC := "shader_type spatial;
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
}"
## Links seen from the side and from the edge in turn, drawn on a strip. UV.x counts them, UV.y goes across.
const CHAIN := "shader_type spatial;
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
}"

static var _shaders: Dictionary = {}


static func register(api: ModApi) -> void:
	api.vfx({"id": "toll_slash", "play": _slash})
	api.vfx({"id": "toll_arc", "play": _arc})
	api.vfx({"id": "toll_chain", "play": _chain})
	api.vfx({"id": "toll_shroud", "play": _shroud})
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
				+ Vector3.UP * randf_range(1.5, 4.0), Color(0.25, 0.22, 0.18), Vector3.ONE * randf_range(0.02, 0.06), 0.8, p.position.y + 0.02)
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


static func _arc(parent: Node3D, args: Dictionary) -> Node:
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
	var mat := _material(ARC)
	mat.set_shader_parameter("steel", STEEL)
	var sheet := _sheet(st.commit(), mat)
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


## A duel is won: the graveyard gives up its light, and he alone is told what it brought and what he has of all by now.
static func _won(parent: Node3D, args: Dictionary) -> Node:
	var grave := parent.get_node_or_null("TollGrave%d" % int(args.get("peer", 0)))
	if grave and not grave.is_queued_for_deletion():
		grave.win()
	var world := parent.get_parent() as World
	var p: Player = world.players.get(int(args.get("peer", 0))) if world else null
	if p == null or not p.is_local:
		return null
	var won := int(args.get("won", 1))
	var prize := float(args.get("prize", 0.0))
	var health := float(args.get("health", 0.0))
	if won > 1:
		Fx.show("damage_number", parent, {"position": p.middle() + Vector3.UP * 0.45, "color": SOUL, "duration": 2.6, "size": 0.85,
			"text": p.tr("TOLL_WON_ALL") % [Describe.number(prize * won), Describe.number(health * won)]})
	return Fx.show("damage_number", parent, {"position": p.middle() + Vector3.UP * 0.95, "color": STEEL, "duration": 2.4, "size": 1.25,
		"text": p.tr("TOLL_WON") % [Describe.number(prize), Describe.number(health)]})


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
## hardly there and leaves shreds of light behind.
static func _shroud(parent: Node3D, args: Dictionary) -> Node:
	var node := Shroud.new()
	node.player = args.get("player")
	parent.add_child(node)
	return node


class Shroud extends Node3D:
	const GONE := 0.68  # how thin a ghost is
	const PACE := 7.0

	var player: Player
	var _thin := 0.0
	var _meshes: Array[GeometryInstance3D] = []
	var _owed := 0.0

	func _ready() -> void:
		for mi: MeshInstance3D in get_parent().find_children("*", "MeshInstance3D", true, false):
			_meshes.append(mi)

	func _process(delta: float) -> void:
		if not is_instance_valid(player):
			return
		var ghost: bool = player.alive and player.effects.has(Effects.index_of("toll_ghost"))
		var goal := Shroud.GONE if ghost else 0.0
		if not ghost and player.alive and float(player.motor.get("toll_rest", 0.0)) <= 0.0:
			goal = 0.3 * clampf(float(player.motor.get("toll_run", 0.0)) - 1.0, 0.0, 1.0)
		player.ward_hidden = ghost or _thin > 0.35
		var was := _thin
		_thin = move_toward(_thin, goal, delta * Shroud.PACE * maxf(absf(goal - _thin), 0.1))
		if was != _thin:
			for mi in _meshes:
				if is_instance_valid(mi):
					mi.transparency = _thin
		if not ghost or player.world == null or player.world.fx_root() == null:
			return
		_owed += delta * 26.0
		var motes := FxMotes.of(player.world.fx_root())
		while _owed >= 1.0:
			_owed -= 1.0
			var at := player.position + Vector3(randf_range(-0.3, 0.3), randf_range(0.2, 1.7), randf_range(-0.3, 0.3))
			motes.puff(at, -player.velocity * 0.12 + Vector3.UP * 0.3, Color(Me.SOUL, 0.22), 0.7, 0.16, 0.5, 2.0, 0.2)
