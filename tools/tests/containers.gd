extends Node
## Test: chests, crates and barrels open when used and stay in the world, open and dark; a player who joins later
## sees them exactly as they ended up.
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/containers.gd

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	for id: String in ["chest_small", "chest_large", "chest_rare", "barrel", "crate"]:
		var def: MapObjectDef = Content.map_objects[id]
		var used := MapObjectView.make(def)
		var late := MapObjectView.make(def)
		var closed := MapObjectView.make(def)
		for node: Node3D in [used, late, closed]:
			add_child(node)
		var lid := used.get_node_or_null("Model/Lid") as Node3D
		_check(id + " has a lid", lid != null, true)
		if lid == null:
			continue
		var shut := lid.transform
		MapObjectView.open(used, def)
		_check(id + ": the lid starts shut", lid.transform.is_equal_approx(shut), true)
		MapObjectView.set_used(late, def)
		await get_tree().create_timer(2.0).timeout
		_check(id + ": used, it stays", used.is_visible_in_tree() and late.is_visible_in_tree(), true)
		_check(id + ": the lid is open", lid.transform.is_equal_approx(shut), false)
		_check(id + ": a late player sees it the same", (late.get_node("Model/Lid") as Node3D).transform.is_equal_approx(lid.transform), true)
		_check(id + ": back to its size", (used.get_node("Model") as Node3D).scale.is_equal_approx(Vector3.ONE * def.scale), true)
		_check(id + ": its light is out", _glow(used), _glow(late))
		_check(id + ": the others still shine", _glow(closed) != _glow(late), true)
		_check(id + ": the effects are gone", used.get_child_count(), late.get_child_count())
		for node: Node3D in [used, late, closed]:
			node.free()
	print("[test] containers: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(0 if _failed == 0 else 1)


## The material on the glowing parts.
func _glow(node: Node3D) -> Material:
	for path: String in ["Model", "Model/Lid"]:
		var mi := node.get_node(path) as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m and m.resource_name == "neon":
				return mi.get_surface_override_material(i)
	return null


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  ok   " + what)
	else:
		_failed += 1
		print("  FAILED %s (got %s, want %s)" % [what, got, want])
