extends RefCounted
## Client: how what the cards send looks: rockets, souls, knives and moons that fly after a body by themselves
## (ItemTriggers.Trigger.seek tells only of the launch), and what goes off where they land. Small things are written into
## FxMotes, so a sky full of rockets costs a node and a few motes each.

const Things := preload("things.gd")

const EMBER := Color(1.0, 0.62, 0.25)
## Souls are drawn as the glowing shots are (shot_glow.gdshader), and the moon as a slow star has it.
const GLOW: Shader = preload("res://src/client/shot_glow.gdshader")
const SMOKE := Color(0.16, 0.15, 0.15, 0.5)
## Semitones of the lyre's notes over its first, a slow minor arpeggio.
const NOTES := [0, 3, 7, 10, 12, 15]
## A body that jumps this far between two frames is another one in the same slot.
const LOST := 6.0


static func register(api: ModApi) -> void:
	for kind: String in ["rocket", "charge", "soul", "knife", "moon", "star", "magma", "skull"]:
		api.vfx({"id": "seeker_" + kind, "play": _launch.bind(kind)})
	api.vfx({"id": "blast", "play": _blast})
	api.vfx({"id": "shards", "play": _shards})
	api.vfx({"id": "lyre_note", "play": _note})
	api.vfx({"id": "fire_whirl", "play": _whirl})


static func _launch(parent: Node3D, args: Dictionary, kind: String) -> Node:
	var it := Seeker.new()
	it.setup(parent, args, kind)
	parent.add_child(it)
	return it


