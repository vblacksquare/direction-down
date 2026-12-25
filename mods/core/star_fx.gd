extends RefCounted
## Client: how the variations of the inborn abilities look (star_*.gd): a zone on the ground, a thing that lies or stands
## there, what circles round a hero, lines, cones and things that come down from above. The server tells of each once
## ("vfx" events). Everything is made of the parts of card_looks.gd and FxMotes, so that a fight full of it stays cheap.

const Looks := preload("card_looks.gd")
const Seekers := preload("seekers.gd")

const DARK := Color(0.09, 0.1, 0.12)
const SMOKE := Color(0.13, 0.12, 0.15, 0.4)

const STANDS := {"star_zone": Zone, "star_totem": Totem, "star_orbit": Orbit, "star_claw": Claw, "star_sweep": Sweep,
	"star_drift": Drift}


static func register(api: ModApi) -> void:
	for kind: String in STANDS:
		api.vfx({"id": kind, "play": _stand.bind(kind)})
	api.vfx({"id": "star_line", "play": _line})
	api.vfx({"id": "star_cone", "play": _cone})
	api.vfx({"id": "star_drop", "play": _drop})
	api.vfx({"id": "star_gone", "play": _gone, "warmup": false})
	api.vfx({"id": "dead_star", "play": _dead_star})


static func _stand(parent: Node3D, args: Dictionary, kind: String) -> Node:
	args.get_or_add("color", Color("#b7a4f5"))
	if kind == "star_orbit":
		# One ring for each who has it: told of anew, it goes on with as many as there are now.
		var name := "StarOrbit_%d" % int(args.get("peer", 0))
		var here := parent.get_node_or_null(name) as Orbit
		if here and not here.is_queued_for_deletion():
			here.go_on(args)
			return here
	var it: Node3D = (STANDS[kind] as GDScript).new()
	it.setup(parent, args)
	parent.add_child(it)
	return it


