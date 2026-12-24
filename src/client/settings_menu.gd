class_name SettingsMenu
extends Modal
## Settings page, opened from the main menu and from the in-game menu (Esc). A change applies at once;
## the file is saved on the way out, also when the screen under the page is closed. "Defaults" puts everything back, key bindings included.
## Rebinding: click an action's key, then press a key or mouse button (Esc cancels). If another
## action had it, the two swap.
## The second button of a row is the gamepad's: it takes a button or a trigger (a stick for the movement), Menu
## cancels, and the button the action already has takes it off, onto the ability wheel if it is an ability.

signal closed

const SECTIONS: Array[String] = ["access", "controls", "keys", "gamepad", "screen", "graphics", "sound", "effects"]
const WIDTH_PAGE := 960.0
const SIDE_WIDTH := 210.0
## A canvas narrower than this has no room for the list of sections beside the settings.
const SIDE_FROM := 920.0

## The action waiting for its new key, or "".
var _listening := ""
## It waits for a gamepad button, not a key.
var _listening_pad := false
var _status: Label
## A value changed since the file was last saved (bindings save themselves).
var _unsaved := false
## action -> its key button.
var _key_buttons: Dictionary = {}
var _pad_buttons: Dictionary = {}
## The graphics preset, and the note that the chosen renderer waits for a restart.
var _preset: OptionButton
var _restart_note: Label
## The list of sections beside the settings, and the heading each of its buttons goes to.
var _index: VBoxContainer
var _marks: Array = []  # [[Button, heading]]


func _ready() -> void:
	build("SETTINGS_TITLE", WIDTH_PAGE)
	add_button("SETTINGS_DEFAULTS", _reset)
	add_button("SETTINGS_BACK", close)
	_refresh()
	Relang.watch(self, _retext)


## The whole page in the new language, where it was scrolled to and with the same control under the focus.
func _retext() -> void:
	var scroll := body.get_parent() as ScrollContainer
	var at := scroll.scroll_vertical
	var focus := get_viewport().gui_get_focus_owner()
	var held := String(focus.name) if focus and is_ancestor_of(focus) else ""
	_stop_listening()
	rebuild("SETTINGS_TITLE", WIDTH_PAGE)
	add_button("SETTINGS_DEFAULTS", _reset)
	add_button("SETTINGS_BACK", close)
	_refresh()
	var again := body.find_child(held, true, false) as Control if held != "" else null
	if again:
		again.grab_focus()
	await get_tree().process_frame
	(body.get_parent() as ScrollContainer).scroll_vertical = at


## The sections, to the left of the list: a press goes to one, and the one in view is lit.
func _build_index() -> void:
	var side := sidebar(SIDE_WIDTH)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	side.add_child(scroll)
	_index = VBoxContainer.new()
	_index.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_index.add_theme_constant_override("separation", 2)
	scroll.add_child(_index)
	(body.get_parent() as ScrollContainer).get_v_scroll_bar().value_changed.connect(func(_at: float) -> void: _light())
	# A method, not a lambda: the page may be freed before the deferred call.
	if not resized.is_connected(_show_index):
		resized.connect(_show_index)
	_show_index.call_deferred()


func _show_index() -> void:
	(_index.get_parent().get_parent() as Control).visible = size.x >= SIDE_FROM


func _fill_index() -> void:
	# The page's frame is new (on the first look, or built anew): the list of sections goes into it.
	if _index == null or not is_ancestor_of(_index):
		_build_index()
	Modal.clear(_index)
	_marks.clear()
	for child in body.get_children():
		if not child.has_meta("section"):
			continue
		var heading := child as Label
		var sub := bool(child.get_meta("sub", false))
		var b := Button.new()
		b.text = heading.text if sub else heading.text.to_upper()
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UiTheme.entry(b, 17 if sub else 21)
		b.pressed.connect(func() -> void:
			(body.get_parent() as ScrollContainer).scroll_vertical = int(heading.position.y))
		_index.add_child(b)
		_marks.append([b, heading])
	_light.call_deferred()


func _light() -> void:
	var scroll := body.get_parent() as ScrollContainer
	var at := float(scroll.scroll_vertical) + 40.0
	var current := 0
	for i in _marks.size():
		if (_marks[i][1] as Control).position.y <= at:
			current = i
	# The last sections are short of the top: at the end of the list the last one is it.
	var bar := scroll.get_v_scroll_bar()
	if scroll.scroll_vertical > 0 and bar.value + bar.page >= bar.max_value - 1.0:
		current = _marks.size() - 1
	for i in _marks.size():
		var b: Button = _marks[i][0]
		if i == current:
			b.add_theme_color_override("font_color", UiStyle.spirit)
		else:
			b.remove_theme_color_override("font_color")


