extends Node
## The items a hero carries that ask to be shown are at their mount points: the points are on the model's bones, each item gets its own
## place and keeps it, and what hangs on the polearm flies with it.
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/accessories.gd

const Worn := preload("res://mods/core/worn.gd")
const Things := preload("res://mods/core/things.gd")
## What the library has besides: things that cards put into the world.
const PLACED := ["field_sentry", "field_sentry_head"]
const HEROES: Array[String] = ["navij", "ruda", "hex"]
## The items the test brings, which have no look of their own.
const SHOWN := {
	"t_band": {"mounts": ["bracer.L", "forearm_ring.L"]},
	"t_plate": {"mounts": ["cuirass", "chest"]},
	"t_boots": {"mounts": ["boot", "heel"]},
	"t_blade": {"mounts": ["blade_back", "blade_ring"]},
	"t_sparks": {"particles": ["blade_edge"]},
	"t_hidden": {"mounts": ["neck"], "hidden": true},
}

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	_check_worn()
	for id: String in SHOWN:
		Content.items[id] = ItemDef.new({"id": id}.merged(SHOWN[id]))
	var hero := Models.player(Palette.solid(Color.RED), Palette.solid(Color.CYAN))
	add_child(hero)
	var sk := hero.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var points := MountPoints.of(Models.PLAYER)
	_check_points(points, sk)
	_check_items(points)
	_check_view(sk)
	_check_armor(points, sk)
	_check_areas(points, sk)
	_check_player()
	print("[test] accessories: %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


## The cards of the base game that are worn: each has its model and a place on every hero.
func _check_worn() -> void:
	var shown := Content.items.values().filter(Accessories.wearable).map(func(d: ItemDef) -> String: return d.id)
	shown.sort()
	var looks := Worn.LOOKS.keys()
	looks.sort()
	_check("the cards shown are those with a look", shown, looks)
	var parts := Models.parts(Things.MODELS)
	var known := func(part: String) -> bool:
		return looks.any(func(id: String) -> bool:
			return part == id or part.begins_with(id) and part.trim_prefix(id) in ["_hang", "_flap", "_flame", "_spin"])
	_check("every part in the library belongs to a card", parts.keys().filter(
		func(part: String) -> bool: return part not in PLACED and not known.call(part)), [])
	_check("... and is painted", parts.keys().filter(func(part: String) -> bool:
		var look := (Things.part(part).mesh as Mesh).surface_get_material(0) as ShaderMaterial
		return look == null or look.get_shader_parameter("paint") == null), [])
	_check("what cards put into the world has its model", PLACED.filter(
		func(part: String) -> bool: return not parts.has(part)), [])
	_check("every card has its model", looks.filter(func(id: String) -> bool:
		return not parts.keys().any(func(part: String) -> bool: return part.begins_with(id))), [])
	_check("... and names its files, to be read ahead", looks.filter(func(id: String) -> bool:
		return (Content.items[id] as ItemDef).worn_files != Things.FILES), [])
	_check("what burns on a thing that swings burns where it was made", looks.filter(func(id: String) -> bool:
		return parts.has(id + "_hang") and parts.has(id + "_flame") and not _burns_in_place(id)), [])
	_check("what hangs straight down is as it was made", Worn.Piece._hung(Vector3.DOWN).is_equal_approx(Basis.IDENTITY), true)
	_check("... and not mirrored when it swings", Worn.Piece._hung(Vector3(0.3, -1.0, 0.4).normalized()).determinant() > 0.0, true)
	for hero in HEROES:
		_check_hero(hero, looks)


func _burns_in_place(id: String) -> bool:
	var info := {"def_id": id, "at": MountPoints.FREE, "point": "chest"}
	var piece := Worn.Piece.new(null, info, {})
	var flame: Node3D = piece._flame
	var at := flame.position + (flame.get_parent() as Node3D).position
	piece.free()
	return at.is_equal_approx(Models.parts(Things.MODELS)[id + "_flame"].origin)


func _check_hero(hero: String, looks: Array) -> void:
	var path := Models.path_of(hero)
	var points := MountPoints.of(path)
	_check(hero + ": a place for every card", looks.filter(func(id: String) -> bool:
		return points.assign([id]).is_empty()), [])
	var model: Node3D = MenuStage.make_hero(path, {}, hero, 1.0, null).node
	add_child(model)
	var lost := points.points.values().filter(func(p: MountPoints.Point) -> bool:
		return p.kind != MountPoints.SHELL and not _has_bone(model, p.bone))
	_check(hero + ": every point is on something of the model", lost.map(
		func(p: MountPoints.Point) -> String: return p.id), [])
	var worn := Accessories.dress(model, path)
	var bare: Array = []
	for id: String in looks:
		worn.show_items({id: 1})
		var meshes := (worn.get("_nodes")[id] as Array).map(func(n: Node) -> int:
			return n.find_children("*", "MeshInstance3D", true, false).size())
		if meshes.any(func(n: int) -> bool: return n == 0):
			bare.append(id)
	_check(hero + ": each is worn as its own model", bare, [])
	var all := {}
	for id: String in looks:
		all[id] = 1
	worn.show_items(all)
	var taken := {}
	for at: Array in worn.placed.values():
		for p: MountPoints.Point in at:
			taken[p.id] = int(taken.get(p.id, 0)) + 1
	_check(hero + ": no two in one place", taken.values().max(), 1)
	print("[test] accessories: %s wears %d of %d at once" % [hero, worn.placed.size(), looks.size()])
	worn.show_items({"hungry_moons": 3})
	var moons := func() -> int:
		return (worn.get("_nodes")["hungry_moons"][0] as Node).find_children("*", "MeshInstance3D", true, false).filter(
			func(m: MeshInstance3D) -> bool: return m.is_visible_in_tree()).size()
	_check(hero + ": a moon for each copy", moons.call(), 3)
	worn.show_items({"hungry_moons": 1})
	_check(hero + ": ... and one fewer when it goes", moons.call(), 1)
	model.free()


func _has_bone(model: Node3D, bone: String) -> bool:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return model.find_child(bone, true, false) != null
	return (skeletons[0] as Skeleton3D).find_bone(bone) >= 0


func _check_points(points: MountPoints, sk: Skeleton3D) -> void:
	for id in ["wrist.L", "finger_ring.R", "hand_back.L", "neck", "nape", "back_of_head", "shoulder_blade.L", "lower_back",
			"blade_flat.L", "blade_edge", "blade_tip", "butt"]:
		_check("there is a point %s" % id, points.points.has(id), true)
	var lost: Array = []
	for p: MountPoints.Point in points.points.values():
		if p.kind == MountPoints.SHELL:
			continue
		if sk.find_bone(p.bone) < 0 or (p.part == MountPoints.WEAPON) != (p.bone == "polearm"):
			lost.append(p.id)
	_check("every point is on a bone of its part", lost, [])
	# Left and right mirror each other, up to the asymmetry of his clothes and his ghostly leg.
	var crooked: Array = []
	for p: MountPoints.Point in points.points.values():
		if p.id.ends_with(".L") and p.part == MountPoints.BODY:
			var q: MountPoints.Point = points.points[p.id.trim_suffix(".L") + ".R"]
			var a := sk.get_bone_global_rest(sk.find_bone(p.bone)) * p.transform.origin
			var b := sk.get_bone_global_rest(sk.find_bone(q.bone)) * q.transform.origin
			if a.distance_to(b * Vector3(-1, 1, 1)) > 0.06:
				crooked.append(p.id)
	_check("pairs mirror each other", crooked, [])
	_check("a name without a side is both", points.named("knee").size(), 2)


func _check_items(points: MountPoints) -> void:
	for def: ItemDef in Content.items.values():
		for name: String in def.mounts:
			_check("%s: %s is a point" % [def.id, name], points.choices(name).is_empty(), false)
		for name: String in def.particles:
			_check("%s: %s is an area" % [def.id, name], points.zones(name).is_empty(), false)
	var first := points.assign(["t_band", "t_plate"])
	_check("an item takes its place", first["t_band"][0].id, "bracer.L")
	var more := points.assign(["t_boots", "t_band", "t_plate", "armor_plate", "unknown"], first)
	_check("a new item moves no other", more["t_plate"], first["t_plate"])
	_check("a pair takes both", more["t_boots"].map(func(p: MountPoints.Point) -> String: return p.id),
		["boot.L", "boot.R"])
	_check("one with no place of its own is not shown", more.has("armor_plate") or more.has("unknown"), false)
	_check("a row of rings on each thigh", points.choices("thigh_ring.L").size(), 15)
	for i in 3:
		Content.items["ring%d" % i] = ItemDef.new({"id": "ring%d" % i, "mounts": ["thigh_ring.L"]})
	var rings := points.assign(["ring0", "ring1", "ring2"])
	_check("rings take the next place in the row", rings.values().map(func(at: Array) -> String: return at[0].id),
		["thigh_ring_01.L", "thigh_ring_02.L", "thigh_ring_03.L"])
	for i in 3:
		(Content.items["ring%d" % i] as ItemDef).mounts = ["neck"]
	_check("one whose place is taken is not shown", points.assign(["ring0", "ring1"]).keys(), ["ring0"])
	for i in 3:
		Content.items.erase("ring%d" % i)


func _check_view(sk: Skeleton3D) -> void:
	var worn := Accessories.attach(sk, Models.PLAYER)
	worn.show_items({"t_band": 2, "t_blade": 1, "t_sparks": 1, "t_hidden": 1, "jump_implant": 1, "spear": 1})
	_check("only items that ask for it are worn", worn.placed.keys(), ["t_band", "t_blade"])
	_check("... or spark", worn.sparks.keys(), ["t_sparks"])
	var copies := worn.weapon_copies()
	_check("the thrown polearm takes its own along", copies.size(), 1)
	for c in copies:
		c.free()
	worn.show_items({"t_band": 1})
	_check("a lost item is gone", worn.placed.keys(), ["t_band"])
	# Its look on the hero is not its look on the ground.
	var asked: Array = []
	var look := func(_world: World, info: Dictionary) -> Node3D:
		asked.append([info.kind, info.at, info.point])
		return Node3D.new()
	Content.items["t_look"] = ItemDef.new({"id": "t_look", "mounts": ["wrist.R"], "worn_view": look})
	worn.show_items({"t_band": 1, "t_look": 1})
	_check("a look for the hero alone is worn", asked, [["worn", MountPoints.RING, "wrist.R"]])
	_check("... and not where the item lies", (Content.items["t_look"] as ItemDef).view.is_valid(), false)
	Content.items.erase("t_look")
	worn.show_items({"t_band": 1})
	_check("... from the polearm too", worn.weapon_copies().size(), 0)


func _check_armor(points: MountPoints, sk: Skeleton3D) -> void:
	for slot in ["helmet", "cloak", "trousers", "boot", "bracer", "elbow_pad", "knee_pad", "pauldron", "glove", "cuirass"]:
		_check("there is armour for %s" % slot, points.named(slot).is_empty(), false)
	var bare: Array = []
	var skin: Skin = (sk.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)[0] as MeshInstance3D).skin
	for p: MountPoints.Point in points.points.values():
		if p.kind != MountPoints.SHELL:
			continue
		var mesh := points.armor_mesh(p.id)
		if mesh == null or mesh.get_aabb().size.length() < 0.05:
			bare.append(p.id)
			continue
		# It is bound to the hero's own bones: a boot to a foot.
		var bones: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES]
		if Array(bones).max() >= skin.get_bind_count():
			bare.append(p.id)
	_check("every slot has its mesh, on the hero's bones", bare, [])


