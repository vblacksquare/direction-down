class_name ModSettingsRows
## The mods' settings on the settings page: a heading with each mod's name and a row for each of its settings.


static func add_to(menu: SettingsMenu) -> void:
	for info: ModInfo in Mods.loaded:
		var own := ModSettings.of_mod(info.id)
		if own.is_empty():
			continue
		menu._header_text(info.name)
		for def in own:
			menu.body.add_child(_row(menu, def))


static func _row(menu: SettingsMenu, def: ModSettingDef) -> Control:
	var title := menu.tr(def.name_key)
	if def.server:
		title += " " + menu.tr("SETTING_OF_SERVER")
	if def.type == "key":
		return menu._key_row(def.action(), title)
	var row := menu._row(title)
	row.name = "Mod_%s_%s" % [def.mod_id, def.id]
	var may := ModSettings.may_change(def)
	var now: Variant = ModSettings.value(def.key()) if not may else ModSettings.own(def.key())
	add_control(row, def, now, may, func(v: Variant) -> void: menu._change_mod(def.key(), v))
	var about := menu.tr(def.desc_key)
	if about != def.desc_key:
		row.tooltip_text = about
	menu._end(row)
	return row


## Adds the control of a setting that is no key to `row`: it shows `now`, `may`: whether it can be changed, `change`:
## func(value) for what the player picks. Returns func(value) that shows another value. The lobby builds its rows with
## it too.
static func add_control(row: Control, def: ModSettingDef, now: Variant, may: bool, change: Callable) -> Callable:
	match def.type:
		"switch":
			var check := CheckButton.new()
			check.name = "Value"
			check.button_pressed = now
			check.disabled = not may
			check.toggled.connect(func(on: bool) -> void: change.call(on))
			row.add_child(check)
			return func(v: Variant) -> void: check.set_pressed_no_signal(v)
		"choice":
			var list := OptionButton.new()
			list.name = "Value"
			list.custom_minimum_size = Vector2(row.get_meta("wide", 260), 34)
			for choice: Variant in def.choices:
				list.add_item(def.choice_text(str(choice)))
			list.select(maxi(def.choices.find(now), 0))
			list.disabled = not may
			list.item_selected.connect(func(i: int) -> void: change.call(def.choices[i]))
			row.add_child(list)
			return func(v: Variant) -> void: list.select(maxi(def.choices.find(v), 0))
	var slider := HSlider.new()
	slider.name = "Value"
	slider.min_value = def.min
	slider.max_value = def.max
	slider.step = def.step
	slider.value = now
	slider.editable = may
	slider.focus_mode = Control.FOCUS_ALL if may else Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(row.get_meta("wide", 260), 0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label := Label.new()
	label.custom_minimum_size = Vector2(row.get_meta("figure", 70), 0)
	label.text = String.num(float(now), 2)
	slider.value_changed.connect(func(v: float) -> void:
		change.call(v)
		label.text = String.num(float(ModSettings.own(def.key())), 2))
	row.add_child(slider)
	row.add_child(label)
	return func(v: Variant) -> void:
		slider.set_value_no_signal(v)
		label.text = String.num(float(v), 2)
