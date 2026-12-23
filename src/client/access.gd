class_name Access
## Accessibility, as the settings have it: the danger colour, palettes for colour blindness, the shapes that tell
## what a colour tells, and the ready-made sets of settings (presets). Client only; a server changes nothing by it.

## Settings.colorblind.
enum { NONE, PROTAN, DEUTAN, TRITAN }
## The key of each kind in a definition's "blind_colors".
const KINDS: PackedStringArray = ["", "protan", "deutan", "tritan"]
## Settings.danger_color past 0: the game's own (which moves to orange for red-green blindness).
const DANGER_CHOICES: Array[Color] = [Color("#ff9f1c"), Color("#ffd60a"), Color("#ff2ec4"), Color("#38d6ff"),
	Color("#ffffff")]
## Settings.crosshair_color past 0: the interface's bone.
const CROSSHAIR_CHOICES: Array[Color] = [Color("#ffffff"), Color("#5cff6b"), Color("#ffe94a"), Color("#38e8ff"),
	Color("#ff4fd8")]
## Colours that tell players apart, per kind of colour blindness. Never the only cue: a number or a name goes with it.
const PLAYERS := [
	["#7ec4ff", "#f0b860", "#96d6a0", "#e88ca0", "#b69ef0", "#e2d6aa", "#68d0c8", "#f08468"],
	["#56b4e9", "#e69f00", "#f0e442", "#0072b2", "#ffffff", "#cc79a7", "#9fd8ff", "#a88400"],
	["#56b4e9", "#e69f00", "#f0e442", "#0072b2", "#ffffff", "#cc79a7", "#9fd8ff", "#a88400"],
	["#ff6f61", "#2ec4a6", "#ffffff", "#ff9bd0", "#8a8f98", "#b5413a", "#a6f0e0", "#d96ca8"],
]
## Shapes of the marks, for rarities and whatever else colour tells.
const MARKS: PackedStringArray = ["circle", "triangle", "diamond", "star", "square", "hexagon", "cross"]
## Ready sets of settings, by the id: name_key and values. Mods add theirs with api.access_preset.
## See flash().
const FAINT := 0.15

const PRESETS := {
	"large": {"name_key": "PRESET_LARGE", "values": {"ui_scale": 1.25, "text_scale": 1.25, "crosshair_size": 1.5,
		"crosshair_outline": 2.0}},
	"sight": {"name_key": "PRESET_SIGHT", "values": {"crosshair_color": 3, "crosshair_outline": 2.0,
		"enemy_outline": true, "pickup_outline": true}},
	"red_green": {"name_key": "PRESET_RED_GREEN", "values": {"colorblind": DEUTAN, "color_marks": true}},
	"blue_yellow": {"name_key": "PRESET_BLUE_YELLOW", "values": {"colorblind": TRITAN, "color_marks": true}},
	"hearing": {"name_key": "PRESET_HEARING", "values": {"subtitles": true}},
	"calm": {"name_key": "PRESET_CALM", "values": {"calm": true}},
	"motor": {"name_key": "PRESET_MOTOR", "values": {"toggle_sprint": true, "toggle_crouch": true,
		"toggle_aim": true, "toggle_sheet": true, "toggle_wheel": true, "pad_aim_assist": 0.8}},
}


## The danger colour: the chosen one, else `normal`.
static func danger(normal: Color) -> Color:
	var chosen := int(Settings.values.danger_color)
	if chosen > 0:
		return DANGER_CHOICES[chosen - 1]
	var kind := int(Settings.values.colorblind)
	return DANGER_CHOICES[0] if kind == PROTAN or kind == DEUTAN else normal


## `normal`, or what `blind_colors` ("protan", "deutan", "tritan" -> Color) has for the chosen kind.
static func color(normal: Color, blind_colors: Dictionary) -> Color:
	return blind_colors.get(KINDS[int(Settings.values.colorblind)], normal)


## The colour of the `index`th player.
static func player_color(index: int) -> Color:
	var list: Array = PLAYERS[int(Settings.values.colorblind)]
	return Color(list[posmod(index, list.size())])


static func crosshair_color(normal: Color) -> Color:
	var chosen := int(Settings.values.crosshair_color)
	return normal if chosen == 0 else CROSSHAIR_CHOICES[chosen - 1]


## Whether shapes go with the colours.
static func marks() -> bool:
	return bool(Settings.values.color_marks)


## The corners of a mark of `shape` (MARKS) with radius `r` round `at`.
static func mark_points(shape: String, at: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var corners := 12
	var turn := -PI * 0.5
	match shape:
		"triangle":
			corners = 3
			r *= 1.2
		"diamond":
			corners = 4
			r *= 1.15
		"square":
			corners = 4
			turn = -PI * 0.25
			r *= 1.1
		"hexagon":
			corners = 6
		"star":
			for i in 10:
				out.append(at + Vector2.from_angle(turn + i * PI / 5.0) * (r * 1.35 if i % 2 == 0 else r * 0.55))
			return out
		"cross":
			var a := r * 0.4
			for p: Vector2 in [Vector2(-a, -r), Vector2(a, -r), Vector2(a, -a), Vector2(r, -a), Vector2(r, a),
					Vector2(a, a), Vector2(a, r), Vector2(-a, r), Vector2(-a, a), Vector2(-r, a), Vector2(-r, -a),
					Vector2(-a, -a)]:
				out.append(at + p)
			return out
	for i in corners:
		out.append(at + Vector2.from_angle(turn + i * TAU / corners) * r)
	return out


## Draws a mark with a dark edge, so it reads on any picture.
static func draw_mark(on: CanvasItem, at: Vector2, r: float, shape: String, fill: Color) -> void:
	on.draw_colored_polygon(mark_points(shape, at, r + 1.5), Color(UiStyle.ink, fill.a))
	on.draw_colored_polygon(mark_points(shape, at, r), fill)


## Every preset, the game's and the mods': id -> {"name_key", "values"}.
static func presets() -> Dictionary:
	var out := PRESETS.duplicate()
	out.merge(Content.access_presets, true)
	return out


static func preset_on(id: String) -> bool:
	var values: Dictionary = presets()[id].values
	for name: String in values:
		if Settings.values.has(name) and Settings.values[name] != Settings.clean(name, values[name]):
			return false
	return true


## Turns a preset on, or its settings back to their defaults.
static func set_preset(id: String, on: bool) -> void:
	var values: Dictionary = presets()[id].values
	for name: String in values:
		if Settings.values.has(name):
			Settings.set_value(name, values[name] if on else Settings.SCHEMA[name][1])


## How bright a sudden light is: whole, or a faint trace when flashes are off. Lamps of effects and whatever else
## blinks (a mod's too) multiply by it.
static func flash() -> float:
	return 1.0 if Settings.values.flashes else FAINT


## The colours that follow the settings, anew. What is drawn once (icons of the HUD) is made again.
static func apply_colors() -> void:
	Palette.DANGER = danger(Palette.DANGER_NORMAL)
	UiStyle.refresh()
	Gamepad.revision += 1