## A flash of light from a point to another, there whole and thinning away.
static func _line(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var from: Vector3 = args.position
	var to: Vector3 = args.get("to", from + Vector3.UP * 3.0)
	var color: Color = args.color
	var life := float(args.get("seconds", 0.25))
	var width := float(args.get("width", 0.06))
	motes.tracer(from, to, color, width, 900.0, 200.0, life)
	motes.tracer(from, to, Color(color.lightened(0.6), 0.9), width * 0.4, 900.0, 200.0, life * 0.6)
	motes.star(to, color, 0.35 + width * 3.0, 0.1)
	for i in FxMotes.some(3.0 + width * 40.0, to):
		motes.spark(to, Seekers.Tools.any_way() * randf_range(2.0, 6.0), color, randf_range(0.2, 0.4))
	return motes


## Something thrown out in front: fire, blood or frost. "dir", "radius" (how far), "angle" (half of it, degrees).
static func _cone(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var from: Vector3 = args.position
	var dir: Vector3 = (args.get("dir", Vector3.FORWARD) as Vector3).normalized()
	var far := float(args.get("radius", 10.0))
	var wide := tan(deg_to_rad(float(args.get("angle", 18.0))))
	var color: Color = args.color
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(dir)
	for i in FxMotes.some(7.0, from):
		var out := (dir + (side * randf_range(-1.0, 1.0) + up * randf_range(-0.5, 0.5)) * wide).normalized()
		motes.puff(from + out * randf_range(0.6, 1.4), out * far * randf_range(1.9, 2.7), Color(color, 0.42), randf_range(0.35, 0.6), 0.16,
			far * 0.12, 2.4, 0.8, 1.0)
	for i in FxMotes.some(5.0, from):
		var out := (dir + (side * randf_range(-1.0, 1.0) + up * randf_range(-0.6, 0.6)) * wide).normalized()
		motes.spark(from + out, out * far * randf_range(1.6, 2.6), color, randf_range(0.25, 0.5), 0.022)
	return motes


## Something comes down from above, after "wait" seconds. "power": how much of a blow it is.
static func _drop(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var at: Vector3 = args.position
	var wait := float(args.get("wait", 0.0))
	var radius := float(args.get("radius", 1.5))
	var color: Color = args.color
	var from := at + Vector3(randf_range(-2.0, 2.0), 16.0, randf_range(-2.0, 2.0))
	motes.tracer(from, at, color, 0.05 + 0.03 * radius, 90.0, 5.0, 0.0, wait)
	var lands := wait + from.distance_to(at) / 90.0
	motes.star(at + Vector3.UP * 0.2, color, radius * 0.8, 0.14, lands)
	for i in FxMotes.some(3.0 + radius * 2.0, at):
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		motes.puff(at + out * radius * 0.2, out * radius * 2.0 + Vector3.UP * 0.6, SMOKE, 0.7, 0.2, radius * 0.6, 3.0, 0.4, 0.3, lands)
		motes.spark(at, out * randf_range(2.0, 6.0) + Vector3.UP * randf_range(1.0, 5.0), color, randf_range(0.2, 0.45), 0.02, 0.03, 12.0, 2.0, lands)
	return motes


## What lay at a point has gone off, or its time is over.
static func _gone(parent: Node3D, args: Dictionary) -> Node:
	for it: Node in parent.get_tree().get_nodes_in_group(Totem.GROUP) if parent.is_inside_tree() else []:
		if (it as Totem).position.distance_to(args.position) < 0.6:
			(it as Totem).seconds = minf((it as Totem).seconds, (it as Totem).age + 0.12)
			break
	return null


## A dead star has gone over somebody: its last light falls into him, and what is left of it flies off in splinters.
static func _dead_star(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var at: Vector3 = args.position
	var color: Color = args.get("color", Color("#b7a4f5"))
	var shine := float(args.get("shine", 1.0))
	for i in FxMotes.some(26.0, at):
		var out := Seekers.Tools.any_way()
		motes.tracer(at + out * randf_range(3.0, 6.0), at, color, 0.03, 11.0, 0.9)
	motes.star(at, Color(color.lightened(0.5), shine), 2.6, 0.22, 0.4)
	motes.lamp(at, color, 3.0 * shine, 9.0, 0.7)
	for i in FxMotes.some(12.0, at):
		var out := Seekers.Tools.any_way()
		motes.bit(at, out * randf_range(3.0, 7.0) + Vector3.UP * 2.0, Color(0.13, 0.11, 0.18), Vector3.ONE * randf_range(0.04, 0.12), 1.4,
			at.y - 1.2, 16.0, 14.0, 0.4)
		motes.puff(at, out * 3.0, Color(0.1, 0.08, 0.16, 0.5), 1.1, 0.3, 1.2, 3.0, 0.4, 0.4, 0.4)
	Fx.show("shockwave", parent, {"position": at + Vector3.DOWN, "radius": 4.0, "color": color, "shine": shine})
	return motes


## The shard on the ground: a jagged black splinter that lets its light out through the cracks.
static func shard(_world: Object, _info: Dictionary) -> Node3D:
	var root := Node3D.new()
	var glow := Looks.Parts.glowing(Color("#b7a4f5"), 2.2)
	var dark := Looks.Parts.matte(Color(0.07, 0.06, 0.1))
	var tall := Looks.Parts.rod(0.13, 0.62, 0.0)
	for k in 5:
		var a := TAU * k / 5.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var size := 1.0 if k == 0 else 0.42 + 0.12 * (k % 3)
		var tilt := Vector3(sin(a), 0.0, -cos(a)) * (0.1 if k == 0 else 0.55)
		Looks.Parts.add(root, tall, dark, out * (0.0 if k == 0 else 0.13) + Vector3.UP * (0.12 * size), tilt, Vector3.ONE * size)
		Looks.Parts.add(root, tall, dark, out * (0.0 if k == 0 else 0.13) + Vector3.DOWN * (0.16 * size), tilt + Vector3(PI, 0.0, 0.0),
			Vector3.ONE * size * 0.7)
	Looks.Parts.add(root, Looks.Parts.ball(0.1, 6), glow)
	for k in 3:
		Looks.Parts.add(root, Looks.Parts.box(Vector3(0.018, 0.4, 0.018)), glow, Vector3(cos(k * 2.1), 0.1, sin(k * 2.1)) * 0.115,
			Vector3(0.15, 0.0, -0.2))
	return root


## A piece of ground that does something for a while. "kind": "zone", "fire", "frost", "blood" or "wave" (dust drawn to its
## middle); with "peer" it goes along under him.
class Zone:
	extends "card_looks.gd".Standing

	var _kind := "zone"
	var _follows := false
	var _cloud := false

	func made(args: Dictionary) -> void:
		_cloud = args.get("cloud", false)
		_kind = str(args.get("kind", "zone"))
		_follows = args.has("peer")
		lay_circle(0.34 if _kind != "zone" else 0.6, 0.12)

	func moved(delta: float) -> void:
		if _follows:
			var at := owner_at(position)
			position = Vector3(at.x, world.level.height_at(at.x, at.z), at.z) if world and world.level else at
		if not mote(delta, minf(5.0 + radius * radius * 0.7, 46.0)):
			return
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a)) * radius * sqrt(randf())
		var at := position + out
		if _cloud:
			motes().puff(at + Vector3.UP * randf_range(8.0, 9.5), out * 0.05, Color(0.1, 0.12, 0.17, 0.5), 1.6, radius * 0.3, radius * 0.5, 1.0, 0.0)
		match _kind:
			"fire":
				motes().puff(at, Vector3.UP * randf_range(0.8, 1.8), Color(color, 0.4), randf_range(0.4, 0.7), 0.2, 0.65, 1.0, 2.0, 1.0)
				motes().spark(at, Vector3(randf_range(-0.6, 0.6), randf_range(1.5, 3.5), randf_range(-0.6, 0.6)), color, 0.6, 0.02, 0.05, -1.0)
			"frost":
				motes().puff(at, Vector3.UP * 0.2, Color(color, 0.22), 1.1, 0.3, 1.1, 1.5, 0.1)
				motes().star(at + Vector3.UP * 0.1, color, 0.16, 0.25)
			"blood":
				motes().spark(at + Vector3.UP * 3.0, Vector3.DOWN * 9.0, color, 0.35, 0.022, 0.05, 6.0)
			"wave":
				motes().tracer(at + Vector3.UP * randf_range(0.2, 1.6), position + Vector3.UP * 0.6, color, 0.02, radius * 2.0, 0.8)
			_:
				motes().spark(at, Vector3.UP * randf_range(0.8, 2.0), color, 0.7, 0.016, 0.06, -0.5)


## A thing that lies or stands there: "mine", "claw" (a trap of ghostly hands), "heart", "star", "wound" (a cut left in
## the air), "echo" (what is left of one who has gone).
class Totem:
	extends "card_looks.gd".Standing

	const GROUP := "star_totems"

	var _kind := "mine"
	var _body: Node3D

	func made(args: Dictionary) -> void:
		add_to_group(GROUP)
		_kind = str(args.get("kind", "mine"))
		_body = Node3D.new()
		add_child(_body)
		var glow := Looks.Parts.glowing(color, 1.5)
		var dark := Looks.Parts.matte(DARK)
		match _kind:
			"mine":
				lay_circle(0.35, 0.05)
				Looks.Parts.add(_body, Looks.Parts.rod(0.3, 0.14, 0.22), dark, Vector3.UP * 0.08)
				Looks.Parts.add(_body, Looks.Parts.ball(0.13, 8), glow, Vector3.UP * 0.18)
			"claw":
				lay_circle(0.45, 0.1)
				for k in 5:
					var a := TAU * k / 5.0
					Looks.Parts.add(_body, Looks.Parts.rod(0.07, 0.7, 0.0), glow, Vector3(cos(a), 0.0, sin(a)) * 0.42 + Vector3.UP * 0.25,
						Vector3(-sin(a), 0.0, cos(a)) * 0.6)
			"heart":
				lay_circle(0.4, 0.1)
				_heart()
			"star":
				Looks.Parts.add(_body, Looks.Parts.ball(0.4, 8), Looks.Parts.black(), Vector3.UP * 1.2)
				Looks.Parts.add(_body, Looks.Parts.ring(), glow, Vector3.UP * 1.2, Vector3(0.4, 0.0, 0.2), Vector3.ONE * 0.55)
			"wound":
				# A slit with nothing in it, its edges still bleeding.
				Looks.Parts.add(_body, Looks.Parts.ball(0.5, 12), Looks.Parts.black(), Vector3.UP * 1.1, Vector3(0.0, 0.0, 0.18), Vector3(0.17, 1.0, 0.17))
				for k in 3:
					Looks.Parts.add(_body, Looks.Parts.ring(), Looks.Parts.glowing(color, 0.9), Vector3.UP * 1.1,
						Vector3(PI / 2.0, k * PI / 3.0, 0.18), Vector3(0.09, 0.12, 0.5))
			_:
				for k in 3:
					Looks.Parts.add(_body, Looks.Parts.splinter(), glow, Vector3.UP * (0.5 + 0.5 * k), Vector3(0.0, k * 1.1, 0.1), Vector3.ONE * (1.5 - 0.3 * k))

	func moved(delta: float) -> void:
		var size := maxf(share(), 0.01)
		if _kind == "heart":
			size *= 1.0 + 0.16 * pow(maxf(sin(age * TAU), 0.0), 6.0)
		_body.scale = Vector3.ONE * size
		if _kind == "wound" and mote(delta, 9.0):
			motes().spark(position + Vector3.UP * randf_range(0.5, 1.5), Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4)), color,
				0.7, 0.02, 0.05, 7.0)
			return
		if _kind in ["star", "echo"]:
			_body.rotation.y += delta * 2.0
		if mote(delta, 6.0):
			motes().puff(position + Vector3.UP * 0.4, Seekers.Tools.any_way() * 0.5, Color(color, 0.2), 0.9, 0.15, 0.6, 1.5, 0.4, 0.6)


	## Two lobes the size of a man's chest, held up by the vessels it has put down into the ground.
	func _heart() -> void:
		var flesh := Looks.Parts.matte(color.darkened(0.72))
		var vessel := Looks.Parts.matte(color.darkened(0.84))
		var at := Vector3.UP * 1.15
		Looks.Parts.add(_body, Looks.Parts.ball(0.32, 12), flesh, at + Vector3(-0.08, -0.04, 0.0), Vector3(0.0, 0.0, 0.35), Vector3(0.95, 1.35, 0.85))
		Looks.Parts.add(_body, Looks.Parts.ball(0.24, 12), flesh, at + Vector3(0.17, 0.16, 0.03), Vector3(0.0, 0.0, -0.25), Vector3(1.0, 1.1, 0.95))
		# The light inside shows where the lobes meet.
		for side: float in [-1.0, 1.0]:
			_limb([at + Vector3(0.12, 0.34, 0.2 * side), at + Vector3(0.06, 0.12, 0.29 * side), at + Vector3(-0.06, -0.2, 0.25 * side)], [0.02, 0.035, 0.008],
				Looks.Parts.glowing(color, 0.7))
		# The great vessel goes up, over and down behind; a lesser one beside it.
		_limb([at + Vector3(0.02, 0.25, 0.0), at + Vector3(0.02, 0.55, 0.0), at + Vector3(-0.16, 0.68, 0.0), at + Vector3(-0.33, 0.55, 0.0)], [0.1, 0.09, 0.08, 0.05], vessel)
		_limb([at + Vector3(0.18, 0.3, 0.0), at + Vector3(0.24, 0.58, 0.05)], [0.07, 0.045], vessel)
		for k in 6:
			var a := TAU * k / 6.0 + 0.4
			var out := Vector3(cos(a), 0.0, sin(a))
			_limb([at + out * 0.12 + Vector3.DOWN * 0.3, out * 0.36 + Vector3.UP * 0.45, out * 0.72 + Vector3.UP * 0.04, out * 1.35 + Vector3.DOWN * 0.06],
				[0.075, 0.06, 0.045, 0.012], vessel)

	## A vessel through these points, as thick at each as said.
	func _limb(through: Array[Vector3], thick: Array[float], look: Material) -> void:
		for i in through.size() - 1:
			var way := through[i + 1] - through[i]
			var part := Looks.Parts.add(_body, Looks.Parts.rod(thick[i], 1.0, thick[i + 1]), look)
			part.transform = Transform3D(ThrownView.facing(way).scaled_local(Vector3(1.0, way.length() + thick[i] * 0.5, 1.0)), (through[i] + through[i + 1]) * 0.5)


