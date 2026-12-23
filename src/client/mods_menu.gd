class_name ModsMenu
extends Modal
## Installed mods: enable/disable and load order. Saved at once, applied on the next start.


func _ready() -> void:
	build("MODS_TITLE")
	add_button("MODS_OPEN_FOLDER", _open_folder)
	add_button("MODS_BACK", queue_free)
	_refresh()


func _refresh() -> void:
	Modal.clear(body)
	add_text(tr("MODS_HINT"))
	add_text(tr("MODS_TRUST"), UiStyle.gold)
	var problems := Mods.requirement_problems()
	for i in Mods.discovered.size():
		body.add_child(_row(i))
		var reason: Array = problems.get(Mods.discovered[i].id, [])
		if not reason.is_empty():
			add_text(tr("MODS_REFUSED") % [Mods.discovered[i].name, tr(reason[0]) % reason.slice(1)], UiStyle.gold)
	var conflicts := Mods.file_conflicts()
	for path: String in conflicts:
		var ids: Array = conflicts[path]
		add_text(tr("MODS_CONFLICT") % [", ".join(ids), path, ids[-1]], UiStyle.gold)
	Hooks.emit("mods.page", {"screen": self, "box": body, "buttons": buttons})


func _row(i: int) -> Control:
	var info := Mods.discovered[i]
	var fixed := info.id == Mods.CORE_ID
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var check := CheckBox.new()
	check.button_pressed = info.enabled
	check.disabled = fixed
	check.toggled.connect(func(on: bool) -> void:
		info.enabled = on
		_apply())
	row.add_child(check)

	var label := Label.new()
	label.text = tr("MODS_ROW") % [info.name, info.version,
		info.author if info.author != "" else tr("MODS_NO_AUTHOR"), tr("MODS_SIDE_" + info.side.to_upper())]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(label)

	# core always stays first.
	row.add_child(_move_button("MODS_UP", i, -1, fixed or i <= 1))
	row.add_child(_move_button("MODS_DOWN", i, 1, fixed or i >= Mods.discovered.size() - 1))
	return row


func _move_button(key: String, i: int, step: int, disabled: bool) -> Button:
	var b := Button.new()
	b.text = tr(key).to_upper()
	b.disabled = disabled
	b.pressed.connect(func() -> void:
		var info := Mods.discovered[i]
		Mods.discovered[i] = Mods.discovered[i + step]
		Mods.discovered[i + step] = info
		_apply())
	return b


func _apply() -> void:
	Mods.sort_requirements()
	Mods.save_config()
	# Deferred: the pressed button is one of the controls being rebuilt.
	_refresh.call_deferred()


func _open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(Mods.external_dir())
	OS.shell_open(Mods.external_dir())