func close() -> void:
	_save()
	closed.emit()
	queue_free()


## A run that starts, or a server that goes away, frees the lobby or the in-game menu with the page on it.
func _exit_tree() -> void:
	if _unsaved:
		_save()


func _save() -> void:
	_unsaved = false
	Settings.save()


func _refresh() -> void:
	Modal.clear(body)
	_key_buttons.clear()
	_pad_buttons.clear()
	for section in SECTIONS:
		_header("SETTINGS_" + section.to_upper())
		if section == "keys":
			_keys()
			continue
		if section == "graphics":
			body.add_child(_preset_row())
		if section == "access":
			AccessOffer.preset_rows(body, _after_preset, true)
		for name: String in Settings.SCHEMA:
			if name == "language" and Mods.languages().size() < 2:
				continue  # nothing to choose from
			if Settings.SCHEMA[name][0] == section:
				body.add_child(_value_row(name))
		if section == "graphics":
			_restart_note = add_text(tr("SETTINGS_RESTART_PENDING"), UiStyle.text_dim)
			_restart_note.visible = Graphics.renderer_pending()
	ModSettingsRows.add_to(self)
	Hooks.emit("settings.page", {"screen": self, "box": body, "buttons": buttons})
	_fill_index()


## Choosing a preset sets all its settings; "custom" is only shown, when they match none.
func _preset_row() -> Control:
	var row := _row(tr("SETTING_PRESET"))
	_preset = OptionButton.new()
	_preset.custom_minimum_size = Vector2(260, 34)
	for id in Graphics.PRESET_ORDER:
		_preset.add_item(tr("SETTING_PRESET_" + id.to_upper()))
	_preset.add_item(tr("SETTING_PRESET_CUSTOM"))
	_preset.set_item_disabled(Graphics.PRESET_ORDER.size(), true)
	_show_preset()
	_preset.item_selected.connect(_on_preset)
	row.add_child(_preset)
	_end(row)
	return row


func _show_preset() -> void:
	var at := Graphics.PRESET_ORDER.find(Graphics.preset_of(Settings.values))
	_preset.select(at if at >= 0 else Graphics.PRESET_ORDER.size())


func _on_preset(index: int) -> void:
	if index >= Graphics.PRESET_ORDER.size():
		return
	Settings.set_preset(Graphics.PRESET_ORDER[index])
	_unsaved = true
	# The rows below show the new values; not rebuilt from inside the button's own signal.
	_refresh_keeping_scroll.call_deferred()


## An accessibility preset has set its values.
func _after_preset() -> void:
	_unsaved = true
	_refresh_keeping_scroll.call_deferred()


func _refresh_keeping_scroll() -> void:
	var scroll := body.get_parent() as ScrollContainer
	var at := scroll.scroll_vertical
	# The control under the focus is made anew: the focus goes on to it.
	var focus := get_viewport().gui_get_focus_owner()
	var held := String(focus.name) if focus and body.is_ancestor_of(focus) else ""
	_refresh()
	var again := body.find_child(held, true, false) as Control if held != "" else null
	if again:
		again.grab_focus()
	await get_tree().process_frame
	scroll.scroll_vertical = at


func _change(name: String, v: Variant) -> void:
	Settings.set_value(name, v)
	_unsaved = true
	if Settings.SCHEMA[name][0] == "graphics":
		_show_preset()
		_restart_note.visible = Graphics.renderer_pending()
	# The switches "calm" holds off show it at once.
	if name == "calm":
		_refresh_keeping_scroll.call_deferred()


func _change_mod(key: String, v: Variant) -> void:
	ModSettings.set_value(key, v)
	_unsaved = true


func _keys() -> void:
	_status = add_text(tr("SETTINGS_KEYS_HINT"), UiStyle.text_dim)
	var columns := _row("")
	for key: String in ["SETTINGS_COLUMN_KEYS", "SETTINGS_COLUMN_PAD"]:
		var head := HudStyle.label(14, 400, UiStyle.text_dim)
		head.text = tr(key)
		head.custom_minimum_size = Vector2(170, 0)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		columns.add_child(head)
	_end(columns)
	body.add_child(columns)
	var of_mods := ModSettings.defs.values().filter(func(d: ModSettingDef) -> bool: return d.type == "key") \
		.map(func(d: ModSettingDef) -> String: return d.action())
	for action in InputSetup.rebindable():
		if action not in of_mods:  # under the mod's own heading
			body.add_child(_key_row(action))
	_header("SETTINGS_ABILITIES", 20)
	if AbilityBinds.order.is_empty():
		add_text(tr("SETTINGS_NO_ABILITIES"), UiStyle.text_dim)
	for action in AbilityBinds.actions():
		body.add_child(_key_row(action))


