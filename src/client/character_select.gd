class_name CharacterSelect
extends Control
## Character selection over the MenuStage: the characters on the left, the hero in the middle (drag to turn
## it, wheel to come closer, double click to put it back), what the picked one can do on the right. "Lock in"
## fixes the choice: the hero strikes, and `locked` tells the menu to start.

signal locked
signal back_requested

## Seconds between the click on "Lock in" and `locked`: the hero's strike is seen.
const LOCK_TIME := 0.9
const LIST_WIDTH := 236.0
const INFO_WIDTH := 316.0
const MARGIN := 40.0
## The least width of the lock button and of the description, on a canvas too narrow for all of it (a small window, a
## large interface).
const LOCK_MIN := 170.0
const INFO_MIN := 260.0
const TIGHT := 860.0
## The least height of the canvas with room for the line on how to turn the hero.
const HINT_HEIGHT := 520.0
const CHIP_WIDTH := 180.0
## How wide a hero's portrait is on its card in the list; it is as high as the card.
const PORTRAIT := 76.0

var stage: MenuStage
var is_locked := false
var _ids: Array = []
var _cards_box: VBoxContainer
var _chosen: CharacterDef
var _cards: Dictionary = {}  # character id -> Button
var _view: Control
var _info: VBoxContainer
var _info_scroll: ScrollContainer
var _info_panel: PanelContainer
var _hint: Label
var _lock: Button
var _back: Button
var _list_slab: InkPanel
var _list: VBoxContainer
var _dragging := false
## The gamepad's stick is turning the hero.
var _spinning := false
var _hint_revision := -1
## Counts locks, so the timer of a cancelled one does nothing.
var _lock_turn := 0


func _init() -> void:
	add_to_group(PadNav.GROUP)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_view()
	_build_list()
	_build_info()
	_build_bottom()
	resized.connect(_arrange)
	_arrange()
	Relang.watch(self, _retext)
	Hooks.emit("select.ready", {"screen": self, "box": _cards_box, "info": _info})
	var def := Content.character(Net.arg("character"))
	if def and not def.selectable:
		def = Content.character("")
	if def:
		pick(def.id)
	else:
		_lock.disabled = true


## The panels slide in from their sides.
func enter() -> void:
	UiMotion.appear(_list_slab, Vector2(-60, 0), 0.0, 0.2)
	UiMotion.appear(_list, Vector2(-40, 0), 0.03, 0.2)
	UiMotion.appear(_info_panel, Vector2(40, 0), 0.03, 0.2)
	UiMotion.appear(_lock, Vector2(0, 24), 0.08)
	UiMotion.appear(_back, Vector2(0, 24), 0.08)
	UiMotion.appear(_hint, Vector2.ZERO, 0.12)
	UiMotion.cascade(_cards_box, 0.06)


## The language changed: the panels are built anew around the same hero, choice and lock ("select.ready",
## "select.picked").
func _retext() -> void:
	var chosen := _chosen
	var locked_now := is_locked
	Modal.clear(self)
	_cards.clear()
	_chosen = null
	_hint_revision = -1
	is_locked = false
	_build_view()
	_build_list()
	_build_info()
	_build_bottom()
	_arrange()
	Hooks.emit("select.ready", {"screen": self, "box": _cards_box, "info": _info})
	if chosen:
		pick(chosen.id)
	else:
		_lock.disabled = true
	is_locked = locked_now
	if locked_now:
		_refresh_lock()


## Shows a character and makes it the one to play: Net's "character" argument, which the server gets when
## joining.
func pick(id: String) -> void:
	if is_locked or not Content.characters.has(id) or not (Content.characters[id] as CharacterDef).selectable:
		return
	var changed := _chosen == null or _chosen.id != id
	_chosen = Content.characters[id]
	Net.args["character"] = id
	for card_id: String in _cards:
		(_cards[card_id] as Button).set_pressed_no_signal(card_id == id)
		(_cards[card_id].get_node("Mark") as Control).visible = card_id == id
	# The pickers and buttons on the right lie nearer than the list: the pad's way to it is up from "back".
	_back.focus_neighbor_top = _back.get_path_to(_cards[id])
	if stage:
		stage.show_character(id)
	if changed:
		_fill_info()


