class_name BorderWords
extends CanvasLayer
## Client: a few words over the picture while one is lost in the fog past the border of the map: this is no place for you.
## They come slowly, stay as long as one stays out there and go on the way back. The text is PlanetDef.border_words_of().

## Over the world, under the HUD, like PlanetTitle.
const LAYER := 0
## Where they stand, as a share of the screen's height.
const TOP := 0.3
## Metres past the border: they come from the first on and go below the second, so they do not flicker on the line.
const COME_AT := 10.0
const GO_AT := 4.0
## Seconds to come and to go.
const COME := 2.5
const GO := 1.2

var words: Label
var _world: World
var _out := false
var _shown := 0.0


func _init(world: World = null) -> void:
	name = "BorderWords"
	layer = LAYER
	visible = false
	_world = world
	words = HudStyle.caption(60)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_color_override("font_outline_color", Color(UiStyle.ink, 0.6))
	words.add_theme_constant_override("outline_size", 8)
	words.anchor_right = 1.0
	words.anchor_top = TOP
	words.anchor_bottom = TOP
	add_child(words)


## Every frame: `outside` is how far past the border the player is, metres.
func follow(outside: float, delta: float) -> void:
	if not _out and outside >= COME_AT:
		_out = true
		# On a quick return the words still fading stay the same ones.
		if _shown <= 0.0:
			words.text = _text()
	elif _out and outside < GO_AT:
		_out = false
	_shown = move_toward(_shown, 1.0 if _out else 0.0, delta / (COME if _out else GO))
	visible = _shown > 0.0 and words.text != ""
	words.modulate.a = smoothstep(0.0, 1.0, _shown)


func _text() -> String:
	var ctx := {"world": _world, "planet": PlanetDef.current.id if PlanetDef.current else "",
		"text": PlanetDef.border_words_of(PlanetDef.current), "cancel": false}
	Hooks.emit("border.words", ctx)
	return "" if ctx.cancel else str(ctx.text).to_upper()
