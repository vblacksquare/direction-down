class_name EvacuationMarker
extends Control
## HUD: where the ship waits, when that is not where the fight was (Evacuation rule "at"): a mark over the landing zone
## with its distance, kept at the screen's edge with an arrow its way while it is off the screen or behind. Whoever has
## never been here knows where to run. Gone once one stands in the zone.

const RADIUS := 11.0
## How far from the screen's edge the mark stops, clear of the corner panels and of the countdown.
const EDGE := 130.0
## Over the ground of the zone, metres.
const OVER := 3.0

var hud: Hud


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


## The point of the world the mark stands over, or null while there is none to show.
func shown() -> Variant:
	var world := hud.world if hud else null
	if world == null or world.evacuation_view == null or world.loading_level or hud.sheet_shown():
		return null
	var at: Variant = world.evacuation_view.dock(world.view_player())
	return null if at == null else (at as Vector3) + Vector3.UP * OVER


func _draw() -> void:
	var at: Variant = shown()
	var camera := get_viewport().get_camera_3d()
	if at == null or camera == null:
		return
	var spot := PingView.place(camera, at, size, EDGE)
	var point: Vector2 = spot.point
	PingView.draw_icon(self, point, "ring", Palette.PLAYER_NEON, RADIUS)
	var viewer := hud.world.view_player()
	var metres := Describe.t("PING_METRES") % roundi(viewer.position.distance_to(at))
	if spot.off:
		var way: Vector2 = spot.way
		var side := way.orthogonal() * 7.0
		var base := point + way * (RADIUS + 5.0)
		draw_colored_polygon(PackedVector2Array([point + way * (RADIUS + 16.0), base + side, base - side]),
			Palette.PLAYER_NEON)
		# Towards the middle, so the text stays on the screen.
		_text(point - way * 30.0, metres, 15, UiStyle.bone)
		return
	_text(point - Vector2(0.0, RADIUS + 14.0), Describe.t("HUD_DOCK"), 17, Palette.PLAYER_NEON)
	_text(point + Vector2(0.0, RADIUS + 14.0), metres, 15, UiStyle.bone)


## A line centred on `at`, with an edge of ink.
func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	var font := HudStyle.display()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var from := at + Vector2(-width * 0.5, font_size * 0.35)
	draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(UiStyle.ink, 0.9))
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