func lock_in() -> void:
	if is_locked or _chosen == null:
		return
	is_locked = true
	_lock_turn += 1
	var turn := _lock_turn
	_dragging = false
	_refresh_lock()
	if stage:
		stage.face_camera(true)
		stage.preview("heavy")
	await get_tree().create_timer(LOCK_TIME).timeout
	if is_locked and turn == _lock_turn:
		locked.emit()


## Lets the player choose again: the game could not start, or the menu is shown anew.
func unlock() -> void:
	is_locked = false
	_lock_turn += 1
	_refresh_lock()
	if stage:
		stage.face_camera(false)


func focus_first() -> void:
	_lock.grab_focus()


# --- Gamepad (PadNav) ---------------------------------------------------------

func pad_focus() -> Control:
	return _lock


func pad_back() -> void:
	if not is_locked:
		back_requested.emit()


## LB and RB: the character before and after.
func pad_tab(step: int) -> void:
	if is_locked or _ids.is_empty():
		return
	var i := posmod(_ids.find(_chosen.id if _chosen else "") + step, _ids.size())
	pick(_ids[i])
	(_cards[_ids[i]] as Button).grab_focus()


## The right stick turns the hero and scrolls what is written about them, the triggers come closer and back.
func pad_look(stick: Vector2, zoom: float, delta: float) -> void:
	_info_scroll.scroll_vertical += int(roundf(stick.y * PadNav.SCROLL_SPEED * delta))
	if stage == null or is_locked:
		return
	if stick.x != 0.0:
		if not _spinning:
			stage.release(false)
		_spinning = true
		stage.turn(stick.x * 900.0 * delta, delta)
	elif _spinning:
		_spinning = false
		stage.release()
	if absf(zoom) > 0.1:
		stage.zoom(zoom * 5.0 * delta)


func pad_reset() -> void:
	if stage and not is_locked:
		stage.release(false)
		stage.reset_view()


func _process(_delta: float) -> void:
	if _hint_revision != Gamepad.revision:
		_hint_revision = Gamepad.revision
		_hint.text = tr("PAD_SELECT_HINT") % [PadGlyphs.button(JOY_BUTTON_LEFT_SHOULDER),
			PadGlyphs.button(JOY_BUTTON_RIGHT_SHOULDER)] if Gamepad.active else tr("SELECT_HINT")
		_arrange()


func _refresh_lock() -> void:
	_lock.text = tr("SELECT_LOCKED" if is_locked else "SELECT_LOCK").to_upper()
	_lock.disabled = is_locked
	_back.disabled = is_locked
	for card: Button in _cards.values():
		card.disabled = is_locked
	_hint.visible = not is_locked and (size.y <= 0.0 or size.y >= HINT_HEIGHT)
	_view.mouse_default_cursor_shape = Control.CURSOR_ARROW if is_locked else Control.CURSOR_DRAG


## The whole screen turns the hero, except where the panels are.
func _build_view() -> void:
	_view = Control.new()
	_view.name = "View"
	_view.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_view.gui_input.connect(_on_view_input)
	add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _on_view_input(event: InputEvent) -> void:
	if is_locked or stage == null:
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				_dragging = button.pressed
				if not button.pressed:
					stage.release()
				elif button.double_click:
					_dragging = false
					stage.release(false)
					stage.reset_view()
				else:
					stage.release(false)  # catches a hero that still spins
			MOUSE_BUTTON_WHEEL_UP:
				if button.pressed:
					stage.zoom(1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					stage.zoom(-1.0)
	elif event is InputEventMouseMotion and _dragging:
		stage.turn((event as InputEventMouseMotion).relative.x, get_process_delta_time())


func _build_list() -> void:
	var slab := InkPanel.make(Vector4.ZERO, Vector2(0, 90), 23, Vector4(40, 30, 0, 30))
	slab.rough = 5.0
	_list_slab = slab
	add_child(slab)
	slab.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	slab.offset_right = MARGIN + LIST_WIDTH + 70.0
	var column := VBoxContainer.new()
	column.name = "List"
	_list = column
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	column.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = MARGIN
	column.offset_right = MARGIN + LIST_WIDTH
	column.offset_top = MARGIN
	column.offset_bottom = -120.0
	column.add_child(UiTheme.heading(tr("SELECT_TITLE"), 27))
	column.add_child(UiTheme.rule())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var cards := VBoxContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 8)
	scroll.add_child(cards)
	_ids = Content.characters.keys().filter(func(id: String) -> bool: return (Content.characters[id] as CharacterDef).selectable)
	for id: String in _ids:
		var card := _card(Content.characters[id])
		card.name = id
		_cards[id] = card
		cards.add_child(card)
	_cards_box = cards


