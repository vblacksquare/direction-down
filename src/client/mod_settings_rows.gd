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
	var control: Control
	match def.type:
		"switch":
			var check := CheckButton.new()
			check.button_pressed = now
			check.disabled = not may
			check.toggled.connect(func(on: bool) -> void: menu._change_mod(def.key(), on))
			control = check
		"choice":
			var list := OptionButton.new()
			list.custom_minimum_size = Vector2(260, 34)
			for choice: Variant in def.choices:
				list.add_item(def.choice_text(str(choice)))
			list.select(maxi(def.choices.find(now), 0))
			list.disabled = not may
			list.item_selected.connect(func(i: int) -> void: menu._change_mod(def.key(), def.choices[i]))
			control = list
		_:
			var slider := HSlider.new()
			slider.min_value = def.min
			slider.max_value = def.max
			slider.step = def.step
			slider.value = now
			slider.editable = may
			slider.focus_mode = Control.FOCUS_ALL if may else Control.FOCUS_NONE
			slider.custom_minimum_size = Vector2(260, 0)
			slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var label := Label.new()
			label.custom_minimum_size = Vector2(70, 0)
			label.text = String.num(float(now), 2)
			slider.value_changed.connect(func(v: float) -> void:
				menu._change_mod(def.key(), v)
				label.text = String.num(float(ModSettings.own(def.key())), 2))
			row.add_child(slider)
			control = label
	row.add_child(control)
	var about := menu.tr(def.desc_key)
	if about != def.desc_key:
		row.tooltip_text = about
	menu._end(row)
	return row