func _value_row(name: String) -> Control:
	var spec: Array = Settings.SCHEMA[name]
	var label_text := tr("SETTING_" + name.to_upper())
	if name in Settings.RESTART:
		label_text += " " + tr("SETTING_NEEDS_RESTART")
	var row := _row(label_text)
	row.name = "row_" + name
	if name == "language":
		row.add_child(_language_list())
		_end(row)
		return row
	if Settings.CHOICES.has(name):
		var list := OptionButton.new()
		list.name = name
		list.custom_minimum_size = Vector2(260, 34)
		for key: String in Settings.CHOICES[name]:
			list.add_item(tr(key))
		list.select(Settings.values[name])
		list.item_selected.connect(func(i: int) -> void: _change(name, i))
		row.add_child(list)
		_end(row)
		return row
	if typeof(spec[1]) == TYPE_BOOL:
		var check := CheckButton.new()
		check.name = name
		check.button_pressed = Settings.values[name]
		check.toggled.connect(func(on: bool) -> void: _change(name, on))
		check.disabled = bool(Settings.values.calm) and Settings.CALMED.has(name)
		row.add_child(check)
		_end(row)
		return row
	var slider := HSlider.new()
	slider.name = name
	slider.min_value = spec[2]
	slider.max_value = spec[3]
	slider.step = spec[4]
	slider.value = Settings.values[name]
	slider.custom_minimum_size = Vector2(260, 0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label := Label.new()
	label.custom_minimum_size = Vector2(70, 0)
	label.text = _format(name, Settings.values[name])
	slider.editable = not (bool(Settings.values.calm) and Settings.CALMED.has(name))
	AccessOffer.apply_on_release(slider, func(v: float) -> void:
		_change(name, v)
		label.text = _format(name, Settings.values[name]), name == "ui_scale")
	row.add_child(slider)
	row.add_child(label)
	_end(row)
	return row


func _language_list() -> OptionButton:
	var list := OptionButton.new()
	list.custom_minimum_size = Vector2(260, 34)
	list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	list.add_item(tr("SETTING_LANGUAGE_SYSTEM"))
	var offered := Mods.languages()
	var locales: Array = [""] + offered.keys()
	for locale: String in offered:
		list.add_item(offered[locale])
	list.name = "language"
	list.select(maxi(locales.find(Mods.chosen_language()), 0))
	list.item_selected.connect(func(i: int) -> void: _change("language", locales[i]))
	return list


func _format(name: String, v: Variant) -> String:
	match name:
		"pad_sens_x", "pad_sens_y":
			return "%.2f×" % float(v)
		"pad_curve", "crosshair_outline":
			return "%.1f" % float(v)
		"fov":
			return "%d°" % int(v)
		"max_fps":
			return tr("SETTING_NO_LIMIT") if int(v) == 0 else str(int(v))
		"target_fps":
			return str(int(v))
		"mouse_sensitivity":
			return "%.2f×" % float(v)
	return "%d%%" % roundi(float(v) * 100.0)


func _key_row(action: String, title: String = "") -> Control:
	var row := _row(title if title != "" else Binds.action_name(action))
	for pad: bool in [false, true]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(170, 34)
		b.clip_text = true
		b.pressed.connect(_listen.bind(action, pad))
		row.add_child(b)
		(_pad_buttons if pad else _key_buttons)[action] = b
	_end(row)
	_show_binding(action)
	return row


func _show_binding(action: String) -> void:
	(_key_buttons[action] as Button).text = Binds.text(Binds.event_of(action))
	var e := Binds.pad_of(action)
	(_pad_buttons[action] as Button).text = tr("SETTINGS_ON_WHEEL") if e == null and Binds.on_wheel(action) \
		else PadGlyphs.text(e)


func _listen(action: String, pad: bool = false) -> void:
	_stop_listening()
	_listening = action
	_listening_pad = pad
	var b: Button = (_pad_buttons if pad else _key_buttons)[action]
	b.text = tr("SETTINGS_PRESS_PAD" if pad else "SETTINGS_PRESS_KEY")
	if pad:
		_status.text = tr("SETTINGS_PAD_HINT") % PadGlyphs.button(JOY_BUTTON_START)


func _stop_listening() -> void:
	if _listening != "" and _key_buttons.has(_listening):
		_show_binding(_listening)
		if _listening_pad:
			_status.text = tr("SETTINGS_KEYS_HINT")
	_listening = ""


# --- Gamepad (PadNav) ---------------------------------------------------------

func pad_captures() -> bool:
	return _listening != "" and _listening_pad


func pad_back() -> void:
	if _listening != "":
		_stop_listening()
	else:
		close()


func pad_tab(step: int) -> void:
	_stop_listening()
	jump_section(step)


## A gamepad event while a row waits for one.
func _pad_chosen(event: InputEvent) -> void:
	var motion := event as InputEventJoypadMotion
	if motion:
		var trigger := motion.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
		if absf(motion.axis_value) < Binds.PAD_CHOOSE or not (trigger or _listening.begins_with("move_")):
			return
	elif not event.is_pressed():
		return
	Gamepad.take(event)
	if not Binds.pad_bindable(event):
		_stop_listening()
		return
	var clean := Binds.decode(Binds.encode(event))
	var action := _listening
	_listening = ""
	# The button it has already takes it off.
	var other := Binds.rebind_pad(action, null if Binds.same(Binds.pad_of(action), clean) else clean)
	for a: String in _pad_buttons:
		_show_binding(a)
	_status.text = tr("SETTINGS_SWAPPED") % [Binds.action_name(other), PadGlyphs.text(Binds.pad_of(other))] \
		if other != "" else tr("SETTINGS_KEYS_HINT")


func _input(event: InputEvent) -> void:
	if pad_captures() and Binds.is_pad(event):
		get_viewport().set_input_as_handled()
		_pad_chosen(event)
		return
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		# Esc cancels a rebinding, or else leaves the page.
		get_viewport().set_input_as_handled()
		if _listening != "":
			_stop_listening()
		else:
			close()
		return
	if _listening == "" or _listening_pad or not event.is_pressed() or event.is_echo() or not Binds.bindable(event):
		return
	get_viewport().set_input_as_handled()
	# Only the key or button: no modifiers, so Shift as a key binds Shift alone.
	var clean := Binds.decode(Binds.encode(event))
	var action := _listening
	_listening = ""
	var other := Binds.rebind(action, clean)
	for a: String in _key_buttons:
		_show_binding(a)
	_status.text = tr("SETTINGS_SWAPPED") % [Binds.action_name(other), Binds.text(Binds.event_of(other))] \
		if other != "" else tr("SETTINGS_KEYS_HINT")


func _reset() -> void:
	_stop_listening()
	Settings.reset_values()
	InputSetup.reset()
	AbilityBinds.reset()
	Settings.apply()
	Settings.save()
	_refresh()


func _header(key: String, size: int = 27) -> void:
	_header_text(tr(key), size)


func _header_text(text: String, size: int = 27) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	body.add_child(gap)
	var heading := UiTheme.heading(text, size)
	heading.set_meta("section", true)
	heading.set_meta("sub", size < 27)
	body.add_child(heading)


## The row under the mouse or with the focus is lit, so its name and its control are read as one.
func _glow(row: HBoxContainer) -> void:
	var lit := [false]
	row.mouse_entered.connect(func() -> void:
		lit[0] = true
		row.queue_redraw())
	row.mouse_exited.connect(func() -> void:
		lit[0] = false
		row.queue_redraw())
	for control in row.get_children():
		if control is Control and (control as Control).focus_mode != Control.FOCUS_NONE:
			(control as Control).focus_entered.connect(row.queue_redraw)
			(control as Control).focus_exited.connect(row.queue_redraw)
	row.draw.connect(func() -> void:
		var focused := row.get_viewport().gui_get_focus_owner()
		if lit[0] or (focused != null and row.is_ancestor_of(focused)):
			Ink.paint_slab(row.get_canvas_item(), Rect2(0, -2, row.size.x, row.size.y + 4), Color(UiStyle.bone, 0.08),
				Vector2.ZERO, 1.5, 55))


## Room for the scroll bar at the end of a row.
func _end(row: HBoxContainer) -> void:
	_glow(row)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14, 0)
	row.add_child(gap)


func _row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A narrow page (large interface or texts) takes the name onto a second line.
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(150, 0)
	var indent := StyleBoxEmpty.new()
	indent.content_margin_left = 8.0
	label.add_theme_stylebox_override("normal", indent)
	row.add_child(label)
	return row
