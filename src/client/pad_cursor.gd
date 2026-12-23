class_name PadCursor
extends RefCounted
## The gamepad's place on the HUD and the open character sheet, where the mouse would point: the d-pad moves it
## from one thing with a tip to the next, the HUD shows the tip and the sheet drops the item under it (X).

var current: Control


func reset() -> void:
	current = null


## To the thing that lies the way `dir`, of `entries` (controls).
func step(dir: Vector2, entries: Array) -> void:
	var shown := _shown(entries)
	if not current in shown:
		current = _first(shown)
		return
	var others: Array[Control] = []
	var rects: Array[Rect2] = []
	for c: Control in shown:
		if c != current:
			others.append(c)
			rects.append(c.get_global_rect())
	var i := PadNav.neighbour(current.get_global_rect(), rects, dir)
	if i >= 0:
		current = others[i]
	var at := current.get_parent()
	while at != null:
		if at is ScrollContainer:
			(at as ScrollContainer).ensure_control_visible(current)
			break
		at = at.get_parent()


## The point the cursor is at: the middle of what it is on, or `none` when there is nothing to be on.
func point(entries: Array, none: Vector2) -> Vector2:
	if not is_instance_valid(current) or not current.is_visible_in_tree():
		current = _first(_shown(entries))
	return current.get_global_rect().get_center() if current else none


static func _shown(entries: Array) -> Array:
	return entries.filter(func(c: Variant) -> bool:
		return is_instance_valid(c) and (c as Control).is_visible_in_tree() and (c as Control).size.x > 0.0)


static func _first(entries: Array) -> Control:
	var best: Control = null
	for c: Control in entries:
		if best == null or c.global_position.y < best.global_position.y - 1.0 \
				or (absf(c.global_position.y - best.global_position.y) <= 1.0 and c.global_position.x < best.global_position.x):
			best = c
	return best
