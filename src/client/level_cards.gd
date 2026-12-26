class_name LevelCards
extends VBoxContainer
## HUD: the choice a new level gives (Experience), one card over the other above the ability bar, so that the middle stays
## free: the fight goes on. The keys 1, 2 and 3 take one (actions "level_1" ...), or a click while the cursor is free. On a
## gamepad the d-pad's down first turns to the cards, then up, right and down take one and B turns away. Nothing
## chosen: they stay.
##
## With no level to choose for, a shard of a dead star in the bag (Variations) shows here what it can change: every inborn
## ability, two in a row, under the keys 1 to 9. On a gamepad the d-pad goes over them and A gives one away.

const ACTIONS: Array[String] = ["level_1", "level_2", "level_3"]
const PAD_OPEN := JOY_BUTTON_DPAD_DOWN
const PAD_STEPS := {JOY_BUTTON_DPAD_UP: -2, JOY_BUTTON_DPAD_DOWN: 2, JOY_BUTTON_DPAD_LEFT: -1, JOY_BUTTON_DPAD_RIGHT: 1}
const PAD_TAKE: Array[JoyButton] = [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]
## Seconds a new offer takes no press: one meant for the last, or pressed twice, must not choose from it.
const GUARD := 0.3
## Seconds the gamepad stays turned to the cards.
const PAD_STAYS := 5.0
const WIDTH := 410.0
const ICON := 40.0
const ICON_CRAMPED := 32.0
const KEY := 22.0
## Seconds the abilities a shard can change take no press: what is given away does not come back.
const STAR_GUARD := 0.8
const STAR_ICON := 28.0
const STAR_KEY := 17.0
## Of the small canvas, where the map is right above.
const STAR_ICON_CRAMPED := 19.0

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
## The abilities a shard can change, as they are shown; empty while a level is chosen for.
var _open: Array[String] = []
var _grid: GridContainer
## Which of them the gamepad is at.
var _at := 0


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
	if offer.is_empty():
		_update_star(p, quiet, cramped, delta)
		return
	_open.clear()
	visible = not quiet
	_guard = maxf(_guard - delta, 0.0)
	_pad_left = maxf(_pad_left - delta, 0.0) if visible and Gamepad.active else 0.0
	# The numbers on the cards are those of the hero as he is now.
	var now := [world.experience.number, offer, world.experience.offer_stats, p.raised, p.items, p.stats.get("damage_pct", 0.0), p.stats.get("cooldown_pct", 0.0)]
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


## The abilities a shard of a dead star can change, while the player holds one.
func _update_star(p: Player, quiet: bool, cramped: bool, delta: float) -> void:
	_shown = []
	var open: Array[String] = []
	if p.alive and Variations.shard_of(p) != "":
		open = Variations.open_to(p)
	visible = not open.is_empty() and not quiet
	_guard = maxf(_guard - delta, 0.0)
	_pad_left = maxf(_pad_left - delta, 0.0) if visible and Gamepad.active else 0.0
	if open.is_empty():
		_open.clear()
		return
	if open != _open or _grid == null or cramped != _cramped:
		if open != _open:
			_guard = STAR_GUARD
		_open = open
		_cramped = cramped
		_at = clampi(_at, 0, open.size() - 1)
		_build_star(p)
	if not visible:
		return
	var words := tr("STAR_CHOOSE")
	if Gamepad.active and _pad_left <= 0.0:
		words += " · " + PadGlyphs.button(PAD_OPEN)
	_head.text = words.to_upper()
	var free := Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	for i in _rows.size():
		var here := Gamepad.active and _pad_left > 0.0 and i == _at
		_keys[i].text = (PadGlyphs.button(JOY_BUTTON_A) if here else "") if Gamepad.active else _star_key(i)
		(_rows[i] as InkPanel).color = Color(UiStyle.raised if here else UiStyle.ink, 0.92 if here else 0.84)
		_rows[i].mouse_filter = Control.MOUSE_FILTER_STOP if free else Control.MOUSE_FILTER_IGNORE


## The first three go by the keys of the levels, whatever they are bound to, the others by their digits.
static func _star_key(at: int) -> String:
	return Binds.hint(ACTIONS[at]) if at < ACTIONS.size() else str(at + 1)


## Gives the `at`th ability to the shard. False: there is none, or the list has only just come.
func give(at: int) -> bool:
	if _guard > 0.0 or not visible or at < 0 or at >= _open.size():
		return false
	world.variations.give(_open[at])
	_guard = STAR_GUARD
	_pad_left = 0.0
	return true


