extends RefCounted
## Client: what the revenant's abilities look like (revenant.gd). Grey steel and a pale grave light, no neon: the arc of his
## sword, the chain, and the figure that thins out as he runs. Looks only.

const Me := preload("revenant_fx.gd")

const STEEL := Color(0.80, 0.84, 0.80)
const SOUL := Color(0.72, 0.86, 0.80)
const IRON := Color(0.34, 0.35, 0.33)

## The part of the blade that leaves the light, metres from the right fist to the point (tools/blender/revenant_clips.py).
const BLADE := Vector2(0.62, 1.33)
## Seconds the blade draws its trail before and after it lands: [cut, wide].
const TRAIL := [Vector2(0.09, 0.10), Vector2(0.13, 0.14)]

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
	api.vfx({"id": "revenant_slash", "play": _slash})
	api.vfx({"id": "revenant_arc", "play": _arc})
	api.vfx({"id": "revenant_chain", "play": _chain})
	api.vfx({"id": "revenant_shroud", "play": _shroud})
	api.vfx({"id": "revenant_won", "play": _won, "warmup": false})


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
	Fx.show("revenant_slash", parent, {"position": p.position, "player": p, "starts": lands - trail.x, "ends": lands + trail.y})
	if wide:
		Fx.show("revenant_arc", parent, {"position": p.position, "player": p, "radius": reach, "wait": maxf(lands - 0.10 / pace, 0.0)})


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

	func setup(args: Dictionary) -> void:
		_from = float(args.get("starts", 0.0))
		_until = float(args.get("ends", 0.1))
		(_trail.material_override as ShaderMaterial).set_shader_parameter("color", Me.STEEL)
		add_child(_trail)
		var player: Player = args.get("player")
		if player and player.visual:
			_blade = Me.blade_of(player.visual)

	func _process(delta: float) -> void:
		_time += delta
		_trail.fade(delta)
		if _time >= _from and _time <= _until and is_instance_valid(_blade):
			var at := _blade.global_transform
			var way := at.basis.y.normalized()
			_trail.push(at.origin + way * Me.BLADE.x, at.origin + way * Me.BLADE.y, _time)
		elif _time > _until + BladeTrail.LIFE:
			queue_free()


## The bone of the blade as a node, one for every figure.
static func blade_of(figure: Node) -> BoneAttachment3D:
	return _held(figure, "sword", "RevenantBlade")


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


## A duel is won: how much stronger his blows are now, for him alone.
static func _won(parent: Node3D, args: Dictionary) -> Node:
	var world := parent.get_parent() as World
	var p: Player = world.players.get(int(args.get("peer", 0))) if world else null
	if p == null or not p.is_local:
		return null
	return Fx.show("damage_number", parent, {"position": p.middle() + Vector3.UP * 0.8, "color": STEEL, "duration": 1.9, "size": 1.2,
		"text": p.tr("REVENANT_WON")})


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
		_seconds = float(args.get("seconds", TIME)) if p else TIME
		if p and p.visual:
			_hand = Me._held(p.visual, "hand.L", "RevenantHand")
		_draw()

	func _process(delta: float) -> void:
		_time += delta
		if _slot >= 0 and _time < _seconds - TIME:
			var bound: Dictionary = _player.world.drawn_enemy(_slot) if is_instance_valid(_player) and _player.alive else {}
			if bound.is_empty() or float(bound.health) <= 0.0:
				_seconds = _time + TIME * 0.5  # it is over: the chain falls apart
			else:
				to = bound.position + Vector3.UP * 0.7 * float(bound.size)
		if _time >= _seconds:
			queue_free()
			return
		_draw()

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
		var ghost: bool = player.alive and player.effects.has(Effects.index_of("revenant_ghost"))
		var goal := Shroud.GONE if ghost else 0.0
		if not ghost and player.alive and float(player.motor.get("revenant_rest", 0.0)) <= 0.0:
			goal = 0.3 * clampf(float(player.motor.get("revenant_run", 0.0)) - 1.0, 0.0, 1.0)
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
