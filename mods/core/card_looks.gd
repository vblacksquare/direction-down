extends RefCounted
## Client: what the cards put into the world and what stands there for a while: a banner, a flower on a grave, a sentry, a
## ring of frost about its owner, a sickle on its way out and back, a drone at the shoulder. The server tells of each
## once ("vfx" events); the rest these nodes know by themselves. What flies after a body is in seekers.gd.

const Seekers := preload("seekers.gd")
const Things := preload("things.gd")

const DARK := Color(0.09, 0.1, 0.12)
const STEEL := Color(0.3, 0.32, 0.36)
const WOOD := Color(0.23, 0.19, 0.17)
const SMOKE := Color(0.1, 0.11, 0.15, 0.55)


static func register(api: ModApi) -> void:
	for kind: String in LOOKS:
		api.vfx({"id": kind, "play": _stand.bind(kind)})
	api.vfx({"id": "things_warm", "play": Things.warm})
	api.vfx({"id": "vine", "play": _vine})
	api.vfx({"id": "agony_chain", "play": _chains})
	api.vfx({"id": "sentry_shot", "play": _shot})
	api.vfx({"id": "star_fall", "play": _star_fall})


## Effect id -> the class that stands for it.
const LOOKS := {"banner": Banner, "arena": Arena, "corpse_flower": Flower, "sentry": Sentry, "frost_ring": Frost, "sickle": Sickle,
	"orbital": Orbital, "slow_star": SlowStar, "shroud": Shroud, "black_hole": Hole}


static func _stand(parent: Node3D, args: Dictionary, kind: String) -> Node:
	# One ring of frost for each who has it: told of anew, it goes on.
	if kind == "frost_ring":
		var here := parent.get_node_or_null("Frost_%d" % int(args.get("peer", 0))) as Frost
		if here and not here.is_queued_for_deletion():
			here.go_on(args)
			return here
	var it: Standing = (LOOKS[kind] as GDScript).new()
	it.setup(parent, args)
	parent.add_child(it)
	return it


## A creeper from one body to another that sags under its own weight, and what it drinks running back along it.
static func _vine(parent: Node3D, args: Dictionary) -> Node:
	var from: Vector3 = args.position
	var to: Vector3 = args.get("to", from)
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(5.0, to):
		motes.spark(to.lerp(from, randf() * 0.4), (from - to) * 1.8, args.color, 0.4, 0.03, 0.04, 0.0, 0.5)
	return _tie(parent, args, [to], true, 0.45)


