class_name LevelCards
extends VBoxContainer
## HUD: the choice a new level gives (Experience), one card over the other above the ability bar, so that the middle stays
## free: the fight goes on. The keys 1, 2 and 3 take one (actions "level_1" ...), or a click while the cursor is free. On a
## gamepad the d-pad's down first turns to the cards, then up, right and down take one and B turns away. Nothing
## chosen: they stay.

const ACTIONS: Array[String] = ["level_1", "level_2", "level_3"]
const PAD_OPEN := JOY_BUTTON_DPAD_DOWN
const PAD_TAKE: Array[JoyButton] = [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]
## Seconds a new offer takes no press: one meant for the last, or pressed twice, must not choose from it.
const GUARD := 0.3
## Seconds the gamepad stays turned to the cards.
const PAD_STAYS := 5.0
const WIDTH := 410.0
const ICON := 40.0
const ICON_CRAMPED := 32.0
const KEY := 22.0

var world: World
var _head: Label
var _rows: Array[Control] = []
var _keys: Array[Label] = []
## The offer on screen, and for whom: another one is drawn anew.
var _shown: Array = []
var _guard := 0.0
var _pad_left := 0.0
var _revision := -1
var _cramped := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	custom_minimum_size.x = WIDTH
	_head = HudStyle.caption(19, UiStyle.gold)
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_head)
	visible = false


## Every frame of the HUD. `quiet`: the sheet, a menu or the end screen is over the game. `cramped`: a small canvas has
## room for the names only.
func update(p: Player, quiet: bool, cramped: bool, delta: float) -> void:
	var offer: Array = world.experience.offer
	visible = not offer.is_empty() and not quiet
	_guard = maxf(_guard - delta, 0.0)
	_pad_left = maxf(_pad_left - delta, 0.0) if visible and Gamepad.active else 0.0
	if offer.is_empty():
		_shown = []
		return
	# The numbers on the cards are those of the hero as he is now.
	var now := [world.experience.number, offer, p.items, p.stats.get("damage_pct", 0.0), p.stats.get("cooldown_pct", 0.0)]
	if now != _shown or cramped != _cramped:
		var fresh: bool = _shown.is_empty() or _shown[0] != now[0]
		_shown = now.duplicate(true)
		_cramped = cramped
		_build(p, offer)
		if fresh:
			_guard = GUARD
			for i in _rows.size():
				UiMotion.appear(_rows[i], Vector2.ZERO, 0.05 * i)
	if not visible:
		return
	var more := world.experience.waiting - 1
	var words := tr("LEVEL_CHOOSE") % maxi(p.hero_level - more, 1)
	if more > 0:
		words += " · " + tr("LEVEL_MORE") % more
	if Gamepad.active and _pad_left <= 0.0:
		words += " · " + PadGlyphs.button(PAD_OPEN)
	_head.text = words.to_upper()
	var free := Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	for i in _rows.size():
		_keys[i].text = (PadGlyphs.DPAD[PAD_TAKE[i]] if _pad_left > 0.0 else "") if Gamepad.active else Binds.hint(ACTIONS[i])
		_rows[i].mouse_filter = Control.MOUSE_FILTER_STOP if free else Control.MOUSE_FILTER_IGNORE
	if _listening():
		for i in _rows.size():
			if Gamepad.just_pressed(ACTIONS[i]):
				take(i)
				return


## Chooses the `at`th card. False: there is none, or the offer has only just come.
func take(at: int) -> bool:
	if _guard > 0.0 or not visible or not world.experience.pick(at):
		return false
	_pad_left = 0.0
	visible = false
	return true


## What a card says is raised: "Урон 60 → 72 · Радиус 7 → 7.7 м".
static func raises(def: ItemDef, p: Player) -> String:
	if not def.levels:
		return Describe.short(def, 1, p.stats)
	# Where a line ends, a number does: each name stays with its own.
	var parts := Describe.risen(def, int(p.items.get(def.id, 0)) + 1, p.stats).split(" · ")
	for i in parts.size():
		if parts[i].length() < 30:
			parts[i] = parts[i].replace(" ", "\u00a0")
	return " · ".join(parts)


## Whether the keys are the hero's: no menu, chat or panel has them.
func _listening() -> bool:
	return not world.loading_level and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or world.local_player.sheet_open
		or Gamepad.controls_hero())


func _build(p: Player, offer: Array) -> void:
	for row in _rows:
		row.queue_free()
		remove_child(row)
	_rows.clear()
	_keys.clear()
	for i in offer.size():
		var def: ItemDef = Content.items.get(offer[i])
		if def:
			_add_row(def, p, i)


func _add_row(def: ItemDef, p: Player, at: int) -> void:
	var row := InkPanel.make(Vector4(8, 3, 14, 5), Vector2(8, 8), 11 + at)
	row.color = Color(UiStyle.ink, 0.84)
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			row.accept_event()
			take(at))
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 9)
	row.add_child(line)
	var key := HudStyle.caption(24, UiStyle.gold)
	key.custom_minimum_size.x = KEY
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(key)
	var icon := HudWidgets.ItemIcon.new(def, 1, ICON_CRAMPED if _cramped else ICON)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(icon)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", -3)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(words)
	var name_label := HudStyle.caption(20)
	name_label.text = Describe.label(def.name_key, def.id).to_upper()
	if def.levels:
		name_label.text += " · " + Describe.level(int(p.items.get(def.id, 0)) + 1).to_upper()
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(name_label)
	var gains := raises(def, p)
	if gains != "" and not _cramped:
		var text := HudStyle.label(15, 400, Color(UiStyle.bone, 0.88))
		text.text = gains
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# A wrapped label is as tall as its width makes it: without one it begins as a tower.
		text.custom_minimum_size.x = custom_minimum_size.x - KEY - ICON - 40.0
		text.add_theme_constant_override("line_spacing", -5)
		text.size.x = text.custom_minimum_size.x
		words.add_child(text)
	add_child(row)
	_rows.append(row)
	_keys.append(key)


func _input(event: InputEvent) -> void:
	if not visible or not Gamepad.active or not Gamepad.controls_hero() or world.local_player.sheet_open \
			or not (event is InputEventJoypadButton and event.pressed):
		return
	var button := (event as InputEventJoypadButton).button_index
	if _pad_left <= 0.0:
		if button != PAD_OPEN:
			return
		_pad_left = PAD_STAYS
	elif button in PAD_TAKE:
		take(PAD_TAKE.find(button))
	elif button in [JOY_BUTTON_B, JOY_BUTTON_DPAD_LEFT]:
		_pad_left = 0.0
	else:
		return
	Gamepad.take(event)
	get_viewport().set_input_as_handled()
