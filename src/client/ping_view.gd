class_name PingView
extends Control
## HUD: the marks of the group (Pings) over the world. Each is seen through walls with its distance; one that is
## off the screen or behind waits at the edge with an arrow its way. The minimap draws them too.

## Pixels from the screen's edge a mark that is off it stays.
const EDGE := 46.0
const RADIUS := 9.0
## A new mark comes in this much bigger and settles.
const POP := 1.7
const POP_TIME := 0.25

var hud: Hud
## Mark id -> seconds it has been on screen.
var _age: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	var pings := _pings()
	if pings == null:
		return
	for id: int in pings.list:
		_age[id] = float(_age.get(id, 0.0)) + delta
	for id: int in _age.keys():
		if not pings.list.has(id):
			_age.erase(id)
	queue_redraw()


func _pings() -> Pings:
	var world := hud.world if hud else null
	return world.pings if world else null


## Where on a screen of `screen` size a point of the world is: {"point", "off" (kept at the edge), "way" (from
## the middle towards it, when off)}.
static func place(camera: Camera3D, at: Vector3, screen: Vector2, margin: float = EDGE) -> Dictionary:
	var inner := Rect2(Vector2(margin, margin), screen - Vector2(margin, margin) * 2.0)
	if not camera.is_position_behind(at):
		var point := camera.unproject_position(at)
		if inner.has_point(point):
			return {"point": point, "off": false, "way": Vector2.ZERO}
	var local := camera.global_transform.affine_inverse() * at
	return {"point": at_edge(Vector2(local.x, -local.y), inner), "off": true, "way": edge_way(Vector2(local.x, -local.y))}


static func edge_way(way: Vector2) -> Vector2:
	return Vector2.DOWN if way.length_squared() < 0.0001 else way.normalized()


## The point of the border of `inner` that lies from its middle towards `way`.
static func at_edge(way: Vector2, inner: Rect2) -> Vector2:
	var d := edge_way(way)
	var half := inner.size * 0.5
	var k := minf(half.x / maxf(absf(d.x), 0.001), half.y / maxf(absf(d.y), 0.001))
	return inner.get_center() + d * k


func _draw() -> void:
	var pings := _pings()
	if pings == null or pings.list.is_empty() or hud.world.run_over or hud.world.loading_level or hud.sheet_shown():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var font := HudStyle.display()
	var viewer := hud.world.view_player()
	for m: Dictionary in pings.list.values():
		var at := pings.position_of(m)
		var spot := place(camera, at, size)
		var point: Vector2 = spot.point
		var color := Pings.color_of(m)
		var def: PingDef = Content.ping_kinds.get(m.kind)
		var grow := lerpf(POP, 1.0, clampf(float(_age.get(m.id, 0.0)) / POP_TIME, 0.0, 1.0))
		draw_icon(self, point, def.icon if def else "diamond", color, RADIUS * grow)
		# Who marked it, by shape beside colour.
		if Access.marks() and int(m.get("color", -1)) >= 0:
			Access.draw_mark(self, point + Vector2(RADIUS + 5.0, -RADIUS - 1.0), 4.5, player_shape(int(m.color)), color)
		var metres := Describe.t("PING_METRES") % roundi(viewer.position.distance_to(at)) if viewer else ""
		if spot.off:
			_arrow(point, spot.way, color)
			# Towards the middle, so the text stays on the screen.
			_text(font, point - (spot.way as Vector2) * 26.0, metres, 14, UiStyle.bone)
			continue
		_text(font, point + Vector2(0.0, RADIUS + 14.0), metres, 14, UiStyle.bone)
		var line := pings.label_of(m)
		if m.name != "":
			line = "%s · %s" % [m.name, line] if line != "" else str(m.name)
		_text(font, point - Vector2(0.0, RADIUS + 12.0), line, 16, color)
		if not (m.claims as Array).is_empty():
			_text(font, point + Vector2(0.0, RADIUS + 32.0), Describe.t("PING_MINE") % ", ".join(m.claims), 14, UiStyle.bone)


## The shape that goes with the colour of the player with this index (Pings), for colour-blind eyes.
static func player_shape(index: int) -> String:
	return Access.MARKS[posmod(index, Access.MARKS.size())]


## The marks on the minimap, whose middle is `canvas`'s origin; those further than it reaches wait at its edge.
static func draw_on_minimap(canvas: CanvasItem, world: World, center: Vector2, yaw: float) -> void:
	if world.pings == null:
		return
	for m: Dictionary in world.pings.list.values():
		var at := world.pings.position_of(m)
		var spot := Minimap.at_edge(Minimap.to_map(Vector2(at.x, at.z), center, yaw), 8.0)
		var def: PingDef = Content.ping_kinds.get(m.kind)
		draw_icon(canvas, spot, def.icon if def else "diamond", Pings.color_of(m), 5.0)


## A sign of `shape` with a dark edge, `r` from its middle to its border.
static func draw_icon(canvas: CanvasItem, at: Vector2, shape: String, color: Color, r: float) -> void:
	var edge := Color(0, 0, 0, 0.75)
	match shape:
		"circle":
			canvas.draw_circle(at, r * 0.85 + 2.0, edge, true, -1.0, true)
			canvas.draw_circle(at, r * 0.85, color, true, -1.0, true)
		"ring":
			canvas.draw_arc(at, r * 0.8, 0.0, TAU, 24, edge, r * 0.55 + 3.0, true)
			canvas.draw_arc(at, r * 0.8, 0.0, TAU, 24, color, r * 0.5, true)
		"cross":
			for d: Vector2 in [Vector2(r, r), Vector2(r, -r)]:
				canvas.draw_line(at - d * 0.75, at + d * 0.75, edge, r * 0.6 + 3.0, true)
				canvas.draw_line(at - d * 0.75, at + d * 0.75, color, r * 0.5, true)
		_:
			var points := PackedVector2Array([Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)])
			if shape == "square":
				points = PackedVector2Array([Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(0.8, 0.8), Vector2(-0.8, 0.8)])
			elif shape == "triangle":
				# Pointing down, at what it marks.
				points = PackedVector2Array([Vector2(-1, -0.7), Vector2(1, -0.7), Vector2(0, 1)])
			var outer := PackedVector2Array()
			var inner := PackedVector2Array()
			for v in points:
				outer.append(at + v * (r + 2.5))
				inner.append(at + v * r)
			canvas.draw_colored_polygon(outer, edge)
			canvas.draw_colored_polygon(inner, color)


func _arrow(at: Vector2, way: Vector2, color: Color) -> void:
	var side := way.orthogonal() * 6.0
	var tip := at + way * (RADIUS + 14.0)
	var base := at + way * (RADIUS + 5.0)
	draw_colored_polygon(PackedVector2Array([tip + way * 2.5, base - way + side * 1.4, base - way - side * 1.4]),
		Color(0, 0, 0, 0.75))
	draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), color)


## A line centred on `at`, with an edge of ink.
func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	if text == "":
		return
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var from := at + Vector2(-width * 0.5, font_size * 0.35)
	draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(UiStyle.ink, 0.9))
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
