class_name EvacuationMarker
extends Control
## HUD: where the ship waits, when that is not where the fight was (Evacuation rule "at"): a mark over the landing zone,
## kept at the screen's edge with an arrow its way while it is off the screen, and at the left or the right one while it
## is behind (place). Whoever has never been here knows where to run. Gone once one stands in the zone. Its distance is
## told where the countdown's bar does not tell it already.

const RADIUS := 11.0
## How far from the screen's edge the mark stops, clear of the corner panels and of the countdown.
const EDGE := 130.0
## How far down a side of the screen the mark of a place behind stands, as shares of the height: on the left under the
## list of the group, on the right between the minimap and the choice of a level.
const LEFT_AT := 0.6
const RIGHT_AT := 0.48
## A place ahead that the pitch has put over or under the screen: how far from the top or the bottom its mark stands,
## and between which shares of the width, clear of the countdown, the minimap, the choice of a level and the bars.
const BAND := 170.0
const BAND_FROM := 0.25
const BAND_TO := 0.6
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


## Where on a screen of `screen` size the mark of `at` stands, as PingView.place says it, but for a place behind: that
## one is at the left or the right edge, on the side of the shorter turn to it, whatever the pitch. At the top or the
## bottom middle it would read as something ahead, to be run to.
static func place(camera: Camera3D, at: Vector3, screen: Vector2) -> Dictionary:
	var ahead := -camera.global_basis.z
	var to := at - camera.global_position
	if Vector2(ahead.x, ahead.z).dot(Vector2(to.x, to.z)) >= 0.0 and not camera.is_position_behind(at):
		var spot := PingView.place(camera, at, screen, EDGE)
		var y: float = spot.point.y
		if not spot.off or (y > EDGE + 1.0 and y < screen.y - EDGE - 1.0):
			return spot
		var up := y < screen.y * 0.5
		return {"point": Vector2(clampf(spot.point.x, screen.x * BAND_FROM, screen.x * BAND_TO),
			BAND if up else screen.y - BAND), "off": true, "way": Vector2.UP if up else Vector2.DOWN}
	var right := camera.global_basis.x.dot(to) >= 0.0
	return {"point": Vector2(screen.x - EDGE, screen.y * RIGHT_AT) if right else Vector2(EDGE, screen.y * LEFT_AT),
		"off": true, "way": Vector2.RIGHT if right else Vector2.LEFT}


func _draw() -> void:
	var at: Variant = shown()
	var camera := get_viewport().get_camera_3d()
	if at == null or camera == null:
		return
	var spot := place(camera, at, size)
	var point: Vector2 = spot.point
	PingView.draw_icon(self, point, "ring", Palette.PLAYER_NEON, RADIUS)
	var viewer := hud.world.view_player()
	var view := hud.world.evacuation_view
	# The bar of a countdown without a gun says how far, once it runs: once is enough.
	var told: bool = view.gunless() and view.state.stage == "leaving"
	var metres := "" if told else Describe.t("PING_METRES") % roundi(viewer.position.distance_to(at))
	if spot.off:
		var way: Vector2 = spot.way
		var side := way.orthogonal() * 7.0
		var base := point + way * (RADIUS + 5.0)
		draw_colored_polygon(PackedVector2Array([point + way * (RADIUS + 16.0), base + side, base - side]),
			Palette.PLAYER_NEON)
	# Over an arrow that points up, the name goes under the mark, and the distance under the name.
	var under: bool = spot.off and spot.way == Vector2.UP
	_text(point + Vector2(0.0, (RADIUS + 14.0) * (1.0 if under else -1.0)), Describe.t("HUD_DOCK"), 17, Palette.PLAYER_NEON)
	if metres != "":
		_text(point + Vector2(0.0, RADIUS + 14.0 + (20.0 if under else 0.0)), metres, 15, UiStyle.bone)


## A line centred on `at`, with an edge of ink.
func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	var font := HudStyle.display()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var from := at + Vector2(-width * 0.5, font_size * 0.35)
	draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(UiStyle.ink, 0.9))
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
