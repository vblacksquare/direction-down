class_name ModeCard
extends Button
## A mode of the game as a card: a picture of where it is played, its name, the place and what it is about. On the
## "story" tab a chapter goes by its place, a trial by its own name. The lobby shows the chosen one small, with a word
## in the corner that says what a press does; ModePicker shows them all. A Button, so mouse, keyboard and gamepad
## press it as any other; what is chosen is told to it (`chosen`), not kept by it.

const PAD := 10.0
## The picture's height as a share of its width.
const RATIO := 0.45
## A small card has its picture beside the words: the picture's size, the least its height.
const THUMB := Vector2(84, 70)

## The most height a large card's picture takes, 0: by its width alone.
var picture_cap := 0.0:
	set(value):
		picture_cap = value
		_fit()
var chosen := false:
	set(value):
		if value != chosen:
			chosen = value
			queue_redraw()
## The word in the corner, "" for none.
var corner := "":
	set(value):
		corner = value
		_corner.text = value.to_upper()
		_corner.visible = value != ""

var _small := false
var _box: BoxContainer
## The words, under the picture or beside it.
var _text: VBoxContainer
var _picture: TextureRect
var _kicker: Label
var _title: Label
var _line: Label
var _about: Label
var _corner: Label


## `small`: for the lobby's column, without what the mode is about.
static func make(small: bool = false) -> ModeCard:
	var card := ModeCard.new()
	card._build(small)
	return card


## Shows `mode`; null: one this game lacks, by its `id`.
func show_mode(mode: GameModeDef, id: String = "") -> void:
	var facts := words_of(mode, id)
	for pair: Array in [[_kicker, facts.kicker.to_upper()], [_title, facts.title.to_upper()], [_line, facts.line],
			[_about, "" if _small else facts.about]]:
		(pair[0] as Label).text = pair[1]
		(pair[0] as Label).visible = pair[1] != ""
	var path := mode.picture_path() if mode else ""
	_picture.texture = ModFiles.texture(path) if path != "" else null
	_picture.visible = _picture.texture != null


## What a card says: {"kicker", "title", "line", "about"}, "" for what there is nothing to say of.
static func words_of(mode: GameModeDef, id: String = "") -> Dictionary:
	if mode == null:
		return {"kicker": "", "title": id, "line": "", "about": ""}
	var own := Describe.label(mode.name_key, mode.id)
	var about := Describe.t(mode.desc_key)
	if about == mode.desc_key:
		about = ""
	var planet: PlanetDef = Content.planets.get(mode.planet)
	var place := PlanetDef.title_of(planet)
	if mode.tab == GameModeDef.STORY and place != "":
		return {"kicker": own, "title": place, "line": PlanetDef.line_of(planet), "about": about}
	return {"kicker": place, "title": own, "line": "", "about": about}


func _build(small: bool) -> void:
	_small = small
	# The card draws itself: no boxes of the theme.
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_box = BoxContainer.new()
	_box.vertical = not small
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 10 if small else 0)
	add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_box.offset_left = PAD
	_box.offset_right = -PAD
	_box.offset_top = PAD
	_picture = TextureRect.new()
	_picture.name = "Picture"
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_box.add_child(_picture)
	_text = VBoxContainer.new()
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.alignment = BoxContainer.ALIGNMENT_CENTER
	_text.add_theme_constant_override("separation", 0)
	_box.add_child(_text)
	if small:
		_picture.custom_minimum_size = THUMB
	else:
		var gap := Control.new()
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.custom_minimum_size.y = 8
		_text.add_child(gap)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_child(head)
	_kicker = HudStyle.caption(14 if small else 18, UiStyle.spirit)
	_kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kicker.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(_kicker)
	_corner = HudStyle.caption(14 if small else 18, UiStyle.gold)
	_corner.name = "Corner"
	_corner.size_flags_horizontal = Control.SIZE_SHRINK_END
	_corner.visible = false
	head.add_child(_corner)
	_title = _words(HudStyle.caption(22 if small else 34))
	_line = _words(HudStyle.label(13 if small else 17, 400, UiStyle.text))
	_about = _words(HudStyle.label(14, 400, Color(UiStyle.text, 0.72)))
	for words: Label in [_line, _about]:
		words.add_theme_constant_override("shadow_outline_size", 0)  # small words on a card, not over the world
	# A button does not grow with what is in it: the card asks for the height its picture and words need at its width.
	_box.minimum_size_changed.connect(_fit)
	resized.connect(_fit)
	for changed: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		changed.connect(queue_redraw)


func _words(label: Label) -> Label:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_child(label)
	return label


func _fit() -> void:
	if not _small:
		var high := roundf(maxf(size.x - PAD * 2.0, 0.0) * RATIO)
		if picture_cap > 0.0:
			high = minf(high, picture_cap)
		if not is_equal_approx(_picture.custom_minimum_size.y, high):
			_picture.custom_minimum_size.y = high
	var tall := _box.get_combined_minimum_size().y + PAD * 2.0
	if not is_equal_approx(custom_minimum_size.y, tall):
		custom_minimum_size.y = tall


func _notification(what: int) -> void:
	# A guest's cards: only the host's choice stays bright.
	if what == NOTIFICATION_DRAW and _box:
		_box.modulate.a = 0.55 if disabled and not chosen else 1.0


func _draw() -> void:
	var item := get_canvas_item()
	var all := Rect2(Vector2.ZERO, size)
	var fill := UiStyle.raised
	if chosen:
		# The glow round the chosen one, then its own tinted slab.
		for i: float in [4.0, 2.0]:
			Ink.paint_slab(item, all.grow(i), Color(UiStyle.spirit, 0.14), Vector2.ZERO, 2.5, 41)
		fill = UiStyle.raised.lerp(UiStyle.spirit, 0.24)
	elif not disabled and (is_hovered() or has_focus()):
		fill = UiStyle.raised.lightened(0.08)
	Ink.paint_slab(item, all, fill, Vector2.ZERO, 2.0, 41)
	if has_focus():
		Ink.paint_stroke(item, Rect2(6, size.y - 3.0, size.x - 12.0, 5.0), UiStyle.spirit, 0.0, 1.0, true, 45)
