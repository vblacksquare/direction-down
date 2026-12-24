extends Node
## The structures of the base game (altars, terminal, exchanger, the statue with the records): big, each with an outline
## and a light of its own that dies once they are spent, straight on level ground with nothing else in them, used from any
## side, with their items thrown out clear of them. A mod may hang a sign over its own.
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/structures.gd

const KINDS := ["altar_blood", "altar_chance", "altar_challenge", "terminal", "exchanger", "record_stone"]
## Plain stone: no light.
const STATUE := "record_stone"
const SEEDS := [1, 7, 23]
## Metres: the least height, and what the ground may differ under a corner (the foundation is 1 m deep before `scale`).
const TALL := 1.9
const FOUNDATION := 0.95
## The least distance between two colours of light on the wheel.
const HUE_STEP := 0.06

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	_check_looks()
	_check_sign()
	for run_seed: int in SEEDS:
		await _check_places(run_seed)
	print("[test] structures: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_looks() -> void:
	var hues: Array[float] = []
	var eye := Camera3D.new()
	add_child(eye)
	eye.position = Vector3(12.0, 2.0, 0.0)
	eye.make_current()
	for id: String in KINDS:
		var def: MapObjectDef = Content.map_objects[id]
		_check(id + ": known by its shape, no sign over it", Models.part(def.model, "emblem").is_empty(), true)
		var mesh := Models.mesh(def.model)
		var box := mesh.get_aabb()
		_check("%s: seen from afar (%.1f m)" % [id, box.end.y * def.scale], box.end.y * def.scale >= TALL, true)
		_check(id + ": its stone faces outwards", _outwards(mesh), [] as Array[String])
		_check(id + ": founded deep enough for a slope", box.position.y <= -FOUNDATION, true)
		_check(id + ": the body fits the model", def.body_size.x <= box.size.x and def.body_size.z <= box.size.z
			and def.body_size.y <= box.end.y, true)
		if def.glow.s > 0.2:
			for hue in hues:
				var apart := absf(hue - def.glow.h)
				_check(id + ": a colour of its own", minf(apart, 1.0 - apart) >= HUE_STEP, true)
			hues.append(def.glow.h)
		var node := MapObjectView.make(def)
		add_child(node)
		var bare: Array[String] = []
		for surface in (node.get_node("Model") as MeshInstance3D).mesh.get_surface_count():
			if (node.get_node("Model") as MeshInstance3D).get_surface_override_material(surface) == null:
				bare.append(MapObjectView._surface(node.get_node("Model"), surface))
			elif id == STATUE and MapObjectView._surface(node.get_node("Model"), surface) == "neon":
				bare.append("light in a stone")
		_check(id + ": every surface has its colour", bare, [] as Array[String])
		MapObjectView.face_prices(node, eye.global_position)
		for path: String in ["Cost", "Price"]:
			if node.has_node(path):
				var at := (node.get_node(path) as Node3D).position
				_check(id + ": the price is before the viewer's eyes", [at.y < 2.5, at.x > def.body_size.x * def.scale * 0.5], [true, true])
		_check_light(id, def, node)
		node.free()
	_check("five colours, and the stone has none", hues.size(), KINDS.size() - 1)
	eye.free()


## The light that burns in it, and the water that stands in it, are gone once it is spent.
func _check_light(id: String, def: MapObjectDef, node: Node3D) -> void:
	var lamp := node.get_node_or_null("Lamp") as OmniLight3D
	_check(id + ": a lamp in its colour, but for the statue and the one that bleeds",
		lamp.light_color if lamp else null, null if id in [STATUE, "altar_blood"] else def.glow)
	var clear := def.paints.keys().filter(func(surface: String) -> bool: return def.paints[surface].a < 1.0)
	_check(id + ": water in the ring alone", clear, ["glass"] if id == "exchanger" else [])
	var model := node.get_node("Model") as MeshInstance3D
	MapObjectView.set_used(node, def)
	if lamp:
		_check(id + ": spent, its lamp is out", lamp.visible, false)
	for surface in model.mesh.get_surface_count():
		if MapObjectView._surface(model, surface) in clear:
			var left := model.get_surface_override_material(surface) as ShaderMaterial
			_check(id + ": spent, its water is gone", (left.get_shader_parameter("albedo") as Color).a, 0.0)


## The closed surfaces of the mesh that are inside out: Blender shows them all the same, the game shows what is behind.
func _outwards(mesh: Mesh) -> Array[String]:
	var out: Array[String] = []
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var volume := 0.0
		for i in range(0, corners.size(), 3):
			# Clockwise seen from outside.
			volume += points[corners[i]].dot(points[corners[i + 2]].cross(points[corners[i + 1]])) / 6.0
		if volume <= 0.0:
			out.append("%s (%.2f)" % [mesh.surface_get_material(surface).resource_name, volume])
	return out


## A structure of a mod with a sign over it (the node "emblem" of its model).
func _check_sign() -> void:
	var path := "user://test_sign.scn"
	var root := Node3D.new()
	for part: Array in [["body", Vector3(1.0, 6.0, 1.0), Vector3(0.0, 3.0, 0.0)], ["emblem", Vector3.ONE, Vector3(0.0, 8.0, 0.0)]]:
		var box := BoxMesh.new()
		box.size = part[1]
		var mi := MeshInstance3D.new()
		mi.name = part[0]
		mi.mesh = ArrayMesh.new()
		(mi.mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
		mi.position = part[2]
		root.add_child(mi)
		mi.owner = root
	var scene := PackedScene.new()
	scene.pack(root)
	root.free()
	ResourceSaver.save(scene, path)
	var def := MapObjectDef.new({"id": "test_sign", "model": path}, "test")
	_check("a mod's sign: not in the body as well", Models.mesh(path).get_aabb().end.y, 6.0)
	var node := MapObjectView.make(def)
	add_child(node)
	_check("a mod's sign: over it", (node.get_node("Model/Emblem") as Node3D).position, Vector3(0.0, 8.0, 0.0))
	MapObjectView.set_used(node, def)
	_check("a mod's sign: gone once it is spent", (node.get_node("Model/Emblem") as Node3D).visible, false)
	node.free()
	DirAccess.remove_absolute(path)


func _check_places(run_seed: int) -> void:
	var world := World.new()
	add_child(world)
	world.setup_server(run_seed)
	world.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var level := world.level
	var player := world._create_player(1, "T", false, Vector3.ZERO)
	world.set_character(player, "spearman")
	var bad: Array[String] = []
	var seen := {}
	for o: Dictionary in world.objects.list.values():
		var def := MapObjects.def_of(o)
		if o.kind not in KINDS:
			continue
		seen[o.kind] = true
		var here: Vector3 = o.pos
		var half := Vector2(def.body_size.x, def.body_size.z) * 0.5 * def.scale
		if not (o.body as Node3D).transform.basis.is_equal_approx(Basis()):
			bad.append("%s leans" % o.kind)
		for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var at := here + Vector3(half.x * corner.x, 0.0, half.y * corner.y)
			if absf(level.layout.terrain_at(at.x, at.z) - here.y) > FOUNDATION * def.scale:
				bad.append("%s hangs over a slope" % o.kind)
		for other: Dictionary in world.objects.list.values():
			if other.id != o.id and absf(other.pos.x - here.x) < half.x + 0.5 and absf(other.pos.z - here.z) < half.y + 0.5:
				bad.append("%s stands in %s" % [other.kind, o.kind])
		if level.target_rect.has_point(Vector2(here.x, here.z)):
			bad.append("%s on the boss point" % o.kind)
		# From every side and corner, touching it.
		for way: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(-1, -1)]:
			var at := here + Vector3((half.x + 0.45) * way.x, 0.0, (half.y + 0.45) * way.y)
			at.y = level.layout.terrain_at(at.x, at.z)
			if world.objects.nearest(at).get("id", -1) != o.id:
				bad.append("%s out of reach at %s" % [o.kind, way])
		player.position = here + Vector3(half.x + 0.5, 0.0, 0.0)
		for i in 6:
			world.pickups.launch("armor_plate", here, player, def.footprint() + MapObjects.PAST_BODY)
		for item: Dictionary in world.pickups.list.values():
			if absf(item.pos.x - here.x) < half.x and absf(item.pos.z - here.z) < half.y:
				bad.append("an item lies inside %s" % o.kind)
		world.pickups.clear()
	_check("seed %d: all of them stand" % run_seed, seen.size(), KINDS.size())
	_check("seed %d: each in a good place" % run_seed, bad, [] as Array[String])
	world.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
	print("%s %s (got %s, want %s)" % ["  ok  " if got == want else "FAILED", what, got, want])
