class_name ObjectivesView
extends Control
## Shows World/Objectives: the list at the right edge (HUD part "objectives") and, over the world, a mark with the
## distance on every one that has a place.

const EDGE := 40.0

var world: World
var rows: VBoxContainer
var _shown := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows = VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 6)
	rows.custom_minimum_size = Vector2(300, 0)


## Writes the list again on the next update: the language changed.
func forget() -> void:
	_shown = ""


## The full-screen layer of the marks; the list is `rows`.
func update() -> void:
	if world == null or world.objectives == null:
		return
	var state := str(world.objectives.list)
	if state != _shown:
		_shown = state
		_rebuild()
	queue_redraw()


func _rebuild() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	for id in world.objectives.sorted():
		var o: Dictionary = world.objectives.list[id]
		var done: bool = o.get("done", false)
		var label := HudStyle.caption(19)
		label.name = id.validate_node_name()
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.text = ("✓ " if done else "") + world.objectives.text_of(id)
		label.modulate = UiStyle.dim if done else o.get("color", UiStyle.bone)
		rows.add_child(label)
		if o.has("progress") and not done:
			var bar := HudWidgets.ThinBar.new(o.get("color", UiStyle.spirit), 6)
			rows.add_child(bar)
			bar.set_ratio(float(o.progress))


func _draw() -> void:
	if world == null or world.objectives == null:
		return
	var camera := get_viewport().get_camera_3d()
	var view := world.view_player()
	if camera == null or view == null:
		return
	var box := get_rect().grow(-EDGE)
	for id: String in world.objectives.list:
		var o: Dictionary = world.objectives.list[id]
		if not o.has("position") or o.get("done", false):
			continue
		var at: Vector3 = o.position + Vector3.UP * 2.0
		var spot := camera.unproject_position(at)
		var behind := camera.is_position_behind(at)
		if behind or not box.has_point(spot):
			# On the edge, toward where it is.
			var way := spot - box.get_center()
			if behind:
				way = -way
			if way.length() < 1.0:
				way = Vector2.DOWN
			var half := box.size * 0.5
			way *= minf(half.x / maxf(absf(way.x), 0.001), half.y / maxf(absf(way.y), 0.001))
			spot = box.get_center() + way
		var color: Color = o.get("color", UiStyle.spirit)
		var diamond := PackedVector2Array([spot + Vector2(0, -9), spot + Vector2(9, 0), spot + Vector2(0, 9),
			spot + Vector2(-9, 0), spot + Vector2(0, -9)])
		draw_polyline(diamond, Color(0, 0, 0, 0.6), 5.0, true)
		draw_polyline(diamond, color, 2.0, true)
		var metres := "%d" % roundi(view.position.distance_to(o.position))
		draw_string_outline(ThemeDB.fallback_font, spot + Vector2(-20, 26), metres, HORIZONTAL_ALIGNMENT_CENTER, 40, 15, 4,
			Color(0, 0, 0, 0.7))
		draw_string(ThemeDB.fallback_font, spot + Vector2(-20, 26), metres, HORIZONTAL_ALIGNMENT_CENTER, 40, 15, color)
