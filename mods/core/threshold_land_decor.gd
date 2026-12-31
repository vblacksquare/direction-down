extends RefCounted
## Client: what of the Threshold is only seen (what stops somebody is threshold_land_dress.gd): the ribs, keels and
## girders under the decks, chains hanging off them, the inlays and the grit of their floors, and the great things that
## stand once, far out over the void. Drawn from the plan's notes, so every client sees the same.

const Site := preload("threshold_site.gd")

## The far great things: id, place (x mirrored with the plan), the way its face looks.
const GIANTS := [
	["giant_ring", Vector3(-150.0, 6.0, -165.0), Vector2(0.45, 1.0)],
	["giant_chain", Vector3(100.0, 0.0, -200.0), Vector2(0.0, 1.0)],
	["giant_gate", Vector3(0.0, -4.0, -232.0), Vector2(0.0, 1.0)],
	["giant_guard", Vector3(182.0, -30.0, 20.0), Vector2(-1.0, 0.25)],
	["giant_spire", Vector3(-188.0, -12.0, 100.0), Vector2(1.0, 0.0)],
	["giant_wreck", Vector3(112.0, -34.0, 196.0), Vector2(-0.6, -1.0)],
]
## The pieces that are only marks in a floor.
const FLAT: PackedStringArray = ["landing_ring", "inlay_ring", "inlay_line", "cracks"]
## Decks of these names are great ones: a keel hangs under them.
const KEELS: PackedStringArray = ["dock", "fork", "anchor", "hall_low", "hall_mid", "hall_high", "yard"]


var _level: Level
var _layout: LevelGenerator.Layout
var _pieces := {}
var _scenes := {}
var _rng := RandomNumberGenerator.new()
var _roots: Array[Node3D] = []
## What lies flush in a floor: drawn apart, for it casts no shadow (a shadow of a finger's height only flickers).
var _flat: Array[Node3D] = []
var _mirror := 1.0


static func build(level: Level) -> void:
	var made := new()
	made._level = level
	made._layout = level.layout
	made._mirror = level.layout.notes.get("mirror", 1.0)
	made._rng.seed = hash(str(level.layout.notes.get("holes", [])))
	for p in PlanetDef.pieces_of(PlanetDef.current):
		made._pieces[p.id] = p
	for deck: Dictionary in level.layout.notes.get("decks", []):
		if deck.shape == "way":
			made._under_way(deck)
		else:
			made._under_deck(deck)
			made._on_deck(deck)
	made._floors()
	made._giants()
	LevelMerge.merge(level, made._roots)
	# The merge frees what it empties: what it made is told apart by name, not by its place among the children.
	var had := {}
	for child: Node in level.get_children():
		had[child.get_instance_id()] = true
	LevelMerge.merge(level, made._flat)
	for child: Node in level.get_children():
		var drawn := child as MeshInstance3D
		if drawn and not had.has(drawn.get_instance_id()):
			drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A piece's model at `at`, its front turned to `face`.
func _set_down(id: String, at: Vector3, face: Vector2, scale := 1.0) -> void:
	var piece: LevelPieceDef = _pieces.get("th_" + id)
	if piece == null or piece.glb == "":
		return
	if not _scenes.has(piece.glb):
		_scenes[piece.glb] = ModFiles.scene(piece.glb)
	var scene: PackedScene = _scenes[piece.glb]
	if scene == null:
		return
	var node := scene.instantiate() as Node3D
	node.position = at
	node.rotation.y = atan2(face.x, face.y)
	node.scale = Vector3.ONE * scale
	_level.add_child(node)
	if id in FLAT:
		_flat.append(node)
	else:
		_roots.append(node)


## Whether there is nothing at (x, z): what hangs there is seen.
func _open(x: float, z: float) -> bool:
	return _layout.is_void(x, z)


## The points of a deck's rim every `step` metres: [[point (x, z), way out], ...], those that face the void.
func _rim(deck: Dictionary, step: float) -> Array:
	var out: Array = []
	var at: Vector2 = deck.at
	if deck.shape == "disc":
		var count := maxi(int(TAU * float(deck.radius) / step), 6)
		for i in count:
			var way := Vector2.from_angle(TAU * i / count + 0.1)
			out.append([at + way * float(deck.radius), way])
	else:
		var h: Vector2 = deck.half
		var cut: float = deck.cut
		var corners := [Vector2(-h.x + cut, -h.y), Vector2(h.x - cut, -h.y), Vector2(h.x, -h.y + cut), Vector2(h.x, h.y - cut),
			Vector2(h.x - cut, h.y), Vector2(-h.x + cut, h.y), Vector2(-h.x, h.y - cut), Vector2(-h.x, -h.y + cut)]
		for i in corners.size():
			var a: Vector2 = corners[i]
			var b: Vector2 = corners[(i + 1) % corners.size()]
			var along := b - a
			var count := int(along.length() / step)
			var way := along.orthogonal().normalized()
			if way.dot((a + b) * 0.5) < 0.0:
				way = -way
			for k in count:
				out.append([at + a + along * ((k + 0.5) / count), way])
	return out.filter(func(p: Array) -> bool:
		var beyond: Vector2 = p[0] + p[1] * 2.0
		return _open(beyond.x, beyond.y))