static func _blast(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var at: Vector3 = args.position
	var radius := float(args.get("radius", 2.0))
	var color: Color = args.color
	var shine := float(args.shine)
	motes.star(at, Color(color.lightened(0.35), shine), radius * 0.9, 0.12)
	motes.lamp(at, color, 3.0 * shine, radius * 2.5, 0.16)
	for i in FxMotes.some(radius * 3.0, at):
		var way := Tools.any_way()
		motes.puff(at + way * radius * 0.2, way * radius * 1.6, SMOKE, randf_range(0.5, 0.9), radius * 0.18, radius * 0.5, 3.5, 0.8, 0.5)
	for i in FxMotes.some(radius * 5.0, at):
		motes.spark(at, Tools.any_way() * randf_range(4.0, 11.0), color, randf_range(0.2, 0.5))
	return motes


## Splinters that fly from a point to bodies, or all about.
static func _shards(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var at: Vector3 = args.position
	var color: Color = args.color
	motes.star(at, color, 0.7, 0.1)
	for to: Vector3 in args.get("targets", []):
		motes.tracer(at, to, color, 0.05, 45.0, 1.4)
	for i in FxMotes.some(10.0, at):
		motes.spark(at, Tools.any_way() * randf_range(3.0, 8.0), color, randf_range(0.2, 0.45), 0.025)
	return motes


## A plucked string between two bodies: it is there whole, trembles and thins out; its note is higher than the last.
static func _note(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var from: Vector3 = args.position
	var to: Vector3 = args.get("to", from)
	var color: Color = args.color
	var n := int(args.get("note", 0))
	var aside := (to - from).cross(Vector3.UP).normalized() * 0.09
	for k in 3:
		var bend := aside * (k - 1)
		motes.tracer(from + bend, to - bend, Color(color, 0.9 - 0.25 * absf(k - 1)), 0.022, 400.0, 40.0, 0.5 + 0.08 * n)
	motes.star(to, color, 0.5 + 0.12 * n, 0.18)
	for i in FxMotes.some(6.0, to):
		motes.puff(from.lerp(to, randf()), Vector3(0.0, 0.5, 0.0), Color(color, 0.16), 0.8, 0.08, 0.35, 2.0, 0.6, 0.6)
	if not args.get("warmup", false):
		var voice := Sfx.play_at("lyre", to)
		if voice:
			voice.pitch_scale = pow(2.0, NOTES[n % NOTES.size()] / 12.0)
	return motes


## A turning column of fire.
static func _whirl(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var at: Vector3 = args.position
	var radius := float(args.get("radius", 3.0))
	var color: Color = args.color
	motes.lamp(at + Vector3.UP, color, 2.5 * float(args.shine), radius * 2.0, 0.4)
	for i in FxMotes.some(26.0, at):
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var along := Vector3(-out.z, 0.0, out.x)
		motes.puff(at + out * radius * randf_range(0.3, 0.9), along * 6.0 - out * 2.0, Color(color, 0.4), randf_range(0.4, 0.8),
			0.25, 0.9, 1.5, 6.0, 1.0, randf() * 0.25)
	for i in FxMotes.some(18.0, at):
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		motes.spark(at + out * radius * 0.7, Vector3(-out.z, 0.0, out.x) * 7.0 + Vector3.UP * randf_range(3.0, 7.0), color,
			randf_range(0.4, 0.8), 0.025, 0.05, -3.0)
	Fx.show("shockwave", parent, {"position": at, "radius": radius, "color": color, "shine": args.shine})
	return motes


## What both the effects and the things in flight use (an inner class does not see the script's own functions).
class Tools:
	static var _meshes: Dictionary = {}
	static var _looks: Dictionary = {}

	## One material for each kind and colour, kept: a built-in material's shader is freed with the last material of its
	## settings, and building it anew for the next rocket costs milliseconds of the frame.
	static func look_of(kind: String, color: Color) -> Material:
		var key := [kind, color]
		if not _looks.has(key) and kind in ["soul", "moon", "magma"]:
			var glow := ShaderMaterial.new()
			glow.shader = GLOW
			glow.set_shader_parameter("color", color)
			glow.set_shader_parameter("bright", 0.85)
			glow.set_shader_parameter("torn", 0.45)
			glow.set_shader_parameter("core", 0.8)
			glow.set_shader_parameter("radius", (mesh_of(kind) as SphereMesh).radius)
			_looks[key] = glow
		if not _looks.has(key):
			var look := StandardMaterial3D.new()
			if kind in ["rocket", "charge", "star"]:
				look.albedo_color = Color(0.2, 0.2, 0.21) if kind != "star" else color.darkened(0.35)
				look.roughness = 0.7
				look.emission_enabled = kind == "charge"
				look.emission = color
			else:
				look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				look.albedo_color = color.lightened(0.25)
			_looks[key] = look
		return _looks[key]

	static func any_way() -> Vector3:
		return Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 1.0), randf_range(-1.0, 1.0)).normalized()

	static func mesh_of(kind: String) -> Mesh:
		if not _meshes.has(kind):
			var mesh: PrimitiveMesh
			match kind:
				"rocket":
					mesh = CapsuleMesh.new()
					mesh.radius = 0.07
					mesh.height = 0.42
					mesh.radial_segments = 6
					mesh.rings = 2
				"knife":
					mesh = PrismMesh.new()
					mesh.size = Vector3(0.12, 0.6, 0.04)
				"star", "skull":
					_meshes[kind] = star_mesh() if kind == "star" else skull_mesh()
					return _meshes[kind]
				_:
					mesh = SphereMesh.new()
					mesh.radius = {"charge": 0.13, "soul": 0.16, "moon": 0.2, "magma": 0.2}[kind]
					mesh.height = mesh.radius * 2.0
					# The glow tears its own edge: it needs points to move.
					mesh.radial_segments = 8 if kind == "charge" else 12
					mesh.rings = 5 if kind == "charge" else 8
			_meshes[kind] = mesh
		return _meshes[kind]

	## Four blades about a hub, lying flat.
	static func star_mesh() -> ArrayMesh:
		var st := SurfaceTool.new()
		for k in 4:
			var blade := PrismMesh.new()
			blade.size = Vector3(0.13, 0.3, 0.03)
			st.append_from(blade, 0, Transform3D(Basis(Vector3.UP, TAU * k / 4.0) * Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO)
				* Transform3D(Basis(), Vector3.UP * 0.13))
		return st.commit()

	## Seen from afar for a second: a round head, a jaw, two holes to look out of. Its face is +Y, the way it flies.
	static func skull_mesh() -> ArrayMesh:
		var st := SurfaceTool.new()
		var head := SphereMesh.new()
		head.radius = 0.2
		head.height = 0.4
		head.radial_segments = 10
		head.rings = 6
		st.append_from(head, 0, Transform3D())
		var jaw := BoxMesh.new()
		jaw.size = Vector3(0.2, 0.16, 0.16)
		st.append_from(jaw, 0, Transform3D(Basis(), Vector3(0.0, 0.1, -0.17)))
		return st.commit()


## One thing on its way. It is where the clock says between its start and its body, on a bent path, so it always lands
## when the server says so, however the body runs.
class Seeker:
	extends Node3D

	## How many times bigger the moon flies than it floats beside its owner.
	const MOON := 4.4
	## The same while it circles him, before the camera.
	const MOON_WAITS := 2.8

	var _kind := ""
	var _world: World
	var _from := Vector3.ZERO
	var _to := Vector3.ZERO
	var _enemy := -1
	var _bend := Vector3.ZERO
	var _seconds := 0.6
	## Seconds it circles its owner before it goes.
	var _hold := 0.0
	var _peer := 0
	var _turn := 0
	var _color := Color.WHITE
	var _radius := 0.0
	var _shine := 1.0
	var _silent := false
	var _age := 0.0
	var _smoke := 0.0
	var _body: MeshInstance3D

	func setup(parent: Node3D, args: Dictionary, kind: String) -> void:
		_kind = kind
		var above: Node = parent
		while above and not above is World:
			above = above.get_parent()
		_world = above as World
		_from = args.position
		_to = args.get("to", _from)
		_enemy = int(args.get("enemy", -1))
		_seconds = maxf(float(args.get("seconds", 0.3)), 0.05)
		_hold = minf(float(args.get("hold", 0.0)), _seconds * 0.9)
		_peer = int(args.get("peer", 0))
		_turn = int(args.get("turn", 0))
		_color = args.color
		_radius = float(args.get("radius", 0.0))
		_shine = float(args.shine)
		_silent = args.get("warmup", false)
		var side := (_to - _from).cross(Vector3.UP).normalized() * (randf_range(0.8, 2.2) * (1.0 if randf() < 0.5 else -1.0))
		match kind:
			"rocket":
				_bend = Vector3.UP * randf_range(2.5, 4.5) + side
			"soul", "knife":
				_bend = Vector3.UP * randf_range(1.8, 3.0) + side * 1.4
			"moon":
				_bend = side * 1.5 + Vector3.UP
			"skull":
				_bend = Vector3.UP * randf_range(1.2, 2.2) + side
			"star":
				_bend = Vector3.UP * 0.1
			"magma":
				_bend = Vector3.UP * randf_range(3.5, 5.0)
		position = _from

	func _ready() -> void:
		if _kind == "moon":
			_body = Things.node("hungry_moons_spin", self)
			if _body:
				_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				return
		_body = MeshInstance3D.new()
		_body.mesh = Tools.mesh_of(_kind)
		_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var look := Tools.look_of(_kind, _color)
		# A charge blinks by its own clock, so it has a material of its own over the same shader.
		_body.material_override = look.duplicate() if _kind == "charge" else look
		add_child(_body)
		if _kind == "rocket" and not _silent:
			Sfx.play_at("rocket_launch", _from)
		# Set on the ground rather than stuck to a body: a charge laid, a mine.
		elif _kind == "charge" and _enemy < 0 and not _silent:
			Sfx.play_at("mine_lay", _from)

	func _process(delta: float) -> void:
		_age += delta
		_follow()
		if _age >= _seconds:
			_land()
			queue_free()
			return
		if _kind == "charge":
			_tick_down()
			return
		if _age < _hold:
			_circle()
			return
		var u := (_age - _hold) / (_seconds - _hold)
		# Slow off the mark, fast at the end.
		u = u * u * (1.6 - 0.6 * u)
		var was := position
		var middle := _from.lerp(_to, 0.4) + _bend
		position = _from.lerp(middle, u).lerp(middle.lerp(_to, u), u)
		var way := position - was
		_face(way)
		_trail(delta, way / maxf(delta, 0.001))

	## A rocket and a knife lie along their way; a glow drags its tail behind it (the mesh's +z); a moon flies mouth first.
	func _face(way: Vector3) -> void:
		if way.length_squared() <= 0.00001:
			return
		var up := way.normalized()
		var right := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		if _kind == "star":
			_body.rotation.y = _age * 30.0
		elif _kind == "moon":
			var side := Vector3.UP.cross(up).normalized() if absf(up.y) < 0.98 else right
			var grown := lerpf(MOON_WAITS * smoothstep(0.0, 0.3, _age), MOON, smoothstep(_hold, _hold + 0.3, _age))
			_body.basis = Basis(side, up.cross(side), up) * Basis(Vector3.BACK, sin(_age * 9.0 + _turn) * 0.25) * Basis.from_scale(Vector3.ONE * grown)
		elif _kind in ["soul", "magma"]:
			_body.basis = Basis(right, right.cross(up), -up)
		else:
			_body.basis = Basis(right, up, right.cross(up))

	func _follow() -> void:
		if _enemy < 0 or _world == null:
			return
		var drawn := _world.drawn_enemy(_enemy)
		if drawn.is_empty():
			_enemy = -1
			return
		var at: Vector3 = drawn.position + Vector3.UP * 0.9 * float(drawn.get("size", 1.0))
		# The first look at the body may be far from where the server saw it.
		if at.distance_to(_to) > LOST and _age > 0.1:
			_enemy = -1
			return
		_to = at

	func _circle() -> void:
		var p: Player = _world.players.get(_peer) if _world else null
		if p:
			_from = p.position + Vector3.UP * 1.5
		var a := _age * 5.0 + _turn * TAU / 5.0
		_face(Vector3(-sin(a), 0.0, cos(a)))
		position = _from + Vector3(cos(a), sin(_age * 3.0) * 0.15, sin(a)) * 1.3
		if _age + 0.05 >= _hold:
			_from = position

	## A charge blinks faster and faster on what it stuck to.
	func _tick_down() -> void:
		position = _to if _enemy >= 0 else _from
		var u := _age / _seconds
		var look := _body.material_override as StandardMaterial3D
		look.emission_energy_multiplier = 5.0 if fmod(u * u * 9.0, 1.0) < 0.4 else 0.4

	func _trail(delta: float, velocity: Vector3) -> void:
		_smoke += delta * 40.0
		if _smoke < 1.0:
			return
		_smoke = fmod(_smoke, 1.0)
		var motes := FxMotes.of(get_parent())
		if _kind == "rocket":
			motes.puff(position, velocity * -0.08, SMOKE, 0.55, 0.07, 0.34, 3.0, 0.3, 0.8)
			motes.spark(position, velocity * -0.25, EMBER, 0.14, 0.03)
		elif _kind == "star":
			motes.tracer(position - velocity * 0.02, position, Color(_color, 0.6), 0.02, 400.0, 40.0, 0.12)
		elif _kind == "magma":
			motes.spark(position, velocity * 0.2, _color, 0.45, 0.04)
			motes.puff(position, velocity * 0.05, SMOKE, 0.6, 0.12, 0.4, 3.0, 0.4, 0.9)
		else:
			motes.puff(position, velocity * 0.05, Color(_color, 0.3), 0.45, 0.16, 0.05, 3.0, 0.2, 1.0)

	func _land() -> void:
		var parent := get_parent() as Node3D
		if _radius > 0.0:
			Fx.show("blast", parent, {"position": position, "radius": _radius, "color": _color, "shine": _shine})
			if not _silent and _kind != "moon":
				Sfx.play_at("rocket_blast", position)
		else:
			var motes := FxMotes.of(parent)
			motes.star(position, _color, 0.6, 0.14)
			for i in FxMotes.some(6.0, position):
				motes.spark(position, Tools.any_way() * randf_range(2.0, 6.0), _color, 0.3)
