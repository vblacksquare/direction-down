class_name MenuIcon
extends Control
## A small ink picture for a tile of the main menu, drawn as polygons on a grid of 24, so it stays sharp at any
## size. An unknown name draws nothing: a mod's own tile can do without.

const GRID := 24.0
## What a shape is painted with: bone, the ghostly accent, the shade behind, ink cut out of bone.
enum { BONE, SPIRIT, SHADE, CUT }

var id := "":
	set(value):
		id = value
		queue_redraw()


func _init(p_id: String = "") -> void:
	id = p_id
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var side := minf(size.x, size.y)
	var at := Transform2D(0.0, Vector2.ONE * (side / GRID), 0.0, (size - Vector2.ONE * side) * 0.5)
	for part: Array in _parts(id):
		var points: PackedVector2Array = at * PackedVector2Array(part[1])
		var color := _color(part[0])
		draw_colored_polygon(points, color)
		points.append(points[0])
		draw_polyline(points, color, 0.75, true)


static func _color(tone: int) -> Color:
	match tone:
		SPIRIT:
			return UiStyle.spirit
		SHADE:
			return Color(UiStyle.bone, 0.38)
		CUT:
			return UiStyle.ink
	return UiStyle.bone


## By the button's name: [[tone, points], ...], the last on top.
static func _parts(name_of: String) -> Array:
	var parts: Array = []
	match name_of:
		"Items":  # two cards
			parts = [[SHADE, [Vector2(10, 1), Vector2(22, 4), Vector2(19, 18), Vector2(14, 17)]],
				[BONE, [Vector2(4, 5), Vector2(15, 4), Vector2(16.5, 22), Vector2(5, 23)]],
				[CUT, [Vector2(10, 9), Vector2(13.5, 13.5), Vector2(10.5, 18.5), Vector2(7, 14)]]]
		"Stats":  # three rising bars
			parts = [[SHADE, [Vector2(3, 14), Vector2(8, 13), Vector2(7.5, 22), Vector2(2, 22)]],
				[BONE, [Vector2(10, 9), Vector2(15, 8), Vector2(14.5, 22), Vector2(9, 22)]],
				[SPIRIT, [Vector2(17.5, 3), Vector2(22.5, 2), Vector2(21.5, 22), Vector2(16, 22)]]]
		"Achievements":
			parts = [[BONE, _star(Vector2(12, 12.8), 11.5, 5.0, 5, -0.08)],
				[CUT, _star(Vector2(12, 13), 3.6, 1.6, 5, 0.55)]]
		"Journal":  # an open book
			parts = [[BONE, [Vector2(1.5, 5), Vector2(11, 3), Vector2(11.3, 20), Vector2(2, 21.5)]],
				[BONE, [Vector2(12.7, 3), Vector2(22.5, 4.5), Vector2(22, 21), Vector2(12.9, 20)]],
				[CUT, [Vector2(3.8, 8.5), Vector2(9, 7.6), Vector2(9, 9.2), Vector2(3.9, 10.1)]],
				[CUT, [Vector2(3.9, 12.5), Vector2(9, 11.6), Vector2(9, 13.2), Vector2(4, 14.1)]],
				[CUT, [Vector2(15, 7.6), Vector2(20.2, 8.5), Vector2(20.1, 10.1), Vector2(15, 9.2)]],
				[CUT, [Vector2(15, 11.6), Vector2(20.1, 12.5), Vector2(20, 14.1), Vector2(15, 13.2)]]]
		"Mods":  # blocks, one of them new
			parts = [[BONE, [Vector2(2.5, 12.5), Vector2(11, 12), Vector2(11, 21), Vector2(3, 21.5)]],
				[SHADE, [Vector2(12.5, 12), Vector2(21, 12.5), Vector2(20.5, 21.5), Vector2(12.5, 21)]],
				[SPIRIT, [Vector2(10, 0.5), Vector2(19, 3), Vector2(16.5, 11), Vector2(7.5, 8.5)]]]
		"Settings":
			parts = [[BONE, _gear(Vector2(12, 12), 11.0, 8.2, 8)], [CUT, _star(Vector2(12, 12), 4.4, 4.0, 5, 0.3)]]
		"Intro":
			parts = [[BONE, [Vector2(5, 2.5), Vector2(22, 11.5), Vector2(21.5, 13.5), Vector2(6, 22)]]]
		"Quit":  # a door and the way out
			parts = [[SHADE, [Vector2(3, 2), Vector2(14.5, 2.5), Vector2(14.5, 7), Vector2(12, 7), Vector2(12, 4.8),
					Vector2(5.8, 4.6), Vector2(5.8, 19.4), Vector2(12, 19.2), Vector2(12, 17), Vector2(14.5, 17),
					Vector2(14.5, 21.5), Vector2(3, 22)]],
				[BONE, [Vector2(9, 10.3), Vector2(16, 10.2), Vector2(16, 6.5), Vector2(23, 12), Vector2(16, 17.5),
					Vector2(16, 13.8), Vector2(9, 13.7)]]]
	return parts


static func _star(middle: Vector2, outer: float, inner: float, points: int, turn: float) -> Array:
	var out: Array = []
	for i in points * 2:
		var reach := outer if i % 2 == 0 else inner
		out.append(middle + Vector2.UP.rotated(turn + PI * i / points) * reach)
	return out


static func _gear(middle: Vector2, outer: float, inner: float, teeth: int) -> Array:
	var out: Array = []
	for i in teeth:
		var a := TAU * i / teeth
		var step := TAU / teeth
		for k: Array in [[-0.3, inner], [-0.18, outer], [0.18, outer], [0.3, inner]]:
			out.append(middle + Vector2.UP.rotated(a + step * float(k[0])) * float(k[1]))
	return out
