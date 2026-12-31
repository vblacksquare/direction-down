extends RefCounted
## What stands on the Threshold's decks (threshold_plan.gd).


## `plan`: threshold_plan.gd's Plan, its decks drawn.
static func dress(plan: RefCounted) -> void:
	var layout: LevelGenerator.Layout = plan.layout
	var stone := Color(0.34, 0.35, 0.39)
	# The stumps of the anchor, to hide behind.
	var count: int = plan.rng.randi_range(5, 7)
	var turn: float = plan.rng.randf() * TAU
	for i in count:
		var angle: float = turn + TAU * i / count + plan.jitter(0.25)
		var far: float = plan.rng.randf_range(17.0, 31.0)
		var at := Vector2(0.0, -130.0) + Vector2.from_angle(angle) * far
		var size := Vector3(plan.rng.randf_range(3.0, 4.5), plan.rng.randf_range(2.6, 3.4), plan.rng.randf_range(3.0, 4.5))
		layout.add_box(Vector3(at.x, size.y * 0.5, at.y), size, stone)
