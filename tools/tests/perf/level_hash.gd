extends "res://tools/tests/perf/sim.gd"
## A checksum of the ground of many seeds on every planet: run before and after a change to the generator
## (tools/tests/perf.sh levelhash [seeds]); the numbers must not move.


func _run() -> void:
	var planets: Array = [""]
	planets.append_array(Content.planets.keys())
	var total := 0
	for id: String in planets:
		var planet: PlanetDef = Content.planets.get(id)
		for s in arg("seeds", 4):
			var info := _world.stages.choose("next", {"planet": id, "seed": 1000 + s * 7919, "stage": 1})
			var level := Level.new()
			add_child(level)
			level.build(info.seed, false, info)
			var l := level.layout
			var bytes := var_to_bytes([l.terrain, l.water, l.boxes, l.drawn_boxes, l.craters, l.rivers, l.placements,
				level.heights, l.wet_below])
			var bodies := PackedByteArray()
			for child: Node in level.get_children():
				if child is StaticBody3D:
					var shape := (child.get_child(0) as CollisionShape3D).shape
					var what: Variant = shape.get_faces() if shape is ConcavePolygonShape3D else \
						(shape.size if shape is BoxShape3D else shape.get_class())
					bodies.append_array(var_to_bytes([(child as Node3D).position, what]))
			var h := hash([bytes, bodies])
			print("  planet '%s' seed %d: %d" % [id, info.seed, h])
			total = hash([total, h])
			remove_child(level)
			level.free()
	print("[profile levelhash] %d" % total)
	get_tree().quit(0)
