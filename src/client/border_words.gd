class_name BorderWords
extends CanvasLayer
## Client: a few words over the picture while one is lost in the fog past the border of the map: this is no place for you.
## They come slowly, stay as long as one stays out there and go on the way back. The text is PlanetDef.border_words_of().
## Near a map object with words of its own (MapObjectDef.words) those stand there instead, inside the map as well.

## Over the world, under the HUD, like PlanetTitle.
const LAYER := 0
## Where they stand, as a share of the screen's height.
const TOP := 0.3
## Metres past the border: they come from the first on and go below the second, so they do not flicker on the line.
const COME_AT := 10.0
const GO_AT := 4.0
## So many metres farther than they come the words of an object go.
const LINGER := 5.0
const FOG := "fog"
## Seconds to come and to go.
const COME := 2.5
const GO := 1.2

var words: Label
var _world: World
var _out := false
var _shown := 0.0
## Whose words they are: FOG, or what the object says.
var _from := ""
## The id of the object one is near, -1 for none.
var _speaker := -1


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


## Every frame: `outside` is how far past the border the player is, metres, `at` where.
func follow(outside: float, delta: float, at: Vector3 = Vector3.INF) -> void:
	_out = outside >= (GO_AT if _out else COME_AT)
	var said := _said_at(at)
	# Near an object with words the fog is silent, even while the object is.
	var from := said if _speaker >= 0 else FOG if _out else ""
	# On a quick return the words still fading stay the same ones; others wait until they are gone.
	if _shown <= 0.0 and from != "":
		_from = from
		words.text = said.to_upper() if _speaker >= 0 else _text()
	var stay := from != "" and from == _from
	_shown = move_toward(_shown, 1.0 if stay else 0.0, delta / (COME if stay else GO))
	visible = _shown > 0.0 and words.text != ""
	words.modulate.a = smoothstep(0.0, 1.0, _shown)


## What the object near `at` has to say, "" for nothing; `_speaker` is whose word it is.
func _said_at(at: Vector3) -> String:
	var was := _speaker
	_speaker = -1
	if _world == null or _world.objects == null:
		return ""
	for object: Dictionary in _world.objects.list.values():
		var def := MapObjects.def_of(object)
		if def == null or not def.words.is_valid():
			continue
		if at.distance_to(object.pos) > def.words_reach + (LINGER if int(object.id) == was else 0.0):
			continue
		_speaker = int(object.id)
		return str(def.words.call(_world, object))
	return ""


func _text() -> String:
	var ctx := {"world": _world, "planet": PlanetDef.current.id if PlanetDef.current else "",
		"text": PlanetDef.border_words_of(PlanetDef.current), "cancel": false}
	Hooks.emit("border.words", ctx)
	return "" if ctx.cancel else str(ctx.text).to_upper()