## Things that circle round a hero: "count" of them, "radius" metres off. "kind": "spear" (his own), "blade", "drone" or
## "shard".
class Orbit:
	extends "card_looks.gd".Standing

	var _wheel: Node3D
	var _count := 0
	var _kind := "spear"

	func made(args: Dictionary) -> void:
		name = "StarOrbit_%d" % peer
		_kind = str(args.get("kind", "spear"))
		_wheel = Node3D.new()
		add_child(_wheel)
		_fill(int(args.get("count", 1)))

	## As many as there are now, for so long; none: they are gone.
	func go_on(args: Dictionary) -> void:
		seconds = age + maxf(float(args.get("seconds", 1.0)), 0.05)
		_kind = str(args.get("kind", _kind))
		color = args.color
		_fill(int(args.get("count", 1)))

	func _fill(count: int) -> void:
		if count == _count:
			return
		_count = count
		for old in _wheel.get_children():
			old.queue_free()
		for k in count:
			var a := TAU * k / count
			var out := Vector3(cos(a), 0.0, sin(a)) * radius
			match _kind:
				"spear":
					# Point first, the way the wheel turns.
					var spear := _spear()
					spear.transform = Transform3D(ThrownView.facing(Vector3(sin(a), 0.0, -cos(a))).scaled(Vector3.ONE * 0.8), out)
					_wheel.add_child(spear)
				"blade":
					Looks.Parts.add(_wheel, Looks.Parts.crescent(), Looks.Parts.glowing(color, 1.2), out, Vector3(0.0, -a, 0.0), Vector3.ONE * 0.9)
				"drone":
					var drone := Node3D.new()
					# Over his head, where they hide nothing.
					drone.transform = Transform3D(Basis(Vector3.UP, -a - PI / 2.0).scaled(Vector3.ONE * 0.7), out + Vector3.UP * 1.1)
					_wheel.add_child(drone)
					Looks.Parts.add(drone, Looks.Parts.ball(0.17, 8), Looks.Parts.matte(Color(0.36, 0.42, 0.5)), Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 0.62, 1.3))
					Looks.Parts.add(drone, Looks.Parts.rod(0.028, 0.3), Looks.Parts.matte(DARK), Vector3(0.0, -0.09, -0.2), Vector3(PI / 2.0, 0.0, 0.0))
					Looks.Parts.add(drone, Looks.Parts.ball(0.045, 6), Looks.Parts.glowing(color, 1.2), Vector3(0.0, 0.03, -0.2))
					for side: float in [-1.0, 1.0]:
						Looks.Parts.add(drone, Looks.Parts.box(Vector3(0.24, 0.02, 0.11)), Looks.Parts.matte(DARK), Vector3(0.24 * side, 0.05, 0.05), Vector3(0.0, 0.0, 0.3 * side))
				_:
					Looks.Parts.add(_wheel, Looks.Parts.splinter(), Looks.Parts.matte(color.darkened(0.7)), out, Vector3(0.25, -a, 0.3), Vector3.ONE * 0.62)
					Looks.Parts.add(_wheel, Looks.Parts.splinter(), Looks.Parts.glowing(color, 0.8), out * 1.03, Vector3(0.25, -a, 0.3), Vector3(0.22, 0.5, 0.5))

	## The spear he carries, drawn by itself; a plain one for whoever has none.
	func _spear() -> Node3D:
		var p: Player = world.players.get(peer) if world else null
		var own := Models.polearm(p.visual) if p and p.visual else null
		if own == null:
			own = Node3D.new()
			Looks.Parts.add(own, Looks.Parts.rod(0.03, 1.7), Looks.Parts.matte(Color(0.2, 0.17, 0.15)))
			Looks.Parts.add(own, Looks.Parts.rod(0.06, 0.45, 0.0), Looks.Parts.matte(Color(0.5, 0.55, 0.6)), Vector3.UP * 1.05)
		return own

	func moved(delta: float) -> void:
		var p: Player = world.players.get(peer) if world else null
		position = p.middle() if p else position
		_wheel.rotation.y += delta * 4.2
		_wheel.scale = Vector3.ONE * maxf(share(), 0.01)
		if _count > 0 and mote(delta, 8.0):
			var a := _wheel.rotation.y + randf() * TAU
			motes().spark(position + Vector3(cos(a), 0.0, sin(a)) * radius, Vector3(sin(a), 0.4, -cos(a)) * 2.0, color, 0.3)


