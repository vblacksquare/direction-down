extends Node
## The items a hero carries show at their mount points: the points are on the model's bones, each item gets its own
## place and keeps it, and what hangs on the polearm flies with it.
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/accessories.gd

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	var hero := Models.player(Palette.solid(Color.RED), Palette.solid(Color.CYAN))
	add_child(hero)
	var sk := hero.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var points := MountPoints.of(Models.PLAYER)
	_check_points(points, sk)
	_check_items(points)
	_check_view(sk)
	_check_player()
	print("[test] accessories: %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


func _check_points(points: MountPoints, sk: Skeleton3D) -> void:
	for id in ["wrist.L", "finger_ring.R", "hand_back.L", "neck", "nape", "back_of_head", "shoulder_blade.L", "lower_back",
			"blade_flat.L", "blade_edge", "blade_tip", "butt"]:
		_check("there is a point %s" % id, points.points.has(id), true)
	var lost: Array = []
	for p: MountPoints.Point in points.points.values():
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
			_check("%s: %s is a point" % [def.id, name], points.named(name).is_empty(), false)
	var first := points.assign(["nanobots", "armor_plate"])
	_check("an item takes its place", first["nanobots"][0].id, "back_of_head")
	var more := points.assign(["sliding_kneepads", "nanobots", "armor_plate", "unknown"], first)
	_check("a new item moves no other", more["armor_plate"], first["armor_plate"])
	_check("a pair takes both", more["sliding_kneepads"].size(), 2)
	_check("one with no place of its own goes anywhere free", more["unknown"].size(), 1)
	var many := range(points.points.size() + 5).map(func(i: int) -> String: return "x%d" % i)
	_check("no more than there are points", points.assign(many).size(), points.points.size())


func _check_view(sk: Skeleton3D) -> void:
	var worn := Accessories.attach(sk, Models.PLAYER)
	worn.show_items({"nanobots": 2, "incendiary_rounds": 1, "spear": 1, "skill_dash": 1})
	_check("weapons and hidden items are not worn", worn.placed.keys(), ["nanobots", "incendiary_rounds"])
	var copies := worn.weapon_copies()
	_check("the thrown polearm takes its own along", copies.size(), 2)
	for c in copies:
		c.free()
	worn.show_items({"nanobots": 1})
	_check("a lost item is gone", worn.placed.keys(), ["nanobots"])
	_check("... from the polearm too", worn.weapon_copies().size(), 0)


## Through the player: what the server says he carries is what he wears.
func _check_player() -> void:
	var world := World.new()
	add_child(world)
	var p := Player.new()
	p.world = world
	p.visible = false
	world.add_child(p)
	p._build_visual()
	p.items = {"armor_plate": 1, "blood_circuit": 1}
	p.recompute_stats()
	_check("a player wears his items", p.accessories.placed.keys(), ["armor_plate", "blood_circuit"])


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
