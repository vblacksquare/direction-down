class_name HudStyle
## Look of the in-game HUD: a narrow font, colours, labels and item/ability icons.

const HP := Ink.BONE
## Below this share of health the bar and the number turn to blood.
const LOW_HP := 0.3
## Health just lost, still shown for a moment behind the bar.
const HP_TRAIL := Color(Ink.BLOOD, 0.85)
const BARRIER := Ink.SPIRIT
const MANA := Ink.SPIRIT
const GOLD := Color("#e8c56a")
const TRACK := Color(Ink.BONE, 0.16)
const DIM := Color(Ink.BONE, 0.6)

## Fonts shipped with the game, if any, else a narrow system font, else Godot's default.
const FONT_FILES := {
	400: "res://assets/fonts/FiraSansCondensed-Regular.ttf",
	600: "res://assets/fonts/FiraSansCondensed-SemiBold.ttf",
	700: "res://assets/fonts/FiraSansCondensed-Bold.ttf",
}
## Sofia Sans Extra Condensed, a variable font: display() takes its heaviest weight.
const DISPLAY_FILE := "res://assets/fonts/SofiaSansExtraCondensed-Italic.ttf"
const SYSTEM_FONTS: PackedStringArray = [
	"Fira Sans Condensed", "Roboto Condensed", "Avenir Next Condensed", "Arial Narrow", "Liberation Sans Narrow",
]

static var _fonts: Dictionary = {}
static var _display: FontVariation
static var _icons: Dictionary = {}


static func font(weight: int = 400) -> Font:
	if _fonts.has(weight):
		return _fonts[weight]
	var f: Font
	var file: String = FONT_FILES.get(weight, FONT_FILES[400])
	if ResourceLoader.exists(file):
		f = load(file)
	else:
		var sf := SystemFont.new()
		sf.font_names = SYSTEM_FONTS
		sf.font_weight = weight
		sf.font_stretch = 75
		f = sf
	_fonts[weight] = f
	return f


## The face of headings, buttons and numbers: heavy, narrow, leaning forward. Digits are equally wide, so
## timers don't shake. Running text stays in font().
static func display() -> Font:
	if _display == null:
		var ts := TextServerManager.get_primary_interface()
		_display = FontVariation.new()
		_display.base_font = load(DISPLAY_FILE)
		_display.variation_opentype = {ts.name_to_tag("wght"): 900}
		_display.opentype_features = {ts.name_to_tag("tnum"): 1}
	return _display


## A HUD label: narrow font and a soft shadow instead of a hard outline.
static func label(size: int, weight: int = 400, color: Color = Ink.BONE) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	shadow(l)
	return l


static func shadow(c: Control) -> void:
	c.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	c.add_theme_constant_override("shadow_offset_x", 0)
	c.add_theme_constant_override("shadow_offset_y", 1)
	c.add_theme_constant_override("shadow_outline_size", 4)


## A label in the display face. Set the text with .to_upper().
static func caption(size: int, color: Color = Ink.BONE) -> Label:
	var l := label(size, 700, color)
	l.add_theme_font_override("font", display())
	return l


## The icon of an item or ability: icons/<id>.svg (or .png) in the folder of the mod that adds it.
## Drawn white, so the HUD can tint it. Null when the mod has none.
static func icon(mod_id: String, id: String) -> Texture2D:
	var key := mod_id + "/" + id
	if _icons.has(key):
		return _icons[key]
	var tex: Texture2D = null
	var base := "res://mods/%s/icons/%s" % [mod_id, id]
	var svg := base + ".svg"
	if FileAccess.file_exists(svg):
		# Rasterised here at twice the drawn size, so it stays sharp.
		var img := Image.new()
		if img.load_svg_from_string(FileAccess.get_file_as_string(svg), 2.5) == OK:
			tex = ImageTexture.create_from_image(img)
	if tex == null:
		for ext in [".svg", ".png"]:
			if ResourceLoader.exists(base + ext):
				tex = load(base + ext)
				break
	# A .pck packed by tools/pack_mod.gd has the png itself, not Godot's import of it.
	var png := base + ".png"
	if tex == null and FileAccess.file_exists(png):
		var img := Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(png)) == OK:
			tex = ImageTexture.create_from_image(img)
	_icons[key] = tex
	return tex


## Two letters for an item or ability without an icon: the first letters of its first two words.
static func monogram(name: String) -> String:
	var words := name.strip_edges().split(" ", false)
	var m := ""
	for w in words.slice(0, 2):
		m += w.substr(0, 1)
	return m.to_upper()