## Chains from one body to each of the others: there at once, drawn tight, then gone.
static func _chains(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	motes.star(args.position, args.color, 0.8, 0.16)
	for to: Vector3 in args.get("targets", []):
		for i in FxMotes.some(4.0, to):
			motes.spark(to, Seekers.Tools.any_way() * randf_range(2.0, 5.0), args.color, 0.35)
	return _tie(parent, args, args.get("targets", []), false, 0.8)


static func _tie(parent: Node3D, args: Dictionary, ends: Array, vine: bool, seconds: float) -> Node:
	var it := Links.new()
	it.ends = ends
	it.vine = vine
	it.setup(parent, args.merged({"seconds": seconds}, true))
	parent.add_child(it)
	return it


## A shot of a sentry or a drone, or of what guards by itself: the line, the flash, and the gun turned that way.
static func _shot(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var from: Vector3 = args.position
	var to: Vector3 = args.get("to", from)
	var color: Color = args.color
	if args.get("drone", false):
		var peer := int(args.get("peer", 0))
		var drone := parent.get_node_or_null("Drone_%d" % peer) as Drone
		if drone == null or drone.is_queued_for_deletion():
			drone = Drone.new()
			drone.setup(parent, args)
			parent.add_child(drone)
		from = drone.fire(to)
	else:
		for sentry: Node in parent.get_tree().get_nodes_in_group(Sentry.GROUP) if parent.is_inside_tree() else []:
			if (sentry as Node3D).position.distance_to(from) < 1.6:
				from = (sentry as Sentry).fire(to)
	motes.tracer(from, to, color, 0.03, 90.0, 1.6)
	motes.star(from, color, 0.28, 0.06)
	motes.star(to, color, 0.35, 0.08)
	for i in FxMotes.some(3.0, to):
		motes.spark(to, Seekers.Tools.any_way() * randf_range(2.0, 5.0), color, 0.25)
	if not args.get("warmup", false):
		var voice := Sfx.play_at("pistol_shot", from)
		if voice:
			voice.pitch_scale = randf_range(1.35, 1.5)
			voice.volume_db -= 9.0
	return motes


## Somebody has come down from high up. power: 0 to 1.
static func _star_fall(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var at: Vector3 = args.position
	var radius := float(args.get("radius", 4.0))
	var power := float(args.get("power", 1.0))
	var color: Color = args.color
	for i in FxMotes.some(10.0 + 14.0 * power, at):
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		motes.bit(at + out * 0.5, out * randf_range(2.0, 5.0) + Vector3.UP * randf_range(3.0, 7.0) * (0.5 + power),
			Color(0.24, 0.23, 0.25), Vector3.ONE * randf_range(0.05, 0.16), 1.2, at.y)
		motes.puff(at + out * radius * 0.3, out * radius * 1.8, SMOKE, randf_range(0.6, 1.1), 0.3, 1.3, 3.0, 0.5)
	motes.tracer(at + Vector3.UP * (4.0 + 10.0 * power), at, color, 0.22, 160.0, 6.0, 0.22)
	Fx.show("shockwave", parent, {"position": at, "radius": radius, "color": color, "shine": args.shine})
	Fx.show("blast", parent, {"position": at + Vector3.UP * 0.3, "radius": radius * 0.45, "color": color, "shine": args.shine})
	if not args.get("warmup", false):
		Sfx.play_at("boulder_impact", at)
	return motes


# --- What the classes below are made of --------------------------------------

class Parts:
	static var _looks: Dictionary = {}
	static var _meshes: Dictionary = {}

	static func matte(color: Color) -> StandardMaterial3D:
		if not _looks.has(color):
			var look := StandardMaterial3D.new()
			look.albedo_color = color
			look.roughness = 0.85
			_looks[color] = look
		return _looks[color]

	static func glowing(color: Color, energy := 1.6) -> StandardMaterial3D:
		var key := [color, energy]
		if not _looks.has(key):
			var look := StandardMaterial3D.new()
			look.albedo_color = color.darkened(0.3)
			look.emission_enabled = true
			look.emission = color
			look.emission_energy_multiplier = energy
			_looks[key] = look
		return _looks[key]

	static func add(parent: Node3D, mesh: Mesh, look: Material, at := Vector3.ZERO, turn := Vector3.ZERO, size := Vector3.ONE) -> MeshInstance3D:
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.material_override = look
		part.position = at
		part.rotation = turn
		part.scale = size
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(part)
		return part

	## Meshes are kept, too: things of a fight that come and go all the time make nothing anew.
	static func box(size: Vector3) -> BoxMesh:
		var key := ["box", size]
		if not _meshes.has(key):
			var mesh := BoxMesh.new()
			mesh.size = size
			_meshes[key] = mesh
		return _meshes[key]

	static func rod(radius: float, height: float, top := -1.0) -> CylinderMesh:
		var key := ["rod", radius, height, top]
		if not _meshes.has(key):
			var mesh := CylinderMesh.new()
			mesh.bottom_radius = radius
			mesh.top_radius = radius if top < 0.0 else top
			mesh.height = height
			mesh.radial_segments = 6
			mesh.rings = 1
			_meshes[key] = mesh
		return _meshes[key]

	static func ball(radius: float, segments := 10) -> SphereMesh:
		var key := ["ball", radius, segments]
		if not _meshes.has(key):
			var mesh := SphereMesh.new()
			mesh.radius = radius
			mesh.height = radius * 2.0
			mesh.radial_segments = segments
			mesh.rings = segments / 2
			_meshes[key] = mesh
		return _meshes[key]

	static func splinter() -> PrismMesh:
		if not _meshes.has("splinter"):
			var mesh := PrismMesh.new()
			mesh.size = Vector3(0.14, 0.75, 0.1)
			_meshes["splinter"] = mesh
		return _meshes["splinter"]

	static func ring() -> TorusMesh:
		if not _meshes.has("ring"):
			var mesh := TorusMesh.new()
			mesh.inner_radius = 0.95
			mesh.outer_radius = 1.12
			mesh.rings = 32
			mesh.ring_segments = 6
			_meshes["ring"] = mesh
		return _meshes["ring"]

	## What gives no light back.
	static func black() -> StandardMaterial3D:
		if not _looks.has("black"):
			var look := StandardMaterial3D.new()
			look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			look.albedo_color = Color.BLACK
			_looks["black"] = look
		return _looks["black"]

	## The moon as a blade: flat, its edge outwards.
	static func crescent() -> ArrayMesh:
		if _meshes.has("crescent"):
			return _meshes["crescent"]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 14:
			for face: float in [1.0, -1.0]:
				var a := _horn(k / 14.0)
				var b := _horn((k + 1) / 14.0)
				var corners := [a[0], a[1], b[1], a[0], b[1], b[0]]
				if face < 0.0:
					corners.reverse()
				for corner: Vector3 in corners:
					st.set_normal(Vector3.UP * face)
					st.add_vertex(corner)
		_meshes["crescent"] = st.commit()
		return _meshes["crescent"]

	static func _horn(u: float) -> Array[Vector3]:
		var turn := lerpf(-2.2, 2.2, u)
		var out := Vector3(cos(turn), 0.0, sin(turn))
		return [out * 0.75, out * (0.75 - 0.32 * sin(u * PI)) + Vector3(0.0, 0.0, 0.0)]


## Something that stands where it was put for `seconds`, grows in as it comes and sinks as it goes.
class Standing:
	extends Node3D

	const GROW := 0.35
	const FADE := 0.4

	var color := Color.WHITE
	var radius := 4.0
	var seconds := 1.0
	var peer := 0
	var silent := false
	var age := 0.0
	var world: World
	var _circle: MeshInstance3D
	var _strength := 0.0
	var _motes := 0.0

	func setup(parent: Node3D, args: Dictionary) -> void:
		var above: Node = parent
		while above and not above is World:
			above = above.get_parent()
		world = above as World
		position = args.position
		color = args.color
		radius = float(args.get("radius", radius))
		seconds = maxf(float(args.get("seconds", seconds)), 0.1)
		peer = int(args.get("peer", 0))
		silent = args.get("warmup", false)
		made(args)

	## For what a class adds of its own.
	func made(_args: Dictionary) -> void:
		pass

	func moved(_delta: float) -> void:
		pass

	func ended() -> void:
		pass

	func lay_circle(strength := 0.6, curtain := 0.5) -> void:
		_strength = strength
		_circle = ZoneAim.circle(color, radius, 0.0, curtain)
		add_child(_circle)

	## How much of it there is: 0 at both ends of its time.
	func share() -> float:
		return clampf(minf(age / GROW, (seconds - age) / FADE), 0.0, 1.0)

	## Whether it is time for the next of `rate` motes a second.
	func mote(delta: float, rate: float) -> bool:
		_motes += delta * rate
		if _motes < 1.0:
			return false
		_motes = fmod(_motes, 1.0)
		return true

	func motes() -> FxMotes:
		return FxMotes.of(get_parent() as Node3D)

	## Where the one it belongs to is drawn.
	func owner_at(otherwise: Vector3) -> Vector3:
		var p: Player = world.players.get(peer) if world else null
		return p.position if p else otherwise

	func say(sound: String, at: Vector3, pitch := 1.0) -> void:
		if not silent:
			var voice := Sfx.play_at(sound, at)
			if voice:
				voice.pitch_scale = pitch

	func _process(delta: float) -> void:
		age += delta
		if age >= seconds:
			ended()
			queue_free()
			return
		if _circle:
			ZoneAim.dress(_circle, color, radius, _strength * share())
		moved(delta)


## What ties one body to others: links of a chain, or the pieces of a creeper with thorns on it.
class Links:
	extends Standing

	const MOST := 160
	const PIECE := 0.34

	var ends: Array = []
	var vine := false
	var _pieces: MultiMeshInstance3D

	func made(_args: Dictionary) -> void:
		var mesh: Mesh = Parts.box(Vector3(0.13, 0.05, 1.0))
		if vine:
			mesh = Parts.rod(0.045, 1.0, 0.03)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		var places: Array[Transform3D] = []
		for to: Vector3 in ends:
			_lay(to - position, places)
		many.instance_count = places.size()
		for k in places.size():
			many.set_instance_transform(k, places[k])
		_pieces = MultiMeshInstance3D.new()
		_pieces.multimesh = many
		_pieces.material_override = Parts.glowing(color.darkened(0.35), 0.5) if vine else Parts.glowing(color, 0.8)
		_pieces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_pieces)

	func _lay(to: Vector3, places: Array[Transform3D]) -> void:
		var n := clampi(int(to.length() / PIECE), 1, 40)
		var last := Vector3.ZERO
		for k in n:
			var u := (k + 1.0) / n
			var at := to * u
			if vine:
				at += Vector3.DOWN * sin(u * PI) * 0.5 + Seekers.Tools.any_way() * 0.07
			var way := at - last
			if places.size() < MOST and way.length() > 0.01:
				var up := Vector3.UP if absf(way.normalized().y) < 0.95 else Vector3.RIGHT
				var turn := Basis.looking_at(way, up)
				if vine:
					turn = turn * Basis(Vector3.RIGHT, -PI / 2.0) * Basis.from_scale(Vector3(1.0, way.length() * 1.1, 1.0))
				else:
					turn = turn * Basis(Vector3.BACK, PI / 2.0 * (k % 2)) * Basis.from_scale(Vector3(1.0, 1.0, way.length() * 0.95))
				places.append(Transform3D(turn, (last + at) * 0.5))
			last = at

	func moved(_delta: float) -> void:
		# It is there at once, and thins away.
		_pieces.transparency = clampf(1.0 - (seconds - age) / (seconds * 0.6), 0.0, 1.0)


class Banner:
	extends Standing

	var _cloth: Node3D

	func made(_args: Dictionary) -> void:
		lay_circle()
		Parts.add(self, Parts.rod(0.045, 2.9), Parts.matte(WOOD), Vector3.UP * 1.45)
		Parts.add(self, Parts.rod(0.03, 1.0), Parts.matte(WOOD), Vector3(0.42, 2.65, 0.0), Vector3(0.0, 0.0, PI / 2.0))
		Parts.add(self, Parts.rod(0.09, 0.28, 0.0), Parts.glowing(color), Vector3.UP * 3.02)
		_cloth = Node3D.new()
		_cloth.position = Vector3(0.46, 2.62, 0.0)
		add_child(_cloth)
		Parts.add(_cloth, Parts.box(Vector3(0.8, 1.15, 0.03)), Parts.matte(color.darkened(0.55)), Vector3.DOWN * 0.6)
		Parts.add(_cloth, Parts.box(Vector3(0.3, 0.3, 0.05)), Parts.glowing(color), Vector3.DOWN * 0.55, Vector3(0.0, 0.0, PI / 4.0))
		say("boulder_impact", position, 1.3)

	func moved(delta: float) -> void:
		scale.y = maxf(share(), 0.01)
		_cloth.rotation = Vector3(sin(age * 2.1) * 0.16, 0.0, sin(age * 1.3) * 0.05)
		if mote(delta, 10.0):
			var a := randf() * TAU
			motes().puff(position + Vector3(cos(a), 0.05, sin(a)) * radius * sqrt(randf()), Vector3.UP * 0.5, Color(color, 0.22), 1.4, 0.05, 0.02, 0.5, 0.2, 1.0)


class Arena:
	extends Standing

	func made(_args: Dictionary) -> void:
		lay_circle(0.95, 1.5)
		for k in 8:
			var a := TAU * k / 8.0
			Parts.add(self, Parts.rod(0.12, 1.1, 0.03), Parts.matte(DARK), Vector3(cos(a) * radius, 0.45, sin(a) * radius),
				Vector3(sin(a) * 0.3, 0.0, -cos(a) * 0.3))
		say("boulder_impact", position, 0.8)

	func moved(delta: float) -> void:
		if mote(delta, 26.0):
			var a := randf() * TAU
			var out := Vector3(cos(a), 0.0, sin(a))
			motes().spark(position + out * radius + Vector3.UP * 0.1, Vector3(-out.z, 1.5, out.x) * 2.0, color, 0.8, 0.025, 0.05, -1.0)


class Flower:
	extends Standing

	var _petals: Array[Node3D] = []

	func made(_args: Dictionary) -> void:
		lay_circle(0.5, 0.35)
		Parts.add(self, Parts.rod(0.07, 0.9, 0.04), Parts.matte(Color(0.16, 0.26, 0.17)), Vector3.UP * 0.45, Vector3(0.1, 0.0, 0.05))
		for k in 7:
			var stem := Node3D.new()
			stem.position = Vector3(0.05, 0.9, -0.05)
			stem.rotation.y = TAU * k / 7.0
			add_child(stem)
			Parts.add(stem, Parts.ball(0.3, 8), Parts.matte(Color(0.62, 0.68, 0.72)), Vector3(0.0, 0.02, 0.32), Vector3.ZERO, Vector3(0.5, 0.12, 1.0))
			_petals.append(stem)
		Parts.add(self, Parts.ball(0.14, 8), Parts.glowing(color, 2.4), Vector3(0.05, 0.97, -0.05))

	func moved(delta: float) -> void:
		var open := smoothstep(0.0, 1.0, clampf(age / 0.9, 0.0, 1.0)) * share()
		scale = Vector3.ONE * maxf(share(), 0.01)
		for petal in _petals:
			petal.rotation.x = lerpf(-1.35, -0.15 + sin(age * 1.7 + petal.rotation.y) * 0.06, open)
		if mote(delta, 16.0):
			var a := randf() * TAU
			motes().puff(position + Vector3(cos(a), 0.0, sin(a)) * radius * sqrt(randf()) + Vector3.UP * 0.3, Vector3(randf() - 0.5, 0.5, randf() - 0.5) * 0.7,
				Color(color, 0.3), 1.8, 0.05, 0.03, 0.6, 0.15, 1.0)


class Sentry:
	extends Standing

	const GROUP := "card_sentries"
	## From the swivel to the mouth of the barrel, and how far a shot throws the gun back, metres.
	const MUZZLE := Vector3(0.0, 0.38, -0.94)
	const KICK := 0.09

	var _head: Node3D
	var _gun: Node3D
	var _aim := Vector3.FORWARD
	var _kick := 0.0

	func made(_args: Dictionary) -> void:
		add_to_group(GROUP)
		Things.node("field_sentry", self)
		_head = Node3D.new()
		add_child(_head)
		_gun = Node3D.new()
		_head.add_child(_gun)
		var gun := Things.node("field_sentry_head", _gun)
		if gun:
			_head.position = gun.position
			gun.position = Vector3.ZERO
			gun.rotation.y = PI  # it was made looking the other way
		say("mine_lay", position)

	## Turns the gun to where it shoots; from where the shot is seen to come.
	func fire(to: Vector3) -> Vector3:
		var way := to - position - _head.position
		if way.length() > 0.2 and absf(way.normalized().y) < 0.98:
			_aim = way.normalized()
		_kick = 1.0
		return position + _head.position + Basis.looking_at(_aim) * MUZZLE

	func moved(delta: float) -> void:
		scale = Vector3.ONE * maxf(share(), 0.01)
		_head.basis = _head.basis.orthonormalized().slerp(Basis.looking_at(_aim), minf(delta * 18.0, 1.0))
		_kick = move_toward(_kick, 0.0, delta * 7.0)
		_gun.position.z = _kick * _kick * KICK

	func ended() -> void:
		motes().puff(position + Vector3.UP * 0.6, Vector3.UP, SMOKE, 0.8, 0.2, 0.7)


## Splinters of ice that go round their owner at the distance the cold reaches.
class Frost:
	extends Standing

	const SPLINTERS := 14

	var _wheel: Node3D
	var _wanted := 1.0

	func made(args: Dictionary) -> void:
		name = "Frost_%d" % peer
		_wanted = radius
		radius = 1.0
		lay_circle(0.55, 0.25)
		_wheel = Node3D.new()
		add_child(_wheel)
		var mesh := Parts.splinter()
		for k in SPLINTERS:
			Parts.add(_wheel, mesh, Parts.glowing(color, 0.7), Vector3.ZERO, Vector3(randf_range(-0.5, 0.5), randf() * TAU, randf_range(-0.7, 0.7)),
				Vector3.ONE * randf_range(0.6, 1.2))
		go_on(args)

	func go_on(args: Dictionary) -> void:
		_wanted = float(args.get("radius", _wanted))
		seconds = age + float(args.get("seconds", 0.6)) + FADE

	func moved(delta: float) -> void:
		position = owner_at(position)
		radius = move_toward(radius, _wanted, delta * 6.0)
		_wheel.rotation.y += delta * 1.1
		for k in _wheel.get_child_count():
			var a := TAU * k / SPLINTERS
			var splinter := _wheel.get_child(k) as Node3D
			splinter.position = Vector3(cos(a) * radius, 0.8 + sin(age * 1.6 + k * 2.4) * 0.45, sin(a) * radius)
		_wheel.scale = Vector3.ONE * maxf(share(), 0.01)
		if mote(delta, 22.0):
			var a := randf() * TAU
			motes().puff(position + Vector3(cos(a), 0.05, sin(a)) * radius * randf_range(0.5, 1.0) + Vector3.UP * randf(), Vector3(-sin(a), 0.1, cos(a)) * 2.0,
				Color(color, 0.2), 0.9, 0.12, 0.5, 1.5, 0.1, 0.4)


## Out along the way it was thrown, back to the hand wherever that is by now: the same curve as the server's.
class Sickle:
	extends Standing

	var _from := Vector3.ZERO
	var _to := Vector3.ZERO
	var _blade: MeshInstance3D

	func made(args: Dictionary) -> void:
		_from = position
		_to = args.get("to", position + Vector3.FORWARD * 10.0)
		_blade = Parts.add(self, Parts.crescent(), Parts.glowing(color, 1.3), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.7)
		say("spear_throw", position, 0.8)

	func moved(delta: float) -> void:
		var u := age / seconds * 2.0
		var was := position
		position = _from.lerp(_to, sin(u * PI / 2.0)) if u <= 1.0 else (owner_at(_from) + Vector3.UP * 0.9).lerp(_to, sin((2.0 - u) * PI / 2.0))
		_blade.rotation.y -= delta * 26.0
		if mote(delta, 70.0):
			motes().tracer(was, position, Color(color, 0.5), 0.09, 400.0, 40.0, 0.3)
			motes().spark(position + Seekers.Tools.any_way() * 0.8, Seekers.Tools.any_way() * 2.0, color, 0.35)


## The sky takes aim, then strikes.
class Orbital:
	extends Standing

	func made(_args: Dictionary) -> void:
		lay_circle(0.9, 0.2)

	func moved(delta: float) -> void:
		if mote(delta, 60.0):
			var left := 1.0 - age / seconds
			var a := age * 9.0
			for turn: float in [0.0, TAU / 3.0, TAU / 1.5]:
				var at := position + Vector3(cos(a + turn), 0.0, sin(a + turn)) * radius * left
				motes().tracer(at + Vector3.UP * 30.0, at, Color(color, 0.35), 0.02, 900.0, 60.0, 0.1)

	func ended() -> void:
		motes().tracer(position + Vector3.UP * 60.0, position, color.lightened(0.5), 0.55, 900.0, 120.0, 0.28)
		motes().tracer(position + Vector3.UP * 60.0, position, Color(color, 0.5), 1.5, 900.0, 120.0, 0.4)
		Fx.show("blast", get_parent() as Node3D, {"position": position, "radius": radius, "color": color})
		Fx.show("shockwave", get_parent() as Node3D, {"position": position, "radius": radius, "color": color})
		say("orbital_strike", position)


## A ball of lightning that takes its time.
class SlowStar:
	extends Standing

	var _from := Vector3.ZERO
	var _to := Vector3.ZERO
	var _ball: MeshInstance3D

	func made(args: Dictionary) -> void:
		_from = position
		_to = args.get("to", position)
		_ball = Parts.add(self, Seekers.Tools.mesh_of("moon"), Seekers.Tools.look_of("moon", color), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 3.4)
		say("bolt_cast", position, 0.6)

	func moved(delta: float) -> void:
		position = _from.lerp(_to, age / seconds)
		_ball.scale = Vector3.ONE * 3.4 * share() * (1.0 + 0.12 * sin(age * 21.0))
		if mote(delta, 34.0):
			var way := Seekers.Tools.any_way()
			motes().tracer(position + way * 0.4, position + way * randf_range(1.0, 2.2), color, 0.03, 400.0, 40.0, 0.12)
			motes().puff(position, way * 0.6, Color(color, 0.25), 0.7, 0.3, 0.9, 2.0, 0.2, 0.8)

	func ended() -> void:
		Fx.show("blast", get_parent() as Node3D, {"position": position, "radius": radius, "color": color})
		Fx.show("shockwave", get_parent() as Node3D, {"position": position, "radius": radius, "color": color})
		say("rocket_blast", position, 0.6)


## Dusk about somebody nobody sees.
class Shroud:
	extends Standing

	func moved(delta: float) -> void:
		position = owner_at(position)
		if mote(delta, 30.0):
			var a := randf() * TAU
			motes().puff(position + Vector3(cos(a) * 0.5, randf_range(0.1, 1.6), sin(a) * 0.5), Vector3(-sin(a), 0.3, cos(a)), Color(color, 0.45), 0.9, 0.25, 0.8, 2.0, 0.3)


class Hole:
	extends Standing

	var _core: MeshInstance3D
	var _rim: MeshInstance3D

	func made(_args: Dictionary) -> void:
		_core = Parts.add(self, Parts.ball(0.8, 16), Parts.black())
		_rim = Parts.add(self, Parts.ring(), Parts.glowing(color, 3.0), Vector3.ZERO, Vector3(0.35, 0.0, 0.2))
		say("bolt_cast", position, 0.45)

	func moved(delta: float) -> void:
		var size := sin(clampf(age / seconds, 0.0, 1.0) * PI)
		_core.scale = Vector3.ONE * maxf(size, 0.01)
		_rim.scale = Vector3.ONE * maxf(size, 0.01)
		_rim.rotation.y += delta * 6.0
		if mote(delta, 90.0):
			var out := Seekers.Tools.any_way()
			out.y *= 0.4
			var from := position + out * radius * randf_range(0.4, 1.0)
			motes().tracer(from, position, color, 0.03, radius * 3.0, 1.2)


## It comes with the first shot, hangs at its owner's shoulder and is gone when there has been nothing to shoot at.
class Drone:
	extends Standing

	const STAY := 6.0

	var _body: Node3D
	var _blades: MeshInstance3D
	var _aim := Vector3.FORWARD

	func made(_args: Dictionary) -> void:
		name = "Drone_%d" % peer
		seconds = STAY
		_body = Node3D.new()
		add_child(_body)
		Parts.add(_body, Parts.ball(0.25, 8), Parts.matte(Color(0.45, 0.46, 0.48)), Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 0.75, 1.25))
		Parts.add(_body, Parts.ball(0.09, 6), Parts.glowing(color, 1.8), Vector3(0.0, 0.02, -0.28))
		Parts.add(_body, Parts.rod(0.045, 0.45), Parts.matte(DARK), Vector3(0.0, -0.16, -0.25), Vector3(PI / 2.0, 0.0, 0.0))
		_blades = Parts.add(_body, Parts.box(Vector3(1.0, 0.02, 0.09)), Parts.matte(DARK), Vector3.UP * 0.26)

	## Returns where the shot leaves it.
	func fire(at: Vector3) -> Vector3:
		position = _place()
		seconds = age + STAY
		var way := at - position
		if way.length() > 0.2 and absf(way.normalized().y) < 0.98:
			_aim = way.normalized()
		return position + _aim * 0.35

	func _place() -> Vector3:
		var p: Player = world.players.get(peer) if world else null
		if p == null:
			return position
		var right := Vector3.RIGHT.rotated(Vector3.UP, p.yaw)
		return p.position + right * 0.75 + Vector3.UP * (2.0 * p.size_scale() + sin(age * 2.3) * 0.08)

	func moved(delta: float) -> void:
		position = position.lerp(_place(), minf(delta * 12.0, 1.0))
		_body.scale = Vector3.ONE * maxf(share(), 0.01)
		_body.basis = Basis(_body.basis.get_rotation_quaternion().slerp(Basis.looking_at(_aim).get_rotation_quaternion(), minf(delta * 14.0, 1.0))).scaled(Vector3.ONE * maxf(share(), 0.01))
		_blades.rotation.y += delta * 40.0
