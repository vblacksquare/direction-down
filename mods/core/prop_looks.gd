extends RefCounted
## Client: the things the chancery, sideshow and clockwork packs put into the world: sheets of paper, a banana peel, a
## piano from above, a clock face on the ground. The server tells of each once ("vfx" events), as in card_looks.gd,
## whose Standing and Parts they are made with.

const CardLooks := preload("card_looks.gd")
const Seekers := preload("seekers.gd")

const EBONY := Color(0.07, 0.07, 0.08)
const IVORY := Color(0.88, 0.86, 0.78)
const PIANO_SKY := 16.0
const GAY: Array[Color] = [Color(0.95, 0.4, 0.5), Color(0.98, 0.8, 0.3), Color(0.4, 0.75, 0.95), Color(0.55, 0.85, 0.5)]
## Effect id -> the class that stands for it.
const LOOKS := {"banana_peel": Peel, "falling_piano": Piano, "clock_face": Clock}


static func register(api: ModApi) -> void:
	for kind: String in LOOKS:
		api.vfx({"id": kind, "play": _stand.bind(kind)})
	api.vfx({"id": "banana_gone", "play": _peel_gone})
	api.vfx({"id": "papers", "play": _papers})


static func _stand(parent: Node3D, args: Dictionary, kind: String) -> Node:
	var it: CardLooks.Standing = (LOOKS[kind] as GDScript).new()
	it.setup(parent, args)
	parent.add_child(it)
	return it


## Sheets thrown up that turn over as they fall. gay: confetti, small and of every colour.
static func _papers(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var at: Vector3 = args.position
	var gay: bool = args.get("gay", false)
	for i in FxMotes.some(float(args.get("sheets", 6)) * (2.0 if gay else 1.0), at):
		var way := Seekers.Tools.any_way()
		way.y = absf(way.y) + 0.6
		motes.bit(at + way * 0.3, way * randf_range(1.5, 3.5), GAY[randi() % GAY.size()] if gay else args.color,
			Vector3(0.07, 0.01, 0.07) if gay else Vector3(0.2, 0.01, 0.28), randf_range(1.0, 1.7), at.y - 1.0)
	return motes


## Somebody has found the peel.
static func _peel_gone(parent: Node3D, args: Dictionary) -> Node:
	var peel := parent.get_node_or_null("Peel_%d" % int(args.get("key", 0)))
	if peel:
		peel.queue_free()
	var motes := FxMotes.of(parent)
	motes.star(args.position, args.color, 0.6, 0.12)
	return motes


class Peel:
	extends CardLooks.Standing

	func made(args: Dictionary) -> void:
		name = "Peel_%d" % int(args.get("key", 0))
		var skin := CardLooks.Parts.matte(color)
		for k in 4:
			var turn := TAU * k / 4.0 + 0.3
			var way := Vector3(cos(turn), 0.0, -sin(turn))
			CardLooks.Parts.add(self, CardLooks.Parts.box(Vector3(0.34, 0.03, 0.1)), skin, way * 0.17 + Vector3.UP * 0.06, Vector3(0.0, turn, -0.25))
		CardLooks.Parts.add(self, CardLooks.Parts.rod(0.03, 0.12), CardLooks.Parts.matte(Color(0.3, 0.22, 0.1)), Vector3.UP * 0.14)

	func moved(_delta: float) -> void:
		scale = Vector3.ONE * maxf(share(), 0.01)


## A grand piano that comes down out of nowhere, says its last chord and lies there for a while.
class Piano:
	extends CardLooks.Standing

	var _body: Node3D
	var _fall := 0.8
	var _down := false

	func made(args: Dictionary) -> void:
		_fall = clampf(float(args.get("fall", _fall)), 0.05, seconds)
		_body = Node3D.new()
		# The warm-up of a match draws it, and it draws what is in front of its camera: there it is down at once.
		if silent:
			_fall = 0.0
		else:
			_body.position = Vector3.UP * PIANO_SKY
		_body.rotation = Vector3(0.25, randf() * TAU, 0.15)
		add_child(_body)
		var black := CardLooks.Parts.matte(EBONY)
		var white := CardLooks.Parts.matte(IVORY)
		CardLooks.Parts.add(_body, CardLooks.Parts.box(Vector3(1.9, 0.4, 1.2)), black, Vector3(0.0, 0.95, 0.0))
		CardLooks.Parts.add(_body, CardLooks.Parts.box(Vector3(1.1, 0.4, 1.0)), black, Vector3(-0.25, 0.95, 1.0))
		CardLooks.Parts.add(_body, CardLooks.Parts.box(Vector3(1.8, 0.05, 1.9)), black, Vector3(-0.35, 1.65, 0.55), Vector3(0.0, 0.0, -0.6))
		CardLooks.Parts.add(_body, CardLooks.Parts.box(Vector3(1.7, 0.06, 0.28)), white, Vector3(0.0, 1.0, -0.72))
		for at: Vector3 in [Vector3(-0.8, 0.4, -0.4), Vector3(0.8, 0.4, -0.4), Vector3(-0.25, 0.4, 1.2)]:
			CardLooks.Parts.add(_body, CardLooks.Parts.rod(0.08, 0.8), black, at)
		lay_circle()

	func moved(_delta: float) -> void:
		if age < _fall:
			_body.position.y = PIANO_SKY * (1.0 - pow(age / _fall, 2.0))
			return
		if not _down:
			_down = true
			_land()
		_body.position.y = -1.2 * (1.0 - clampf((seconds - age) / FADE, 0.0, 1.0))

	func _land() -> void:
		_body.rotation = Vector3(0.12, _body.rotation.y, -0.16)
		say("boulder_impact", position)
		for pitch: float in [0.5, 0.53, 0.75, 1.06]:
			say("lyre", position, pitch)
		var dust := motes()
		for i in FxMotes.some(16.0, position):
			var a := randf() * TAU
			var out := Vector3(cos(a), 0.0, sin(a))
			dust.puff(position + out * 0.8, out * radius * 1.5, CardLooks.SMOKE, randf_range(0.6, 1.1), 0.3, 1.2, 3.0, 0.5)
			dust.bit(position + Vector3.UP, out * randf_range(2.0, 5.0) + Vector3.UP * randf_range(3.0, 6.0), IVORY if i % 2 else EBONY,
				Vector3(0.05, 0.03, 0.25), 1.4, position.y)


## A dial on the ground whose hand goes round once while the moment lasts.
class Clock:
	extends CardLooks.Standing

	var _hand: Node3D

	func made(_args: Dictionary) -> void:
		lay_circle(0.7, 0.3)
		var glow := CardLooks.Parts.glowing(color, 2.0)
		for k in 12:
			var mark := CardLooks.Parts.add(self, CardLooks.Parts.box(Vector3(0.05, 0.02, 0.22)), glow)
			mark.rotation.y = TAU * k / 12.0
			mark.position = Vector3(sin(mark.rotation.y), 0.0, cos(mark.rotation.y)) * radius * 0.88 + Vector3.UP * 0.06
		_hand = Node3D.new()
		add_child(_hand)
		CardLooks.Parts.add(_hand, CardLooks.Parts.box(Vector3(0.06, 0.02, 1.0)), glow, Vector3(0.0, 0.07, -radius * 0.4), Vector3.ZERO,
			Vector3(1.0, 1.0, radius * 0.8))

	func moved(_delta: float) -> void:
		_hand.rotation.y = -TAU * clampf(age / seconds, 0.0, 1.0)