## A character in the list: its portrait, its name and the icons of its weapons; a ghostly stroke marks the chosen one.
func _card(def: CharacterDef) -> Button:
	var card := Button.new()
	card.toggle_mode = true
	card.custom_minimum_size = Vector2(0, 80)
	card.clip_contents = true
	card.pressed.connect(pick.bind(def.id))
	UiTheme.card(card)
	# The character's own colour, down the card's left side.
	var stripe := Panel.new()
	stripe.name = "Stripe"
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := InkBox.make(def.color, Vector2.ZERO, Vector2(3, 6), 11)
	paint.rough = 1.5
	stripe.add_theme_stylebox_override("panel", paint)
	card.add_child(stripe)
	stripe.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	stripe.offset_left = 6
	stripe.offset_right = 13
	stripe.offset_top = 10
	stripe.offset_bottom = -10
	var mark := InkRule.new()
	mark.name = "Mark"
	mark.color = UiStyle.spirit
	card.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	mark.offset_left = 10
	mark.offset_right = -16
	mark.offset_top = -10
	mark.offset_bottom = -2
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 24
	box.offset_right = -10
	var portrait := HudStyle.portrait(def, PORTRAIT)
	if portrait:
		card.add_child(portrait)
		portrait.custom_minimum_size = Vector2.ZERO
		portrait.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		portrait.offset_left = 15
		portrait.offset_right = 15 + PORTRAIT
		portrait.offset_top = 1
		portrait.offset_bottom = -3
		box.offset_left = 20 + PORTRAIT
	var title := HudStyle.caption(25)
	title.text = Describe.label(def.name_key, def.id).to_upper()
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(title)
	var icons := HBoxContainer.new()
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icons.add_theme_constant_override("separation", 4)
	box.add_child(icons)
	var shown := _shown_items(def.items)
	# Many weapons stand closer and smaller, so none is cut off at the card's edge.
	var wide := clampf((LIST_WIDTH - box.offset_left - 16.0) / maxf(shown.size(), 1.0) - 4.0, 12.0, 26.0)
	for item: ItemDef in shown:
		icons.add_child(_icon(item.mod_id, item.id, Describe.label(item.name_key, item.id), wide, UiStyle.text_dim))
	return card


func _build_info() -> void:
	var panel := PanelContainer.new()
	_info_panel = panel
	panel.name = "Info"
	add_child(panel)
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -MARGIN - INFO_WIDTH
	panel.offset_right = -MARGIN
	panel.offset_top = MARGIN
	panel.offset_bottom = -MARGIN
	# The scroll bar stands at the very edge of the panel, apart from the text.
	var slab := InkBox.make(UiStyle.ink, Vector2(28, 20), Vector2(14, 0), 4)
	slab.content_margin_right = 5.0
	panel.add_theme_stylebox_override("panel", slab)
	_info_scroll = ScrollContainer.new()
	_info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_info_scroll)
	var gap := MarginContainer.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.add_theme_constant_override("margin_right", 18)
	_info_scroll.add_child(gap)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 10)
	gap.add_child(_info)