func _check_areas(points: MountPoints, sk: Skeleton3D) -> void:
	_check("the edge is one part", points.zones("blade_edge").size(), 1)
	_check("a leg is three", points.zones("leg.L").size(), 3)
	_check("both legs are six", points.zones("leg").size(), 6)
	_check("no such area", points.zones("tail").size(), 0)
	_check("sparks need an area", AreaParticles.attach(sk, points, ["tail"], Color.RED), null)
	Settings.values = Settings.defaults()
	EffectLoad.reset()
	var leg := AreaParticles.attach(sk, points, ["leg.L"], Color.RED)
	for i in 120:
		leg.advance(1.0 / 60.0)
	_check("sparks rise", leg.shown > 0, true)
	var hip := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("thigh.L")).origin
	var far := 0
	for at in leg._at:
		if at.distance_to(hip) > 1.6:
			far += 1
	_check("... from the leg", far, 0)
	Settings.values.particle_amount = 0.0
	for i in 120:
		leg.advance(1.0 / 60.0)
	_check("the particle setting puts them out", leg.shown, 0)
	Settings.values = Settings.defaults()
	# The thrown polearm keeps its sparks; the one shrunk away in the hero's hips has none.
	var edge := AreaParticles.attach(sk, points, ["blade_edge"], Color.RED)
	var flying := Node3D.new()
	add_child(flying)
	flying.global_position = Vector3(50.0, 0.0, 0.0)
	edge.weapon_away = flying
	_check("the thrown blade sparks where it is", edge._born(0) and edge._at[0].x > 40.0, true)
	flying.free()
	_check("... and in the hand again after", edge._born(0) and edge._at[0].x < 5.0, true)
	edge._poses["polearm"] = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO)
	_check("a hidden one does not spark", edge._born(0), false)
	var body := AreaParticles.attach(sk, points, ["body"], Color.RED)
	var began := Time.get_ticks_usec()
	for i in 300:
		body.advance(1.0 / 60.0)
	print("[test] accessories: %d sparks cost %.3f ms a frame" % [body._age.size(), (Time.get_ticks_usec() - began) / 300000.0])


## Through the player: what the server says he carries is what he wears.
func _check_player() -> void:
	var world := World.new()
	add_child(world)
	var p := Player.new()
	p.world = world
	p.visible = false
	world.add_child(p)
	p._build_visual()
	p.items = {"t_plate": 1, "jump_implant": 1}
	p.recompute_stats()
	_check("a player wears the item that shows", p.accessories.placed.keys(), ["t_plate"])


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