func _build_star(p: Player) -> void:
	_clear()
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 1 if _cramped else 3)
	add_child(_grid)
	for i in _open.size():
		var def: ItemDef = Content.items[_open[i]]
		var row := InkPanel.make(Vector4(6, 0, 8, 1) if _cramped else Vector4(6, 2, 8, 3), Vector2(7, 7), 31 + i)
		row.custom_minimum_size.x = (WIDTH - 4.0) * 0.5
		row.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				row.accept_event()
				give(i))
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", 7)
		row.add_child(line)
		var key := HudStyle.caption(15 if _cramped else 19, UiStyle.gold)
		key.custom_minimum_size.x = STAR_KEY
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(key)
		var icon := HudWidgets.ItemIcon.new(def, 1, STAR_ICON_CRAMPED if _cramped else STAR_ICON)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(icon)
		var label := HudStyle.caption(14 if _cramped else 17)
		label.text = Describe.label(def.name_key, def.id).to_upper()
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(label)
		_grid.add_child(row)
		_rows.append(row)
		_keys.append(key)


## What a card says is raised: "Урон 60 → 72". stat: the one it offers, "" for all a level raises.
static func raises(def: ItemDef, p: Player, stat: String = "") -> String:
	if not def.levels:
		return Describe.short(def, 1, p.stats)
	var copies := int(p.items.get(def.id, 0))
	# Where a line ends, a number does: each name stays with its own.
	var parts := Describe.rise(def, copies, p.stats, levels(def, p), stat).split(" · ")
	for i in parts.size():
		if parts[i].length() < 30:
			parts[i] = parts[i].replace(" ", "\u00a0")
	return " · ".join(parts)


## {stat: level} of an inborn item and of its ability as the hero has them now.
static func levels(def: ItemDef, p: Player) -> Dictionary:
	var ability: AbilityDef = Content.abilities.get(def.ability)
	var out := StatLevels.of_ability(ability, p.items, p.raised) if ability else {}
	out.merge(StatLevels.of_item(def, int(p.items.get(def.id, 0)), p.raised), true)
	return out


## Whether the keys are the hero's: no menu, chat or panel has them.
func _listening() -> bool:
	return not world.loading_level and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or world.local_player.sheet_open
		or Gamepad.controls_hero())


func _clear() -> void:
	for row in _rows:
		row.get_parent().remove_child(row)
		row.queue_free()
	_rows.clear()
	_keys.clear()
	if _grid:
		remove_child(_grid)
		_grid.queue_free()
		_grid = null


func _build(p: Player, offer: Array) -> void:
	_clear()
	for i in offer.size():
		var def: ItemDef = Content.items.get(offer[i])
		if def:
			_add_row(def, p, i, world.experience.offer_stats[i] if i < world.experience.offer_stats.size() else "")


func _add_row(def: ItemDef, p: Player, at: int, stat: String) -> void:
	var row := InkPanel.make(Vector4(8, 1, 14, 2) if _cramped else Vector4(8, 3, 14, 5), Vector2(8, 8), 11 + at)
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
	words.add_theme_constant_override("separation", -5 if _cramped else -3)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(words)
	var name_label := HudStyle.caption(16 if _cramped else 20)
	name_label.text = Describe.label(def.name_key, def.id).to_upper()
	if def.levels:
		name_label.text += " · " + Describe.level(int(p.items.get(def.id, 0)) + 1).to_upper()
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(name_label)
	var gains := raises(def, p, stat)
	# A card of one stat says which even where there is little room: it is what the choice is about.
	if gains != "" and (not _cramped or stat != ""):
		var text := HudStyle.label(13 if _cramped else 15, 400, Color(UiStyle.bone, 0.88))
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


## The digits of a shard's list: no actions of their own, for they mean something only while it is there.
func _press_digit(event: InputEventKey) -> void:
	var at := int(event.physical_keycode) - KEY_1
	for i in ACTIONS.size():
		if event.is_action_pressed(ACTIONS[i]):
			at = i
	if at >= 0 and at < _open.size() and _listening() and give(at):
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if visible and not _open.is_empty() and not Gamepad.active and event is InputEventKey and event.pressed and not event.echo:
		_press_digit(event)
		return
	if not visible or not Gamepad.active or not Gamepad.controls_hero() or world.local_player.sheet_open \
			or not (event is InputEventJoypadButton and event.pressed):
		return
	var button := (event as InputEventJoypadButton).button_index
	if _pad_left <= 0.0:
		if button != PAD_OPEN:
			return
		_pad_left = PAD_STAYS
	elif not _open.is_empty() and button in PAD_STEPS:
		_at = clampi(_at + int(PAD_STEPS[button]), 0, _open.size() - 1)
		_pad_left = PAD_STAYS
	elif not _open.is_empty() and button == JOY_BUTTON_A:
		give(_at)
	elif _open.is_empty() and button in PAD_TAKE:
		take(PAD_TAKE.find(button))
	elif button in [JOY_BUTTON_B, JOY_BUTTON_DPAD_LEFT]:
		_pad_left = 0.0
	else:
		return
	Gamepad.take(event)
	get_viewport().set_input_as_handled()