## The description and the lock button's place for the width of the canvas: the button stands between the list and
## the description, in the middle of the screen where there is room.
func _arrange() -> void:
	if size.x <= 0.0:
		return
	var left := MARGIN + LIST_WIDTH
	var info_width := clampf(size.x - MARGIN - left - LOCK_MIN - 16.0, INFO_MIN, INFO_WIDTH)
	_info_panel.offset_left = -MARGIN - info_width
	var right := size.x - MARGIN - info_width
	_hint.offset_right = -MARGIN - info_width
	var wide := clampf(right - left - 16.0, LOCK_MIN, 300.0)
	var centre := clampf(size.x * 0.5, left + 8.0 + wide * 0.5, maxf(left + 8.0 + wide * 0.5, right - 8.0 - wide * 0.5))
	_lock.offset_left = centre - size.x * 0.5 - wide * 0.5
	_lock.offset_right = centre - size.x * 0.5 + wide * 0.5
	_arrange_hint(centre, left + 8.0, right - 8.0)
	# A low canvas: the list takes the margins back and its cards are lower, so all of them are seen.
	var low := size.y < HINT_HEIGHT
	_list.offset_top = MARGIN * (0.4 if low else 1.0)
	_list.offset_bottom = -92.0 if low else -120.0
	for card: Button in _cards.values():
		card.custom_minimum_size.y = 66.0 if low else 80.0
	_hint.visible = not is_locked and not low


## The line on how to turn the hero, on a tag as wide as it is, over the lock button.
func _arrange_hint(centre: float, from: float, to: float) -> void:
	var font_size := _hint.get_theme_font_size("font_size")
	var text_width := _hint.get_theme_font("font").get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var wide := minf(text_width + 40.0, to - from)
	var at := clampf(centre, from + wide * 0.5, maxf(from + wide * 0.5, to - wide * 0.5)) - size.x * 0.5
	_hint.offset_left = at - wide * 0.5
	_hint.offset_right = at + wide * 0.5


func _fill_info() -> void:
	Modal.clear(_info)
	_info.add_child(UiTheme.heading(Describe.label(_chosen.name_key, _chosen.id), 40))
	var own := UiTheme.rule()
	own.color = _chosen.color
	_info.add_child(own)
	var desc := tr(_chosen.desc_key)
	if desc != _chosen.desc_key:
		_info.add_child(_text(desc, 16, UiStyle.text))
	# Above the abilities: the panel is long, and the choice changes what is listed under it.
	var rows := VBoxContainer.new()
	rows.name = "Items"
	rows.add_theme_constant_override("separation", 10)
	LoadoutPicker.add_to(_info, _chosen.id, stage, _fill_items.bind(rows, _chosen))
	_info.add_child(UiTheme.rule())
	_info.add_child(rows)
	_fill_items(rows, _chosen)
	Hooks.emit("select.picked", {"screen": self, "character": _chosen, "box": _info})


## The abilities and cards the character starts with, those of its chosen kit if it has one.
func _fill_items(rows: VBoxContainer, def: CharacterDef) -> void:
	Modal.clear(rows)
	var items := LoadoutPicker.start_items(def)
	# What he starts with besides is everybody's (Content.innate_items).
	var all := Content.innate_items(def.id)
	for id: String in items:
		all[id] = int(all.get(id, 0)) + int(items[id])
	var total := _text(tr("POWER_HERO") % Describe.power(Power.of_build(def.id, all)), 15, UiStyle.text_dim)
	total.name = "Power"
	rows.add_child(total)
	for item: ItemDef in _shown_items(items):
		rows.add_child(_item_row(item, int(items[item.id]), def.id))


## A starting item: icon, name, key and text. A click on one whose attack can be seen makes the hero do it.
func _item_row(item: ItemDef, stacks: int, character: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var ability: AbilityDef = Content.abilities.get(item.ability)
	var tint := UiStyle.bone if ability else Content.rarity_color(item.rarity)
	var icon := _icon(item.mod_id, item.id, Describe.label(item.name_key, item.id), 40.0, tint)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 3)
	row.add_child(column)
	var title := HudStyle.caption(22)
	title.text = Describe.label(item.name_key, item.id).to_upper()
	if stacks > 1:
		title.text += " ×%d" % stacks
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	var power := Describe.power_line(item, stacks, character)
	if power != "":
		column.add_child(_text(power, 14, UiStyle.text_dim))
	if ability:
		var facts: PackedStringArray = []
		if ability.mana_cost > 0.0:
			facts.append(tr("HUD_ABILITY_COST") % int(ability.mana_cost))
		# A weapon's time between shots and its reload are among its own numbers.
		if ability.weapon == null:
			facts.append(tr("SELECT_COOLDOWN") % Describe.amount(ability.cooldown, "UNIT_SECONDS"))
		facts.append_array(Describe.ability_stats(ability, stacks))
		column.add_child(_chips(facts))
	var desc := RichTextLabel.new()
	desc.bbcode_enabled = true
	desc.fit_content = true
	desc.scroll_active = false
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc.add_theme_font_size_override("normal_font_size", 15)
	desc.add_theme_font_size_override("italics_font_size", 15)
	desc.text = Describe.item(item, stacks)
	column.add_child(desc)
	if ability and ability.preview != "":
		var show := Button.new()
		show.text = tr("SELECT_PREVIEW").to_upper()
		show.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		show.add_theme_font_size_override("font_size", 16)
		show.pressed.connect(func() -> void:
			if stage and not is_locked:
				stage.preview(ability.preview, ability.id))
		column.add_child(show)
	return row


