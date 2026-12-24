class_name PlanetTitle
extends CanvasLayer
## Client: the name of the planet and a line about it, over the picture as the loading screen goes: on entering a match
## and on every further level. It goes by itself. The texts are PlanetDef's; one without a name is not announced.
## It runs on real time, like the loading screen.

## Over the world, under the HUD and everything else.
const LAYER := 0
## Where the name stands, as a share of the screen's height.
const TOP := 0.19
## On a low canvas, higher: the captions of sounds and the newcomer's lines come up from below.
const TOP_LOW := 0.12
## Seconds: when the name begins to come, when the line under it does, how long either takes, when all of it begins to
## go and how long that takes. The loading screen is gone after about 0.75.
const NAME_AT := 0.7
const LINE_AT := 1.7
const COME := 1.1
const GO_AT := 6.2
const GO := 1.3
## The stroke between them, pixels.
const STROKE := Vector2(300.0, 5.0)
## The name is no wider than the screen less this on either side, where the HUD's corners are; never smaller than
## SMALLEST.
const CORNER := 210.0
const SMALLEST := 48

var stage_line: Label
var title: Label
var line: Label
var _box: VBoxContainer
var _rule: InkRule
var _at := 0
var _time := 0.0
var _size := 0


## Announces the planet of the level just built. Null if it has no name, or a mod does it its own way.
static func announce(world: World) -> PlanetTitle:
	var ctx := {"world": world, "planet": PlanetDef.current.id if PlanetDef.current else "",
		"title": PlanetDef.title_of(PlanetDef.current), "line": PlanetDef.line_of(PlanetDef.current),
		"stage_line": JourneyLabel.text_of(world.level_info()), "cancel": false}
	Hooks.emit("planet.title", ctx)
	if ctx.cancel or str(ctx.title) == "":
		return null
	var out := PlanetTitle.new()
	out.stage_line.text = str(ctx.stage_line).to_upper()
	out.stage_line.visible = out.stage_line.text != ""
	out.title.text = str(ctx.title).to_upper()
	out.line.text = str(ctx.line)
	world.add_child(out)
	return out


func _init() -> void:
	name = "PlanetTitle"
	layer = LAYER
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 6)
	_box.anchor_right = 1.0
	_box.anchor_top = TOP
	_box.anchor_bottom = TOP
	add_child(_box)
	stage_line = _edged(HudStyle.caption(24, Color(UiStyle.bone, 0.75)), 6)
	_box.add_child(stage_line)
	title = _edged(HudStyle.caption(92), 10)
	_box.add_child(title)
	_rule = InkRule.new()
	_rule.custom_minimum_size = STROKE
	_rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_box.add_child(_rule)
	line = _edged(HudStyle.label(24, 400, Color(UiStyle.bone, 0.9)), 6)
	_box.add_child(line)
	_at = Time.get_ticks_usec()
	advance(0.0)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	advance((now - _at) / 1e6)
	_at = now


## Where the words stand on the screen, for what is drawn over them to keep clear of.
func area() -> Rect2:
	var wide := title.get_theme_font("font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		title.get_theme_font_size("font_size")).x
	var box := _box.get_global_rect()
	return Rect2(box.get_center().x - wide * 0.5, box.position.y, wide, box.size.y)


## Moves everything on by `delta` real seconds.
func advance(delta: float) -> void:
	_time += delta
	_fit()
	stage_line.modulate.a = _come(NAME_AT)
	title.modulate.a = _come(NAME_AT)
	_rule.modulate.a = _come((NAME_AT + LINE_AT) * 0.5)
	line.modulate.a = _come(LINE_AT)
	_box.modulate.a = 1.0 - smoothstep(GO_AT, GO_AT + GO, _time)
	if _time >= GO_AT + GO:
		queue_free()


## A long name on a small screen is set smaller, so that no corner of the HUD lies over it.
func _fit() -> void:
	if not title.is_inside_tree():
		return
	if _size == 0:
		_size = title.get_theme_font_size("font_size")
	var wide := title.get_theme_font("font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size).x
	var screen := title.get_viewport_rect().size
	_box.anchor_top = TOP_LOW if screen.y < 560.0 else TOP
	_box.anchor_bottom = _box.anchor_top
	var room := screen.x - 2.0 * CORNER
	var size := _size if wide <= room else maxi(SMALLEST, int(_size * room / wide))
	if size != title.get_theme_font_size("font_size"):
		title.add_theme_font_size_override("font_size", size)


func _come(from: float) -> float:
	return smoothstep(from, from + COME, _time)


## Centred, with an edge of ink: it stands on no slab, before any sky.
static func _edged(label: Label, width: int) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_outline_color", Color(UiStyle.ink, 0.6))
	label.add_theme_constant_override("outline_size", width)
	return label