## A ball of light on its way from where it was let go "to" a point, "size" metres thick, as long as it takes.
class Drift:
	extends "card_looks.gd".Standing

	var _from := Vector3.ZERO
	var _to := Vector3.ZERO
	var _ball: Node3D

	func made(args: Dictionary) -> void:
		_from = position
		_to = args.get("to", position + Vector3.UP)
		_ball = Node3D.new()
		add_child(_ball)
		var size := float(args.get("size", 0.4))
		Looks.Parts.add(_ball, Looks.Parts.ball(0.5, 10), Looks.Parts.glowing(color, 1.8), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * size)
		for k in 3:
			Looks.Parts.add(_ball, Looks.Parts.ring(), Looks.Parts.glowing(color, 0.9), Vector3.ZERO, Vector3(k * 1.1, k * 0.7, 0.0), Vector3.ONE * size * (0.75 + 0.2 * k))

	func moved(delta: float) -> void:
		position = _from.lerp(_to, clampf(age / seconds, 0.0, 1.0))
		_ball.rotation += Vector3(1.3, 2.1, 0.7) * delta
		_ball.scale = Vector3.ONE * maxf(share(), 0.01)
		if mote(delta, 22.0):
			motes().spark(position, Seekers.Tools.any_way() * randf_range(1.5, 4.0), color, 0.35)