func _build_bottom() -> void:
	_hint = HudStyle.label(15, 600, UiStyle.text)
	_hint.name = "Hint"
	_hint.text = tr("SELECT_HINT")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.add_theme_stylebox_override("normal", InkBox.make(Color(UiStyle.ink, 0.8), Vector2(12, 2), Vector2(6, 6), 9))
	add_child(_hint)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	# Above the button, growing upwards where it takes two lines.
	_hint.offset_top = -126.0
	_hint.offset_bottom = -102.0
	_lock = Button.new()
	_lock.name = "Lock"
	_lock.set_meta(Sfx.CLICK_META, "ui_start")
	# A large text on a narrow canvas would push the button under the panels beside it.
	_lock.add_theme_font_size_override("font_size", 26 if get_viewport_rect().size.x < TIGHT else 36)
	UiTheme.primary(_lock)
	_lock.pressed.connect(lock_in)
	add_child(_lock)
	_lock.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_lock.offset_left = -150.0
	_lock.offset_right = 150.0
	_lock.offset_top = -92.0
	_lock.offset_bottom = -36.0
	_back = Button.new()
	_back.name = "Back"
	_back.text = tr("SETTINGS_BACK").to_upper()
	_back.set_meta(Sfx.CLICK_META, "ui_back")
	_back.pressed.connect(back_requested.emit)
	add_child(_back)
	_back.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_back.offset_left = MARGIN
	_back.offset_right = MARGIN + 150.0
	_back.offset_top = -80.0
	_back.offset_bottom = -36.0
	_refresh_lock()


## The items the character starts with that the player is told about: its weapons and passives too, though hidden elsewhere.
func _shown_items(items: Dictionary) -> Array[ItemDef]:
	var out: Array[ItemDef] = []
	for id: String in items:
		var item: ItemDef = Content.items.get(id)
		if item and (not item.hidden or item.ability != "" or item.pack != ""):
			out.append(item)
	return out


func _icon(mod_id: String, id: String, title: String, size_px: float, tint: Color) -> Control:
	var tex := HudStyle.icon(mod_id, id)
	if tex == null:
		var letters := HudStyle.label(int(size_px * 0.6), 700, tint)
		letters.text = HudStyle.monogram(title)
		letters.custom_minimum_size = Vector2(size_px, size_px)
		return letters
	var rect := TextureRect.new()
	rect.texture = tex
	rect.modulate = Color.WHITE if HudStyle.is_picture(tex) else tint
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(size_px, size_px)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Short facts side by side, each on a tag of its own.
func _chips(facts: PackedStringArray) -> Control:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 5)
	row.add_theme_constant_override("v_separation", 4)
	for i in facts.size():
		var chip := HudStyle.label(13, 600, UiStyle.text)
		chip.text = facts[i]
		# A fact too long for a narrow panel (large text) wraps inside its tag.
		var long := chip.get_theme_font("font").get_string_size(chip.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			TextScale.px(13)).x + 16.0
		if long > CHIP_WIDTH:
			chip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			chip.custom_minimum_size.x = CHIP_WIDTH
		var tag := InkBox.make(UiStyle.raised, Vector2(8, 1), Vector2(3, 3), 30 + i)
		tag.rough = 1.0
		chip.add_theme_stylebox_override("normal", tag)
		row.add_child(chip)
	return row


func _text(text: String, font_size: int, color: Color) -> Label:
	var l := HudStyle.label(font_size, 400, color)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
