class_name AccessOffer
extends Modal
## The accessibility presets and the two sizes, offered once at the first start. The same preset switches head the
## section in the settings.

signal closed


## Whether to show it at this start.
static func due() -> bool:
	return not Settings.offered and not Settings.read_only and not Net.has_arg("menu")


## A switch for every preset (Access.presets, mods' too) into `box`. `changed` runs after one has set its values.
## `settings_below`: the settings themselves follow, so a preset that is one of them under the same name is left out.
static func preset_rows(box: VBoxContainer, changed: Callable, settings_below: bool = false) -> void:
	var all := Access.presets()
	for id: String in all:
		if settings_below and _is_a_setting(all[id], id):
			continue
		var check := CheckButton.new()
		check.name = "preset_" + id
		check.set_meta("preset", id)
		check.text = Describe.label(all[id].name_key, id)
		check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		check.button_pressed = Access.preset_on(id)
		check.toggled.connect(func(on: bool) -> void:
			Access.set_preset(id, on)
			changed.call())
		box.add_child(check)


static func _is_a_setting(preset: Dictionary, id: String) -> bool:
	var values: Dictionary = preset.values
	if values.size() != 1 or not Settings.SCHEMA.has(values.keys()[0]):
		return false
	var setting: String = values.keys()[0]
	return Describe.label(preset.name_key, id) == str(TranslationServer.translate("SETTING_" + setting.to_upper()))


func _ready() -> void:
	name = "AccessOffer"
	build("ACCESS_TITLE", 620.0, true, true)
	UiTheme.primary(add_button("ACCESS_DONE", close))
	_fill()


func _fill() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var held := String(focus.name) if focus and body.is_ancestor_of(focus) else ""
	Modal.clear(body)
	add_text(tr("ACCESS_INTRO"), UiStyle.text_dim)
	preset_rows(body, _fill.call_deferred)
	for setting: String in ["ui_scale", "text_scale"]:
		body.add_child(_size_row(setting))
	if held != "" and body.find_child(held, true, false):
		(body.find_child(held, true, false) as Control).grab_focus()


func _size_row(setting: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var text := Label.new()
	text.text = tr("SETTING_" + setting.to_upper())
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(text)
	var spec: Array = Settings.SCHEMA[setting]
	var slider := HSlider.new()
	slider.name = setting
	slider.min_value = spec[2]
	slider.max_value = spec[3]
	slider.step = spec[4]
	slider.value = Settings.values[setting]
	slider.custom_minimum_size = Vector2(220, 0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label := Label.new()
	label.custom_minimum_size = Vector2(70, 0)
	label.text = "%d%%" % roundi(float(Settings.values[setting]) * 100.0)
	AccessOffer.apply_on_release(slider, func(v: float) -> void:
		Settings.set_value(setting, v)
		label.text = "%d%%" % roundi(v * 100.0), setting == "ui_scale")
	row.add_child(slider)
	row.add_child(label)
	return row


## Connects `slider` to `apply`. `late`: not while the mouse drags it, only when it lets go — the interface's size
## would move the slider from under the pointer.
static func apply_on_release(slider: HSlider, apply: Callable, late: bool) -> void:
	var dragged := [false]
	if late:
		slider.drag_started.connect(func() -> void: dragged[0] = true)
		slider.drag_ended.connect(func(_changed: bool) -> void:
			dragged[0] = false
			apply.call(slider.value))
	slider.value_changed.connect(func(v: float) -> void:
		if not dragged[0]:
			apply.call(v))


func pad_back() -> void:
	close()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if is_queued_for_deletion():
		return
	Settings.offered = true
	Settings.save()
	closed.emit()
	queue_free()