## Ghostly fingers that close over a place out of the ground.
class Claw:
	extends "card_looks.gd".Standing

	var _fingers: Array[Node3D] = []

	func made(_args: Dictionary) -> void:
		for k in 5:
			var finger := Node3D.new()
			finger.rotation.y = TAU * k / 5.0
			add_child(finger)
			var look := Looks.Parts.glowing(color, 0.9)
			Looks.Parts.add(finger, Looks.Parts.rod(0.11, 1.1, 0.08), look, Vector3(radius, 0.5, 0.0), Vector3(0.0, 0.0, -0.15))
			Looks.Parts.add(finger, Looks.Parts.rod(0.08, 0.9, 0.0), look, Vector3(radius * 0.72, 1.35, 0.0), Vector3(0.0, 0.0, 0.95))
			_fingers.append(finger)

	func moved(_delta: float) -> void:
		var up := clampf(age / 0.16, 0.0, 1.0)
		var shut := clampf((age - 0.12) / 0.2, 0.0, 1.0)
		for finger in _fingers:
			finger.position.y = lerpf(-1.8, 0.0, up) - 2.0 * clampf((age - seconds + 0.25) / 0.25, 0.0, 1.0)
			finger.scale = Vector3(lerpf(1.25, 0.8, shut), 1.0, 1.0)


## A line that turns round a hero: "radius" metres long, "turn" radians a second, from the angle "begin".
class Sweep:
	extends "card_looks.gd".Standing

	var _turn := 2.0
	var _angle := 0.0

	func made(args: Dictionary) -> void:
		_turn = float(args.get("turn", 2.0))
		_angle = float(args.get("begin", 0.0))

	func moved(delta: float) -> void:
		var p: Player = world.players.get(peer) if world else null
		var at := p.middle() if p else position
		_angle += _turn * delta
		var end := at + Vector3(sin(_angle), 0.0, cos(_angle)) * radius
		motes().tracer(at, end, color, 0.09, 900.0, 200.0, 0.06)
		motes().tracer(at, end, color.lightened(0.6), 0.03, 900.0, 200.0, 0.05)
		if mote(delta, 24.0):
			motes().spark(end, Seekers.Tools.any_way() * 4.0, color, 0.3)
