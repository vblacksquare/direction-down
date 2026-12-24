class_name HitMarker
extends Control
## The mark round the crosshair when the local player's hit lands, in strokes of ink: four short bone ones
## for a hit, longer and thicker gold ones that snap in for a crit, long ghostly ones closed by a diamond for a
## kill (red is for danger to the player). A stronger mark is not replaced by a weaker one while it shows. Switched by the "hit_marker" setting.

## In order of strength.
enum Kind { NONE, HIT, CRIT, KILL }

## Seconds each kind stays.
const TIME := [0.0, 0.16, 0.28, 0.45]
## Per kind: how far from the middle a stroke starts and ends, and its width at the far end, pixels.
const SHAPE := [[0.0, 0.0, 0.0], [8.0, 16.0, 3.0], [9.0, 22.0, 5.5], [9.0, 24.0, 5.5]]
## Half the diagonal of a kill's diamond, pixels.
const DIAMOND := 17.0

var kind := Kind.NONE
var _left := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_mark(mark: Kind) -> void:
	if not Settings.values.hit_marker or mark < kind:
		return
	kind = mark
	_left = TIME[mark]
	queue_redraw()


func _process(delta: float) -> void:
	if kind == Kind.NONE:
		return
	_left -= delta
	if _left <= 0.0:
		kind = Kind.NONE
	queue_redraw()


func _draw() -> void:
	if kind == Kind.NONE:
		return
	var age: float = 1.0 - _left / TIME[kind]
	var color: Color = [UiStyle.bone, UiStyle.bone, UiStyle.gold, UiStyle.spirit][kind]
	color.a = clampf((1.0 - age) / 0.4, 0.0, 1.0)
	var ink := Color(UiStyle.ink, color.a * 0.8)
	# Crits and kills start larger and settle.
	var pop := 1.0 if kind == Kind.HIT else 1.0 + 0.4 * maxf(1.0 - age * 4.0, 0.0)
	var shape: Array = SHAPE[kind]
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var d := corner.normalized()
		var side := d.orthogonal()
		var from: Vector2 = d * shape[0] * pop
		var to: Vector2 = d * shape[1] * pop
		var half: float = shape[2] * 0.5
		var stroke := PackedVector2Array([from + side * 0.5, to + side * half, to - side * half, from - side * 0.5])
		draw_polyline(stroke + PackedVector2Array([stroke[0]]), ink, 3.0, true)
		draw_colored_polygon(stroke, color)
	if kind == Kind.KILL:
		var r := DIAMOND * pop
		var diamond := PackedVector2Array([Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0), Vector2(0, -r)])
		draw_polyline(diamond, ink, 4.0, true)
		draw_polyline(diamond, color, 2.0, true)