## Ribs and torn plates round the rim, a keel or a spur under the middle, a chain here and there.
func _under_deck(deck: Dictionary) -> void:
	var y: float = deck.y
	var i := 0
	for p: Array in _rim(deck, 8.0):
		var at: Vector2 = p[0] - (p[1] as Vector2) * 0.6
		var place := Vector3(at.x, y, at.y)
		match i % 4:
			0:
				_set_down("under_rib_a", place, p[1])
			1, 3:
				_set_down("under_plates", place, p[1])
			2:
				_set_down("under_rib_b" if _rng.randf() < 0.6 else "under_chain", place, p[1])
		i += 1
	var mid: Vector2 = deck.at
	if str(deck.name) in KEELS:
		var wide: float = deck.radius if deck.shape == "disc" else minf((deck.half as Vector2).x, (deck.half as Vector2).y)
		_set_down("under_keel", Vector3(mid.x, y - 1.0, mid.y), Vector2.DOWN, clampf(wide / 14.0, 0.9, 2.6))
	elif deck.name != "jetty" and deck.name != "gatehouse" and deck.name != "causeway":
		_set_down("under_pylon", Vector3(mid.x, y - 0.6, mid.y), Vector2.DOWN, _rng.randf_range(1.0, 1.5))


## Girders under a way, where it spans the void.
func _under_way(deck: Dictionary) -> void:
	var points: PackedVector3Array = deck.points
	var half: float = deck.half
	var walked := 3.0
	for i in points.size() - 1:
		var a := Vector2(points[i].x, points[i].z)
		var b := Vector2(points[i + 1].x, points[i + 1].z)
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, 0.001)
		var side := Vector2(-dir.y, dir.x)
		while walked < length:
			var at := a + dir * walked
			var left := at + side * (half + 2.5)
			var right := at - side * (half + 2.5)
			if _layout.is_firm(at.x, at.y) and _open(left.x, left.y) and _open(right.x, right.y):
				var y := _layout.terrain_at(at.x, at.y)
				# Its girders run along its own x: the face is across the way.
				_set_down("under_truss", Vector3(at.x, y - 0.4, at.y), side, maxf(half / 5.0, 0.95))
			walked += 9.5
		walked -= length


## Grit, fallen scraps and cracks on a flat deck, away from its middle and from where players come down.
func _on_deck(deck: Dictionary) -> void:
	if deck.name == "anchor" or deck.name == "dock" or deck.name == "jetty":
		return
	var wide: float = deck.radius if deck.shape == "disc" else minf((deck.half as Vector2).x, (deck.half as Vector2).y)
	for i in int(wide / 4.0):
		var at: Vector2 = deck.at + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(wide * 0.45, wide * 0.8)
		if _layout.is_firm(at.x, at.y, 3.0):
			_set_down("rubble" if i % 2 == 0 else "cracks", Vector3(at.x, _layout.terrain_at(at.x, at.y), at.y),
				Vector2.from_angle(_rng.randf() * TAU))


## The inlays of the floors: the landing ring of the pier, the rings where ways meet, the line that leads north.
func _floors() -> void:
	_inlay("landing_ring", Site.DOCK.x, Site.DOCK.y, 1.35)
	_inlay("inlay_ring", 0.0, 94.0, 1.6)
	_inlay("inlay_ring", 0.0, -68.0, 1.4)
	_inlay("inlay_ring", 52.0, 22.0, 1.3)
	_inlay("inlay_ring", Site.ANCHOR.x, Site.ANCHOR.y, 2.3)
	_inlay("inlay_ring", Site.ANCHOR.x, Site.ANCHOR.y, 5.0)
	for z in [129.0, 119.0, 109.0, -53.0, -79.0, -90.0, -100.0, -110.0]:
		_inlay("inlay_line", 0.0, z, 1.0)


func _inlay(id: String, x: float, z: float, scale: float) -> void:
	var at := Vector2(x * _mirror, z)
	if _layout.is_firm(at.x, at.y):
		_set_down(id, Vector3(at.x, _layout.terrain_at(at.x, at.y), at.y), Vector2.DOWN, scale)


## The great things far out, and the two chains that leave the deck of the anchor for the sky.
func _giants() -> void:
	for g: Array in GIANTS:
		var at: Vector3 = g[1]
		var face: Vector2 = g[2]
		_set_down(str(g[0]), Vector3(at.x * _mirror, at.y, at.z), Vector2(face.x * _mirror, face.y).normalized())
	for side in [-1.0, 1.0]:
		var at := Vector3(Site.ANCHOR.x + side * 50.0, -0.5, Site.ANCHOR.y - 14.0)
		_set_down("chain_rise", at, Vector2.DOWN)
		_set_down("under_pylon", at + Vector3(0.0, -0.2, 0.0), Vector2.DOWN, 1.3)
