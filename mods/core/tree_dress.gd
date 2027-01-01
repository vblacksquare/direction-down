extends RefCounted
## Client: draws the trees of one planet (the tree kit, tree_view.gd) with that planet's own tints. Each planet dresses
## only its own levels: a material once replaced is not found by name again.

const TreeView := preload("tree_view.gd")


## `planet` is a planet's id, or "" for the first planet and every other that is built of the common pieces.
static func register(api: ModApi, planet: String, look: Dictionary = {}) -> void:
	var drawn := {}
	api.on("level.dressed", func(ctx: Dictionary) -> void:
		var here := PlanetDef.current
		var ours := (here == null or here.common_pieces) if planet == "" else (here != null and here.id == planet)
		if not ours:
			return
		if drawn.is_empty():
			drawn.merge(TreeView.materials(look))
		TreeView.dress(ctx.level, drawn)
		_wear(ctx.level, drawn.values()))


## The kit's wood is also set over each instance, as the other looks of the props are.
static func _wear(level: Node, looks: Array) -> void:
	for node: Node in level.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		for i in instance.mesh.get_surface_count() if instance.mesh else 0:
			if instance.mesh.surface_get_material(i) in looks:
				instance.set_surface_override_material(i, instance.mesh.surface_get_material(i))
